# Workflow: Dry-run a window's wpt_ab before queueing it

**Date**: 2026-11-29
**Status** (2026-11-29, lane gatefix2): perf_bench windows have the same trap. Lane gatefix2 lost two chat.local turns in a row, each ending at once with exit 2:
- `perf_bench window` refuses a tip and a base that name one commit ("the tip and the base are one commit"). `--same-commit` now allows a base-vs-base pair.
- `perf_bench run` refuses a `crane_base` pin beside another Crane pin of the same commit (engines.zig `checkPinSet`, PinsSameCommit), so does the window it starts, and it takes `--same-commit` the same way. A `crane_control` pin is exempt from that rule and from the CPU-target rule.

perf_bench run has no `--dry-run`, but `--runs=0` makes every input check (the suite, each pin's parse and sha256, the pin set) and launches nothing ("0 launches, 0 records"). Run the window's exact script that way through `crane-pool.sh on <mirror>`, with a scratch `--out`, before `crane-pool.sh queue`. For `perf_bench window`, use `--dry-run` (it also launches the check page in each console).

**Lesson**: Before queueing an A/B window, run its exact script once with `wpt_ab --dry-run` through `crane-pool.sh on <mirror>`. That makes every input check in about a second and runs no WPT. A window that fails its input check loses its place in the queue.

**Why**: Inputs to `wpt_ab` that are obvious in a generation A/B are required in a frozen-sides A/B. `--wpt-root` defaults only with `--base-generation`, and `--measure=<crane-measure.sh>` never defaults. The keeper runs a window only after draining the host, which on a busy pool can take more than an hour. A missing flag is found at that point, and the window ends in seconds with exit 2. The brief template's rule ("window scripts check their inputs before they start ... a dry run of the checks goes in your READY FOR A/B message") says this already. This lesson is the concrete way to follow it for wpt_ab.

**What Happened**: Lane media2 queued a targeted A/B on server1 at 12:02 AM ET (tip and base frozen with wpt_ab's "Sides" layout, plus a stylevol1 A/B on two older frozen sides). The window started at 1:34 AM ET. Both wpt_ab calls stopped at "INPUT CHECK FAILED: --wpt-root=<the WPT tree the runs serve>", and the window ended within the same minute.

The fix is two flags: `--wpt-root="$PWD/tests/wpt"` (the mirror's tests/wpt, which links to the host's served tree) and `--measure="$HOME/crane-measure.sh"`. The same script with `DRY=--dry-run` then passed every check in one `crane-pool.sh on` call (`check: list 4572 files ... == checks passed`). The window went back to the end of the queue.

**Fix**:
1. Give the window script a switch that passes `--dry-run` to every wpt_ab call it makes (here `${DRY:-}` at the end of each call).
2. `crane-pool.sh on <mirror> 'cd ~/crane-work/<mirror> && DRY=--dry-run TIP=<sha> bash tmp/window.sh'`. This is a read-only check, with no slot or window needed.
3. Queue the window only after every wpt_ab call prints `== checks passed`, and quote that line in the READY message.

**Takeaway**: **A window's input check belongs in a one-second dry run before the queue, not at the window's turn: `wpt_ab --dry-run` through `crane-pool.sh on`, every call of the script, before `crane-pool.sh queue`.**
