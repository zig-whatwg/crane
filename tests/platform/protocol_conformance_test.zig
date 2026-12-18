//! The platform protocol's contract, checked (docs/platform-protocol.md,
//! src/platform/protocol.zig).
//!
//! build.zig binds this file once per built-in platform (darwin, linux,
//! testing) with `platformProtocolBinding`, and once more with
//! `-Dplatform-without=camera,clipboard`; each binding compiles the facade, so
//! its comptime conformance check runs against that platform, and in a test
//! build every operation of the platform is compiled whole. The comparison
//! the check uses is a function, tested here on a matching, a mistyped and a
//! missing operation (a compile error cannot be a test's expected outcome).

const std = @import("std");
const platform = @import("platform");
const platform_options = @import("platform_options");

const testing = std.testing;

// ---------------------------------------------------------------------------
// The comparison the conformance check makes
// ---------------------------------------------------------------------------

fn expectedOf(comptime f: anytype) std.builtin.Type.Fn {
    return @typeInfo(@TypeOf(f)).@"fn";
}

const Fake = struct {
    pub fn monotonicNow() platform.Instant {
        return .{ .ns = 1 };
    }
    /// The parameter is `*const` where the protocol takes `*` - the drift Zig
    /// would convert implicitly at a call (the forwarding-facade lesson).
    pub fn destroyBrowserPlatform(browser: *const platform.BrowserPlatform) void {
        _ = browser;
    }
    /// A different return type.
    pub fn wallNow() platform.Instant {
        return .{ .ns = 1 };
    }
    pub const sleepThread: u32 = 0;
    pub fn fillRandom(bytes: anytype) void {
        _ = bytes;
    }
};

test "conformance: a function of exactly the protocol's type matches" {
    try testing.expectEqual(platform.Conformance.matches, comptime platform.conformance(Fake, "monotonicNow", expectedOf(platform.monotonicNow)));
}

test "conformance: a mistyped parameter or return type is mistyped" {
    try testing.expectEqual(platform.Conformance.mistyped, comptime platform.conformance(Fake, "destroyBrowserPlatform", expectedOf(platform.destroyBrowserPlatform)));
    try testing.expectEqual(platform.Conformance.mistyped, comptime platform.conformance(Fake, "wallNow", expectedOf(platform.wallNow)));
}

test "conformance: a generic function is mistyped" {
    try testing.expectEqual(platform.Conformance.mistyped, comptime platform.conformance(Fake, "fillRandom", expectedOf(platform.fillRandom)));
}

test "conformance: a missing operation is missing, a non-function is not a function" {
    try testing.expectEqual(platform.Conformance.missing, comptime platform.conformance(Fake, "spawnThread", expectedOf(platform.spawnThread)));
    try testing.expectEqual(platform.Conformance.not_a_function, comptime platform.conformance(Fake, "sleepThread", expectedOf(platform.sleepThread)));
}

test "conformance: the bound platform matches every operation" {
    @setEvalBranchQuota(100_000);
    comptime var count: usize = 0;
    inline for (@typeInfo(platform).@"struct".decl_names) |decl_name| {
        const T = @TypeOf(@field(platform, decl_name));
        if (@typeInfo(T) != .@"fn") continue;
        const f = @typeInfo(T).@"fn";
        if (f.attrs.@"callconv" != .@"inline") continue;
        try testing.expectEqual(platform.Conformance.matches, comptime platform.conformance(platform.adapter, decl_name, f));
        count += 1;
    }
    // Every operation of the contract is declared (section 6): pin the count,
    // so an operation removed by accident shows here. 221 since D3 (the user,
    // 2026-11-09 22:21 UTC) removed replacedElementBox; 228 since lane h1
    // added the address-space group (6.11: pageSize, reserveAddressSpace,
    // labelAddressSpace, commitPages, decommitPages, protectPages,
    // releaseAddressSpace); 230 since lane tls1 added a thread's alternate
    // signal stack (6.4: attachSignalStack, detachSignalStack); 232 since
    // lane quick1 added image encoding (imageEncodingMimeTypeSupported,
    // encodeImage); 235 since lane quick1 b3 added zlib's raw inflate
    // (createDeflateDecoder, decompressDeflate, destroyDeflateDecoder); 237
    // since lane idle1 added releaseFreeMemory (6.1) and detachThread (6.4);
    // 245 since lane cdpt added the DevTools transport (devtoolsListen,
    // devtoolsAccept, devtoolsRead, devtoolsWrite, devtoolsShutdown,
    // devtoolsClose, devtoolsCloseListener, devtoolsOpenInheritedPipe); 246
    // since lane tpw added devtoolsReadTimeout (a pipe reader that ends on
    // its connection's shutdown without the client's EOF); 249 since lane tpc
    // made the waits block with no timeout on a wake (devtoolsWakeNew,
    // devtoolsWake, devtoolsWakeClose; devtoolsReadOrWake replaced
    // devtoolsReadTimeout); 251 since lane cdpd1 added the files a host
    // names by path (6.10.3: userFile, userDirectory); 254 since lane mcp1
    // added the MCP server's file operations (6.5: writeFilePrivate,
    // realPath, tempDirectory); 255 since lane hard1-b added
    // currentThreadToken (6.4: inline thread identity token for heap hot paths);
    // 262 since lane mcp-http1 added non-loopback listener and TLS server ops
    // (6.12: devtoolsListenAddress, devtoolsTlsServerNew, devtoolsTlsServerClose,
    // devtoolsTlsAccept, devtoolsTlsRead, devtoolsTlsWrite, devtoolsTlsClose);
    // 263 since lane retain1 added initializeBeforeThreadCreation (6.1);
    // 265 since lane cli1 added defaultLogDirectory (6.1: the CLI's crash
    // log, GitHub #113) and readFilePrivate (6.5: --mcp-token-file, #110);
    // 266 since lane tls1 added systemTrustAnchors (6.7: the platform's TLS
    // trust store, GitHub #132); 268 since lane cli3 added
    // defaultConfigDirectory (6.1: the CLI's settings file) and
    // hostRequestBlocking (6.7: the host's own requests), for the opt-in
    // crash reports (#129); 269 since lane imgdecode1 added
    // decodeImageMetadata (6.10: an image's header, without its pixels,
    // [ruling imgdecode1-1]); 271 since lane geo2 added setLayoutSource and
    // discardLayout (6.9: how a layout reads Crane's tree, and a document's
    // end; GitHub #511).
    try testing.expectEqual(@as(usize, 271), count);
}

test "address space (6.11): this platform reserves, commits, decommits and releases" {
    // Every built-in platform has it; the platform-specific behaviour is
    // tests/platform/h1_address_space_test.zig's, on each host OS.
    if (comptime platform.capabilities.address_space == .unsupported) return error.SkipZigTest;
    const page = platform.pageSize();
    const range = try platform.reserveAddressSpace(8 * page, 4 * page, 0, .objects);
    defer platform.releaseAddressSpace(range);
    try testing.expectEqual(@as(usize, 0), range.base % (4 * page));
    platform.labelAddressSpace(range, 0, 4 * page, .node_cage);
    try platform.commitPages(range, 0, 2 * page);
    const p: *volatile u8 = @ptrFromInt(range.base + page);
    p.* = 0xa5;
    try testing.expectEqual(@as(u8, 0xa5), p.*);
    try platform.decommitPages(range, 0, 2 * page);
    try platform.protectPages(range, 0, 2 * page, .none);
}

// ---------------------------------------------------------------------------
// Capabilities and -Dplatform-without
// ---------------------------------------------------------------------------

test "withoutCapabilities forces exactly the named capabilities unsupported" {
    const without = comptime blk: {
        var all_native: platform.Capabilities = undefined;
        for (@typeInfo(platform.Capabilities).@"struct".field_names) |field_name| @field(all_native, field_name) = .native;
        break :blk platform.withoutCapabilities(all_native, &.{ "camera", "clipboard" });
    };
    try testing.expectEqual(platform.Support.unsupported, without.camera);
    try testing.expectEqual(platform.Support.unsupported, without.clipboard);
    try testing.expectEqual(platform.Support.native, without.microphone);
    try testing.expectEqual(platform.Support.native, without.layout);
}

test "every capability -Dplatform-without names is unsupported in this build" {
    inline for (platform_options.platform_without) |name| {
        try testing.expectEqual(platform.Support.unsupported, @field(platform.capabilities, name));
    }
}

test "-Dplatform-without=camera: camera is unsupported" {
    const asked = comptime for (platform_options.platform_without) |name| {
        if (std.mem.eql(u8, name, "camera")) break true;
    } else false;
    if (!asked) return error.SkipZigTest;
    try testing.expectEqual(platform.Support.unsupported, platform.capabilities.camera);
}

test "pdf_viewer is native on the default platforms, unless -Dplatform-without names it" {
    // HTML's "PDF viewer supported" (the user, 2026-11-14): on in darwin,
    // linux and testing, as in Chrome, Firefox and Safari; an embedder without
    // a viewer compiles it out.
    const asked = comptime for (platform_options.platform_without) |name| {
        if (std.mem.eql(u8, name, "pdf_viewer")) break true;
    } else false;
    const expected: platform.Support = if (asked) .unsupported else .native;
    try testing.expectEqual(expected, platform.capabilities.pdf_viewer);
    // -Dplatform-without=pdf_viewer turns exactly it off.
    const without = comptime blk: {
        var all_native: platform.Capabilities = undefined;
        for (@typeInfo(platform.Capabilities).@"struct".field_names) |field_name| @field(all_native, field_name) = .native;
        break :blk platform.withoutCapabilities(all_native, &.{"pdf_viewer"});
    };
    try testing.expectEqual(platform.Support.unsupported, without.pdf_viewer);
    try testing.expectEqual(platform.Support.native, without.media_decoding);
}

test "downloads is unsupported on the default platforms: every download is canceled by the user agent" {
    // HTML "handle as a download" step 5.1's save steps are
    // implementation-defined: whether a download is kept is the embedder's
    // call (the integrator, 2026-11-18). No default platform keeps one, so
    // step 5.2's "the download is canceled by the user agent" ends each
    // (html.downloads).
    try testing.expectEqual(platform.Support.unsupported, platform.capabilities.downloads);
}

test "the platform's declarations: name, identity, browser options" {
    try testing.expect(platform.name.len > 0);
    try testing.expect(platform.identity.native_line_ending.len > 0);
    const options: platform.PlatformBrowserOptions = .{};
    _ = options;
}

/// What systemTrustAnchors handed over (GitHub #132).
const TrustAnchorTally = struct {
    trusted: usize = 0,
    denied: usize = 0,
    /// Anything that is not one DER SEQUENCE.
    malformed: usize = 0,
    isrg_root_x1: bool = false,
    globalsign_root_e46: bool = false,

    /// SHA-256 of ISRG Root X1 (in macOS's system domain, /etc/ssl/cert.pem
    /// and the Debian/Ubuntu bundle) and of GlobalSign Root E46 (in macOS's
    /// system domain and Ubuntu's bundle, NOT in macOS's /etc/ssl/cert.pem).
    const isrg_root_x1_sha256 = [32]u8{ 0x96, 0xbc, 0xec, 0x06, 0x26, 0x49, 0x76, 0xf3, 0x74, 0x60, 0x77, 0x9a, 0xcf, 0x28, 0xc5, 0xa7, 0xcf, 0xe8, 0xa3, 0xc0, 0xaa, 0xe1, 0x1a, 0x8f, 0xfc, 0xee, 0x05, 0xc0, 0xbd, 0xdf, 0x08, 0xc6 };
    const globalsign_root_e46_sha256 = [32]u8{ 0xcb, 0xb9, 0xc4, 0x4d, 0x84, 0xb8, 0x04, 0x3e, 0x10, 0x50, 0xea, 0x31, 0xa6, 0x9f, 0x51, 0x49, 0x55, 0xd7, 0xbf, 0xd2, 0xe2, 0xc6, 0xb4, 0x93, 0x01, 0x01, 0x9a, 0xd6, 0x1d, 0x9f, 0x50, 0x58 };

    fn add(context: ?*anyopaque, kind: platform.TrustAnchorKind, der: platform.Bytes) callconv(.c) void {
        const self: *TrustAnchorTally = @ptrCast(@alignCast(context.?));
        const bytes = der.slice();
        // A DER certificate: one SEQUENCE with a long-form length covering
        // the rest exactly.
        if (bytes.len < 4 or bytes[0] != 0x30 or bytes[1] != 0x82 or (@as(usize, bytes[2]) << 8 | bytes[3]) + 4 != bytes.len) self.malformed += 1;
        switch (kind) {
            .trusted => self.trusted += 1,
            .denied => self.denied += 1,
        }
        var digest: [32]u8 = undefined;
        std.crypto.hash.sha2.Sha256.hash(bytes, &digest, .{});
        if (kind == .trusted and std.mem.eql(u8, &digest, &isrg_root_x1_sha256)) self.isrg_root_x1 = true;
        if (kind == .trusted and std.mem.eql(u8, &digest, &globalsign_root_e46_sha256)) self.globalsign_root_e46 = true;
    }
};

test "systemTrustAnchors answers the platform's trust store: DER certificates, the public roots among them (GitHub #132)" {
    var tally: TrustAnchorTally = .{};
    platform.systemTrustAnchors(testing.allocator, null, .{ .context = &tally, .add = TrustAnchorTally.add });
    try testing.expectEqual(@as(usize, 0), tally.malformed);
    if (platform.capabilities.system_trust_store == .unsupported) {
        // kit/headless: no platform anchors (iOS; darwin built for another OS).
        try testing.expectEqual(@as(usize, 0), tally.trusted + tally.denied);
        return;
    }
    // macOS's system domain holds 157 roots (macOS 27), Ubuntu 26.04's bundle
    // 112, macOS's /etc/ssl/cert.pem 128.
    try testing.expect(tally.trusted >= 50);
    try testing.expect(tally.isrg_root_x1);
    // darwin reads the trust settings domains, not /etc/ssl/cert.pem: it has
    // a root the file lacks.
    if (platform.capabilities.system_trust_store == .native) try testing.expect(tally.globalsign_root_e46);
}

test "general_memory policy: platform declares GeneralMemoryPolicy and general_memory" {
    try testing.expectEqual(platform.GeneralMemoryPolicy.crane_pools, platform.general_memory);
    try testing.expectEqual(platform.general_memory, platform.adapter.general_memory);
    // Both build-time policy variants exist (allocator-hardening design 4.2).
    try testing.expect(platform.GeneralMemoryPolicy.crane_pools != platform.GeneralMemoryPolicy.platform_allocator);
}

// ---------------------------------------------------------------------------
// The OS services every platform provides (today's behaviour, through the
// protocol)
// ---------------------------------------------------------------------------

test "the monotonic clock never goes backwards and the wall clock is near now" {
    var previous = platform.monotonicNow().ns;
    for (0..10_000) |_| {
        const now = platform.monotonicNow().ns;
        try testing.expect(now >= previous);
        previous = now;
    }
    const seconds = platform.wallSeconds();
    try testing.expect(seconds > 1_577_836_800 and seconds < 4_102_444_800);
    var watch = platform.Stopwatch.start();
    platform.sleepThread(std.time.ns_per_ms);
    try testing.expect(watch.lap() >= std.time.ns_per_ms / 2);
}

test "fillRandom fills, and two draws differ" {
    var a = @as([64]u8, @splat(0));
    var b = @as([64]u8, @splat(0));
    platform.fillRandom(&a);
    platform.fillRandom(&b);
    try testing.expect(!std.mem.eql(u8, &a, &b));
}

fn bump(context: ?*anyopaque) callconv(.c) void {
    const counter: *std.atomic.Value(u32) = @ptrCast(@alignCast(context.?));
    _ = counter.fetchAdd(1, .seq_cst);
}

test "a spawned thread runs and joins" {
    var counter: std.atomic.Value(u32) = .init(0);
    const thread = try platform.spawnThread(.{ .name = platform.Str.from("platform-test") }, bump, &counter);
    platform.joinThread(thread);
    try testing.expectEqual(@as(u32, 1), counter.load(.seq_cst));
    try testing.expect(platform.logicalProcessorCount() >= 1);
}

/// An EventSink that counts what it is given.
fn countEvent(context: ?*anyopaque, event: *const platform.PlatformEvent) callconv(.c) void {
    _ = event;
    const count: *std.atomic.Value(u32) = @ptrCast(@alignCast(context.?));
    _ = count.fetchAdd(1, .seq_cst);
}

test "a Browser's platform state starts and stops its observers: nothing is posted once destroy has returned" {
    // The platform's observers (3.3) report through the EventSink from
    // threads of their own - darwin's memory-pressure dispatch source,
    // linux's /proc/meminfo poller; the testing platform has none. The sink
    // is borrowed "until destroyBrowserPlatform returns": each round's
    // destroy returns (the source canceled and waited for, the thread woken
    // and joined - at once, not at its next poll), and the count is still
    // after it, however many events the machine's state posted before.
    var count: std.atomic.Value(u32) = .init(0);
    const sink: platform.EventSink = .{ .context = &count, .post = countEvent };
    const start = platform.monotonicNow();
    for (0..50) |_| {
        const browser = try platform.createBrowserPlatform(testing.allocator, &.{}, sink);
        platform.destroyBrowserPlatform(browser);
        const after = count.load(.seq_cst);
        platform.sleepThread(200 * std.time.ns_per_us);
        try testing.expectEqual(after, count.load(.seq_cst));
    }
    // 50 rounds with a 0.2 ms pause each: far inside one poll period (5 s),
    // so no destroy waited for a poll.
    try testing.expect(platform.monotonicNow().ns - start.ns < 4 * std.time.ns_per_s);
}

test "files: write atomically, read, stat, list and delete a tree" {
    const allocator = testing.allocator;
    var nonce: [8]u8 = undefined;
    platform.fillRandom(&nonce);
    const root = try std.fmt.allocPrint(allocator, "tmp/platform-test-{x}", .{std.mem.readInt(u64, &nonce, .little)});
    defer allocator.free(root);
    const file = try std.fmt.allocPrint(allocator, "{s}/a/b.txt", .{root});
    defer allocator.free(file);
    const dir = try std.fmt.allocPrint(allocator, "{s}/a", .{root});
    defer allocator.free(dir);

    try platform.makeDirectoryPath(platform.Str.from(dir));
    defer platform.deleteTree(platform.Str.from(root)) catch {};
    try platform.writeFileAtomic(platform.Str.from(file), platform.Bytes.from("hello"));
    const bytes = try platform.readFile(allocator, platform.Str.from(file), 1024);
    defer allocator.free(bytes);
    try testing.expectEqualStrings("hello", bytes);
    const info = try platform.fileInfo(platform.Str.from(file));
    try testing.expectEqual(@as(u64, 5), info.size);
    try testing.expectEqual(platform.FileKind.file, info.kind);
    const entries = try platform.listDirectory(allocator, platform.Str.from(dir));
    defer {
        for (entries) |entry| allocator.free(entry.name.slice());
        allocator.free(entries);
    }
    try testing.expectEqual(@as(usize, 1), entries.len);
    try testing.expectEqualStrings("b.txt", entries[0].name.slice());
    try testing.expectError(error.NotFound, platform.fileInfo(platform.Str.from("tmp/platform-test-does-not-exist")));
    try platform.deleteTree(platform.Str.from(root));
    try testing.expectError(error.NotFound, platform.fileInfo(platform.Str.from(file)));
}

fn ignoreEvent(context: ?*anyopaque, event: *const platform.PlatformEvent) callconv(.c) void {
    _ = .{ context, event };
}

const no_events: platform.EventSink = .{ .context = null, .post = ignoreEvent };

test "the storage engine: ordered keys, snapshot reads, commit and abort" {
    const allocator = testing.allocator;
    const browser = try platform.createBrowserPlatform(allocator, &.{}, no_events);
    defer platform.destroyBrowserPlatform(browser);
    const store = try platform.openStore(browser, platform.Str.from("db"), .{});
    defer platform.closeStore(store);

    const write = try platform.beginTransaction(store, .write);
    try platform.storePut(write, platform.Bytes.from("b"), platform.Bytes.from("2"));
    try platform.storePut(write, platform.Bytes.from("a"), platform.Bytes.from("1"));
    try platform.storePut(write, platform.Bytes.from("\xff"), platform.Bytes.from("3"));
    // One writer at a time.
    try testing.expectError(error.Conflict, platform.beginTransaction(store, .write));
    // A reader started now does not see uncommitted writes.
    const before = try platform.beginTransaction(store, .read);
    try testing.expectEqual(@as(?[]u8, null), try platform.storeGet(before, allocator, platform.Bytes.from("a")));
    platform.abortTransaction(before);
    try platform.commitTransaction(write);

    // Ended before deleteStore below, which frees the store this transaction
    // points into (a deferred abort ran after it: a use-after-free that
    // Zig 0.17's std.testing.allocator, a SafeAllocator, turns into a fault).
    const read = try platform.beginTransaction(store, .read);
    var read_open = true;
    defer if (read_open) platform.abortTransaction(read);
    const value = (try platform.storeGet(read, allocator, platform.Bytes.from("a"))).?;
    defer allocator.free(value);
    try testing.expectEqualStrings("1", value);

    // Unsigned byte order, both directions, and an open bound.
    for ([_]platform.CursorDirection{ .forward, .reverse }) |direction| {
        const cursor = try platform.openCursor(read, .{ .lower = platform.Bytes.from("a"), .has_lower = true, .lower_open = true }, direction);
        defer platform.closeCursor(cursor);
        var keys: [2][]const u8 = undefined;
        for (&keys) |*key| {
            const pair = (try platform.cursorNext(cursor, allocator)).?;
            defer allocator.free(pair.value.slice());
            key.* = pair.key.slice();
        }
        defer for (keys) |key| allocator.free(key);
        try testing.expectEqual(@as(?platform.KeyValue, null), try platform.cursorNext(cursor, allocator));
        const expected: [2][]const u8 = if (direction == .forward) .{ "b", "\xff" } else .{ "\xff", "b" };
        try testing.expectEqualStrings(expected[0], keys[0]);
        try testing.expectEqualStrings(expected[1], keys[1]);
    }

    platform.abortTransaction(read);
    read_open = false;

    const aborted = try platform.beginTransaction(store, .write);
    try platform.storeDeleteRange(aborted, .all);
    platform.abortTransaction(aborted);
    try testing.expect(try platform.storeSize(store) > 0);
    try platform.deleteStore(browser, platform.Str.from("db"));
    try testing.expectError(error.NotFound, platform.deleteStore(browser, platform.Str.from("db")));
}

test "the event-loop port: a wait ends at its deadline and on a wake" {
    const allocator = testing.allocator;
    const browser = try platform.createBrowserPlatform(allocator, &.{}, no_events);
    defer platform.destroyBrowserPlatform(browser);
    const port = try platform.createEventLoopPort(allocator, browser);
    defer platform.destroyEventLoopPort(port);
    try testing.expect(!platform.pollEventLoopPort(port));
    const start = platform.monotonicNow().ns;
    platform.waitEventLoopPort(port, .{ .ns = start + 2 * std.time.ns_per_ms });
    // A wake that came before the wait still ends it promptly (spurious
    // returns are allowed; the deadline bounds the rest).
    platform.wakeEventLoopPort(port);
    platform.waitEventLoopPort(port, .{ .ns = platform.monotonicNow().ns + 5 * std.time.ns_per_s });
    try testing.expect(platform.monotonicNow().ns - start < 5 * std.time.ns_per_s);
}

test "crypto primitives: SHA-256 and HMAC known answers" {
    const allocator = testing.allocator;
    const sha = try platform.digest(allocator, .sha256, platform.Bytes.from("abc"));
    defer allocator.free(sha);
    var hex: [64]u8 = undefined;
    _ = try std.fmt.bufPrint(&hex, "{x}", .{sha});
    try testing.expectEqualStrings("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", &hex);
    // RFC 4231 test case 2.
    const mac = try platform.hmacSign(allocator, .sha256, platform.Bytes.from("Jefe"), platform.Bytes.from("what do ya want for nothing?"));
    defer allocator.free(mac);
    _ = try std.fmt.bufPrint(&hex, "{x}", .{mac});
    try testing.expectEqualStrings("5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843", &hex);
    try testing.expect(platform.hmacVerify(.sha256, platform.Bytes.from("Jefe"), platform.Bytes.from(mac), platform.Bytes.from("what do ya want for nothing?")));
}

fn keepUnit(context: *anyopaque, value: *const platform.Unit) callconv(.c) void {
    _ = value;
    const flag: *u8 = @ptrCast(context);
    flag.* = 1;
}

fn dropped(context: *anyopaque) callconv(.c) void {
    const flag: *u8 = @ptrCast(context);
    flag.* = 2;
}

const ReadBack = struct {
    text: [16]u8 = undefined,
    len: usize = 0,
    /// How many items the read delivered (0: an empty clipboard).
    items: usize = 0,
    outcome: u8 = 0,

    fn deliver(context: *anyopaque, items: *const platform.ClipboardItems) callconv(.c) void {
        const self: *ReadBack = @ptrCast(@alignCast(context));
        self.outcome = 1;
        self.items = items.len;
        if (items.len == 0 or items.ptr[0].len == 0) return;
        const data = items.ptr[0].ptr[0].data.slice();
        const kept = @min(data.len, self.text.len);
        @memcpy(self.text[0..kept], data[0..kept]);
        self.len = kept;
    }

    fn drop(context: *anyopaque) callconv(.c) void {
        const self: *ReadBack = @ptrCast(@alignCast(context));
        self.outcome = 2;
    }
};

test "the clipboard, where the platform has one, round-trips through a Reply" {
    if (platform.capabilities.clipboard != .unsupported) {
        const allocator = testing.allocator;
        const browser = try platform.createBrowserPlatform(allocator, &.{}, no_events);
        defer platform.destroyBrowserPlatform(browser);
        const requester: platform.Requester = .{ .request_id = 1, .tab = 1, .frame = 1, .origin = .{}, .top_level_origin = .{}, .secure_context = true, .transient_activation = true };
        const representations = [_]platform.ClipboardRepresentation{.{ .mime_type = platform.Str.from("text/plain"), .data = platform.Bytes.from("copied") }};
        const item = [_]platform.ClipboardEntry{.{ .ptr = &representations, .len = 1 }};
        var written: u8 = 0;
        platform.writeClipboard(browser, &requester, &.{ .ptr = &item, .len = 1 }, .{ .context = &written, .deliver = keepUnit, .drop = dropped });
        try testing.expectEqual(@as(u8, 1), written);
        var back: ReadBack = .{};
        platform.readClipboard(browser, &requester, &.{platform.Str.from("text/plain")}, .{ .context = &back, .deliver = ReadBack.deliver, .drop = ReadBack.drop });
        try testing.expectEqual(@as(u8, 1), back.outcome);
        try testing.expectEqualStrings("copied", back.text[0..back.len]);
    } else {
        // Clipboard API: read and write reject with NotAllowedError - nothing
        // to call.
        try testing.expect(true);
    }
}

/// Whether -Dplatform-without names `capability` in this build.
fn compiledOut(comptime capability: []const u8) bool {
    return for (platform_options.platform_without) |name| {
        if (std.mem.eql(u8, name, capability)) break true;
    } else false;
}

const clipboard_requester: platform.Requester = .{ .request_id = 1, .tab = 1, .frame = 1, .origin = .{}, .top_level_origin = .{}, .secure_context = true, .transient_activation = true };

fn writeClipboardText(browser: *platform.BrowserPlatform, text: []const u8) !void {
    const representations = [_]platform.ClipboardRepresentation{.{ .mime_type = platform.Str.from("text/plain"), .data = platform.Bytes.from(text) }};
    const item = [_]platform.ClipboardEntry{.{ .ptr = &representations, .len = 1 }};
    var written: u8 = 0;
    platform.writeClipboard(browser, &clipboard_requester, &.{ .ptr = &item, .len = 1 }, .{ .context = &written, .deliver = keepUnit, .drop = dropped });
    try testing.expectEqual(@as(u8, 1), written);
}

fn readClipboardText(browser: *platform.BrowserPlatform) !ReadBack {
    var back: ReadBack = .{};
    platform.readClipboard(browser, &clipboard_requester, &.{platform.Str.from("text/plain")}, .{ .context = &back, .deliver = ReadBack.deliver, .drop = ReadBack.drop });
    try testing.expectEqual(@as(u8, 1), back.outcome);
    return back;
}

// The user's ruling D2 (2026-11-09): the production platforms, darwin and
// linux, answer the Clipboard API from an in-memory clipboard per Browser
// (kit/memory_clipboard), as the testing platform does - headless Chrome's
// own: components/headless/clipboard/headless_clipboard.cc, a
// ui::ClipboardNonBacked that headless/lib/browser/
// headless_browser_main_parts.cc installs. Every built-in platform this file
// is bound to declares it `.emulated` unless -Dplatform-without=clipboard.
test "every built-in platform has the in-memory clipboard unless it is compiled out" {
    const expected: platform.Support = if (comptime compiledOut("clipboard")) .unsupported else .emulated;
    try testing.expectEqual(expected, platform.capabilities.clipboard);
}

test "the in-memory clipboard is per Browser: two Browsers do not share it" {
    if (platform.capabilities.clipboard != .emulated) {
        // Only compiled out may a built-in platform lack it (pinned above).
        try testing.expect(comptime compiledOut("clipboard"));
    } else {
        const allocator = testing.allocator;
        const first = try platform.createBrowserPlatform(allocator, &.{}, no_events);
        defer platform.destroyBrowserPlatform(first);
        const second = try platform.createBrowserPlatform(allocator, &.{}, no_events);
        defer platform.destroyBrowserPlatform(second);

        // A fresh Browser's clipboard is empty.
        try testing.expectEqual(@as(usize, 0), (try readClipboardText(first)).items);

        try writeClipboardText(first, "first");
        // What one Browser copies, the other does not see...
        try testing.expectEqual(@as(usize, 0), (try readClipboardText(second)).items);
        // ...and the other's copy does not replace it.
        try writeClipboardText(second, "second");
        const from_first = try readClipboardText(first);
        try testing.expectEqual(@as(usize, 1), from_first.items);
        try testing.expectEqualStrings("first", from_first.text[0..from_first.len]);
        const from_second = try readClipboardText(second);
        try testing.expectEqual(@as(usize, 1), from_second.items);
        try testing.expectEqualStrings("second", from_second.text[0..from_second.len]);
    }
}

/// A read's provenance (lane clip1, [ruling clip1-1] R11): the origin that
/// wrote the contents and the clipboard change count.
const Provenance = struct {
    origin: [64]u8 = undefined,
    origin_len: usize = 0,
    change_count: u64 = 0,
    outcome: u8 = 0,

    fn deliver(context: *anyopaque, items: *const platform.ClipboardItems) callconv(.c) void {
        const self: *Provenance = @ptrCast(@alignCast(context));
        self.outcome = 1;
        const origin = items.origin.slice();
        self.origin_len = @min(origin.len, self.origin.len);
        @memcpy(self.origin[0..self.origin_len], origin[0..self.origin_len]);
        self.change_count = items.change_count;
    }

    fn drop(context: *anyopaque) callconv(.c) void {
        const self: *Provenance = @ptrCast(@alignCast(context));
        self.outcome = 2;
    }

    fn of(browser: *platform.BrowserPlatform) !Provenance {
        var back: Provenance = .{};
        platform.readClipboard(browser, &clipboard_requester, &.{}, .{ .context = &back, .deliver = deliver, .drop = drop });
        try testing.expectEqual(@as(u8, 1), back.outcome);
        return back;
    }
};

// Clipboard API 4 "the system clipboard has a clipboard change count, which
// changes each time the system clipboard data is modified" (getType's stale
// check, 7.2.3 step 8.1.1), and the origin a read is told so it can tell
// same-origin data from another's - Gecko's data principal
// (widget/nsBaseClipboard.cpp GetDataSnapshot), WebKit's
// PasteboardCustomData origin (UIProcess/mac/WebViewImpl.mm
// requestDOMPasteAccess).
test "a clipboard read names the origin that wrote the contents and a change count every write moves" {
    if (platform.capabilities.clipboard == .unsupported) {
        try testing.expect(comptime compiledOut("clipboard"));
    } else {
        const allocator = testing.allocator;
        const browser = try platform.createBrowserPlatform(allocator, &.{}, no_events);
        defer platform.destroyBrowserPlatform(browser);
        const empty = try Provenance.of(browser);
        try testing.expectEqual(@as(usize, 0), empty.origin_len);

        const representations = [_]platform.ClipboardRepresentation{.{ .mime_type = platform.Str.from("text/plain"), .data = platform.Bytes.from("a") }};
        const item = [_]platform.ClipboardEntry{.{ .ptr = &representations, .len = 1 }};
        var writer = clipboard_requester;
        writer.origin = platform.Str.from("https://writer.test");
        var written: u8 = 0;
        platform.writeClipboard(browser, &writer, &.{ .ptr = &item, .len = 1 }, .{ .context = &written, .deliver = keepUnit, .drop = dropped });
        try testing.expectEqual(@as(u8, 1), written);
        const first = try Provenance.of(browser);
        try testing.expectEqualStrings("https://writer.test", first.origin[0..first.origin_len]);
        try testing.expect(first.change_count != empty.change_count);
        // A read changes nothing.
        try testing.expectEqual(first.change_count, (try Provenance.of(browser)).change_count);

        // Another write, from another origin, moves the count again.
        writer.origin = platform.Str.from("https://other.test");
        written = 0;
        platform.writeClipboard(browser, &writer, &.{ .ptr = &item, .len = 1 }, .{ .context = &written, .deliver = keepUnit, .drop = dropped });
        try testing.expectEqual(@as(u8, 1), written);
        const second = try Provenance.of(browser);
        try testing.expectEqualStrings("https://other.test", second.origin[0..second.origin_len]);
        try testing.expect(second.change_count != first.change_count);
    }
}

// The user's ruling D1 (2026-11-09), and the architecture of 21:09 UTC: "our
// default platform for running wpt should get its own implementation of these
// things ... The platform itself that is compiled in will decide if these
// features are built within the platform or dynamically link out to existing
// capabilities on the platform." Every built-in platform - darwin and linux,
// which Crane's own browser and the production WPT runner compile in, and
// testing - decodes PNG, BMP, GIF, JPEG and SVG with the kit's built-in
// decoders (kit/image_decoding) unless -Dplatform-without=image_decoding.
test "every built-in platform decodes images unless image_decoding is compiled out" {
    const expected: platform.Support = if (comptime compiledOut("image_decoding")) .unsupported else .native;
    try testing.expectEqual(expected, platform.capabilities.image_decoding);
}

// HTML 4.12.5.5 "User agents must support PNG": every built-in platform
// encodes it with kit/image_encoding unless -Dplatform-without=image_encoding
// (the integrator, 2026-11-12, D1's pattern), and its file decodes back
// through the bound platform's own decoder.
test "every built-in platform encodes PNG unless image_encoding is compiled out" {
    const expected: platform.Support = if (comptime compiledOut("image_encoding")) .unsupported else .native;
    try testing.expectEqual(expected, platform.capabilities.image_encoding);
    if (platform.capabilities.image_encoding == .unsupported) return;
    try testing.expect(platform.imageEncodingMimeTypeSupported(platform.Str.from("image/png")));
    try testing.expect(!platform.imageEncodingMimeTypeSupported(platform.Str.from("image/x-unknown")));
    const pixels = [_]u8{ 255, 0, 0, 255, 0, 255, 0, 128 };
    const file = try platform.encodeImage(testing.allocator, platform.Str.from("image/png"), .{ .width = 2, .height = 1, .pixels = platform.Bytes.from(&pixels) }, -1);
    defer testing.allocator.free(file.slice());
    try testing.expect(std.mem.startsWith(u8, file.slice(), "\x89PNG\r\n\x1a\n"));
    if (platform.capabilities.image_decoding == .unsupported) return;
    const image = try platform.decodeImage(testing.allocator, platform.Str.from("image/png"), file, image_limits);
    defer testing.allocator.free(image.pixels.slice());
    try testing.expectEqualSlices(u8, &pixels, image.pixels.slice());
}

const image_limits: platform.ImageLimits = .{ .max_dimension = 4096, .max_pixels = 4096 * 4096 };

fn expectDecodes(essence: []const u8, bytes: []const u8, width: u32, height: u32) !void {
    const image = try platform.decodeImage(testing.allocator, platform.Str.from(essence), platform.Bytes.from(bytes), image_limits);
    defer testing.allocator.free(image.pixels.slice());
    try testing.expectEqual(width, image.width);
    try testing.expectEqual(height, image.height);
    try testing.expectEqual(@as(usize, width) * height * 4, image.pixels.slice().len);
    try testing.expect(!image.empty);
    // The header alone gives the same size (decodeImageMetadata,
    // [ruling imgdecode1-1]).
    const header = try platform.decodeImageMetadata(platform.Str.from(essence), platform.Bytes.from(bytes), image_limits);
    try testing.expectEqual(width, header.width);
    try testing.expectEqual(height, header.height);
}

test "image decoding: PNG, JPEG, GIF, BMP and SVG decode through the bound platform, which says which types it takes" {
    if (platform.capabilities.image_decoding == .unsupported) {
        // Only compiled out may a built-in platform lack it (pinned above).
        try testing.expect(comptime compiledOut("image_decoding"));
    } else {
        const allocator = testing.allocator;
        for ([_][]const u8{ "image/png", "image/apng", "image/jpeg", "image/gif", "image/bmp", "image/x-bmp", "image/x-ms-bmp", "image/svg+xml" }) |essence| {
            try testing.expect(platform.imageMimeTypeSupported(platform.Str.from(essence)));
        }
        try testing.expect(!platform.imageMimeTypeSupported(platform.Str.from("image/x-unknown")));
        try testing.expect(!platform.imageMimeTypeSupported(platform.Str.from("text/plain")));

        // Read from the repository root (build.zig sets this run's cwd).
        const Case = struct { essence: []const u8, path: []const u8, width: u32, height: u32 };
        const cases = [_]Case{
            .{ .essence = "image/png", .path = "tests/wpt/images/green.png", .width = 100, .height = 50 },
            .{ .essence = "image/jpeg", .path = "tests/wpt/html/semantics/embedded-content/the-img-element/3.jpg", .width = 650, .height = 470 },
            .{ .essence = "image/gif", .path = "tests/wpt/images/anim-gr.gif", .width = 100, .height = 50 },
            .{ .essence = "image/bmp", .path = "tests/platform/fixtures/image-py-28.bmp", .width = 28, .height = 28 },
        };
        for (cases) |case| {
            const bytes = try platform.readFile(allocator, platform.Str.from(case.path), 1 << 22);
            defer allocator.free(bytes);
            try expectDecodes(case.essence, bytes, case.width, case.height);
        }
        try expectDecodes("image/svg+xml", "<svg xmlns='http://www.w3.org/2000/svg' width='2' height='2'><rect width='2' height='2'/></svg>", 2, 2);
        // A type it does not take is UnsupportedFormat: the image is broken.
        try testing.expectError(error.UnsupportedFormat, platform.decodeImage(allocator, platform.Str.from("image/x-unknown"), platform.Bytes.from("bytes"), image_limits));
        try testing.expectError(error.UnsupportedFormat, platform.decodeImageMetadata(platform.Str.from("image/x-unknown"), platform.Bytes.from("bytes"), image_limits));
    }
}

// D3 (the user, 2026-11-09 22:21 UTC): geometry is a READ on whatever
// rendering engine the compiled-in platform plugs in (6.9: layoutBox,
// clientRects, hitTest, isRendered, forceLayout, invalidateLayout). Crane
// never computes a box itself, so the protocol has no operation that sizes a
// box from facts Crane hands over - decision 19b's replacedElementBox and its
// ReplacedElementFacts are gone. Every built-in platform plugs in the HTML
// headless renderer's approximate layout (kit/html_layout, GitHub #511),
// which reads Crane's tree through the LayoutSource Crane hands it.
test "the protocol has no replaced-element box: geometry is only read from a renderer" {
    try testing.expect(!@hasDecl(platform, "replacedElementBox"));
    try testing.expect(!@hasDecl(platform, "ReplacedElementFacts"));
    try testing.expect(!@hasDecl(platform.adapter, "replacedElementBox"));
}

/// A two-node page for the layout conformance test: a document (1) whose
/// root element (2) is a block 30px high.
const TwoNodeSource = struct {
    fn children(context: ?*anyopaque, node: platform.LayoutNode, out: [*]platform.LayoutNode, capacity: u32) callconv(.c) u32 {
        _ = context;
        if (node.id != 1) return 0;
        if (capacity > 0) out[0] = .{ .id = 2 };
        return 1;
    }
    fn kind(context: ?*anyopaque, node: platform.LayoutNode) callconv(.c) platform.LayoutNodeKind {
        _ = context;
        return switch (node.id) {
            1 => .document,
            2 => .element,
            else => .none,
        };
    }
    fn text(context: ?*anyopaque, node: platform.LayoutNode) callconv(.c) platform.Str {
        _ = .{ context, node };
        return .empty;
    }
    fn name(context: ?*anyopaque, node: platform.LayoutNode, namespace: *platform.LayoutNamespace) callconv(.c) platform.Str {
        _ = .{ context, node };
        namespace.* = .html;
        return platform.Str.from("html");
    }
    fn attribute(context: ?*anyopaque, node: platform.LayoutNode, attribute_name: platform.Str, present: *bool) callconv(.c) platform.Str {
        _ = .{ context, node, attribute_name };
        present.* = false;
        return .empty;
    }
    fn style(context: ?*anyopaque, node: platform.LayoutNode, out: *platform.LayoutStyle) callconv(.c) bool {
        _ = context;
        if (node.id != 2) return false;
        out.display = .{ .outer = .block };
        out.height = platform.LayoutLength.fixed(30);
        return true;
    }
    fn naturalSize(context: ?*anyopaque, node: platform.LayoutNode) callconv(.c) platform.NaturalSize {
        _ = .{ context, node };
        return .{};
    }
    fn viewportSize(context: ?*anyopaque, node: platform.LayoutNode) callconv(.c) platform.Size {
        _ = .{ context, node };
        return .{ .width = 800, .height = 600 };
    }
    fn quirksMode(context: ?*anyopaque, node: platform.LayoutNode) callconv(.c) platform.QuirksMode {
        _ = .{ context, node };
        return .no_quirks;
    }
    fn revision(context: ?*anyopaque, node: platform.LayoutNode, out: *platform.LayoutRevision) callconv(.c) void {
        _ = .{ context, node };
        out.* = .{ .tree = 1, .document = 1 };
    }
    fn parent(context: ?*anyopaque, node: platform.LayoutNode) callconv(.c) platform.LayoutNode {
        _ = context;
        return .{ .id = node.id -| 1 };
    }
    const source: platform.LayoutSource = .{
        .children = children,
        .kind = kind,
        .text = text,
        .name = name,
        .attribute = attribute,
        .style = style,
        .naturalSize = naturalSize,
        .viewportSize = viewportSize,
        .quirksMode = quirksMode,
        .revision = revision,
        .parent = parent,
    };
};

test "every built-in platform lays out through the source it is handed: the HTML headless renderer's layout" {
    if (platform.capabilities.layout == .unsupported) return error.SkipZigTest;
    try testing.expectEqual(platform.Support.emulated, platform.capabilities.layout);
    const allocator = testing.allocator;
    const browser = try platform.createBrowserPlatform(allocator, &.{}, no_events);
    defer platform.destroyBrowserPlatform(browser);
    const document: platform.LayoutNode = .{ .id = 1 };
    const root: platform.LayoutNode = .{ .id = 2 };
    // No source yet: nothing has a box.
    try testing.expectEqual(@as(?platform.BoxMetrics, null), platform.adapter.layoutBox(browser, document, root));
    platform.adapter.setLayoutSource(browser, TwoNodeSource.source);
    platform.adapter.forceLayout(browser, document);
    const box = platform.adapter.layoutBox(browser, document, root) orelse return error.NoBox;
    try testing.expectEqual(@as(f64, 800), box.offset.width);
    try testing.expectEqual(@as(f64, 30), box.offset.height);
    const rects = try platform.adapter.clientRects(browser, document, root, allocator);
    defer allocator.free(rects);
    try testing.expectEqual(@as(usize, 1), rects.len);
    const hits = try platform.adapter.hitTest(browser, document, .{ .x = 5, .y = 5 }, allocator);
    defer allocator.free(hits);
    try testing.expectEqual(@as(usize, 1), hits.len);
    try testing.expectEqual(@as(u64, 2), hits[0].id);
    try testing.expect(platform.adapter.isRendered(browser, document, root));
    try testing.expect(!platform.adapter.isRendered(browser, document, .{ .id = 3 }));
    try testing.expect((try platform.adapter.renderedText(browser, document, root, allocator)) == null);
    platform.adapter.invalidateLayout(browser, document, root, .attribute, .none);
    // The document's end: its layout goes; a later read lays out afresh.
    platform.adapter.discardLayout(browser, document);
    try testing.expect(platform.adapter.layoutBox(browser, document, root) != null);
}

// ---------------------------------------------------------------------------
// 6.1 releaseFreeMemory and 6.4 detachThread: the allocator's free memory
// goes back to the OS, on a thread started for it (lane idle1)
// ---------------------------------------------------------------------------

test "releaseFreeMemory answers at both levels on every platform" {
    // What it returns depends on the allocator and on what the process
    // freed; that it can be asked, from any thread and with nothing to
    // return, does not.
    _ = platform.releaseFreeMemory(.idle);
    _ = platform.releaseFreeMemory(.pressure);
    const Other = struct {
        fn ask(returned: *usize) void {
            returned.* = platform.releaseFreeMemory(.idle);
        }
    };
    var returned: usize = std.math.maxInt(usize);
    const thread = try std.Thread.spawn(.{}, Other.ask, .{&returned});
    thread.join();
    try testing.expect(returned != std.math.maxInt(usize));
}

test "detachThread: a detached thread runs to its end by itself, on a thread of its own, and is never joined" {
    // As the engine starts a release of the allocator's free memory: spawn,
    // detach, and hear of the end through what the thread writes.
    const Run = struct {
        ended: std.atomic.Value(bool) = .init(false),
        ran_on: std.atomic.Value(u64) = .init(0),
        returned: std.atomic.Value(usize) = .init(std.math.maxInt(usize)),

        fn entry(context: ?*anyopaque) callconv(.c) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            self.returned.store(platform.releaseFreeMemory(.idle), .release);
            self.ran_on.store(std.Thread.getCurrentId(), .release);
            // Last: after it the test's frame may go.
            self.ended.store(true, .release);
        }
    };
    // Several, one after another and two at once: each ends by itself.
    var runs: [4]Run = @splat(.{});
    for (&runs, 0..) |*run, i| {
        const thread = try platform.spawnThread(.{ .name = .from("detached") }, Run.entry, run);
        platform.detachThread(thread);
        if (i % 2 == 0) continue;
        for (runs[i - 1 .. i + 1]) |*pair| {
            var waited_us: u64 = 0;
            while (!pair.ended.load(.acquire)) : (waited_us += 100) {
                if (waited_us > 20 * std.time.us_per_s) return error.DetachedThreadNeverEnded;
                platform.sleepThread(100 * std.time.ns_per_us);
            }
        }
    }
    for (&runs) |*run| {
        try testing.expect(run.ended.load(.acquire));
        try testing.expect(run.ran_on.load(.acquire) != std.Thread.getCurrentId());
        try testing.expect(run.returned.load(.acquire) != std.math.maxInt(usize));
    }
}

test "releaseFreeMemory on glibc returns the free blocks between live ones, which no malloc threshold reaches" {
    const builtin = @import("builtin");
    // The built-in platforms share kit/posix's implementation. Not under
    // ThreadSanitizer, whose own allocator serves malloc there.
    if (comptime !(builtin.os.tag == .linux and builtin.abi.isGnu()) or builtin.sanitize_thread) return error.SkipZigTest;
    if (comptime platform.capabilities.resident_memory == .unsupported) return error.SkipZigTest;

    // 4,000 blocks of 64 KiB - below any mmap threshold glibc can have (its
    // floor is 128 KiB), so each is cut from a heap - written, so that their
    // pages are resident.
    const block_size = 64 * 1024;
    const count = 4000;
    const keep_every = 64;
    const blocks = try testing.allocator.alloc(?[*]u8, count);
    defer testing.allocator.free(blocks);
    @memset(blocks, null);
    defer for (blocks) |block| std.c.free(block);
    for (blocks) |*slot| {
        const block: [*]u8 = @ptrCast(std.c.malloc(block_size) orelse return error.OutOfMemory);
        @memset(block[0..block_size], 0x5a);
        slot.* = block;
    }
    // All but every 64th freed: each freed run lies between two live blocks,
    // nothing is at the heap's top, and the frees return nothing.
    var freed: usize = 0;
    for (blocks, 0..) |*slot, i| {
        if (i % keep_every == 0) continue;
        std.c.free(slot.*);
        slot.* = null;
        freed += block_size;
    }
    const before = (platform.residentMemory() orelse return error.NoResidentMemoryReading).resident_bytes;

    const returned = platform.releaseFreeMemory(.idle);

    const after = (platform.residentMemory() orelse return error.NoResidentMemoryReading).resident_bytes;
    // 246 MiB were freed: at least half of it left the process, and the
    // operation says so.
    try testing.expect(before >= after + freed / 2);
    try testing.expect(returned >= freed / 2);
    // Nothing more to return: a second call returns (next to) nothing.
    try testing.expect(platform.releaseFreeMemory(.idle) < freed / 8);
}

test "currentThreadToken (6.4): non-zero, stable on the same thread, and distinct on a spawned thread" {
    const main_tok = platform.currentThreadToken();
    try testing.expect(main_tok != 0);
    // Stable across repeated calls and sleeps (potential core migrations).
    for (0..8) |_| {
        try testing.expectEqual(main_tok, platform.currentThreadToken());
        platform.sleepThread(50 * std.time.ns_per_us);
    }
    const Child = struct {
        token: std.atomic.Value(usize) = .init(0),
        token2: std.atomic.Value(usize) = .init(0),
        fn entry(context: ?*anyopaque) callconv(.c) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            self.token.store(platform.currentThreadToken(), .release);
            platform.sleepThread(100 * std.time.ns_per_us);
            self.token2.store(platform.currentThreadToken(), .release);
        }
    };
    var child: Child = .{};
    const thread = try platform.spawnThread(.{ .name = .from("tok-test") }, Child.entry, &child);
    platform.joinThread(thread);
    const child_tok = child.token.load(.acquire);
    const child_tok2 = child.token2.load(.acquire);
    try testing.expect(child_tok != 0);
    try testing.expectEqual(child_tok, child_tok2);
    try testing.expect(child_tok != main_tok);
}
