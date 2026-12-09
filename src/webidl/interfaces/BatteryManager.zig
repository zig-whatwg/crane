//! Generated from: battery-status.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BatteryManagerImpl = @import("impls").BatteryManager;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const DOMString = @import("typedefs").DOMString;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const BatteryManager = struct {
    pub const Meta = struct {
        pub const name = "BatteryManager";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("BatteryManager", implemented, .{
            .{ "charging", "get_charging", null },
            .{ "chargingTime", "get_chargingTime", null },
            .{ "dischargingTime", "get_dischargingTime", null },
            .{ "level", "get_level", null },
            .{ "onchargingchange", "get_onchargingchange", "set_onchargingchange" },
            .{ "onchargingtimechange", "get_onchargingtimechange", "set_onchargingtimechange" },
            .{ "ondischargingtimechange", "get_ondischargingtimechange", "set_ondischargingtimechange" },
            .{ "onlevelchange", "get_onlevelchange", "set_onlevelchange" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("BatteryManager", implemented, .{
            .{ "charging", "get_charging", null },
            .{ "chargingTime", "get_chargingTime", null },
            .{ "dischargingTime", "get_dischargingTime", null },
            .{ "level", "get_level", null },
            .{ "onchargingchange", "get_onchargingchange", "set_onchargingchange" },
            .{ "onchargingtimechange", "get_onchargingtimechange", "set_onchargingtimechange" },
            .{ "ondischargingtimechange", "get_ondischargingtimechange", "set_ondischargingtimechange" },
            .{ "onlevelchange", "get_onlevelchange", "set_onlevelchange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BatteryManager", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BatteryManagerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_charging = if (implemented.get_charging) &get_charging else null,
        .get_chargingTime = if (implemented.get_chargingTime) &get_chargingTime else null,
        .get_dischargingTime = if (implemented.get_dischargingTime) &get_dischargingTime else null,
        .get_level = if (implemented.get_level) &get_level else null,
        .get_onchargingchange = if (implemented.get_onchargingchange) &get_onchargingchange else null,
        .get_onchargingtimechange = if (implemented.get_onchargingtimechange) &get_onchargingtimechange else null,
        .get_ondischargingtimechange = if (implemented.get_ondischargingtimechange) &get_ondischargingtimechange else null,
        .get_onlevelchange = if (implemented.get_onlevelchange) &get_onlevelchange else null,

        .set_onchargingchange = if (implemented.set_onchargingchange) &set_onchargingchange else null,
        .set_onchargingtimechange = if (implemented.set_onchargingtimechange) &set_onchargingtimechange else null,
        .set_ondischargingtimechange = if (implemented.set_ondischargingtimechange) &set_ondischargingtimechange else null,
        .set_onlevelchange = if (implemented.set_onlevelchange) &set_onlevelchange else null,

        .deinit = &deinit,
    };
    pub const vtable = runtime.buildVTable(&delegates, Meta.name, State);

    /// Make a new instance: the construction chain, this interface's State
    /// and vtable.
    pub fn init(allocator: std.mem.Allocator, ctx: runtime.Context) !*runtime.Instance {
        return initChain(allocator, State, &vtable, ctx, .{});
    }

    /// Make a new instance with construction arguments: facts given at
    /// construction, as a C++ constructor's parameters. Each field of `args`
    /// must be taken by an impl on the chain (its `construction_args`).
    pub fn initWith(allocator: std.mem.Allocator, ctx: runtime.Context, args: anytype) !*runtime.Instance {
        inline for (@typeInfo(@TypeOf(args)).@"struct".field_names) |field_name| {
            if (comptime !takesConstructionArg(field_name)) @compileError("BatteryManager has no construction argument '" ++ field_name ++ "'");
        }
        return initChain(allocator, State, &vtable, ctx, args);
    }

    /// The construction chain for a descendant's State and vtable, for an
    /// impl that still chains by hand.
    pub fn initWithState(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
    ) !*runtime.Instance {
        return initChain(allocator, StateType, vtable_ptr, ctx, .{});
    }

    /// The construction chain: the parent interface's, then the impl's own
    /// steps (`initOwn`), whose failure unwinds the parent's part and frees
    /// the slot. An impl that still defines `init` chains by hand.
    pub inline fn initChain(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
        args: anytype,
    ) !*runtime.Instance {
        if (comptime @hasDecl(BatteryManagerImpl, "init") and @hasDecl(BatteryManagerImpl, "initOwn")) @compileError("BatteryManagerImpl defines both init and initOwn");
        if (comptime @hasDecl(BatteryManagerImpl, "init")) return BatteryManagerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(BatteryManagerImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try BatteryManagerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BatteryManagerImpl, "init")) return false;
        if (comptime @hasDecl(BatteryManagerImpl, "construction_args")) {
            inline for (BatteryManagerImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return Meta.ParentInterface.takesConstructionArg(name);
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(BatteryManagerImpl, "deinit") and @hasDecl(BatteryManagerImpl, "deinitOwn")) @compileError("BatteryManagerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(BatteryManagerImpl, "deinit")) return BatteryManagerImpl.deinit(instance);
        if (comptime @hasDecl(BatteryManagerImpl, "deinitOwn")) BatteryManagerImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BatteryManager")) {
            if (comptime @hasDecl(impls.BatteryManager, "installHooks")) impls.BatteryManager.installHooks();
        }
    }

    pub fn get_charging(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_charging) @compileError("BatteryManagerImpl declares no get_charging: BatteryManager.charging is not implemented");
        return try BatteryManagerImpl.get_charging(instance);
    }

    pub fn get_chargingTime(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_chargingTime) @compileError("BatteryManagerImpl declares no get_chargingTime: BatteryManager.chargingTime is not implemented");
        return try BatteryManagerImpl.get_chargingTime(instance);
    }

    pub fn get_dischargingTime(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_dischargingTime) @compileError("BatteryManagerImpl declares no get_dischargingTime: BatteryManager.dischargingTime is not implemented");
        return try BatteryManagerImpl.get_dischargingTime(instance);
    }

    pub fn get_level(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_level) @compileError("BatteryManagerImpl declares no get_level: BatteryManager.level is not implemented");
        return try BatteryManagerImpl.get_level(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onchargingchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(BatteryManagerImpl, "get_onchargingchange")) @compileError("BatteryManagerImpl.get_onchargingchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onchargingchange");
    }

    pub fn set_onchargingchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(BatteryManagerImpl, "set_onchargingchange")) @compileError("BatteryManagerImpl.set_onchargingchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onchargingchange", value);
    }

    pub fn get_onchargingtimechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(BatteryManagerImpl, "get_onchargingtimechange")) @compileError("BatteryManagerImpl.get_onchargingtimechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onchargingtimechange");
    }

    pub fn set_onchargingtimechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(BatteryManagerImpl, "set_onchargingtimechange")) @compileError("BatteryManagerImpl.set_onchargingtimechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onchargingtimechange", value);
    }

    pub fn get_ondischargingtimechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(BatteryManagerImpl, "get_ondischargingtimechange")) @compileError("BatteryManagerImpl.get_ondischargingtimechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "ondischargingtimechange");
    }

    pub fn set_ondischargingtimechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(BatteryManagerImpl, "set_ondischargingtimechange")) @compileError("BatteryManagerImpl.set_ondischargingtimechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "ondischargingtimechange", value);
    }

    pub fn get_onlevelchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(BatteryManagerImpl, "get_onlevelchange")) @compileError("BatteryManagerImpl.get_onlevelchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onlevelchange");
    }

    pub fn set_onlevelchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(BatteryManagerImpl, "set_onlevelchange")) @compileError("BatteryManagerImpl.set_onlevelchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onlevelchange", value);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onchargingchange", "set_onchargingtimechange", "set_ondischargingtimechange", "set_onlevelchange" };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_charging = false, // BatteryManagerImpl.get_charging is a NotImplemented stub
        .get_chargingTime = false, // BatteryManagerImpl.get_chargingTime is a NotImplemented stub
        .get_dischargingTime = false, // BatteryManagerImpl.get_dischargingTime is a NotImplemented stub
        .get_level = false, // BatteryManagerImpl.get_level is a NotImplemented stub
        .get_onchargingchange = true,
        .set_onchargingchange = true,
        .get_onchargingtimechange = true,
        .set_onchargingtimechange = true,
        .get_ondischargingtimechange = true,
        .set_ondischargingtimechange = true,
        .get_onlevelchange = true,
        .set_onlevelchange = true,
    };
};
