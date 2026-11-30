# Spec Compliance: An idle period that starts before a coming frame hands the idle task to that frame

**Date**: 2026-11-29
**Lesson**: An idle callback that runs while a rendering opportunity is pending ends its task with that frame still coming, so Long Animation Frames keeps its long frame open into the rendering update and queues it to the nearest same-origin root, not to the task's document. Blink starts no idle period between a frame being asked for and that frame, so Chrome-only tests encode that order.

**Why**: requestIdleCallback's "start an idle period" step 1 leaves the delay to the user agent. Blink's idle periods follow the compositor: WillBeginFrame ends any idle period; DidCommitFrameToCompositor starts a short one that lasts until the next frame is expected, behind a fence (only idle tasks posted before it run in it); BeginFrameNotExpectedSoon starts long ones (chromium/src d5f4b92e2a5f, main_thread_scheduler_impl.cc, idle_helper.cc). LoAF's "record task end time" step 8 then ends the frame with the task only when no rendering update is coming, both in the spec and in Blink's AnimationFrameTimingMonitor::OnMainThreadTaskCompleted (RequestedMainFramePending).

**What Happened**: long-animation-frame/loaf-script-window-attribution.html's ancestor and sibling subtests flipped on main for weeks (production 14/20 and 18/20 failing alone; four lanes needed a ruling). A new iframe's load event steps run the parent's load handler, which asks for the idle callback, and only then ask for the frame that reveals the iframe's document. Crane started an idle period on the next turn whenever the next refresh was a millisecond or more away. A probe copy of the subtests recorded the same signature in every failure in both runners: callback 0.1-1.1 ms after the load, 1-16 ms left (a frame pending), the entry in the top's timeline with renderStart > 0. The bug-finding runner was believed stable, but it failed the upstream file 3 times in 40 and the probe page 20 of 20. Headless Chrome 157 ran the frame first 12 of 12 times, and its entries went to the iframe with renderStart 0. Firefox 161 ran the idle callback first 11 of 12 times. Safari ships no requestIdleCallback. The user ruled for Chrome's order ([ruling idleattr1-1]).

**Fix**: src/browser/event_loop.zig `idleRequestsAllowed`, the one place the order is decided:
1. With no frame coming, every waiting window may start an idle period (Blink's long idle period).
2. In the short window after a rendering update, up to the next refresh moment, only the windows that asked before that update ended may start one (Blink's fence).
3. Otherwise none starts until the coming frame has run. `idleWaitMs` and `nextWakeUpNs` then add no wake-up of their own, because the frame timer is the wake.

Tests: tests/html/idleattr1_idle_after_frame_test.zig, on a virtual clock 5 ms past a refresh moment, so the rule decides the order and timing cannot.

**Takeaway**: **When a test reads where a long frame was attributed, the order of idle periods against pending frames decides it. Copy the shipping browser's whole idle state machine, including the fence, rather than a "no runnable task" rule, and pin the order on a virtual clock.**
