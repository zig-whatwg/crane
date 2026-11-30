# Architecture: A spec assertion holds by its callers' order - wrap only the step it names

**Date**: 2026-11-28
**Lesson**: When a spec asserts a stack or state is empty at a point (Long Animation Frames: "the style and layout stack is empty" when a frame is reported), list the callers' order that keeps it before wiring a begin/end pair, and never turn the assertion into clean-up to get a test past it.

**Why**: Long Animation Frames pushes "script" onto a frame's style and layout stack at every script entry point and pops it at the microtask checkpoint; "begin/end style recalculation" push and pop "style". The assertions in "record rendering time" step 4, "queue a long animation frame entry" step 1, "finish the pending script" step 5 and "end style or layout work" step 5 hold only because every push is matched before the next one of those points runs. A begin/end pair around more than the step the spec names can enclose an entry point that nothing finishes in time.

**What Happened**: Lane loaf1's red run disabled the checkpoint's "record timing info for microtask checkpoint" step so the new tests would fail; with no pending script ever finished, the task's end reported a frame with "script" still on the stack and the assertion panicked. The first reaction - make the queue drop a leftover pending script - was the wrong one: it would have hidden every real break of the invariant (the integrator caught it). Re-reading the callers to prove the invariant found a real break: the rendering update's style step had been wrapped whole (dom.update_the_rendering styleAndLayout), and that step also commits pending animations, which resolves their ready promises - a WebIDL "resolve a promise", a script entry point, with no microtask checkpoint before step 20. The spec has the same gap; Chrome, the only shipper, opens no promise resolver entry point in the rendering phase (animation_frame_timing_monitor.cc WillHandlePromise: only kProcessingTask or kPendingFrame).

**Fix**:
1. Keep the spec's assertions as assertions (std.debug.assert also panics in ReleaseSafe).
2. Write down the order that keeps each one: the task, its checkpoint, then "record task end time" (event_loop.runTask); rendering steps 20-21 after the checkpoint that follows the animation frame callbacks.
3. Wrap only the work the spec names: begin/end style recalculation around the recalculation (dom.style.engine recalculateStyles), not around the step that also commits animations.
4. Where the spec itself leaves the invariant open, take the shipping browser's rule (no promise entry point during the rendering update) and pin it with a test that would trip the assertion without it.

**Takeaway**: **An assertion that fails only in a stubbed red run still names an invariant: prove it from the callers' order, wrap only the step the spec names, and fix what breaks it - never relax the assertion.**
