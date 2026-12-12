# Debugging: A load that never fires - check whether a queued load was dropped

**Date**: 2026-12-12
**Lesson**: When a page reaches DOMContentLoaded but never fires load, trace what holds the load-event delay over time and whether a load task was queued and then dropped. A re-check between "the end" queueing the load and its task running lets any task that runs in between starve the load. Decide such a re-check mechanism by mechanism: probe each kind of last delayer in Chrome and Firefox.

**Why**: HTML "the end" step 11 queues a task that fires load with no condition. Crane's load task looked at the delay again when it ran (lane nav2's H-NAV2-DOC-LOAD-RECHECK) and dropped the load if anything delayed it. Crane runs a 0 ms timer armed in a task before a task queued earlier in that same task: timers fire in step 4 of the turn, queued tasks in the next turn's drain. So on a page whose timers keep inserting ad scripts and images, the load was dropped at every attempt.

**What Happened**: nytimes.com never fired load within 60 s in 5 of 12 Crane runs, and in 0 of 12 Chrome runs (GitHub #119, lane nyt1). The `load_delay` trace of the main document showed the sequence: "the end queues load (step 9)" at DCL+0.5 s, after a style sheet stopped delaying. Then came a 30-52 ms timer task. Then "the end waits (step 8): asap=3 scripts=true", and load came 1.5-3.2 s later or never. One more trace line in the re-check branch named it firing.

A local probe split the cases by the last delayer. Each page's last delayer had a load handler that arms setTimeout(0), and the timer inserts a 1 s script:
- image or style sheet: Chrome 157 and Firefox 161 fire load before the timer runs;
- async script: Chrome waits for the late script, Firefox does not;
- iframe: all three fire first.

The engine code matches. Blink checks inside a resource's end and fires load in that call (ResourceLoadObserverForFrame::DidFinishLoading -> Document::CheckCompleted). It posts a re-check only when a load-event-delay count is released (ScriptRunner -> DecrementLoadEventDelayCount -> CheckLoadEventSoon). WebKit's decrementLoadEventDelayCount starts a 0 s timer that checks again. So the fix keeps the re-check only for a load queued at a script's end ([ruling nyt1-2]). The re-check's original reason, a frame a DOMContentLoaded handler inserts, had gone away when DOMContentLoaded became synchronous and the first check moved after its listeners.

**Fix**:
1. Trace the document's delay terms (count, ASAP lists, scripts, frames, sheets, media) at every change after DCL, and look for "queues load" followed by "waits".
2. Put a trace line in every branch that can drop or defer a queued load before calling it the cause.
3. Probe the browsers with one page per kind of last delayer (image, style sheet, async script, frame). Have its load handler arm a 0 ms timer that inserts a slow script, and log the order of the window's load and the script's load.
4. Decide per mechanism (golden rule 2). Keep a Crane test per mechanism: a red for the kinds the browsers fire on, and a pin for the kind they re-check.

**Takeaway**: **"Load never fires" can be a load that was queued and then dropped. Trace the delay terms and every drop branch, and decide re-checks by what ended the delay, because the browsers differ by mechanism.**
