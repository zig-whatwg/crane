# Testing: A give-up on the whole wait for work done at the host's speed is a time bound - restart it on progress

**Date**: 2026-12-18
**Lesson**: When a test waits for a page (or any loop) to reach a count of work, give up on the count's progress, never on the length of the whole wait: restart the give-up each time the count grows, so only a loop that stopped working fails.

**Why**: How fast a busy page counts its work is the host's speed. A 30 s give-up on the whole wait for "40 pages of an infinite scroll" is a claim that the host does 40 pages in 30 s - an upper bound on time by another name, which tests/AGENTS.md forbids. A give-up that restarts on progress keeps its only job, turning a hang (a page that stopped) into a failure, and asks nothing of the host's speed.

**What Happened**: GH #605. busynav1 'busy page 2' waits for /feed.html, an IntersectionObserver infinite scroll whose every page fetches a page of text and 25 images, to count 40 pages (`window.n >= 40`), then navigates away. A macOS gate at load 8 failed it with error.PageNeverBusy. A scratch trace printed `window.n` at the give-up: on a Linux host starved to 2 CPUs beside 8 busy loops, n was 38 at 30.8 s in both failures (2 of 84 runs) - still growing. On macOS at background QoS beside 8 busy loops it failed every round. The same failures also printed `invoking an intersection observer's callback failed: OperationFailed`, which looked like the cause (a callback that fails stops the feed); its place in the output - after the give-up's own line - put it in the test's teardown, where `BrowserHost.stop` aborts whatever script runs (see the trace in the lane's evidence).

**Fix**: `untilWork` reads `window.n` each round; when it grew, the give-up starts again; only `guard_ms` with no growth is error.PageStoppedWorking. Busy pages 1, 2 and 4 share the helper. A sabotaged feed that stops after a few pages still fails it, by name.

**Takeaway**: **A count of work done at the host's speed has no deadline: give up when the count stops moving, not when the clock runs out.**
