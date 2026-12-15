# Workflow: A census inside a pool job blocks every window drain on its host for its whole --minutes

**Date**: 2026-12-14
**Lesson**: A census run inside a `crane-remote.sh` job holds that job's build slot until its last round, and a timed window on the same host cannot open until every build slot is drained. A census's `--minutes` bound is therefore also how long it can hold up another lane's window.

**Why**: `crane-remote.sh` claims a build slot for the whole job, not just for the compile step. A census (`~/crane-census.sh --rounds N --minutes M`) is part of that job's command, so the slot stays claimed while rounds run, even when nothing is compiling. A host's window keeper drains the host before a queued window starts, and waits for every claimed slot to be released. The census checks its own time bound but knows nothing about the window queue. The job's wall limit (240 minutes by default) does not help, because a window's drain gives up and alerts long before that.

**What Happened**: Lane win456 (GH #456) ran a traced four-Browser live-site census on server1 with `--rounds 14 --minutes 200`, one capped scope, from 3:59 to 7:32 PM ET on 2026-12-14. Lane count1 queued an A/B window on server1 at about 5:03 PM ET. Its drain waited on "build slot 2 (win456-oom-l)" and the keeper raised ALERTs at 6:03, 6:33 and 7:04 PM ET. The window could only open after the census ran out of time at 7:32 PM ET, about two and a half hours after it was queued. The census itself was fine (13 clean rounds); only the scheduling was wrong.

**Fix**:
1. Each census job runs for 90 minutes at most (`--minutes 90` or less), per [ruling win456-2].
2. While a census runs, watch its host's window queue (`crane-pool.sh queue-list <host>`, the `queued:` line). As soon as a window queues there, stop the census by its exact pid (never a broad `pkill`). The round in progress finishes in its scope, and no new round starts.
3. If a census needs more than 90 minutes, split it into several jobs so that windows can start in the gaps between them.

**Takeaway**: **A census inside a pool job holds its build slot, and so the host's window drains, for its whole `--minutes`: keep each census job to 90 minutes or less, and stop it by exact pid when a window queues on its host.**
