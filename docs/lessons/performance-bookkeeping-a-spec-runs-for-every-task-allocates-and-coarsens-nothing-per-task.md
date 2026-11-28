# Performance: Bookkeeping a spec runs for every task allocates and coarsens nothing per task

**Date**: 2026-11-28
**Lesson**: When a spec algorithm runs on every event-loop task (HTML 8.1.7.3's "record task start/end time" for Long Animation Frames), keep its per-task step to raw clock reads and field writes; keep the per-root state between frames, and take derived values (coarsened relative times, durations) only when something reads them.

**Why**: A step that looks cheap per call is multiplied by every task of a timer batch. Coarsening a moment in Crane is an i128 floor plus a Performance lookup per realm, and a frame that ends with its task (LoAF 3.2.1 step 7) built and freed a FrameTimingInfo and its list once per task.

**What Happened**: Lane loop1 made steps 2.4/4.4 run in production (c46d9e4a3). The cost pair read timers.set-timeout-batch at 1.212x instructions (161.5 M -> 195.7 M, tight launches). A macOS `sample` of 1000-timer batches put about 94 of the 145 frame-timing samples in Performance.relativeCoarseTimeOfRealm (3 calls per task, compiler_rt udivmod). The fix (b31278d71) kept one slot per root (a `live` flag in place of append/remove), read the cross-origin isolated capability once per slot, stored task spans as raw ns and coarsened only within 1 ms of the 50 ms threshold (coarsening moves a moment by at most 125 us). The result was 1.126x; what remains is two monotonic reads per task, which the spec requires (accepted by the integrator; a faster platform clock is its own item).

**Fix**: Profile first (`sample <pid> 5` on the release console running the workload page), then: no allocation per task (reuse capacity); nothing per task that only a later reader needs (store the inputs, compute at read); an exact shortcut where a threshold check can be decided from raw values with a proven margin, pinned by a test on both sides of it (49.9 / 50.0 / 50.1 ms).

**Takeaway**: **Per-task spec work is a hot path: write raw inputs per task, derive at read time, and keep the per-root state alive between frames.**
