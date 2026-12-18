//! The global's and the Document's read paths never call back into Crane for
//! an ordinary read (GitHub #556, #559; lane docfast1).
//!
//! - #556: `document`, `window`, `self` and `frames` are accessors of the
//!   global object, and V8 never caches an API getter on the global (its
//!   holder has dictionary properties: LoadIC::ComputeHandler answers the
//!   slow stub), so every read ran the getter. They are cached accessors now,
//!   as Blink's [CachedAccessor=kWindowDocument] and [CachedAccessor=
//!   kWindowProxy] and Gecko's [StoreInSlot] are: V8 reads the value the
//!   realm keeps on its global, and the getter runs only for a call with a
//!   receiver of its own (`Object.getOwnPropertyDescriptor(window,
//!   "document").get.call(window)`).
//! - #559: Document's [LegacyOverrideBuiltIns] named interceptor was a
//!   masking one, run before EVERY property read of a document -
//!   `document.body`, `document.getElementById` - and V8 then finished the
//!   read on its generic path. It is a non-masking one now, consulted only for
//!   a name neither the document nor its prototype chain has; a named item
//!   that shadows a built-in is an own property of the document's wrapper.
//!
//! Each case counts, through the adapter's diagnostics counters (Debug
//! builds count; a release build reads 0), the calls a loop of reads made,
//! and asserts the count also moves where the call must happen: a fast path
//! that only skips work needs a test that it engaged
//! (docs/lessons/testing-a-fast-reject-that-only-skips-work-needs-a-test-that-it-engaged.md).
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const browser_mod = @import("browser");

const Browser = browser_mod.Browser;

const page_url = "http://docfast1.test/page.html";
const page =
    \\<!doctype html><title>read paths</title><body><div id=a></div>
    \\<form name=namedform></form><img name=cookie>
;

const Fixture = struct {
    browser: *Browser,
    page: u64,

    fn start() !Fixture {
        const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
        errdefer browser.deinit();
        try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
        const context = browser.current_context orelse return error.NoPage;
        try context.loadHTML(page, .{ .base_url = page_url });
        return .{ .browser = browser, .page = browser.hostTraversableId() orelse return error.NoPage };
    }

    fn stop(self: *Fixture) void {
        self.browser.deinit();
    }

    fn realm(self: *Fixture) !runtime.Context {
        return self.browser.traversableRealm(self.page) orelse error.NoRealm;
    }

    /// Run `source` in the page, which must answer "ok".
    fn expectOk(self: *Fixture, source: []const u8) !void {
        const answer = try engine.evaluateClassicScriptToString(try self.realm(), .{ .utf8 = source }, "", null, testing.allocator, .{ .report = ignoreReport });
        defer testing.allocator.free(answer);
        try testing.expectEqualStrings("ok", answer);
    }

    /// The adapter's diagnostics counter `name`, read in the page's realm.
    fn counter(self: *Fixture, comptime name: []const u8) !i64 {
        const Read = struct {
            value: i64 = -1,
            fn steps(data: ?*anyopaque) void {
                const read: *@This() = @ptrCast(@alignCast(data.?));
                const counters = engine.diagnosticCounters(testing.allocator) catch return;
                defer testing.allocator.free(counters);
                for (counters) |c| if (std.mem.eql(u8, c.name, name)) {
                    read.value = c.value;
                };
            }
        };
        var read: Read = .{};
        try engine.runInRealm(try self.realm(), Read.steps, &read);
        if (read.value < 0) return error.NoSuchCounter;
        return read.value;
    }
};

fn ignoreReport(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

const counts = builtin.mode == .debug;

test "a built-in read of a document never reaches its named interceptor; a miss and a named item do" {
    if (!counts) return error.SkipZigTest;
    var fixture = try Fixture.start();
    defer fixture.stop();
    const before = try fixture.counter("document_named_interceptor_gets");
    try fixture.expectOk(
        \\let k = 0;
        \\for (let i = 0; i < 100; i++) {
        \\  if (document.body) k++;
        \\  if (document.getElementById('a')) k++;
        \\  if (typeof document.title === 'string') k++;
        \\  if (document.createElement) k++;
        \\}
        \\k === 400 ? 'ok' : 'k=' + k
    );
    const after_builtins = try fixture.counter("document_named_interceptor_gets");
    try testing.expectEqual(before, after_builtins);
    // A name the document's prototype chain does not have: the interceptor
    // answers it (a named item) or passes it on (a miss).
    try fixture.expectOk(
        \\document.namedform instanceof HTMLFormElement && document.notNamed === undefined ? 'ok' : 'wrong'
    );
    try testing.expect(try fixture.counter("document_named_interceptor_gets") >= after_builtins + 2);
}

test "document, window, self and frames are read without their getters; a call of a getter runs it" {
    if (!counts) return error.SkipZigTest;
    var fixture = try Fixture.start();
    defer fixture.stop();
    const before = try fixture.counter("window_cached_getter_calls");
    try fixture.expectOk(
        \\let k = 0;
        \\for (let i = 0; i < 100; i++) {
        \\  if (document) k++;
        \\  if (window === self) k++;
        \\  if (frames === globalThis) k++;
        \\  if (window.document === document) k++;
        \\}
        \\k === 400 ? 'ok' : 'k=' + k
    );
    const after_reads = try fixture.counter("window_cached_getter_calls");
    try testing.expectEqual(before, after_reads);
    try fixture.expectOk(
        \\const get = Object.getOwnPropertyDescriptor(window, 'document').get;
        \\get.call(window) === document && Object.getOwnPropertyDescriptor(window, 'self').get.call(window) === window ? 'ok' : 'wrong'
    );
    try testing.expectEqual(after_reads + 2, try fixture.counter("window_cached_getter_calls"));
}

test "a named item that shadows a built-in is read without the named interceptor" {
    if (!counts) return error.SkipZigTest;
    var fixture = try Fixture.start();
    defer fixture.stop();
    const before = try fixture.counter("document_named_interceptor_gets");
    // <img name=cookie>: [LegacyOverrideBuiltIns] makes document.cookie the
    // image (HTML 3.1.7), an own property of the document.
    try fixture.expectOk(
        \\let k = 0;
        \\for (let i = 0; i < 100; i++) if (document.cookie instanceof HTMLImageElement) k++;
        \\k === 100 && Object.prototype.hasOwnProperty.call(document, 'cookie') ? 'ok' : 'k=' + k
    );
    try testing.expectEqual(before, try fixture.counter("document_named_interceptor_gets"));
}
