# Workflow: A pool Mac's Homebrew Python cannot serve loopback - use /usr/bin/python3

**Date**: 2026-12-18
**Lesson**: A probe server started with Homebrew's `python3` on macos-1 accepts no loopback connection: every connect to it times out. The same server under `/usr/bin/python3` answers at once. Start probe servers on the pool Macs with the system Python, and curl the server before you start a browser against it.

**Why**: `python3` on the pool Macs' PATH is Homebrew's (`/opt/homebrew/opt/python@3.12/libexec/bin/python3`, 3.12.14), which runs as the app bundle `Python.app`. On macos-1 a connection to a socket that bundle listens on goes unanswered: the SYN times out. It does this from ssh, from a `crane-pool.sh on` command and from a keeper-run `job` window alike, even though the application firewall is off (`socketfilterfw --getglobalstate`: disabled, stealth mode off). Binding `::` or `127.0.0.1` makes no difference. `python3 -m http.server --bind 127.0.0.1` showed the same, so the cause is the interpreter, not the probe's code. Some per-application filter on that host holds the bundle back. The process stays alive and listening, so nothing in it says it is unreachable.

**What Happened**: Lane net11 (GH #611) ran its connection-pool probe in Safari on macos-1 through safaridriver. Each run failed at the first navigation, with the WebDriver call timing out after 60 s (urllib `TimeoutError` in `safari_wd.py`) and an empty server log. Two runs and two server rewrites went by before a side-by-side check: `curl` against a Homebrew-Python `http.server` returned `000` (timeout), and against `/usr/bin/python3 -m http.server` it returned `200`. With `PY=/usr/bin/python3` in the probe's run.sh, the Safari run finished in under a minute. The failed attempts also left two orphaned servers on macos-1. `kill %1` had killed the job's subshell, not the Python process under it, so they had to be found by `pgrep -fl` and killed by exact pid.

**Fix**:
1. Run the probe's server with `/usr/bin/python3 -I` on a pool Mac (wpt-results/lanes/net11/probes/611/run.sh takes `PY=`).
2. Before starting a browser, run `curl -s -m 5 -o /dev/null -w '%{http_code}' http://127.0.0.1:<port>/` on the host. Anything but 200 means the browser run will only time out.
3. Kill a background server by the pid it reported (`$!` of the python command itself, not of a `cd ... && python3 ...` subshell). Then check `pgrep -fl <your probe dir>` before you leave the host.

**Takeaway**: **On a pool Mac, serve probes with `/usr/bin/python3`, never Homebrew's `python3`: the Homebrew bundle's loopback sockets time out with the firewall off. Curl the server before you blame the browser.**
