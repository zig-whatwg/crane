# Debugging: A merged panic call names no check - give each check a callee of its own

**Date**: 2026-12-06
**Lesson**: In ReleaseSafe, LLVM tail-merges a function's identical panic calls, so the pc of a failed std.debug.assert or `unreachable` names no check. A check whose failure path calls a function generic over its comptime `@src()` has a callee no other site shares, so nothing can merge it, and the message can name the site. Read that message first: Zig's own symbolizer drops inline frames.

**Why**: Every failed `unreachable` in a safe build calls the same panic function with the same arguments. Identical noreturn calls are exactly what LLVM's tail merging folds into one, and the folded call's DWARF location is line 0 (codeberg.org/ziglang/zig/issues/37915). Zig exposes no `nomerge`. Two calls are only identical if they call the same function, so one function per site defeats the merge by construction, not by heuristic.

**What Happened**:
- **The crash.** The nightly's NATIVE-2 crash in `queueLongAnimationFrameEntry` (queue 269) had four checks branching to one `bl reachedUnreachable`. The trace printed an unrelated line (272:47), and nothing said which check had failed.
- **The measurement.** Lane assert1 measured the issue's repro on the pinned Zig (aarch64-macos, `zig build-obj -O ReleaseSafe`):
  - three std.debug.assert calls compile to ONE call, whose DWARF `call_line` is 0;
  - three `invariant.assert(ok, @src())` calls compile to three calls, with `call_line` 13, 14 and 15;
  - the hot path is the same instructions either way;
  - in ReleaseFast the two versions of the function folded to one address.
- **The first trace.** The fixture's ReleaseSafe trace, written by Zig's own symbolizer, still began "invariant.zig:12 in assert" for every assert site, and it did not print the function that held the check. std/debug/Dwarf.zig's `getSymbols` does `_ = resolve_inline_callers;`, so an inlined frame's caller is never resolved. The crash handler and the crash report use the same symbolizer.
- **The fix for frames.** `invariant.fail` and `invariant.unexpected` are the per-site function itself, called directly at the site, so their first frame is the site's own line. `assert` stays inline: a check must cost a compare and a branch, never a call. Its site is in the message, and in the pc for an inline-aware symbolizer (atos -i, llvm-symbolizer).

**Fix**:
1. Write a check as `invariant.assert(ok, @src())`, `invariant.fail(@src(), "<the invariant>")` or `invariant.unexpected(err, @src())` (src/base/invariant.zig). `zig build lint-invariants` ratchets what is left of std.debug.assert and bare `unreachable` in src/.
2. To tell distinct failure paths apart, make the callee distinct: a function generic over a comptime site argument. One shared function given each site's constants was not measured, and it is no guarantee: LLVM's common-code sinking may merge calls that differ only in their operands.
3. Pin it with a run, not a disassembly: tests/infra/invariant_sites_test.zig fails three checks of one function in a ReleaseSafe fixture and compares the panic's return addresses. Its std.debug.assert half expects ONE address. That expectation is the tripwire for Zig shipping `nomerge`.
4. Reading a crash: line 1 of the panic message names the site (`<kind> at <module>:<file>:<line>:<col> in <fn>`). Trust it over an assert's first frame.

**Takeaway**: **Two failure paths stay apart only if their calls differ: give each check a callee of its own (generic over `@src()`), and read the message, not the first frame, when Zig's symbolizer has inlined the check away.**
