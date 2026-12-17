# Spec Compliance: Run a spec step's condition where the spec puts it, and prove the fix on the failing file

**Date**: 2026-12-16
**Lesson**: A spec step whose condition reads state that a later step changes must run before that later step. A fix is proven on the failing WPT file itself, not by its unit tests alone.

**Why**: Fetch step 11 ("consume a preloaded resource") applies only if "the unsafe-request flag is not set or request's header list is empty". Steps 12 and 14 then add `Accept` and `Accept-Language`. `FetchJob.start` (src/fetch/algorithms/fetch_job.zig) ran step 11 after them, so the header list was never empty by the time step 11 looked. Every request with the unsafe-request flag failed the condition: an XMLHttpRequest's, and also a `fetch()` request's, since Crane's `Request` constructor sets the flag as the spec says. None of them ever consumed a preload, even with no author headers.

**What Happened**: GH #395, preload/preload-xhr.html.
- The first cause found was real: XHR's client copy dropped the route to the document's preloads ([the first lesson](architecture-a-field-by-field-copy-drops-every-field-added-after-it.md)). Its fix passed every unit test, both native gates, verify, the cost pair and the targeted A/B.
- But the x40 reproduction with the fixed runner still failed 40 of 40. The targeted A/B was silent because preload/ is outside the 0.1 worklist, so the A/B's list held none of it.
- Reading `FetchJob.start` in order against the spec found the second cause.
- With both fixed, the file passes 40 of 40 runs, with no added load and with every core busy. The A/B over preload/ (with `--extra-dirs`) gained 10 upstream subtests: preload-xhr.html 0 to 2, preload-error.sub.html +4 (its xhr and fetch cases) and preload-resource-match.https.html +4 (fetch() reusing a preload).

**Fix**:
1. Step 11 runs before steps 12 and 14 (`consumeDocumentResource` first in `FetchJob.start`'s spec steps), with a comment saying why the order matters.
2. A red unit test: a request with the unsafe-request flag and no author headers reaches step 11, and one with an author header does not.
3. Before calling a flake fixed, run the failing file with the fixed runner (`wpt_runner --repeat=40 --verify`, with and without `--load`). For a file outside the worklist, add its directory to the A/B with `--extra-dirs`.

**Takeaway**: **When a spec step's condition reads something a later step writes, run the steps in the spec's order and say so at the call. A green unit test proves the code you changed, not the behaviour the file tests: rerun the failing file with the fixed runner, and make sure the A/B's list holds it (`--extra-dirs` for files outside the worklist).**
