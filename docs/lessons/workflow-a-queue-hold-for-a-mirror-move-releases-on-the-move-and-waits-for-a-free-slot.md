# Workflow: A queue hold for a mirror move releases on the move, and starts the job only when a slot is free

**Date**: 2026-12-14
**Lesson**: A hold on a window host, opened so that a mirror can move off it, costs the next window its whole length. So the job that moves the mirror starts only when its destination has a free slot, and the hold is released on the job's move lines, never on a line crane-remote prints at the job's end.

**Why**: A mirror moves when crane-remote places its job on another host (pool_follow copies the mirror from its home). The copy is refused while the home is closed for a timed window. The integrator opens a gap with `crane-pool.sh queue-hold <host> <lane> <minutes>`: no window drains while the hold stands, so every queued window, often on the critical path, waits on it.

**What Happened**: Lane road1's Linux gate needed w6-l, whose home was server1, closed for two queued A/B windows. Main held server1's queue for 80 minutes after the first A/B. To keep the build off server1, which would have held up the next window's drain, road1's driver pinned w6-l to server2. It started crane-remote the moment server1 opened, at 10:22 PM ET.
server2 had no free slot, so the job waited there for 87 minutes. The move never ran, and the hold kept server1 from draining for the next A/B until the hold lapsed at 11:22 PM ET. That A/B was on the 0.1 critical path and started an hour late. Once it was running, the move was refused again.
The driver had a second flaw. It lifted the hold on the job's `crane-remote: tree <sha>` line, which crane-remote prints only with the job's output, when the job ends ("its output: ... (printed when it ends)"). Even a prompt move would have kept the hold for the whole gate.

**Fix**:
1. Before the gap opens, check that the destination has a free slot (`crane-pool.sh status`, its slot column), and start the job only then. If no slot frees inside the gap, release the hold and say so.
2. Key the release on the lines crane-remote prints as the job starts: `crane-pool: <mirror> moves <from> -> <to>; syncing ...`, followed by `crane-remote: job pid <pid> on <host>`. Once both are there, the copy has finished.
3. Give the hold the gap's length plus the move's copy time, not the job's length, and release it by hand the moment the move is done.

**Takeaway**: **A hold is paid by whoever waits behind it. Start the moving job only into a free slot, and release the hold on the move lines (`moves ... syncing`, then `job pid`), never on a line printed at the job's end.**
