# Testing: A steady figure after a loop that allocates little on V8's heap reads the young generation's phase - trace the collections against the marks before bisecting

**Date**: 2026-12-10
**Lesson**: A workload whose garbage is native memory behind small wrappers, freed only when a collection takes the wrappers, reads its settle figure from wherever V8's new space stood when the loop began. Before bisecting a moved steady figure: read the collected figure and both passes, count each build's V8 bytes per operation (deterministic), and trace the collections against the page's marks. A bisect on the settle coin measures nothing.

**Why**: `querySelectorAll` makes a static NodeList that holds its 200 nodes, about 4 KB of Crane's heap per call (src/dom/node_holds.zig `Holder.hold`). V8 sees about 16 B of its own heap and about 340 B of the C++ heap per call, and no external bytes: Crane's external-memory figure counts nodes, and the call makes none. Over perf_bench's 7,500 calls the loop adds about 120 KB to a 1 MB new space and about 30 MB to the footprint. The garbage leaves at the next scavenge. That scavenge falls inside the 500 ms settle only if the harness's own small allocation fills the new space, which depends on everything allocated before the loop.

**What Happened**: Perf round 14 (GH #319) read `dom.query-selector-all` and `dom.matches` "memory after the workload" at 59.8 and 59.9 MB against round 13's 19.4 and 19.5, with the round-13 console reading 20.6 in the same window. Lane qsmem1 planned a 146-merge bisect, then found:
- only steady moved: end, peak and collected were equal;
- the control was a coin. On chat.local it collected in the settle in 2 of 7 launches in the lane's window, against 5 of 5 in each round. On chat2 (24 GB M2) neither build ever did. On Linux each side did in 1 of 9;
- on the memory pass neither build ever collected in the settle, and the tip read 1 MB lower on every row.

Traced consoles (`-Dv8-extra-flags="--trace-gc --trace-gc-nvp"`, run under `stdbuf -oL` so V8's lines and the page's `console.log` marks keep their order) showed that every collection on the page was a scavenge on allocation failure. A settle drop was exactly one scavenge between QSA's end and settled marks. Otherwise the first scavenge came in the next workload's setup. Per call, the tip allocated 16.12 B on V8's heap against 15.36 B, the same about 340 B of C++ heap, and no external memory. At page load it allocated 160 KB less: an improvement that moved the phase.

**Fix**:
1. Read end, peak, steady and collected for every launch, on both the default and the memory pass, and the same rows on a second host. A figure that moves only on steady, on one host, in some launches, is the collector's phase.
2. Get a deterministic per-operation number before any bisect. Use a traced console (`-Dv8-extra-flags="--trace-gc --trace-gc-nvp"`) on a `data:` page with 0 and with N operations. Sum `"allocated"` over every collection, including the exit's low-memory one, and divide the difference by N. The C++ heap is `start_global_consumed_size - start_old_gen_consumed_size`.
3. Order the collections against the marks. Log each mark with `console.log` from a scratch copy of the harness, and run the console line-buffered: on Linux, a wrapper `repl` that `exec stdbuf -oL` the real one. V8's stdio output is otherwise block-buffered and cuts across the marks mid-line.
4. Bisect only a number that is deterministic per operation.

**Takeaway**: **When the garbage is native and the wrapper is small, the settle figure says where V8's new space stood, not what the workload keeps: count bytes per operation and trace the collections against the marks before you bisect.**
