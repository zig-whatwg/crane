# Workflow: A mirror's home follows its last job - pin a mirror you will reuse, and rename one you deleted

**Date**: 2026-12-07
**Lesson**: The pool places a build on any open host and makes that host the mirror's new home. While the home is closed for a timed window, crane-remote refuses to move the mirror ("moving X would copy it on <home> inside that window - not running") and exits at once, even when the host you wanted is idle. Pin a mirror to its host before a series of jobs on it. A mirror whose directories you deleted keeps its home record, so give a new one a new name.

**Why**: tmp/remote/pool-lib.sh records each mirror's home (pool/home/<mirror>) from its last placement, and a job that would move a mirror off a closed home is refused rather than queued (a copy inside someone's timed window would disturb it). A pin (`crane-pool.sh pin <mirror> <host>`) makes the host the only eligible one, so the job waits there instead of wandering. Deleting `~/crane-work/<mirror>` and `~/crane-caches/<mirror>` on a host does not clear the record.

**What Happened**: Lane stylerecalc1 batch 4, 12-06/07:
- `stylerecalc1-c2` had been deleted on chat.local after batch 3. Its record still named chat.local, so a job meant for idle chat2 was refused while chat.local was closed for a cost window. Renamed `stylerecalc1-c2b`, it ran at once on chat2.
- One of `stylerecalc1-c2b`'s drop-one probe builds was then placed on chat3, as a cold copy, while chat2's slots were busy. The next three probe jobs were refused in seconds because chat3 had closed for the lane's own cost window. The chain printed "rc=3 ... not running" for each, and an hour of probe time was lost.
- Pinning the next mirror (`stylerecalc1-gm`) to chat2 made its seven jobs queue on chat2 and run there.

**Fix**:
1. Before a chain of jobs on one mirror, `crane-pool.sh pin <mirror> <host>`; unpin it when the lane ends.
2. Name a recreated mirror anew (`<name>b`), or clear its record, rather than reusing a deleted one's name.
3. In a job chain, treat a crane-remote exit of 3 as "not run" and stop the chain, rather than reading the missing results as a pass or a fail.

**Takeaway**: **A mirror goes where its last job went: pin it for a series of jobs, and never reuse a deleted mirror's name.**
