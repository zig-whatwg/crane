# Workflow: host automation on a pool host takes a build slot, and never a second one

**Date**: 2026-11-28
**Lesson**: Anything that builds on a pool host without going through crane-remote.sh needs to take a pool build slot first: a self-hosted CI job, a systemd timer, a tool run by hand. That means the same host state crane-remote's jobs use: `~/crane-slots/<i>` claimed by mkdir, FIFO tickets in `~/crane-slotq`, no slot while `~/crane-pool-closed` exists. Otherwise it builds beside a lane's timed window (an A/B, a cost pair), and that window's drain never waits for it. A build that already runs inside a slot or a window must take NO second slot. If a window closes the host between the two, the inner claim waits for the window while the window's drain waits for the outer slot: a deadlock.

**Why**: The window keeper drains a host by waiting for live slot holders and a quiet load. A build that holds no slot is invisible to the drain, and once the window has started nothing stops that build. The nested case arises because the tools compose: the CI job runs `crane_release package-check`, crane-remote jobs run `crane_release build-target`, and the systemd unit builds the tool and then runs it.

**What Happened**: Lane rel2 set up the self-hosted CI runner on server1 and a new nightly timer (2:00 AM ET, building on server1 and on chat.local over ssh). Neither took a slot. main caught it before the runner was installed (2026-11-28): "a full zig build test on server1 during a lane's A/B or timing window would perturb it" and "2:00 AM ET builds during an overnight sweep or cost window".

**Fix**:
1. CI (.github/workflows/test.yml): the first step, before the checkout's I/O, claims a slot. A lease process lives for the job and is the holder. The step exports `CRANE_POOL_SLOT`, and an `if: always()` step gives the slot back. `zig build lint-workflows` requires both steps.
2. crane_release (tools/release/pool_slot.zig): each target build and the package check claim a slot on their own host. `slot-exec --name=<n> -- <cmd>` holds one around a command: the unit's and the macOS host's build of the tool itself run under the previous build of the tool, run from a copy so the build can replace it.
3. No nesting: `CRANE_POOL_SLOT` (set by slot-exec and CI), `CRANE_WQ_JID` (a window's own command), or a crane-remote job (its `ZIG_LOCAL_CACHE_DIR` names a mirror whose live holder owns a slot) means the build takes none.

4. A run queued before the claim landed still runs as its triggering commit defines it: GitHub runs a workflow from the run's own commit, and so do "Re-run jobs" and a dispatch on an old ref. Run 46161194646 (a17f3145e) sat queued, first in the concurrency group, while the runner was being installed. `crane_release install-runner` now reads every queued, pending, waiting or requested run's workflow at its own commit and cancels the ones whose self-hosted job takes no slot (`workflows.unsafeOnRunner`), before run.sh starts. A definition it cannot read stops the install.

**Takeaway**: **A build on a pool host either runs inside crane-remote or takes a pool build slot itself, and it waits while `~/crane-pool-closed` exists. One already inside a slot or a window takes no second one (`CRANE_POOL_SLOT`, `CRANE_WQ_JID`): a nested claim deadlocks against the window's drain.**
