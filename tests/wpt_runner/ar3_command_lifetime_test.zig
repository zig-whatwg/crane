//! testdriver's actions, as the WPT runner runs them: the page pushes an
//! action message on message-queue.js's queue (here by hand, as
//! testdriver-extra.js's create_action does), the runner's local end
//! (testdriver_client.zig) reads it with wptrunner's resume script (Execute
//! Async Script), runs it through Crane's shipped WebDriver remote end, and
//! answers with window.postMessage({cmd_id, type: "testdriver-complete",
//! status, message}). Each test drives a real Browser and turns its event
//! loop as the runner does (`Setup.settle`).
const std = @import("std");
const browser_mod = @import("browser");
const engine = @import("engine");
const client_mod = @import("testdriver_client.zig");
const wpt_browser = @import("wpt_browser.zig");
const wpt_server = @import("wpt_server.zig");
const html_full = @import("html_full");
const clock = @import("clock");
const testing = std.testing;

const resume_rel = "tests/wpt/tools/wptrunner/wptrunner/executors/testharness_webdriver_resume.js";

/// The page's side: the runner's testharnessreport.js (message-queue.js,
/// and the test window's mark), then testdriver-extra.js's create_action in
/// small - push the message, resolve with its answer's data.
const page_side = "<script>" ++ wpt_server.report_js ++ "</script>" ++
    \\<script>
    \\globalThis.answers = new Map();
    \\addEventListener('message', e => {
    \\  const d = e.data;
    \\  if (!d || d.type !== 'testdriver-complete') return;
    \\  const resolve = answers.get(d.cmd_id);
    \\  answers.delete(d.cmd_id);
    \\  if (resolve) resolve(d);
    \\});
    \\globalThis.send = (action, params) => new Promise(resolve => {
    \\  const id = __wptrunner_message_queue.push({type: 'action', action, params});
    \\  answers.set(id, resolve);
    \\});
    \\globalThis.outcome = d => d.status === 'success' ? JSON.parse(d.message).result : 'error: ' + d.message;
    \\</script>
;

/// A Browser on `url` showing `markup` after the page's side, the runner's
/// local end, and the test begun (wptrunner's run(): its resume loop).
const Setup = struct {
    browser: *browser_mod.Browser,
    client: *client_mod.Client,
    resume_js: []u8,

    fn start(markup: []const u8, url: []const u8) !Setup {
        const resume_js = std.Io.Dir.cwd().readFileAlloc(std.testing.io, resume_rel, testing.allocator, .limited(1 << 20)) catch return error.SkipZigTest;
        errdefer testing.allocator.free(resume_js);
        const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = true });
        errdefer browser.deinit();
        try browser.navigate("about:blank", .window);
        const page = browser.current_context orelse return error.NoPage;
        const html = try std.mem.concat(testing.allocator, u8, &.{ "<!doctype html>", page_side, markup });
        defer testing.allocator.free(html);
        try page.loadHTML(html, .{ .base_url = url });
        const client = try client_mod.Client.create(testing.allocator, browser);
        errdefer client.destroy();
        client.beginTest(browser.hostTraversableId() orelse return error.NoPage, "/ar3", resume_js, clock.monotonicMillis() + 20_000);
        return .{ .browser = browser, .client = client, .resume_js = resume_js };
    }

    fn deinit(self: *Setup) void {
        self.client.endTest();
        wpt_browser.WptBrowser.resetPermissions(self.browser.scope);
        self.client.destroy();
        self.browser.deinit();
        testing.allocator.free(self.resume_js);
    }

    /// The event loop and the local end, until the page's `result` is no
    /// longer "pending".
    fn settle(self: *Setup) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        var turns: usize = 0;
        while (turns < 200) : (turns += 1) {
            _ = try self.browser.runEventLoopBlocking(10);
            self.client.pump();
            const value = try page.evaluateScriptToString("String(globalThis.result)", testing.allocator);
            defer testing.allocator.free(value);
            if (!std.mem.eql(u8, value, "pending")) return;
        }
        return error.NeverSettled;
    }

    fn run(self: *Setup, script: []const u8) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        try page.runScript(script);
    }
};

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
        if (err == error.SkipZigTest) return err;
        return err;
    }
}

/// Send an action and put its outcome in `result`.
fn action(comptime name: []const u8, comptime params: []const u8) []const u8 {
    return "globalThis.result = 'pending'; send('" ++ name ++ "', " ++ params ++ ").then(d => { result = String(outcome(d)); });";
}

// ----------------------------------------------------------------------------
// The answer: a result, wptrunner's error words, or nothing once the test ends
// ----------------------------------------------------------------------------

fn answersAndErrors() !void {
    var setup = try Setup.start("<button id=b aria-label='Labelled'>x</button>", "http://example.test/ar3");
    defer setup.deinit();
    // A computed label: the action's result.
    try setup.run(comptime action("get_computed_label", "{selectors: ['#b']}"));
    try setup.settle();
    try setup.run("if (result !== 'Labelled') throw new Error(result);");
    // No element: the selector array's ValueError, in wptrunner's words.
    try setup.run(comptime action("click", "{selectors: ['#missing']}"));
    try setup.settle();
    try setup.run(
        \\if (result !== "error: Action click failed: Selector array '['#missing']' matches no elements") throw new Error(result);
    );
    // An action the runner does not have.
    try setup.run(comptime action("set_spc_transaction_mode", "{mode: 'none'}"));
    try setup.settle();
    try setup.run("if (result !== 'error: Action set_spc_transaction_mode not implemented') throw new Error(result);");
    // The test ends with an action unanswered: nothing answers it after.
    try setup.run(comptime action("get_window_rect", "{}"));
    setup.client.endTest();
    _ = try setup.browser.runEventLoopBlocking(20);
    setup.client.pump();
    try setup.run("if (result !== 'pending') throw new Error('an ended test heard ' + result);");
}

test "an action is answered with its result or wptrunner's error words, and not once its test ended" {
    try onFreshThread(answersAndErrors);
}

/// A BiDi action runs as a task after the message it came in is freed: its
/// params are the task's own copy, keys and strings included. They were
/// borrowed from the freed message, and permissions.setPermission read its
/// descriptor's name from freed memory ("invalid permission descriptor":
/// geolocation/tojson.https.window.js ERROR in the lane's first smoke run).
fn bidiActionOutlivesItsMessage() !void {
    var setup = try Setup.start("<body></body>", "https://web-platform.test:8443/geolocation/tojson.https.window.html");
    defer setup.deinit();
    try setup.run(
        \\globalThis.result = 'pending';
        \\send('bidi.permissions.set_permission', {descriptor: {name: 'geolocation'}, state: 'granted', origin: location.origin})
        \\  .then(d => d.status === 'success' ? navigator.permissions.query({ name: 'geolocation' }) : Promise.reject(d.message))
        \\  .then(status => { result = status.state; }, error => { result = 'rejected:' + error; });
    );
    try setup.settle();
    try setup.run("if (result !== 'granted') throw new Error('bidi set_permission: ' + result);");
}

test "a BiDi action's params outlive the message they came in" {
    try onFreshThread(bidiActionOutlivesItsMessage);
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
/// WptBrowser.resetPermissions, its counterpart, beside the cookie jar's
/// clear.
fn permissionOverrideEndsWithItsTest() !void {
    // A real origin: its statuses and overrides have a permission key.
    var setup = try Setup.start("<body></body>", "http://127.0.0.1:65533/permissions/event-model.https.html");
    defer setup.deinit();
    const browser = setup.browser;
    const page = browser.current_context orelse return error.NoPage;
    // What event-model.https.html's last test leaves behind.
    try setup.run(
        \\globalThis.result = 'pending';
        \\send('set_permission', {permission_params: { descriptor: { name: 'geolocation' }, state: 'granted' }})
        \\  .then(() => navigator.permissions.query({ name: 'geolocation' }))
        \\  .then(status => { result = status.state; }, error => { result = 'rejected:' + error; });
    );
    try setup.settle();
    try page.runScript("if (result !== 'granted') throw new Error('set_permission did not grant: ' + result);");

    // The next file's start: the runner's per-file step.
    setup.client.endTest();
    wpt_browser.WptBrowser.resetPermissions(browser.scope);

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
    // A secure origin: its statuses and overrides have a permission key.
    var setup = try Setup.start("<body></body>", "http://127.0.0.1:65533/permissions/permissions-garbage-collect.https.html");
    defer setup.deinit();
    // Both calls from inside a task (a timer's), as a test's code runs: the
    // query's resolution is queued for a later turn, and the command must
    // not overtake it.
    try setup.run(
        \\globalThis.result = 'pending';
        \\const order = [];
        \\setTimeout(() => {
        \\  navigator.permissions.query({ name: 'geolocation' }).then(status => {
        \\    order.push('query:' + status.state);
        \\    status.onchange = () => { order.push('change:' + status.state); result = order.join(' '); };
        \\  });
        \\  send('set_permission', { permission_params: { descriptor: { name: 'geolocation' }, state: 'granted' } })
        \\    .then(() => order.push('set'), error => { result = 'rejected:' + error; });
        \\}, 0);
    );
    try setup.settle();
    try setup.run(
        \\if (result !== 'query:prompt set change:granted' && result !== 'query:prompt change:granted')
        \\  throw new Error('the command ran before the page\'s earlier task: ' + result);
    );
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

fn clickRounds(setup: *Setup, comptime round: ClickRound, rounds: usize) !void {
    const browser = setup.browser;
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
                // The frame's window as the action's context: its
                // testdriver window id, which the local end searches for.
                try page.runScript(
                    \\frame.contentWindow.__wptrunner_id = 'codegen1-frame';
                    \\send('click', { selectors: ['#codegen1-b'], context: 'codegen1-frame' }).then(
                    \\  d => { result = d.status !== 'success' ? 'rejected:' + d.message : clicked ? 'done' : 'resolved with no click'; });
                );
                try setup.settle();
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
    var setup = try Setup.start("<body></body>", "http://example.test/codegen1-click");
    defer setup.deinit();
    const browser = setup.browser;
    // A first round, so what one frame and one command make once is made
    // before the reading.
    try clickRounds(&setup, round, 1);
    try collectAll(browser);
    const before = try nativeContexts(browser);
    try clickRounds(&setup, round, 3);
    try collectAll(browser);
    const after = try nativeContexts(browser);
    if (before != after) std.debug.print("3 frames ({s}): native contexts {d} -> {d}\n", .{ @tagName(round), before, after });
    try testing.expectEqual(before, after);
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
    // A secure origin: navigator.clipboard exists, and the override has a
    // permission key (the top-level origin).
    var setup = try Setup.start("<body>Body needed for test_driver.click()</body>", "https://web-platform.test:8443/clipboard-apis/permissions/readText-granted.https.html");
    defer setup.deinit();
    const page = setup.browser.current_context orelse return error.NoPage;

    // tryGrantReadPermission().
    try page.runScript(
        \\globalThis.result = 'pending';
        \\send('set_permission', { permission_params: { descriptor: { name: 'clipboard-read' }, state: 'granted' } })
        \\  .then(d => { result = d.status === 'success' ? 'set' : 'rejected:' + d.message; });
    );
    try setup.settle();
    try page.runScript("if (result !== 'set') throw new Error('set_permission refused clipboard-read: ' + result);");

    // waitForUserActivation(): the click's activation, then readText() of
    // the empty clipboard, which only the granted permission lets through.
    html_full.user_activation.notifyActivation(page.document_instance orelse return error.NoDocument);
    try page.runScript(
        \\result = 'pending';
        \\navigator.clipboard.readText()
        \\  .then(text => { result = 'fulfilled:[' + text + ']'; }, error => { result = 'rejected:' + error.name; });
    );
    try setup.settle();
    try page.runScript("if (result !== 'fulfilled:[]') throw new Error('a granted clipboard-read did not read the empty clipboard: ' + result);");

    // tryGrantWritePermission(): accepted too.
    try page.runScript(
        \\result = 'pending';
        \\send('set_permission', { permission_params: { descriptor: { name: 'clipboard-write' }, state: 'granted' } })
        \\  .then(d => { result = d.status === 'success' ? 'set' : 'rejected:' + d.message; });
    );
    try setup.settle();
    try page.runScript("if (result !== 'set') throw new Error('set_permission refused clipboard-write: ' + result);");

    // permissions.query keeps refusing the clipboard names (Firefox and
    // Safari; [ruling clip1-1] R3).
    try page.runScript(
        \\result = 'pending';
        \\navigator.permissions.query({ name: 'clipboard-read' })
        \\  .then(status => { result = 'fulfilled:' + status.state; }, error => { result = 'rejected:' + error.name; });
    );
    try setup.settle();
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
