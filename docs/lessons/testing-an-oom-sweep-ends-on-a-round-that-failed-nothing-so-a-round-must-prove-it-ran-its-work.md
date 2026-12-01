# Testing: An out-of-memory sweep ends on a round that failed nothing, so a round must prove it ran its work

**Date**: 2026-11-30
**Lesson**: An allocation-failure sweep stops at the first round that induces no failure ("past the work's last allocation"). That end condition is only true if the round actually ran the work. A round bounded by wall time, or work that silently did nothing, also fails nothing, and the sweep then ends early and passes without testing anything.

**Why**: The four tests/html sweeps (bindfix2_observer_delivery_oom, nav2_failed_navigation_active_document, navigable_failed_commit_oom, v8up_abandoned_navigation) armed the FailingAllocator, ran `runEventLoopBlocking(50)` and took `!has_induced_failure` as the end. `runEventLoopBlocking` never returns a task's failure (runOnceBlocking is not `try`d), so the round was exactly 50 ms of wall time.

**What Happened**: Lane flakes4's loaded macOS gate failed bindfix2's IntersectionObserver sweep: "the sweep ended after 2 rounds". The observer's rendering update had not run within round 2's 50 ms (queue 92). Making each round run until its work had run (tests/html/oom_round.zig), and making a round that failed nothing prove its work ran, exposed a second, silent case. navigable_failed_commit_oom's javascript: sweep recovered its frame through a data: URL, whose document is opaque. Every later javascript: URL into it was cross-origin, and "navigate to a javascript: URL" step 4 returns for that. So round 0 failed nothing and the sweep ended there, in every run, since it was written: "round 0 failed nothing and did not navigate either". Recovering through about:blank, which takes the page's origin, made it sweep.

**Fix**:
1. A round runs until its failure was induced or the loop has nothing left to do (`oom_round.run`: hasPendingWork counts timers, the frame clock's frame and fetches), never a fixed turn.
2. A round that failed nothing ends the sweep only after the sweep checks that the work ran: one more delivery, a new document. Otherwise it returns error.RoundRanNothing.
3. The same files' other 50 ms turns and 40 x 50 ms condition loops settle the loop instead (tests/AGENTS.md "Wait for asynchronous work, never for wall time").

**Takeaway**: **"Nothing failed" means "past the end" only if the round did its work: give every sweep a check that a no-failure round ran the work, and never bound a round by wall time.**
