//! Lane mempress1: Memory.simulatePressureNotification over raw CDP, on the
//! browser session and on a flat page session - Chrome answers both in the
//! browser process (src/devtools/domains/memory.zig) - with Chrome's answers,
//! read from headless Chrome for Testing 157.0.8103.78 on chat.local by a raw
//! CDP probe in each attach mode (lane mempress1, 2026-11-30;
//! wpt-results/lanes/mempress1/evidence/chrome157-memory-probe.{mjs,json}):
//!
//! | sent | browser session, flat page session, /devtools/page/<id> |
//! |---|---|
//! | {"level":"critical"}, {"level":"moderate"} | {} |
//! | {"level":"foo"}, "Critical", "" | -32602 "Invalid memory pressure level '<level>'" |
//! | {"level":5} | -32602 "Invalid parameters", data "Failed to deserialize params.level - BINDINGS: string value expected at position 14" |
//! | {} | -32602 "Invalid parameters", data "... mandatory field missing at position 8" |
//! | no "params" | -32602 "Invalid parameters", data "Failed to deserialize params - CBOR: map start expected at position 0" |
//! | any, on a flat TAB-target session | -32601 "'Memory.simulatePressureNotification' wasn't found" |
//!
//! A position is the byte offset in crdtp's CBOR encoding of the params,
//! which Crane does not build: its data says the same without the offset,
//! except "at position 0" (no params at all), which is every such message's.
//! The same probe read the renderer's answer on desktop: an object only a
//! WeakRef reaches was NOT collected 1.5 s after a critical notice (two runs,
//! and two without the notice), as Chrome forwards the browser's level to a
//! renderer on Android and CastOS only.
//!
//! The command reaches every Browser the remote end serves as the platform's
//! own memory-pressure event (Browser.notifyMemoryPressure): at critical the
//! page's garbage is collected; at moderate - the platform's warning -
//! nothing is.

const std = @import("std");
const give_up = @import("give_up");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");

const BrowserHost = browser_mod.BrowserHost;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

fn connectBrowser(allocator: std.mem.Allocator, server: *devtools.Server) !*cdp.Client {
    var path_buffer: [96]u8 = undefined;
    const path = try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()});
    const client = try cdp.Client.openWebSocket(allocator, server.port, path, null);
    if (client.upgrade_status != 101) return error.UpgradeRefused;
    return client;
}

/// A flat page session on the last page target, on `client`.
fn attachPage(allocator: std.mem.Allocator, client: *cdp.Client) ![]u8 {
    const targets = try client.call("Target.getTargets", "{}", "");
    defer targets.deinit();
    const infos = cdp.at(targets.value, "result.targetInfos").?.array.items;
    if (infos.len == 0) return error.NoTarget;
    var params_buffer: [128]u8 = undefined;
    const attached = try client.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{cdp.stringAt(infos[infos.len - 1], "targetId").?}), "");
    defer attached.deinit();
    return allocator.dupe(u8, cdp.stringAt(attached.value, "result.sessionId").?);
}

/// A Browser with one tab whose page holds an object only a WeakRef
/// reaches, made by a script that has ended, and a server for it.
const Fixture = struct {
    host: *BrowserHost,
    tab: browser_mod.Browser.TabId,
    server: *devtools.Server,

    fn start(allocator: std.mem.Allocator) !Fixture {
        const host = try BrowserHost.start(allocator, .{});
        errdefer host.stop();
        const tab = try host.createTab(.{});
        const loaded = try host.navigate(allocator, tab, "data:text/html,<script>window.w = new WeakRef({ big: new Array(1000).fill(1) })</script>", .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) });
        allocator.free(loaded);
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
        return .{ .host = host, .tab = tab, .server = server };
    }

    fn stop(self: Fixture) void {
        self.server.stop();
        self.host.stop();
    }

    /// Whether the WeakRef's target is gone. Each read is a job of its own:
    /// its `deref` keeps the target only until that job ends.
    fn collected(self: Fixture, allocator: std.mem.Allocator) !bool {
        const answer = try self.host.evaluate(allocator, self.tab, "String(w.deref() === undefined)", .{}, give_up.hostCall(give_up.default_ms));
        defer answer.deinit(allocator);
        return std.mem.eql(u8, answer.json, "{\"type\":\"string\",\"value\":\"true\"}");
    }

    /// Wait for the collection the condition asserts, at most 20 s.
    fn waitCollected(self: Fixture, allocator: std.mem.Allocator) !void {
        var tries: usize = 0;
        while (tries < 400) : (tries += 1) {
            if (try self.collected(allocator)) return;
            std.Io.sleep(testing.io, .fromMilliseconds(50), .awake) catch {};
        }
        return error.NeverCollected;
    }
};

/// A command sent with no "params" member at all (`call` always sends one),
/// and its answer, OWNED by the caller.
fn callWithoutParams(client: *cdp.Client, id: i64, method: []const u8, session_id: []const u8) !std.json.Parsed(std.json.Value) {
    var buffer: [256]u8 = undefined;
    const message = if (session_id.len == 0)
        try std.fmt.bufPrint(&buffer, "{{\"id\":{d},\"method\":\"{s}\"}}", .{ id, method })
    else
        try std.fmt.bufPrint(&buffer, "{{\"id\":{d},\"method\":\"{s}\",\"sessionId\":\"{s}\"}}", .{ id, method, session_id });
    try client.sendText(message);
    var seen: usize = 0;
    while (seen < 100) : (seen += 1) {
        const text = (try client.receive()) orelse return error.ConnectionClosed;
        defer client.allocator.free(text);
        const parsed = try std.json.parseFromSlice(std.json.Value, client.allocator, text, .{});
        const answered = if (parsed.value.object.get("id")) |v| v == .integer and v.integer == id else false;
        if (answered) return parsed;
        parsed.deinit();
    }
    return error.NoAnswer;
}

fn expectEmptyResult(answer: std.json.Value) !void {
    const result = cdp.at(answer, "result") orelse return error.NoResult;
    try testing.expect(result == .object);
    try testing.expectEqual(@as(usize, 0), result.object.count());
    try testing.expect(cdp.at(answer, "error") == null);
}

fn expectError(answer: std.json.Value, code: i64, message: []const u8) !void {
    try testing.expect(cdp.at(answer, "result") == null);
    try testing.expectEqual(code, cdp.at(answer, "error.code").?.integer);
    try testing.expectEqualStrings(message, cdp.stringAt(answer, "error.message").?);
}

test "Memory.simulatePressureNotification critical on the browser session: an empty result, and the page's garbage is collected" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const fixture = try Fixture.start(allocator);
    defer fixture.stop();
    const client = try connectBrowser(allocator, fixture.server);
    defer client.close();

    const answer = try client.call("Memory.simulatePressureNotification", "{\"level\":\"critical\"}", "");
    defer answer.deinit();
    try expectEmptyResult(answer.value);
    try fixture.waitCollected(allocator);
}

test "Memory.simulatePressureNotification critical on a flat page session is answered in the browser, the same way" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const fixture = try Fixture.start(allocator);
    defer fixture.stop();
    const client = try connectBrowser(allocator, fixture.server);
    defer client.close();
    const session = try attachPage(allocator, client);
    defer allocator.free(session);

    const answer = try client.call("Memory.simulatePressureNotification", "{\"level\":\"critical\"}", session);
    defer answer.deinit();
    try expectEmptyResult(answer.value);
    try testing.expectEqualStrings(session, cdp.stringAt(answer.value, "sessionId").?);
    try fixture.waitCollected(allocator);
}

test "Memory.simulatePressureNotification moderate: an empty result, and nothing is collected (the platform's warning)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const fixture = try Fixture.start(allocator);
    defer fixture.stop();
    const client = try connectBrowser(allocator, fixture.server);
    defer client.close();

    const answer = try client.call("Memory.simulatePressureNotification", "{\"level\":\"moderate\"}", "");
    defer answer.deinit();
    try expectEmptyResult(answer.value);
    // The notice reached the Browser's thread before these evaluations
    // (one queue, in order), and its answer there is nothing.
    try testing.expect(!try fixture.collected(allocator));
    try testing.expect(!try fixture.collected(allocator));
}

test "Memory.simulatePressureNotification with a level the protocol does not name: Chrome's InvalidParams, nothing collected" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const fixture = try Fixture.start(allocator);
    defer fixture.stop();
    const client = try connectBrowser(allocator, fixture.server);
    defer client.close();
    const session = try attachPage(allocator, client);
    defer allocator.free(session);

    for ([_][]const u8{ "", session }) |on| {
        const unknown = try client.call("Memory.simulatePressureNotification", "{\"level\":\"foo\"}", on);
        defer unknown.deinit();
        try expectError(unknown.value, -32602, "Invalid memory pressure level 'foo'");
        const wrong_case = try client.call("Memory.simulatePressureNotification", "{\"level\":\"Critical\"}", on);
        defer wrong_case.deinit();
        try expectError(wrong_case.value, -32602, "Invalid memory pressure level 'Critical'");
        const empty = try client.call("Memory.simulatePressureNotification", "{\"level\":\"\"}", on);
        defer empty.deinit();
        try expectError(empty.value, -32602, "Invalid memory pressure level ''");
    }
    try testing.expect(!try fixture.collected(allocator));
}

test "Memory.simulatePressureNotification with a level that is missing or not a string, or no params: crdtp's Invalid parameters" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const fixture = try Fixture.start(allocator);
    defer fixture.stop();
    const client = try connectBrowser(allocator, fixture.server);
    defer client.close();
    const session = try attachPage(allocator, client);
    defer allocator.free(session);

    for ([_][]const u8{ "", session }) |on| {
        const number = try client.call("Memory.simulatePressureNotification", "{\"level\":5}", on);
        defer number.deinit();
        try expectError(number.value, -32602, "Invalid parameters");
        try testing.expectEqualStrings("Failed to deserialize params.level - BINDINGS: string value expected", cdp.stringAt(number.value, "error.data").?);
        const missing = try client.call("Memory.simulatePressureNotification", "{}", on);
        defer missing.deinit();
        try expectError(missing.value, -32602, "Invalid parameters");
        try testing.expectEqualStrings("Failed to deserialize params.level - BINDINGS: mandatory field missing", cdp.stringAt(missing.value, "error.data").?);
        const none = try callWithoutParams(client, 7000, "Memory.simulatePressureNotification", on);
        defer none.deinit();
        try expectError(none.value, -32602, "Invalid parameters");
        try testing.expectEqualStrings("Failed to deserialize params - CBOR: map start expected at position 0", cdp.stringAt(none.value, "error.data").?);
    }
    try testing.expect(!try fixture.collected(allocator));
}

test "Memory.simulatePressureNotification on a tab-target session: wasn't found, as Chrome's tab target has no MemoryHandler" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const fixture = try Fixture.start(allocator);
    defer fixture.stop();
    const client = try connectBrowser(allocator, fixture.server);
    defer client.close();
    const tabs = try client.call("Target.getTargets", "{\"filter\":[{\"type\":\"tab\"}]}", "");
    defer tabs.deinit();
    const infos = cdp.at(tabs.value, "result.targetInfos").?.array.items;
    try testing.expect(infos.len != 0);
    var params_buffer: [128]u8 = undefined;
    const attached = try client.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{cdp.stringAt(infos[0], "targetId").?}), "");
    defer attached.deinit();
    const tab_session = cdp.stringAt(attached.value, "result.sessionId").?;

    const answer = try client.call("Memory.simulatePressureNotification", "{\"level\":\"critical\"}", tab_session);
    defer answer.deinit();
    try expectError(answer.value, -32601, "'Memory.simulatePressureNotification' wasn't found");
}

test "Memory.forciblyPurgeJavaScriptMemory is not Crane's: wasn't found" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const fixture = try Fixture.start(allocator);
    defer fixture.stop();
    const client = try connectBrowser(allocator, fixture.server);
    defer client.close();
    const session = try attachPage(allocator, client);
    defer allocator.free(session);

    const answer = try client.call("Memory.forciblyPurgeJavaScriptMemory", "{}", session);
    defer answer.deinit();
    try expectError(answer.value, -32601, "'Memory.forciblyPurgeJavaScriptMemory' wasn't found");
}
