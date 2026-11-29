//! A form submitted with a file the host chose (lane blobsrc2, the user's
//! ruling blobsrc2-7): the submission always plans its navigation, and the
//! navigation's fetch reads the multipart body's file a chunk per task. A
//! file that cannot be read - deleted after selection - fails that fetch
//! with a network error, and the navigation commits Crane's error document
//! (an opaque origin), the request never sent: Chrome's behaviour (its
//! ERR_FILE_NOT_FOUND error page in lane blobsrc2's probe, chat.local
//! 2026-11-29 2:33 PM UTC; services/network/url_loader.cc
//! URLLoader::OpenFilesForUpload) and the spec's (a body that cannot be read
//! is a network error). Before, the submission did nothing at all.
//!
//! Also: a readable file is uploaded whole; a file changed since its
//! selection is uploaded as it now is - its new bytes, no error (the user's
//! ruling blobsrc2-9, the Chrome + Firefox majority for uploads); and a
//! navigation that a second one replaces while its body is being read sends
//! nothing and leaves nothing behind (the harness's Browser is made with
//! std.testing.allocator).

const std = @import("std");
const testing = std.testing;
const harness = @import("cdpd1_harness.zig");
const Harness = harness.Harness;
const LoopbackListener = @import("loopback_listener").LoopbackListener;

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

/// `/` the form; `/submit` what it was sent ("received <n> bytes file=<yes|no>
/// changed=<yes|no>": the original file's bytes, a changed file's), counted;
/// `/other` another page.
const Server = struct {
    allocator: std.mem.Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    submits: std.atomic.Value(u32) = .init(0),

    fn start(allocator: std.mem.Allocator) !*Server {
        const self = try allocator.create(Server);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
        return self;
    }

    fn stop(self: *Server) void {
        self.listener.stop();
        if (self.thread) |t| t.join();
        self.listener.close();
        self.allocator.destroy(self);
    }

    fn url(self: *const Server, buffer: []u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
    }

    fn serve(self: *Server) void {
        while (self.listener.accept()) |stream| {
            defer stream.close(testing.io);
            self.answer(stream) catch {};
        }
    }

    fn contentLength(head: []const u8) usize {
        var lines = std.mem.splitSequence(u8, head, "\r\n");
        _ = lines.next();
        while (lines.next()) |line| {
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            if (std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " "), "content-length"))
                return std.fmt.parseInt(usize, std.mem.trim(u8, line[colon + 1 ..], " "), 10) catch 0;
        }
        return 0;
    }

    fn answer(self: *Server, stream: std.Io.net.Stream) !void {
        var input: [64 * 1024]u8 = undefined;
        var reader = stream.reader(testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        const buffered = reader.interface.buffered();
        const head_end = std.mem.indexOf(u8, buffered, "\r\n\r\n").? + 4;
        const head = try self.allocator.dupe(u8, buffered[0..head_end]);
        defer self.allocator.free(head);
        reader.interface.toss(head_end);
        var parts = std.mem.tokenizeScalar(u8, head[0 .. std.mem.indexOf(u8, head, "\r\n") orelse return], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;
        const want = contentLength(head);
        var got: usize = 0;
        var saw_file = false;
        var saw_changed = false;
        while (got < want) {
            if (reader.interface.buffered().len == 0) reader.interface.fillMore() catch break;
            const chunk = reader.interface.buffered();
            const take = @min(chunk.len, want - got);
            if (std.mem.indexOf(u8, chunk[0..take], "file-bytes") != null) saw_file = true;
            if (std.mem.indexOf(u8, chunk[0..take], "CHANGED") != null) saw_changed = true;
            got += take;
            reader.interface.toss(take);
        }
        var body_buffer: [128]u8 = undefined;
        const body: []const u8 = if (std.mem.eql(u8, target, "/"))
            "<!doctype html><form id=form method=post enctype=multipart/form-data action=/submit><input name=t value=v><input type=file name=f id=f></form>"
        else if (std.mem.eql(u8, target, "/submit")) blk: {
            _ = self.submits.fetchAdd(1, .acq_rel);
            break :blk try std.fmt.bufPrint(&body_buffer, "received {d} bytes file={s} changed={s}", .{ got, if (saw_file) "yes" else "no", if (saw_changed) "yes" else "no" });
        } else if (std.mem.eql(u8, target, "/other"))
            "<!doctype html><p>other</p>"
        else
            "not found";
        var output: [1024]u8 = undefined;
        var writer = stream.writer(testing.io, &output);
        try writer.interface.print("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{body.len});
        try writer.interface.writeAll(body);
        try writer.interface.flush();
    }
};

/// Load the form page and choose `path` as its file.
fn loadForm(h: *Harness, server: *Server, path: []const u8) !void {
    var url_buf: [96]u8 = undefined;
    try h.load(try server.url(&url_buf, "/"));
    _ = try h.call("DOM.enable", "{}");
    // Each document's nodes have ids of their own: the root's is not 1 after
    // the first.
    const root = (try h.call("DOM.getDocument", "{\"depth\":-1}")).object.get("root").?.object.get("nodeId").?.integer;
    const node = (try h.call("DOM.querySelector", try std.fmt.allocPrint(h.arena(), "{{\"nodeId\":{d},\"selector\":\"#f\"}}", .{root}))).object.get("nodeId").?.integer;
    const files = try std.json.Stringify.valueAlloc(h.arena(), [_][]const u8{path}, .{});
    _ = try h.call("DOM.setFileInputFiles", try std.fmt.allocPrint(h.arena(), "{{\"nodeId\":{d},\"files\":{s}}}", .{ node, files }));
}

/// Submit the form, wait for the navigation to commit, and say where the
/// page is: its path, its origin and its text.
fn submitAndLook(h: *Harness, then: []const u8) ![]const u8 {
    const from = h.seen.items.len;
    _ = try evaluate(h, try std.fmt.allocPrint(h.arena(), "(() => {{ document.getElementById('form').submit(); {s} return 'submitted'; }})()", .{then}));
    _ = try h.waitEvent("Page.frameNavigated", from);
    try h.settle();
    return evaluate(h, "[location.pathname, self.origin === 'null' ? 'opaque' : 'tuple', document.body ? document.body.textContent : ''].join('|')");
}

fn pathOf(h: *Harness, tmp: *testing.TmpDir, name: []const u8) ![]const u8 {
    var buffer: [std.fs.max_path_bytes]u8 = undefined;
    const len = try tmp.dir.realPathFile(testing.io, name, &buffer);
    return h.arena().dupe(u8, buffer[0..len]);
}

test "a form submitted with a readable file uploads it, a changed one its new bytes; with a file deleted since it was chosen, its navigation commits the error document and sends nothing" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    const server = try Server.start(testing.allocator);
    defer server.stop();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "a.txt", .data = "file-bytes" });
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "gone.txt", .data = "file-bytes" });
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "changed.txt", .data = "file-bytes" });

    // Readable: the body carries the file.
    try loadForm(&h, server, try pathOf(&h, &tmp, "a.txt"));
    const sent = try submitAndLook(&h, "");
    try testing.expect(std.mem.startsWith(u8, sent, "/submit|tuple|received "));
    try testing.expect(std.mem.endsWith(u8, sent, " file=yes changed=no"));
    try testing.expectEqual(@as(u32, 1), server.submits.load(.acquire));

    // Deleted after selection: the error document, nothing sent.
    try loadForm(&h, server, try pathOf(&h, &tmp, "gone.txt"));
    try tmp.dir.deleteFile(testing.io, "gone.txt");
    try testing.expectEqualStrings("/submit|opaque|", try submitAndLook(&h, ""));
    try testing.expectEqual(@as(u32, 1), server.submits.load(.acquire));

    // Changed after selection, longer: uploaded as it now is (ruling
    // blobsrc2-9), every byte of it.
    try loadForm(&h, server, try pathOf(&h, &tmp, "changed.txt"));
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "changed.txt", .data = "file-bytes, and since its selection: CHANGED" });
    const changed = try submitAndLook(&h, "");
    try testing.expect(std.mem.startsWith(u8, changed, "/submit|tuple|received "));
    try testing.expect(std.mem.endsWith(u8, changed, " file=yes changed=yes"));
    try testing.expectEqual(@as(u32, 2), server.submits.load(.acquire));
}

test "a form navigation replaced by another while its file is being read sends nothing and leaves nothing behind" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    const server = try Server.start(testing.allocator);
    defer server.stop();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    // 32 1 MiB chunks: the read spans 32 tasks, and the second navigation -
    // three timer tasks after the submission, once the form's navigation
    // has started its fetch - comes in between.
    const data = try h.arena().alloc(u8, 32 << 20);
    @memset(data, 'x');
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "big.bin", .data = data });

    try loadForm(&h, server, try pathOf(&h, &tmp, "big.bin"));
    // The submission's navigation starts (its planned-navigation task, then
    // its fetch's first chunk task); a navigation to /other after it
    // replaces it while its body is being read.
    try testing.expectEqualStrings("/other|tuple|other", try submitAndLook(&h, "setTimeout(() => setTimeout(() => setTimeout(() => { location.href = '/other'; }, 0), 0), 0);"));
    try testing.expectEqual(@as(u32, 0), server.submits.load(.acquire));
}
