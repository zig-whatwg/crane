//! GH #501: Emulation.setUserAgentOverride's (and Network's) userAgentMetadata
//! reaches navigator.userAgentData - its brands, mobile and platform, toJSON()
//! and getHighEntropyValues(), in the page and in a dedicated worker made
//! under it - and the Sec-CH-UA, -Mobile and -Platform headers of the tab's
//! requests, as Chrome 157's EmulationHandler::SetUserAgentOverride and
//! InspectorEmulationAgent::setUserAgentOverride apply it
//! (content/browser/devtools/protocol/emulation_handler.cc, third_party/blink/
//! renderer/core/inspector/inspector_emulation_agent.cc): optional fields the
//! client leaves out are the browser's own; a user agent override with no
//! metadata sends no UA client hint and reports empty values; clearing the
//! override gives the browser's own back. Recorded against Chrome 159.0.8154.60
//! headless on macOS (tmp/probes/conf2/uameta.mjs, result-chrome159.txt,
//! 2026-12-15): the lines below that do not name the browser's own values are
//! Chrome's, byte for byte.
//!
//! COMPARING with Chrome: run Chrome with `--headless=new
//! --remote-debugging-port=<port> --user-data-dir=<empty dir> about:blank` and
//! this test with CRANE_CDP_TRACE_CHROME_PORT=<port>; CRANE_CDP_TRACE_VERBOSE
//! prints the record.

const std = @import("std");
const testing = std.testing;
const Allocator = std.mem.Allocator;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");
const replay = @import("cdpr_replay.zig");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

fn verbose() bool {
    return std.c.getenv("CRANE_CDP_TRACE_VERBOSE") != null;
}

/// A server that answers a page, a worker script and anything else with
/// "ok", and notes each request's path, User-Agent (when it is the test's)
/// and client hint headers.
const Recorder = struct {
    allocator: Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    mutex: std.Io.Mutex = .init,
    lines: std.ArrayList([]u8) = .empty,

    const page = "<!doctype html><title>ua</title><p>page";
    const worker =
        \\onmessage = async () => { const d = navigator.userAgentData; const h = await d.getHighEntropyValues(['platformVersion','model']); postMessage(JSON.stringify([navigator.userAgent, d.brands, d.mobile, d.platform, h.platformVersion, h.model])); };
    ;

    fn start(allocator: Allocator) !*Recorder {
        const self = try allocator.create(Recorder);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
        return self;
    }

    fn stop(self: *Recorder) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        for (self.lines.items) |l| self.allocator.free(l);
        self.lines.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    fn port(self: *const Recorder) u16 {
        return self.listener.port();
    }

    fn count(self: *Recorder) usize {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.lines.items.len;
    }

    /// The lines noted since `from`, sorted (connections answer in any
    /// order) and joined.
    fn since(self: *Recorder, arena: Allocator, from: usize) ![]const u8 {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        var copy: std.ArrayList([]const u8) = .empty;
        for (self.lines.items[@min(from, self.lines.items.len)..]) |l| try copy.append(arena, try arena.dupe(u8, l));
        std.mem.sort([]const u8, copy.items, {}, struct {
            fn less(_: void, x: []const u8, y: []const u8) bool {
                return std.mem.lessThan(u8, x, y);
            }
        }.less);
        return std.mem.join(arena, " | ", copy.items);
    }

    fn serve(self: *Recorder) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const thread = std.Thread.spawn(.{}, answerAndClose, .{ self, stream }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            thread.detach();
        }
    }

    fn answerAndClose(self: *Recorder, stream: std.Io.net.Stream) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(std.testing.io);
        self.answer(stream) catch {};
    }

    fn header(head: []const u8, name: []const u8) []const u8 {
        var lines = std.mem.splitSequence(u8, head, "\r\n");
        _ = lines.next();
        while (lines.next()) |line| {
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            if (std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " "), name)) return std.mem.trim(u8, line[colon + 1 ..], " ");
        }
        return "-";
    }

    fn answer(self: *Recorder, stream: std.Io.net.Stream) !void {
        var input: [16384]u8 = undefined;
        var reader = stream.reader(std.testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        const head = reader.interface.buffered();
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;
        const path = if (std.mem.indexOfScalar(u8, target, '?')) |q| target[0..q] else target;
        if (!std.mem.eql(u8, path, "/favicon.ico")) {
            const user_agent = header(head, "user-agent");
            const line = try std.fmt.allocPrint(self.allocator, "{s} ua={s} sec-ch-ua={s} mobile={s} platform={s}", .{
                path,
                if (std.mem.startsWith(u8, user_agent, "Emu/")) user_agent else "own",
                header(head, "sec-ch-ua"),
                header(head, "sec-ch-ua-mobile"),
                header(head, "sec-ch-ua-platform"),
            });
            std.Io.Threaded.mutexLockUncancelable(&self.mutex);
            defer std.Io.Threaded.mutexUnlock(&self.mutex);
            self.lines.append(self.allocator, line) catch self.allocator.free(line);
        }
        const is_page = std.mem.eql(u8, path, "/page.html");
        const is_worker = std.mem.eql(u8, path, "/worker.js");
        const body: []const u8 = if (is_page) page else if (is_worker) worker else "ok";
        const content_type: []const u8 = if (is_page) "text/html" else if (is_worker) "text/javascript" else "text/plain";
        var output: [4096]u8 = undefined;
        var writer = stream.writer(std.testing.io, &output);
        try writer.interface.print("HTTP/1.1 200 OK\r\nContent-Type: {s}\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n{s}", .{ content_type, body.len, body });
        try writer.interface.flush();
    }
};

/// The browser target's WebSocket path on `port` (/json/version).
fn browserPath(allocator: Allocator, port: u16) ![]u8 {
    var version = try cdp.httpGet(allocator, port, "/json/version", &.{"Host: 127.0.0.1"});
    defer version.deinit();
    const parsed = try std.json.parseFromSlice(std.json.Value, allocator, version.body, .{});
    defer parsed.deinit();
    const ws = parsed.value.object.get("webSocketDebuggerUrl").?.string;
    return allocator.dupe(u8, ws[std.mem.indexOf(u8, ws, "/devtools/").?..]);
}

const Probe = struct {
    arena: Allocator,
    rec: replay.Recorder,
    server: *Recorder,
    session: []const u8 = "",
    page_url: []const u8 = "",
    /// The browser's own Sec-CH-UA and Sec-CH-UA-Platform, read at the
    /// start: "OWN" and "OWN-PLATFORM" in the record.
    own_brands: []const u8 = "",
    own_platform: []const u8 = "",

    fn attach(self: *Probe) !void {
        const targets = try self.rec.result(try self.rec.send("Target.getTargets", "{}", ""));
        var target_id: []const u8 = "";
        for (targets.object.get("targetInfos").?.array.items) |info| {
            if (std.mem.eql(u8, info.object.get("type").?.string, "page")) target_id = try self.arena.dupe(u8, info.object.get("targetId").?.string);
        }
        if (target_id.len == 0) return error.NoPage;
        const params = try std.fmt.allocPrint(self.arena, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target_id});
        const attached = try self.rec.result(try self.rec.send("Target.attachToTarget", params, ""));
        self.session = try self.arena.dupe(u8, attached.object.get("sessionId").?.string);
        _ = try self.rec.awaitResponse(try self.rec.send("Page.enable", "{}", self.session));
    }

    /// `text` with the browser's own brand list and platform said as "OWN"
    /// and "OWN-PLATFORM".
    fn record(self: *Probe, name: []const u8, text: []const u8) ![]const u8 {
        var shown = text;
        if (self.own_brands.len > 0) shown = try std.mem.replaceOwned(u8, self.arena, shown, self.own_brands, "OWN");
        if (self.own_platform.len > 0) shown = try std.mem.replaceOwned(u8, self.arena, shown, try std.fmt.allocPrint(self.arena, "platform={s}", .{self.own_platform}), "platform=OWN-PLATFORM");
        if (verbose()) std.debug.print("conf2_ua_metadata: {s}: {s}\n", .{ name, shown });
        return std.fmt.allocPrint(self.arena, "{s}: {s}", .{ name, shown });
    }

    /// A command on the page session: "ok", else "<code> <message>".
    fn command(self: *Probe, name: []const u8, method: []const u8, params: []const u8) ![]const u8 {
        const answer = self.rec.at(try self.rec.awaitResponse(try self.rec.send(method, params, self.session)));
        const e = cdp.at(answer, "error") orelse return self.record(name, "ok");
        return self.record(name, try std.fmt.allocPrint(self.arena, "{d} {s}", .{ (cdp.at(e, "code") orelse std.json.Value{ .integer = 0 }).integer, cdp.stringAt(e, "message") orelse "" }));
    }

    /// Navigate the page to /page.html; the requests the server saw.
    fn navigate(self: *Probe, name: []const u8) ![]const u8 {
        const from = self.server.count();
        const params = try std.fmt.allocPrint(self.arena, "{{\"url\":{f}}}", .{std.json.fmt(self.page_url, .{})});
        const answered = try self.rec.awaitResponse(try self.rec.send("Page.navigate", params, self.session));
        _ = try self.rec.awaitEvent("Page.loadEventFired", self.session, answered, &.{});
        return self.record(name, try self.server.since(self.arena, from));
    }

    /// `expression`'s value (awaited, a string), as it is.
    fn value(self: *Probe, expression: []const u8) ![]const u8 {
        const params = try std.fmt.allocPrint(self.arena, "{{\"expression\":{f},\"awaitPromise\":true,\"returnByValue\":true}}", .{std.json.fmt(expression, .{})});
        const result = try self.rec.result(try self.rec.send("Runtime.evaluate", params, self.session));
        return cdp.stringAt(result, "result.value") orelse "(not a string)";
    }

    /// `expression`'s value, then the requests the server saw meanwhile.
    fn evaluate(self: *Probe, name: []const u8, expression: []const u8) ![]const u8 {
        const from = self.server.count();
        const got = try self.value(expression);
        const seen = try self.server.since(self.arena, from);
        return self.record(name, if (seen.len == 0) got else try std.fmt.allocPrint(self.arena, "{s} || {s}", .{ got, seen }));
    }
};

/// navigator.userAgentData whole: the user agent (when it is the test's),
/// brands, mobile, platform, toJSON(), and every high-entropy value.
const ua_data =
    \\(async () => { const d = navigator.userAgentData; const h = await d.getHighEntropyValues(['architecture','bitness','formFactors','fullVersionList','model','platformVersion','uaFullVersion','wow64']); return JSON.stringify({ua: navigator.userAgent.startsWith('Emu/') ? navigator.userAgent : 'own', brands: d.brands, mobile: d.mobile, platform: d.platform, json: d.toJSON(), high: h}); })()
;
/// The values an override that leaves its optional fields out takes from
/// the browser's own.
const own_defaults =
    \\(async () => { const d = navigator.userAgentData; const h = await d.getHighEntropyValues(['bitness','formFactors','fullVersionList','uaFullVersion','wow64']); return JSON.stringify([d.brands, h.fullVersionList, h.uaFullVersion, h.bitness, h.wow64, h.formFactors]); })()
;
const full_metadata =
    \\{"brands":[{"brand":"EmuBrand","version":"42"},{"brand":"Not\"A\\Brand","version":""}],"fullVersionList":[{"brand":"EmuBrand","version":"42.1.2.3"}],"fullVersion":"42.1.2.3","platform":"EmuOS","platformVersion":"1.2.3","architecture":"arm","model":"EmuPhone","mobile":true,"bitness":"32","wow64":true,"formFactors":["Mobile","Tablet"]}
;

fn check(allocator: Allocator, arena: Allocator, client: *cdp.Client, server: *Recorder) !void {
    var probe: Probe = .{ .arena = arena, .rec = replay.Recorder.init(allocator, client), .server = server };
    defer probe.rec.deinit();
    try probe.attach();
    probe.page_url = try std.fmt.allocPrint(arena, "http://127.0.0.1:{d}/page.html", .{server.port()});
    var lines: std.ArrayList([]const u8) = .empty;

    // The browser's own: its brand list, its whole userAgentData and the
    // values an override's missing fields take.
    const own_navigation = try probe.navigate("own navigate");
    const brands_at = std.mem.indexOf(u8, own_navigation, "sec-ch-ua=").? + "sec-ch-ua=".len;
    probe.own_brands = own_navigation[brands_at .. std.mem.indexOf(u8, own_navigation[brands_at..], " mobile=").? + brands_at];
    probe.own_platform = own_navigation[std.mem.lastIndexOf(u8, own_navigation, "platform=").? + "platform=".len ..];
    try lines.append(arena, try probe.record("own navigate", own_navigation["own navigate: ".len..]));
    const own_ua_data = try probe.value(ua_data);
    const own_default_values = try probe.value(own_defaults);

    try lines.append(arena, try probe.command("set full", "Emulation.setUserAgentOverride", "{\"userAgent\":\"Emu/1\",\"userAgentMetadata\":" ++ full_metadata ++ "}"));
    try lines.append(arena, try probe.navigate("full navigate"));
    try lines.append(arena, try probe.evaluate("full fetch", "fetch('/sub').then(r => String(r.status))"));
    try lines.append(arena, try probe.evaluate("full uaData", ua_data));
    try lines.append(arena, try probe.evaluate("full worker", "new Promise(r => { const w = new Worker('/worker.js'); w.onmessage = e => r(e.data); w.postMessage(0); })"));

    try lines.append(arena, try probe.command("set minimal", "Emulation.setUserAgentOverride", "{\"userAgent\":\"Emu/2\",\"userAgentMetadata\":{\"platform\":\"Min\",\"platformVersion\":\"\",\"architecture\":\"\",\"model\":\"\",\"mobile\":false}}"));
    try lines.append(arena, try probe.evaluate("minimal given", "JSON.stringify([navigator.userAgentData.platform, navigator.userAgentData.mobile])"));
    // The fields it left out are the browser's own.
    try testing.expectEqualStrings(own_default_values, try probe.value(own_defaults));

    try lines.append(arena, try probe.command("set none", "Emulation.setUserAgentOverride", "{\"userAgent\":\"Emu/3\"}"));
    try lines.append(arena, try probe.navigate("none navigate"));
    try lines.append(arena, try probe.evaluate("none fetch", "fetch('/sub').then(r => String(r.status))"));
    try lines.append(arena, try probe.evaluate("none uaData", ua_data));

    try lines.append(arena, try probe.command("empty ua", "Emulation.setUserAgentOverride", "{\"userAgent\":\"\",\"userAgentMetadata\":" ++ full_metadata ++ "}"));
    try lines.append(arena, try probe.command("bad form", "Emulation.setUserAgentOverride", "{\"userAgent\":\"Emu/4\",\"userAgentMetadata\":{\"platform\":\"P\",\"platformVersion\":\"\",\"architecture\":\"\",\"model\":\"\",\"mobile\":false,\"formFactors\":[\"Phone\"]}}"));
    try lines.append(arena, try probe.command("bad brand", "Emulation.setUserAgentOverride", "{\"userAgent\":\"Emu/4\",\"userAgentMetadata\":{\"brands\":[{\"brand\":\"tab\\there\",\"version\":\"1\"}],\"platform\":\"P\",\"platformVersion\":\"\",\"architecture\":\"\",\"model\":\"\",\"mobile\":false}}"));

    try lines.append(arena, try probe.command("clear", "Emulation.setUserAgentOverride", "{\"userAgent\":\"\"}"));
    try lines.append(arena, try probe.navigate("cleared navigate"));
    // Clearing gives the browser's own back, whole.
    try testing.expectEqualStrings(own_ua_data, try probe.value(ua_data));

    try lines.append(arena, try probe.command("network set", "Network.setUserAgentOverride", "{\"userAgent\":\"Emu/5\",\"userAgentMetadata\":" ++ full_metadata ++ "}"));
    try lines.append(arena, try probe.navigate("network navigate"));
    try lines.append(arena, try probe.evaluate("network uaData", "JSON.stringify([navigator.userAgentData.brands, navigator.userAgentData.platform])"));

    const all = try std.mem.join(arena, "\n", lines.items);
    if (verbose()) std.debug.print("conf2_ua_metadata: ALL\n{s}\n", .{all});
    try testing.expectEqualStrings(try std.mem.join(arena, "\n", &expected), all);
}

/// Chrome 159.0.8154.60's record (tmp/probes/conf2/result-chrome159.txt),
/// with the browser's own brand list said as OWN and its own platform -
/// "macOS" there - as each browser's own: the line it applies to says
/// `platform=OWN-PLATFORM` and is checked against the first navigation.
/// A worker's script request carries no UA client hint, as a worker's
/// requests carry none in Crane (http_fetch.appendClientHints). The three
/// refused calls change nothing in Crane: Chrome's browser half keeps the
/// user agent (and Accept-Language) it took before refusing the metadata
/// while its renderer half does not, which one override cannot be.
const expected = [_][]const u8{
    "own navigate: /page.html ua=own sec-ch-ua=OWN mobile=?0 platform=OWN-PLATFORM",
    "set full: ok",
    "full navigate: /page.html ua=Emu/1 sec-ch-ua=\"EmuBrand\";v=\"42\", \"Not\\\"A\\\\Brand\" mobile=?1 platform=\"EmuOS\"",
    "full fetch: 200 || /sub ua=Emu/1 sec-ch-ua=\"EmuBrand\";v=\"42\", \"Not\\\"A\\\\Brand\" mobile=?1 platform=\"EmuOS\"",
    "full uaData: {\"ua\":\"Emu/1\",\"brands\":[{\"brand\":\"EmuBrand\",\"version\":\"42\"},{\"brand\":\"Not\\\"A\\\\Brand\",\"version\":\"\"}],\"mobile\":true,\"platform\":\"EmuOS\",\"json\":{\"brands\":[{\"brand\":\"EmuBrand\",\"version\":\"42\"},{\"brand\":\"Not\\\"A\\\\Brand\",\"version\":\"\"}],\"mobile\":true,\"platform\":\"EmuOS\"},\"high\":{\"architecture\":\"arm\",\"bitness\":\"32\",\"brands\":[{\"brand\":\"EmuBrand\",\"version\":\"42\"},{\"brand\":\"Not\\\"A\\\\Brand\",\"version\":\"\"}],\"formFactors\":[\"Mobile\",\"Tablet\"],\"fullVersionList\":[{\"brand\":\"EmuBrand\",\"version\":\"42.1.2.3\"}],\"mobile\":true,\"model\":\"EmuPhone\",\"platform\":\"EmuOS\",\"platformVersion\":\"1.2.3\",\"uaFullVersion\":\"42.1.2.3\",\"wow64\":true}}",
    "full worker: [\"Emu/1\",[{\"brand\":\"EmuBrand\",\"version\":\"42\"},{\"brand\":\"Not\\\"A\\\\Brand\",\"version\":\"\"}],true,\"EmuOS\",\"1.2.3\",\"EmuPhone\"] || /worker.js ua=Emu/1 sec-ch-ua=- mobile=- platform=-",
    "set minimal: ok",
    "minimal given: [\"Min\",false]",
    "set none: ok",
    "none navigate: /page.html ua=Emu/3 sec-ch-ua=- mobile=- platform=-",
    "none fetch: 200 || /sub ua=Emu/3 sec-ch-ua=- mobile=- platform=-",
    "none uaData: {\"ua\":\"Emu/3\",\"brands\":[],\"mobile\":false,\"platform\":\"\",\"json\":{\"brands\":[],\"mobile\":false,\"platform\":\"\"},\"high\":{\"architecture\":\"\",\"bitness\":\"\",\"brands\":[],\"formFactors\":[],\"fullVersionList\":[],\"mobile\":false,\"model\":\"\",\"platform\":\"\",\"platformVersion\":\"\",\"uaFullVersion\":\"\",\"wow64\":false}}",
    "empty ua: -32602 Empty userAgent invalid with userAgentMetadata provided",
    "bad form: -32602 Can't specify UserAgentMetadata with invalid form factors.",
    "bad brand: -32602 Invalid brand string",
    "clear: ok",
    "cleared navigate: /page.html ua=own sec-ch-ua=OWN mobile=?0 platform=OWN-PLATFORM",
    "network set: ok",
    "network navigate: /page.html ua=Emu/5 sec-ch-ua=\"EmuBrand\";v=\"42\", \"Not\\\"A\\\\Brand\" mobile=?1 platform=\"EmuOS\"",
    "network uaData: [[{\"brand\":\"EmuBrand\",\"version\":\"42\"},{\"brand\":\"Not\\\"A\\\\Brand\",\"version\":\"\"}],\"EmuOS\"]",
};

test "userAgentMetadata reaches navigator.userAgentData and the Sec-CH-UA headers; none disables them; clearing restores the browser's own (GH #501)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const server = try Recorder.start(allocator);
    defer server.stop();

    if (std.c.getenv("CRANE_CDP_TRACE_CHROME_PORT")) |port_text| {
        const port = try std.fmt.parseInt(u16, std.mem.span(port_text), 10);
        const path = try browserPath(allocator, port);
        defer allocator.free(path);
        const client = try cdp.Client.openWebSocket(allocator, port, path, null);
        defer client.close();
        if (client.upgrade_status != 101) return error.UpgradeRefused;
        return check(allocator, arena_state.allocator(), client, server);
    }

    const host = try browser_mod.BrowserHost.start(allocator, .{});
    defer host.stop();
    const devtools_server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer devtools_server.stop();
    const path = try browserPath(allocator, devtools_server.port);
    defer allocator.free(path);
    const client = try cdp.Client.openWebSocket(allocator, devtools_server.port, path, null);
    defer client.close();
    try check(allocator, arena_state.allocator(), client, server);
}
