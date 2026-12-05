# Debugging: Prove each cause of a real-site gap with a causal preload, on main's build

**Date**: 2026-12-05
**Lesson**: A real site that renders a fraction of Chrome's page usually has several causes at once; split them by injecting one preload per hypothesis over CDP (keep an object alive, fake one geometry read, force one observer's answer) in Crane and in Chrome, and measure on a console built from main, not on the nightly the report came from.

**Why**: A whole-page symptom ("23 characters of body text, no JavaScript errors") hides its mechanisms: one engine bug can mask another, a geometry gap looks like an engine bug, and a nightly can predate the fix. Reading a multi-megabyte minified bundle finds candidates; only a preload that changes exactly one input tells which candidate is a cause.

**What Happened**: GitHub #123, youtube.com on nightly 11515eab1, compared with headless Chrome 157 over CDP (same URL, same viewport, same eval):
1. The yt-guide-manager's `guidePersistentAndVisible` stayed undefined: its debounced job runs on Polymer's microtask queue, a MutationObserver on a detached Text node with no reference kept. A 15-line page showed the nightly losing that observer after allocation pressure (fired 1, Chrome 2). Preload "keep every MutationObserver in an array": the guide came back. Main already had the fix (#112, worlds2, merged after the nightly); a release console built from main printed fired 2. The red test went to a tree before the fix.
2. The rich grid's nudge: Chrome with a preload zeroing `clientWidth`/`offsetWidth`/`getBoundingClientRect` showed the same empty grid (693 characters of innerHTML in both). Crane with MOs kept plus a fake `Element.clientWidth` alone rendered Chrome's page exactly; fake `offsetWidth` or `getBoundingClientRect` alone did not. Cause: `refreshGridLayout()` returns early while `clientWidth` is 0 - geometry, 0.2.
3. On main, the search page's guide was still missing in half the runs. Keeping MOs alive did not help (hypothesis disproved). Chrome with every IntersectionObserver entry forced intersecting loaded 30 continuations and still rendered the guide (the "continuations starve it" hypothesis disproved for Chrome). Measuring the loop inside Crane did it: setTimeout(0) ran after 1.5-2.6 s and requestIdleCallback never fired, because Crane's stand-in IntersectionObserver geometry reports every target intersecting and the page loads continuation after continuation. Preload "IO answers not intersecting": 0 continuations, every scheduler priority within milliseconds, the guide 4/4.

**Fix**: For a partial real-site render:
1. Run the same eval in Chrome and Crane over CDP (`Page.addScriptToEvaluateOnNewDocument` takes the preload in both) and diff element counts, data, requests and the app's own state objects.
2. Name a hypothesis per difference, write the one-input preload for it, and run it in both engines a few times (GC- and load-dependent causes are intermittent).
3. Before calling any cause a Crane bug, build main's release console and re-measure: `git merge-base --is-ancestor <fix> <nightly>` tells whether the nightly had a candidate fix.
4. Geometry causes (a preload that fakes one read fixes it) go to the approximate-geometry work; record the read that mattered.

**Takeaway**: **Split a real site's partial render into causes with one-input preloads run in both Crane and Chrome, and measure on main's own build: the nightly may predate the fix, and a geometry stand-in can masquerade as an engine bug.**
