# Workflow: A pool host takes a job only when its probe says the job will work there

**Date**: 2026-12-08
**Lesson**: A host joins the pool missing something a job silently needs, so placement must check that thing in the probe, and a host-side daemon must not depend on a tool a new host may lack.

**Why**: The pool's placement read only slots, tokens, load and windows. Nothing checked that a host could serve WPT: the serve was started inside tmux by `crane-exclusive.sh restart-serve`, and its `tests/wpt/config.json` (the alias to the runner's `testharnessreport.js`) was copied by hand when each host was set up. A host added later with neither could not run a serve, yet the probe still called it open, and with the most free runner tokens it was the first choice for a WPT run.

**What Happened**: A Mac mini joined the pool on 2026-12-01 with no Homebrew (so no tmux and no python@3.12) and no `config.json`; on 2026-12-08 it had no serve listening. `restart-serve` there would call `tmux new-session`, which does not exist, and then time out waiting for ports 8000, 8443 and 9000. Nothing in `crane-pool.sh wpt` looked at the serve, so runs could still be placed on it.

**Fix**:
1. The probe reports `serve=1|down|noconfig`: `noconfig` when `~/crane-work/main/tests/wpt/config.json` is missing, `down` when 8000, 8443 and 9000 are not all listening (one `lsof` call, about 20 ms).
2. `crane-pool.sh wpt` skips a host whose serve fails. A run with nowhere else to go (its pair's host, a pin, live work, or the only host of its OS) is refused at once, with the reason and the command that fixes it, because a broken serve does not mend itself. The one exception is a `--full` run in its own window on a host whose serve is only down, because that run restarts the serve first.
3. `restart-serve` needs no tmux: a first python forks the serve and exits, and the serve calls `setsid`, so its parent is init and it has its own session (no hangup reaches it, nor a tree or group kill of whoever started it). The python is Homebrew's python@3.12 when present, else `python3` on PATH if it is 3.9 or newer (`tests/wpt/wpt` refuses older).
4. The window queue applies the same check when a window is queued, because a window names its host and never goes through placement. A WPT window (ab, sweep, a fresh-serve window, or a command naming a WPT tool) is refused when the serve check fails. A window that starts on a fresh serve needs only `config.json`.
5. `status` prints each host's serve state, so a broken host shows up before a run is placed on it.

**Takeaway**: **When placement can pick a host for a job, the probe must check what that job needs on the host, and the placement must refuse loudly when no host passes.** Host scripts detach with fork + setsid, not a session manager a new host may lack.
