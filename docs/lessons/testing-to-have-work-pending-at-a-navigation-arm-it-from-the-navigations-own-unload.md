# Testing: To have work pending when a navigation replaces a page, arm it from the navigation's own unload

**Date**: 2026-11-30
**Lesson**: A test that proves "what was pending when the page was replaced never runs afterwards" must make sure the work is still pending at the replacement. A timer armed N ms earlier only assumes the host reaches the replacement within N ms. Arm it from the old page's `pagehide` (or `unload`) listener instead. The replacing navigation runs that listener in the old realm, and no task of the old page runs after it.

**Why**: Wall time is not the test's to spend. On a loaded or starved host, loading page one and starting the replacement can take longer than any fixed delay. The timer then fires, legitimately, before the replacement, and the test fails as if the old Window's timers had leaked into the new one.

**What Happened**: tests/html/nw1_new_window_per_load_test.zig "a load that replaces a loaded page gives it a new Window behind the same WindowProxy" armed `setTimeout(() => { window.name = 'page one timer'; }, 400)` as page one loaded, replaced the page, waited 600 ms and expected `window.name` to be "". In rejprom1's fully loaded Linux gate it failed three times in a row with "page one timer" (queue 88). window.name is the browsing context's name, so a timer that fired before the replacement left its mark on the next page. It passed 3/3 alone.

**Fix**: Page one's `pagehide` listener arms a 0 ms timer and appends `armed;` to window.name. That proves the timer exists, because setTimeout returned an id. The test then settles the loop (tests/html/loop_settle.zig: a pending timer is pending work, so a surviving timer would run) and expects exactly `armed;`. There is no time bound left, and a timer that outlived its Window would still show as `armed;page one timer;`. Measured on server1 with the test's CPU shared with busy loops: main's test failed 1 of 20 runs at 8 loops and 5 of 5 at 32; the fixed test passed 50 of 50 at each.

**Takeaway**: **When a test needs something pending at an event, create it at that event, not a fixed time before it. Record that it was created, so the test cannot pass because nothing was ever armed.**
