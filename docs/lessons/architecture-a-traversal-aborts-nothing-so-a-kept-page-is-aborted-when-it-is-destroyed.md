# Architecture: A traversal aborts nothing, so a kept page must be aborted when it is destroyed

**Date**: 2026-11-30
**Lesson**: Crane's "destroy a document" (`document_lifecycle.destroy`) does not run HTML's step 2, "abort a document": every caller calls `document_fetches.abortAll` first. Two back/forward cache paths did not, and a page that a traversal left - which nothing had aborted - kept a fetch owner's record past its realm's end.

**Why**: A fetch owner's records live in its realm's object lists (`runtime.ContextData.objects`), and the realm's end does not free them: a retired realm keeps its lists until its agent ends, which frees the storage and leaks whatever is still listed. Each record ends in one of three ways:
- it finishes;
- its document is aborted (`document_fetches.abort`, the navigation's "abort a document");
- its realm is discarded (`document_fetches.abortAll`).

A navigation aborts the page it leaves (HTML navigate step 24.3). A traversal does not: HTML "apply the history step" has no "abort a document". So a page that history.back() put in the cache still carried every fetch owner's records. Owners with a bfcache store step (XMLHttpRequest, fetch(), WebSocket) end theirs at unload step 18. Those whose wait is a document task lose it with "destroy a document" step 5. html.icon_loading's default /favicon.ico waiting for the first idle point after load (ruling icon2-8) is neither. Only the abort ends it.

**What Happened**: Lane icon2's A/B #3 bug-finding run printed `heap leak: 1 block(s) of 96 B alive at the Browser's end: made at ...`, an IconLoad from `onDocumentLoaded`, in about 1 full run of 3. The leak came from the Browser that ran shard 3's files 1-188. Its warning directly follows that shard's TIMEOUT restart, and the shard journal lists those files. fetch/fetch-later/activate-after.https.window.js is the one bfcache user among them: its noopener popup is navigated away and sent back "so that BFCache will work". When the back came before the page's first idle point, the cache kept the page with its icon load waiting. `evictKeptPage` (HTMLIFrameElement.zig) destroyed the document and ended the realm with no abort, unlike its siblings `destroyKeptDocument`, `destroyKeptDocumentAndRealm` and `destroyKeptFrames`. `destroyKeptTree` had the same gap.

**Fix**: [ruling icon2-10]. `evictKeptPage` and `destroyKeptTree` call `dom_module.document_fetches.abortAll` before `document_lifecycle.destroy`, as their siblings do. The red test is tests/html/icon1_icon_fetch_test.zig, "a page the back/forward cache keeps while its default /favicon.ico waits for its idle point lets its icon load go when the cache evicts it". A noopener popup goes /a.html -> /b.html, whose posted-message chain holds its idle point off, then history.back(), then `back_forward_cache.evictAllIn`. Before the fix it failed with "expected 0, found 1" and the A/B's exact heap-leak lines.

**Takeaway**: **A wait that only an abort can end leaks wherever a teardown skips the abort. Before adding one to a fetch owner, list every path that destroys a document or ends a realm, the back/forward cache's included, and check each one aborts or discards it. Prefer a wait that is a document task, which "destroy a document" removes by itself.**
