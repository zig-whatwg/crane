//! Subprocess fixture for tests/infra/invariant_sites_test.zig (queue 273):
//! three failing checks of each kind in one function, built ReleaseSafe and
//! ReleaseFast (build.zig, the tests/infra suite). `<kind> <k>` fails check
//! k (1-3) of that kind; the panic handler prints the message, the panic's
//! return address as an offset from `main`, and the symbolized trace.
//! `same` prints whether the std.debug.assert and invariant.assert versions
//! of one function are the same machine code (folded to one address).
//!
//! The SITE markers are read by the test: keep each on its check's line.

const std = @import("std");
const invariant = @import("invariant");

pub const panic = std.debug.FullPanic(onPanic);

fn onPanic(msg: []const u8, first_trace_addr: ?usize) noreturn {
    @branchHint(.cold);
    const address = first_trace_addr orelse @returnAddress();
    const t = std.debug.lockStderr(&.{}).terminal();
    t.writer.print("message: {s}\noffset: {d}\ntrace:\n", .{ msg, offsetFromMain(address) }) catch {};
    std.debug.writeCurrentStackTrace(.{ .first_address = address, .allow_unsafe_unwind = true }, t) catch {};
    t.writer.writeAll("end\n") catch {};
    t.writer.flush() catch {};
    std.debug.unlockStderr();
    std.process.exit(3);
}

/// An address as an offset from `main`: the same in every run, whatever
/// the load address.
fn offsetFromMain(address: usize) isize {
    return @bitCast(address -% @intFromPtr(&main));
}

export fn invariant_fixture_std(a: u32, b: u32, c: u32) u32 {
    std.debug.assert(a != 0); // SITE std 1
    std.debug.assert(b != 1); // SITE std 2
    std.debug.assert(c != 2); // SITE std 3
    return a +% b +% c;
}

export fn invariant_fixture_assert(a: u32, b: u32, c: u32) u32 {
    invariant.assert(a != 0, @src()); // SITE assert 1
    invariant.assert(b != 1, @src()); // SITE assert 2
    invariant.assert(c != 2, @src()); // SITE assert 3
    return a +% b +% c;
}

export fn invariant_fixture_fail(a: u32, b: u32, c: u32) u32 {
    if (a == 0) invariant.fail(@src(), "a is never 0"); // SITE fail 1
    if (b == 1) invariant.fail(@src(), "b is never 1"); // SITE fail 2
    if (c == 2) invariant.fail(@src(), "c is never 2"); // SITE fail 3
    return a +% b +% c;
}

const Refused = error{ First, Second, Third };

noinline fn refuse(when: bool, err: Refused) Refused!u32 {
    if (when) return err;
    return 1;
}

export fn invariant_fixture_unexpected(a: u32, b: u32, c: u32) u32 {
    const x = refuse(a == 0, error.First) catch |err| invariant.unexpected(err, @src()); // SITE unexpected 1
    const y = refuse(b == 1, error.Second) catch |err| invariant.unexpected(err, @src()); // SITE unexpected 2
    const z = refuse(c == 2, error.Third) catch |err| invariant.unexpected(err, @src()); // SITE unexpected 3
    return a +% b +% c +% x +% y +% z;
}

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    var out_buf: [256]u8 = undefined;
    var out = std.Io.File.stdout().writer(init.io, &out_buf);
    const w = &out.interface;
    if (args.len == 2 and std.mem.eql(u8, args[1], "same")) {
        // The addresses as numbers, compared by the test: a comparison
        // here could be folded before the functions are.
        try w.print("std: {d}\nassert: {d}\n", .{ offsetFromMain(@intFromPtr(&invariant_fixture_std)), offsetFromMain(@intFromPtr(&invariant_fixture_assert)) });
        return w.flush();
    }
    if (args.len != 3) return error.Usage;
    const k = try std.fmt.parseInt(u32, args[2], 10);
    const a: u32 = if (k == 1) 0 else 5;
    const b: u32 = if (k == 2) 1 else 5;
    const c: u32 = if (k == 3) 2 else 5;
    const kinds = .{
        .{ "std", invariant_fixture_std },
        .{ "assert", invariant_fixture_assert },
        .{ "fail", invariant_fixture_fail },
        .{ "unexpected", invariant_fixture_unexpected },
    };
    inline for (kinds) |kind| {
        if (std.mem.eql(u8, args[1], kind[0])) {
            try w.print("returned: {d}\n", .{kind[1](a, b, c)});
            return w.flush();
        }
    }
    return error.Usage;
}
