//! The console's Profile (lane conc1 B6a-1, [ruling conc1-48]): the console
//! is the browser, so --renderer-process-limit gives its Browser the
//! default context's Profile by the rule crane and MCP follow
//! (browser_cli.defaultProfile) - made when the limit lets the default
//! context run more than one renderer, else none, and the Browser is made
//! as before. The console's own Profile is in memory: --user-data-dir names
//! no store of the console's.

const std = @import("std");
const testing = std.testing;
const repl = @import("repl");

test "the console's Profile: made for a renderer limit above 1 - the default - in memory; none for a limit of 1" {
    var bad: []const u8 = "";
    const cases = [_]struct { args: []const []const u8, made: bool }{
        // None given: defaultCap (lane conc1 B6b, [ruling conc1-52]).
        .{ .args = &.{}, .made = true },
        .{ .args = &.{"--renderer-process-limit=1"}, .made = false },
        .{ .args = &.{"--renderer-process-limit=2"}, .made = true },
        .{ .args = &.{ "--renderer-process-limit=4", "--user-data-dir=/nonexistent/conc1-console" }, .made = true },
    };
    for (cases) |case| {
        const options = try repl.parseOptions(case.args, &bad);
        const profile = try repl.consoleProfile(testing.allocator, options);
        defer if (profile) |p| p.release();
        try testing.expectEqual(case.made, profile != null);
        if (profile) |p| try testing.expect(p.profile_dir == null);
    }
}
