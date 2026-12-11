# Spec Compliance: A cancellation is classified by its cause, and each cause is probed

**Date**: 2026-12-11
**Lesson**: When one host callback ends pending work for several causes (a document destroyed, aborted by stop(), aborted by a navigation, document.open()), the browsers may answer each cause differently. Probe every cause, not only the one the failing test names, and give the callback the cause.

**Why**: HTML puts every one of these through "abort a document" step 2 ("Cancel any instances of the fetch algorithm in the context of document, discarding any tasks queued for them"), so the spec's answer is the same for all of them: a pending import() never settles. The browsers do not follow that for an aborted live document, and they do not agree with one another on a destroyed one. Crane's module loader called one `gone` callback for every cancellation, and that callback rejected the import with undefined. That was Firefox's answer for a removed frame, and no browser's answer for anything else.

**What Happened**: GH #250's Crane test said a removed frame's pending import() must never settle. Crane rejected it. A probe of that subtest alone showed a 1-2 split (Chrome never settles; Firefox and Safari reject), and the first recommendation was to keep the rejection. Probing the neighbouring causes changed the picture:

| cause | Chrome 157 | Firefox 161 | Safari (WebKit 22625) |
|---|---|---|---|
| frame removed | never | rejects with undefined | rejects with a TypeError |
| navigated away | never | TypeError | TypeError |
| window.stop() | TypeError | TypeError | TypeError |
| document.open() during a navigation | TypeError | TypeError | TypeError |
| document.open() with no navigation | loads | loads | loads |

On removal the two browsers that reject do not reject with the same value, so the golden-rule-2 mechanism test fails and the spec decides (never settle). On every abort of a live document the browsers reject with a TypeError (all three, or a two-browser majority for navigation).

**Fix**: The loader's `Graph.cancel` takes a reason: `.aborted` from `abortPrepared` (the live document's abort: stop(), document.open()'s "stop loading", and the abort of the document a navigation leaves), and `.destroyed` for every other end. `Client.aborted` is optional and is called for `.aborted`, so other clients keep their single `gone` callback. For import(), `.destroyed` calls the new protocol operation `engine.discardDynamicImport`, which releases the request's context and resolver without settling (Blink's detached ScriptPromiseResolver). `.aborted` rejects with a TypeError, as a failed fetch does.

**Takeaway**: **Before ruling on one cause of a cancellation, probe every path that reaches the same callback: the browsers' answer can differ by cause even where the spec's does not, and a single callback has to be told which cause it is handling.**
