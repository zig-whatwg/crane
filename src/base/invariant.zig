//! Crane's checks that name their own site (queue 273) - RED STUB: the API
//! with std.debug.assert's behaviour, so tests/infra/invariant_sites_test.zig
//! fails for the reason it exists (merged panic calls, no site in the
//! message). The next commit makes each site its own call.

const std = @import("std");
const SourceLocation = std.builtin.SourceLocation;

pub const kinds = [_][]const u8{ assertion_kind, invariant_kind };
pub const assertion_kind = "assertion failed";
pub const invariant_kind = "invariant failed";
pub const unexpected_prefix = "unexpected error ";
pub const site_separator = " at ";
pub const fn_separator = " in ";

pub inline fn assert(ok: bool, comptime src: SourceLocation) void {
    _ = src;
    std.debug.assert(ok);
}

pub inline fn fail(comptime src: SourceLocation, comptime what: []const u8) noreturn {
    _ = src;
    _ = what;
    unreachable;
}

pub inline fn unexpected(err: anyerror, comptime src: SourceLocation) noreturn {
    _ = err;
    _ = src;
    unreachable;
}
