//! FileAPI reads a file-backed Blob a chunk at a time, each chunk in a task
//! of its own on the file reading task source (lane blobsrc2, finding 3b;
//! ruling blobsrc2-8): "get stream" step 3 reads "while not all bytes of blob
//! have been read", queuing a global task per chunk, and the FileReader's
//! read operation (step 10) and text()/bytes()/arrayBuffer()'s "read all
//! bytes" read that stream. Before, a file was read whole in one task, so
//! the loop ran nothing else for the length of the file.
//!
//! Observed through the task source's order: a read of an in-memory Blob,
//! asked for AFTER a read of a 2.5 MiB file (three 1 MiB chunks), finishes
//! FIRST - its one task runs between the file's chunk tasks. Read in one
//! task, the file finished first.
//!
//! Also: what a chunked read gives is the whole file; an abort() from the
//! first chunk's loadstart stops it; a page that goes away mid-read leaves
//! nothing behind (the harness's Browser is made with std.testing.allocator,
//! and the test runner fails a test that leaves an engine handle alive).

const std = @import("std");
const testing = std.testing;
const harness = @import("cdpd1_harness.zig");
const Harness = harness.Harness;
const setUp = harness.setUp;

const data_page = "data:text/html,<body><input type=file id=f></body>";

fn evaluate(h: *Harness, expression: []const u8) ![]const u8 {
    var params: std.ArrayList(u8) = .empty;
    try params.appendSlice(h.arena(), "{\"expression\":");
    try params.appendSlice(h.arena(), try std.json.Stringify.valueAlloc(h.arena(), expression, .{}));
    try params.appendSlice(h.arena(), ",\"awaitPromise\":true,\"returnByValue\":true}");
    const got = try h.call("Runtime.evaluate", params.items);
    if (got.object.get("exceptionDetails")) |ex| {
        std.log.err("JS exception: {f}", .{std.json.fmt(ex, .{})});
        return error.JSException;
    }
    const result = got.object.get("result").?.object;
    if (result.get("value")) |v| {
        if (v == .string) return v.string;
    }
    return error.UnexpectedResult;
}

fn setFile(h: *Harness, path: []const u8) !void {
    const node = (try h.call("DOM.querySelector", "{\"nodeId\":1,\"selector\":\"#f\"}")).object.get("nodeId").?.integer;
    const files = try std.json.Stringify.valueAlloc(h.arena(), [_][]const u8{path}, .{});
    _ = try h.call("DOM.setFileInputFiles", try std.fmt.allocPrint(h.arena(), "{{\"nodeId\":{d},\"files\":{s}}}", .{ node, files }));
}

/// A 2.5 MiB file (three 1 MiB chunks), byte i being 'a' + i % 26.
const big_len: usize = (5 << 20) / 2;

fn writeBig(h: *Harness, tmp: *testing.TmpDir) ![]const u8 {
    const data = try h.arena().alloc(u8, big_len);
    for (data, 0..) |*byte, i| byte.* = @intCast('a' + i % 26);
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "big.txt", .data = data });
    var buffer: [std.fs.max_path_bytes]u8 = undefined;
    const len = try tmp.dir.realPathFile(testing.io, "big.txt", &buffer);
    return h.arena().dupe(u8, buffer[0..len]);
}

test "text(), bytes() and arrayBuffer() of a file read it a chunk per task: a read asked for after it, of an in-memory Blob, settles first" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try setUp(&h, data_page, null);
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try setFile(&h, try writeBig(&h, &tmp));

    const expected = try std.fmt.allocPrint(h.arena(), "memory,file:{d}:abc:{c}", .{ big_len, @as(u8, @intCast('a' + (big_len - 1) % 26)) });
    for ([_][]const u8{ "text", "bytes", "arrayBuffer" }) |method| {
        const script = try std.fmt.allocPrint(h.arena(),
            \\(async () => {{
            \\  const file = document.getElementById('f').files[0];
            \\  const log = [];
            \\  const asText = (v) => typeof v === 'string' ? v : new TextDecoder().decode(v);
            \\  const fileRead = file.{s}().then(v => {{ const t = asText(v); log.push('file:' + t.length + ':' + t.slice(0, 3) + ':' + t[t.length - 1]); }});
            \\  const memoryRead = new Blob(['m']).{s}().then(() => log.push('memory'));
            \\  await Promise.all([fileRead, memoryRead]);
            \\  return log.join(',');
            \\}})()
        , .{ method, method });
        try testing.expectEqualStrings(expected, try evaluate(&h, script));
    }
}

test "FileReader reads a file a chunk per task: loadstart, progress, load and loadend, the whole file - and an in-memory read asked for after it loads first" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try setUp(&h, data_page, null);
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try setFile(&h, try writeBig(&h, &tmp));

    const expected = try std.fmt.allocPrint(h.arena(), "memory-load|file:loadstart,progress,load,loadend:{d}", .{big_len});
    try testing.expectEqualStrings(expected, try evaluate(&h,
        \\new Promise((resolve) => {
        \\  const order = [];
        \\  const file = new FileReader();
        \\  // One entry for a run of progress events: how many there are
        \\  // depends on the clock (step 10.4.3's ~50 ms).
        \\  const events = [];
        \\  for (const t of ['loadstart', 'progress', 'load', 'loadend']) file.addEventListener(t, () => { if (events[events.length - 1] !== t) events.push(t); });
        \\  file.addEventListener('loadend', () => {
        \\    order.push('file:' + events.join(',') + ':' + file.result.byteLength);
        \\    setTimeout(() => resolve(order.join('|')), 0);
        \\  });
        \\  file.readAsArrayBuffer(document.getElementById('f').files[0]);
        \\  const memory = new FileReader();
        \\  memory.onload = () => order.push('memory-load');
        \\  memory.readAsArrayBuffer(new Blob(['m']));
        \\})
    ));
}

test "abort() from a chunked read's loadstart ends it: abort and loadend, never load" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try setUp(&h, data_page, null);
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try setFile(&h, try writeBig(&h, &tmp));

    try testing.expectEqualStrings("loadstart,abort,loadend:2:null", try evaluate(&h,
        \\new Promise((resolve) => {
        \\  const r = new FileReader();
        \\  const events = [];
        \\  for (const t of ['loadstart', 'progress', 'load', 'abort', 'loadend', 'error']) r.addEventListener(t, () => events.push(t));
        \\  r.onloadstart = () => r.abort();
        \\  r.readAsArrayBuffer(document.getElementById('f').files[0]);
        \\  // Long enough for the rest of the file's chunks, had they gone on.
        \\  const after = new FileReader();
        \\  after.onload = () => setTimeout(() => resolve(events.join(',') + ':' + r.readyState + ':' + r.result), 0);
        \\  r.addEventListener('loadend', () => after.readAsArrayBuffer(document.getElementById('f').files[0]));
        \\})
    ));
}

test "a page that goes away in the middle of chunked reads leaves nothing behind" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try setUp(&h, data_page, null);
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try setFile(&h, try writeBig(&h, &tmp));

    _ = try evaluate(&h,
        \\(() => {
        \\  const file = document.getElementById('f').files[0];
        \\  file.text();
        \\  file.arrayBuffer();
        \\  new FileReader().readAsText(file);
        \\  new Response(file).arrayBuffer();
        \\  return 'started';
        \\})()
    );
    // Gone before the reads' chunk tasks have run: those tasks are dropped
    // with the document, and each read lets go of what it holds.
    _ = try h.call("Page.navigate", "{\"url\":\"data:text/html,<p>next</p>\"}");
    try testing.expectEqualStrings("next", try evaluate(&h, "new Promise(r => setTimeout(() => r(document.body.textContent), 0))"));
}
