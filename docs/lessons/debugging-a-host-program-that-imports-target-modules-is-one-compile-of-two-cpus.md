# Debugging: A host program that imports the target's modules is one compile of two CPUs

**Date**: 2026-12-14
**Lesson**: A build-time tool built for `b.graph.host` must import modules built for the host. If it imports modules built for the build target, Zig compiles one program with two CPU feature sets, and the self-hosted x86_64 backend can then fault on the stack alignment between them. `zig build check-one-target` (part of `zig build test`, also run under -Dcpu=baseline) holds it.

**Why**: Each module keeps its own target. Code compiled for a native AVX CPU assumes the 32-byte stack alignment that its native callers keep. A caller compiled for a baseline CPU keeps 16. std's `containsAtLeastScalar` does not realign its frame, so a baseline caller reaches `vmovdqa 0x80(%rsp), %ymm0` with %rsp 16 mod 32, and the CPU raises a General protection fault. A native configuration hides the bug, because there the target IS the host.

**What Happened**: GH #458: right after the pool's Linux shim began passing -Dcpu=baseline (12-14, 4:30 AM ET), `zig build test` on server2 crashed in codegen-check with "General protection exception (no address available)". The frames were std.mem.containsAtLeastScalar <- Io.Threaded.pathToPosix <- Dir.deleteTree <- drift.zig:170. Lane disk445 took these steps:
- It ran the cached codegen exe under lldb. That gave the faulting instruction and %rsp. 4 of 4 runs crashed, with environment padding of 0, 1, 16 and 24 bytes, so the entry stack was not the cause.
- It found the mix in build.zig: codegen and idl-scanner were built for `b.graph.host`, but imported webidl, codegen, infra, host, clock and invariant built for `target`.
- It reduced the crash to two modules: a native root, and a baseline module that calls `std.Io.Dir.deleteTree`. Only native-root + baseline-module crashed; the other three combinations ran. Main filed that for Zig upstream.
- The first cure, narrowing the shim so Debug builds are native again, only hid the mix. Release builds, which keep -Dcpu=baseline, still ran host tools.

**Fix**:
1. `checkOneTargetPerCompile` (step `check-one-target`) walks every compile the top-level steps reach, and fails for each imported module that names a target other than the compile's own. It compares triple, CPU model and features. `zig build test` runs it in its own configuration and in a sub-configure under -Dcpu=baseline. Red before the fix: 12 failures, codegen and idl-scanner times six modules.
2. `forHost` gives a host program a copy of each such module built for the host, with its imports copied the same way, once per module. A copy may link the C library, because each compile takes libc for its own target. A module that compiles C or links anything else cannot be copied, and fails the configuration by name. Green: check-one-target under -Dcpu=baseline passes, and `zig build codegen-check -Dcpu=baseline` runs 7/7 where it crashed before.
3. The snapshot generator also has a host root over target modules. Under a CPU flag, though, the build runs the target-built product generator (`productGenerator`). The check walks only what the top-level steps reach, so it would name that generator the day it ran.

**Takeaway**: **A program built for the host imports only modules built for the host. Check it in a configuration whose target differs from the host, because a native configuration cannot show the mix.**
