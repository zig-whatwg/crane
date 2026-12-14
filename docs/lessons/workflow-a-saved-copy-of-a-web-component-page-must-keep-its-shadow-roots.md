# Workflow: A saved copy of a web-component page must keep its shadow roots

**Date**: 2026-12-13
**Lesson**: To measure style work on a page built from web components, save it with its shadow trees serialized as declarative shadow roots (`getHTML({ shadowRoots })`) and each tree's adopted and linked sheets inlined, or the copy drops exactly the work you came to measure.

**Why**: A static copy made from `outerHTML` (or a clone with the scripts removed) has no shadow roots: they are created by script, and the scripts are gone. On rottentomatoes.com that drops 3,773 shadow trees, their 3,806 `<style>` elements and 19,723 of the page's 23,106 elements, along with every per-scope cost (GH #436's freshness and @property walks scale with the number of scopes).

**What Happened**: Earlier measurements used a saver that clones `document.documentElement`, removes scripts and inlines the document's sheets into one `<style>` (espn, nytimes). That is fine for pages whose content lives in the document tree. For #436, whose cost is per shadow scope, the same saver would have produced a page with none of the scopes.

**Fix**: `tmp/load119/rt/save_shadow.mjs` (copied into wpt-results/lanes/load119/rt436-d68c4995f/):
1. Load the page in headless Chrome and wait for it to settle.
2. Collect every open shadow root recursively: `for (const e of n.querySelectorAll('*')) if (e.shadowRoot) ...`. CDP `DOM.getDocument({ depth: -1, pierce: true })` counts the closed and user-agent roots as a check.
3. Per root, replace `<link rel=stylesheet>` with a `<style>` holding its rules, prepend its `adoptedStyleSheets`' rules as a `<style>`, and remove scripts.
4. Inline the document's sheets as before, then serialize with `'<!doctype html><html>' + document.documentElement.getHTML({ shadowRoots: roots }) + '</html>'`.
5. Print a census (open roots, roots with sheets, style/link/adopted counts, hosts by tag) beside the save, and check the loaded copy reports the same root count.

**Takeaway**: **Before measuring on a saved copy, count what the live page has that the copy might not (shadow roots, adopted sheets, iframes) and check the copy has it too; a web-component page needs `getHTML({ shadowRoots })`, not `outerHTML`.** Closed shadow roots cannot be serialized this way, so say how many the census found.
