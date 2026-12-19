# Performance: Measure a pipeline step by doing it twice in one binary

**Date**: 2026-12-18
**Lesson**: To split a call's cost into the steps of a pipeline, build one scratch binary in which an environment switch makes exactly one step run twice, and difference the call's two-point count with the switch on and off: the difference is that step, counted, with no profile in between.

**Why**: A pipeline that crosses threads and shares its helpers (the allocator, memcpy, hashing, the writer) cannot be split by function: a flat profile skids on the pool's AMD hosts, and branch stacks credit a helper to no step. A step done twice costs the machine exactly one more step, wherever its instructions land. And `perf record -j any,u` at a small period throttles: the kernel drops samples when the rate is too high, so samples x period undercounts (by half, on a 15-billion-instruction launch at a period of 100,003), and the two launches of a two-point difference are cut by different amounts.

**What Happened**: Lane snap2 (GitHub #618) had to split MCP take_snapshot's cost over the accessibility tree into writing the tree's JSON, carrying it, parsing it, building the AXNode tree and printing. A scratch build of main had `SNAP2_DOUBLE=ser|parse|rebuild|keep|format`, each doing one step twice (the patch kept in tmp/, never committed). With 7 launches at K=1 and K=5 calls (5 for the doubled runs), every step came out with a spread under 0.2%: on the documentation page the parse was 887 M of the 1,197 M over the tree, the serializer 310 M, the AXNode build 85 M. Branch stacks at period 100,003 read 1,301 M for a call perf stat put at 2,780 M; at period 400,009 samples x period matched perf stat (2,207.1 against 2,207.5 M) and the function shares could be read as counts.

**Fix**:
1. Put the switch where the step is one call (encode, parse, build, print), read it with `std.c.getenv` on each call (a few hundred instructions), and build the binary once: with the switch unset it is the base.
2. Run each switch at two call counts per launch and difference: (K5 - K1)/4 with the switch, less the same without it.
3. A step that fills a cache on its first run (a memo on a node) reads low when doubled: say so beside its figure.
4. For branch stacks, raise the period until samples x period agrees with perf stat's count for the same launch; only then read a function's share as instructions.

**Takeaway**: **A step done twice costs exactly one more step: difference the two-point counts with one step doubled, and check branch-stack samples x period against perf stat before trusting their totals.**
