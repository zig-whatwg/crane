//! GH #396: a simple dialog's platform Reply may complete after its Browser
//! ended - the platform protocol lets it (docs/platform-protocol.md section 4:
//! "a pending request's record outlives its Browser until the platform
//! completes it"), as an embedder's native dialog the user closes later. A
//! host can answer the prompt while that dialog still shows (WebDriver's
//! Accept Alert, through the opening's DialogAnswer), the page goes on, and
//! its Browser ends. The late completion must touch nothing of that Browser.
//!
//! The testing platform holds the dialog (`setDialogMode(.hold)`) and the
//! test takes its Reply, as the embedder's dialog would keep it.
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

/// The host's side: waits (bounded) for the platform to hold the dialog,
/// takes its Reply - the embedder's dialog from here - and answers the open
/// prompt as WebDriver's Accept Alert does.
const Host = struct {
    bp: *platform.BrowserPlatform,
    answer: html.navigation.user_prompts.DialogAnswer,
    taken: ?platform.Reply(platform.DialogResult) = null,
    answered: bool = false,

    fn run(self: *Host) void {
        var waited: usize = 0;
        while (platform.adapter.heldDialogCount(self.bp) == 0 and waited < 5_000) : (waited += 5) {
            std.Io.sleep(testing.io, .fromMilliseconds(5), .awake) catch {};
        }
        self.taken = platform.adapter.takeHeldDialogReply(self.bp);
        self.answered = self.answer.call(true, "");
    }
};

const Completion = enum { deliver, drop };

fn completedAfterBrowserEnd(completion: Completion) !void {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    var browser_alive = true;
    defer if (browser_alive) browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "http://example.test/one" });
    const bp = try browserPlatformOf(browser);
    platform.adapter.setDialogMode(bp, .hold);
    const pending = html.simple_dialogs.pendingOf(browser.scope) orelse return error.NoPendingPrompt;

    var host: Host = .{ .bp = bp, .answer = pending.dialogAnswer() };
    const host_thread = try std.Thread.spawn(.{}, Host.run, .{&host});
    // HTML 8.9.1 alert(): the Browser's thread pauses until the host answers.
    page.runScript("globalThis.returned = (alert('held'), 'yes')") catch |err| {
        host_thread.join();
        return err;
    };
    host_thread.join();
    try testing.expect(host.answered);
    const reply = host.taken orelse return error.NoHeldDialog;
    // The host answered while the platform's dialog showed: the platform was
    // asked to take it down (protocol section 4's cancelRequest hint).
    try testing.expectEqual(@as(usize, 1), platform.adapter.dialogCancelCount(bp));
    const returned = try page.evaluateScriptToString("String(globalThis.returned)", testing.allocator);
    defer testing.allocator.free(returned);
    try testing.expectEqualStrings("yes", returned);

    browser_alive = false;
    browser.deinit();

    // The embedder's dialog closes after the Browser ended.
    switch (completion) {
        .deliver => {
            const result: platform.DialogResult = .{ .accepted = false };
            reply.deliver(reply.context, &result);
        },
        .drop => reply.drop(reply.context),
    }
}

fn deliveredAfterBrowserEnd() !void {
    try completedAfterBrowserEnd(.deliver);
}

fn droppedAfterBrowserEnd() !void {
    try completedAfterBrowserEnd(.drop);
}

test "a dialog's platform reply delivered after its Browser ended touches nothing of that Browser" {
    try onFreshThread(deliveredAfterBrowserEnd);
}

test "a dialog's platform reply dropped after its Browser ended touches nothing of that Browser" {
    try onFreshThread(droppedAfterBrowserEnd);
}

/// The platform that still holds the dialog at the Browser's end - it took
/// the cancelRequest as the hint it is - drops it then
/// (destroyBrowserPlatform), while the Browser's prompt state stands.
fn heldAtBrowserEnd() !void {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "http://example.test/one" });
    const bp = try browserPlatformOf(browser);
    platform.adapter.setDialogMode(bp, .hold);
    const pending = html.simple_dialogs.pendingOf(browser.scope) orelse return error.NoPendingPrompt;
    const Answerer = struct {
        fn run(b: *platform.BrowserPlatform, answer: html.navigation.user_prompts.DialogAnswer) void {
            var waited: usize = 0;
            while (platform.adapter.heldDialogCount(b) == 0 and waited < 5_000) : (waited += 5) {
                std.Io.sleep(testing.io, .fromMilliseconds(5), .awake) catch {};
            }
            _ = answer.call(true, "");
        }
    };
    const thread = try std.Thread.spawn(.{}, Answerer.run, .{ bp, pending.dialogAnswer() });
    page.runScript("alert('held')") catch |err| {
        thread.join();
        return err;
    };
    thread.join();
    try testing.expectEqual(@as(usize, 1), platform.adapter.heldDialogCount(bp));
    try testing.expectEqual(@as(usize, 1), platform.adapter.dialogCancelCount(bp));
}

/// The platform answers its own dialog: nothing to cancel.
fn platformAnswers() !void {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "http://example.test/one" });
    const bp = try browserPlatformOf(browser);
    // Dismissed at once, inside the call (headless's answer).
    const answer = try page.evaluateScriptToString("String(confirm('dismissed?'))", testing.allocator);
    defer testing.allocator.free(answer);
    try testing.expectEqualStrings("false", answer);
    try testing.expectEqual(@as(usize, 0), platform.adapter.dialogCancelCount(bp));
}

test "a dialog the platform answers itself is not cancelled" {
    try onFreshThread(platformAnswers);
}

test "a host's answer while the platform's dialog shows hints cancelRequest, and the dialog still held at the Browser's end is dropped then" {
    try onFreshThread(heldAtBrowserEnd);
}
