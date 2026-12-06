# Workflow: A slot waiter with no place in the window queue is starved by back-to-back windows

**Date**: 2026-12-06
**Lesson**: Some jobs wait for a build slot on the host itself (the nightly's builds, a CI job's hook), not as Mac jobs the BUILD GAP knows about. Such a job holds no place in that host's window queue. Whenever one window ends, the keeper hands the host to the next drain, and the waiter never gets in while windows keep arriving. A job that must run on time needs a place in the queue, not a ticket.

**Why**: To avoid a deadlock, a waiter gives up its slot ticket while a timed window holds the host (`pool_slot.waitStep`; workflow-a-waiter-that-keeps-its-queue-ticket-through-a-drain-deadlocks-it.md). The BUILD GAP opens the host before each drain, but only for build jobs that the Mac's relay reports as waiting. A host-local waiter is not among them. So when a window ends, there are two outcomes. If another window is queued, the keeper closes the host again for that window's drain within one 20-second tick. If the gap does open, the Mac's jobs fill the slots first.

**What Happened**: The 2:00 AM ET nightly of 2026-12-05 ran on server1 under systemd. It waited in three stretches:
- 13.5 minutes for its tool build: w1-l's drain, then w1-l's window.
- 64 minutes for package-check: 4 of 4 slots busy after a gap, then w6-l's drain, then w6-l's window.
- Then the target builds.
The unit's TimeoutStartSec of 6 hours killed it during the linux-arm64 build at 8:14 AM ET. Nothing was published, and nothing told anyone. That night the integrator paused the queues by hand at 1:50 AM and had to cancel a window that had started at 1:49.

**Fix**: Lane infra1 (queue 238, [ruling infra1-1]):
1. The keeper (tmp/remote/crane-wq.sh) got a named, leased HOLD: `hold <who> <minutes> <reason>` and `unhold <who>`. While a hold stands, the keeper behaves as if paused:
   - a drain in progress stops and its window goes back to the head of the queue;
   - no drain or BUILD GAP starts;
   - the host stays open for builds;
   - a running window runs on.
2. A hold and a hand pause never end each other. A hold its owner never releases lapses at its lease and raises an ALERT, and so does a hold older than 4 hours.
3. The nightly's first unit step, `crane_release nightly-hold`, holds server1's queue and the macOS host's. This happens before its own tool build, which is where the first wait began.
4. `nightly` gives back each host's hold after its last build there. A slot wait past one hour raises an ALERT that names the window holding it, so the window can be cancelled by hand. By [ruling infra1-1], a window already running is waited for, not preempted.
5. The unit's ExecStopPost, `crane_release nightly-end`, releases both holds after every end systemd sees. It writes one line to the queue's events: a note when the nightly published, an ALERT otherwise. The relay copies that line into held-files.md.
6. TimeoutStartSec is now 12 hours, with a lease of 13 hours. The longest window running at 2:00 AM in 16 nights of keeper history ended 285 minutes later.

**Takeaway**: **A job that must not be starved by a queue needs a place in that queue (a hold that the queue's keeper honours), not just a ticket for the resource behind it. And every way it can end must say so where someone reads it.**
