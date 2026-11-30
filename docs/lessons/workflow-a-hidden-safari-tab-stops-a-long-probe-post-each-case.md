# Workflow: A hidden Safari tab stops a long probe - post each case as it ends

**Date**: 2026-11-30
**Lesson**: A probe page opened in Safari as a hidden background tab (`open -g -j`) runs for about half a minute and then makes no more progress. That is true even when nothing crashes. A probe that reports once at its end reports nothing.

**Why**: WebKit throttles the timers of a hidden page. A page that waits with setTimeout barely moves, and after a short while the hidden page stops running entirely. Waits by posted messages (a MessageChannel) keep a short page moving, but not a long one. The [earlier lesson](workflow-a-crashed-safari-tab-stalls-every-later-probe-case.md) saw the same stall after a crash. Here it came with no crash.

**What Happened**: Lane rejprom1's probe (tmp/rejprom1/probe/probe.html, chat2, Safari 27.0.1), one page of nine cases, ran as follows:
- Run 1, timers: it posted nothing in 6 minutes.
- Run 2, waits by posted messages plus a progress beacon per case: it sent "order" after 27 s, then the next three beacons at once, then nothing for 9 minutes.
- Run 3, posting each case's results as it ended: it gave two cases.
- Separate launches per group of cases (`?only=weak`, `?only=frame`, `?only=cap`, `?only=cross`), each a fresh tab: every group answered in 35-60 s.
Chrome and Firefox ran headless and were not affected.

**Fix**: Give the probe an `only=` selector, post cumulative results after every case (the server keeps each post), wait by posted messages instead of timers, and launch Safari once per group of cases that finishes well inside 30 s. Close each tab by its exact URL.

**Takeaway**: **Treat a hidden Safari tab as having about 30 seconds: split the probe into short launches and post every case's result the moment it is known.**
