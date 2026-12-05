//! [HTMLConstructor] across the engine seam, as the V8 binding runs it: HTML
//! 3.2.3 "HTML element constructors" with a test-installed
//! HostHooks.htmlConstructor standing in for the custom elements side.
//!
//! In the V8 adapter's documented order, Chrome's (the user, 2026-11-21:
//! the adapter owns the receiver and steps 10-11): V8 reads
//! Get(NewTarget, "prototype") as it makes the receiver; then the engine does
//! step 1 (NewTarget equal to the active function object is a TypeError), the
//! host's `resolve` steps 2-8 and its `finish` step 9 or steps 12, 13 and 15,
//! back to back, answering `.created` - a new element the engine wraps in the
//! object it made for NewTarget - or `.upgrading` - the construction stack's
//! element, whose wrapper (the one it has, else that object) gets NewTarget's
//! prototype and is the result. No hook: an [HTMLConstructor] interface
//! constructs as its own constructor does.
//!
//! The file shares tests/v8's process: it starts the engine as any file may
//! (initializeEngine is idempotent) and makes its own agents.

const std = @import("std");
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const protocol = @import("engine");
const interfaces = @import("interfaces");

/// The test's custom elements side: what it was asked, and what it answers.
const Host = struct {
    answer: Answer = .created,
    /// The element to answer `.upgrading` with (BORROWED: the test keeps it
    /// reachable, as a construction stack does).
    upgrading: ?*runtime.Instance = null,
    /// Constructions resolved (`resolve` calls) and finished (`finish`).
    calls: usize = 0,
    finished: usize = 0,
    interface_buffer: [64]u8 = undefined,
    interface_len: usize = 0,
    /// NewTarget as the hook saw it, retained to compare.
    new_target: ?protocol.Owned = null,

    /// A definition's construction stack, as the custom elements side keeps
    /// one (`answer = .stack`): steps 9, 12, 13 and 15 over it.
    stack: [4]Entry = undefined,
    stack_len: usize = 0,

    const Answer = enum { created, upgrading, type_error, stack };
    const Entry = union(enum) { element: *runtime.Instance, already_constructed };

    const hooks: protocol.HostHooks = .{ .htmlConstructor = .{ .resolve = resolve, .finish = finish } };

    /// Steps 2-8: a TypeError (`answer = .type_error`), else the resolution
    /// - this host, standing in for the registry and the definition.
    fn resolve(host: ?*anyopaque, realm: runtime.Context, new_target: runtime.JSValue, interface: []const u8) protocol.Error!protocol.HTMLConstructorResolution {
        const self: *Host = @ptrCast(@alignCast(host.?));
        self.calls += 1;
        self.interface_len = @min(interface.len, self.interface_buffer.len);
        @memcpy(self.interface_buffer[0..self.interface_len], interface[0..self.interface_len]);
        if (self.new_target) |held| held.release();
        self.new_target = try protocol.retainValue(realm, new_target);
        if (self.answer == .type_error) return error.TypeError;
        return .{ .registry = self, .definition = self };
    }

    /// Step 9, or steps 12, 13 and 15.
    fn finish(host: ?*anyopaque, realm: runtime.Context, resolution: protocol.HTMLConstructorResolution, interface: []const u8) protocol.Error!protocol.HTMLConstructed {
        const self: *Host = @ptrCast(@alignCast(host.?));
        // The resolution is what `resolve` answered.
        if (resolution.registry != @as(*anyopaque, self) or resolution.definition != @as(*anyopaque, self)) return error.OperationFailed;
        self.finished += 1;
        return switch (self.answer) {
            // 9.1: a new object implementing the interface - here the plain
            // element the interface's own constructor makes.
            .created => .{ .created = (if (std.mem.eql(u8, interface, "HTMLParagraphElement"))
                interfaces.HTMLParagraphElement.call_constructor(realm)
            else
                interfaces.HTMLElement.call_constructor(realm)) catch return error.OperationFailed },
            .upgrading => .{ .upgrading = self.upgrading.? },
            .type_error => unreachable,
            .stack => blk: {
                // 9. The stack is empty: a new element.
                if (self.stack_len == 0) break :blk .{ .created = interfaces.HTMLElement.call_constructor(realm) catch return error.OperationFailed };
                // 12. Let element be the last entry.
                const last = &self.stack[self.stack_len - 1];
                switch (last.*) {
                    // 13. An already constructed marker: TypeError.
                    .already_constructed => return error.TypeError,
                    .element => |element| {
                        // 15. Replace it with an already constructed marker.
                        last.* = .already_constructed;
                        break :blk .{ .upgrading = element };
                    },
                }
            },
        };
    }

    fn seenInterface(self: *const Host) []const u8 {
        return self.interface_buffer[0..self.interface_len];
    }

    fn deinit(self: *Host) void {
        if (self.new_target) |held| held.release();
        self.new_target = null;
    }
};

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

/// An agent with `hooks` (and `host`) and a Window realm of it.
const Page = struct {
    agent: *protocol.Agent,
    realm: runtime.Context,

    fn open(hooks: *const protocol.HostHooks, host: ?*anyopaque) !Page {
        try setup();
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = hooks, .host = host, .allocator = std.heap.c_allocator });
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

    /// `source`'s completion value, as a string; nothing reported.
    fn eval(self: Page, source: []const u8) ![]u8 {
        var reports: Reports = .{};
        const result = protocol.evaluateClassicScriptToString(self.realm, .{ .utf8 = source }, "", null, std.testing.allocator, reports.reporter()) catch |err| {
            std.debug.print("evaluating failed ({s}, {d} reported): {s}\n", .{ @errorName(err), reports.count, source });
            return err;
        };
        errdefer std.testing.allocator.free(result);
        try std.testing.expectEqual(@as(usize, 0), reports.count);
        return result;
    }

    fn expect(self: Page, source: []const u8, expected: []const u8) !void {
        const got = try self.eval(source);
        defer std.testing.allocator.free(got);
        try std.testing.expectEqualStrings(expected, got);
    }

    /// `source`'s completion value, OWNED.
    fn value(self: Page, source: []const u8) !protocol.Owned {
        var reports: Reports = .{};
        return protocol.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
    }

    /// The platform object `source` evaluates to.
    fn instance(self: Page, source: []const u8) !*runtime.Instance {
        const held = try self.value(source);
        defer held.release();
        return protocol.convertToPlatformObject(self.realm, held.value) orelse error.NotAPlatformObject;
    }

    /// V8's live global handle bytes, read inside the realm.
    fn globalHandleBytes(self: Page) !usize {
        const Read = struct {
            agent: *protocol.Agent,
            bytes: usize = 0,
            fn steps(data: ?*anyopaque) void {
                const read: *@This() = @ptrCast(@alignCast(data.?));
                read.bytes = ffi.v8_Isolate_GetGlobalHandleBytes(@ptrCast(@alignCast(read.agent)));
            }
        };
        var read: Read = .{ .agent = self.agent };
        try protocol.runInRealm(self.realm, Read.steps, &read);
        return read.bytes;
    }

    /// V8's live global handle bytes left by 64 rounds of `body` (after 2 to
    /// warm up), each run as one script, after a collection.
    fn handleBytesLeftBy(self: Page, comptime body: []const u8) !i64 {
        const warm = try self.eval("(() => { for (let i = 0; i < 2; i++) { " ++ body ++ " } return 'ok' })()");
        std.testing.allocator.free(warm);
        try self.collect();
        const before: i64 = @intCast(try self.globalHandleBytes());
        const run = try self.eval("(() => { for (let i = 0; i < 64; i++) { " ++ body ++ " } return 'ok' })()");
        std.testing.allocator.free(run);
        try self.collect();
        return @as(i64, @intCast(try self.globalHandleBytes())) - before;
    }

    /// A full collection, inside the realm.
    fn collect(self: Page) !void {
        const Collect = struct {
            fn steps(data: ?*anyopaque) void {
                protocol.requestGarbageCollection(@ptrCast(@alignCast(data.?)));
            }
        };
        try protocol.runInRealm(self.realm, Collect.steps, self.agent);
    }
};

test "created: a custom element class constructs the host's new element, with NewTarget's prototype" {
    var host: Host = .{};
    const page = try Page.open(&Host.hooks, &host);
    defer page.close();
    // Before the page closes: the hook's retained NewTarget is of its agent.
    defer host.deinit();

    try page.expect(
        \\globalThis.X = class X extends HTMLElement {};
        \\const made = new X();
        \\String(made instanceof X && made instanceof HTMLElement && Object.getPrototypeOf(made) === X.prototype)
    , "true");
    try std.testing.expectEqual(@as(usize, 1), host.calls);
    try std.testing.expectEqualStrings("HTMLElement", host.seenInterface());
    // NewTarget, BORROWED for the call: X itself.
    const x = try page.value("X");
    defer x.release();
    try std.testing.expect(protocol.sameValue(page.realm, x.value, host.new_target.?.value));

    // Reflect.construct names NewTarget directly: the same path.
    try page.expect("globalThis.Y = class Y extends HTMLElement {}; String(Object.getPrototypeOf(Reflect.construct(HTMLElement, [], Y)) === Y.prototype)", "true");
    try std.testing.expectEqual(@as(usize, 2), host.calls);
}

test "created: a customized built-in's super() names its own interface" {
    var host: Host = .{};
    const page = try Page.open(&Host.hooks, &host);
    defer page.close();
    // Before the page closes: the hook's retained NewTarget is of its agent.
    defer host.deinit();
    try page.expect("class P extends HTMLParagraphElement {}; void new P(); 'ok'", "ok");
    try std.testing.expectEqualStrings("HTMLParagraphElement", host.seenInterface());
}

test "step 1: NewTarget equal to the active function object is a TypeError, and the host is never asked" {
    var host: Host = .{};
    const page = try Page.open(&Host.hooks, &host);
    defer page.close();
    // Before the page closes: the hook's retained NewTarget is of its agent.
    defer host.deinit();
    try page.expect("try { new HTMLElement(); 'constructed' } catch (e) { e.constructor.name }", "TypeError");
    try page.expect("try { new HTMLParagraphElement(); 'constructed' } catch (e) { e.constructor.name }", "TypeError");
    try page.expect("try { Reflect.construct(HTMLElement, [], HTMLElement); 'constructed' } catch (e) { e.constructor.name }", "TypeError");
    // Called without new: a TypeError as before.
    try page.expect("try { HTMLElement(); 'called' } catch (e) { e.constructor.name }", "TypeError");
    try std.testing.expectEqual(@as(usize, 0), host.calls);
}

test "the host's TypeError is thrown by the construction" {
    var host: Host = .{ .answer = .type_error };
    const page = try Page.open(&Host.hooks, &host);
    defer page.close();
    defer host.deinit();
    try page.expect("class X extends HTMLElement {}; try { new X(); 'constructed' } catch (e) { e instanceof TypeError }", "true");
    try std.testing.expectEqual(@as(usize, 1), host.calls);
}

test "upgrading an element script never saw: the object made for NewTarget becomes its wrapper" {
    var host: Host = .{ .answer = .upgrading };
    const page = try Page.open(&Host.hooks, &host);
    defer page.close();
    defer host.deinit();
    // An element with no wrapper yet, as the parser makes one.
    const element = try interfaces.HTMLElement.call_constructor(page.realm);
    host.upgrading = element;
    try std.testing.expect(!protocol.hasWrapper(element));
    try page.expect("globalThis.X = class X extends HTMLElement {}; globalThis.made = new X(); String(Object.getPrototypeOf(made) === X.prototype)", "true");
    // The result is that element's wrapper.
    try std.testing.expectEqual(element, try page.instance("made"));
    try std.testing.expect(protocol.hasWrapper(element));
}

test "upgrading an element with a wrapper: that wrapper, its prototype set, is the result; the receiver is bound to nothing" {
    var host: Host = .{};
    const page = try Page.open(&Host.hooks, &host);
    defer page.close();
    // Before the page closes: the hook's retained NewTarget is of its agent.
    defer host.deinit();
    // A wrapped element: one the host created and script holds.
    try page.expect("globalThis.X = class X extends HTMLElement {}; globalThis.first = new X(); 'ok'", "ok");
    const element = try page.instance("first");
    host.answer = .upgrading;
    host.upgrading = element;

    try page.expect(
        \\globalThis.Y = class Y extends HTMLElement { constructor() { super(); this.marked = true; } };
        \\const again = new Y();
        \\String(again === first && Object.getPrototypeOf(first) === Y.prototype && first.marked === true)
    , "true");

    // The receiver V8 made for Y is discarded: no handle of it is kept -
    // 64 upgrades leave no more global handles than 64 rounds of a control
    // that constructs nothing - and nothing registered it for the element: a
    // later wrap still answers the original wrapper.
    const control = try page.handleBytesLeftBy("if (first.marked !== true) throw new Error('marked');");
    const upgrades = try page.handleBytesLeftBy("if (new Y() !== first) throw new Error('identity');");
    if (upgrades - control >= 512) {
        std.debug.print("64 upgrades left {d} bytes of global handles; the control left {d}\n", .{ upgrades, control });
        return error.HandlesLeaked;
    }
    try page.expect("String(new Y() === first)", "true");
    try std.testing.expectEqual(element, try page.instance("first"));
}

test "no hook: an [HTMLConstructor] interface constructs as its own constructor does" {
    const no_hooks: protocol.HostHooks = .{};
    const page = try Page.open(&no_hooks, null);
    defer page.close();
    try page.expect("String(new HTMLElement() instanceof HTMLElement)", "true");
    try page.expect("class X extends HTMLElement {}; String(Object.getPrototypeOf(new X()) === X.prototype)", "true");
}

test "the legacy factory functions are their own constructors: Image, Audio and Option never reach the hook" {
    // Each runs its own steps - the same outcome with the hook installed as
    // without it. (This test's Window has no Document, which the factory
    // functions' "current global object's associated Document" needs, so
    // here that outcome is their own TypeError.)
    const sources = .{ "new Image()", "new Audio()", "new Option()", "class I extends Image {}; new I()" };
    var outcomes: [sources.len][]u8 = undefined;
    var made: usize = 0;
    defer for (outcomes[0..made]) |o| std.testing.allocator.free(o);
    var host: Host = .{};
    {
        const page = try Page.open(&Host.hooks, &host);
        defer page.close();
        defer host.deinit();
        inline for (sources, 0..) |source, i| {
            outcomes[i] = try page.eval("try { const o = " ++ source ++ "; o.constructor.name } catch (e) { e.constructor.name }");
            made = i + 1;
        }
    }
    try std.testing.expectEqual(@as(usize, 0), host.calls);

    const no_hooks: protocol.HostHooks = .{};
    const page = try Page.open(&no_hooks, null);
    defer page.close();
    inline for (sources, 0..) |source, i| {
        const plain = try page.eval("try { const o = " ++ source ++ "; o.constructor.name } catch (e) { e.constructor.name }");
        defer std.testing.allocator.free(plain);
        try std.testing.expectEqualStrings(plain, outcomes[i]);
    }
}

test "a NewTarget whose prototype getter constructs another element of the definition: the inner construction completes, the outer still meets steps 12-13, and the stack is consistent" {
    var host: Host = .{ .answer = .stack };
    const page = try Page.open(&Host.hooks, &host);
    defer page.close();
    defer host.deinit();
    // An upgrade in progress: the element on the definition's construction
    // stack.
    const element = try interfaces.HTMLElement.call_constructor(page.realm);
    host.stack[0] = .{ .element = element };
    host.stack_len = 1;

    try page.expect(
        \\globalThis.X = class X extends HTMLElement {};
        \\let getterCalls = 0, inner = null, innerError = null, outer = null, outerError = null;
        \\const P = new Proxy(X, { get(target, key, receiver) {
        \\  if (key === "prototype") {
        \\    getterCalls++;
        \\    if (inner === null && innerError === null) { try { inner = new X(); } catch (e) { innerError = e; } }
        \\  }
        \\  return Reflect.get(target, key, receiver);
        \\} });
        \\try { outer = Reflect.construct(HTMLElement, [], P); } catch (e) { outerError = e; }
        \\globalThis.inner = inner;
        \\[getterCalls, inner instanceof X, innerError === null, outer === null, outerError instanceof TypeError].join()
    , "1,true,true,true,true");
    // The inner construction took the stack's element (12, 15); the outer
    // then read the already constructed marker (12-13) - as in spec order,
    // where the outer's Get(NewTarget, "prototype") (step 10) also runs the
    // inner construction before its step 12.
    try std.testing.expectEqual(element, try page.instance("inner"));
    try std.testing.expectEqual(@as(usize, 2), host.calls);
    try std.testing.expectEqual(@as(usize, 1), host.stack_len);
    try std.testing.expect(host.stack[0] == .already_constructed);
}

test "a NewTarget whose prototype getter constructs another element, with nothing to upgrade: both construct new elements" {
    var host: Host = .{ .answer = .stack };
    const page = try Page.open(&Host.hooks, &host);
    defer page.close();
    defer host.deinit();
    try page.expect(
        \\globalThis.X = class X extends HTMLElement {};
        \\let inner = null;
        \\const P = new Proxy(X, { get(target, key, receiver) {
        \\  if (key === "prototype" && inner === null) inner = new X();
        \\  return Reflect.get(target, key, receiver);
        \\} });
        \\const outer = Reflect.construct(HTMLElement, [], P);
        \\String(inner instanceof X && outer instanceof X && inner !== outer)
    , "true");
    try std.testing.expectEqual(@as(usize, 2), host.calls);
    try std.testing.expectEqual(@as(usize, 0), host.stack_len);
}

// The V8 adapter's order is Chrome's (the user, 2026-11-21; the protocol
// leaves it to the adapter): V8 reads NewTarget.prototype as it makes the
// receiver, before the checks of steps 1-8 - so a Proxy NewTarget's get trap
// runs once even for a construction the host then refuses (custom-elements/
// HTMLElement-constructor-customized-builtins.html: Chrome 157 0/2, the same
// count; Firefox 160, in spec order, 2/2; Safari 27.2 ships no customized
// built-ins).
test "V8 adapter, Chrome's order: NewTarget's prototype is read once before the host's steps 2-8, also when they throw" {
    var host: Host = .{ .answer = .type_error };
    const page = try Page.open(&Host.hooks, &host);
    defer page.close();
    defer host.deinit();
    try page.expect(
        \\class SomeCustomElement extends HTMLElement {};
        \\let getCount = 0;
        \\const countingProxy = new Proxy(SomeCustomElement, { get(target, prop, receiver) {
        \\  if (prop === "prototype") ++getCount;
        \\  return Reflect.get(target, prop, receiver);
        \\} });
        \\const outcomes = [];
        \\try { new countingProxy(); outcomes.push('constructed'); } catch (e) { outcomes.push(e.constructor.name); }
        \\try { Reflect.construct(HTMLElement, [], countingProxy); outcomes.push('constructed'); } catch (e) { outcomes.push(e.constructor.name); }
        \\outcomes.join() + ' ' + getCount
    , "TypeError,TypeError 2");
    try std.testing.expectEqual(@as(usize, 2), host.calls);
    try std.testing.expectEqual(@as(usize, 0), host.finished);
}

test "V8 adapter, Chrome's order: a construction reads NewTarget's prototype once, and a throwing read ends it before the host is asked" {
    var host: Host = .{};
    const page = try Page.open(&Host.hooks, &host);
    defer page.close();
    defer host.deinit();
    // Read once, its value the element's prototype; resolve and finish run
    // back to back after it.
    try page.expect(
        \\globalThis.X = class X extends HTMLElement {};
        \\let getCount = 0;
        \\const countingProxy = new Proxy(X, { get(target, prop, receiver) {
        \\  if (prop === "prototype") ++getCount;
        \\  return Reflect.get(target, prop, receiver);
        \\} });
        \\const made = Reflect.construct(HTMLElement, [], countingProxy);
        \\[getCount, Object.getPrototypeOf(made) === X.prototype, made instanceof HTMLElement].join()
    , "1,true,true");
    try std.testing.expectEqual(@as(usize, 1), host.calls);
    try std.testing.expectEqual(@as(usize, 1), host.finished);
    // A read that throws: the construction throws that, before steps 2-8 -
    // the host was not asked at all.
    try page.expect(
        \\const boom = new Proxy(X, { get(target, prop, receiver) {
        \\  if (prop === "prototype") throw new RangeError("boom");
        \\  return Reflect.get(target, prop, receiver);
        \\} });
        \\try { Reflect.construct(HTMLElement, [], boom); 'constructed' } catch (e) { e.constructor.name + ' ' + e.message }
    , "RangeError boom");
    try std.testing.expectEqual(@as(usize, 1), host.calls);
    try std.testing.expectEqual(@as(usize, 1), host.finished);
}

test "step 11: a NewTarget whose prototype is no object gives the element its realm's interface prototype object of the active function's interface" {
    var host: Host = .{};
    const page = try Page.open(&Host.hooks, &host);
    defer page.close();
    defer host.deinit();
    try page.expect(
        \\function F() {}
        \\F.prototype = 7;
        \\const made = Reflect.construct(HTMLParagraphElement, [], F);
        \\String(Object.getPrototypeOf(made) === HTMLParagraphElement.prototype)
    , "true");
    try std.testing.expectEqualStrings("HTMLParagraphElement", host.seenInterface());
}

test "an [HTMLConstructor] interface object keeps its shape: toString, name, length, prototype and its constructor" {
    var host: Host = .{};
    const page = try Page.open(&Host.hooks, &host);
    defer page.close();
    defer host.deinit();
    try page.expect(
        \\[Function.prototype.toString.call(HTMLElement), HTMLElement.name, HTMLElement.length,
        \\ HTMLElement.prototype.constructor === HTMLElement, Object.getPrototypeOf(HTMLElement) === Element,
        \\ Object.getPrototypeOf(HTMLButtonElement) === HTMLElement,
        \\ Object.getOwnPropertyNames(HTMLElement).join(' ')].join('|')
    , "function HTMLElement() { [native code] }|HTMLElement|0|true|true|true|length name prototype");
    // Its frames are a built-in's: an error thrown by the construction names
    // no frame of it (V8 hides an API function's).
    try page.expect("try { new HTMLElement(); 'constructed' } catch (e) { String(/HTMLElement \\(/.test(e.stack)) }", "false");
}

// Building an [HTMLConstructor] interface object runs no microtask: a wrap from
// native code with no script on the stack - the parser's tree construction
// handing an element to a MutationObserver's records - builds it, and any
// script call or API definition it made at call depth 0 would be V8's kAuto
// checkpoint (lane blk7's class form did: shadow-dom/declarative/innerhtml-
// before-closing-tag.html ran its observer before the shadow root's content
// was parsed). HTML performs a checkpoint only at its own points.
test "building an [HTMLConstructor] interface object from native code runs no queued microtask" {
    var host: Host = .{};
    const page = try Page.open(&Host.hooks, &host);
    defer page.close();
    defer host.deinit();
    const Ran = struct {
        count: usize = 0,
        fn steps(data: ?*anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(data.?));
            self.count += 1;
        }
    };
    var ran: Ran = .{};
    try protocol.queueMicrotask(page.agent, Ran.steps, &ran);
    // An element of an interface this realm has not built yet, wrapped from
    // here: its interface object is built now.
    const element = try interfaces.HTMLParagraphElement.call_constructor(page.realm);
    const wrapped = try protocol.createSequenceOfPlatformObjects(page.realm, &.{element});
    wrapped.release();
    try std.testing.expectEqual(@as(usize, 0), ran.count);
    try protocol.performMicrotaskCheckpoint(page.agent);
    try std.testing.expectEqual(@as(usize, 1), ran.count);
    // The interface object it built.
    try page.expect("String(Function.prototype.toString.call(HTMLParagraphElement) === 'function HTMLParagraphElement() { [native code] }')", "true");
}
