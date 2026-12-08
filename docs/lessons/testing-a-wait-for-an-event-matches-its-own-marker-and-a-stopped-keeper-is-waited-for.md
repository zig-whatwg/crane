# Testing: A wait for an event matches its own marker, and a stopped keeper is waited for

**Date**: 2026-12-08
**Lesson**: In the pool's keeper self-test, a section waited for a window's end with a pattern that an older window's END line already matched, then stopped the keeper without waiting for it to die. The keeper kept running into the next section and failed it 16 times.

**Why**: `wait_for 10 ev h2 "^WINDOW END .* c-c h2 .*rc=0"` asks whether the event file holds such a line, not whether a new one arrived. The file is append-only and shared by every section on that host. The hold section (lane infra1, queue 238) had already ended another c-c window with rc=0 ('echo CC2'). So the wait returned at once, before the keeper that the relay had just restarted ran its window. The section then sent the keeper TERM and moved on. The keeper acts on TERM only after its current tick or sleep, so it was still alive (heartbeat 0 s) when the SHARED cost-window section started ticking h2 by hand. The two tickers raced: sh-a queued at "position 2 of 2" behind a c-c drain, and every SHARED case after it failed. Whether it failed depended on timing, so it passed when the scripts were installed (131/0) and failed on a loaded Mac on 2026-12-08 (115/16).

**What Happened**: Lane infra2 ran the self-test as queue 285's red and got 16 failures outside its own section. A run of the unchanged scripts gave the same 16. A debug copy kept its scratch directory (CRANE_WQ_SELFTEST_KEEP=1) and listed h2's queue just before the SHARED section. It showed a keeper still running and c-c in drain. The keeper's own log and events showed it was the keeper the relay had restarted.

**Fix**:
1. Wait for the event that only this step can produce, here the window's last line: `ev h2 "^WINDOW END .* c-c h2 .*rc=0.*last line: 'again'"`. A window id or a unique command does the same job.
2. Before stopping a daemon, read its pid. After `stop`, wait until the pid is gone (`wait_for 10 sh -c "! kill -0 $kp"`), and check that it is, before the next step drives the same state by hand.
3. Prove a self-test change on a green baseline: run the unchanged scripts first. A red that sits on top of old failures shows nothing.

**Takeaway**: **A wait on an append-only log must match a marker only the awaited event carries. A stopped process counts as stopped only once its pid is gone.**
