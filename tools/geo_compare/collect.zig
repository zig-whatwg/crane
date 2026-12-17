//! `collect`: every corpus case laid out in one engine, read over CDP, one
//! JSONL line per case (record.zig).
//!
//! Chrome and Crane are driven the same way, as a CDP client drives them:
//! the browser endpoint from GET /json/version, then per case a browser
//! context of its own (so one app's localStorage never reaches the next),
//! a target in it, a flat session, Emulation.setDeviceMetricsOverride to the
//! corpus viewport at device scale 1, Page.navigate, the page settled
//! (page_script.settle), the state's input steps (Input.insertText,
//! Input.dispatchKeyEvent) paced as a person types - each key followed by a
//! settle on the document it leaves (`actions`, `settleAfterKey`) - and a
//! settle after them, then the page script's read. In Crane that read is whatever the compiled-in platform's layout
//! answers (docs/platform-protocol.md 6.9): today none, so every rect is
//! empty and every hit null - the zero baseline.
//!
//! A case that outlives `case_timeout_s` has its browser killed (a watchdog
//! thread: a CDP read has no timeout of its own); the case is recorded with
//! why, a fresh browser starts and the run goes on.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const cdp_ws = @import("cdp_ws");
const fw_server = @import("fw_server");
const corpus_mod = @import("corpus.zig");
const record = @import("record.zig");
const page_script = @import("page_script.zig");

pub const Engine = enum { chrome, crane };

pub const Options = struct {
    engine: Engine,
    binary: []const u8,
    corpus_path: []const u8,
    wpt_root: ?[]const u8,
    frameworks_dir: ?[]const u8,
    out: []const u8,
    /// A reference collection whose click points are probed in every case.
    probes: ?[]const u8 = null,
    only: ?[]const u8 = null,
    limit: ?usize = null,
    case_timeout_s: u32 = 60,
    host: []const u8 = "",
};

/// Chrome's switches beside the endpoint and profile: perf_bench's quiet
/// automated profile (tools/perf_bench/engines.zig chrome_flags), and
/// Puppeteer's --hide-scrollbars, so a page's layout width is the viewport's
/// whatever its height (Crane draws no scrollbars).
pub const chrome_flags = [_][]const u8{
    "--headless=new",
    "--no-first-run",
    "--no-default-browser-check",
    "--disable-background-networking",
    "--disable-component-update",
    "--disable-sync",
    "--disable-default-apps",
    "--disable-extensions",
    "--disable-features=Translate,MediaRouter,OptimizationHints",
    "--metrics-recording-only",
    "--mute-audio",
    "--password-store=basic",
    "--use-mock-keychain",
    "--hide-scrollbars",
    "--force-device-scale-factor=1",
    // A Chrome for Testing copy has no AppArmor profile on the pool's Linux
    // hosts, so its namespace sandbox cannot start (perf_bench engines.zig
    // chromeOsFlags); the harness's pages are its own, so every host runs
    // Chrome without one, and the argv is the same on every OS.
    "--no-sandbox",
};

/// The argv that starts `engine` serving CDP on `port`.
pub fn launchArgv(arena: Allocator, engine: Engine, binary: []const u8, port: u16, profile: []const u8, viewport: corpus_mod.Viewport) ![]const []const u8 {
    var argv: std.ArrayList([]const u8) = .empty;
    try argv.append(arena, binary);
    switch (engine) {
        .chrome => {
            try argv.appendSlice(arena, &chrome_flags);
            try argv.append(arena, try std.fmt.allocPrint(arena, "--window-size={d},{d}", .{ viewport.width, viewport.height }));
            try argv.append(arena, try std.fmt.allocPrint(arena, "--remote-debugging-port={d}", .{port}));
            try argv.append(arena, try std.fmt.allocPrint(arena, "--user-data-dir={s}", .{profile}));
            try argv.append(arena, "about:blank");
        },
        .crane => {
            try argv.append(arena, try std.fmt.allocPrint(arena, "--remote-debugging-port={d}", .{port}));
            try argv.appendSlice(arena, &.{ "--mcp-port=off", "--isolated", "--no-startup-window", "--proxy=direct" });
            try argv.append(arena, try std.fmt.allocPrint(arena, "--viewport={d}x{d}", .{ viewport.width, viewport.height }));
        },
    }
    return argv.items;
}

/// The params of the key events one corpus `key` step sends: Puppeteer's
/// for Enter (a keyDown with its text "\r", so keypress fires, then keyUp).
pub fn keyEvents(key: []const u8) ?[2][]const u8 {
    if (std.mem.eql(u8, key, "Enter")) return .{
        "{\"type\":\"keyDown\",\"key\":\"Enter\",\"code\":\"Enter\",\"windowsVirtualKeyCode\":13,\"nativeVirtualKeyCode\":13,\"text\":\"\\r\",\"unmodifiedText\":\"\\r\"}",
        "{\"type\":\"keyUp\",\"key\":\"Enter\",\"code\":\"Enter\",\"windowsVirtualKeyCode\":13,\"nativeVirtualKeyCode\":13}",
    };
    return null;
}

/// One thing `runCase` does to a page after its load settled: a corpus
/// step, or a settle after a key.
pub const Action = union(enum) {
    step: corpus_mod.Step,
    /// The key just sent.
    settle: []const u8,
};

/// The steps as `runCase` sends them, paced as a person types: a key
/// commits something (Enter adds a todo, or submits a form), and a person
/// looks at what it did before typing on - so each key is followed by a
/// settle of the page (`settleAfterKey`); text and focus are not.
///
/// Sent back to back, the steps reach a page as fast as the engine answers
/// CDP, and that speed decides the DOM (GitHub #575): Preact's TodoMVC
/// re-renders through `setUpdatedAt(Date.now())`, which Preact skips for an
/// unchanged value, so two Enters committed in one millisecond leave the
/// second todo out of the DOM - Crane answered keyUp, insertText and the
/// next keyDown in 0.25-2.4 ms, Chrome 160 in 0.8-1.6 ms. And AngularDart's
/// TodoMVC submits its form on Enter: the next commands went to whatever
/// document was loading. The same pacing for every engine makes the case
/// read each engine's answer to the same input, not its speed.
pub fn actions(arena: Allocator, steps: []const corpus_mod.Step) ![]const Action {
    var out: std.ArrayList(Action) = .empty;
    for (steps) |s| {
        try out.append(arena, .{ .step = s });
        switch (s) {
            .key => |key| try out.append(arena, .{ .settle = key }),
            .focus, .text => {},
        }
    }
    return out.items;
}

/// Whether a settle ended on the document it began on: the two time
/// origins (`performance.timeOrigin`, one per document) are the same.
pub fn sameDocument(before: []const u8, after: []const u8) bool {
    return std.mem.eql(u8, before, after);
}

/// How many documents a key may bring before the case fails.
const max_documents_after_key = 4;

/// A read of the page's document, or that it went away under the read (a
/// navigation replaced it: the evaluation's context was destroyed).
const Read = union(enum) { value: []const u8, failed: []const u8, gone };

fn readOrGone(arena: Allocator, b: *Browser, session_id: []const u8, expression: []const u8) !Read {
    return switch (evaluate(arena, b, session_id, expression) catch |err| switch (err) {
        error.CdpCommandFailed => return .gone,
        else => return err,
    }) {
        .value => |v| .{ .value = v },
        .failed => |why| .{ .failed = why },
    };
}

/// The time origin of the document the page shows once one answers: a
/// navigation in flight holds the command until it commits (Chrome's
/// DevToolsSession, Crane's devtools/held_commands.zig), and a context
/// destroyed under it is asked again. Null: none answered in 20 s.
fn documentOrigin(arena: Allocator, io: Io, b: *Browser, session_id: []const u8) !?[]const u8 {
    var waited: u32 = 0;
    while (waited <= 20_000) : (waited += 50) {
        switch (try readOrGone(arena, b, session_id, "String(performance.timeOrigin)")) {
            .value => |v| return v,
            .failed, .gone => {},
        }
        try Io.sleep(io, .fromMilliseconds(50), .awake);
    }
    return null;
}

/// After a key step: the page settled (page_script.settle) on the document
/// it then shows. A key may navigate - Enter submits a form - and a session's
/// commands wait for that navigation and go to the document it commits, so
/// the settle is repeated until it begins and ends on one document. Null:
/// settled; otherwise why not.
fn settleAfterKey(arena: Allocator, io: Io, b: *Browser, session_id: []const u8) !?[]const u8 {
    var documents: u32 = 0;
    while (documents < max_documents_after_key) : (documents += 1) {
        const before = (try documentOrigin(arena, io, b, session_id)) orelse return "no document answered in 20 s";
        switch (try readOrGone(arena, b, session_id, page_script.settle)) {
            .value => {},
            .failed => |why| return why,
            .gone => continue,
        }
        const after = (try documentOrigin(arena, io, b, session_id)) orelse return "no document answered in 20 s";
        if (sameDocument(before, after)) return null;
    }
    return try std.fmt.allocPrint(arena, "the page changed documents {d} times", .{max_documents_after_key});
}

/// What Runtime.evaluate answered: the value of a string result, or why
/// there is none (an exception's text, another type).
pub const Evaluated = union(enum) { value: []const u8, failed: []const u8 };

pub fn evaluated(arena: Allocator, response: []const u8) !Evaluated {
    const parsed = try std.json.parseFromSliceLeaky(std.json.Value, arena, response, .{});
    if (parsed != .object) return .{ .failed = "not an object" };
    const result = parsed.object.get("result") orelse return .{ .failed = "no result" };
    if (result != .object) return .{ .failed = "no result" };
    if (result.object.get("exceptionDetails")) |details| {
        if (details == .object) {
            if (details.object.get("exception")) |ex| if (ex == .object) if (ex.object.get("description")) |d| if (d == .string) return .{ .failed = d.string };
            if (details.object.get("text")) |t| if (t == .string) return .{ .failed = t.string };
        }
        return .{ .failed = "exception" };
    }
    const inner = result.object.get("result") orelse return .{ .failed = "no result" };
    if (inner != .object) return .{ .failed = "no result" };
    const value = inner.object.get("value") orelse return .{ .failed = "no value" };
    if (value != .string) return .{ .failed = "not a string" };
    return .{ .value = value.string };
}

/// The click points of each case in a reference collection.
pub fn probePoints(arena: Allocator, reference: record.Collection) !std.StringHashMapUnmanaged([]const [2]f64) {
    var map: std.StringHashMapUnmanaged([]const [2]f64) = .empty;
    for (reference.cases) |c| {
        const page = c.page orelse continue;
        const points = try arena.alloc([2]f64, page.clicks.len);
        for (page.clicks, points) |click, *p| p.* = click.p;
        try map.put(arena, c.case, points);
    }
    return map;
}

fn nowMs(io: Io) i64 {
    return Io.Timestamp.now(io, .awake).toMilliseconds();
}

/// Kills the browser's process group when a case passes its deadline.
const Watchdog = struct {
    io: Io,
    deadline_ms: std.atomic.Value(i64) = .init(0),
    pid: std.atomic.Value(i32) = .init(0),
    fired: std.atomic.Value(bool) = .init(false),
    stop: std.atomic.Value(bool) = .init(false),

    fn loop(self: *Watchdog) void {
        while (!self.stop.load(.acquire)) {
            Io.sleep(self.io, .fromMilliseconds(200), .awake) catch {};
            const deadline = self.deadline_ms.load(.acquire);
            if (deadline == 0 or nowMs(self.io) < deadline) continue;
            const pid = self.pid.load(.acquire);
            if (pid > 0) {
                std.posix.kill(-pid, .KILL) catch {};
                std.posix.kill(pid, .KILL) catch {};
            }
            self.fired.store(true, .release);
            self.deadline_ms.store(0, .release);
        }
    }

    fn arm(self: *Watchdog, seconds: u32) void {
        self.fired.store(false, .release);
        self.deadline_ms.store(nowMs(self.io) + @as(i64, seconds) * 1000, .release);
    }

    fn disarm(self: *Watchdog) void {
        self.deadline_ms.store(0, .release);
    }
};

const Browser = struct {
    child: std.process.Child,
    pid: i32,
    ws: *cdp_ws.WebSocket,
    session: cdp_ws.Session,
    profile: []const u8,
    product: []const u8,
    /// The CDP method last sent: a case that fails names it.
    last_method: []const u8 = "",

    fn stop(self: *Browser, gpa: Allocator, io: Io) void {
        self.ws.close();
        gpa.destroy(self.ws);
        std.posix.kill(-self.pid, .TERM) catch {};
        std.posix.kill(self.pid, .TERM) catch {};
        _ = self.child.wait(io) catch {};
        std.posix.kill(-self.pid, .KILL) catch {};
        Io.Dir.cwd().deleteTree(io, self.profile) catch {};
    }
};

pub fn freePort(io: Io) !u16 {
    const address: Io.net.IpAddress = .{ .ip4 = Io.net.Ip4Address.loopback(0) };
    var server = try address.listen(io, .{ .reuse_address = true });
    defer server.deinit(io);
    return server.socket.address.getPort();
}

fn startBrowser(gpa: Allocator, arena: Allocator, io: Io, options: Options, viewport: corpus_mod.Viewport, serial: u32) !Browser {
    const port = try freePort(io);
    const profile = try std.fmt.allocPrint(arena, "{s}.profile-{d}", .{ options.out, serial });
    Io.Dir.cwd().deleteTree(io, profile) catch {};
    try Io.Dir.cwd().createDirPath(io, profile);
    const argv = try launchArgv(arena, options.engine, options.binary, port, profile, viewport);
    const log_path = try std.fmt.allocPrint(arena, "{s}.browser-{d}.log", .{ options.out, serial });
    const log = try Io.Dir.cwd().createFile(io, log_path, .{});
    defer log.close(io);
    var child = try std.process.spawn(io, .{
        .argv = argv,
        .stdin = .ignore,
        .stdout = .{ .file = log },
        .stderr = .{ .file = log },
        .pgid = 0,
    });
    const pid = child.id.?;
    errdefer {
        std.posix.kill(-pid, .KILL) catch {};
        _ = child.wait(io) catch {};
    }
    // The endpoint, as a CDP client finds it, within 30 s.
    var path: []const u8 = "";
    var waited: u32 = 0;
    while (true) : (waited += 100) {
        if (cdp_ws.browserPath(arena, io, port)) |p| {
            path = p;
            break;
        } else |_| {}
        if (waited >= 30_000) return error.BrowserDidNotListen;
        try Io.sleep(io, .fromMilliseconds(100), .awake);
    }
    const ws = try gpa.create(cdp_ws.WebSocket);
    errdefer gpa.destroy(ws);
    try ws.connect(io, port, path);
    var session: cdp_ws.Session = .{ .ws = ws, .gpa = gpa };
    const version = try session.call("Browser.getVersion", "{}", null);
    defer gpa.free(version);
    const product = cdp_ws.resultString(arena, version, "product") catch "";
    return .{ .child = child, .pid = pid, .ws = ws, .session = session, .profile = profile, .product = try arena.dupe(u8, product) };
}

fn call(arena: Allocator, b: *Browser, method: []const u8, params: []const u8, session_id: ?[]const u8) ![]const u8 {
    b.last_method = method;
    const text = try b.session.call(method, params, session_id);
    defer b.session.gpa.free(text);
    return arena.dupe(u8, text);
}

fn evaluate(arena: Allocator, b: *Browser, session_id: []const u8, expression: []const u8) !Evaluated {
    const params = try std.fmt.allocPrint(arena, "{{\"expression\":{f},\"awaitPromise\":true,\"returnByValue\":true}}", .{std.json.fmt(expression, .{})});
    return evaluated(arena, try call(arena, b, "Runtime.evaluate", params, session_id));
}

/// One case in `b`: the page record's JSON text, or why there is none.
fn runCase(arena: Allocator, io: Io, b: *Browser, url: []const u8, case: corpus_mod.Case, viewport: corpus_mod.Viewport, points: []const [2]f64) !union(enum) { page: []const u8, failed: []const u8 } {
    var context_id: ?[]const u8 = null;
    if (call(arena, b, "Target.createBrowserContext", "{}", null)) |ctx| {
        context_id = try cdp_ws.resultString(arena, ctx, "browserContextId");
    } else |err| switch (err) {
        error.CdpCommandFailed => {},
        else => return err,
    }
    const target_params = if (context_id) |c|
        try std.fmt.allocPrint(arena, "{{\"url\":\"about:blank\",\"browserContextId\":{f}}}", .{std.json.fmt(c, .{})})
    else
        "{\"url\":\"about:blank\"}";
    const target_id = try cdp_ws.resultString(arena, try call(arena, b, "Target.createTarget", target_params, null), "targetId");
    defer {
        // The case's own failing method stays the one reported.
        const failed_method = b.last_method;
        const close_params = std.fmt.allocPrint(arena, "{{\"targetId\":{f}}}", .{std.json.fmt(target_id, .{})}) catch "";
        if (call(arena, b, "Target.closeTarget", close_params, null)) |_| {} else |_| {}
        if (context_id) |c| {
            const dispose = std.fmt.allocPrint(arena, "{{\"browserContextId\":{f}}}", .{std.json.fmt(c, .{})}) catch "";
            if (call(arena, b, "Target.disposeBrowserContext", dispose, null)) |_| {} else |_| {}
        }
        b.last_method = failed_method;
    }
    const attach_params = try std.fmt.allocPrint(arena, "{{\"targetId\":{f},\"flatten\":true}}", .{std.json.fmt(target_id, .{})});
    const session_id = try cdp_ws.resultString(arena, try call(arena, b, "Target.attachToTarget", attach_params, null), "sessionId");
    const metrics = try std.fmt.allocPrint(arena, "{{\"width\":{d},\"height\":{d},\"deviceScaleFactor\":1,\"mobile\":false}}", .{ viewport.width, viewport.height });
    _ = try call(arena, b, "Emulation.setDeviceMetricsOverride", metrics, session_id);
    _ = try call(arena, b, "Page.navigate", try std.fmt.allocPrint(arena, "{{\"url\":{f}}}", .{std.json.fmt(url, .{})}), session_id);
    // The navigation has committed when the page's own document answers.
    var waited: u32 = 0;
    while (true) : (waited += 50) {
        switch (try evaluate(arena, b, session_id, "location.href")) {
            .value => |href| if (!std.mem.eql(u8, href, "about:blank")) break,
            .failed => {},
        }
        if (waited >= 20_000) return .{ .failed = "the navigation never committed" };
        try Io.sleep(io, .fromMilliseconds(50), .awake);
    }
    switch (try evaluate(arena, b, session_id, page_script.settle)) {
        .value => {},
        .failed => |why| return .{ .failed = try std.fmt.allocPrint(arena, "settle: {s}", .{why}) },
    }
    if (case.state.steps.len != 0) {
        for (try actions(arena, case.state.steps)) |action| switch (action) {
            .settle => |key| if (try settleAfterKey(arena, io, b, session_id)) |why|
                return .{ .failed = try std.fmt.allocPrint(arena, "settle after {s}: {s}", .{ key, why }) },
            .step => |step| switch (step) {
                // An app that renders after its load event (Ember, cujo) gets
                // up to 10 s to put its input in the page.
                .focus => |selector| {
                    const expression = try page_script.focusExpression(arena, selector);
                    var tried: u32 = 0;
                    while (true) : (tried += 100) {
                        switch (try evaluate(arena, b, session_id, expression)) {
                            .value => |v| {
                                if (std.mem.eql(u8, v, "focused")) break;
                                if (!std.mem.eql(u8, v, "not-found") or tried >= 10_000) return .{ .failed = try std.fmt.allocPrint(arena, "focus {s}: {s}", .{ selector, v }) };
                            },
                            .failed => |why| return .{ .failed = try std.fmt.allocPrint(arena, "focus {s}: {s}", .{ selector, why }) },
                        }
                        try Io.sleep(io, .fromMilliseconds(100), .awake);
                    }
                },
                .text => |text| _ = try call(arena, b, "Input.insertText", try std.fmt.allocPrint(arena, "{{\"text\":{f}}}", .{std.json.fmt(text, .{})}), session_id),
                .key => |key| {
                    const events = keyEvents(key) orelse return .{ .failed = "unknown key" };
                    for (events) |e| _ = try call(arena, b, "Input.dispatchKeyEvent", e, session_id);
                },
            },
        };
        switch (try evaluate(arena, b, session_id, page_script.settle)) {
            .value => {},
            .failed => |why| return .{ .failed = try std.fmt.allocPrint(arena, "settle after the steps: {s}", .{why}) },
        }
    }
    const expression = try page_script.collectExpression(arena, try page_script.pointsJson(arena, points));
    switch (try evaluate(arena, b, session_id, expression)) {
        .value => |text| {
            // A record the scorer can read, or the case failed.
            _ = std.json.parseFromSliceLeaky(record.Page, arena, text, .{ .ignore_unknown_fields = true }) catch return .{ .failed = "the page script's answer is not a page record" };
            return .{ .page = text };
        },
        .failed => |why| return .{ .failed = try std.fmt.allocPrint(arena, "collect: {s}", .{why}) },
    }
}

fn sha256File(arena: Allocator, io: Io, path: []const u8) ![]const u8 {
    const bytes = try Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(2 << 30));
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(bytes, &digest, .{});
    arena.free(bytes);
    const hex = std.fmt.bytesToHex(digest, .lower);
    return arena.dupe(u8, &hex);
}

/// What fontconfig resolves the generic families to on this host (what
/// Chrome on Linux lays text out with); empty where there is no fc-match.
fn fontsOf(gpa: Allocator, arena: Allocator, io: Io) []const u8 {
    var out: std.Io.Writer.Allocating = .init(arena);
    for ([_][]const u8{ "serif", "sans-serif", "monospace" }) |family| {
        const result = std.process.run(gpa, io, .{ .argv = &.{ "fc-match", family } }) catch return out.written();
        defer gpa.free(result.stdout);
        defer gpa.free(result.stderr);
        out.writer.print("{s}: {s}; ", .{ family, std.mem.trim(u8, result.stdout, " \n") }) catch return out.written();
    }
    return out.written();
}

pub fn run(gpa: Allocator, arena: Allocator, io: Io, options: Options) !void {
    const corpus_text = try Io.Dir.cwd().readFileAllocOptions(io, options.corpus_path, arena, .limited(16 << 20), .of(u8), 0);
    var failure: corpus_mod.Failure = .{};
    const corpus = corpus_mod.parse(gpa, arena, corpus_text, &failure) catch |err| {
        std.debug.print("geo_compare: {s}: {t} {s}\n", .{ options.corpus_path, err, failure.what });
        return err;
    };
    var corpus_digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(corpus_text, &corpus_digest, .{});
    const all = try corpus_mod.cases(arena, corpus);

    var probes: std.StringHashMapUnmanaged([]const [2]f64) = .empty;
    if (options.probes) |path| {
        const text = try Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(1 << 30));
        probes = try probePoints(arena, try record.parse(arena, text));
    }

    // The two roots, each served on its own port at "/".
    var wpt_server: ?*fw_server.Server = null;
    defer if (wpt_server) |s| s.stop();
    var fw_srv: ?*fw_server.Server = null;
    defer if (fw_srv) |s| s.stop();
    if (options.wpt_root) |root| wpt_server = try fw_server.Server.start(gpa, io, .{ .root = root });
    if (options.frameworks_dir) |root| fw_srv = try fw_server.Server.start(gpa, io, .{ .root = root });

    const out_file = try Io.Dir.cwd().createFile(io, options.out, .{});
    defer out_file.close(io);

    var watchdog: Watchdog = .{ .io = io };
    const thread = try std.Thread.spawn(.{}, Watchdog.loop, .{&watchdog});
    defer {
        watchdog.stop.store(true, .release);
        thread.join();
    }

    var serial: u32 = 0;
    var browser: ?Browser = null;
    defer if (browser) |*b| b.stop(gpa, io);
    browser = try startBrowser(gpa, arena, io, options, corpus.viewport, serial);
    watchdog.pid.store(browser.?.pid, .release);

    // The run line.
    {
        var line: std.Io.Writer.Allocating = .init(arena);
        try line.writer.print("{{\"schema\":\"{s}\",\"kind\":\"run\",\"engine\":\"{t}\",\"product\":{f},\"binary\":{f},\"sha256\":\"{s}\",\"host\":{f},\"fonts\":{f},\"corpus_sha256\":\"{s}\",\"viewport\":[{d},{d}],\"probes_from\":{f}}}\n", .{
            record.schema,
            options.engine,
            std.json.fmt(browser.?.product, .{}),
            std.json.fmt(options.binary, .{}),
            try sha256File(arena, io, options.binary),
            std.json.fmt(options.host, .{}),
            std.json.fmt(fontsOf(gpa, arena, io), .{}),
            &std.fmt.bytesToHex(corpus_digest, .lower),
            corpus.viewport.width,
            corpus.viewport.height,
            std.json.fmt(options.probes orelse "", .{}),
        });
        try out_file.writeStreamingAll(io, line.written());
    }

    var ran: usize = 0;
    var ok: usize = 0;
    for (all) |case| {
        if (options.only) |prefix| if (!std.mem.startsWith(u8, case.id, prefix)) continue;
        if (options.limit) |n| if (ran >= n) break;
        ran += 1;
        var case_arena_state: std.heap.ArenaAllocator = .init(gpa);
        defer case_arena_state.deinit();
        const case_arena = case_arena_state.allocator();
        const server = switch (case.root) {
            .wpt => wpt_server,
            .frameworks => fw_srv,
        };
        const began = nowMs(io);
        var status: []const u8 = "ok";
        var page: ?[]const u8 = null;
        if (server) |s| {
            if (browser == null) {
                serial += 1;
                browser = startBrowser(gpa, arena, io, options, corpus.viewport, serial) catch |err| {
                    std.debug.print("geo_compare: the browser did not start again: {t}\n", .{err});
                    return err;
                };
                watchdog.pid.store(browser.?.pid, .release);
            }
            const url = try std.fmt.allocPrint(case_arena, "http://127.0.0.1:{d}/{s}", .{ s.port(), case.path });
            watchdog.arm(options.case_timeout_s);
            const result = runCase(case_arena, io, &browser.?, url, case, corpus.viewport, probes.get(case.id) orelse &.{});
            watchdog.disarm();
            if (result) |r| switch (r) {
                .page => |text| page = text,
                .failed => |why| status = why,
            } else |err| {
                const fired = watchdog.fired.load(.acquire);
                status = if (fired)
                    try std.fmt.allocPrint(case_arena, "timeout after {d} s", .{options.case_timeout_s})
                else
                    try std.fmt.allocPrint(case_arena, "cdp {s}: {t}", .{ browser.?.last_method, err });
                // A command the browser refused leaves it running; anything
                // else (a timeout, a closed connection) leaves it gone or out
                // of step: a fresh one for the next case.
                if (fired or err != error.CdpCommandFailed) {
                    watchdog.pid.store(0, .release);
                    browser.?.stop(gpa, io);
                    browser = null;
                }
            }
        } else status = "no root given for this case (--wpt-root / --fw-dir)";
        if (page != null) ok += 1;
        var line: std.Io.Writer.Allocating = .init(case_arena);
        try line.writer.print("{{\"schema\":\"{s}\",\"kind\":\"case\",\"case\":{f},\"group\":{f},\"status\":{f},\"ms\":{d},\"page\":{s}}}\n", .{
            record.schema,
            std.json.fmt(case.id, .{}),
            std.json.fmt(case.group, .{}),
            std.json.fmt(status, .{}),
            @max(0, nowMs(io) - began),
            page orelse "null",
        });
        try out_file.writeStreamingAll(io, line.written());
        std.debug.print("geo_compare: [{d}/{d}] {s}: {s}\n", .{ ran, all.len, case.id, status });
    }
    std.debug.print("geo_compare: {d} cases, {d} read -> {s}\n", .{ ran, ok, options.out });
}

const testing = std.testing;

test "Chrome starts headless with a profile, its endpoint and the corpus window; Crane with its endpoint, isolated, at the corpus viewport" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const chrome = try launchArgv(arena, .chrome, "/b/chrome", 9333, "/o/p", .{ .width = 1280, .height = 720 });
    try testing.expectEqualStrings("/b/chrome", chrome[0]);
    try testing.expectEqualStrings("--headless=new", chrome[1]);
    try testing.expectEqualStrings("--no-sandbox", chrome[chrome_flags.len]);
    try testing.expectEqualStrings("--window-size=1280,720", chrome[chrome_flags.len + 1]);
    try testing.expectEqualStrings("--remote-debugging-port=9333", chrome[chrome_flags.len + 2]);
    try testing.expectEqualStrings("--user-data-dir=/o/p", chrome[chrome_flags.len + 3]);
    try testing.expectEqualStrings("about:blank", chrome[chrome.len - 1]);
    try testing.expectEqual(chrome_flags.len + 5, chrome.len);
    const crane = try launchArgv(arena, .crane, "/b/crane", 9334, "/o/p", .{ .width = 800, .height = 600 });
    try testing.expectEqualStrings("/b/crane", crane[0]);
    try testing.expectEqualStrings("--remote-debugging-port=9334", crane[1]);
    try testing.expectEqualStrings("--mcp-port=off", crane[2]);
    try testing.expectEqualStrings("--isolated", crane[3]);
    try testing.expectEqualStrings("--viewport=800x600", crane[crane.len - 1]);
}

test "Enter is a keyDown with its text and a keyUp; no other key is known" {
    const events = keyEvents("Enter").?;
    try testing.expect(std.mem.indexOf(u8, events[0], "\"type\":\"keyDown\"") != null);
    try testing.expect(std.mem.indexOf(u8, events[0], "\"text\":\"\\r\"") != null);
    try testing.expect(std.mem.indexOf(u8, events[1], "\"type\":\"keyUp\"") != null);
    try testing.expectEqual(@as(?[2][]const u8, null), keyEvents("Tab"));
    // Every key the corpus may name has its events.
    for (corpus_mod.known_keys) |k| try testing.expect(keyEvents(k) != null);
}

test "the steps are paced as a person types: each key is followed by a settle, text and focus are not" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const steps = [_]corpus_mod.Step{
        .{ .focus = ".new-todo" },
        .{ .text = "Buy milk" },
        .{ .key = "Enter" },
        .{ .text = "Walk the dog" },
        .{ .key = "Enter" },
    };
    const planned = try actions(arena, &steps);
    try testing.expectEqual(@as(usize, 7), planned.len);
    try testing.expectEqualStrings(".new-todo", planned[0].step.focus);
    try testing.expectEqualStrings("Buy milk", planned[1].step.text);
    try testing.expectEqualStrings("Enter", planned[2].step.key);
    try testing.expectEqualStrings("Enter", planned[3].settle);
    try testing.expectEqualStrings("Walk the dog", planned[4].step.text);
    try testing.expectEqualStrings("Enter", planned[5].step.key);
    try testing.expectEqualStrings("Enter", planned[6].settle);
    // No steps, nothing to pace.
    try testing.expectEqual(@as(usize, 0), (try actions(arena, &.{})).len);
}

test "a settle after a key is on one document only when the document it began on is the one it ended on" {
    try testing.expect(sameDocument("1797537603317.125", "1797537603317.125"));
    // A navigation the key began brought another document (its time origin).
    try testing.expect(!sameDocument("1797537603317.125", "1797537603342.5"));
}

test "Runtime.evaluate's answer: a string value, an exception's description, another type" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    try testing.expectEqualStrings("complete", (try evaluated(arena, "{\"id\":4,\"result\":{\"result\":{\"type\":\"string\",\"value\":\"complete\"}}}")).value);
    try testing.expectEqualStrings("TypeError: x is not a function", (try evaluated(arena, "{\"id\":4,\"result\":{\"result\":{\"type\":\"object\"},\"exceptionDetails\":{\"text\":\"Uncaught\",\"exception\":{\"description\":\"TypeError: x is not a function\"}}}}")).failed);
    try testing.expectEqualStrings("Uncaught", (try evaluated(arena, "{\"id\":4,\"result\":{\"result\":{\"type\":\"object\"},\"exceptionDetails\":{\"text\":\"Uncaught\"}}}")).failed);
    try testing.expectEqualStrings("not a string", (try evaluated(arena, "{\"id\":4,\"result\":{\"result\":{\"type\":\"number\",\"value\":3}}}")).failed);
}

test "probe points: each reference case's click points, in its order" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const reference = try record.parse(arena,
        \\{"schema":"crane-geo/1","kind":"run","engine":"chrome"}
        \\{"schema":"crane-geo/1","kind":"case","case":"g/a.html#loaded","group":"g","status":"ok","page":{"viewport":[1280,720,1],"elements":[],"clicks":[{"k":"a","p":[1,2],"h":"a"},{"k":"b","p":[3.5,4],"h":null}],"probes":[]}}
        \\{"schema":"crane-geo/1","kind":"case","case":"g/b.html#loaded","group":"g","status":"timeout","page":null}
    );
    const map = try probePoints(arena, reference);
    const points = map.get("g/a.html#loaded").?;
    try testing.expectEqual(@as(usize, 2), points.len);
    try testing.expectEqual([2]f64{ 3.5, 4 }, points[1]);
    try testing.expect(map.get("g/b.html#loaded") == null);
}
