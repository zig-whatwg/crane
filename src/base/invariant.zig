//! Crane's checks that name their own site (queue 273).
//!
//! `std.debug.assert(ok)` is `if (!ok) unreachable;`. In ReleaseSafe every
//! failed `unreachable` calls the same panic handler with the same message,
//! and LLVM tail-merges identical noreturn calls inside a function: several
//! checks branch to ONE `bl`, whose DWARF location is line 0. A crash's pc
//! then names no check, and the stack trace prints an unrelated line - the
//! nightly's NATIVE-2 crash in queueLongAnimationFrameEntry, whose four
//! checks all landed on one call. Zig has no `nomerge` for its safety calls
//! (codeberg.org/ziglang/zig/issues/37915).
//!
//! Here each check site calls a function of its own: `assertionFailed`,
//! `failSafe` and `unexpectedSafe` are generic over the comptime `@src()`
//! of the site, so every site is one instantiation, a different callee, and
//! no two sites' calls are identical instructions that LLVM could merge or
//! sink into one (measured: three asserts, three calls, DWARF call lines
//! 13, 14, 15 where std.debug.assert's one call reads line 0). The message
//! is a comptime constant naming the site:
//!
//!   assertion failed at dom:frame_timing.zig:734:5 in queueLongAnimationFrameEntry
//!   invariant failed at css:values.zig:88:20 in parseUnit\n<what>
//!   unexpected error OutOfMemory at html:tokens.zig:590:31 in emit
//!
//! Line 1 has one grammar, which the crash reporter reads (tools/crash_report.zig,
//! queue 270b): `<kind> at <module>:<file>:<line>:<column> in <function>`,
//! where kind is one of `kinds`, or `unexpected error <Name>`. `fail`'s own
//! words go on line 2: the crash log keeps them; the report sends line 1.
//! `<module>` is the compile's name for the module (an import name, "root"
//! for the compile's root module) and `<file>` is relative to the module's
//! root directory: Zig does not give a repository path at compile time.
//!
//! What a crash shows (measured on the pinned Zig, aarch64-macos, lane
//! assert1):
//! - `fail` and `unexpected` are a direct call at the user's line, so the
//!   trace's first frame IS the site, in any symbolizer.
//! - `assert` is inline - a check costs a compare and a branch, never a
//!   call - so its call sits in this file's body, inlined at the site.
//!   Each site still has its own call and its own pc, and the DWARF
//!   inlined-subroutine record of that pc names the site's line (atos -i,
//!   llvm-symbolizer, the panic-sites tool of queue 270). But Zig's own
//!   symbolizer, which the crash handler and the crash report use, ignores
//!   inline callers (std/debug/Dwarf.zig `getSymbols`:
//!   `_ = resolve_inline_callers;`): its first frame reads "invariant.zig
//!   in assert" and drops the function holding the check, as it reads
//!   "debug.zig:442 in assert" for std.debug.assert. The MESSAGE names the
//!   site; read it first.
//!
//! Semantics per mode, as std.debug.assert's:
//! - Debug and ReleaseSafe (`std.debug.runtime_safety`): a failed check
//!   panics with the site's message.
//! - ReleaseFast and ReleaseSmall: `assert` is `if (!ok) unreachable;`,
//!   `fail` and `unexpected` are `unreachable` - the optimizer's assumption,
//!   exactly as std.debug.assert; the ReleaseFast machine code of a function
//!   using `assert` is the same as with std.debug.assert
//!   (tests/infra/invariant_sites_test.zig).
//!
//! Every Crane module imports this one (build.zig `addCraneModules`).
//! `zig build lint-invariants` counts what is left of std.debug.assert and
//! bare `unreachable` in src/ (tools/lint_invariants.zig).

const std = @import("std");
const SourceLocation = std.builtin.SourceLocation;

/// Whether a failed check panics (Debug, ReleaseSafe) or is the optimizer's
/// assumption (ReleaseFast, ReleaseSmall). std.debug.runtime_safety, the
/// mode std.debug.assert's `unreachable` follows.
const safe = std.debug.runtime_safety;

/// Line 1's kinds, in the order of `assert` and `fail` (the crash
/// reporter's closed list checks itself against this one).
pub const kinds = [_][]const u8{ assertion_kind, invariant_kind };
pub const assertion_kind = "assertion failed";
pub const invariant_kind = "invariant failed";
/// `unexpected`'s line 1 starts with this, then the error's name.
pub const unexpected_prefix = "unexpected error ";
/// Between the kind and the site, and between the site and the function.
pub const site_separator = " at ";
pub const fn_separator = " in ";

/// Asserts `ok`, as std.debug.assert does, naming this site when it fails:
/// `invariant.assert(list.items.len == 0, @src());`. The check is inline
/// (a compare and a branch); only a failure makes a call.
pub inline fn assert(ok: bool, comptime src: SourceLocation) void {
    if (comptime !safe) {
        // std.debug.assert's body: the optimizer may assume `ok`.
        if (!ok) unreachable;
        return;
    }
    if (!ok) {
        @branchHint(.cold);
        assertionFailed(src);
    }
}

/// An invariant that does not hold - an `unreachable` the code relies on:
/// `else => invariant.fail(@src(), "the tokenizer emits no other kind")`,
/// `x orelse invariant.fail(@src(), "a connected node has a document")`.
/// `what` says the invariant in words (never empty); it is line 2 of the
/// message. A direct call at the site, so the trace's first frame is it.
pub const fail = if (safe) failSafe else failFast;

/// An error the code relies on never getting - `catch unreachable`:
/// `bufPrint(&buf, "{d}", .{n}) catch |err| invariant.unexpected(err, @src())`.
/// The message names the error. A direct call at the site.
pub const unexpected = if (safe) unexpectedSafe else unexpectedFast;

/// Line 1 for `kind` at `src` (a comptime constant).
pub fn siteMessage(comptime kind: []const u8, comptime src: SourceLocation) []const u8 {
    return comptime std.fmt.comptimePrint("{s}{s}{s}", .{ kind, site_separator, siteText(src) });
}

/// `<module>:<file>:<line>:<column> in <function>`.
fn siteText(comptime src: SourceLocation) []const u8 {
    return comptime std.fmt.comptimePrint("{s}:{s}:{d}:{d}{s}{s}", .{ src.module, src.file, src.line, src.column, fn_separator, src.fn_name });
}

/// `fail`'s whole message: line 1, then its words on line 2.
pub fn failMessage(comptime src: SourceLocation, comptime what: []const u8) []const u8 {
    comptime checkWhat(what);
    return comptime siteMessage(invariant_kind, src) ++ "\n" ++ what;
}

fn checkWhat(comptime what: []const u8) void {
    if (what.len == 0) @compileError("invariant.fail needs `what`: the invariant in words, which the panic message carries");
    if (std.mem.indexOfScalar(u8, what, '\n') != null) @compileError("invariant.fail's `what` is one line (line 2 of the message)");
}

// One function per site: each is generic over the site, so no two sites
// call the same function (the point of this file). `@returnAddress()` is
// the site's own pc, so the trace starts there, as it does for Zig's own
// safety panics.

noinline fn assertionFailed(comptime src: SourceLocation) noreturn {
    @branchHint(.cold);
    std.builtin.panic.call(comptime siteMessage(assertion_kind, src), @returnAddress());
}

noinline fn failSafe(comptime src: SourceLocation, comptime what: []const u8) noreturn {
    @branchHint(.cold);
    std.builtin.panic.call(comptime failMessage(src, what), @returnAddress());
}

inline fn failFast(comptime src: SourceLocation, comptime what: []const u8) noreturn {
    comptime checkWhat(what);
    _ = src;
    unreachable;
}

noinline fn unexpectedSafe(err: anyerror, comptime src: SourceLocation) noreturn {
    @branchHint(.cold);
    unexpectedPanic(@errorName(err), comptime site_separator ++ siteText(src), @returnAddress());
}

inline fn unexpectedFast(err: anyerror, comptime src: SourceLocation) noreturn {
    _ = err;
    _ = src;
    unreachable;
}

/// `unexpected`'s message, made at run time (the error's name is not
/// comptime), shared by every site: each site's own function passes its
/// site text and its pc.
noinline fn unexpectedPanic(name: []const u8, site: []const u8, ret_addr: usize) noreturn {
    @branchHint(.cold);
    var buffer: [512]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buffer);
    w.print("{s}{s}{s}", .{ unexpected_prefix, name, site }) catch {};
    std.builtin.panic.call(w.buffered(), ret_addr);
}
