# Testing: A per-item cost test compares bytes per item at two sizes

**Date**: 2026-12-13
**Lesson**: To prove an enumeration is O(1) per item, count the bytes the Browser's general memory hands out per item at two input sizes and require the larger size to cost no more per item than the smaller (within a small factor), instead of a fixed budget calibrated on one run.

**Why**: A fixed budget ("at most N allocations per call") has to be read off a green run, carries every constant of the paths around the call (the style read, the returned string, the binding's conversion) and goes stale when any of them changes. A per-call list build that grows with the input shows up as bytes per item growing with the input, whatever the constants are. Allocation COUNTS are a weak signal: an ArrayList that grows by doubling allocates O(log n) times for O(n) bytes, so the count per item barely moves while the bytes per item grow linearly.

**What Happened**: GH #424 (lane gcs424): `getComputedStyle(el)[i]` rebuilt the style's custom-property name list on every `length` and `item(i)`, and the binding's indexed getter reads `length` first. The red test ran a Browser with `.general_memory = .host` over a counting allocator, made 64 and then 512 custom properties on the root, and enumerated one computed style (`length`, `item(i)`, `cs[i]` for every index) after a first read. At main: 11,089 bytes per name at 64, 130,484 at 512 (11.8x); allocations per name only went from 21.7 to 47.9 (2.2x). The builder itself was O(n^2) too (`CustomProperties.names` searched the names already met for each entry), so main's enumeration was O(n^3): the nytimes.com loop that "did not finish in 900 s" measured 314 ms per element in the release console (20 elements, 6,274 ms), about 21 minutes for the 3,985. After the fix (the declaration keeps the list, holding a reference on the records it came from, and names() is one merge) the test passes, and the release console enumerates all 3,985 elements in 7.3 s (1.8 ms per element; 20 elements took 16 ms against main's 6,274), where a `sample` of the loop puts the name lists at 0.2% of the main thread and the rest in the per-call style read that by-name reads pay too.

**Fix**:
1. Build the Browser on a counting allocator with `.general_memory = .host`, so every realm and table allocation goes through it (tests/websocket/net3_receive_scratch_test.zig started this).
2. Warm the path once (the first read may build a cache), mark the counters, run the enumeration in one script, read the counters.
3. Assert `bytes_per_item(large) <= 2 * bytes_per_item(small) + slack`; print both sizes' items, allocations and bytes when it fails.
4. Pair it with exact tests of the cache's invalidation: the in-place change of the same object, and reference counts read around the single call that moves them.

**Takeaway**: **Bound per-item work by bytes per item at two sizes: a growth in the input shows as a ratio, with no budget to calibrate; allocation counts hide linear growth behind doubling.**
