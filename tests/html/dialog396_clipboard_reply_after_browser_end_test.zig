//! GH #396, the clipboard: a clipboard request's platform Reply may complete
//! after its Browser ended (docs/platform-protocol.md section 4) - an
//! embedder's clipboard that answers later. Neither navigator.clipboard's
//! read nor a copy's write waits for it, so the late completion must touch
//! nothing of that Browser.
//!
//! The testing platform holds the requests (`setClipboardHold(true)`) and the
//! test takes their Replies.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const html = @import("html");
const platform = @import("platform");
const Browser = browser_mod.Browser;

/// Run `body` on a thread of its own: each test starts its own Browser, and a
/// test directory is one process (AGENTS.md "A test directory is one
/// executable").
fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            body() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| {
        std.debug.print("failed with {s}\n", .{@errorName(err)});
        return err;
    }
}

fn browserPlatformOf(browser: *Browser) !*platform.BrowserPlatform {
    const realm = browser.getRealm() orelse return error.NoRealm;
    return html.platform_state.of(realm) orelse error.NoBrowserPlatform;
}

const Completion = enum { deliver, drop };
const Request = enum { read, write };

fn completedAfterBrowserEnd(request: Request, completion: Completion) !void {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    var browser_alive = true;
    defer if (browser_alive) browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><div id=host contenteditable>copied</div></body>", .{ .base_url = "https://web-platform.test:8443/" });
    const bp = try browserPlatformOf(browser);
    platform.adapter.setClipboardHold(bp, true);
    // The user's activation of the page (HTML 6.4.3), as a click gives.
    html.user_activation.notifyActivation(page.document_instance.?);

    switch (request) {
        // Async Clipboard API: the read waits for nothing (its promise does).
        .read => try page.runScript("navigator.clipboard.readText().then(() => {}, () => {});"),
        // A copy: the platform's write is asked, not waited for.
        .write => try page.runScript(
            \\getSelection().selectAllChildren(document.getElementById('host'));
            \\document.execCommand('copy');
        ),
    }
    var read_reply: ?platform.Reply(platform.ClipboardItems) = null;
    var write_reply: ?platform.Reply(platform.Unit) = null;
    switch (request) {
        .read => read_reply = platform.adapter.takeHeldClipboardRead(bp) orelse return error.NoHeldRead,
        .write => write_reply = platform.adapter.takeHeldClipboardWrite(bp) orelse return error.NoHeldWrite,
    }

    browser_alive = false;
    browser.deinit();

    // The embedder's clipboard answers after the Browser ended.
    if (read_reply) |reply| switch (completion) {
        .deliver => {
            const none: [0]platform.ClipboardEntry = .{};
            const items: platform.ClipboardItems = .{ .ptr = &none, .len = 0 };
            reply.deliver(reply.context, &items);
        },
        .drop => reply.drop(reply.context),
    };
    if (write_reply) |reply| switch (completion) {
        .deliver => reply.deliver(reply.context, &platform.Unit{}),
        .drop => reply.drop(reply.context),
    };
}

fn readDelivered() !void {
    try completedAfterBrowserEnd(.read, .deliver);
}
fn readDropped() !void {
    try completedAfterBrowserEnd(.read, .drop);
}
fn writeDelivered() !void {
    try completedAfterBrowserEnd(.write, .deliver);
}
fn writeDropped() !void {
    try completedAfterBrowserEnd(.write, .drop);
}

test "a clipboard read's platform reply delivered after its Browser ended touches nothing of that Browser" {
    try onFreshThread(readDelivered);
}

test "a clipboard read's platform reply dropped after its Browser ended touches nothing of that Browser" {
    try onFreshThread(readDropped);
}

test "a copy's platform write completed after its Browser ended touches nothing of that Browser" {
    try onFreshThread(writeDelivered);
}

test "a copy's platform write dropped after its Browser ended touches nothing of that Browser" {
    try onFreshThread(writeDropped);
}
