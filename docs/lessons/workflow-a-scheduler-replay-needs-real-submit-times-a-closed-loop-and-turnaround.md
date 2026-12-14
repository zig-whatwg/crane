# Workflow: A scheduler replay needs real submit times, a closed loop per serialized resource, and turnaround

**Date**: 2026-12-14
**Lesson**: Before a replay judges a scheduling policy, give it each job's real submit time, close the loop on any resource that serializes a client's jobs, and score turnaround (submit to end), not the wait alone.

**Why**: A replay that is wrong in these three ways misjudges the policy, and its number looks just as sure as a right one. Each mistake turned up in lane schedd1's replay of 12-10..12-14 (1,519 jobs, 174 windows), and each one moved the answer by a factor.

**What Happened**:
- **Submit times.** jobs.log's start is the placement, after the Mac-side wait. The wait itself was already recorded elsewhere: each host's `~/crane-waits.log` line `slot mirror=<m> waited=<s>s` counts from the Mac-side submit. That matched 1,549 of 1,554 rows (the Macs stamp ET, the servers UTC; choose each host's offset by whichever matches more rows). jobs.log now records the submit as column 14.
- **A closed loop.** Played open loop, a delayed job piled its own mirror's later jobs up behind it. In reality the Mac-side mirror lock holds those jobs before they are submitted, so their wait is never measured. The replay charged 310 h of "mirror" waits to the policy. Submitting each later job its measured gap after the previous one's replayed end removed them (51 h left).
- **Turnaround.** A Mac cap of 2 heavy jobs made the waits 4x longer but the runs shorter (less stretch). Measured only by wait, it looked catastrophic; measured by turnaround it was +8% (804 h against 747), still a loss but not a collapse. A lane waits for turnaround.
- **Hidden placement state.** Real placement was sticky for reasons the log cannot show: 3-10 jobs per host changed host in 4 days, likely held in place by live WPT runs and the pins of the time. A model of the probe moved 25% of them. Replaying each job on the host it really ran on checks the queueing, which is what the replay was for.

**Fix**:
1. Find where the system already stamps the submit, and join on it. If nothing does, add the stamp (jobs.log column 14) before you build the replay.
2. Close the loop on every resource that serializes a client's work (a mirror lock, a lane's chain of jobs).
3. Report turnaround next to the wait, and count both queues (lesson workflow-on-a-saturated-pool-an-admission-rule-moves-a-wait-it-does-not-remove-it.md).
4. Where the log cannot show why something was placed where it was, replay the measured choice, and model only what the log can show.

**Takeaway**: **A replay is only as good as its submit times, its loops and its score: join the real submit stamps, close the loop on serialized resources, and judge by turnaround with both queues counted.**
