# Architecture: An object's end must not find its state through a lookup that hides what is ending

**Date**: 2026-12-16
**Lesson**: A lookup that hides records whose end has begun is right for everyone except the end itself. If the end's first step marks the record "ending" and a later step looks the record up through that lookup, the later step finds nothing and skips its cleanup. Then the record is freed while other parties, here V8's callbacks, still hold it.

**Why**: In the V8 adapter (src/runtime/engines/v8/protocol_agents.zig):
- `recordOf` returns null for an agent whose `AgentRecord.ending` is set, so that hooks, bindings and host lookups stop finding an agent that is going away.
- `forgetAgent` sets `ending`, and it is `endAgent`'s own first step.
- `endAgent` read its record with `recordOf` at its top, which only worked because nothing set `ending` before endAgent ran.
- `tests/v8/tpc_agent_record_fast_test.zig` calls `forgetAgent` by hand and then `destroyAgent`, trusting that the repeat is a no-op. `endAgent` then got null and skipped everything under `if (record) |r|`, `memory_limit.uninstall` included. That left the near-heap-limit callback and the collection epilogue on the isolate, with the record as their data. `removeAgent` freed the record, and endAgent's own two collections ran the epilogue on freed memory.

**What Happened**: GH #526. The test crashed once in a macOS gate. Two messages appeared together:
- a segfault at 0x600000 in V8's `DefaultWorkerThreadsTaskRunner::WorkerThread::Run`;
- a panic, "integer does not fit in destination type".

Run alone beside six busy loops on macOS, the test crashed 6 times in 2,000 runs, 1 in 300 for the gate's batch replayed, and 32 in 438 starved at background QoS. The macOS crash reports (`~/Library/Logs/DiagnosticReports/*.ips`, every thread's stack) explained both messages:
- **The panic.** On the main thread, the test runner's after-test state check reached `diagnosticCounters`' `@intCast(cage_budget.process().grantedBytes())`; lldb's `image lookup` on the panic address named the cast. The cage budget's granted count had underflowed.
- **The fault.** 0x600000 is 6 MiB, the young-generation charge (`youngCharge` at a 1 MiB semispace) that the epilogue writes into its "state". When a V8 worker had already reused the freed block, the epilogue gave a garbage charge back (the underflow) and wrote 6 MiB over the worker's object (the fault).
- **Why it was rare.** Usually the freed block was scribbled, its `exceeded` flag read non-zero, and the epilogue returned early.

**Fix**:
1. `endingRecordOf`: the map entry whether or not the end has begun, for the end alone. `endAgent` and `enteredForLife` (destroyAgent's read during the end) use it. Every other `recordOf` user runs outside an end.
2. `removeAgent` panics in every build if the memory limit's callbacks are still installed. Freeing their data while they are installed is memory corruption, not a debug-only condition.
3. A deterministic red that does not depend on the race: the cage budget's granted bytes must come back to their value before the agent took its start. The skipped uninstall never gives the grant back, so the old code fails every run.

**Takeaway**: **Give the end of an object its own lookup that finds the record however far its end has gone. Make the free refuse while anything external still holds the record. A rare crash in a worker thread can be the visible end of a deterministic leak or skip: find the bookkeeping that is wrong on every run, and test that.**
