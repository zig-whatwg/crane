# Workflow: A console smoke is bounded by a timeout and SIGINT

**Date**: 2026-12-06
**Lesson**: Run a release console smoke the way tools/release's smoke does: start the binary, wait (bounded) for "ran 42" in its output, then SIGINT it and kill it if it lingers. Never rely on stdin EOF to end it, and never pipe it through `head`.

**Why**: The nightly console (`crane-nightly <url>`) serves DevTools and MCP and prints "Press Ctrl-C to stop.". It runs until SIGINT and does not exit when stdin is at EOF. `| head -5` adds a second fault: it keeps the first five lines (banner, DevTools, MCP URL, token, "Press Ctrl-C") and drops the "ran 42" line after them. The console then keeps running, because it writes nothing more and so never takes the SIGPIPE.

**What Happened**: Lane boringssl1's macOS cross job ran `arch -x86_64 ./zig-out/bin/crane-nightly 'data:...' </dev/null | head -5` inside a crane-remote build job. The console ran for about 2 h 40 min, holding a build slot on chat.local. Another lane's cost-window drain waited on it the whole time, until the lane killed the job's processes by exact pid. The smoke itself proved nothing, because the line it was meant to show was cut.

**Fix**: In a remote command, a bounded smoke looks like this:
```bash
smoke() { "$@" 'data:text/html,<script>console.log("ran", 6*7)</script>' </dev/null >tmp/smoke.log 2>&1 & p=$!
  for i in $(seq 1 90); do grep -q "ran 42" tmp/smoke.log && break; kill -0 $p 2>/dev/null || break; sleep 1; done
  kill -INT $p; for i in 1 2 3 4 5; do kill -0 $p 2>/dev/null || break; sleep 1; done; kill -9 $p 2>/dev/null; wait $p
  grep -q "ran 42" tmp/smoke.log && echo "SMOKE: ran 42" || echo "SMOKE: NO ran 42"; }
```
For one run, `timeout <s> <binary> ...` is enough; under qemu-user give it a longer timeout.

**Takeaway**: **Every long-running binary in a pool job gets a wall-clock bound in the command itself: a job that never ends holds a slot and every window waiting to drain it.**
