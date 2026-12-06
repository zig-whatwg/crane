//! The task sources a task can name (lane loop1): the specs' own list, and a
//! task that cannot be queued without naming one.
//!
//! HTML 8.1.7.1: every task "is defined as coming from a specific task
//! source". Lane tasksrc1's enum mixed HTML's list with names no spec has
//! (history traversal, broadcast channel, a catch-all "generic"), lacked the
//! rendering source, and gave every task a default, so about 120 production
//! sites - real input among them - silently queued as "generic". The list
//! below is each spec's term, in the spec's words; `user_input` is the
//! approved golden-rule-2 deviation queue (src/streams/internal/
//! event_loop.zig cites its evidence) and `internal` the tasks no spec queues.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");

const Task = runtime.EventLoopTask;
const TaskSource = Task.Source;

const expected = [_][]const u8{
    // HTML 8.1.7.4 "Generic task sources".
    "dom_manipulation", // the DOM manipulation task source
    "user_interaction", // the user interaction task source
    "networking", // the networking task source
    "navigation_and_traversal", // the navigation and traversal task source
    "rendering", // the rendering task source
    // HTML's other task sources.
    "timer", // the timer task source (8.6)
    "posted_message", // the posted message task source (9.3.3)
    "port_message_queue", // each MessagePort's port message queue (9.4.4)
    "media_element_event", // the media element event task source (4.8.11.1)
    "microtask", // the microtask task source (8.1.7.2)
    "embed", // the embed task source (4.8.6)
    "bitmap", // the bitmap task source (8.10)
    "canvas_blob_serialization", // the canvas blob serialization task source (4.12.5)
    "remote_event", // the remote event task source (9.2)
    "speculation_rules", // the speculation rules task source (7.6)
    "javascript_engine", // the JavaScript engine task source (8.1.6.1)
    // Other specifications' task sources.
    "websocket", // WebSockets: the WebSocket task source
    "database_access", // IndexedDB: the database access task source
    "performance_timeline", // Performance Timeline: the performance timeline task source
    "storage", // Storage: the storage task source
    "deferred_fetch", // Fetch: the deferred fetch task source
    "file_reading", // File API: the file reading task source
    "font_loading", // CSS Font Loading: the font loading task source
    "geolocation", // Geolocation: the geolocation task source
    "clipboard", // Clipboard API and events: the clipboard task source (7.3)
    "idle_task", // requestIdleCallback: the idle-task task source
    "intersection_observer", // IntersectionObserver: the IntersectionObserver task source
    "permissions", // Permissions: the permissions task source
    "web_locks", // Web Locks: the web locks tasks source
    "crypto", // WebCrypto: the crypto task source
    "client_message_queue", // Service Workers: a client's client message queue
    "handle_fetch", // Service Workers: the handle fetch task source
    // The user interaction task source's input events from outside the page,
    // queued apart (golden rule 2, approved 2026-11-27).
    "user_input",
    // Tasks no specification queues (host commands, the engine's own work).
    "internal",
};

test "the task sources are the specs' own, and nothing else" {
    const tags = comptime std.meta.tags(TaskSource);
    var names: [tags.len][]const u8 = undefined;
    inline for (tags, 0..) |tag, i| names[i] = @tagName(tag);
    // Joined, so a missing, extra or misnamed source shows in the diff.
    const want = try std.mem.join(testing.allocator, " ", &expected);
    defer testing.allocator.free(want);
    const have = try std.mem.join(testing.allocator, " ", &names);
    defer testing.allocator.free(have);
    try testing.expectEqualStrings(want, have);
}

fn hasDefault(comptime T: type, comptime field: []const u8) bool {
    const info = @typeInfo(T).@"struct";
    inline for (info.field_names, info.field_attrs) |name, attrs| {
        if (comptime std.mem.eql(u8, name, field)) return attrs.default_value_ptr != null;
    }
    @compileError("no field " ++ field);
}

test "a task and a cross-thread task must name their source: neither has a default" {
    try testing.expect(!hasDefault(Task, "source"));
    try testing.expect(!hasDefault(runtime.CrossThreadTask, "source"));
}
