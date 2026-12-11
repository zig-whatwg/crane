# Architecture: A fallback that "continues with less" must still reach the step that gives its result an owner

**Date**: 2026-12-10
**Lesson**: A failure path that keeps a partial result instead of failing must still run the step that hands that result to its owner. If it returns before that step, the result has no owner, and any caller that ignores the return value leaks it.

**Why**: Out-of-memory fallbacks are often written as "degrade and go on": return what was built so far. That return is not a commit. Ownership passes at one specific step, for example "set it as the browsing context's active document", and code after an early return never runs it.

**What Happened**: HTMLIFrameElement's `createDocumentForIframe` makes the initial about:blank document, then its html, head and body. A failed `createElement` or `appendChild` returned the bare document ("continue with empty document"), before `setActiveDocument` and `window_globals.setDocument`, the steps that give the document to its browsing context and Window. Every caller of the create-document callback ignores the return value. The host page's caller then found no active document and failed the page. Each such failure left the document node, its internal state blocks, its origin record and its strings in the Browser's heap (lane rfail1, GH #313: step 29 of the Browser.init sweep).

**Fix**: There is no partial commit. HTML "create a new browsing context and document" cannot fail: step 19 populates the document with html/head/body and step 20 makes it active. So in Crane, a failure before those steps finish undoes everything. `abandonInitialDocument` reads which of the elements made have no parent, frees those (each subtree goes with its root), then frees the document (`dom.node_creation.destroyUninserted`), and returns null. That is the path the function's registry failure already took, and the sweep showed that path leaves nothing.

**Takeaway**: **Before writing "continue with what we have", find the step that gives the result its owner. Either the fallback still reaches that step, or it undoes what it made: returning a partial result to a caller that may drop it is a leak.**
