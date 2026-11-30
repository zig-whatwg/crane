# Workflow: Read a browser's benchmark harness before adopting "how it measures"

**Date**: 2026-11-30
**Lesson**: A claim about how a browser measures something ("Chrome sends critical memory pressure through CDP before it reads memory") is a claim about its harness's source. Read the harness that publishes the figures, and probe what the signal actually reaches, before a methodology is built on the claim.

**Why**: Chromium has several harnesses, and the one whose figures are published is not the one people remember. A CDP command can also be answered while reaching less of the browser than its description says. Memory.simulatePressureNotification is described as "in all processes", but on desktop Chrome 157 it reaches only the browser process.

**What Happened**: The user ruled (perf-1) that the cost bar's collected reading would follow a critical memory-pressure signal sent through CDP, "the way Chrome measures". Lane mempress1 read the sources first and found three things:
- The published memory benchmarks do something else. Catapult `action_runner.py` `MeasureMemory(deterministic_mode=True)`, called by `tools/perf/page_sets/system_health/system_health_story.py`, waits 3 s, runs HeapProfiler.collectGarbage, waits 6 s, collects twice more, then takes a deterministic dump in which each isolate gets LowMemoryNotification. There is no pressure signal. The 6 s wait covers PartitionAlloc's 4 s MemoryReclaimer.
- Only `tools/perf/contrib/memory_extras/memory_extras.py`, a long-running leak benchmark, sends `SimulateMemoryPressureNotification('critical')`.
- In Chrome 157, `memory_handler.cc` simulates the notification "in the browser process", and `RenderProcessHostImpl::OnMemoryPressure` forwards it to renderers only on Android and CastOS.

A raw CDP probe of headless Chrome 157.0.8103.78 confirmed the last point. An object that only a WeakRef reached was not collected 1.5 s after the critical signal, in two runs. The probe also gave the command's exact answers in each attach mode; a tab-target session answers "wasn't found". The integrator took the corrected picture back to the user before the measurement change was built.

**Fix**:
1. Find the harness that produces the published figures (Telemetry story → action_runner → backend → CDP command). Read it at a pinned revision, and cite each file and function.
2. For a CDP command, read its browser-side handler and the forwarding path to the process that does the work.
3. Probe the effect, not only the reply. Send the signal to headless Chrome and check a bystander (here a WeakRef) with and without it (lesson spec-compliance-check-a-cdp-claim-with-a-raw-cdp-probe-in-every-attach-mode.md).
4. Report the difference to the integrator before you implement. A ruling made on a premise the sources contradict goes back to whoever made it.

**Takeaway**: **"The way Chrome measures" is the published harness's code, not a command that exists in the protocol. Read the harness, read the command's forwarding path, probe what it reaches, and bring a contradiction back before you build on it.**
