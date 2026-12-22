---
paths:
  - "evidence/**"
  - "docs/index.html"
  - "docs/og-template.html"
  - "extension/shared/**"
  - "extension/background/parser-helper.js"
  - "test/*evidence*"
  - "test/*citation*"
  - "test/*references*"
---

# Evidence references

Editing `evidence/references.md`:
- Add each new reference with the next free number in its domain. Never renumber or reuse a number. A removed reference keeps its number retired.
- Write each entry as `- [Code-N] Authors (YYYY). Title. *Venue*. doi:10.x/y. Tn`. The identifier goes before the tier, because every parser reads the tier at the end of the line. Use `isbn:` for a book, and `url:` only for a standard or an ERIC record (`check-references.py` has the host list). Write the year that Crossref gives (online or print), and a title that is the start of the Crossref title.
- Before you merge a new or changed entry, run `python3 test/verify-references.py .` (network). It must exit 0.
- Give a tier from the study design, not from the word "meta-analysis": T1 is an RCT, or a meta-analysis of intervention studies with learning outcome measures. A meta-analysis that pools correlations or test data is T3. It shows an association, not that a design change causes learning.
- When a tier changes, update every `[Code-N] [Tn]` that cites it, then run `scripts/idstack-gen-skills`. If a grouped citation (`[A] [B] [T1]`) now has mixed tiers, split it (`[A] [T1] [B] [T2]`).
- `check-citation-tiers.py` does not scan `extension/`. `test/test-evidence-labels.mjs` (run by `test-extension.sh`) checks the codes and tiers in `extension/shared/prompts.js`, `extension/background/parser-helper.js` (the demo findings) and `extension/shared/evidence-base.js`.
- The landing page and the share card give no number of studies, and `check-doc-accuracy.py` fails on one. `docs/og-image.png` is a screenshot of `docs/og-template.html`: after you change the template, render the image again with the command in its header comment. The README evidence table has a hand-typed tier range for each of 7 domains, and no count of studies. `check-evidence-cards.py` checks only the per-domain cards: the per-tier counts in `data-tiers` (and their sum), the shares in the bar's `aria-label` and the tier range. When a domain gains a reference, update its `data-tiers`, `aria-label`, bar width and segment widths.
- `test/mutation-test.sh` quotes literal citation lines and needs one card tier range that is unique on the page (case 18). Cases 18b and 18c quote card `data-tiers` and `aria-label` values. After changing tiers, grep it for the old strings.
- The Consensus MCP server, if connected, can verify references and find newer ones. Run at most 3 searches at a time. idstack itself has no Consensus integration.
