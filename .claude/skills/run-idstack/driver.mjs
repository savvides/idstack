#!/usr/bin/env node
// Drives the unpacked extension/ in headless Chromium, with the real side panel open next to a
// fake Canvas course. Reads one command per line from stdin; see SKILL.md for the list.
import { createRequire } from 'node:module';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import https from 'node:https';
import os from 'node:os';
import path from 'node:path';
import readline from 'node:readline';
import { fileURLToPath } from 'node:url';

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');
const EXT = path.join(REPO, 'extension');
const OUT = process.env.OUT || '/tmp/idstack-run';
const CANVAS = 'https://demo.instructure.com';

// The repo has no package.json, so playwright is a global install.
const globalRoot = execFileSync('npm', ['root', '-g'], { encoding: 'utf8' }).trim();
const { chromium } = createRequire(import.meta.url)(path.join(globalRoot, 'playwright'));

// Fake Canvas: the pages the extractor reads and the two API calls the crawler makes.
// The assignments list has two pages, so a course audit follows the Link header.
const ESSAY = '<p>Write a 1500-word essay that analyzes two learning theories. Use three peer-reviewed sources and compare their claims.</p>';
const html = (title, body) => ['text/html', `<!doctype html><title>${title}</title>${body}`];
const json = (data) => ['application/json', JSON.stringify(data)];
const ROUTES = {
  '/courses/101': html('Bio 101', '<h1>Bio 101</h1><div id="context_modules"><span class="module-item-title">Week 1: Read the syllabus and course goals</span><span class="module-item-title">Week 2: Learning theories essay</span></div>'),
  '/courses/101/assignments/1': html('Essay', `<div id="assignment_show"><h1 class="title">Learning Theories Essay</h1><div class="description user_content">${ESSAY}</div></div>`),
  '/courses/101/gradebook': html('Gradebook', '<h1>Gradebook</h1><p>Student names and grades that idstack must not read on this page.</p>'),
  '/api/v1/courses/101': json({ name: 'Bio 101', syllabus_body: '<p>Students analyze learning theories.</p>' }),
  '/api/v1/courses/101/assignments': json([{ name: 'Learning Theories Essay', description: ESSAY, points_possible: 100 }]),
  '/api/v1/courses/101/assignments?page=2': json([{ name: 'Final Quiz', description: 'Recall ten terms.', points_possible: 50 }]),
};

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'idstack-driver-'));
process.on('exit', () => fs.rmSync(tmp, { recursive: true, force: true }));
fs.mkdirSync(OUT, { recursive: true });

const [key, cert] = ['key.pem', 'cert.pem'].map((f) => path.join(tmp, f));
execFileSync('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', key, '-out', cert, '-days', '2', '-subj', '/CN=fake-canvas'], { stdio: 'ignore' });
const server = https.createServer({ key: fs.readFileSync(key), cert: fs.readFileSync(cert) }, (req, res) => {
  const url = new URL(req.url, CANVAS);
  const page2 = url.searchParams.get('page') === '2';
  const route = ROUTES[url.pathname + (page2 ? '?page=2' : '')];
  if (url.pathname.startsWith('/api/')) console.log(`canvas <- ${req.method} ${req.url}`);
  if (!route) { res.writeHead(404).end(); return; }
  if (url.pathname.endsWith('/assignments') && !page2) res.setHeader('Link', `<${CANVAS}${url.pathname}?page=2>; rel="next"`);
  res.setHeader('Content-Type', route[0]);
  res.end(route[1]);
});
await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));

const profile = path.join(tmp, 'profile');
const context = await chromium.launchPersistentContext(profile, {
  channel: 'chromium', headless: true, viewport: null,
  args: [
    `--disable-extensions-except=${EXT}`, `--load-extension=${EXT}`,
    '--no-sandbox', '--window-size=1280,900',
    // Only the fake Canvas is reachable: no real site gets a request.
    '--no-proxy-server', '--ignore-certificate-errors',
    `--host-resolver-rules=MAP *.instructure.com 127.0.0.1:${server.address().port}, MAP * ~NOTFOUND, EXCLUDE 127.0.0.1`,
    '--remote-debugging-port=0',
  ],
});
const worker = context.serviceWorkers()[0] || await context.waitForEvent('serviceworker');
const panelUrl = new URL('/sidepanel/index.html', worker.url()).href;

// sidePanel.open() needs a user gesture. Playwright's evaluate() counts as one, but only in an
// extension page, so open the panel from a helper tab and close the tab.
const page = context.pages()[0];
await page.goto(`${CANVAS}/courses/101/assignments/1`);
const helper = await context.newPage();
await helper.goto(panelUrl);
await helper.evaluate(async () => chrome.sidePanel.open({ windowId: (await chrome.windows.getCurrent()).id }));
await helper.close();
await page.bringToFront();

// context.pages() does not list the side panel. A second connection over CDP does.
const port = fs.readFileSync(path.join(profile, 'DevToolsActivePort'), 'utf8').split('\n')[0];
const cdp = await chromium.connectOverCDP(`http://127.0.0.1:${port}`);
const panel = cdp.contexts()[0].pages().find((p) => p.url() === panelUrl);
if (!panel) throw new Error('The side panel did not open.');
panel.setDefaultTimeout(10000);
panel.on('dialog', (d) => d.accept());
panel.on('download', async (d) => {
  const file = path.join(OUT, d.suggestedFilename());
  await d.saveAs(file);
  console.log(`DOWNLOAD: ${file}`);
});
panel.on('pageerror', (e) => console.log(`PANEL ERROR: ${e.message}`));

const visibleText = () => panel.evaluate(() => (document.querySelector('.drawer.open') || document.querySelector('.state-panel.active')).innerText);
const pageMeta = async () => {
  await panel.waitForFunction(() => !document.querySelector('#page-title').textContent.startsWith('idstack reads'));
  return panel.evaluate(() => `${document.querySelector('#page-type-tag').textContent} | ${document.querySelector('#page-title').textContent}`);
};
const shot = async (target, name) => {
  const file = path.join(OUT, `${name}.png`);
  await target.screenshot({ path: file });
  return file;
};
const audit = async (button) => {
  if (!await panel.isVisible('#ready-state')) throw new Error('the panel shows a result; run "back" first');
  await panel.click(button);
  await panel.waitForSelector('#results-state.active');
  return visibleText();
};

const COMMANDS = {
  // A path is a fake Canvas path. A full URL (file://...) is used as it is.
  nav: async (url) => {
    await page.goto(new URL(url, CANVAS).href);
    // The panel reads the new tab on tabs.onUpdated and gives no signal when it is done.
    await page.waitForTimeout(1000);
    return pageMeta();
  },
  back: async () => {
    await panel.reload();
    return pageMeta();
  },
  audit: () => audit('#audit-btn'),
  course: () => audit('#audit-course-btn'),
  click: async (selector) => { await panel.click(selector); return 'ok'; },
  fill: async (rest) => {
    const [selector, ...value] = rest.split(' ');
    await panel.fill(selector, value.join(' '));
    return 'ok';
  },
  text: visibleText,
  eval: async (js) => JSON.stringify(await panel.evaluate(js)),
  ss: (name) => shot(panel, name || 'panel'),
  'ss-page': (name) => shot(page, name || 'page'),
};

let failed = false;
console.log('READY');
for await (const line of readline.createInterface({ input: process.stdin })) {
  const [, name, rest] = line.trim().match(/^(\S*)\s*(.*)$/);
  if (!name) continue;
  if (name === 'quit') break;
  console.log(`> ${line.trim()}`);
  try {
    if (!COMMANDS[name]) throw new Error(`unknown command; use ${Object.keys(COMMANDS).join(', ')}, quit`);
    console.log(await COMMANDS[name](rest));
  } catch (err) {
    failed = true;
    console.log(`ERROR: ${err.message.split('\n')[0]}`);
  }
}
await context.close();
process.exit(failed ? 1 : 0);
