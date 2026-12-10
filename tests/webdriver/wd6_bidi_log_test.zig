//! WebDriver BiDi's session.subscribe / session.unsubscribe and the log
//! module's log.entryAdded (src/webdriver/bidi_log.zig), through the remote
//! end's in-process transport (RemoteEnd.runBidi, setEventSink): what
//! testdriver's bidi.log.entry_added.subscribe reaches (wptrunner's
//! BidiEventsProtocolPart).
const std = @import("std");
const testing = std.testing;
const h = @import("harness.zig");

/// The session's event sink: every event's method and params, copied.
const Heard = struct {
    events: std.ArrayListUnmanaged([]u8) = .empty,

    fn sink(self: *Heard) h.webdriver.bidi_log.EventSink {
        return .{ .context = self, .emit = emit };
    }

    fn emit(context: *anyopaque, method: []const u8, params: []const u8) void {
        const self: *Heard = @ptrCast(@alignCast(context));
        const line = std.mem.concat(testing.allocator, u8, &.{ method, " ", params }) catch return;
        self.events.append(testing.allocator, line) catch testing.allocator.free(line);
    }

    fn deinit(self: *Heard) void {
        for (self.events.items) |line| testing.allocator.free(line);
        self.events.deinit(testing.allocator);
    }
};

/// The subscription id session.subscribe answered. OWNED.
fn subscriptionOf(answer: h.Answer) ![]u8 {
    const parsed = try std.json.parseFromSlice(struct { subscription: []const u8 }, testing.allocator, try answer.data(), .{});
    defer parsed.deinit();
    return testing.allocator.dupe(u8, parsed.value.subscription);
}

/// Run `script` in the page, then turn the loop so a queued event is
/// delivered.
fn print(harness: *h.Harness, script: []const u8) !void {
    const result = try harness.eval(script);
    testing.allocator.free(result);
    harness.settle();
}

fn entryAdded() !void {
    var harness = try h.Harness.start("<!doctype html><body></body>");
    defer harness.deinit();
    var heard: Heard = .{};
    defer heard.deinit();
    harness.remote.setEventSink(heard.sink());

    // Nothing is heard before a subscription.
    try print(&harness, "console.log('before');");
    try testing.expectEqual(@as(usize, 0), heard.events.items.len);

    const subscribed = try harness.bidi("session.subscribe", "{\"events\":[\"log.entryAdded\"]}");
    defer subscribed.deinit();
    const id = try subscriptionOf(subscribed);
    defer testing.allocator.free(id);

    try print(&harness, "console.warn('hello', 42, true, null);");
    try testing.expectEqual(@as(usize, 1), heard.events.items.len);
    const line = heard.events.items[0];
    try testing.expect(std.mem.startsWith(u8, line, "log.entryAdded "));
    const Entry = struct {
        type: []const u8,
        method: []const u8,
        level: []const u8,
        text: []const u8,
        source: struct { context: []const u8 },
        args: []const struct { type: []const u8 },
    };
    const parsed = try std.json.parseFromSlice(Entry, testing.allocator, line["log.entryAdded ".len..], .{ .ignore_unknown_fields = true });
    defer parsed.deinit();
    // 7.8.3.1's console steps: the method's level, the printed text, the
    // window's browsing context, and each argument as a remote value.
    try testing.expectEqualStrings("console", parsed.value.type);
    try testing.expectEqualStrings("warn", parsed.value.method);
    try testing.expectEqualStrings("warn", parsed.value.level);
    try testing.expectEqualStrings("hello 42 true null", parsed.value.text);
    var buffer: [24]u8 = undefined;
    const top = try std.fmt.bufPrint(&buffer, "{d}", .{harness.browser.hostTraversableId().?});
    try testing.expectEqualStrings(top, parsed.value.source.context);
    try testing.expectEqual(@as(usize, 4), parsed.value.args.len);
    try testing.expectEqualStrings("string", parsed.value.args[0].type);
    try testing.expectEqualStrings("number", parsed.value.args[1].type);
    try testing.expectEqualStrings("boolean", parsed.value.args[2].type);
    try testing.expectEqualStrings("null", parsed.value.args[3].type);

    // console.error is the error level.
    try print(&harness, "console.error('bad');");
    try testing.expectEqual(@as(usize, 2), heard.events.items.len);
    try testing.expect(std.mem.indexOf(u8, heard.events.items[1], "\"level\":\"error\"") != null);

    // Unsubscribed: nothing more is heard.
    var params: [64]u8 = undefined;
    const unsubscribe = try std.fmt.bufPrint(&params, "{{\"subscriptions\":[\"{s}\"]}}", .{id});
    const unsubscribed = try harness.bidi("session.unsubscribe", unsubscribe);
    defer unsubscribed.deinit();
    _ = try unsubscribed.data();
    try print(&harness, "console.log('after');");
    try testing.expectEqual(@as(usize, 2), heard.events.items.len);
}

test "session.subscribe to log.entryAdded hears the page's console, and session.unsubscribe ends it" {
    try h.onFreshThread(entryAdded);
}

fn invalidArguments() !void {
    var harness = try h.Harness.start("<!doctype html><body></body>");
    defer harness.deinit();
    // An event the remote end does not have.
    const unknown = try harness.bidi("session.subscribe", "{\"events\":[\"network.beforeRequestSent\"]}");
    defer unknown.deinit();
    try testing.expectEqual(h.ErrorCode.invalid_argument, try unknown.errorCode());
    // No events.
    const empty = try harness.bidi("session.subscribe", "{\"events\":[]}");
    defer empty.deinit();
    try testing.expectEqual(h.ErrorCode.invalid_argument, try empty.errorCode());
    // A context no browsing context has.
    const missing = try harness.bidi("session.subscribe", "{\"events\":[\"log.entryAdded\"],\"contexts\":[\"987654321\"]}");
    defer missing.deinit();
    try testing.expectEqual(h.ErrorCode.no_such_window, try missing.errorCode());
    // A subscription the session does not have.
    const stranger = try harness.bidi("session.unsubscribe", "{\"subscriptions\":[\"77\"]}");
    defer stranger.deinit();
    try testing.expectEqual(h.ErrorCode.invalid_argument, try stranger.errorCode());
}

test "session.subscribe and session.unsubscribe reject what the session cannot hear or does not have" {
    try h.onFreshThread(invalidArguments);
}

fn scopedToItsContext() !void {
    var harness = try h.Harness.start("<!doctype html><body></body>");
    defer harness.deinit();
    var heard: Heard = .{};
    defer heard.deinit();
    harness.remote.setEventSink(heard.sink());
    var buffer: [96]u8 = undefined;
    const params = try std.fmt.bufPrint(&buffer, "{{\"events\":[\"log\"],\"contexts\":[\"{d}\"]}}", .{harness.browser.hostTraversableId().?});
    const subscribed = try harness.bidi("session.subscribe", params);
    defer subscribed.deinit();
    _ = try subscribed.data();
    try print(&harness, "console.info('mine');");
    try testing.expectEqual(@as(usize, 1), heard.events.items.len);
    try testing.expect(std.mem.indexOf(u8, heard.events.items[0], "\"text\":\"mine\"") != null);
    // The session ends with the subscription standing: its teardown detaches
    // the console host (no leak, no report after).
}

test "a subscription to a context hears that context's console, and the session's end detaches it" {
    try h.onFreshThread(scopedToItsContext);
}
