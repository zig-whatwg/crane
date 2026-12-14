# Workflow: A native CPU default binds every pool binary to the Mac that built it

**Date**: 2026-12-06
**Lesson**: Zig's default target CPU is the build machine's own. The pool's Macs are three CPU generations: chat.local is an M4 Pro, chat2 an M2 and chat3 an M5 Pro. A binary built natively on the newest one may hold instructions the others lack. crane-pool moves a mirror's binaries to whichever host is open. So the pool's default must be a CPU every one of its Macs has, with native as an explicit choice.

**Why**: `crane-pool.sh wpt <mirror>` runs on the open host with the most free runner tokens, and `pool_follow` copies the mirror's zig-out and <mirror>-bins there. Nothing recorded which CPU a binary was built for. The Mach-O CPU subtype is ARM64_ALL whatever -Dcpu was. The published consoles were already built -Dcpu=apple_m1 (memory "Perf CPU target apple_m1"); a lane's measurement bins built with a plain `zig build` were not.

**What Happened**: On 2026-12-05 lane keepdrop1's gc_bench, built on chat3, ran on chat.local and died of SIGILL at a FEAT_CSSC `umin` (keepdrop1 recorded the incident and its by-hand fix, building its measurement bins -Dcpu=apple_m1: workflow-bins-the-pool-may-move-need-a-portable-cpu-target.md). Its fault handler then hit the same kind of instruction in Zig std's unwinder and spun for 3 h 28 min (debugging-a-fault-inside-a-fault-handler-spins-forever-on-macos-while-its-signal-is-blocked.md). Refusing to move such binaries was considered and set aside: it only narrows where the trap can spring, and binaries meant to move would still be built for one host ([ruling infra1-5]).

**Fix**: Lane infra1, queue 255:
1. The pool's zig shim (tmp/remote/zig-shim.sh, ~/crane-bin/zig on each host) adds -Dcpu=apple_m1 on macOS to any Crane `zig build` that names no -Dcpu and no -Dtarget, and says so on stderr.
2. An explicit -Dcpu (native included) wins. So does a -Dtarget build, such as the nightly's cross builds. Other trees, other zig commands and Linux pass through. The decision for Linux waits for the second Linux host.
3. tmp/remote/zig-shim-selftest.sh pins the rules with a fake zig.
4. The rollout recompiles each macOS mirror once (a CPU change changes every cache key). It went to one host at a time - chat2, then chat3, then chat.local - each followed by a real build, with the mirrors named to the integrator beforehand so the lanes could be warned.

**Status** (2026-12-13, lane build435, GH #435, [ruling build435-1]): the Linux decision is made. The shim adds `-Dcpu=baseline` on Linux as it adds `-Dcpu=apple_m1` on macOS, because a change is now built once per machine type and copied to the sibling server, and baseline is the Linux release console's CPU, which WPT runs in production. The shim also does not reach every binary: a tool built for the build graph's host (perf_bench, until build435's build.zig line) stays native whatever `-Dcpu` says (workflow-a-host-target-tool-in-a-frozen-dir-binds-the-dir-to-its-build-hosts-cpu.md).

**Takeaway**: **In a pool that moves binaries between machines, the default CPU target is the oldest machine's, and native is something a command asks for by name.**
