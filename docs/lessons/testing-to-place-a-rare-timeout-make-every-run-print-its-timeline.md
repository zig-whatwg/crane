# Testing: To Place a Rare Timeout, Make Every Run Print Its Timeline

**Date**: 2026-12-06
**Lesson**: When a flake fails in a few runs out of many, measure every run's phases, passes included, instead of waiting for a failure to print its timeline: a scratch test that fails on purpose after its real asserts makes the launcher print each run's output.

**Why**: The test launcher prints a test's captured output only when the test fails, and a starvation script that deletes a passing run's log keeps nothing of the runs that pass. A rare failure then leaves no timeline until it happens to recur under the timestamps, and a measurement window can end with nothing to show: the passes held the answer (how close each run came to the bound, and in which phase), but none of it was kept.

**What Happened**: Queue 195 (lane flakes9): tab1_capi_profile_test's `localStorage.setItem` evaluation passed crane_tab_evaluate's fixed 30 s bound about once in 30-90 runs under Linux write load. The first instrumented window (60 runs, scratch timestamps) failed 0 times, and the per-run logs of all 60 passes were gone - the launcher had not printed them and `starve.sh` deleted them - so the 30 s was still unplaced after an ~80 minute server1 window. The second window ran the same timestamps with the scratch test ending in `std.debug.print("FLAKES9 VERDICT ok\n", .{}); return error.Flakes9TimelineDump;` after its real asserts, and kept every log. All 60 timelines placed it at once: the evaluation was the creation of a new SQLite store inside the first localStorage read (3.8 / 19.5 / 28.5 / 38.5 s min / median / p90 / max; barrier 0 in every run), and the 3 runs over 30 s were the tail of that one phase. The fix followed from the table: the read opens the store with `.create = false` and the first commit makes it, as Firefox and Safari do.

**Fix**:
1. In the scratch (never committed) test, print a timestamp at each phase boundary and log the product's own phases (the evaluation's post/start/answer, the store open, the barrier).
2. After the test's real asserts, print a verdict line and return an error, so every run fails and the launcher prints its whole output.
3. Count real failures by the missing verdict line, never by the launcher's FAIL; keep every run's log.
4. Tabulate each phase over all runs (min / median / p90 / max) and read the failures as the tail of a phase the passes already show.

**Takeaway**: **The passes of a rare timeout already show where its time goes: make every run print its timeline (fail on purpose after the real asserts, count real failures by a verdict line), and a single window places the bound.**
