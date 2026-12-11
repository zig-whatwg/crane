# Debugging: Before hunting a flake's mechanism in Crane, read its wpt.fyi history for the same signature

**Date**: 2026-12-11
**Lesson**: Before measuring a flaky upstream file at length or designing a Crane mechanism for it, ask wpt.fyi for its status history in every engine and read the failing runs' per-file results. If the browsers fail it with the same message, the file is racing something no spec orders. Then force that order to reproduce it on demand, and hand upstream the test bug.

**Why**: A flake that needs a rare order of independent events (six popup loads, two long polls) is near zero on any host that can be measured. 800 runs under two load models at main found nothing. The browsers' CI runs it daily and has kept the record for years. `POST https://wpt.fyi/api/history` with `{"test_name":"/<path>"}` lists every status flip per engine and subtest, with run ids. `/api/runs/<id>` gives the run's `results_url`, and that URL with `-summary_v2.json.gz` removed and `/<path>` appended is that run's own result for the file, failure messages included.

**What Happened**: GH #303: fetch/metadata/window-open.https.sub.html ended once in ERROR ("4 duplicate test names") and twice with "Same-site window, forced, reloaded" failing on a cross-origin `location.reload()`. Its "forced, reloaded" tests count every `message` event before checking the source, so they reload only when their own popup posts first. Crane at main never showed it: 0/200 per runner in its A/B batch with 16 runner processes, and 0/200 per runner pinned to two starved CPUs, with w1 first in all 800 runs. The wpt.fyi history showed the same two signatures in Chrome 123, Firefox 110 and 145, and Safari TP 160 and 231, with dozens of single-run flips in Firefox and Safari. A scratch copy of the file answered every popup but one a second late (`?pipe=trickle(d1)`). It produced each signature on every run in both runners: the duplicate names with popup 4 first, the same-site failure with popup 5, the cross-site failure with popup 6. The issue's first guess, that the runner's window search reordered the messages, played no part. In the failing record (its subtests are created in message order), the test's own popup had simply posted first.

**Fix**:
1. `curl -X POST https://wpt.fyi/api/history -d '{"test_name":"/<path>"}'`, then read each FAIL or ERROR run's per-file result for its message.
2. Read the failing run's own record for the order the test saw. Subtests that a test creates as events arrive are listed in arrival order.
3. Force the suspected order with a scratch copy in tests/wpt/crane/ (wptserve's `?pipe=trickle(dN)` delays one response) and confirm it gives every signature, in both runners.
4. Write the upstream issue with the browsers' run ids. The integrator files it (here web-platform-tests/wpt#66497); no engine change.

**Takeaway**: **A flake the browsers show with the same message on wpt.fyi is a test racing what no spec orders: read `/api/history` first, force the order to reproduce it, and file it upstream rather than tune Crane's timing.**
