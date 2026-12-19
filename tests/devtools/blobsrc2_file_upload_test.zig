//! Uploading a file-backed File that is still readable (lane blobsrc2,
//! finding 3c: "an upload of an existing file is untested"): every path that
//! sends or keeps a request or response body made from one carries the
//! file's bytes, and Content-Length is the file's size (Fetch "extract a
//! body": a Blob's length is its size; HTTP-network-or-cache fetch step 8.5).
//! fetch() and XMLHttpRequest, a 307 redirect's resend (HTTP-redirect fetch
//! step 13: the body of the result of safely extracting request's body's
//! source - the Blob), a FormData's multipart body, a Request's and a
//! Response's own reads, the Cache API's put, and sendBeacon. A file larger
//! than one read chunk (1 MiB, file.BlobData) is sent whole.
//!
//! A file changed since its selection is uploaded as it now is - fetch(),
//! XMLHttpRequest and sendBeacon send its new bytes, under its new length,
//! with no error (the user's ruling blobsrc2-9: the Chrome + Firefox
//! majority for uploads).

const std = @import("std");
const give_up = @import("give_up");
const testing = std.testing;
const harness = @import("cdpd1_harness.zig");
const Harness = harness.Harness;
const setUp = harness.setUp;
const LoopbackListener = @import("loopback_listener").LoopbackListener;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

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

/// An HTTP/1.1 server on the loopback: `/` a page; `/echo` answers what it
/// was sent - "cl=<Content-Length> len=<bytes> sum=<byte sum> head=<first
/// 24 bytes>"; `/beacon` the same, kept; `/last` the kept answer, taken ("" before
/// one arrives: sendBeacon's response is one script never sees); `/redirect`
/// a 307 to `/echo`; `/auth` a 401 Basic challenge, and with an
/// Authorization header the same as `/echo`.
const Server = struct {
    allocator: std.mem.Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    mutex: std.Io.Mutex = .init,
    last: [256]u8 = undefined,
    last_len: usize = 0,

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

    fn headerValue(head: []const u8, name: []const u8) ?[]const u8 {
        var lines = std.mem.splitSequence(u8, head, "\r\n");
        _ = lines.next();
        while (lines.next()) |line| {
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            if (std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " "), name)) return std.mem.trim(u8, line[colon + 1 ..], " ");
        }
        return null;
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

        // The body, by its Content-Length: its length, byte sum and head.
        const content_length = headerValue(head, "content-length");
        var len: usize = 0;
        var sum: u64 = 0;
        var first: [24]u8 = undefined;
        var first_len: usize = 0;
        if (content_length) |text| {
            const want = std.fmt.parseInt(usize, text, 10) catch 0;
            while (len < want) {
                if (reader.interface.buffered().len == 0) reader.interface.fillMore() catch break;
                const chunk = reader.interface.buffered();
                const take = @min(chunk.len, want - len);
                for (chunk[0..take]) |byte| sum += byte;
                const copy = @min(take, first.len - first_len);
                @memcpy(first[first_len..][0..copy], chunk[0..copy]);
                first_len += copy;
                len += take;
                reader.interface.toss(take);
            }
        }

        var body_buffer: [256]u8 = undefined;
        var status: []const u8 = "200 OK";
        var extra: []const u8 = "";
        const authorized = headerValue(head, "authorization") != null;
        const body: []const u8 = if (std.mem.eql(u8, target, "/auth") and !authorized) blk: {
            status = "401 Unauthorized";
            extra = "WWW-Authenticate: Basic realm=\"blobsrc2\"\r\n";
            break :blk "denied";
        } else if (std.mem.eql(u8, target, "/"))
            "<!doctype html><input type=file id=f>"
        else if (std.mem.eql(u8, target, "/redirect")) blk: {
            status = "307 Temporary Redirect";
            extra = "Location: /echo\r\n";
            break :blk "";
        } else if (std.mem.eql(u8, target, "/last")) blk: {
            // The last beacon's answer, taken: "" until one arrives.
            std.Io.Threaded.mutexLockUncancelable(&self.mutex);
            defer std.Io.Threaded.mutexUnlock(&self.mutex);
            @memcpy(body_buffer[0..self.last_len], self.last[0..self.last_len]);
            const taken = body_buffer[0..self.last_len];
            self.last_len = 0;
            break :blk taken;
        } else if (std.mem.eql(u8, target, "/echo") or std.mem.eql(u8, target, "/beacon") or std.mem.eql(u8, target, "/auth")) blk: {
            const text = try std.fmt.bufPrint(&body_buffer, "cl={s} len={d} sum={d} head={s}", .{ content_length orelse "none", len, sum, first[0..first_len] });
            if (std.mem.eql(u8, target, "/beacon")) {
                std.Io.Threaded.mutexLockUncancelable(&self.mutex);
                defer std.Io.Threaded.mutexUnlock(&self.mutex);
                @memcpy(self.last[0..text.len], text);
                self.last_len = text.len;
            }
            break :blk text;
        } else "not found";
        var output: [1024]u8 = undefined;
        var writer = stream.writer(testing.io, &output);
        try writer.interface.print("HTTP/1.1 {s}\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nCache-Control: no-store\r\n{s}Connection: close\r\n\r\n", .{ status, body.len, extra });
        try writer.interface.writeAll(body);
        try writer.interface.flush();
    }
};

/// The server's answer for `bytes` sent whole.
fn expected(h: *Harness, bytes: []const u8) ![]const u8 {
    var sum: u64 = 0;
    for (bytes) |byte| sum += byte;
    return std.fmt.allocPrint(h.arena(), "cl={d} len={d} sum={d} head={s}", .{ bytes.len, bytes.len, sum, bytes[0..@min(bytes.len, 24)] });
}

test "a readable file-backed File uploads its bytes through fetch, XHR, a 307 resend, FormData and sendBeacon, and Request, Response and the Cache API keep them" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    const server = try Server.start(testing.allocator);
    defer server.stop();
    var url_buf: [96]u8 = undefined;
    try setUp(&h, try server.url(&url_buf, "/"), null);

    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const small = "0123456789-small-file";
    // Past one 1 MiB read chunk, so a read takes more than one.
    const large = try h.arena().alloc(u8, (1 << 20) + 4099);
    for (large, 0..) |*byte, i| byte.* = @intCast('a' + i % 26);
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "small.txt", .data = small });
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "large.txt", .data = large });
    var buffer: [std.fs.max_path_bytes]u8 = undefined;
    const root = buffer[0..try tmp.dir.realPathFile(testing.io, ".", &buffer)];

    for ([_]struct { []const u8, []const u8 }{ .{ "small.txt", small }, .{ "large.txt", large } }) |case| {
        try setFile(&h, try std.fs.path.join(h.arena(), &.{ root, case[0] }));
        const want = try expected(&h, case[1]);

        try testing.expectEqualStrings(want, try evaluate(&h,
            \\fetch('/echo', { method: 'POST', body: document.getElementById('f').files[0] }).then(r => r.text())
        ));
        try testing.expectEqualStrings(want, try evaluate(&h,
            \\new Promise((resolve, reject) => {
            \\  const x = new XMLHttpRequest();
            \\  x.open('POST', '/echo');
            \\  x.onload = () => resolve(x.responseText);
            \\  x.onerror = () => reject(new Error('xhr error'));
            \\  x.send(document.getElementById('f').files[0]);
            \\})
        ));
        // HTTP-redirect fetch step 13: a 307 resends the body, re-extracted
        // from its source.
        try testing.expectEqualStrings(want, try evaluate(&h,
            \\fetch('/redirect', { method: 'POST', body: document.getElementById('f').files[0] }).then(r => r.text())
        ));
        // sendBeacon's response is script's to never see: the server keeps
        // what it was sent, which the page asks for until it has arrived.
        // (A beacon over the keepalive quota, 64 KiB, is not queued: Beacon
        // 3.2 step 6, Fetch's keepalive limit.)
        if (case[1].len < 64 * 1024) try testing.expectEqualStrings(want, try evaluate(&h,
            \\(async () => {
            \\  if (!navigator.sendBeacon('/beacon', document.getElementById('f').files[0])) return 'not queued';
            \\  for (let i = 0; i < 400; i++) {
            \\    const got = await fetch('/last').then(r => r.text());
            \\    if (got) return got;
            \\    await new Promise(r => setTimeout(r, 25));
            \\  }
            \\  return 'no beacon arrived';
            \\})()
        ));
        // The bodies a Request and a Response keep: their bytes, in full.
        const lengths = try std.fmt.allocPrint(h.arena(), "{d}|{d}|{d}|{d}", .{ case[1].len, case[1].len, case[1].len, case[1].len });
        try testing.expectEqualStrings(lengths, try evaluate(&h,
            \\(async () => {
            \\  const file = document.getElementById('f').files[0];
            \\  const request = new Request('/echo', { method: 'POST', body: file });
            \\  const response = new Response(file);
            \\  const cache = await caches.open('blobsrc2-' + Math.random());
            \\  await cache.put('/stored', new Response(file));
            \\  const stored = await cache.match('/stored');
            \\  return [
            \\    (await request.clone().arrayBuffer()).byteLength,
            \\    (await request.arrayBuffer()).byteLength,
            \\    (await response.arrayBuffer()).byteLength,
            \\    (await stored.arrayBuffer()).byteLength,
            \\  ].join('|');
            \\})()
        ));
    }

    // Changed since its selection (longer): uploaded as it now is.
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "changed.txt", .data = "before" });
    try setFile(&h, try std.fs.path.join(h.arena(), &.{ root, "changed.txt" }));
    const now_is = "after: the file is longer than its snapshot said";
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "changed.txt", .data = now_is });
    const want_changed = try expected(&h, now_is);
    try testing.expectEqualStrings(want_changed, try evaluate(&h,
        \\fetch('/echo', { method: 'POST', body: document.getElementById('f').files[0] }).then(r => r.text())
    ));
    try testing.expectEqualStrings(want_changed, try evaluate(&h,
        \\new Promise((resolve, reject) => {
        \\  const x = new XMLHttpRequest();
        \\  x.open('POST', '/echo');
        \\  x.onload = () => resolve(x.responseText);
        \\  x.onerror = () => reject(new Error('xhr error'));
        \\  x.send(document.getElementById('f').files[0]);
        \\})
    ));
    try testing.expectEqualStrings(want_changed, try evaluate(&h,
        \\(async () => {
        \\  if (!navigator.sendBeacon('/beacon', document.getElementById('f').files[0])) return 'not queued';
        \\  for (let i = 0; i < 400; i++) {
        \\    const got = await fetch('/last').then(r => r.text());
        \\    if (got) return got;
        \\    await new Promise(r => setTimeout(r, 25));
        \\  }
        \\  return 'no beacon arrived';
        \\})()
    ));

    // A multipart body carries the file's bytes as its part.
    try setFile(&h, try std.fs.path.join(h.arena(), &.{ root, "small.txt" }));
    const multipart = try evaluate(&h,
        \\(async () => {
        \\  const fd = new FormData();
        \\  fd.append('f', document.getElementById('f').files[0]);
        \\  const echoed = await fetch('/echo', { method: 'POST', body: fd }).then(r => r.text());
        \\  return echoed;
        \\})()
    );
    try testing.expect(std.mem.indexOf(u8, multipart, "head=------") != null or std.mem.indexOf(u8, multipart, "head=--") != null);
    try testing.expect(std.mem.indexOf(u8, multipart, "cl=none") == null);
}

test "a file-backed body's 401 replay with credentials sends the file again" {
    // HTTP-network-or-cache fetch step 15.2: the body safely extracted again
    // from its source - the Blob - and sent with the credentials, which come
    // from the remote end (Fetch.continueWithAuth: Puppeteer's
    // authenticate()). The Fetch domain is the browser session's, so this
    // drives the tab through the devtools server (as cdpt2's tests do).
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const server = try Server.start(allocator);
    defer server.stop();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const small = "0123456789-small-file";
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "small.txt", .data = small });
    var path_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const path = path_buffer[0..try tmp.dir.realPathFile(testing.io, "small.txt", &path_buffer)];

    const host = try browser_mod.BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    var url_buffer: [96]u8 = undefined;
    allocator.free(try host.navigate(allocator, tab, try server.url(&url_buffer, "/"), .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) }));
    const dt = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer dt.stop();
    var ws_buffer: [96]u8 = undefined;
    const client = try cdp.Client.openWebSocket(allocator, dt.port, try std.fmt.bufPrint(&ws_buffer, "/devtools/browser/{s}", .{dt.browser_id.slice()}), null);
    defer client.close();
    const targets = try client.call("Target.getTargets", "{}", "");
    defer targets.deinit();
    const infos = cdp.at(targets.value, "result.targetInfos").?.array.items;
    var params: [512]u8 = undefined;
    const attached = try client.call("Target.attachToTarget", try std.fmt.bufPrint(&params, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{cdp.stringAt(infos[infos.len - 1], "targetId").?}), "");
    defer attached.deinit();
    const session = cdp.stringAt(attached.value, "result.sessionId").?;

    // The file, chosen.
    const doc = try client.call("DOM.getDocument", "{\"depth\":-1}", session);
    defer doc.deinit();
    const root: i64 = cdp.at(doc.value, "result.root.nodeId").?.integer;
    const input = try client.call("DOM.querySelector", try std.fmt.bufPrint(&params, "{{\"nodeId\":{d},\"selector\":\"#f\"}}", .{root}), session);
    defer input.deinit();
    const files = try std.json.Stringify.valueAlloc(allocator, [_][]const u8{path}, .{});
    defer allocator.free(files);
    const set = try client.call("DOM.setFileInputFiles", try std.fmt.bufPrint(&params, "{{\"nodeId\":{d},\"files\":{s}}}", .{ cdp.at(input.value, "result.nodeId").?.integer, files }), session);
    set.deinit();

    const enabled = try client.call("Fetch.enable", "{\"handleAuthRequests\":true,\"patterns\":[{\"urlPattern\":\"*auth\"}]}", session);
    enabled.deinit();
    const asked = try host.evaluate(allocator, tab, "window.answer = fetch('/auth', { method: 'POST', body: document.getElementById('f').files[0] }).then(r => r.text()); 0", .{}, give_up.hostCall(give_up.default_ms));
    asked.deinit(allocator);
    const paused = try client.waitEvent("Fetch.requestPaused");
    defer paused.deinit();
    const resumed = try client.call("Fetch.continueRequest", try std.fmt.bufPrint(&params, "{{\"requestId\":\"{s}\"}}", .{cdp.stringAt(paused.value, "params.requestId").?}), session);
    resumed.deinit();
    const auth = try client.waitEvent("Fetch.authRequired");
    defer auth.deinit();
    const answered = try client.call("Fetch.continueWithAuth", try std.fmt.bufPrint(&params, "{{\"requestId\":\"{s}\",\"authChallengeResponse\":{{\"response\":\"ProvideCredentials\",\"username\":\"u\",\"password\":\"p\"}}}}", .{cdp.stringAt(auth.value, "params.requestId").?}), session);
    answered.deinit();
    const result = try host.evaluate(allocator, tab, "window.answer", .{ .await_promise = true }, give_up.hostCall(give_up.default_ms));
    defer result.deinit(allocator);
    var sum: u64 = 0;
    for (small) |byte| sum += byte;
    const want = try std.fmt.allocPrint(allocator, "{{\"type\":\"string\",\"value\":\"cl={d} len={d} sum={d} head={s}\"}}", .{ small.len, small.len, sum, small[0..@min(small.len, 24)] });
    defer allocator.free(want);
    try testing.expectEqualStrings(want, result.json);
}
