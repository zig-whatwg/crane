//! A WebDriver session's remote end (src/webdriver/remote_end.zig) driving a
//! Browser on the test's own thread, as an in-process local end does: each
//! command is run, then the Browser's event loop spins until the command
//! answers (WebDriver's remote end steps run "in parallel" with the page; the
//! local end waits for the response).
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
pub const webdriver = @import("webdriver");

pub const RemoteEnd = webdriver.RemoteEnd;
pub const Request = webdriver.remote_end.Request;
pub const ErrorCode = webdriver.protocol.ErrorCode;

/// A command's response, copied out of the completion. OWNED.
pub const Answer = union(enum) {
    /// The success data's JSON text.
    success: []u8,
    failure: struct { code: ErrorCode, message: []u8 },

    pub fn deinit(self: Answer) void {
        switch (self) {
            .success => |json| testing.allocator.free(json),
            .failure => |f| testing.allocator.free(f.message),
        }
    }

    /// The success data, or the test fails naming the error.
    pub fn data(self: Answer) ![]const u8 {
        return switch (self) {
            .success => |json| json,
            .failure => |f| {
                std.debug.print("expected success, got {s}: {s}\n", .{ @tagName(f.code), f.message });
                return error.TestUnexpectedResult;
            },
        };
    }

    /// The error code, or the test fails naming the data.
    pub fn errorCode(self: Answer) !ErrorCode {
        return switch (self) {
            .failure => |f| f.code,
            .success => |json| {
                std.debug.print("expected an error, got success {s}\n", .{json});
                return error.TestUnexpectedResult;
            },
        };
    }
};

/// A command's completion, copied out as it answers.
const Wait = struct {
    answer: ?Answer = null,
    failed: bool = false,

    fn completion(self: *Wait) webdriver.remote_end.Completion {
        return .{ .context = self, .done = done };
    }

    fn done(context: *anyopaque, answer: webdriver.remote_end.Answer) void {
        const wait: *Wait = @ptrCast(@alignCast(context));
        wait.answer = switch (answer) {
            .success => |json| .{ .success = testing.allocator.dupe(u8, json) catch {
                wait.failed = true;
                return;
            } },
            .failure => |f| .{ .failure = .{ .code = f.code, .message = testing.allocator.dupe(u8, f.message) catch {
                wait.failed = true;
                return;
            } } },
        };
    }

    fn met(context: *anyopaque) bool {
        const wait: *Wait = @ptrCast(@alignCast(context));
        return wait.answer != null or wait.failed;
    }
};

pub const Harness = struct {
    browser: *browser_mod.Browser,
    remote: *RemoteEnd,

    /// A Browser whose first page shows `markup` (at http://wd.test/), and a
    /// remote end whose current top-level browsing context is that page.
    pub fn start(markup: []const u8) !Harness {
        return startAt(markup, "http://wd.test/");
    }

    /// `start`, the page's URL `url` (https for a secure context).
    pub fn startAt(markup: []const u8, url: []const u8) !Harness {
        const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = true });
        errdefer browser.deinit();
        try browser.navigate("about:blank", .window);
        const page = browser.current_context orelse return error.NoPage;
        try page.loadHTML(markup, .{ .base_url = url });
        const remote = try RemoteEnd.create(testing.allocator, browser);
        errdefer remote.destroy();
        remote.setCurrentTopLevel(browser.hostTraversableId() orelse return error.NoPage);
        var self: Harness = .{ .browser = browser, .remote = remote };
        // Frames load as tasks after the page's own load.
        self.settle();
        return self;
    }

    pub fn deinit(self: *Harness) void {
        self.remote.destroy();
        self.browser.deinit();
    }

    /// Turn the event loop until it has nothing left to do (bounded).
    pub fn settle(self: *Harness) void {
        var turns: usize = 0;
        while (turns < 40) : (turns += 1) {
            const worked = self.browser.runEventLoopUntilIdle(25) catch return;
            if (!worked) return;
        }
    }

    /// Run `request`, spinning the event loop until it answers.
    pub fn call(self: *Harness, request: Request) !Answer {
        var wait: Wait = .{};
        self.remote.run(request, wait.completion());
        return self.awaitAnswer(&wait);
    }

    /// Run the WebDriver BiDi command `method` with the JSON `parameters`
    /// (the in-process transport's runBidi), spinning the event loop until
    /// it answers.
    pub fn bidi(self: *Harness, method: []const u8, parameters: []const u8) !Answer {
        const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, parameters, .{});
        defer parsed.deinit();
        var wait: Wait = .{};
        self.remote.runBidi(method, parsed.value, wait.completion());
        return self.awaitAnswer(&wait);
    }

    fn awaitAnswer(self: *Harness, wait: *Wait) !Answer {
        if (!Wait.met(wait)) _ = try self.browser.spinEventLoopUntil(.{ .context = wait, .met = Wait.met }, 10_000);
        if (wait.failed) return error.OutOfMemory;
        return wait.answer orelse error.CommandNeverAnswered;
    }

    /// Run `command` with the JSON `parameters`.
    pub fn send(self: *Harness, command: webdriver.remote_end.Command, parameters: []const u8) !Answer {
        return self.sendTo(command, "", parameters);
    }

    /// Run `command` with a URL variable (an element or shadow root id) and
    /// the JSON `parameters`.
    pub fn sendTo(self: *Harness, command: webdriver.remote_end.Command, id: []const u8, parameters: []const u8) !Answer {
        const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, parameters, .{});
        defer parsed.deinit();
        return self.call(.{ .command = command, .id = id, .parameters = parsed.value });
    }

    /// Run `script` in the current browsing context's window (Execute
    /// Script with no arguments) and answer its result's JSON. OWNED.
    pub fn eval(self: *Harness, script: []const u8) ![]u8 {
        var params: std.Io.Writer.Allocating = .init(testing.allocator);
        defer params.deinit();
        try params.writer.writeAll("{\"script\":");
        try std.json.Stringify.encodeJsonString(script, .{}, &params.writer);
        try params.writer.writeAll(",\"args\":[]}");
        const answer = try self.send(.execute_script, params.written());
        errdefer answer.deinit();
        _ = try answer.data();
        return answer.success;
    }
};

/// The reference a web element, shadow root, window or frame reference
/// object carries (`{"element-6066-...": "<id>"}`), from a JSON value. OWNED.
pub fn referenceOf(json: []const u8, identifier: []const u8) ![]u8 {
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, json, .{});
    defer parsed.deinit();
    const object = switch (parsed.value) {
        .object => |o| o,
        else => return error.NotAReference,
    };
    const id = object.get(identifier) orelse return error.NotAReference;
    return switch (id) {
        .string => |s| testing.allocator.dupe(u8, s),
        else => error.NotAReference,
    };
}

pub const element_identifier = "element-6066-11e4-a52e-4f735466cecf";
pub const shadow_identifier = "shadow-6066-11e4-a52e-4f735466cecf";
pub const window_identifier = "window-fcc6-11e5-b4f8-330a88ab9d7f";
pub const frame_identifier = "frame-075b-4da1-b6ba-e579c2d3230a";

/// Run `body` on a thread of its own: each test starts its own Browser
/// (tests/AGENTS.md, "A test directory is one executable").
pub fn onFreshThread(comptime body: fn () anyerror!void) !void {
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
