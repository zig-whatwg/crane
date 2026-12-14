# Testing: Two hosts' builds of one commit match in loaded bytes, not in sha256

**Date**: 2026-12-13
**Lesson**: Two identical Linux servers built one commit in one mirror path with one toolchain, and the whole-file sha256 differed for every binary. Every loaded byte was the same: each section with the alloc flag and the program headers. The differences were all in sections that are never loaded: the debug sections (.debug_info, .debug_str, .debug_line and others) and, for perf_bench, .symtab and .strtab, which held the same strings in another order. So a whole-file checksum cannot show that two builds are the same program. Copying one build is also the only way two hosts can run byte-identical files.

**Why**: Zig's output is not reproducible in its non-loaded tables: the order of the symbol strings and the debug sections follows the parallel compile, not the source. The loaded image is what timing and behaviour depend on, and it was identical. The brief's expectation, "identical sha256 when flags match", held for loaded bytes only. GH #435 (build once per machine type, copy to the siblings) therefore rests on two things: a copy moves the same bytes, checked by its own SHA256SUMS on arrival, and a build's loaded image does not depend on which identical host made it.

**What Happened**: Lane build435 built 28dbce22e as `repl-exe perf-bench wpt-runner -Dwpt-runner-release -Dcpu=baseline` in mirror w3-l, first on server2 and then on server1, pinned (wpt-results/lanes/build435/proof/linux-server{2,1}-28dbce22e.log). Both servers run Ubuntu 26.04.1 with glibc 2.43, the same Zig and V8 by sha256, and the same CPU.
- repl: 334,569,368 bytes on both, sha256 8dae8182... against 7e491309...; 54.7 M bytes differ, the first of them 27 bytes into .debug_info.
- wpt_runner and perf_bench were 8 bytes apart in size, so the ELF header's section-table offset (byte 40) differed too.
A per-section comparison (readelf -S, then cmp of each alloc section at its own offset in each file) found all 28 alloc sections of repl and wpt_runner identical, all 25 of perf_bench identical, and the program headers identical.

**Fix**:
1. Prove two builds the same program by their loaded bytes: every SHF_ALLOC section plus the program headers on ELF, every segment's file content on Mach-O. Quote the per-section comparison ([ruling build435-8]).
2. Keep whole-file sha256 for what it does prove: that a copy is the bytes that were built (SHA256SUMS checked on arrival, and by `checkConsole` before a window). A guard that two consoles ARE one (`perf_bench window --same-console`) also stays on whole files: tip and base come from one mirror's cache, where the compile is a cache hit.
3. To have two hosts run byte-identical files, build once and copy (`crane-pool.sh copy`). A rebuild on the sibling is the same program, not the same file.

**Takeaway**: **A whole-file sha256 proves that a copy is the build; it cannot prove that two builds are the same program. Compare the loaded bytes, section by section, and copy when two hosts must run the same file.**
