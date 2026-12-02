# Testing: In a shared-queue sweep the worklist's first files are always first in their process - and a rare leak is tied to its cause by forcing the window, not by counting runs

**Date**: 2026-12-02
**Lesson**: The shared queue hands files out in worklist order. With N runners, files 1..N are the first claims of N fresh children, all starting at once. So "the leak came from its runner's first file" is a constant condition for an early file, not a rare one, and every full sweep since is recurrence data for it. When such a leak is too rare to compare by rate, force the mechanism through the file's own harness on a runner from before the suspected fix and on main.

**Why**: work_queue.zig `run` writes the queue from the unjournalled indices in order, and each child claims the first unclaimed entry. FileAPI/ sorts first in tests/wpt_0_1_worklist.txt, so FileAPI/BlobURL/cross-partition.https.html (#5) is claimed at t=0 in every full A/B, during the startup storm. A handle-gate line is a per-file delta, read before and after the file around a settle. It is not a Browser-end leak, so "every file since the last restart" (debugging-a-browser-end-leak-belongs-to-every-file-since-the-last-restart.md) does not apply to it.

**What Happened**: GitHub #6: cross-partition leaked once (live_object_globals +1, wrapper_cache_entries +26, node_wrappers +5: one Window realm) in a 32-runner FULL A/B bug step on 2026-11-28. It then read 0 in 158 runs.
- The history check: all 19 full A/B bug steps since 11-29 read "handle leaks 0", with the file first in a fresh child every time.
- The signature matches the COOP iframe-popup family: popups running /common/dispatcher/executor.html, closed while the executor's `await (await fetch(u)).text()` body was still arriving. hleakoac1 fixed that family on main 51159e498 (8e2673427), after the leaking run's tip.
- cross-partition opens exactly such popups (newPopup, closed by test.add_cleanup), 16 per run.
- A rate comparison could not decide: under --load=7 on server1, the file as each child's first, the pre-fix runner (51159e498^1) read 0 of 200 and main 0 of 200. At the original rate of about 1 in 160, P(0 of 200) is 0.29: the window (a close landing between dispatcher.py's response and its body's end) lasts microseconds per poll.
- A forcing probe settled it: a lane-only Crane page with cross-partition's own harness, 4 subtests x 2 executor popups (cross-site and same-site), each told to start a text() of trickle.py, with the cleanup closing each popup once the headers are in. The pre-fix runner leaked in 10 of 10 runs, live_object_globals +8 every time (one per closed popup), wrapper_cache_entries +173 to +187. Main read 0 of 10.

**Fix**: None new: the leak was the family's, fixed by 8e2673427 with its red-first tests (tests/html/hleakoac1_closed_popup_window_test.zig, crane/hleakoac1-closed-popup-pending-body-gc.html). The method:
1. Is the condition rare? An early worklist file is first in its process in every sweep, so read those sweeps' bug steps.
2. Match the signature to a known family and find the family's fix commit.
3. Force the window through the file's own harness, pre-fix against main. Never compare two zero-rate counts.

**Takeaway**: **Check the worklist position before calling "first in its process" rare, and tie a one-in-a-hundred leak to its cause by forcing its window through the file's own harness on a pre-fix runner. Zero against zero at a low rate proves nothing.**
