# Architecture: A clock that arms on demand must count a failed arm as pending work

**Date**: 2026-12-17
**Lesson**: When a scheduler arms a timer only when asked, and the arm itself allocates, an out-of-memory failure leaves work waiting with no wake-up; the loop must count "has work, could not arm" as pending work and retry, or it idles for good.

**Why**: On demand means the only wake-up is the one the last request made. Browsers make a frame request a flag on a long-lived source (Blink's needs_begin_main_frame_, Gecko's refresh-driver timer, WebKit's display link) and abort the process when an allocation fails, so they never meet a failed arm. Crane fails an allocation and goes on, so every "catch return" on an arming path is a stall: the work is still in the map, nothing is coming for it, and the loop's "is there work?" answers no.

**What Happened**: GitHub #574. The frame clock (src/browser/rendering.zig) armed its timer in schedule() and queued the rendering task when it fired; both allocate. Out of memory either one left `timer_id` and `rendering_task` null with an animation frame callback in the map; the comment said "a later request retries", and nothing did. EventLoop.hasPendingWork counted only timers and tasks, so the loop idled, and a page whose only work was a requestAnimationFrame loop stopped for good. The long-frame OOM sweep (#558) showed it in 1,184 of 1,399 ResizeObserver rounds and 130 of 181 IntersectionObserver rounds; a probe frame in the test had been hiding it.

**Fix**:
1. One predicate for "this clock would arm": `waitsToArm` (work that may render, no timer, no rendering task, no turn in progress) is what schedule() arms on, so the retry and the arm cannot drift.
2. The loop asks it: hasPendingWork counts a clock that waits to arm, each turn arms it again (deliverPassedOpportunities), and a turn waits no longer than the clock's next refresh moment for it - one try per refresh interval, never a spin.
3. Work that waits without a timer by design (a hidden or back/forward-cached page) is excluded by the same predicate, so it is never pending work.
4. Pin both sides: a sweep (fail-from and fail-once) over the arm with "callback waiting and loop idle" as the failure, a case where memory stays out that counts turns over a fixed span, and a settled loop whose waits must be unchanged.
5. Expect the out-of-memory sweeps to change: a round that turns "until no pending work" under a FailingAllocator (fail from i on) now waits out its bound whenever the clock stalls, because the failure never ends. iframe_policy_container_oom_test's contentWindow sweep went from 7.4 s to 139.7 s on Linux and timed out at 300 s on a loaded Mac. The fix is test-side and shared: tests/html/oom_round.zig `roundDone` (no pending work, or the failure still armed and nothing pending but a clock waiting to arm, read through EventLoop.hasPendingWorkBesidesArming). Diff every test's duration against main's (the launcher's jsonl) to find them, rather than grepping.

**Takeaway**: **An on-demand wake-up that can fail to arm is lost work unless "has work, could not arm" is itself pending work the loop retries - grep every `catch return` on an arming path.**
