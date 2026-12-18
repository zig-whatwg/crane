//! engine.scriptStream*: ECMAScript ParseText(sourceText, Script) on a text
//! that arrives in pieces - Fetch's opaque-response-safelist check, step 15,
//! over a body still arriving (whatwg/fetch#1755; GitHub #569, [rulings
//! orb1-17, orb1-18]). The whole-body parse never answers a body that never
//! ends: fetch/api/abort/general.any.js's no-cors response is an endless run
//! of dots (web-platform-tests/wpt#66863). V8's script streaming answers a
//! syntax error as soon as its parser reaches one.
//!
//! Each stream is V8's streaming task (v8_wrapper.cpp CraneScriptStream) run
//! on a platform thread of its own (platform.spawnThread), which blocks in
//! GetMoreData for the agent's next push - inside V8's parked region, so it
//! never holds up a collection. Blink runs the same task on a worker of its
//! thread pool for a script arriving over the network
//! (bindings/core/v8/script_streamer.cc).
//!
//! Bounds ([ruling orb1-18]):
//! - Threads: a stream holds one of the process's four slots
//!   (v8_wrapper.cpp kScriptStreamSlots) from its begin until its thread is
//!   joined; a fifth begin is Busy, and Fetch's check waits for a slot or
//!   parses the whole body at its end. Never one thread per response.
//! - Lifetime: the agent keeps every stream in its record (`Streams`).
//!   Released while its parse runs, a stream is ended at once and reaped on
//!   the agent's turn (`reap`, from runEngineTasks) once its parse stops.
//!   The agent's end (`endAll`, first in protocol_agents.endAgent) ends
//!   every parse and waits for it - a bounded wait of `end_slices_max`
//!   slices of `end_slice_ms`, with a full collection between slices,
//!   because a background V8 thread that asks the isolate's thread for a
//!   collection waits for it (heap/collection-barrier.cc
//!   AwaitCollectionBackground). A stream its owner still holds then is a
//!   shell - rejected, holding nothing of V8's - which the owner's release
//!   frees: Fetch's jobs end after the agent (html AgentHost.deinit).

const std = @import("std");
const engine = @import("engine");
const platform = @import("platform");
const ffi = @import("ffi.zig");
const protocol_agents = @import("protocol_agents.zig");

const log = std.log.scoped(.script_stream);

/// The parse thread's stack: V8's background parse takes its stack limit
/// from the thread's position (BackgroundCompileTask::Run, `stack_size`, 984
/// KB on 64-bit by default), so the thread's stack must be larger.
const thread_stack_size: usize = 4 * 1024 * 1024;

/// The agent's end waits at most this many slices for a parse to stop.
pub const end_slices_max: u32 = 200;
/// One slice of that wait, in milliseconds.
pub const end_slice_ms: u32 = 5;

/// One streaming parse: engine.ScriptStream.
pub const Stream = struct {
    /// V8's side; null once it was freed (a shell).
    native: ?*ffi.ScriptStream,
    thread: ?platform.Thread = null,
    allocator: std.mem.Allocator,
    /// The agent's list while V8's side lives; null for a shell.
    list: ?*Streams,
    /// Its owner released it while its parse ran: the agent frees it.
    released: bool = false,
    prev: ?*Stream = null,
    next: ?*Stream = null,

    fn of(stream: *engine.ScriptStream) *Stream {
        return @ptrCast(@alignCast(stream));
    }

    fn handle(self: *Stream) *engine.ScriptStream {
        return @ptrCast(self);
    }

    /// Its parse has stopped (or never started).
    fn stopped(self: *const Stream) bool {
        const native = self.native orelse return true;
        if (self.thread == null) return true;
        return ffi.v8_ScriptStream_WaitReturned(native, 0);
    }

    /// V8's side freed, its thread joined (the parse has stopped): the
    /// stream leaves its agent's list.
    fn freeNative(self: *Stream) void {
        if (self.thread) |thread| platform.joinThread(thread);
        self.thread = null;
        if (self.native) |native| ffi.v8_ScriptStream_Delete(native);
        self.native = null;
        if (self.list) |list| list.remove(self);
        self.list = null;
    }
};

fn runThread(context: ?*anyopaque) callconv(.c) void {
    const native: *ffi.ScriptStream = @ptrCast(context.?);
    ffi.v8_ScriptStream_Run(native);
}

/// An agent's streams (AgentRecord `script_streams`). Reached on the agent's
/// own thread only.
pub const Streams = struct {
    head: ?*Stream = null,
    count: usize = 0,

    fn add(self: *Streams, stream: *Stream) void {
        stream.prev = null;
        stream.next = self.head;
        if (self.head) |head| head.prev = stream;
        self.head = stream;
        self.count += 1;
    }

    fn remove(self: *Streams, stream: *Stream) void {
        if (stream.prev) |prev| prev.next = stream.next else self.head = stream.next;
        if (stream.next) |next| next.prev = stream.prev;
        stream.prev = null;
        stream.next = null;
        self.count -= 1;
    }

    /// The agent's turn: every released stream whose parse stopped is
    /// joined and freed. Never blocks.
    pub fn reap(self: *Streams) void {
        var at = self.head;
        while (at) |stream| {
            at = stream.next;
            if (!stream.released or !stream.stopped()) continue;
            stream.freeNative();
            stream.allocator.destroy(stream);
        }
    }

    /// The agent's end: every parse still running ends, and the agent waits
    /// for it - `end_slices_max` slices at most, each `end_slice_ms`, with a
    /// full collection after each slice that did not see every parse stop
    /// (a parse may wait for this thread to collect). Released streams are
    /// freed; one its owner holds becomes a shell its release frees.
    pub fn endAll(self: *Streams, isolate: *ffi.Isolate) EndReport {
        var report: EndReport = .{ .streams = self.count };
        var at = self.head;
        while (at) |stream| : (at = stream.next) {
            if (stream.native) |native| ffi.v8_ScriptStream_EndInput(native, true);
        }
        while (!self.allStopped(0)) {
            if (report.slices >= end_slices_max) {
                // Never seen: V8's parse of at most one chunk past its input's
                // end takes milliseconds. Join regardless - V8's side must
                // not outlive the isolate - and say so.
                log.err("{d} streaming parse(s) still running after {d} ms at the agent's end: joining", .{ self.count, end_slices_max * end_slice_ms });
                break;
            }
            report.slices += 1;
            if (self.allStopped(end_slice_ms)) break;
            ffi.v8_Isolate_RequestGarbageCollection(isolate);
            report.low_memory_notifications += 1;
        }
        while (self.head) |stream| {
            stream.freeNative();
            if (stream.released) stream.allocator.destroy(stream);
        }
        return report;
    }

    /// Whether every parse has stopped, waiting up to `ms` for the first one
    /// that has not.
    fn allStopped(self: *Streams, ms: u32) bool {
        var at = self.head;
        while (at) |stream| : (at = stream.next) {
            const native = stream.native orelse continue;
            if (stream.thread == null) continue;
            if (!ffi.v8_ScriptStream_WaitReturned(native, ms)) return false;
        }
        return true;
    }
};

/// What an agent's end waited (`endAll`): the streams it ended, the slices
/// it waited and the collections it made between them.
pub const EndReport = struct {
    streams: usize = 0,
    slices: u32 = 0,
    low_memory_notifications: u32 = 0,
};

/// engine.scriptStreamBegin.
pub fn scriptStreamBegin(agent: *engine.Agent) error{ NotSupported, Busy, OutOfMemory }!*engine.ScriptStream {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
    const record = protocol_agents.recordOf(isolate) orelse return error.NotSupported;
    const list = &record.script_streams;
    // The agent's turn may not have come since a released parse stopped.
    list.reap();
    const allocator = record.allocator;
    const stream = try allocator.create(Stream);
    errdefer allocator.destroy(stream);
    const entered = ffi.v8_Isolate_GetCurrent() != isolate;
    if (entered) ffi.v8_Isolate_Enter(isolate);
    defer if (entered) ffi.v8_Isolate_Exit(isolate);
    var status: c_int = 0;
    const native = ffi.v8_ScriptStream_New(isolate, &status) orelse return switch (status) {
        -1 => error.Busy,
        else => error.OutOfMemory,
    };
    const thread = platform.spawnThread(.{ .name = .from("crane-script-stream"), .stack_size = thread_stack_size, .qos = .user_initiated }, runThread, native) catch {
        ffi.v8_ScriptStream_Delete(native);
        // A thread the platform would not make now: the caller waits, as for
        // a slot.
        return error.Busy;
    };
    stream.* = .{ .native = native, .thread = thread, .allocator = allocator, .list = list };
    list.add(stream);
    return stream.handle();
}

/// engine.scriptStreamPush.
pub fn scriptStreamPush(handle: *engine.ScriptStream, utf8: []const u8) error{OutOfMemory}!void {
    const native = Stream.of(handle).native orelse return;
    if (ffi.v8_ScriptStream_Push(native, utf8.ptr, utf8.len) != 1) return error.OutOfMemory;
}

/// engine.scriptStreamEnd.
pub fn scriptStreamEnd(handle: *engine.ScriptStream) void {
    const native = Stream.of(handle).native orelse return;
    ffi.v8_ScriptStream_EndInput(native, false);
}

/// engine.scriptStreamState. A shell - its agent ended - is rejected.
pub fn scriptStreamState(handle: *engine.ScriptStream) engine.ScriptStreamState {
    const native = Stream.of(handle).native orelse return .rejected;
    return switch (ffi.v8_ScriptStream_State(native)) {
        0 => .parsing,
        2 => .ended,
        else => .rejected,
    };
}

/// engine.scriptStreamFinish.
pub fn scriptStreamFinish(agent: *engine.Agent, handle: *engine.ScriptStream, source_text: []const u8) error{OutOfMemory}!bool {
    const native = Stream.of(handle).native orelse return false;
    if (ffi.v8_ScriptStream_State(native) != 2) return false;
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
    const entered = ffi.v8_Isolate_GetCurrent() != isolate;
    if (entered) ffi.v8_Isolate_Enter(isolate);
    defer if (entered) ffi.v8_Isolate_Exit(isolate);
    if (source_text.len > std.math.maxInt(c_int)) return error.OutOfMemory;
    return switch (ffi.v8_ScriptStream_Finish(isolate, protocol_agents.patternMatcherOf(isolate), native, source_text.ptr, @intCast(source_text.len))) {
        1 => true,
        0, -3 => false,
        else => error.OutOfMemory,
    };
}

/// engine.scriptStreamRelease: freed now when its parse stopped; else ended
/// at once and left to the agent, which frees it once it stops.
pub fn scriptStreamRelease(agent: *engine.Agent, handle: *engine.ScriptStream) void {
    _ = agent;
    const stream = Stream.of(handle);
    if (stream.native == null) {
        // A shell: its agent's end freed V8's side.
        stream.allocator.destroy(stream);
        return;
    }
    if (stream.stopped()) {
        stream.freeNative();
        stream.allocator.destroy(stream);
        return;
    }
    ffi.v8_ScriptStream_EndInput(stream.native.?, true);
    stream.released = true;
}

/// How many streams `agent` keeps - its owners' and the released ones still
/// running (tests).
pub fn liveStreams(agent: *engine.Agent) usize {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
    const record = protocol_agents.recordOf(isolate) orelse return 0;
    return record.script_streams.count;
}

/// How many of the process's slots streaming parses hold (tests).
pub fn slotsInUse() usize {
    return @intCast(ffi.v8_ScriptStream_SlotsInUse());
}

/// What the agent's end does first, for a test to read its report: every
/// stream of `agent` ended (`Streams.endAll`).
pub fn endAllOf(agent: *engine.Agent) EndReport {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
    const record = protocol_agents.recordOf(isolate) orelse return .{};
    const entered = ffi.v8_Isolate_GetCurrent() != isolate;
    if (entered) ffi.v8_Isolate_Enter(isolate);
    defer if (entered) ffi.v8_Isolate_Exit(isolate);
    return record.script_streams.endAll(isolate);
}
