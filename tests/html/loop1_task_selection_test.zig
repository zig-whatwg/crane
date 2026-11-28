//! HTML 8.1.7.3 step 2.1, "a task queue ... chosen in an implementation-defined
//! manner", as the browsers choose it for a page's task sources (lane loop1;
//! golden rule 2, unanimous): one priority, and the OLDEST runnable task of
//! all the page's task queues runs first - FIFO within each source, as HTML
//! requires, and FIFO across them.
//!
//! - Chromium: TaskQueueSelector::SelectWorkQueueToService takes the highest
//!   pending priority and, within it, the oldest TaskOrder of every queue
//!   (base/task/sequence_manager/task_queue_selector.cc:172-215,
//!   task_queue_selector.h:150-157 SetOperationOldest); every HTML task type -
//!   kUserInteraction, kDOMManipulation, kNetworking, kPostedMessage, the
//!   timers - is kNormalPriority (third_party/blink/renderer/platform/
//!   scheduler/main_thread/frame_scheduler_impl.cc CreateQueueTraitsForTaskType
//!   :497-650, ComputePriority :1128-1226). Chromium 461c62b66d7c.
//! - Gecko: TaskController's PriorityCompare orders by priority, then sequence
//!   number (xpcom/threads/TaskController.h:171-179); DOM runnables dispatch at
//!   EventQueuePriority::Normal. firefox ac1fc4756876.
//! - WebKit: EventLoop::queueTask appends every TaskSource to one vector, run
//!   in order (Source/WebCore/dom/EventLoop.cpp:200-207, :323-367). WebKit
//!   0e47ccdf2cfd.
//!
//! Lane tasksrc1 had given the user interaction source a priority with a
//! "starvation cap of 5" no browser has (Chromium's only such constant,
//! kMaxDelayedStarvationTasks = 3, orders delayed against immediate tasks of
//! ONE priority). These tests pin the browsers' order on the window event
//! loop, its cross-thread posts and the worker event loop.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const browser_mod = @import("browser");
const html = @import("html");

const Task = runtime.EventLoopTask;
const TaskSource = runtime.EventLoopTask.Source;
const WorkerLink = html.WorkerLink;
const WorkerEventLoop = html.WorkerEventLoop;

const Trace = struct {
    allocator: std.mem.Allocator,
    order: std.ArrayListUnmanaged(u8) = .empty,
    dropped: std.ArrayListUnmanaged(u8) = .empty,

    fn deinit(self: *Trace) void {
        self.order.deinit(self.allocator);
        self.dropped.deinit(self.allocator);
    }
};

const Entry = struct {
    trace: *Trace,
    tag: u8,

    fn run(ctx: ?*anyopaque) void {
        const self: *Entry = @ptrCast(@alignCast(ctx.?));
        self.trace.order.append(self.trace.allocator, self.tag) catch {};
    }

    fn drop(ctx: ?*anyopaque) void {
        const self: *Entry = @ptrCast(@alignCast(ctx.?));
        self.trace.dropped.append(self.trace.allocator, self.tag) catch {};
    }

    fn task(self: *Entry, source: TaskSource) Task {
        return .{ .callback = &run, .context = self, .drop = &drop, .source = source };
    }

    fn posted(self: *Entry, source: TaskSource) runtime.CrossThreadTask {
        return .{ .run = &run, .drop = &drop, .data = self, .source = source };
    }
};

test "window event loop: tasks of different page task sources run oldest first, the user interaction source included" {
    // The trace outlives the Browser, whose end drops what is still queued.
    var trace: Trace = .{ .allocator = testing.allocator };
    defer trace.deinit();
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const loop = browser.event_loop orelse return error.NoEventLoop;
    const queue = loop.eventLoop();

    var t1: Entry = .{ .trace = &trace, .tag = 'T' };
    var n1: Entry = .{ .trace = &trace, .tag = 'N' };
    var ua: Entry = .{ .trace = &trace, .tag = 'U' };
    var t2: Entry = .{ .trace = &trace, .tag = 't' };
    var d1: Entry = .{ .trace = &trace, .tag = 'D' };
    var ub: Entry = .{ .trace = &trace, .tag = 'u' };
    var p1: Entry = .{ .trace = &trace, .tag = 'P' };

    queue.queueTask(t1.task(.timer));
    queue.queueTask(n1.task(.networking));
    queue.queueTask(ua.task(.user_interaction));
    queue.queueTask(t2.task(.timer));
    queue.queueTask(d1.task(.dom_manipulation));
    queue.queueTask(ub.task(.user_interaction));
    queue.queueTask(p1.task(.posted_message));

    _ = loop.runOnceBlocking(0);

    try testing.expectEqualStrings("TNUtDuP", trace.order.items);
    try testing.expectEqualStrings("", trace.dropped.items);
}

test "window event loop: a run of user interaction tasks never passes an older task of another source" {
    // The trace outlives the Browser, whose end drops what is still queued.
    var trace: Trace = .{ .allocator = testing.allocator };
    defer trace.deinit();
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const loop = browser.event_loop orelse return error.NoEventLoop;
    const queue = loop.eventLoop();

    var a: Entry = .{ .trace = &trace, .tag = 'A' };
    var b: Entry = .{ .trace = &trace, .tag = 'B' };
    var ui: [8]Entry = undefined;
    for (&ui, 0..) |*e, i| e.* = .{ .trace = &trace, .tag = @intCast('1' + i) };

    queue.queueTask(a.task(.timer));
    for (ui[0..4]) |*e| queue.queueTask(e.task(.user_interaction));
    queue.queueTask(b.task(.networking));
    for (ui[4..]) |*e| queue.queueTask(e.task(.user_interaction));

    _ = loop.runOnceBlocking(0);

    try testing.expectEqualStrings("A1234B5678", trace.order.items);
}

test "window event loop: what other threads post runs in the order posted, whatever its source" {
    // The trace outlives the Browser, whose end drops what is still queued.
    var trace: Trace = .{ .allocator = testing.allocator };
    defer trace.deinit();
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const loop = browser.event_loop orelse return error.NoEventLoop;
    const sink = loop.taskSink();

    var m1: Entry = .{ .trace = &trace, .tag = 'M' };
    var b1: Entry = .{ .trace = &trace, .tag = 'B' };
    var ua: Entry = .{ .trace = &trace, .tag = 'U' };
    var m2: Entry = .{ .trace = &trace, .tag = 'm' };

    try testing.expect(sink.post(m1.posted(.posted_message)));
    try testing.expect(sink.post(b1.posted(.dom_manipulation)));
    try testing.expect(sink.post(ua.posted(.user_interaction)));
    try testing.expect(sink.post(m2.posted(.posted_message)));

    _ = loop.runOnceBlocking(0);

    try testing.expectEqualStrings("MBUm", trace.order.items);
}

test "window event loop: discardDocumentTasks drops a document's tasks of every source, and only those" {
    // The trace outlives the Browser, whose end drops what is still queued.
    var trace: Trace = .{ .allocator = testing.allocator };
    defer trace.deinit();
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const loop = browser.event_loop orelse return error.NoEventLoop;
    const queue = loop.eventLoop();

    var fake_doc: u8 = 0;
    const doc_ptr: *anyopaque = @ptrCast(&fake_doc);
    const doc_gen: u64 = 42;

    var u_doc: Entry = .{ .trace = &trace, .tag = 'U' };
    var t_doc: Entry = .{ .trace = &trace, .tag = 'T' };
    var n_doc: Entry = .{ .trace = &trace, .tag = 'N' };
    var keep: Entry = .{ .trace = &trace, .tag = 'k' };

    var with_doc = u_doc.task(.user_interaction);
    with_doc.document = doc_ptr;
    with_doc.document_generation = doc_gen;
    queue.queueTask(with_doc);
    with_doc = t_doc.task(.timer);
    with_doc.document = doc_ptr;
    with_doc.document_generation = doc_gen;
    queue.queueTask(with_doc);
    queue.queueTask(keep.task(.dom_manipulation));
    with_doc = n_doc.task(.networking);
    with_doc.document = doc_ptr;
    with_doc.document_generation = doc_gen;
    queue.queueTask(with_doc);

    loop.discardDocumentTasks(doc_ptr, doc_gen);
    try testing.expectEqualStrings("UTN", trace.dropped.items);

    _ = loop.runOnceBlocking(0);
    try testing.expectEqualStrings("k", trace.order.items);
}

test "worker event loop: queued tasks of every source run oldest first, then what was posted, and close drops the rest" {
    // The trace outlives the loop, whose end drops what is still queued.
    var trace: Trace = .{ .allocator = testing.allocator };
    defer trace.deinit();
    const owner_sink = try runtime.TaskSink.create(testing.allocator);
    defer owner_sink.release();
    const link = try WorkerLink.create(testing.allocator, owner_sink);
    defer link.release();
    var loop = try WorkerEventLoop.init(testing.allocator, link);
    defer loop.deinit();
    const queue = loop.eventLoop();

    var n1: Entry = .{ .trace = &trace, .tag = 'N' };
    var p1: Entry = .{ .trace = &trace, .tag = 'P' };
    var n2: Entry = .{ .trace = &trace, .tag = 'n' };
    var ui: [3]Entry = undefined;
    for (&ui, 0..) |*e, i| e.* = .{ .trace = &trace, .tag = @intCast('1' + i) };

    queue.queueTask(n1.task(.networking));
    try testing.expect(link.worker_sink.post(p1.posted(.posted_message)));
    queue.queueTask(ui[0].task(.user_interaction));
    queue.queueTask(n2.task(.networking));
    queue.queueTask(ui[1].task(.user_interaction));
    queue.queueTask(ui[2].task(.timer));

    // A 0 ms timer, so the turn's last step does not block in waitForWork.
    _ = loop.timers.setTimeout(0, &struct {
        fn noop(_: ?*anyopaque) void {}
    }.noop, null);

    // The turn takes what was posted (step 1) behind what was queued before
    // it, then runs them all, oldest first.
    try testing.expect(loop.turn());
    try testing.expectEqualStrings("N1n23P", trace.order.items);
    try testing.expectEqualStrings("", trace.dropped.items);

    var x: Entry = .{ .trace = &trace, .tag = 'x' };
    var y: Entry = .{ .trace = &trace, .tag = 'y' };
    var z: Entry = .{ .trace = &trace, .tag = 'z' };
    queue.queueTask(x.task(.user_interaction));
    queue.queueTask(y.task(.websocket));
    queue.queueTask(z.task(.database_access));
    loop.dropTasks();
    try testing.expectEqualStrings("xyz", trace.dropped.items);
}
