//! A platform object a call has already converted - a dictionary member, a
//! sequence element, an item an iterable yielded - is still that object when
//! the operation's steps use it, whatever the call's later conversions did
//! (GitHub #505, lane seq1, [ruling seq1-3]).
//!
//! WebIDL converts a call's arguments in order, a dictionary's members in
//! order and a sequence's items in order (WebIDL 3.2.18, 3.2.21 "create a
//! sequence from an iterable", 3.7.x overload resolution). Each later
//! conversion can run script - a getter, a toString, an iterator's next() -
//! and that script can drop the last JavaScript reference to an object
//! converted before it, then ask for a collection (TestUtils.gc()) or
//! allocate until the engine collects by itself. The object must outlive the
//! call: Blink keeps it by scanning the binding's stack (a raw `T*`, a
//! `HeapVector<Member<T>>`), Gecko and WebKit by owning a reference to it
//! (`OwningNonNull<T>`, `Ref<T>`). In Crane a collected wrapper's finalizer
//! tears a non-node instance down, and the binding holds what it converted
//! as a bare `*Instance` - so no finalizer may run while a DOM algorithm is
//! on the agent's stack below it.
//!
//! Every case runs twice: FORCED - the later conversion drops the object and
//! calls TestUtils.gc() - and NATURAL - it drops the object and allocates
//! until the engine has run two full collections of its own, counted by
//! `fullCollections()`, a probe of the engine's diagnostic counters. The
//! natural case checks that the collections happened, so it never passes for
//! want of one.
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const runtime = @import("runtime");
const engine = @import("engine");
const loop_settle = @import("loop_settle.zig");

const page_url = "http://seq1-gc.test/page.html";

/// The page's script: `collectByAllocating()` allocates until the engine has
/// run two full collections by itself (1 MiB ArrayBuffers, whose backing
/// stores the engine counts toward its next collection), and leaves the
/// number it saw in `collectedHere`. The bound only turns a collector that
/// never runs into a failure (`collectedHere` under 2), never a pass.
const page_html =
    \\<!doctype html><script>
    \\globalThis.collectedHere = 0;
    \\globalThis.collectByAllocating = function () {
    \\  const start = fullCollections();
    \\  let junk = null;
    \\  for (let i = 0; i < 100000 && fullCollections() < start + 2; i++) junk = [new ArrayBuffer(1 << 20), { i }];
    \\  junk = null;
    \\  collectedHere = fullCollections() - start;
    \\};
    \\</script>
;

/// The engine's full collections so far, for the page (`fullCollections()`).
fn fullCollections(_: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
    const counters = engine.diagnosticCounters(testing.allocator) catch return error.OutOfMemory;
    defer testing.allocator.free(counters);
    for (counters) |counter| {
        if (std.mem.eql(u8, counter.name, "full_gc_count")) return runtime.JSValue.fromNumber(@floatFromInt(counter.value));
    }
    return error.OperationFailed;
}

/// What the later conversion runs once it has dropped the object.
const Collection = enum {
    /// TestUtils.gc(): a collection asked for, inside the call.
    forced,
    /// Allocation until the engine has collected twice by itself.
    natural,

    fn script(self: Collection) []const u8 {
        return switch (self) {
            .forced => "TestUtils.gc();",
            .natural => "collectByAllocating();",
        };
    }

    /// Script that reads whether the collections happened: TestUtils.gc()
    /// always collects; the natural case must have seen two.
    fn happened(self: Collection) []const u8 {
        return switch (self) {
            .forced => "true",
            .natural => "collectedHere >= 2",
        };
    }
};

/// A page with the probe: `probe` is BORROWED by the realm until the
/// Browser ends, so the Page outlives `browser.deinit()`.
const Page = struct {
    browser: *browser_mod.Browser,
    probe: engine.BuiltinFunction = .{ .steps = fullCollections, .data = null },

    fn open(self: *Page) !void {
        try self.browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
        const context = self.browser.current_context orelse return error.NoPage;
        try context.loadHTML(page_html, .{ .base_url = page_url });
        try loop_settle.settle(self.browser);
        // After the load: it gave the page the realm script runs in.
        const realm = self.browser.getRealm() orelse return error.NoRealm;
        try engine.defineBuiltinFunction(realm, "fullCollections", 0, &self.probe);
    }

    /// `body` with each `$GC` replaced by `collection`'s script and each
    /// `$HAPPENED` by its check, evaluated; its string compared with
    /// `expected`.
    fn expectRun(self: *Page, comptime body: []const u8, collection: Collection, expected: []const u8) !void {
        const with_gc = try std.mem.replaceOwned(u8, testing.allocator, body, "$GC", collection.script());
        defer testing.allocator.free(with_gc);
        const source = try std.mem.replaceOwned(u8, testing.allocator, with_gc, "$HAPPENED", collection.happened());
        defer testing.allocator.free(source);
        const context = self.browser.current_context orelse return error.NoPage;
        const got = try context.evaluateScriptToString(source, testing.allocator);
        defer testing.allocator.free(got);
        try testing.expectEqualStrings(expected, got);
    }
};

/// RequestInit's members convert in lexicographical order, `signal` before
/// `window`: window's getter deletes the converted signal - its last
/// reference - and collects. Request's constructor step 29 then reads it
/// (fetch: "If init["signal"] exists, then set signal to it"; step 30 makes
/// the request's signal a dependent of it, aborted with its reason).
fn dictionaryMember(collection: Collection) !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = true });
    var page: Page = .{ .browser = browser };
    defer browser.deinit();
    try page.open();
    try page.expectRun(
        \\const request = new Request('https://seq1-gc.test/resource', {
        \\  signal: AbortSignal.abort('why'),
        \\  get window() { delete this.signal; $GC return undefined; },
        \\});
        \\request.signal.aborted + ':' + request.signal.reason + ':' + ($HAPPENED);
    , collection, "true:why:true");
}

test "a dictionary's platform object member survives a later member's getter that drops it and forces a collection" {
    try dictionaryMember(.forced);
}

test "a dictionary's platform object member survives a later member's getter that drops it and allocates until the engine collects" {
    try dictionaryMember(.natural);
}

/// Blob(blobParts, options): blobParts converts before options (WebIDL
/// overload resolution, step 12, in argument order), so options' `type`
/// getter runs after the part is converted; it empties the array that held
/// the part's last reference, and collects. "Process blob parts" then reads
/// the part (File API, Blob constructor step 2).
fn sequenceThenArgument(collection: Collection) !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = true });
    var page: Page = .{ .browser = browser };
    defer browser.deinit();
    try page.open();
    try page.expectRun(
        \\const parts = [new Blob(['abc'])];
        \\const blob = new Blob(parts, { get type() { parts.length = 0; $GC return 'text/plain'; } });
        \\blob.size + ':' + blob.type + ':' + ($HAPPENED);
    , collection, "3:text/plain:true");
}

test "a sequence argument's platform object element survives a later argument's getter that drops it and forces a collection" {
    try sequenceThenArgument(.forced);
}

test "a sequence argument's platform object element survives a later argument's getter that drops it and allocates until the engine collects" {
    try sequenceThenArgument(.natural);
}

/// sequence<BlobPart>: the second item converts to USVString after the first
/// converted to its Blob (3.2.21 "create a sequence from an iterable", step
/// 3.3, item by item); its toString drops the Blob's last reference and
/// collects. "Process blob parts" then reads both.
fn sequenceThenElement(collection: Collection) !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = true });
    var page: Page = .{ .browser = browser };
    defer browser.deinit();
    try page.open();
    try page.expectRun(
        \\const parts = [new Blob(['abc']), { toString() { parts[0] = null; $GC return 'x'; } }];
        \\const blob = new Blob(parts);
        \\blob.size + ':' + ($HAPPENED);
    , collection, "4:true");
}

test "a sequence's platform object element survives a later element's conversion that drops it and forces a collection" {
    try sequenceThenElement(.forced);
}

test "a sequence's platform object element survives a later element's conversion that drops it and allocates until the engine collects" {
    try sequenceThenElement(.natural);
}

/// AbortSignal.any(signals): the iterable's next() yields a signal, and the
/// next call drops it - the generator's only reference - and collects before
/// it ends the iteration. "Create a dependent abort signal" then reads it
/// (DOM, AbortSignal.any step 1: aborted, with its reason).
fn iterableItem(collection: Collection) !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = true });
    var page: Page = .{ .browser = browser };
    defer browser.deinit();
    try page.open();
    try page.expectRun(
        \\function* signals() { let signal = AbortSignal.abort('why'); yield signal; signal = null; $GC }
        \\const any = AbortSignal.any(signals());
        \\any.aborted + ':' + any.reason + ':' + ($HAPPENED);
    , collection, "true:why:true");
}

test "an iterable's platform object item survives a later next() that drops it and forces a collection" {
    try iterableItem(.forced);
}

test "an iterable's platform object item survives a later next() that drops it and allocates until the engine collects" {
    try iterableItem(.natural);
}
