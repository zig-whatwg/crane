# Testing: A Zig compile step nothing reads is never linked - a link check must ask for its binary

**Date**: 2026-11-30
**Lesson**: In Zig 0.17's build system, a Compile step whose binary no step asks for (no `getEmittedBin()`, no install, no run) is built with `-fno-emit-bin`. It is analyzed and code-generated, but never linked. A build check meant to catch a LINK failure passes whatever the link would do, until something asks for the binary.

**Why**: `std.Build.Step.Compile` emits a binary only when one is requested: `getEmittedBin()` (which a Run, an install or another step calls) sets it, and without it the compile's command line carries `-fno-emit-bin`. A step that only `dependOn`s the compile (`check-tests` and similar compile-only steps) requests nothing. Undefined symbols are a linker error, so `-fno-emit-bin` cannot show them.

**What Happened**: Lane tools3 (queue 43): `zig build test -Dtest-file=tests/cli/mcp_flags_test.zig` failed to link (undefined `crane_SandboxAllocator_*`, the engine adapter's exports, which only its root's comptime block emits). The lane added `check-test-file` steps to catch it:
1. Each directory's configuration around an empty test file passed at the tree that still failed.
2. The exact failing file, built alone, passed with the fix removed too (a mutation run).

The lane first explained the empty file's pass from a mechanism ("nothing live references the wrapper, so the linker strips it") and reported that explanation to the integrator. It was a hypothesis. Diffing the compile's args file on the host against the failing `-Dtest-file` compile's showed the one difference: `"-fno-emit-bin"`. Neither check had ever linked. With `_ = alone.getEmittedBin();` the mutation fails to link with the same five undefined symbols. With the binary asked for, the per-directory empty-file check catches the class too: at the mutation, `tests-cli-alone` and `tests-browser-alone` fail with the same five symbols (194 of 198 steps). The mechanism the lane had first named was wrong.

**Fix**:
1. A check whose subject is the link asks for the binary: `_ = exe.getEmittedBin();` (or installs or runs it).
2. Prove every new build check RED against the change it guards (a mutation: remove the fix, run the check), before trusting a green.
3. When a check passes where it should fail, diff its command line against the failing one (the `@args` file Zig names in "failed command") before naming a cause.

**Takeaway**: **`dependOn(&compile.step)` compiles but does not link: a link check must request the binary, and must be shown failing with the fix removed before it counts.**
