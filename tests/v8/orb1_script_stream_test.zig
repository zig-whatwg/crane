//! engine.scriptStream*: ECMAScript ParseText(sourceText, Script) on a text
//! that arrives in pieces - Fetch's opaque-response-safelist check, step 15
//! ("determine if response is JavaScript and not JSON"; whatwg/fetch#1755,
//! GitHub #569, [rulings orb1-17, orb1-18]). The whole-body parse never
//! answers for a body that never ends (web-platform-tests/wpt#66863: the
//! abort test's infinite no-cors text/plain body); a streaming parse answers
//! a syntax error when its parser reaches it, and a Script only at the end.
//!
//! The contract pinned here:
//! - a run of dots is rejected on its first push, its input never ended;
//! - a large real script pushed in pieces parses on until its end, and is a
//!   Script then; an error at the end (an unclosed paren) is found at the
//!   end; an early error (a duplicate let) as soon as it is read;
//! - at most four parses run in the process: a fifth begin is Busy;
//! - a stream released mid-parse leaves no thread: the agent's turn reaps it
//!   once its parse stops, and its slot frees;
//! - the agent's end ends every parse still running, within a bounded wait
//!   (its slices counted), and a stream its owner holds past it is a shell
//!   only that owner's release frees.
//!
//! The file shares tests/v8's process: it starts the engine as any file may
//! (initializeEngine is idempotent) and makes its own agents.

const std = @import("std");
const testing = std.testing;
const test_process = @import("test_process.zig");
const protocol = @import("engine");
const v8 = @import("v8");
const script_stream = v8.protocol_script_stream;

const no_hooks: protocol.HostHooks = .{};

fn newAgent() !*protocol.Agent {
    test_process.start();
    return protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
}

/// The stream's state once it is no longer `.parsing`, or `.parsing` after
/// five seconds.
fn settled(stream: *protocol.ScriptStream) protocol.ScriptStreamState {
    var waited: usize = 0;
    while (waited < 5000) : (waited += 1) {
        const state = protocol.scriptStreamState(stream);
        if (state != .parsing) return state;
        std.Io.sleep(testing.io, .fromMilliseconds(1), .awake) catch {};
    }
    return .parsing;
}

/// The agent's turn until no stream of the process holds a slot, for at most
/// five seconds; whether none does.
fn reaped(agent: *protocol.Agent) bool {
    var waited: usize = 0;
    while (waited < 5000) : (waited += 1) {
        _ = protocol.runEngineTasks(agent);
        if (script_stream.slotsInUse() == 0) return true;
        std.Io.sleep(testing.io, .fromMilliseconds(1), .awake) catch {};
    }
    return false;
}

/// A real script of at least `size` bytes: declarations, functions, a class,
/// template and regexp literals, comments - a library's shapes.
fn bigScript(size: usize) ![]u8 {
    var text: std.ArrayListUnmanaged(u8) = .empty;
    errdefer text.deinit(testing.allocator);
    var i: usize = 0;
    while (text.items.len < size) : (i += 1) {
        try text.print(testing.allocator,
            \\// part {d}
            \\var v{d} = {{ a: [1, 2, {d}], b: `t${{{d}}}`, c: /x{d}+/g }};
            \\function f{d}(x, y = {d}) {{ if (x > y) {{ return x - y; }} return f{d}(x + 1, y); }}
            \\class C{d} {{ #p = {d}; get p() {{ return this.#p; }} static s() {{ return new C{d}().p; }} }}
            \\
        , .{ i, i, i, i, i, i, i, i, i, i, i });
    }
    return text.toOwnedSlice(testing.allocator);
}

test "orb1 scriptStream: a run of dots is rejected on its first push - its input never ended" {
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    const stream = try protocol.scriptStreamBegin(agent);
    try protocol.scriptStreamPush(stream, &@as([2048]u8, @splat('.')));
    try testing.expectEqual(protocol.ScriptStreamState.rejected, settled(stream));
    protocol.scriptStreamRelease(agent, stream);
    try testing.expect(reaped(agent));
    try testing.expectEqual(@as(usize, 0), script_stream.liveStreams(agent));
}

test "orb1 scriptStream: a large script pushed in pieces parses on until its end, and is a Script then" {
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    const text = try bigScript(1024 * 1024);
    defer testing.allocator.free(text);
    const stream = try protocol.scriptStreamBegin(agent);
    var at: usize = 0;
    while (at < text.len) {
        const n = @min(4096, text.len - at);
        try protocol.scriptStreamPush(stream, text[at .. at + n]);
        at += n;
        try testing.expectEqual(protocol.ScriptStreamState.parsing, protocol.scriptStreamState(stream));
    }
    protocol.scriptStreamEnd(stream);
    try testing.expectEqual(protocol.ScriptStreamState.ended, settled(stream));
    try testing.expect(try protocol.scriptStreamFinish(agent, stream, text));
    protocol.scriptStreamRelease(agent, stream);
    try testing.expect(reaped(agent));
}

test "orb1 scriptStream: an error at the end is found at the end; an early error and markup as soon as they are read" {
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    {
        // Unclosed: a Script until its end says otherwise.
        const text = "var a = (1, 2";
        const stream = try protocol.scriptStreamBegin(agent);
        try protocol.scriptStreamPush(stream, text);
        protocol.scriptStreamEnd(stream);
        try testing.expectEqual(protocol.ScriptStreamState.ended, settled(stream));
        try testing.expect(!try protocol.scriptStreamFinish(agent, stream, text));
        protocol.scriptStreamRelease(agent, stream);
    }
    const early = [_][]const u8{
        "let a; let a; var more = 1;",
        "<!DOCTYPE html><html><body>secret</body></html>",
        "{\"a\": 1, \"b\": [1, 2, 3]}",
    };
    for (early) |text| {
        const stream = try protocol.scriptStreamBegin(agent);
        try protocol.scriptStreamPush(stream, text);
        try testing.expectEqual(protocol.ScriptStreamState.rejected, settled(stream));
        protocol.scriptStreamRelease(agent, stream);
    }
    {
        // The empty text is a Script.
        const stream = try protocol.scriptStreamBegin(agent);
        protocol.scriptStreamEnd(stream);
        try testing.expectEqual(protocol.ScriptStreamState.ended, settled(stream));
        try testing.expect(try protocol.scriptStreamFinish(agent, stream, ""));
        protocol.scriptStreamRelease(agent, stream);
    }
    try testing.expect(reaped(agent));
}

test "orb1 scriptStream: at most four parses run in the process - a fifth is Busy until one is released" {
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    var streams: [4]*protocol.ScriptStream = undefined;
    for (&streams) |*s| s.* = try protocol.scriptStreamBegin(agent);
    try testing.expectEqual(@as(usize, 4), script_stream.slotsInUse());
    try testing.expectError(error.Busy, protocol.scriptStreamBegin(agent));
    // One ends: its slot frees with its release.
    protocol.scriptStreamEnd(streams[0]);
    try testing.expectEqual(protocol.ScriptStreamState.ended, settled(streams[0]));
    protocol.scriptStreamRelease(agent, streams[0]);
    const fifth = try protocol.scriptStreamBegin(agent);
    protocol.scriptStreamRelease(agent, fifth);
    for (streams[1..]) |s| protocol.scriptStreamRelease(agent, s);
    try testing.expect(reaped(agent));
}

test "orb1 scriptStream: a stream released mid-parse leaves no thread - the agent's turn reaps it once its parse stops" {
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    const stream = try protocol.scriptStreamBegin(agent);
    // The parser waits inside V8 for more.
    try protocol.scriptStreamPush(stream, "function f() { var a = 1;");
    try testing.expectEqual(protocol.ScriptStreamState.parsing, protocol.scriptStreamState(stream));
    protocol.scriptStreamRelease(agent, stream);
    // Released while it ran: the agent keeps it until its parse stops.
    try testing.expect(reaped(agent));
    try testing.expectEqual(@as(usize, 0), script_stream.liveStreams(agent));
}

test "orb1 scriptStream: the agent's end ends a parse still running within a bounded wait; its owner's release after frees the shell" {
    {
        const agent = try newAgent();
        defer protocol.destroyAgent(agent);
        const owned = try protocol.scriptStreamBegin(agent);
        try protocol.scriptStreamPush(owned, "function f() { var a = 1;");
        const orphan = try protocol.scriptStreamBegin(agent);
        try protocol.scriptStreamPush(orphan, "class C { m() {");
        protocol.scriptStreamRelease(agent, orphan);
        // What the agent's end does first (endAgent): every parse ends.
        const report = script_stream.endAllOf(agent);
        try testing.expectEqual(@as(usize, 2), report.streams);
        try testing.expect(report.slices <= script_stream.end_slices_max);
        try testing.expect(report.low_memory_notifications <= report.slices);
        try testing.expectEqual(@as(usize, 0), script_stream.slotsInUse());
        // The owner's stream is a shell now: rejected, and freed by its
        // release.
        try testing.expectEqual(protocol.ScriptStreamState.rejected, protocol.scriptStreamState(owned));
        protocol.scriptStreamRelease(agent, owned);
        try testing.expectEqual(@as(usize, 0), script_stream.liveStreams(agent));
    }
    {
        // And through the agent's own end, a parse still running.
        const agent = try newAgent();
        const orphan = try protocol.scriptStreamBegin(agent);
        try protocol.scriptStreamPush(orphan, "var a = [1, 2,");
        protocol.scriptStreamRelease(agent, orphan);
        protocol.destroyAgent(agent);
        try testing.expectEqual(@as(usize, 0), script_stream.slotsInUse());
    }
}
