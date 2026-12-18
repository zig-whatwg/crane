# Performance: On the pool's AMD hosts, attribute instructions with branch stacks, not a flat profile

**Date**: 2026-12-18
**Lesson**: A flat `perf record -e instructions:u` profile on linux-1 and linux-2 credits instructions to the wrong functions. Attribute a hot path with branch stacks (`perf record -j any,u`), and check every share against a two-point count of a micro case that isolates the step.

**Why**: These hosts (AMD Ryzen AI MAX+ 395) allow a user to open only imprecise sampling: `instructions:upp`, `cycles:upp` and `ibs_op//` all fail at `perf_event_paranoid = 2`, and `-g` call graphs do not open either. An imprecise sample is taken some cycles after its counter overflowed, so it lands on the instruction after whatever stalled the pipeline. A `lock add` or an atomic load then draws the samples of the instructions before it onto its neighbour. Branch stacks (AMD's LBR v2, `-j any,u` and `-j call,u`) do open. A branch record holds exact source and target addresses, and between two consecutive taken branches of one sample the code ran straight (the AutoFDO method), so ranges of code can be credited without skid.

**What Happened**: Lane gebn1 (GitHub #595) profiled one `document.getElementsByName(...)` iteration (6,200 instructions) with a flat instruction profile.
- It credited 1,085 instructions to `template_registry.wrapInstanceAsV8Object`. The annotation put 94% of that function's samples on the `mov` after `lock addq $0x1, isolate_ownership.check_count`.
- It credited 1,176 to the general allocator's `agentAlloc` and `agentFree`.
- The lane reported "`.id`'s copy is about 780 of its 1,200 instructions" to the integrator, from that profile.
Branch-stack attribution (tmp/gebn1/lbr.py in the lane's worktree, about 60 lines) gave about 25 per wrap and 194 for the allocation. The change that removed the copy measured -349 per `el.id` read in a two-point count (1,313 to 964), not -780. That agrees with the branch stacks, and the report had to be corrected. The same lane's first lazy NameWalk passed the walk's root and tables by value through its per-node loop. getElementsByName after a mutation then cost 3.9% more (1,537,290 against 1,480,355 per operation), a regression no profile had pointed at. Keeping the fields on the walk brought it back to 1.001.

**Fix**:
1. Count first. Give each step a micro case (one loop per part; lesson performance-decompose-a-dom-call-before-optimizing-it.md) and take its instructions per operation from two runs of `perf stat -e instructions:u` at two iteration counts, differenced.
2. To attribute within a case, record `perf record -e instructions:u -c 100003 -j any,u` and read `perf script -F brstack`. Resolve the addresses with `nm -C --defined-only` yourself: perf's `brstacksym` prints `[unknown]` for this binary, and `perf report -b` on branch data took over 13 minutes. For each sample, the range from entry k+1's target to entry k's source ran straight. Credit its bytes (about 4 a instruction) to the function that holds both ends, and scale the shares to the case's two-point count.
3. `-j call,u` gives exact caller counts: who calls a leaf, and how often.
4. Measure every change against its base with the same two-point cases before calling a saving, and re-run the neighbouring rows: a mutation row read the regression the targeted cases could not.

**Takeaway**: **On the pool's AMD hosts a flat instruction profile skids onto long-latency instructions: attribute with branch-stack ranges (`-j any,u`) and believe only the two-point count of the step.**
