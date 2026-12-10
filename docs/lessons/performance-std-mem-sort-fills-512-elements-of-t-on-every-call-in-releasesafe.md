# Performance: std.mem.sort fills 512 elements of T on every call in ReleaseSafe

**Date**: 2026-12-09
**Lesson**: `std.mem.sort` (`std.sort.block`) declares `var cache: [512]T = undefined;` before it looks at the length, and ReleaseSafe fills `undefined` with 0xAA. Every call therefore writes 512 x `@sizeOf(T)` bytes, even for a list of one, and that cost grows with every field the element type gains.

**Why**: Zig 0.17's lib/std/sort/block.zig:116 declares the cache at the top of `block`; the `items.len < 4` shortcut comes after it. Crane's product mode is ReleaseSafe, where `undefined` is filled (compiler_rt.fastMemset, 3 instructions per 16 bytes on arm64). For a large T the fill is bigger than the sort: `Cookie` is about 200 bytes, so each `document.cookie` read wrote about 100 KB of 0xAA.

**What Happened**: Lane cookiecost1 (GitHub #301). storage.cookie-set-get read instructions 1.038 after lane cookie1, which only added a few fields to `Cookie` and a field write or two on the set path; main had waived cookie1's cost pair. A window of the four consoles in main's interval put the whole 1.038 on cookie1 (snap1 read 1.000). A `sample` profile of both release consoles on a set-and-read loop found jar.CookieJar.retrieve -> sortCookies -> std.sort.block -> compiler_rt.fastMemset. That memset was half of the op at the base already (3,599 of 7,072 JS-entry samples). cookie1's ~20 bytes of new Cookie fields added 512 x 20 bytes of fill, about +1,960 instructions an op, which matches the measured 50.4k -> 52.4k.

**Fix**:
1. On a hot path that sorts a short list of a large T, sort by `std.sort.insertion` (stable, in place, no buffer) up to a small cutoff, and keep `std.mem.sort` above it, where the fill is shared out over the list's own work. The same comparator, both stable: the order is unchanged at every length, and a test pins it on either side of the cutoff (tests/cookiestore/cookiecost1_retrieval_order_test.zig).
2. Or sort indices or pointers (a small T) rather than the values.
3. Do not wrap a std function in `@setRuntimeSafety(false)`: the approved exception (Z2) covers only a buffer declaration Crane owns.
4. src/ had 128 `std.mem.sort` call sites on 2026-12-09; the hot ones with a large T are GitHub #302.

**Takeaway**: **In ReleaseSafe, `std.mem.sort` costs 512 x @sizeOf(T) bytes of 0xAA fill per call whatever the length: on a per-call path, sort a short list of a large T by insertion, or sort indices instead.**
