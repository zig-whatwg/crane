//! The computed testdriver commands own their pending arguments, independently
//! of HTML's intentionally weak ARIA associations. Exercise the real timers.
const std = @import("std");
const browser_mod = @import("browser");
const engine = @import("engine");
const driver_mod = @import("test_driver.zig");
const html_full = @import("html_full");
const testing = std.testing;
const Finish = enum { resolve, reject, cancel, destroy };

fn exercise(comptime finish: Finish) !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "about:blank" });
    var driver: ?*driver_mod.TestDriver = try driver_mod.TestDriver.create(testing.allocator);
    defer if (driver) |d| d.destroy();
    driver.?.defineNatives(browser.getRealm() orelse return error.NoRealm);
    try page.runScript(
        \\globalThis.argument = document.createElement('div');
        \\argument.setAttribute('aria-label', 'Own detached name');
        \\globalThis.weak = new WeakRef(argument);
        \\globalThis.result = 'pending';
    );
    // Leave the job that constructed WeakRef before testing the native hold.
    _ = try browser.runEventLoopBlocking(20);
    try page.runScript(
        \\__crane_test_driver_get_computed_label(argument).then(
        \\  value => { result = value; },
        \\  error => { result = 'rejected:' + error; });
        \\argument = null;
        \\TestUtils.gc();
        \\if (weak.deref() === undefined) throw new Error('pending command lost argument');
    );
    try testing.expectEqual(@as(usize, 1), driver.?.commands.items.len);
    switch (finish) {
        .resolve => {
            _ = try browser.runEventLoopBlocking(20);
            try page.runScript("if (result !== 'Own detached name') throw new Error('wrong computed name: ' + result);");
        },
        .reject => {
            // Fail the computation's arena allocation after the real command
            // has taken its argument, so reject must release that same hold.
            var failing = testing.FailingAllocator.init(testing.allocator, .{ .fail_index = 0 });
            driver.?.allocator = failing.allocator();
            defer driver.?.allocator = testing.allocator;
            _ = try browser.runEventLoopBlocking(20);
            try testing.expect(failing.has_induced_failure);
            try page.runScript("if (!result.startsWith('rejected:')) throw new Error('command did not reject: ' + result);");
        },
        .cancel => {
            driver.?.endTest();
            _ = try browser.runEventLoopBlocking(20);
            try page.runScript("if (result !== 'pending') throw new Error('cancelled command fired');");
        },
        .destroy => {
            driver.?.destroy();
            driver = null;
            _ = try browser.runEventLoopBlocking(20);
            try page.runScript("if (result !== 'pending') throw new Error('destroyed driver fired');");
        },
    }
    if (driver) |d| try testing.expectEqual(@as(usize, 0), d.commands.items.len);
    // Each exit must release the argument exactly once: collection proves
    // there is no surviving root, and the allocator/engine catch over-release.
    try page.runScript(
        \\TestUtils.gc();
        \\if (weak.deref() !== undefined) throw new Error('completed command retained argument');
    );
}

fn onFreshThread(comptime finish: Finish) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn run(self: *@This()) void {
            exercise(finish) catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.run, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}

test "computed command releases its argument after normal resolution" {
    try onFreshThread(.resolve);
}

test "computed command releases its argument after rejection" {
    try onFreshThread(.reject);
}

test "endTest cancels the timer and releases its pending argument" {
    try onFreshThread(.cancel);
}

test "driver teardown releases a pending argument before its timer fires" {
    try onFreshThread(.destroy);
}

// ----------------------------------------------------------------------------
// Lane flaky5: no permission override outlives its test
// ----------------------------------------------------------------------------

/// One Browser serves every file of a runner process, and its automation
/// overrides lived in it: permissions/event-model.https.html ends with
/// geolocation "granted", so a later permissions/permissions-cg.https.html in
/// the same process changed nothing with its own set_permission("granted"),
/// heard no change event, and timed out (generation 210's sweep, shard 5
/// spawn 26). wptrunner's Chrome executor resets the overrides before every
/// test (ChromeDriverTestharnessProtocolPart.reset_browser_state: CDP
/// Browser.resetPermissions); the runner's per-file step calls
/// TestDriver.resetPermissions, its counterpart, beside the cookie jar's
/// clear.
fn permissionOverrideEndsWithItsTest() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    // A real origin: its statuses and overrides have a permission key.
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "http://127.0.0.1:65533/permissions/event-model.https.html" });
    const driver = try driver_mod.TestDriver.create(testing.allocator);
    defer driver.destroy();
    driver.defineNatives(browser.getRealm() orelse return error.NoRealm);
    // What event-model.https.html's last test leaves behind.
    try page.runScript(
        \\globalThis.result = 'pending';
        \\__crane_test_driver_set_permission({ descriptor: { name: 'geolocation' }, state: 'granted' })
        \\  .then(() => navigator.permissions.query({ name: 'geolocation' }))
        \\  .then(status => { result = status.state; }, error => { result = 'rejected:' + error; });
    );
    try runUntilSettled(browser);
    try page.runScript("if (result !== 'granted') throw new Error('set_permission did not grant: ' + result);");

    // The next file's start: the runner's per-file step.
    driver.endTest();
    driver_mod.TestDriver.resetPermissions(browser.scope);

    try page.runScript(
        \\result = 'pending';
        \\navigator.permissions.query({ name: 'geolocation' })
        \\  .then(status => { result = status.state; }, error => { result = 'rejected:' + error; });
    );
    try runUntilSettled(browser);
    try page.runScript("if (result !== 'prompt') throw new Error('the previous test\\'s override survived: ' + result);");
}

/// The event loop, until the page's `result` is no longer "pending".
fn runUntilSettled(browser: *browser_mod.Browser) !void {
    const page = browser.current_context orelse return error.NoPage;
    var turns: usize = 0;
    while (turns < 50) : (turns += 1) {
        _ = try browser.runEventLoopBlocking(20);
        const value = try page.evaluateScriptToString("String(globalThis.result)", testing.allocator);
        defer testing.allocator.free(value);
        if (!std.mem.eql(u8, value, "pending")) return;
    }
    return error.NeverSettled;
}

test "no permission override outlives its test: the per-file reset drops them" {
    const Run = struct {
        failure: ?anyerror = null,
        fn run(self: *@This()) void {
            permissionOverrideEndsWithItsTest() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.run, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}

// ----------------------------------------------------------------------------
// Lane blk5: a command starts after the tasks its page queued before it
// ----------------------------------------------------------------------------

/// A WebDriver command reaches the page from outside it: wptrunner's
/// testdriver posts it to the harness, whose WebDriver client sends it to the
/// remote end, so a task the page queued before it asked has run by the time
/// the command's steps do. Its first step ran on a native timer of the same
/// turn, ahead of such a task: permissions/permissions-garbage-collect.https
/// .html queries a status and sets the permission in one task, and the
/// override landed before the query's task made the status - which then read
/// "granted" already and heard no change (TIMEOUT; Chrome 157 passes).
fn commandStartsAfterQueuedTasks() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    // A secure origin: its statuses and overrides have a permission key.
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "http://127.0.0.1:65533/permissions/permissions-garbage-collect.https.html" });
    const driver = try driver_mod.TestDriver.create(testing.allocator);
    defer driver.destroy();
    driver.defineNatives(browser.getRealm() orelse return error.NoRealm);
    // Both calls from inside a task (a timer's), as a test's code runs: the
    // query's resolution is queued for a later turn, and the command must
    // not overtake it.
    try page.runScript(
        \\globalThis.result = 'pending';
        \\const order = [];
        \\setTimeout(() => {
        \\  navigator.permissions.query({ name: 'geolocation' }).then(status => {
        \\    order.push('query:' + status.state);
        \\    status.onchange = () => { order.push('change:' + status.state); result = order.join(' '); };
        \\  });
        \\  __crane_test_driver_set_permission({ descriptor: { name: 'geolocation' }, state: 'granted' })
        \\    .then(() => order.push('set'), error => { result = 'rejected:' + error; });
        \\}, 0);
    );
    try runUntilSettled(browser);
    try page.runScript(
        \\if (result !== 'query:prompt set change:granted' && result !== 'query:prompt change:granted')
        \\  throw new Error('the command ran before the page\'s earlier task: ' + result);
    );
    driver.endTest();
    driver_mod.TestDriver.resetPermissions(browser.scope);
}

test "a testdriver command starts after the tasks its page queued before it" {
    const Run = struct {
        failure: ?anyerror = null,
        fn run(self: *@This()) void {
            commandStartsAfterQueuedTasks() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.run, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}

// ----------------------------------------------------------------------------
// Lane codegen1: Element Click releases what scrollIntoView returns
// ----------------------------------------------------------------------------

/// WebDriver 12.5.1 Element Click step 5, "scroll into view" the element,
/// calls its scrollIntoView and discards the result. Since CSSOM View made
/// that a Promise<ScrollResult> (lane codegen1, item 2), the result is a
/// promise of the ELEMENT's realm, handed to the caller OWNED, as every impl
/// result is handed to the binding (engine.Owned.take). If the remote end
/// drops it unreleased, a strong handle keeps the promise, and with it the
/// realm the promise was made in, for the life of the process. In the
/// bug-finding run that kept the realms holding popups in 10 WPT files
/// (fetch/metadata/window-open.https.sub.html and nine others).
///
/// Each round makes a frame and clicks a button in it from the top realm,
/// with the frame's window as the command's context (testdriver's
/// bless(..., win)). It waits for the command, then removes the frame. The
/// frame's realm must be collected: the agent's native contexts read the same
/// after three rounds as before them, as they do for the control's rounds,
/// which click nothing.
const ClickRound = enum {
    /// A frame made and removed: the control.
    none,
    /// A frame whose button the command clicks before the frame is removed.
    click_in_frame,
};

fn clickRounds(browser: *browser_mod.Browser, comptime round: ClickRound, rounds: usize) !void {
    const page = browser.current_context orelse return error.NoPage;
    for (0..rounds) |_| {
        try page.runScript(
            \\globalThis.frame = document.createElement('iframe');
            \\document.body.append(frame);
            \\globalThis.clicked = false;
            \\{
            \\  const button = frame.contentDocument.createElement('button');
            \\  button.id = 'codegen1-b';
            \\  button.onclick = () => { clicked = true; };
            \\  frame.contentDocument.body.append(button);
            \\}
            \\globalThis.result = 'pending';
        );
        switch (round) {
            .none => try page.runScript("result = 'done';"),
            .click_in_frame => {
                try page.runScript(
                    \\__crane_test_driver_click(['#codegen1-b'], frame.contentWindow).then(
                    \\  () => { result = clicked ? 'done' : 'resolved with no click'; },
                    \\  error => { result = 'rejected:' + error; });
                );
                try runUntilSettled(browser);
            },
        }
        try page.runScript(
            \\if (result !== 'done') throw new Error('click: ' + result);
            \\frame.remove(); globalThis.frame = null;
        );
        _ = try browser.runEventLoopBlocking(20);
    }
}

/// Collect, and let what a collection queues run (a detached realm's end) a
/// few times over (tests/html/rejprom1_outstanding_set_test.zig's `collect`).
fn collectAll(browser: *browser_mod.Browser) !void {
    const page = browser.current_context orelse return error.NoPage;
    for (0..6) |_| {
        try page.runScript("TestUtils.gc(); TestUtils.gc();");
        _ = try browser.runEventLoopBlocking(20);
    }
}

fn nativeContexts(browser: *browser_mod.Browser) !usize {
    const agent = browser.getAgent() orelse return error.NoAgent;
    return engine.heapStatistics(agent).realm_count;
}

fn clickedFrameRealmCollected(comptime round: ClickRound) !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "http://example.test/codegen1-click" });
    const driver = try driver_mod.TestDriver.create(testing.allocator);
    defer driver.destroy();
    driver.defineNatives(browser.getRealm() orelse return error.NoRealm);
    // A first round, so what one frame and one command make once is made
    // before the reading.
    try clickRounds(browser, round, 1);
    try collectAll(browser);
    const before = try nativeContexts(browser);
    try clickRounds(browser, round, 3);
    try collectAll(browser);
    const after = try nativeContexts(browser);
    if (before != after) std.debug.print("3 frames ({s}): native contexts {d} -> {d}\n", .{ @tagName(round), before, after });
    try testing.expectEqual(before, after);
    driver.endTest();
}

fn onOwnThread(comptime round: ClickRound) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn run(self: *@This()) void {
            clickedFrameRealmCollected(round) catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.run, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}

test "removed frames leave no native context (the control: no click)" {
    try onOwnThread(.none);
}

test "Element Click on a frame's button leaves no native context once the frame is removed: scrollIntoView's promise is released" {
    try onOwnThread(.click_in_frame);
}

// ----------------------------------------------------------------------------
// Lane gate1 (GitHub #205): set_permission takes the clipboard permissions
// ----------------------------------------------------------------------------

/// Permissions B.1.1 "Set Permission" converts the descriptor to its name's
/// permission descriptor type (step 4); which names a remote end has one for
/// is its own: ChromeDriver hands the descriptor to CDP Browser.setPermission,
/// whose PermissionDescriptorToPermissionType (Chrome 157.0.8103.78,
/// content/browser/devtools/protocol/browser_handler.cc) takes clipboard-read
/// (CLIPBOARD_READ_WRITE) and clipboard-write (CLIPBOARD_SANITIZED_WRITE).
/// The runner refused both, as permissions.query does, so
/// clipboard-apis/permissions/readText-granted.https.html's
/// tryGrantReadPermission() left "prompt" in place and its read of an empty
/// clipboard was refused: the 0.1 gate's one hard blocker. The steps are the
/// file's: grant clipboard-read, then the user's click, then readText().
fn clipboardPermissionIsSettable() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    // A secure origin: navigator.clipboard exists, and the override has a
    // permission key (the top-level origin).
    try page.loadHTML("<!doctype html><body>Body needed for test_driver.click()</body>", .{ .base_url = "https://web-platform.test:8443/clipboard-apis/permissions/readText-granted.https.html" });
    const driver = try driver_mod.TestDriver.create(testing.allocator);
    defer driver.destroy();
    driver.defineNatives(browser.getRealm() orelse return error.NoRealm);
    defer driver_mod.TestDriver.resetPermissions(browser.scope);
    defer driver.endTest();

    // tryGrantReadPermission().
    try page.runScript(
        \\globalThis.result = 'pending';
        \\__crane_test_driver_set_permission({ descriptor: { name: 'clipboard-read' }, state: 'granted' })
        \\  .then(() => { result = 'set'; }, error => { result = 'rejected:' + String(error); });
    );
    try runUntilSettled(browser);
    try page.runScript("if (result !== 'set') throw new Error('set_permission refused clipboard-read: ' + result);");

    // waitForUserActivation(): the click's activation, then readText() of
    // the empty clipboard, which only the granted permission lets through.
    html_full.user_activation.notifyActivation(page.document_instance orelse return error.NoDocument);
    try page.runScript(
        \\result = 'pending';
        \\navigator.clipboard.readText()
        \\  .then(text => { result = 'fulfilled:[' + text + ']'; }, error => { result = 'rejected:' + error.name; });
    );
    try runUntilSettled(browser);
    try page.runScript("if (result !== 'fulfilled:[]') throw new Error('a granted clipboard-read did not read the empty clipboard: ' + result);");

    // tryGrantWritePermission(): accepted too.
    try page.runScript(
        \\result = 'pending';
        \\__crane_test_driver_set_permission({ descriptor: { name: 'clipboard-write' }, state: 'granted' })
        \\  .then(() => { result = 'set'; }, error => { result = 'rejected:' + String(error); });
    );
    try runUntilSettled(browser);
    try page.runScript("if (result !== 'set') throw new Error('set_permission refused clipboard-write: ' + result);");

    // permissions.query keeps refusing the clipboard names (Firefox and
    // Safari; [ruling clip1-1] R3).
    try page.runScript(
        \\result = 'pending';
        \\navigator.permissions.query({ name: 'clipboard-read' })
        \\  .then(status => { result = 'fulfilled:' + status.state; }, error => { result = 'rejected:' + error.name; });
    );
    try runUntilSettled(browser);
    try page.runScript("if (result !== 'rejected:TypeError') throw new Error('permissions.query answered clipboard-read: ' + result);");
}

test "set_permission grants clipboard-read, and readText of an empty clipboard then resolves the empty string" {
    const Run = struct {
        failure: ?anyerror = null,
        fn run(self: *@This()) void {
            clipboardPermissionIsSettable() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.run, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}
