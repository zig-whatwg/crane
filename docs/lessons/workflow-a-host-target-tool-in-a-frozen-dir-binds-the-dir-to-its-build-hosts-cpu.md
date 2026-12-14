# Workflow: A host-target tool in a frozen dir binds the dir to its build host's CPU

**Date**: 2026-12-13
**Lesson**: A frozen dir is only as portable as its least portable binary. `-Dcpu` (and the pool shim's `-Dcpu=apple_m1`) reaches only the modules built for the build's target. A tool built for `b.graph.host` is compiled for the build machine's own CPU whatever `-Dcpu` says, and Zig 0.17 has no option that changes the host target. If such a tool ships in a dir that moves between machines, it takes the build machine's CPU with it.

**Why**: build.zig built `perf_bench` for `b.graph.host` ("a tool: std only, on the host"). That was harmless while every cost console was built on the Mac that timed it. `perf_bench` is also the harness inside every frozen console dir (repl, repl.modes, perf_bench), and GH #435 builds a dir once and copies it to its siblings. The repl was portable (`apple_m1`, checked by `repl.modes`), but its harness was not, and nothing recorded that.

**What Happened**: Lane build435 (2026-12-13) planned to make chat.local's cost store a byte copy of chat3's. Before building the copy tool, it compared the native CPUs with `zig targets` on each Mac:
- chat.local is `apple_m4`;
- chat3 is `apple_m5`, with eight more features: cssc, hbc, mte, sme2p1, sme_b16b16, sme_f16f16, specres2, sve_b16b16;
- chat2 is `apple_a15`.
A chat3 console dir copied to chat.local would therefore carry M5 code in its perf_bench. cssc is the instruction class keepdrop1's gc_bench died of there (SIGILL at a `umin`, 2026-12-05: workflow-a-native-cpu-default-binds-every-pool-binary-to-the-mac-that-built-it.md). The other tools that ship in frozen dirs, wpt_ab and wpt_build_compare, were already built for `target`.

**Fix**:
1. build.zig: `perf_bench_module` and its five inline imports take `.target = target`, as wpt_ab's do ([ruling build435-4]). The harness then has the console's CPU, `apple_m1` on the Macs and `baseline` on Linux. It lands with the Linux baseline flip and the re-freeze of the stores, so no pair mixes harnesses.
2. `perf_bench toolchain` prints `tools_cpu=<builtin.cpu.model.name>`, the CPU the harness was compiled for, and every freeze writes it into BUILD_INFO.
3. `crane-pool.sh copy` refuses a dir whose perf_bench is not `apple_m1` or `x86_64` (no `tools_cpu=` counts as not portable) unless the destination has the build host's own CPU (the CPU brand compared on both ends). server1 and server2 pass that check; chat3 to chat.local does not.

**Takeaway**: **Before a dir moves between machines, check every binary in it, not the one you measure: a tool built for the build graph's host carries the build machine's CPU, whatever -Dcpu says.**
