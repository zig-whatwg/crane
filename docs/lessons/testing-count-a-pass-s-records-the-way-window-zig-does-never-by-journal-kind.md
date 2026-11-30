# Testing: Count a pass's records the way window.zig does - per suite workload, never by journal kind

**Date**: 2026-11-30
**Lesson**: A perf_bench pass is complete when its journal holds one record per suite workload per launch, whatever each record's `kind`; counting only `kind == "timed"` undercounts and throws away a complete pass.

**Why**: The suite's workloads include idle, chain, startup and instances records as well as timed ones; window.zig's own completeness check counts records per workload, not per kind.

**What Happened**: Lane cost1's Linux B1 window (11-29) had a complete default pass (854 records), but its script counted 770 (`kind == "timed"` only), judged the pass short and re-ran the memory pass in a second window - D and M then came from different windows and server1 lost about an hour.

**Fix**: Count with window.zig's rule (or call `perf_bench cost`, which checks completeness itself): records per suite workload x launches; compare against the suite's expected count (`D 854 of 854`).

**Takeaway**: **Judge a pass complete the way the tool does - per workload, every kind - or a hand-written check discards good data.**
