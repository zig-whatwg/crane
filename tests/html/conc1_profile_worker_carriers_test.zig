//! What a page sends a shared worker the Profile hosts, read after the
//! page's Browser ended (lane conc1 B6a-1, GH #208; tmp/plans/conc1-design.md
//! section 15, [ruling conc1-45]).
//!
//! A shared worker the Profile hosts outlives the Browser whose page made it
//! while another Browser's page owns it (conc1_profile_shared_worker_test).
//! So whatever a page sends it must outlive the page's Browser too: the
//! channel a port is an end of, the message on it, and what the message
//! holds - a port's channel, a stream's, a Blob's data, an ImageBitmap's
//! pixels. In each test the sender's Browser (A) sends one carrier, then
//! ends, and only then does the worker read it - the right bytes, read
//! from memory a poisoning allocator would have filled, or a heap
//! reservation gone, had it been A's. Chrome has no such edge: a
//! MessagePort is a mojo pipe, its messages copied into the receiving
//! process.
//!
//! The worker holds A's port with its queue disabled (no onmessage) until
//! B's page asks it to read, so what A posted waits there, unread, while A
//! ends. A stream's chunk cannot wait so: it is posted only once the worker
//! pulls; there the worker's thread waits in a held request
//! (hc1_http_server Route.hold) while A posts the chunk and ends.
//!
//! And a Browser with no Profile keeps its channels in its own heap, byte
//! for byte as before ([ruling conc1-45] condition 3).
//!
//! Each Browser and the Profile has its own leak-checking allocator. Pages
//! are on http://localhost (a secure context), served by the hc1 test server
//! as their proxy. tests/html is one executable: nothing here assumes it
//! runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const html = @import("html");
const dom = @import("dom");
const http = @import("hc1_http_server.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 });

const page_url = "http://localhost/page.html";

/// The worker: its first connection is the sender's (A), whose port it
/// answers but does not read; its second is the reader's (B), which asks it
/// to read A's port and hears what each message A sent holds.
const routes = [_]http.Route{
    .{ .path = "/carrier.js", .content_type = "text/javascript", .cache_control = "no-store", .body =
    \\let a = null, b = null;
    \\const describe = async ev => {
    \\  if (ev.ports.length) {
    \\    const port = ev.ports[0];
    \\    return 'port:' + await new Promise(done => { port.onmessage = m => done(m.data); });
    \\  }
    \\  const data = ev.data;
    \\  if (data instanceof ReadableStream) {
    \\    const reader = data.getReader();
    \\    const read = reader.read();
    \\    // The pull goes out once this task is over; then this thread waits
    \\    // in a held request while A writes its first chunk and ends.
    \\    await new Promise(done => setTimeout(done, 0));
    \\    const held = new XMLHttpRequest();
    \\    held.open('GET', '/hold', false);
    \\    held.send();
    \\    const { value } = await read;
    \\    return 'stream:' + new TextDecoder().decode(value);
    \\  }
    \\  if (data instanceof Blob) return 'blob:' + await data.text();
    \\  if (data instanceof ImageBitmap) {
    \\    const canvas = new OffscreenCanvas(data.width, data.height);
    \\    const context = canvas.getContext('2d');
    \\    context.drawImage(data, 0, 0);
    \\    return 'bitmap:' + Array.from(context.getImageData(0, 0, data.width, data.height).data).join(',');
    \\  }
    \\  if (data instanceof ArrayBuffer) return 'bytes:' + new TextDecoder().decode(data);
    \\  return 'data:' + data;
    \\};
    \\onconnect = e => {
    \\  const port = e.ports[0];
    \\  if (a === null) {
    \\    a = port;
    \\    port.postMessage('connected');
    \\    return;
    \\  }
    \\  b = port;
    \\  port.onmessage = ev => {
    \\    if (ev.data !== 'read') return;
    \\    a.onmessage = async m => {
    \\      let answer;
    \\      try { answer = await describe(m); } catch (err) { answer = 'failed: ' + err; }
    \\      b.postMessage(answer);
    \\    };
    \\  };
    \\  port.postMessage('ready');
    \\};
    },
    .{ .path = "/hold", .cache_control = "no-store", .body = "held", .hold = true },
};

const Job = struct {
    source: []const u8 = "true",
    html: ?[]const u8 = null,
    result: bool = false,
    want_text: bool = false,
    text: ?[]u8 = null,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *Job = @ptrCast(@alignCast(ctx.?));
        self.steps(b) catch |err| {
            self.failure = err;
        };
    }

    fn steps(self: *Job, b: *Browser) !void {
        if (self.html) |source| {
            try b.navigateWithOptions(page_url, .window, .{ .skip_load = true });
            const page = b.current_context orelse return error.NoPage;
            try page.loadHTML(source, .{ .base_url = page_url });
        }
        const held = try b.evaluateScript(self.source);
        defer held.release();
        const realm = b.getRealm() orelse return error.NoRealm;
        if (self.want_text) {
            self.text = try engine.convertToDOMString(realm, held.borrow(), testing.allocator);
            return;
        }
        self.result = engine.toBoolean(realm, held.borrow());
    }
};

fn textOn(host: *BrowserHost, source: []const u8) ![]u8 {
    var job: Job = .{ .source = source, .want_text = true };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    return job.text.?;
}

fn openPageWith(host: *BrowserHost, source: []const u8) !void {
    var job: Job = .{ .html = source };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    var tries: usize = 0;
    while (tries < 250) : (tries += 1) {
        const href = try textOn(host, "location.href");
        defer testing.allocator.free(href);
        if (std.mem.eql(u8, href, page_url)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    return error.PageNotShown;
}

fn openPage(host: *BrowserHost) !void {
    return openPageWith(host, "<!doctype html><body></body>");
}

fn truthy(host: *BrowserHost, source: []const u8) !bool {
    var job: Job = .{ .source = source };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    return job.result;
}

fn expectOn(host: *BrowserHost, source: []const u8) !void {
    if (!try truthy(host, source)) {
        std.debug.print("false: {s}\n", .{source});
        return error.ScriptAnsweredFalse;
    }
}

fn waitOn(host: *BrowserHost, source: []const u8) !void {
    var tries: usize = 0;
    while (tries < 500) : (tries += 1) {
        if (try truthy(host, source)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    std.debug.print("timed out waiting for: {s}\n", .{source});
    return error.TimedOut;
}

/// B's answer: the worker's description of what A sent, once it came.
fn expectHeard(host: *BrowserHost, comptime expected: []const u8) !void {
    try waitOn(host, "heard.length === 2");
    const heard = try textOn(host, "heard[1]");
    defer testing.allocator.free(heard);
    try testing.expectEqualStrings(expected, heard);
}

fn start(allocator: std.mem.Allocator, profile: ?*Profile, server: *http.Server) !*BrowserHost {
    var proxy_buf: [64]u8 = undefined;
    const proxy = try server.proxyUrl(&proxy_buf);
    return BrowserHost.start(allocator, .{
        .snapshot_path = "",
        .profile = profile,
        .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
    });
}

/// The page connects to the carrier worker and keeps what it hears.
const connect =
    \\globalThis.heard = [];
    \\globalThis.worker = new SharedWorker('/carrier.js', 'conc1-carrier');
    \\worker.port.onmessage = e => heard.push(e.data);
    \\worker.port.start();
    \\true
;

/// A Profile, A (the sender) and B (the reader), each connected to the
/// carrier worker: A first.
const Pair = struct {
    gpa_profile: LeakChecked = .init,
    gpa_a: LeakChecked = .init,
    gpa_b: LeakChecked = .init,
    server: *http.Server = undefined,
    profile: *Profile = undefined,
    a: ?*BrowserHost = null,
    b: *BrowserHost = undefined,

    fn init(self: *Pair, a_page: []const u8) !void {
        self.server = try http.Server.start(testing.allocator, &routes);
        errdefer self.server.stop();
        self.profile = try Profile.create(self.gpa_profile.allocator(), .{});
        errdefer self.profile.release();
        self.b = try start(self.gpa_b.allocator(), self.profile, self.server);
        errdefer self.b.stop();
        const a = try start(self.gpa_a.allocator(), self.profile, self.server);
        self.a = a;
        errdefer self.endA();
        try openPageWith(a, a_page);
        try openPage(self.b);
        try expectOn(a, connect);
        try waitOn(a, "heard.length === 1 && heard[0] === 'connected'");
        try expectOn(self.b, connect);
        try waitOn(self.b, "heard.length === 1 && heard[0] === 'ready'");
    }

    /// A's Browser ends: what it sent stays with the worker, unread.
    fn endA(self: *Pair) void {
        if (self.a) |a| a.stop();
        self.a = null;
    }

    fn deinit(self: *Pair) void {
        self.endA();
        self.b.stop();
        self.profile.release();
        self.server.stop();
        testing.expect(self.gpa_b.deinit() == .ok) catch @panic("leak (b)");
        testing.expect(self.gpa_a.deinit() == .ok) catch @panic("leak (a)");
        testing.expect(self.gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    }
};

test "a shared Profile: a port message - its bytes and a transferred ArrayBuffer - is read by the Profile's shared worker after its sender's Browser ended" {
    var pair: Pair = .{};
    try pair.init("<!doctype html><body></body>");
    defer pair.deinit();
    try expectOn(pair.a.?, "const bytes = new TextEncoder().encode('sent by A, read after A ended').buffer; worker.port.postMessage(bytes, [bytes]); true");
    pair.endA();
    try expectOn(pair.b, "worker.port.postMessage('read'); true");
    try expectHeard(pair.b, "bytes:sent by A, read after A ended");
}

test "a shared Profile: a MessageChannel's port transferred to the Profile's shared worker carries what was queued on it after its maker's Browser ended" {
    var pair: Pair = .{};
    try pair.init("<!doctype html><body></body>");
    defer pair.deinit();
    try expectOn(pair.a.?, "const channel = new MessageChannel(); channel.port1.postMessage('queued on A\\'s channel'); worker.port.postMessage(null, [channel.port2]); true");
    pair.endA();
    try expectOn(pair.b, "worker.port.postMessage('read'); true");
    try expectHeard(pair.b, "port:queued on A's channel");
}

test "a shared Profile: a ReadableStream transferred to the Profile's shared worker yields the chunk its maker wrote before its Browser ended" {
    var pair: Pair = .{};
    try pair.init("<!doctype html><body></body>");
    defer pair.deinit();
    // The worker reads A's port from now on.
    try expectOn(pair.b, "worker.port.postMessage('read'); true");
    try expectOn(pair.a.?,
        \\globalThis.pulls = 0;
        \\const stream = new ReadableStream({ pull(controller) { pulls += 1; controller.enqueue(new TextEncoder().encode('chunk' + pulls)); } });
        \\worker.port.postMessage(stream, [stream]);
        \\true
    );
    // The worker waits in its held request, its pull out; A's pipe wrote
    // its first chunk to the transferred stream's port once the pull came
    // (its third pull: the first two filled its queue and the pipe).
    var tries: usize = 0;
    while (pair.server.count("/hold") == 0 and tries < 500) : (tries += 1) std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    try testing.expectEqual(@as(u32, 1), pair.server.count("/hold"));
    try waitOn(pair.a.?, "pulls >= 3");
    pair.endA();
    pair.server.release();
    try expectHeard(pair.b, "stream:chunk1");
}

/// The host's file at `path` chosen for the page's first <input type=file>
/// (html.file_selection, as DOM.setFileInputFiles chooses it).
const Choose = struct {
    path: []const u8,
    browser: ?*Browser = null,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *Choose = @ptrCast(@alignCast(ctx.?));
        self.browser = b;
        const realm = b.getRealm() orelse {
            self.failure = error.NoRealm;
            return;
        };
        engine.runTaskInRealm(realm, steps, self) catch |err| {
            self.failure = err;
        };
    }

    fn steps(data: ?*anyopaque) void {
        const self: *Choose = @ptrCast(@alignCast(data.?));
        self.choose() catch |err| {
            self.failure = err;
        };
    }

    fn choose(self: *Choose) !void {
        const page = self.browser.?.current_context orelse return error.NoPage;
        const document = page.document_instance orelse return error.NoDocument;
        const input = (try dom.selector_matching.querySelector(document, "input")) orelse return error.NoElement;
        try html.file_selection.setFilesFromPaths(input, &.{self.path});
    }
};

test "a shared Profile: a Blob of a chosen file, sent to the Profile's shared worker, is read there after its sender's Browser ended" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "chosen.txt", .data = "chosen bytes" });
    var path_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const path = path_buffer[0..try tmp.dir.realPathFile(testing.io, "chosen.txt", &path_buffer)];

    var pair: Pair = .{};
    try pair.init("<!doctype html><body><input type=file></body>");
    defer pair.deinit();
    var job: Choose = .{ .path = path };
    try pair.a.?.call(&job, Choose.run);
    if (job.failure) |err| return err;
    try expectOn(pair.a.?, "document.querySelector('input').files.length === 1");
    // A composite of the file: carried by reference, its data in the
    // message's attachments - A's memory, unless copied.
    try expectOn(pair.a.?, "worker.port.postMessage(new Blob(['<', document.querySelector('input').files[0], '>'])); true");
    pair.endA();
    try expectOn(pair.b, "worker.port.postMessage('read'); true");
    try expectHeard(pair.b, "blob:<chosen bytes>");
}

test "a shared Profile: an ImageBitmap transferred to the Profile's shared worker keeps its pixels after its sender's Browser ended" {
    var pair: Pair = .{};
    try pair.init("<!doctype html><body></body>");
    defer pair.deinit();
    try expectOn(pair.a.?,
        \\globalThis.sent = false;
        \\createImageBitmap(new ImageData(new Uint8ClampedArray([10, 20, 30, 255, 40, 50, 60, 255]), 2, 1)).then(bitmap => {
        \\  worker.port.postMessage(bitmap, [bitmap]);
        \\  sent = true;
        \\});
        \\true
    );
    try waitOn(pair.a.?, "sent === true");
    pair.endA();
    try expectOn(pair.b, "worker.port.postMessage('read'); true");
    try expectHeard(pair.b, "bitmap:10,20,30,255,40,50,60,255");
}

/// Whether the channels the page's realm makes are of `want`'s memory, and
/// not of `other`'s (dom.port_channels.allocatorFor, which every channel
/// maker uses: MessageChannel, MessagePort, SharedWorker, a stream's
/// transfer).
const ChannelMemory = struct {
    profile: ?*Profile,
    of_profile: bool = false,
    of_browser: bool = false,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *ChannelMemory = @ptrCast(@alignCast(ctx.?));
        const realm = b.getRealm() orelse {
            self.failure = error.NoRealm;
            return;
        };
        const memory = dom.port_channels.allocatorFor(realm);
        self.of_browser = dom.port_channels.sameMemory(memory, b.scope.allocator);
        if (self.profile) |profile| self.of_profile = dom.port_channels.sameMemory(memory, profile.scope.allocator);
    }
};

test "a Browser with no Profile makes its channels in its own heap; a Profile's Browser in the Profile's" {
    const server = try http.Server.start(testing.allocator, &routes);
    defer server.stop();
    {
        var gpa: LeakChecked = .init;
        defer testing.expect(gpa.deinit() == .ok) catch @panic("leak (alone)");
        const alone = try start(gpa.allocator(), null, server);
        defer alone.stop();
        try openPage(alone);
        var job: ChannelMemory = .{ .profile = null };
        try alone.call(&job, ChannelMemory.run);
        if (job.failure) |err| return err;
        try testing.expect(job.of_browser);
        // And its port messages are its own: a MessageChannel round trip.
        try expectOn(alone, "globalThis.echo = undefined; const c = new MessageChannel(); c.port2.onmessage = e => { echo = e.data; }; c.port1.postMessage('own heap'); true");
        try waitOn(alone, "echo === 'own heap'");
    }
    {
        var gpa_profile: LeakChecked = .init;
        defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
        var gpa: LeakChecked = .init;
        defer testing.expect(gpa.deinit() == .ok) catch @panic("leak (member)");
        const profile = try Profile.create(gpa_profile.allocator(), .{});
        defer profile.release();
        const member = try start(gpa.allocator(), profile, server);
        defer member.stop();
        try openPage(member);
        var job: ChannelMemory = .{ .profile = profile };
        try member.call(&job, ChannelMemory.run);
        if (job.failure) |err| return err;
        try testing.expect(job.of_profile);
        try testing.expect(!job.of_browser);
    }
}
