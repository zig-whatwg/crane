# Testing: A Chrome differential records raw, on macos-1, and keeps what it got before a hang

**Date**: 2026-12-15
**Lesson**: Record a raw-CDP differential's Chrome side raw (one JSON line per answer and event), write it after every step, and run the recording on the Mac that has Chrome for Testing 157 (macos-1: `~/crane-browsers/chrome-157.0.8103.78`), so one recording serves every later change of the canonical form and a command Chrome never answers costs nothing but its own step.

**Why**: Some CDP commands answer only when something happens (CSS.takeComputedStyleUpdates waits until a tracked node's style changes; Runtime.evaluate with awaitPromise waits on the page). The test client has no read timeout, so a recording that waits on one hangs until the test launcher's 300 s limit - and a recording that writes its trace only at the end loses every step before it. A trace recorded already canonicalized must be recorded again whenever the canonical form changes (a new dropped key, a set-valued list), and each recording is a macOS build plus a Chrome run.

**What Happened**: Lane cdp2a's first CSS recording waited on `CSS.takeComputedStyleUpdates` for the whole test timeout and wrote nothing; the second, with the waiting steps last and the trace written after each step, recorded all 70 steps. The DOMSnapshot sub-lane's first recording landed on macos-2, which has no Chrome for Testing, and failed.

**Fix**:
1. The harness (tests/devtools/cdp2a_trace.zig) writes `step <label> <method> <raw answer>` and `event <raw message>` lines, and in record mode rewrites the file after every step with a `# waiting for <label>` line at its end; the canonical form is applied to both sides at compare time.
2. Steps a browser may never answer go last; a lookup the browser refused earlier becomes a value no browser knows, so its step records an error instead of aborting the run.
3. Pin the recording mirror to macos-1 (`crane-pool.sh pin <mirror> macos-1.local`), record, then unpin and remove the mirror on every Mac it reached.

**Takeaway**: **Record raw, write per step, put the steps that can wait last, and record where Chrome is installed** - one recording then lasts the whole lane.
