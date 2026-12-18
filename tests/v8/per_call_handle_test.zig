//! No binding call keeps a handle once it has returned.
//!
//! Every `v8_*` call that returns a pointer allocates a Global the caller
//! owns: the receiver (`info.getThis()`), each argument (`info.get(i)`), the
//! contexts, and every value made for the result (`setReturnValue` copies it
//! into the call's return slot). One left behind per call is one per call for
//! the agent's life. These tests run a statement through the real binding 64
//! times and read V8's own live count, `v8_Isolate_GetGlobalHandleBytes`
//! (docs/lessons/testing-a-handle-leak-test-needs-v8-s-live-count.md), against
//! the same loop run once already, so what the first calls make and later ones
//! reuse is not counted.
//!
//! The first group pins paths that were already clean, one per kind of
//! callback (operation, attribute getter and setter, the named and indexed
//! interceptors, a static operation, a mixin member, a stringifier). They
//! guard against a regression; they were green before the fixes below.
//!
//! The second group was red until the leaks were fixed (lane callleak; gc_bench
//! with --c-alloc read +32 B of global handles per call for each):
//! - a namespace operation never released its arguments (`CSS.escape("a")`),
//!   nor the undefined it made for a void result (`console.groupEnd()`);
//! - an attribute setter whose value converts to something that does not refer
//!   to its handle - a null EventHandler, a boolean `any` - kept the handle;
//! - a [PutForwards] setter, and a setter given a value outside its
//!   enumeration, kept the undefined it set as its result.
//!
//! The file shares tests/v8's process: it starts the engine as any file may
//! (initializeEngine is idempotent) and makes its own agent.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const protocol = @import("engine");
const interfaces = @import("interfaces");

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

const Reports = struct {
    count: usize = 0,

    fn report(host: ?*anyopaque, info: *const protocol.ErrorInfo) void {
        const self: *Reports = @ptrCast(@alignCast(host.?));
        self.count += 1;
        std.debug.print("reported: {s}\n", .{info.message});
    }

    fn reporter(self: *Reports) protocol.Reporter {
        return .{ .report = report, .host = self };
    }
};

/// What every test here needs started: the engine, the process's hooks and
/// the standalone runtime (test_process.zig).
fn setup() !void {
    test_process.start();
}

const no_hooks: protocol.HostHooks = .{};

const Page = struct {
    agent: *protocol.Agent,
    realm: runtime.Context,

    fn open() !Page {
        try setup();
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
        errdefer protocol.destroyAgent(agent);
        const realm = try protocol.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = std.heap.c_allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .create_global_object = WindowHost.createGlobalObject,
        });
        return .{ .agent = agent, .realm = realm };
    }

    fn close(self: Page) void {
        protocol.destroyWindowRealm(self.realm, .global_detached);
        protocol.destroyAgent(self.agent);
    }

    fn isolate(self: Page) *ffi.Isolate {
        return @ptrCast(@alignCast(self.agent));
    }

    fn collect(self: Page) !void {
        const Collect = struct {
            fn steps(data: ?*anyopaque) void {
                protocol.requestGarbageCollection(@ptrCast(@alignCast(data.?)));
            }
        };
        try protocol.runInRealm(self.realm, Collect.steps, self.agent);
        try protocol.runInRealm(self.realm, Collect.steps, self.agent);
    }

    /// Runs `source`, which must answer "ok" and report nothing.
    fn run(self: Page, source: []const u8) !void {
        var reports: Reports = .{};
        const got = protocol.evaluateClassicScriptToString(self.realm, .{ .utf8 = source }, "", null, testing.allocator, reports.reporter()) catch |err| {
            std.debug.print("evaluating failed ({s}, {d} reported): {s}\n", .{ @errorName(err), reports.count, source });
            return err;
        };
        defer testing.allocator.free(got);
        try testing.expectEqual(@as(usize, 0), reports.count);
        try testing.expectEqualStrings("ok", got);
    }

    /// The global handle bytes 64 runs of `statement` leave once a first
    /// round has made what later ones reuse. `e` is a div of an HTML
    /// document (the realm has no `document`) with a title, a class list, a
    /// data attribute and a child; the loop's `k` counts.
    fn handleBytesLeftBy(self: Page, comptime statement: []const u8) !i64 {
        const loop =
            \\(() => {
            \\  var e = globalThis.probe ||= (() => {
            \\    var doc = new Document().implementation.createHTMLDocument("");
            \\    var d = doc.createElement("div");
            \\    d.setAttribute("title", "x");
            \\    d.className = "a b";
            \\    d.dataset.foo = "1";
            \\    d.appendChild(doc.createElement("span"));
            \\    return d;
            \\  })();
            \\  for (var k = 0; k < 64; k++) {
        ++ statement ++
            \\;
            \\  }
            \\  return "ok";
            \\})()
        ;
        try self.run(loop);
        try self.collect();
        const before: i64 = @intCast(ffi.v8_Isolate_GetGlobalHandleBytes(self.isolate()));
        try self.run(loop);
        try self.collect();
        const after: i64 = @intCast(ffi.v8_Isolate_GetGlobalHandleBytes(self.isolate()));
        return after - before;
    }

    fn expectNoHandleLeftBy(self: Page, comptime statement: []const u8) !void {
        const left = try self.handleBytesLeftBy(statement);
        if (left > 0) {
            std.debug.print("{s}: {d} global handle bytes left over 64 calls\n", .{ statement, left });
            return error.HandleLeftPerCall;
        }
    }
};

// ---- paths that were already clean ----

test "the control: a statement that reaches no binding" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("Math.abs(k)");
}

test "an operation with a string argument and a boolean result" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("e.hasAttribute('title')");
}

test "an operation with a string result" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("e.getAttribute('title')");
}

test "an attribute getter and setter with a string value" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("e.title");
    try page.expectNoHandleLeftBy("e.title = 'x'");
}

test "the named and indexed interceptors" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("e.dataset.foo");
    try page.expectNoHandleLeftBy("e.dataset.foo = '1'");
    try page.expectNoHandleLeftBy("e.childNodes[0]");
    try page.expectNoHandleLeftBy("e.classList[0]");
}

test "a static operation" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("URL.canParse('https://a.test/')");
}

test "a mixin member" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("e.firstElementChild");
    try page.expectNoHandleLeftBy("e.matches('div')");
}

test "a stringifier" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("String(e.classList)");
}

test "an event handler attribute set to a function, then read" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("e.onclick = (globalThis.handler ||= function () {})");
    try page.expectNoHandleLeftBy("e.onclick");
}

// ---- paths that kept a handle per call ----

test "a namespace operation releases its argument" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("CSS.escape('a')");
}

test "a namespace operation releases each of its arguments" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("CSS.supports('color', 'red')");
}

test "a namespace operation releases an object argument once it returns" {
    const page = try Page.open();
    defer page.close();
    // An `any` (runtime.JSValue): the object's own handle, borrowed by the
    // impl for the call. CSS.registerProperty is a NotImplemented stub: the
    // namespace binding hands back an Error object for it (it does not
    // throw - a gap of its own), whose message string was kept too.
    try page.expectNoHandleLeftBy("try { CSS.registerProperty({ name: '--x' }); } catch (err) {}");
}

test "a namespace operation that returns nothing makes no handle for it" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("console.groupEnd()");
}

test "an event handler attribute set to null releases the value" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("e.onclick = null");
}

test "an any-typed attribute set to a primitive releases the value" {
    const page = try Page.open();
    defer page.close();
    // HTMLElement.hidden: (boolean or unrestricted double or DOMString)?,
    // typed ?any (runtime.JSValue) in the binding.
    try page.expectNoHandleLeftBy("e.hidden = false");
    try page.expectNoHandleLeftBy("e.hidden = 'until-found'");
    try page.expectNoHandleLeftBy("e.hidden = null");
}

test "an enum attribute set outside its enumeration releases what it made" {
    const page = try Page.open();
    defer page.close();
    // WebIDL 3.2.24 for an attribute: an invalid enumeration value is ignored.
    try page.expectNoHandleLeftBy("(globalThis.xhr ||= new XMLHttpRequest()).responseType = 'bogus'");
}

test "a [PutForwards] setter releases what it made" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("e.classList = 'a b'");
    try page.expectNoHandleLeftBy("e.style = 'color: red'");
}

test "an observable array's traps release what they are given and make" {
    const page = try Page.open();
    defer page.close();
    // DocumentOrShadowRoot.adoptedStyleSheets: a Proxy whose traps are
    // native (observable_array.zig). Each trap took its target, key and
    // receiver as owned Globals and kept them, and kept the value it set as
    // its result.
    const sheets = "(globalThis.sheets ||= new Document().adoptedStyleSheets)";
    try page.expectNoHandleLeftBy(sheets ++ ".length");
    try page.expectNoHandleLeftBy(sheets ++ "[0]");
    try page.expectNoHandleLeftBy(sheets ++ ".foo = 1");
    try page.expectNoHandleLeftBy(sheets ++ ".foo");
    try page.expectNoHandleLeftBy("delete " ++ sheets ++ ".foo");
    try page.expectNoHandleLeftBy("Object.getPrototypeOf(" ++ sheets ++ ")");
    try page.expectNoHandleLeftBy("Object.keys(" ++ sheets ++ ")");
    try page.expectNoHandleLeftBy("Object.getOwnPropertyDescriptor(" ++ sheets ++ ", 'length')");
    // WebIDL 3.10's other traps (lane oarray2): has, defineProperty,
    // preventExtensions, ownKeys, and set the length's conversions.
    try page.expectNoHandleLeftBy("0 in " ++ sheets);
    try page.expectNoHandleLeftBy("'push' in " ++ sheets);
    try page.expectNoHandleLeftBy("Reflect.defineProperty(" ++ sheets ++ ", 'bar', { value: 1, configurable: true })");
    try page.expectNoHandleLeftBy("Reflect.defineProperty(" ++ sheets ++ ", 'length', { value: 0 })");
    try page.expectNoHandleLeftBy("Reflect.preventExtensions(" ++ sheets ++ ")");
    try page.expectNoHandleLeftBy("Reflect.ownKeys(" ++ sheets ++ ")");
    try page.expectNoHandleLeftBy(sheets ++ ".length = '0'");
    try page.expectNoHandleLeftBy("try { " ++ sheets ++ ".length = 1.5; } catch (err) {}");
}

test "an operation returning a union releases the string its member made" {
    const page = try Page.open();
    defer page.close();
    // FormData.get returns FormDataEntryValue? = (File or USVString)?: the
    // union went to conv.toV8Value with `owned` left false, so the String
    // made for a USVString member was kept - 16-32 B per call (Codex row
    // 19, Q13). A File member is its wrapper, the wrapper cache's.
    const form = "(globalThis.form ||= (() => { const f = new FormData(); f.append('a', 'b'); f.append('f', new Blob(['x'])); return f; })())";
    try page.expectNoHandleLeftBy(form ++ ".get('a')");
    try page.expectNoHandleLeftBy(form ++ ".get('f')");
    try page.expectNoHandleLeftBy(form ++ ".get('missing')");
}

test "an attribute getter returning a union keeps the handle its interface or any member refers to" {
    const page = try Page.open();
    defer page.close();
    // ImageData.data is ImageDataArray = (Uint8ClampedArray or
    // Float16Array): JSValue members, the ImageData's own handle lent
    // (`borrow`). The getter must not release it - a released one would be
    // freed under the ImageData - nor make one per read. Every union getter
    // with a string or number member (CSSNumberish, VTTCue.line, ...) is
    // still a stub today; conv.unionValueIsOwned decides those once they are
    // implemented.
    const image = "(globalThis.image ||= new ImageData(2, 2))";
    try page.expectNoHandleLeftBy(image ++ ".data");
    try page.run("(() => { for (let k = 0; k < 64; k++) if (image.data !== image.data || image.data.length !== 16) return 'changed'; return 'ok'; })()");
}

// ---- a dictionary's sequence<object> member (binding3 item 9f) ----
//
// StructuredSerializeOptions.transfer is a sequence<object>, typed
// `?[]const runtime.JSValue`. The sequence conversion keeps each object element's
// handle as its `.handle` (the IDL value refers to the object), and nothing
// released it once the call was over: freeConvertedArg freed the slice and
// any string element, never an element's handle. One 16 B Global per
// transferred object per call, and the object it rooted (lane serial's
// leaks --atExit). Every impl that reads such a member borrows it for the
// call: structuredClone and the postMessage steps (Window, MessagePort,
// Worker, DedicatedWorkerGlobalScope) hand the list to
// engine.structuredSerializeWithTransfer, which takes Globals of its own.

test "a dictionary's sequence<object> member releases its elements once the call returns" {
    const page = try Page.open();
    defer page.close();
    try page.expectNoHandleLeftBy("structuredClone(k, { transfer: [new ArrayBuffer(1)] })");
}

test "a sequence<object> member whose conversion fails part-way releases the elements it converted" {
    const page = try Page.open();
    defer page.close();
    // Reading the second element throws (sequence conversion's "? Get"), after
    // the first element kept its handle.
    try page.expectNoHandleLeftBy(
        \\try {
        \\  const transfer = [new ArrayBuffer(1)];
        \\  Object.defineProperty(transfer, 1, { get() { throw "second"; } });
        \\  structuredClone(k, { transfer });
        \\  throw new Error("the conversion did not throw");
        \\} catch (err) {
        \\  if (err !== "second") throw err;
        \\}
    );
}

// ---- an attribute setter's object value (lane setterleak) ----
//
// An `any` setter - runtime.JSValue, nullable or not - converts an object to
// a `.handle` over the very Global `info.get(0)` made, which the impl borrows
// for the call (engine protocol: a JSValue parameter is BORROWED). The setter
// binding kept it on every path: once the setter returned, once it failed,
// and once its conversion failed - 16 B per assignment for the agent's life,
// and each kept handle rooted its object (an ElementInternals ARIA array
// assignment rooted its input iterable for good). Red before the fix.

test "an any-typed attribute set to an object releases the value once the setter returns" {
    const page = try Page.open();
    defer page.close();
    // Element.ariaControlsElements: FrozenArray<Element>?, typed ?any; the
    // Element impl's setter keeps nothing.
    try page.expectNoHandleLeftBy("e.ariaControlsElements = [e]");
    // HTMLElement.hidden: an object converts to DOMString in the impl.
    try page.expectNoHandleLeftBy("e.hidden = (globalThis.object ||= {})");
    // Document.fullscreen: a plain `any` [LegacyLenientSetter], whose setter
    // steps are to return.
    try page.expectNoHandleLeftBy("(globalThis.doc ||= new Document()).fullscreen = (globalThis.object ||= {})");
}

test "an any-typed attribute whose setter fails releases the value" {
    const page = try Page.open();
    defer page.close();
    // HTMLInputElement.valueAsDate on a text input: InvalidStateError before
    // the value is read.
    try page.expectNoHandleLeftBy(
        \\try { (globalThis.input ||= e.ownerDocument.createElement("input")).valueAsDate = (globalThis.date ||= new Date()); } catch (err) {}
    );
}

test "an any-typed attribute whose setter rethrows script's exception releases the value and keeps the exception" {
    const page = try Page.open();
    defer page.close();
    // HTMLElement.hidden converts an object with ToString in the impl
    // (engine.convertToDOMString); a throwing toString leaves script's
    // exception pending (ExceptionPending). The binding must neither replace
    // it with a new Error("ExceptionPending") nor keep the value's handle.
    try page.expectNoHandleLeftBy(
        \\try {
        \\  e.hidden = (globalThis.thrower ||= { toString() { throw globalThis.thrower; } });
        \\  throw new Error("the setter did not throw");
        \\} catch (err) {
        \\  if (err !== globalThis.thrower) throw err;
        \\}
    );
}
