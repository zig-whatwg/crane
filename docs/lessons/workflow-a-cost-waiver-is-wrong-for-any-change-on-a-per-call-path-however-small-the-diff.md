# Workflow: A cost waiver is wrong for any change on a per-call path, however small the diff reads

**Date**: 2026-12-09
**Lesson**: A change that adds work on a per-call path (a setter, a getter, a method a page can call in a loop) gets its cost pair, however small its diff reads. What a change costs is measured, not read off the lines it adds.

**Why**: The cost of a few added lines depends on what the compiler and the build mode do with them. Growing a struct a hot function copies, sorts or fills changes every operation that touches that struct, through code the diff never shows: a std function's buffer, a copy that becomes a memcpy call, a different inlining.

**What Happened**: Lane cookie1 (the DevTools protocol's cookie commands) changed the Document and CookieStore cookie SET paths to pass a source, and grew `Cookie` by about 20 bytes. Its cost pair was waived (ruling cookie1-6): the added path work read as a few field writes. Lane stylerecalc1's later pair, which happened to span main's interval, read storage.cookie-set-get instructions 1.038 on every launch. Lane cookiecost1 attributed the whole 1.038 to cookie1 and profiled it: the sort in every `document.cookie` read fills a 512-element cache of `Cookie` in ReleaseSafe, so the new bytes cost about +1,960 instructions an operation ([std.mem.sort fills 512 elements of T on every call in ReleaseSafe](performance-std-mem-sort-fills-512-elements-of-t-on-every-call-in-releasesafe.md)). The regression reached main and waited a day for a pair that measured it only by accident.

**Fix**:
1. Waive a pair only for a change that no per-call path reaches: docs, tests, tools, build steps the consoles do not link.
2. A change on a setter, getter or other per-call path, or to a struct such a path copies, sorts or fills, runs at least the targeted pair `merge_gate --cost-plan` prints. Since costfast1, a targeted adaptive pair takes minutes.
3. When a pair over an unrelated interval reads a row moving, attribute it at once: build the interval's consoles on the timing host and time each merge on its own, its page alone, 15 launches a side.

**Takeaway**: **Never waive the cost pair of a change on a per-call path: measured cost need not match the visible additions, and a targeted pair costs minutes.**
