# Architecture: A step that only reports asks for its own kind of frame

**Date**: 2026-11-29
**Lesson**: When a rendering step only reports something (Event Timing's "dispatch pending Event Timing entries"), and nothing on screen needs to change, do not make it ask for a whole rendering update through `requestFrame`. Give it a request of its own kind, one that no "rendering update coming" predicate counts.

**Why**: A browser's compositor makes frames whether or not script changed anything, so a step inside update the rendering always gets its turn. Crane renders only when a document asks, and an armed frame clock is also what tells Long Animation Frames that "the user agent believes that updating the rendering ... would have" a visible effect (§3.2.1 record task end time step 7: `frameArmed`, `renderingExpected`). A step that asks through `requestFrame` just to get its turn makes every task in front of the frame report a rendering update coming. For example, an input with a long listener and no visible effect then left its LoAF frame open into a rendering update that Chrome would not report, and the entry was queued to the wrong document.

**What Happened**: Lane bindfix2 batch 2 implemented Event Timing. Its pending entries asked for a frame with `update_the_rendering.requestFrame`, and tests/html/loaf1_input_task_test.zig then failed: "iframe expects a render: move yes, down yes, up yes; entry in iframe no, in parent yes", where the expected answers were no, no, no. Every pointer event is an Event Timing type, so even the move armed a frame. [ruling bindfix2-7] chose option B. Chrome reports the same entries from presentation feedback: `WebFrameWidgetImpl::NotifySwapAndPresentationTime` calls `cc::LayerTreeHost::QueueSwapPromise`, and a frame with no update breaks that promise (`ReportTimeSwapPromise::DidNotSwap`, COMMIT_NO_UPDATE), which posts the report to the main thread. So in Chrome the report never becomes a visible rendering update either.

**Fix**:
1. `update_the_rendering.requestEventTimingDispatch` and `Loop.request_event_timing_dispatch`. rendering.zig marks such a request `FrameRequest.event_timing_only`, and any other request for the same document makes it a whole one.
2. `nextRenderDeadline` returns null while only such requests are armed, so `frameArmed`/`renderingExpected` read no rendering update coming. The loop's timers still wake it.
3. `frameTimerFired` runs `dispatchEventTimingOnly` in the frame clock's own task. That covers the tab's documents in update the rendering's order and runs no other step. It queues no rendering task, so `rendering_queued` never counts it.
4. Tests: a click with no visible effect is dispatched while `renderingExpected` stays false; an open LoAF frame survives the opportunity (only a whole update's steps 20-21 end one); and a listener's requestAnimationFrame still gets a whole update.

**Takeaway**: **"Give me a turn" and "something will change on screen" are different requests. A step that only reports asks for its own kind of opportunity, one no visible-update predicate counts, or every task before it misreports a coming frame.**
