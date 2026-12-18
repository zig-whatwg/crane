//! A load a page starts while handling trusted user input goes past its
//! host's six busy HTTP/1.1 connections (GitHub #560, lane net10, [ruling
//! net10-3]); one started at any other time waits for one of them.
//!
//! Gecko's urgent start: a load made while its Window dispatches a trusted
//! user-input event - pointerdown, pointerup, mousedown, mouseup, click,
//! touchstart, touchend, an activation-triggering key's keydown, keypress or
//! keyup - with the listeners' microtasks and the event's default action,
//! never past a task boundary, may open one of the three spare connections
//! a top-level navigation got in #523. Measured 2026-12-18 with six fetches
//! to a host held: Firefox 161 sends a click's or a keydown's fetch, XHR,
//! image and a fetch after `await null` at once, and holds a timer's, a
//! setTimeout(0) from the click's and an iframe form submission's; Chrome
//! 159 holds every one; Safari 27.3 held a keydown's fetch.
//!
//! The input comes through src/html/user_input.zig, as CDP's
//! Input.dispatchMouseEvent and WebDriver's actions deliver it: trusted
//! events. A click script dispatches (`el.click()`) is not user input; nor
//! is a dedicated worker's fetch, whose global is no Window.
//!
//! The page is one Browser's host page (loaded from a string, so it took no
//! connection); its six held fetches, to its own host, hold the six. Every
//! wait is for an event the test reads - the server's counts, the Browser's
//! count of transfers waiting for a slot - bounded by give_up only to stop
//! a test whose event never comes.
//!
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const fetch = @import("fetch");
const browser_mod = @import("browser");
const give_up = @import("give_up");
const input = @import("html").user_input;
const http = @import("module1_http_server.zig");

const Browser = browser_mod.Browser;

const page_url = "http://net10.test/page.html";

const held_paths = [_][]const u8{ "/hold1", "/hold2", "/hold3", "/hold4", "/hold5", "/hold6" };

const routes = [_]http.Route{
    // Six fetches answered only once the test releases them: they hold the
    // host's six connections.
    .{ .path = held_paths[0], .content_type = "text/plain", .held = true },
    .{ .path = held_paths[1], .content_type = "text/plain", .held = true },
    .{ .path = held_paths[2], .content_type = "text/plain", .held = true },
    .{ .path = held_paths[3], .content_type = "text/plain", .held = true },
    .{ .path = held_paths[4], .content_type = "text/plain", .held = true },
    .{ .path = held_paths[5], .content_type = "text/plain", .held = true },
    // The loads under test, answered at once.
    .{ .path = "/probe-click", .content_type = "text/plain", .body = "ok" },
    .{ .path = "/probe-key", .content_type = "text/plain", .body = "ok" },
    .{ .path = "/probe-xhr", .content_type = "text/plain", .body = "ok" },
    .{ .path = "/probe-img", .content_type = "image/gif" },
    .{ .path = "/probe-await", .content_type = "text/plain", .body = "ok" },
    .{ .path = "/probe-timer", .content_type = "text/plain", .body = "ok" },
    .{ .path = "/probe-timeout", .content_type = "text/plain", .body = "ok" },
    .{ .path = "/probe-untrusted", .content_type = "text/plain", .body = "ok" },
    .{ .path = "/probe-worker", .content_type = "text/plain", .body = "ok" },
};

/// The page: a button. `setup` gives it a click listener that runs
/// `globalThis.onClick`, a keydown listener on the document that runs
/// `globalThis.onKey`, and a dedicated worker (made from a blob: URL, so it
/// takes no connection) that fetches what it is sent.
const page_html = "<!doctype html><title>page</title><link rel=icon href=\"data:,\"><body><button id=b>b</button>";

const setup =
    \\globalThis.onClick = null;
    \\globalThis.onKey = null;
    \\document.getElementById('b').addEventListener('click', () => { if (onClick) onClick(); });
    \\document.addEventListener('keydown', () => { if (onKey) onKey(); });
    \\globalThis.worker = new Worker(URL.createObjectURL(new Blob(["onmessage = e => { fetch(e.data); }"])));
    \\'ok'
;

const Fixture = struct {
    server: *http.Server,
    browser: *Browser,
    page: u64 = 0,
    pointer: input.Pointer = .{},
    keyboard: input.Keyboard = .{},
    proxy_buf: [64]u8 = undefined,

    fn start() !*Fixture {
        const self = try testing.allocator.create(Fixture);
        errdefer testing.allocator.destroy(self);
        self.* = .{ .server = undefined, .browser = undefined };
        self.server = try http.Server.start(testing.allocator, &routes);
        errdefer self.server.stop();
        const proxy = try self.server.proxyUrl(&self.proxy_buf);
        self.browser = try Browser.init(testing.allocator, .{
            .snapshot_path = "",
            .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
        });
        errdefer self.browser.deinit();
        try self.browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
        const context = self.browser.current_context orelse return error.NoPage;
        try context.loadHTML(page_html, .{ .base_url = page_url });
        self.page = self.browser.hostTraversableId() orelse return error.NoPage;
        try self.run(setup);
        return self;
    }

    fn stop(self: *Fixture) void {
        self.browser.deinit();
        self.server.stop();
        testing.allocator.destroy(self);
    }

    fn network(self: *Fixture) !*fetch.network.NetworkContext {
        return self.browser.scope.existing(fetch.network.NetworkContext) orelse error.NoNetwork;
    }

    /// Run `source` in the page, which must answer "ok".
    fn run(self: *Fixture, source: []const u8) !void {
        const realm = self.browser.traversableRealm(self.page) orelse return error.NoRealm;
        const answer = try engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
        defer testing.allocator.free(answer);
        try testing.expectEqualStrings("ok", answer);
    }

    fn pageDocument(self: *Fixture) !*runtime.Instance {
        const context = self.browser.current_context orelse return error.NoPage;
        return context.document_instance orelse error.NoDocument;
    }

    /// A trusted click on the button, as CDP's Input.dispatchMouseEvent
    /// makes one: a move over it, a press, a release.
    fn click(self: *Fixture) !void {
        const button = (try interfaces.Document.call_getElementById(try self.pageDocument(), runtime.DOMString.initInterned("b"))) orelse return error.NoButton;
        input.pointerMove(&self.pointer, button, .{});
        input.pointerDown(&self.pointer, 0, .{});
        input.pointerUp(&self.pointer, 0, .{});
    }

    /// A trusted key press, as CDP's Input.dispatchKeyEvent makes one.
    fn press(self: *Fixture) !void {
        const document = try self.pageDocument();
        const key: input.Key = .{ .key = "a", .code = "KeyA", .key_code = 65, .text = "a" };
        input.keyDown(&self.keyboard, document, key, .{});
        input.keyUp(&self.keyboard, document, key, .{});
    }

    /// Turn the loop until `path` reached the server `want` times.
    fn turnUntilCount(self: *Fixture, path: []const u8, want: u32) !void {
        const deadline = give_up.Deadline.default();
        while (self.server.count(path) < want) {
            try deadline.check(path);
            _ = try self.browser.runEventLoopBlocking(10);
        }
    }

    /// Turn the loop until `want` transfers of the Browser wait for a slot.
    fn turnUntilWaiting(self: *Fixture, want: usize) !void {
        const net = try self.network();
        const deadline = give_up.Deadline.default();
        while (net.waitingForConnectionSlot() != want) {
            try deadline.check("transfers waiting for a connection slot");
            _ = try self.browser.runEventLoopBlocking(10);
        }
    }

    /// The page's six held fetches are at the server, nothing waiting.
    fn holdTheSix(self: *Fixture) !void {
        try self.run("for (let k = 1; k <= 6; k++) fetch('/hold' + k); 'ok'");
        for (held_paths) |path| try self.turnUntilCount(path, 1);
        try testing.expectEqual(@as(usize, 0), (try self.network()).waitingForConnectionSlot());
    }

    fn sixStillHang(self: *Fixture) !void {
        for (held_paths) |path| try testing.expectEqual(@as(u32, 0), self.server.answered(path));
    }

    fn release(self: *Fixture) void {
        for (held_paths) |path| self.server.release(path);
    }
};

fn logReporter(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

test "net10 user input: a click's fetch, XHR, image and post-await fetch, and a key's fetch, go past the host's six busy connections" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    try fixture.holdTheSix();

    try fixture.run("onClick = () => { fetch('/probe-click'); }; 'ok'");
    try fixture.click();
    try fixture.turnUntilCount("/probe-click", 1);
    try fixture.sixStillHang();

    try fixture.run("onKey = () => { fetch('/probe-key'); }; 'ok'");
    try fixture.press();
    try fixture.turnUntilCount("/probe-key", 1);

    try fixture.run("onClick = () => { const x = new XMLHttpRequest(); x.open('GET', '/probe-xhr'); x.send(); }; 'ok'");
    try fixture.click();
    try fixture.turnUntilCount("/probe-xhr", 1);

    try fixture.run("onClick = () => { const i = new Image(); i.src = '/probe-img'; globalThis.img = i; }; 'ok'");
    try fixture.click();
    try fixture.turnUntilCount("/probe-img", 1);

    // A microtask of the click's listener runs inside its dispatch.
    try fixture.run("onClick = () => { (async () => { await null; fetch('/probe-await'); })(); }; 'ok'");
    try fixture.click();
    try fixture.turnUntilCount("/probe-await", 1);

    try fixture.sixStillHang();
    fixture.release();
}

test "net10 user input: a timer's fetch, a click's setTimeout(0), a script's el.click() and a worker the click messages all wait for one of the six" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    try fixture.holdTheSix();

    // No input at all.
    try fixture.run("setTimeout(() => fetch('/probe-timer'), 0); 'ok'");
    try fixture.turnUntilWaiting(1);
    // Past the click's task boundary.
    try fixture.run("onClick = () => { setTimeout(() => fetch('/probe-timeout'), 0); }; 'ok'");
    try fixture.click();
    try fixture.turnUntilWaiting(2);
    // A click script dispatches is untrusted: no user input.
    try fixture.run("onClick = () => { fetch('/probe-untrusted'); }; document.getElementById('b').click(); 'ok'");
    try fixture.turnUntilWaiting(3);
    // A dedicated worker's global is no Window.
    try fixture.run("onClick = () => { worker.postMessage('http://net10.test/probe-worker'); }; 'ok'");
    try fixture.click();
    try fixture.turnUntilWaiting(4);

    for ([_][]const u8{ "/probe-timer", "/probe-timeout", "/probe-untrusted", "/probe-worker" }) |path| {
        try testing.expectEqual(@as(u32, 0), fixture.server.count(path));
    }
    try fixture.sixStillHang();
    // Once the six end, each goes.
    fixture.release();
    for ([_][]const u8{ "/probe-timer", "/probe-timeout", "/probe-untrusted", "/probe-worker" }) |path| {
        try fixture.turnUntilCount(path, 1);
    }
}
