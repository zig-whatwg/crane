//! engine.parseTextAsScript: ECMAScript ParseText(sourceText, Script) for
//! its answer - Fetch's opaque-response-safelist check, step 15 ("determine
//! if response is JavaScript and not JSON" step 11; whatwg/fetch#1755, GitHub
//! #569, [ruling orb1-1]).
//!
//! The contract pinned here:
//! - a Script is true, a list of errors false: HTML, an object literal and
//!   an early error (a duplicate lexical declaration, a `return` at the top)
//!   are not Scripts; the empty text, an array or string literal, sloppy
//!   code, Annex B's HTML-like comments are;
//! - nothing runs: the text's side effects never happen;
//! - nothing the page can reach is made: no realm of the agent need exist,
//!   and a page's realm hears no error and sees no global;
//! - native code with no script on the stack: callable from the event loop's
//!   network step.
//!
//! The file shares tests/v8's process: it starts the engine as any file may
//! (initializeEngine is idempotent) and makes its own agents.

const std = @import("std");
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const protocol = @import("engine");
const interfaces = @import("interfaces");

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

const Reports = struct {
    count: usize = 0,

    fn report(host: ?*anyopaque, info: *const protocol.ErrorInfo) void {
        const self: *Reports = @ptrCast(@alignCast(host.?));
        self.count += 1;
        std.debug.print("reported: {s}\n", .{info.message});
    }

    fn reporter(self: *Reports) protocol.Reporter {
        return .{ .report = report, .host = self };
    }
};

const no_hooks: protocol.HostHooks = .{};

fn newAgent() !*protocol.Agent {
    test_process.start();
    return protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
}

test "orb1 parseTextAsScript: Scripts are true, lists of errors false - with no realm of the agent" {
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    const scripts = [_][]const u8{
        "",
        "var a = 1; function f(x) { return x * 2; } f(a);",
        "[1, 2, 3]",
        "\"a string\"",
        "with (Math) { max(1, 2); }",
        "<!-- an HTML-like comment\nvar b;\n--> another",
        "window.x = { a: 1 };",
        "/* only a comment */",
        "let \u{e9}t\u{e9} = \"caf\u{e9}\";",
    };
    for (scripts) |text| {
        if (!try protocol.parseTextAsScript(agent, text)) {
            std.debug.print("not a Script: {s}\n", .{text});
            return error.TestExpectedScript;
        }
    }
    const not_scripts = [_][]const u8{
        "<!DOCTYPE html><html><body>secret</body></html>",
        "{\"a\": 1}",
        "let a; let a;",
        "return 1;",
        "function (",
        ")]}'\n{\"guarded\": true}",
        "var x = \"\u{fffd}",
    };
    for (not_scripts) |text| {
        if (try protocol.parseTextAsScript(agent, text)) {
            std.debug.print("a Script: {s}\n", .{text});
            return error.TestExpectedErrors;
        }
    }
}

test "orb1 parseTextAsScript: nothing runs, and a page's realm hears and sees nothing" {
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    const realm = try protocol.createWindowRealm(&.{
        .agent_cluster_cross_origin_isolated = true,
        .agent = agent,
        .allocator = std.heap.c_allocator,
        .from_snapshot = false,
        .timer = null,
        .origin = "https://example.test",
        .create_global_object = WindowHost.createGlobalObject,
    });
    defer protocol.destroyWindowRealm(realm, .global_detached);

    // Parsed - in the agent, not the realm - but never run.
    try std.testing.expect(try protocol.parseTextAsScript(agent, "globalThis.orbRan = true; var orbDeclared = 1;"));
    try std.testing.expect(!try protocol.parseTextAsScript(agent, "<html>"));

    var reports: Reports = .{};
    const held = try protocol.evaluateClassicScript(realm, .{ .utf8 = "typeof orbRan === 'undefined' && typeof orbDeclared === 'undefined'" }, "", null, reports.reporter());
    defer held.release();
    try std.testing.expectEqual(@as(usize, 0), reports.count);
    try std.testing.expect(protocol.toBoolean(realm, held.value));
}

test "orb1 parseTextAsScript: a big text parses, and parsing it again answers the same" {
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    const allocator = std.testing.allocator;
    var text: std.ArrayListUnmanaged(u8) = .empty;
    defer text.deinit(allocator);
    var line: [96]u8 = undefined;
    for (0..20_000) |i| try text.appendSlice(allocator, try std.fmt.bufPrint(&line, "function f{d}(a) {{ return a + {d}; }}\n", .{ i, i }));
    try std.testing.expect(try protocol.parseTextAsScript(agent, text.items));
    try std.testing.expect(try protocol.parseTextAsScript(agent, text.items));
    try text.appendSlice(allocator, "}");
    try std.testing.expect(!try protocol.parseTextAsScript(agent, text.items));
}
