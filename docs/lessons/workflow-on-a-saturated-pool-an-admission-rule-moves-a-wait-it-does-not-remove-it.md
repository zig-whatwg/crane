# Workflow: On a saturated pool, an admission rule moves a wait; it does not remove it

**Date**: 2026-12-10
**Lesson**: Before shortening one queue's wait with an admission rule (who may start when), replay the rule with both sides of the wait counted: the minutes it takes off the favoured queue, and the minutes it adds to the jobs it refuses or sends elsewhere. On a pool with no idle capacity the second number is usually the larger.

**Why**: A timed window on a pool host must drain: it waits for the running build jobs to end. The drains looked like dead time: 3,704 minutes a week on the three Macs, a median of 16 minutes and a 90th percentile of 65. The obvious levers were admission rules:
- the BUILD GAP before a drain admits only jobs whose estimate fits its 15 minutes;
- long jobs are steered away from a host with a window queued;
- a reservation starts from the lane's choice of cost host.

Each looks free, because the window starts sooner. But the Macs were saturated. Jobs had waited 44-66 hours a week for a slot on each cost Mac, and almost no window was queued behind a drain (0.08 on average). So a drain minute delayed one window, and a refused job's minute delayed one build.

**What Happened**: Lane drain2 joined each host's window records with 1,771 job logs. It replayed every candidate over the week's 140 windows, using the jobs' real durations and a history-based estimator (median error 6 minutes):
- **The gap was not the main trigger.** The job that ended each drain had been admitted by the gap in 16% of the drain minutes. It started in the 35 minutes before the window queued (while the lane froze its own consoles there) in 55%, and earlier still in 18%. A macOS full gate was that last job in 64% of the minutes.
- **The fit gap, as the brief described it:** -463 drain minutes a week, but its 28 refused jobs waited +1,331 minutes. With a 60-minute starvation guard: -340 against +1,097.
- **Windows first** (a hard reservation from the cost-host choice): -1,576 drain minutes, 90th percentile 65 -> 47, against +2,049 minutes of waiting for 57 jobs.
- **Steering long jobs to another Mac:** about -730 drain minutes, but only by building them cold. Restricted to hosts where the job was warm, it saved 116. A cold macOS gate took a median 81 minutes against 52 warm.
- **Backfill into drains** (admit a job that ends before the drain's last holder): it gave waiting builds 1,345-1,556 minutes. But the estimator's misses made 9-11 drains longer, by 521-538 minutes.
- **The only free gain:** cost-host picking the Mac that will be quiet soonest, from the running jobs' estimates. It moved 9 of 101 cost windows, for about -240 drain minutes.

main ruled the time-moving rules out ([ruling drain2-1]). It took the free part: the job estimates, cost-host by quiet-soonest, and the gap skipped only for a job that another host can start at once. The larger levers were elsewhere: less Mac work (lane compute1's rank 1: targeted tests on Linux) and hosts whose roles do not mix (rank 3: a Linux build host that never drains, beside a window host that takes no builds).

**Fix**:
1. Replay an admission rule with two columns: minutes saved for the favoured queue, and minutes added to everyone it refuses or moves. A move to a cold host counts its cold build.
2. Read the depth behind the queue you are shortening. If almost nothing waits behind a drain, a drain minute is worth one job minute, no more.
3. Take the rules that only reorder what was going to happen anyway (choose the host that will be quiet first; send a job elsewhere only when a slot is free there now). For the rest, look for work to remove or roles to separate.

**Takeaway**: **On a saturated pool an admission rule moves a wait from one queue to another. Replay it with both queues counted, and take the time back by removing work or separating roles, not by reordering who waits.**
