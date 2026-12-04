//! A worker's terminate listener (html.WorkerLink, lane cdpworker1 F3c2a,
//! GH #87). "Terminate a worker" calls it at once, on the terminating thread:
//! the worker's DevTools relay lets go of what the worker's thread waits in
//! for its sessions. Blink signals terminate_sync_load_event_ the same way
//! (ThreadedMessagingProxyBase::TerminateGlobalScope). The relay clears it at
//! its end and may then be freed, so a clear must return only once no call of
//! the old listener is running.
//!
//! Here, not in src/html/worker_link.zig: terminate() names the engine's
//! abort (engine.abortRunningScript), and the src-html test executable links
//! no engine. No agent exists here, so nothing is aborted. tests/html is one
//! executable: nothing here assumes it runs first.

const std = @import("std");
const runtime = @import("runtime");
const html = @import("html");
const WorkerLink = html.WorkerLink;
const TaskSink = runtime.TaskSink;

test "terminate calls the worker's terminate listener on every call, after the closing flag is set, and not once it is cleared" {
    const Heard = struct {
        link: *WorkerLink,
        calls: usize = 0,
        closing_seen: bool = true,

        fn call(context: *anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(context));
            self.calls += 1;
            if (self.link.getState() != .closing) self.closing_seen = false;
        }
    };
    const owner = try TaskSink.create(std.testing.allocator);
    defer owner.release();
    const link = try WorkerLink.create(std.testing.allocator, owner);
    defer link.release();
    var heard: Heard = .{ .link = link };
    link.setTerminateListener(.{ .context = &heard, .call = Heard.call });
    try std.testing.expect(link.terminate());
    try std.testing.expect(!link.terminate());
    try std.testing.expectEqual(@as(usize, 2), heard.calls);
    try std.testing.expect(heard.closing_seen);
    link.setTerminateListener(null);
    _ = link.terminate();
    try std.testing.expectEqual(@as(usize, 2), heard.calls);
}

test "a terminate listener cleared while other threads terminate the worker is never running once the clear returns - its context may go (TSan)" {
    // The relay clears its listener at the worker's end, then may be freed,
    // while the worker's owner, the Browser's end or DevTools' closeTarget
    // calls terminate on other threads. Each round: a heap context, three
    // threads terminating in a loop, the clear, then the context freed and
    // `gone` set - a call still running after the clear would read freed
    // memory (TSan, the testing allocator) or see `gone`.
    const Context = struct {
        gone: *std.atomic.Value(bool),
        calls: std.atomic.Value(u32) = .init(0),

        fn call(context: *anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(context));
            _ = self.calls.fetchAdd(1, .monotonic);
            // Widen the window a call could still be running in.
            var spin: u32 = 0;
            while (spin < 200) : (spin += 1) std.atomic.spinLoopHint();
            if (self.gone.load(.acquire)) @panic("terminate listener called after it was cleared");
            _ = self.calls.fetchAdd(1, .monotonic);
        }
    };
    const Terminator = struct {
        fn run(link: *WorkerLink, stop: *std.atomic.Value(bool)) void {
            while (!stop.load(.acquire)) _ = link.terminate();
        }
    };
    const owner = try TaskSink.create(std.testing.allocator);
    defer owner.release();
    for (0..50) |_| {
        const link = try WorkerLink.create(std.testing.allocator, owner);
        defer link.release();
        var gone: std.atomic.Value(bool) = .init(false);
        var stop: std.atomic.Value(bool) = .init(false);
        const context = try std.testing.allocator.create(Context);
        context.* = .{ .gone = &gone };
        link.setTerminateListener(.{ .context = context, .call = Context.call });
        var threads: [3]std.Thread = undefined;
        for (&threads) |*t| t.* = try std.Thread.spawn(.{}, Terminator.run, .{ link, &stop });
        // Let some calls start.
        while (context.calls.load(.acquire) < 4) std.atomic.spinLoopHint();
        link.setTerminateListener(null);
        gone.store(true, .release);
        std.testing.allocator.destroy(context);
        stop.store(true, .release);
        for (threads) |t| t.join();
    }
}
