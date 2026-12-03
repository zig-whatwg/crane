# Workflow: A test's gate durations are in every mirror's launcher results - read them before calling a timeout "once"

**Date**: 2026-12-03
**Lesson**: Every pool mirror keeps `tmp/test-launch/<suite>.jsonl` from its last full gate, one line per test with its `duration_ms`. Grepping one test across all mirrors on every host gives its time under real gate load, host by host, in a minute - the number a timeout flake is really about.

**Why**: A timeout is reported once, by the gate it happened in. A test that passes takes no space in any report, so "timed out once, passed alone twice" says nothing about how close to its timeout it usually runs. The launcher records every run's duration anyway, to order the next run's batches longest first.

**What Happened**: GitHub #93: perf1_garbage_weight_test's 3,000 delete-joins timed out (300 s) once on chat2. The mirrors' result files (`for f in ~/crane-work/*/tmp/test-launch/tests-html.jsonl`, on each host) showed it at 207.8 s and 234.7 s in two chat2 gates the same day, 65-193 s on chat.local and 70-102 s on server1: a test at up to 78% of its timeout, not a one-off. Alone and quiet it took 53 s (52.9 s user), and starved on one CPU it took exactly its CPU share (49 s alone, 210 s beside 3 busy loops, 420 s beside 7): no wait, so it went into build.zig's slow list with those times, beside its sibling from the same loop.

**Fix**:
1. `ssh <host> 'for f in ~/crane-work/*/tmp/test-launch/<suite>.jsonl; do grep -h "<test name fragment>" $f | grep -o "\"duration_ms\":[0-9.]*"; done'` on each pool host (read-only), with the files' dates.
2. Compare the worst with the timeout: past about a fifth of it, the test is a bug (testing-a-test-near-its-timeout-is-a-bug-profile-it-before-blaming-the-product.md) - profile it, and check the CPU share by starving it (debugging-a-starvation-timeout-on-a-shared-host-may-be-paging.md).

**Takeaway**: **The launcher already logged every gate's duration of the test: read them across the mirrors first, and a "once" timeout becomes a measured margin.**
