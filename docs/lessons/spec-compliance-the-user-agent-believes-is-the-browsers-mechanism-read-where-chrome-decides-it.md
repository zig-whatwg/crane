# Spec Compliance: "If the user agent believes" - read where the shipping browser decides it before changing Crane's answer

**Date**: 2026-11-28
**Lesson**: When a spec step leaves a decision to the user agent ("if the user agent believes that updating the rendering ... would have no visible effect"), find the browser code that makes the decision before re-reading the spec text more literally: a mismatch with the browser is usually an input Crane gets wrong, not a reading it gets wrong.

**Why**: Long Animation Frames' "record task end time" step 8 asks about "document's node navigable". Lane loaf1 first planned to answer it per navigable (an iframe's task ignores a frame armed for its parent), which reads the text closely. Chrome, the one shipper, asks its local root widget whether a main frame is pending (AnimationFrameTimingMonitor::OnTaskCompleted, client_->RequestedMainFramePending()) - the same loop-wide answer Crane already gave. Chrome passes the tests only because it requests a main frame just for an update with a visible effect; Crane's rendering watch asks for a frame on any mutation. Answering per navigable would have hidden the over-request (a CPU cost on every page) instead of fixing it.

**What Happened**: The per-navigable change was written, then set aside the same hour: the Blink read showed the mechanism, the integrator ruled to follow Chrome and fix the root cause (queue item frame-overrequest), and the diagnostic red showed the iframe tests were not even caused by an armed frame (the no-layout hit test was).

**Fix**:
1. For an implementation-defined condition, cite the shipping browser's function that decides it.
2. If Crane's answer differs, find which input differs (here: when a frame is requested), and fix that, or queue it.
3. Change the answer itself only when the browser does.

**Takeaway**: **"The user agent believes" is the browser's mechanism, not a reading to tighten: cite where Chrome decides it, and fix the input Crane gets wrong.**
