# Spec Compliance: An optional step every browser takes is not optional

**Date**: 2026-12-05
**Lesson**: When an algorithm says "optionally" and all three browsers take the step, Crane must take it too. A code read that finds Crane follows every required step can still miss that step. Run a cross-browser test before you conclude that Crane matches.

**Why**: Golden rule 2 decides between the spec text and the browsers, and an optional step is spec text that leaves the choice to the user agent. When the browsers all choose one way, there is no choice left. An optional step also keys on inputs that the required steps never read, here the preload attribute. A review that walks only the required steps never reaches it.

**What Happened**: Queue 234 asked whether a media element whose download had stalled delays its document's load event. Lane beacon1 read HTMLMediaElement and html/media/load_state.zig and found every required clear of the delaying-the-load-event flag:
- HAVE_CURRENT_DATA;
- suspend after the whole resource;
- the dedicated failure steps;
- fatal errors.

The lane reported "no src change", and the integrator ruled on that report. The Crane test written to pin the behaviour, using the trickle pipe, had a preload="none" subtest. On the production runner it failed 10 of 10 runs: readyState was HAVE_CURRENT_DATA at load, where all three browsers showed HAVE_NOTHING. Crane never read the preload attribute: get_preload was its only use. So the resource fetch algorithm's optional step 6 substep 1 never ran. That substep is the expected behaviour "if the user agent intends to not attempt to fetch the resource until the user requests it explicitly (e.g. as a way to implement the preload attribute's none keyword)". The cost was twofold:
- every preload=none video was fetched whole;
- the page's load event was delayed until the video's data arrived.

Blink (DeferLoad), Gecko (SuspendLoad) and WebKit (a postponed prepareToPlay) all take the step. They also agree on what resumes the fetch: play(), an explicit load(), or the preload attribute leaving none.

**Fix**:
- LoadState gains a fetch_deferred phase (deferFetch, resumeFetch).
- HTMLMediaElement defers in fetchCurrent: it queues suspend and the task that stops delaying the load event.
- play() or a preload change resumes the fetch. If either comes before that task has run, the fetch starts when the task runs, as Blink's kExecuteOnStopDelayingLoadEventTask does.
- An explicit load() is never deferred, and neither is an element that will autoplay.

The Crane test pins all of it: 8 subtests, all 8 passing in Chrome and Firefox, and 6 in Safari, which delays its load event on the fetch, not on readyState.

**Takeaway**: **Before ruling "Crane already matches", run the cross-browser test. An optional spec step that all three browsers take is the spec for Crane, and only a test against the browsers shows a step Crane never took.**
