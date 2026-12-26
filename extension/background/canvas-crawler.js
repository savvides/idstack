export function stripHtml(html) {
  if (!html) return '';
  return html
    .replace(/<style[^>]*>[\s\S]*?<\/style>/gi, '')
    .replace(/<script[^>]*>[\s\S]*?<\/script>/gi, '')
    .replace(/<[^>]+>/g, ' ')
    .replace(/&nbsp;/gi, ' ')
    .replace(/&amp;/gi, '&')
    .replace(/&lt;/gi, '<')
    .replace(/&gt;/gi, '>')
    .replace(/&quot;/gi, '"')
    .replace(/\s+/g, ' ')
    .trim();
}

// 10 pages of 50 bounds the crawl at 500 assignments.
const MAX_ASSIGNMENT_PAGES = 10;

function validateCanvasOrigin(origin, courseId) {
  let parsed = null;
  if (typeof origin === 'string') {
    try { parsed = new URL(origin); } catch { /* invalid URL */ }
  }
  if (
    !parsed ||
    parsed.protocol !== 'https:' ||
    parsed.origin !== origin ||
    typeof courseId !== 'string' ||
    !/^\d+$/.test(courseId)
  ) {
    throw new Error('The Canvas course URL is not correct.');
  }
}

function validateNextAssignmentsUrl(rawNext, origin, courseId) {
  let parsed = null;
  if (typeof rawNext === 'string') {
    try { parsed = new URL(rawNext); } catch { /* invalid URL */ }
  }
  const expectedPath = `/api/v1/courses/${courseId}/assignments`;
  if (
    !parsed ||
    parsed.origin !== origin ||
    parsed.username !== '' ||
    parsed.password !== '' ||
    parsed.pathname !== expectedPath
  ) {
    throw new Error('The Canvas next-page URL is not in this course.');
  }
  return parsed.href;
}

// redirect: 'error' keeps the Canvas cookies on this course. fetch rejects a blocked
// redirect and a lost connection with the same TypeError, so one message covers the two.
async function canvasGet(fetchImpl, url) {
  try {
    return await fetchImpl(url, { credentials: 'include', redirect: 'error' });
  } catch (cause) {
    throw new Error('idstack cannot read this course from Canvas. Canvas sent idstack to a different address, or the connection failed. Make sure that you are signed in to Canvas, then try the audit again.', { cause });
  }
}

export async function crawlCanvasCourse(origin, courseId, fetchImpl = fetch) {
  if (!origin || !courseId) {
    throw new Error('A course audit must have a Canvas origin and a courseId.');
  }
  validateCanvasOrigin(origin, courseId);

  // 1. Fetch Course details & syllabus
  const courseUrl = `${origin}/api/v1/courses/${courseId}?include[]=syllabus_body`;
  const courseRes = await canvasGet(fetchImpl, courseUrl);
  if (!courseRes.ok) {
    throw new Error(`idstack cannot get the Canvas course information (${courseRes.status}).`);
  }
  const courseJson = await courseRes.json();

  // 2. Fetch every page of the Assignments list (Canvas paginates via the Link
  // header). Any failure is fatal: an alignment audit run on a partial or empty
  // list tells the instructor the course has no assessments.
  const assignments = [];
  let assignmentsUrl = `${origin}/api/v1/courses/${courseId}/assignments?per_page=50`;
  for (let page = 1; assignmentsUrl; page++) {
    if (page > MAX_ASSIGNMENT_PAGES) {
      throw new Error(`This course has more than ${assignments.length} assignments. The full-course audit cannot read that many. Audit the assignment pages one at a time.`);
    }
    const assignRes = await canvasGet(fetchImpl, assignmentsUrl);
    if (!assignRes.ok) {
      throw new Error(`idstack cannot get the Canvas assignments (${assignRes.status}).`);
    }
    const assignJson = await assignRes.json();
    assignments.push(...assignJson.map((a) => ({
      title: a.name || 'Untitled Assignment',
      description: stripHtml(a.description || '').slice(0, 1000),
      points: a.points_possible || 0,
      dueAt: a.due_at || null
    })));
    const next = /<([^>]+)>;\s*rel="next"/.exec(assignRes.headers.get('Link') || '');
    assignmentsUrl = next ? validateNextAssignmentsUrl(next[1], origin, courseId) : null;
  }

  return {
    title: courseJson.name || courseJson.course_code || 'Canvas Course',
    syllabus: stripHtml(courseJson.syllabus_body || ''),
    assignments
  };
}
