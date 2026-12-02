# Workflow: A flake filed as "once" can be its fifth sighting - read held-files before you measure

**Date**: 2026-12-02
**Lesson**: Before measuring a flake, grep tmp/plans/held-files.md and the lanes' evidence for the FILE, not the issue. Earlier lanes may have seen the same subtest flip under other names. Then the rate is per full run, not per file run, and the subtest that flips is already named.

**Why**: An issue is written from the one report that triggered it. A flake that a rerun clears gets one line in the report of whichever lane's A/B it touched, and the next lane's A/B has its own report. Nothing joins them up. The issue then says "flipped once", "not reproduced in 200 runs", and the next lane designs a reproduction around a rate that was never measured.

**What Happened**: GitHub #7 said fetch/api/abort/general.any.js [worker] 'Stream errors once aborted with abort reason. Underlying connection closed.' "flipped once" (loop1's full A/B, 2026-11-28). The brief asked for a history check first. `grep abort/general tmp/plans/held-files.md` found four more sightings between 11-10 and 11-28: h1 b1 (240 -> 239, first attempt only), tl1 b1 (a step_wait timeout), blk2 (a bug-finding difference in the sharedworker variant) and net2 (reproduced once in a full sweep: the worker variant, step_wait's 3 s). So the rate was about one in every few full runs, always the one subtest that waits with step_wait. Its siblings, which spin for 10 s, never flipped. That pointed at the test's budget (testing-step-wait-counts-polls-not-time-so-a-faster-client-gets-less-time.md) before any run. The same check showed none in the 19 full A/Bs since 11-28. With the history in hand, the 1000-run reproduction at main became the done-when check rather than a search, and it read 0 flips (upstream: web-platform-tests/wpt#66047).

**Fix**:
1. `grep -n '<file path>' tmp/plans/held-files.md` and the other lanes' handoffs (`tmp/plans/lane-*-handoff.md`): list every sighting with its date, lane, variant and subtest.
2. `grep -rl '<file>' wpt-results/lanes/*/evidence/ab-*/{ab.log,ab-compare.txt,bug-compare.txt}`: the later A/Bs that ran it and did not flip, which are the recurrence data.
3. State the rate per full run, and the subtest. Only then design the reproduction.

**Takeaway**: **An issue's "once" is one lane's count. The file's history across every lane's report is the flake's real rate, and it often names the mechanism before the first run.**
