# Debugging: Attribute an allocator's cost with same-tree variants that each remove one mechanism

**Date**: 2026-11-30
**Lesson**: To find what a hardened allocator costs, compare the tip with builds of the SAME tree, each with one mechanism switched off: general memory back on libc, then no quarantine, then also no zeroing or verify. Do not compare against the pre-merge commit. Measure instructions and memory for each variant.

**Why**: A cost pair against the commit before the allocator merged also measures every lane that landed since. A hypothesis about the mechanism ("quarantined blocks keep spans from emptying") read off a figure carries no information about which mechanism pays until that mechanism is removed alone.

**What Happened**: cost1 measured batch B1 against its base 36e37adcc: instructions 1.026 geomean, memory-pass peak 1.084. It suggested that quarantined or cached blocks kept `.objects` spans from emptying. Lane hardfix3 checked this against main a42968317 and found the old base was no allocator measure there. Against v-host, style.inner-text's instructions were 0.48 of the same tree's on the old base, and the curl write path had moved onto the main thread. So the lane built four scratch consoles of a42968317 (never committed) and ran them with perf_bench on chat.local:
- v-host: darwin `general_memory = .platform_allocator`, the same tree on libc. This is the cost of the general pools.
- v-noq: no general-objects quarantine.
- v-noqz: also no zero-on-free or verify-on-reuse.
- v-cap: the old thrash cap of 32 spans.

What they showed, as instructions above v-host:
- fetch.data-url-text +7.2% = quarantine 4.3 + zero/verify 2.8 + the rest 0.1.
- observers.mutation-deliver +6.9% = 3.0 + 1.7 + 2.2.
- fetch.loopback-br +11.7% = 0 + 0 + 11.9. All of it was span and huge-block syscalls and page faults.

On memory, noqz/tip was 0.98-1.02 on every steady, peak and collected figure, apart from three steady rows and one peak. The protections cost almost no memory, so the span-retention hypothesis is refuted for the quarantine. The memory came from three places, each found with footprint(1) by owner and a variant:
- the adaptive retention cap (512 spans, 8 MiB a partition, while a loop runs). v-cap took 4.6 MB off create-element's peak, but parser.* time rose 8-10%.
- partly filled class spans.
- one live block, the wrapper cache's map at its 1.1 MB shrink floor, named by a scratch console that recorded allocation sites plus atos.

The step-1 profile was /usr/bin/sample of one workload per launch (a shim page filter) tip vs v-host, and its allocator frames split by mechanism. It named the same causes as points of the main thread, in an afternoon. Each fix (D1-D6) then targeted one measured cause.

**Fix**:
1. Build the same-tree baseline first: the platform's switch back to the host allocator (a scratch patch to `general_memory`).
2. Add one variant per protection to remove (quarantine, zero/verify), each a few-line scratch patch, built in a second worktree with its own mirror.
3. Run perf_bench as mechanism passes, not windows (`.hardfix3/instr.sh`: three engines as crane, crane_base and crane_control; MEMPASS=1 for the ring-off, one-magazine, --collected pass). Split each row's instructions as tip-noq, noq-noqz, noqz-libc.
4. For held memory, run footprint(1) by owner at the benchmark's own marks (shim the harness to log its marks), then a site-recording console for the largest live block.

**Takeaway**: **Measure an allocator's cost against the same tree on libc, and remove one mechanism per build: the split tells you which part pays, and the old base cannot.**
