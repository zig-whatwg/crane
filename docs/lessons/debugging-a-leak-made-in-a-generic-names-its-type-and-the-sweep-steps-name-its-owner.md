# Debugging: A leak made in a generic names its type, and the sweep steps it shows in name its owner

**Date**: 2026-12-10
**Lesson**: A heap leak line gives one return address. When that address is inside a generic (`ArrayList.ensureTotalCapacityPrecise`), symbolize it with its LINKAGE name: Zig monomorphizes generics, so the name carries the element type. Then read which steps of the failure sweep show the block and which do not. Together they name the owner without a deeper stack.

**Why**: The Browser heap records one return address per block (`record_sites`, `made at 0x...`). For a block allocated through a container's growth, that address is in the container's code, which every list in the engine shares by source line. A short symbolized name (`ensureTotalCapacityPrecise array_list.zig:1375`) says nothing about whose list it was.

**What Happened**: In lane rfail1 (GH #313), Browser.init was failed at each heap growth probe in turn (tests/html/conc1_browser_init_failure_test.zig, its `with_heap_probes` mode). Steps 23-29 each left one 192 B objects block "made at 0x3dd2f42". A short symbolization gave only the ArrayList function. Two facts named it:
- `llvm-symbolizer --functions=linkage` gave `array_list.Aligned(u64,null).ensureTotalCapacityPrecise`. That is a list of u64, and the Browser's TabId is u64.
- The block was present in every step where Browser.init failed after the page announced its tab (`navigable_created`, which `Browser.notifyMilestone` answers by appending to `known_tabs`). It was absent at step 22, which failed before the announcement. It was also absent at steps 30-33, where the failures were swallowed and Browser.init succeeded, so `Browser.deinit` freed the list.

The owner was the Browser record. Its `known_tabs` list lives in the heap, and Browser.init's failure path destroyed the record without ending its lists.

The same run showed two blind spots of the sweep:
- It fails only allocations that open a new heap span. An allocation that fits an existing span never fails, so some steps (the V8 adapter's `createWindowRealm` after the Window is made) were never reached.
- A typed State block alive at a Browser's end is logged at warn, which fails no unit test. Only general and satellite blocks log err. The Window's 944 B internal state leak (step 22) would have passed the sweep unnoticed once the other leaks were fixed. A separate test with its own scope and `heap_leak_count_out` pins it (tests/v8/rfail1_window_init_failure_test.zig).

**Fix**: In the sweep test, print one line per step and the failure's return addresses (`std.debug.captureCurrentStackTrace` in the failing allocator), unsymbolized. On the Linux host, symbolize them and each `made at` address with `llvm-symbolizer --obj=<test binary> --inlining --functions=linkage` (address minus 1). Use the launcher's `--out` file (`tmp/test-launch/<name>.jsonl.log`) for the whole output, not the verdict block, which shows only the last 40 lines.

**Takeaway**: **Symbolize a leak's site with its linkage name: a generic's carries the type it was made for. Then line the leak up against the sweep's steps: the steps where it appears and the steps where it does not name the owner between them.**
