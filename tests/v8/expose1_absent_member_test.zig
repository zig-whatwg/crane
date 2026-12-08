//! A member whose impl function does not exist is absent from its object
//! (GH #216; src/webidl/AGENTS.md, "Names are the binding map"): no
//! property on the prototype, none on the interface object, and an
//! interface whose constructor function is absent is not constructible -
//! "Illegal constructor", as for an interface with no constructor at all.
//! Chrome, Firefox and Safari leave a member they do not implement off the
//! object (Blink [RuntimeEnabled], Gecko [Pref], WebKit [EnabledBySetting]),
//! so `'getBattery' in navigator` answers what a call would do.
//!
//! The probe is written the way codegen writes an interface
//! (tests/codegen/expose1_implemented_members_test.zig pins that): its
//! `implemented` table answers from the impl's declarations, its Meta tables
//! go through `webidl.exposure`, and each delegate refuses to compile for an
//! absent function - so this file compiles only if nothing reaches one.
const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const webidl = @import("webidl");
const v8 = @import("v8");
const ffi = v8.ffi;

/// The impl: some of the probe's members, not all.
const ProbeImpl = struct {
    pub fn get_present(_: *runtime.Instance) anyerror!u32 {
        return 7;
    }
    pub fn get_label(_: *runtime.Instance) anyerror!u32 {
        return 3;
    }
    pub fn set_label(_: *runtime.Instance, _: u32) anyerror!void {}
    pub fn call_run(_: *runtime.Instance) anyerror!void {}
    pub fn call_static_make(_: *runtime.Instance) anyerror!void {}
    pub fn call_twist(_: *runtime.Instance, _: i32) anyerror!void {}
    // No get_absent, get_hidden ([LegacyUnforgeable]), get_forwarded
    // ([PutForwards]), call_missing, call_twist__1 (twist's second
    // overload), call_static_gone or call_constructor.
};

const Probe = struct {
    pub const implemented = .{
        .get_present = @hasDecl(ProbeImpl, "get_present"),
        .get_absent = @hasDecl(ProbeImpl, "get_absent"),
        .get_label = @hasDecl(ProbeImpl, "get_label"),
        .set_label = @hasDecl(ProbeImpl, "set_label"),
        .call_run = @hasDecl(ProbeImpl, "call_run"),
        .call_missing = @hasDecl(ProbeImpl, "call_missing"),
        .call_static_make = @hasDecl(ProbeImpl, "call_static_make"),
        .call_static_gone = @hasDecl(ProbeImpl, "call_static_gone"),
        .call_constructor = @hasDecl(ProbeImpl, "call_constructor"),
        .get_hidden = @hasDecl(ProbeImpl, "get_hidden"),
        .get_forwarded = @hasDecl(ProbeImpl, "get_forwarded"),
        // A [PutForwards] setter's steps are the generated file's, and
        // exist with the getter.
        .set_forwarded = @hasDecl(ProbeImpl, "get_forwarded"),
        .call_twist = webidl.exposure.overloadSet("Expose1Probe", "twist", .{ @hasDecl(ProbeImpl, "call_twist"), @hasDecl(ProbeImpl, "call_twist__1") }),
    };

    pub const Meta = struct {
        pub const name = "Expose1Probe";
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const exposed_in_all_contexts = true;
        pub const properties = webidl.exposure.attributes("Expose1Probe", implemented, .{
            .{ "present", "get_present", null },
            .{ "absent", "get_absent", null },
            .{ "label", "get_label", "set_label" },
            .{ "hidden", "get_hidden", null },
            .{ "forwarded", "get_forwarded", "set_forwarded" },
        });
        pub const eager_properties = webidl.exposure.attributes("Expose1Probe", implemented, .{
            .{ "present", "get_present", null },
            .{ "absent", "get_absent", null },
            .{ "label", "get_label", "set_label" },
            .{ "hidden", "get_hidden", null },
            .{ "forwarded", "get_forwarded", "set_forwarded" },
        });
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "run", "call_run", 0 },
            .{ "missing", "call_missing", 0 },
            .{ "twist", "call_twist", 1 },
        });
        // Name lists, left unfiltered: they are read only for the members
        // the filtered tables install.
        pub const unforgeable_members = .{"hidden"};
        pub const put_forwards_attributes = .{.{ "forwarded", "href" }};
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "make", "call_static_make", 0 },
            .{ "gone", "call_static_gone", 0 },
        });
        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(Meta.BaseType, Meta.MixinTypes, struct {});

    pub fn get_present(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_present) @compileError("ProbeImpl declares no get_present: Expose1Probe.present is not implemented");
        return try ProbeImpl.get_present(instance);
    }
    pub fn get_absent(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_absent) @compileError("ProbeImpl declares no get_absent: Expose1Probe.absent is not implemented");
        return try ProbeImpl.get_absent(instance);
    }
    pub fn get_label(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_label) @compileError("ProbeImpl declares no get_label: Expose1Probe.label is not implemented");
        return try ProbeImpl.get_label(instance);
    }
    pub fn set_label(instance: *runtime.Instance, value: u32) anyerror!void {
        if (comptime !implemented.set_label) @compileError("ProbeImpl declares no set_label: Expose1Probe.label is not implemented");
        return try ProbeImpl.set_label(instance, value);
    }
    pub fn call_run(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_run) @compileError("ProbeImpl declares no call_run: Expose1Probe.run is not implemented");
        return try ProbeImpl.call_run(instance);
    }
    pub fn call_missing(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_missing) @compileError("ProbeImpl declares no call_missing: Expose1Probe.missing is not implemented");
        return try ProbeImpl.call_missing(instance);
    }
    pub fn call_static_make(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_static_make) @compileError("ProbeImpl declares no call_static_make: Expose1Probe.make is not implemented");
        return try ProbeImpl.call_static_make(instance);
    }
    pub fn call_static_gone(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_static_gone) @compileError("ProbeImpl declares no call_static_gone: Expose1Probe.gone is not implemented");
        return try ProbeImpl.call_static_gone(instance);
    }
    pub fn get_hidden(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_hidden) @compileError("ProbeImpl declares no get_hidden: Expose1Probe.hidden is not implemented");
        return try ProbeImpl.get_hidden(instance);
    }
    pub fn get_forwarded(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_forwarded) @compileError("ProbeImpl declares no get_forwarded: Expose1Probe.forwarded is not implemented");
        return try ProbeImpl.get_forwarded(instance);
    }
    pub fn set_forwarded(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        _ = value;
        _ = try get_forwarded(instance);
    }
    pub fn call_twist(instance: *runtime.Instance, turns: i32) anyerror!void {
        if (comptime !implemented.call_twist) @compileError("ProbeImpl declares no call_twist: Expose1Probe.twist is not implemented");
        return try ProbeImpl.call_twist(instance, turns);
    }
    /// twist's second overload, gated as codegen gates a later overload:
    /// the overload table says whether it is implemented.
    pub fn call_twist__1(instance: *runtime.Instance, how: runtime.DOMString) anyerror!void {
        if (comptime @hasDecl(ProbeImpl, "call_twist__1")) {
            return try ProbeImpl.call_twist__1(instance, how);
        } else {
            return error.NotImplemented;
        }
    }
    pub const overloads = .{
        .{ "twist", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_twist", .args = &.{.{ .kinds = &.{.numeric} }} },
            .{ .function = "call_twist__1", .implemented = @hasDecl(ProbeImpl, "call_twist__1"), .args = &.{.{ .kinds = &.{.string} }} },
        } },
    };

    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("ProbeImpl declares no call_constructor: Expose1Probe's constructor is not implemented");
        return try ProbeImpl.call_constructor(ctx);
    }
};

const Host = struct {
    fn window(r: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
        return interfaces.Window.init(testing.allocator, r) catch null;
    }
    fn report(_: ?*anyopaque, info: *const engine.ErrorInfo) void {
        std.debug.print("expose1 script error: {s}\n", .{info.message});
    }
    fn install(data: ?*anyopaque) void {
        const r: runtime.Context = @ptrCast(@alignCast(data.?));
        const c: *ffi.Context = @ptrCast(@alignCast(r.engine_ctx.?));
        const isolate = ffi.v8_Isolate_GetCurrent().?;
        const B = v8.V8Interface(Probe);
        B.registerGlobal(isolate, c, Probe.Meta.name);
        // An object made from the instance template, where a
        // [LegacyUnforgeable] member would be an own property.
        const template = B.createTemplate(isolate);
        const instance_template = ffi.v8_FunctionTemplate_InstanceTemplate(template);
        defer ffi.v8_ObjectTemplate_Dispose(instance_template);
        const object = ffi.v8_ObjectTemplate_NewInstance(instance_template, c) orelse return;
        defer ffi.v8_Object_Dispose(object);
        if (comptime @hasDecl(B, "installConditionalUnforgeables")) B.installConditionalUnforgeables(isolate, c, object);
        const global = ffi.v8_Context_Global(c) orelse return;
        defer ffi.v8_Object_Dispose(global);
        const name = ffi.v8_String_NewFromUtf8(isolate, "expose1Probe", 12) orelse return;
        defer ffi.v8_String_Dispose(name);
        _ = ffi.v8_Object_Set(global, c, @ptrCast(name), @ptrCast(object));
    }
};

fn expect(r: runtime.Context, source: []const u8, expected: []const u8) !void {
    const value = try engine.evaluateClassicScriptToString(r, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = Host.report, .host = null });
    defer testing.allocator.free(value);
    testing.expectEqualStrings(expected, value) catch |err| {
        std.debug.print("expose1 expression: {s}\n", .{source});
        return err;
    };
}

fn check() !void {
    test_process.start();
    interfaces.process_hooks.startHooksForTest();
    // A standalone runtime of this test's own, the process's given back
    // after (test_process.OwnRuntime).
    const own_runtime = test_process.OwnRuntime.begin(testing.allocator);
    defer own_runtime.end();
    var browser = runtime.BrowserScope.init(testing.allocator);
    defer browser.deinit();
    const hooks: engine.HostHooks = .{};
    const agent = try engine.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &hooks, .allocator = testing.allocator });
    defer engine.destroyAgent(agent);
    const page = try engine.createWindowRealm(&.{ .agent_cluster_cross_origin_isolated = true, .agent = agent, .allocator = testing.allocator, .from_snapshot = false, .timer = null, .origin = "https://example.test", .browser_scope = &browser, .create_global_object = Host.window });
    defer engine.destroyWindowRealm(page, .global_detached);
    try engine.runInRealm(page, Host.install, page);

    // The implemented members are there, as accessors and functions.
    try expect(page, "['present', 'label', 'run'].map(n => n in Expose1Probe.prototype).join()", "true,true,true");
    try expect(page, "typeof Object.getOwnPropertyDescriptor(Expose1Probe.prototype, 'label').set", "function");
    try expect(page, "typeof Expose1Probe.make", "function");
    // The absent ones are no property at all - not a property that throws.
    try expect(page, "['absent', 'missing'].map(n => n in Expose1Probe.prototype).join()", "false,false");
    try expect(page, "[Object.getOwnPropertyDescriptor(Expose1Probe.prototype, 'absent'), Object.getOwnPropertyDescriptor(Expose1Probe.prototype, 'missing')].map(d => d === undefined).join()", "true,true");
    try expect(page, "['gone' in Expose1Probe, Object.getOwnPropertyDescriptor(Expose1Probe, 'gone') === undefined].join()", "false,true");
    // A [LegacyUnforgeable] or [PutForwards] attribute with no getter is
    // installed nowhere: not on an instance, not on the prototype.
    try expect(page, "['hidden' in expose1Probe, 'hidden' in Expose1Probe.prototype, 'forwarded' in expose1Probe, 'forwarded' in Expose1Probe.prototype].join()", "false,false,false,false");
    // A call the overload resolution algorithm resolves to an overload the
    // impl lacks throws the TypeError an unmatched call throws - it never
    // runs another overload's steps. (Overload resolution runs before the
    // receiver check, so a plain object as `this` reaches it; the first
    // overload, chosen for a number, then fails that check instead.)
    try expect(page,
        \\(() => {
        \\  const run = (arg) => {
        \\    try { Expose1Probe.prototype.twist.call({}, arg); return 'ran'; }
        \\    catch (e) { return e instanceof TypeError && e.message.includes('no overload matches'); }
        \\  };
        \\  return [run('a string'), run(1)].join();
        \\})()
    , "true,false");
    // No constructor function: the interface object is not constructible.
    try expect(page,
        \\(() => {
        \\  try { new Expose1Probe(); return 'constructed'; }
        \\  catch (e) { return [e instanceof TypeError, e.message.startsWith('Illegal constructor')].join(); }
        \\})()
    , "true,true");
}

test "expose1 a member with no impl function is absent from its prototype and interface object" {
    var result: anyerror!void = {};
    const thread = try std.Thread.spawn(.{}, struct {
        fn run(out: *anyerror!void) void {
            out.* = check();
        }
    }.run, .{&result});
    thread.join();
    try result;
}
