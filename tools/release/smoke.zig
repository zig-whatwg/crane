//! The release smoke: the binary that ships, started as a user starts it -
//! `crane` with CDP and MCP on ephemeral ports and a one-line page - must
//! print `ran 42` from the page's console.log within `ready_timeout_s`, then
//! stop on Ctrl-C (SIGINT) with exit status 0 within `stop_timeout_s` (the
//! user, 2026-11-26: "the crane bin I should be able to close to ctrl-c").
//! The merge's release smoke (AGENTS.md "Before every commit") dumps a page
//! with the release crane; this one starts it as a user does, its
//! listeners and its log, and stops it. And it must start from
//! the snapshot built into it (GitHub #211): the binary runs from where the
//! build put it, beside no snapshot file, and a program that says it started
//! without one fails, however its page ran.
//!
//! `prefix` runs it under an emulator (qemu-aarch64 -L <libc>); an x86_64
//! macOS binary runs under Rosetta with no prefix (the kernel hands it on).
//! Its output goes to `log_path`, which is read back for the line and kept
//! for the report.

const std = @import("std");
const Io = std.Io;
const Allocator = std.mem.Allocator;

pub const page = "data:text/html,<script>console.log(\"ran\", 6*7)</script>";
pub const ready_timeout_s = 60;
pub const stop_timeout_s = 20;

pub const Result = struct {
    /// "ran 42" appeared.
    ran: bool,
    /// The exit status after SIGINT; null when it had to be killed.
    exit_status: ?u8,
    /// The program started from its snapshot: its output never said it
    /// started without one (`startedWithoutSnapshot`).
    snapshot: bool,
    /// The banner's first line (`crane <version> (<sha>)`), when printed.
    banner: []const u8,

    pub fn passed(r: Result) bool {
        return r.ran and r.snapshot and r.exit_status != null and r.exit_status.? == 0;
    }
};

/// What a process says when it starts without a snapshot (browser
/// process.zig `startOwn`: "starting without a snapshot: <why>"), as every
/// program before GitHub #211 said it when it found no snapshot file beside
/// itself.
pub const without_snapshot = "starting without a snapshot";

/// Whether the smoke's output says the program started without a snapshot.
pub fn startedWithoutSnapshot(output: []const u8) bool {
    return std.mem.indexOf(u8, output, without_snapshot) != null;
}

/// Whether the smoke's output shows the page ran.
pub fn sawRan(output: []const u8) bool {
    return std.mem.indexOf(u8, output, "ran 42") != null;
}

/// The banner line `<name> <version> (<sha>)` in `output` - `crane`, or a
/// nightly's `crane-nightly` (tools/crane_channel.zig) - or "".
pub fn bannerOf(output: []const u8) []const u8 {
    var lines = std.mem.splitScalar(u8, output, '\n');
    while (lines.next()) |line| {
        if (!std.mem.endsWith(u8, line, ")")) continue;
        for ([_][]const u8{ "crane ", "crane-nightly " }) |name| {
            if (std.mem.startsWith(u8, line, name)) return line;
        }
    }
    return "";
}

pub fn run(gpa: Allocator, io: Io, prefix: []const []const u8, binary: []const u8, log_path: []const u8) !Result {
    var argv: std.ArrayList([]const u8) = .empty;
    defer argv.deinit(gpa);
    try argv.appendSlice(gpa, prefix);
    try argv.appendSlice(gpa, &.{ binary, "--remote-debugging-port=0", "--mcp-port=0", page });

    var log = try Io.Dir.cwd().createFile(io, log_path, .{ .truncate = true, .read = true });
    defer log.close(io);
    var child = try std.process.spawn(io, .{
        .argv = argv.items,
        .stdin = .ignore,
        .stdout = .{ .file = log },
        .stderr = .{ .file = log },
    });
    const pid = child.id.?;

    var ran = false;
    var waited_ms: u64 = 0;
    while (waited_ms < ready_timeout_s * 1000) : (waited_ms += 250) {
        try io.sleep(.fromMilliseconds(250), .awake);
        const text = try readLog(gpa, io, log_path);
        defer gpa.free(text);
        if (sawRan(text)) {
            ran = true;
            break;
        }
        if (exitedAlready(pid)) |_| break;
    }
    // Ctrl-C, as a terminal sends it.
    std.posix.kill(pid, .INT) catch {};
    var status: ?u8 = null;
    waited_ms = 0;
    while (waited_ms < stop_timeout_s * 1000) : (waited_ms += 100) {
        if (exitedAlready(pid)) |s| {
            status = s;
            break;
        }
        try io.sleep(.fromMilliseconds(100), .awake);
    }
    if (status == null) {
        std.posix.kill(pid, .KILL) catch {};
        _ = child.wait(io) catch {};
    } else child.id = null;
    const text = try readLog(gpa, io, log_path);
    defer gpa.free(text);
    return .{ .ran = ran or sawRan(text), .exit_status = status, .snapshot = !startedWithoutSnapshot(text), .banner = try gpa.dupe(u8, bannerOf(text)) };
}

fn readLog(gpa: Allocator, io: Io, path: []const u8) ![]u8 {
    return Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(64 << 20));
}

/// The exit status of `pid` if it has ended (128 + n for signal n), reaping
/// it; null while it runs.
fn exitedAlready(pid: std.posix.pid_t) ?u8 {
    var status: c_int = 0;
    const r = std.c.waitpid(pid, &status, std.c.W.NOHANG);
    if (r != pid) return null;
    const s: u32 = @bitCast(status);
    if (std.c.W.IFEXITED(s)) return std.c.W.EXITSTATUS(s);
    if (std.c.W.IFSIGNALED(s)) return 128 +| @as(u8, @truncate(@backingInt(std.c.W.TERMSIG(s))));
    return 255;
}
