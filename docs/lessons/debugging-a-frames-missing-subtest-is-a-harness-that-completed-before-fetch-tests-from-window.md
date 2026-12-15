# Debugging: A frame's subtest that goes MISSING is a harness that completed before fetch_tests_from_window()

**Date**: 2026-12-14
**Lesson**: testharness.js completes once the window has loaded and every test it knows of has a result, and a later `fetch_tests_from_window()` is a silent no-op. So when a test file fetches a frame's tests only after the frame's load event, a loaded host that lets the parent's own tests finish first loses the frame's subtests: they are MISSING, not failed. Trace it in a scratch copy of the page, with a ring of marks in the page's own event loop that is printed when the harness completes. No engine rebuild is needed.

**Why**: The harness has no way to know a frame is coming. `Tests.all_done` asks only for `all_loaded` (window load plus a 0 ms timer), no pending test and no running remote. A remote exists only from the `fetch_tests_from_window()` call on, and `Tests.prototype.fetch_tests_from_window` returns at once when `phase >= COMPLETE`. A file that creates its frame in `onload` and waits for the frame's load event before that call races two independent chains that no spec orders:
- the parent's own tests: here 7 testdriver round trips, each a WebDriver command;
- a cross-site frame's fetch, its parse and its scripts.

Crane's in-process WebDriver answers a round trip in about 0.5 ms, Chrome's chromedriver in milliseconds, so the race goes differently per browser and per host load.

**What Happened**: GH #464. The subtest "In embedded cross-site contexts, partitioned cookies can only be set with explicit SameSite=None" of cookies/partitioned-cookies/partitioned-cookies-samesite-attribute.https.html went MISSING in one loaded A/B. It was FAIL in every re-run. The census page was the upstream file plus a `mark()` ring:
- the testdriver queue's pushes;
- each resume (a setter on `__wptrunner_testdriver_callback`);
- every `message` event, as a capture listener, which runs before testdriver's own listener stops it;
- `add_result_callback` and `add_completion_callback`;
- the frame's append and load event.

It was printed in full only when the harness completed with `fetch_tests_from_window()` not yet called. Results on a Linux pool host:
- 3 of 20 runs MISSING at the host's own load (about 30 on 32 threads);
- 0 of 40 at about 15;
- 1 of 40 with the runner's `--load=24`;
- 5 of 5 with the frame's response held for a second (`?pipe=trickle(d1)`).

Every MISSING run had one order: the frame appended, all 7 round trips, both top-level results, and `harness complete: 2 tests, fetched=false` 15-43 ms after the append. The frame had posted no message, so its scripts had not run. wpt.fyi's history showed the same flip in Firefox 87 times (FAIL/MISSING), and an upstream sibling file had already been rewritten "avoiding the cross-process fetch_tests_from_window() races". The integrator filed web-platform-tests/wpt#66636. The FAIL under it was a real gap: document.cookie ignored its document's site for cookies (RFC 6265bis 5.7 step 18.1, 5.8.2). That was fixed in Crane, with a Crane test that runs the same frame under `explicit_done`.

**Fix**:
1. Read the harness's completion condition before suspecting the frame: a MISSING remote subtest under an OK harness status means completion came before `fetch_tests_from_window()`.
2. Trace in the page, not in the engine. Make a scratch copy in tests/wpt/crane/ (absolute URLs for the upstream resources). Give it a ring of `performance.now()` marks, and print the ring from `add_completion_callback` only when the fetch had not been called, plus a one-line summary on every run for the rate.
3. Force the order with `?pipe=trickle(dN)` on the frame's URL. Every run should then show the signature.
4. Read `POST https://wpt.fyi/api/history` for the subtest. A FAIL/MISSING flip in a browser is the same race.
5. The fix is upstream (`setup({explicit_done: true})` and `done()` after `fetch_tests_from_window()`). A Crane test that needs the frame's result uses that order itself.

**Takeaway**: **`fetch_tests_from_window()` after the harness completed does nothing, so a frame's MISSING subtest is the parent's tests ending first: print a ring of the page's own marks at the harness's completion, force the frame late with `trickle`, and file the test upstream.**
