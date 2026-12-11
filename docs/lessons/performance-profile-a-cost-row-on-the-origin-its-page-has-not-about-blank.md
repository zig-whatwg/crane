# Performance: Profile a cost row on the origin its page has, not about:blank

**Date**: 2026-12-10
**Lesson**: A scratch profile of a cost-pair row must load a page of the same kind of origin perf_bench serves (`http://127.0.0.1:<port>/...`). The console's quick `repl about:blank` is an opaque origin, and since per-agent work keys on the origin, it can run a different path from the row's.

**Why**: perf_bench serves every workload over `http://127.0.0.1` (tools/perf_bench/runner.zig pageUrlFor). HTML keys the similar-origin window agent on the document's site or origin, and an opaque origin has no key Crane can share. So a top-level about:blank realm gets no window agent's microtask queue: it uses the isolate's default queue alone, which is the same path main takes. A counter profile on about:blank would show the lane's tip identical to its base and "find" nothing.

**What Happened**: Lane mtq1 (GH #162) split the microtask queue per window agent, and its cost pair read timers.set-timeout-batch at 1.037 instructions. The first profiling scripts piped a 20,000-timer loop into `repl about:blank` on both consoles. That was caught before the run, and the scripts were changed to serve a blank page from a local HTTP server and run both pages. On about:blank every per-call count (event-loop checkpoints, clean-up checkpoints, completed callbacks, host hook runs, host microtasks) matched base exactly, with `window_agent_queues=0`. On the http page each timer task ran one extra, empty V8 checkpoint (the default queue's) and one more completed callback, and nothing else changed. That was the whole cost, and the integrator ruled on it ([ruling mtq1-5]: Blink pays the same checkpoint in MainThreadSchedulerImpl::PerformMicrotaskCheckpoint).

**Fix**: In the profiling script, serve the page the way perf_bench does (`python3 -m http.server --bind 127.0.0.1` in a scratch directory), run each measurement on both page kinds, and print a state counter (here the number of window-agent queues) in the scratch build, so the output shows which path ran.

**Takeaway**: **Before profiling a row, check how perf_bench loads its page and load yours the same way. An about:blank or data: page is an opaque origin and can skip exactly the per-origin work you are measuring.**
