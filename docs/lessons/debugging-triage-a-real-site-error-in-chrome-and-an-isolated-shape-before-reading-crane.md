# Debugging: Triage a real-site error in Chrome, then in an isolated shape, before reading Crane

**Date**: 2026-12-05
**Lesson**: A real site's error in Crane is a Crane finding only once Chrome, loading the same page, does not throw it; record Chrome's exceptions over CDP, then cut the script's shape down to a page all three engines can run.

**Why**: A third-party script on a real site carries its own bugs, and a recursion or an "Uncaught (in promise)" in Crane looks just like an engine bug (a low stack limit, a thenable that re-enters synchronously, a binding that calls back into script). Reading Crane's promise path first costs hours and can "fix" a behaviour every browser shares.

**What Happened**: GitHub #124: nytimes.com's media.net tag (clientag.js, a Prebid.js build) threw `Uncaught (in promise) RangeError: Maximum call stack size exceeded` in Crane. The brief's candidates were Crane's stack limit, a synchronous thenable job, a Web IDL conversion re-entering script, or the script's own recursion. Measured in that order of cost:
1. Recursion depth of `function f(){d++;f()}`: Crane (V8 15.7) 10,243, Chrome 157 10,299 - not a low limit.
2. Headless Chrome 157 over CDP on the same URL for 45 s: `Runtime.exceptionThrown` recorded the same RangeError four times, frames `a@clientag.js:5:1625`, `then@clientag.js:5:1867` - the frames Crane printed.
3. The cause, read in the bundle: Prebid's GreedyPromise (libraries/greedy/greedyPromise.js) runs `then` callbacks synchronously once settled, and percentInView's `intersections()` before Prebid commit 7d8c9c3392 (#15421) woke waiters through one shared deferred, resolved and replaced per entry. When one observer callback reports target A while target B still waits, B's waiter re-subscribes to the already-resolved deferred, whose `then` calls back at once: unbounded recursion. Prebid replaced the broadcast with per-element resolvers upstream; the site's build predates it.
4. A 20-line page with that shape (a greedy thenable, an IntersectionObserver, two targets) prints `entries 2`, `ok a`, `rejected b RangeError` in Crane and Chrome 157, and `InternalError: too much recursion` in Firefox 161.

**Fix**: For a real-site error:
1. Load the URL in headless Chrome over CDP (`Target.createTarget`, `Runtime.enable`, `Page.navigate`) and keep every `Runtime.exceptionThrown` with its frames; unhandled rejections arrive there as "Uncaught (in promise)". Compare frames, not only messages.
2. Read the frames in the fetched script (same query string) and name the upstream library and revision.
3. Cut the shape to a standalone page and run it in Crane, Chrome and Firefox (Firefox prints page console lines to stdout with `devtools.console.stdout.content` set in a throwaway profile).
4. Only a difference in step 1 or 3 is a Crane finding; otherwise close with the evidence.

**Takeaway**: **Before reading Crane's code for a real site's error, load the page in Chrome over CDP and run the script's isolated shape in all three engines: an error they share is the site's, not Crane's.**
