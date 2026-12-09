//! Generated from: generic-sensor.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SensorImpl = @import("impls").Sensor;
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
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const Sensor = struct {
    pub const Meta = struct {
        pub const name = "Sensor";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "DedicatedWorker", "Window" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .DedicatedWorker = true,
            .Window = true,
        };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"DedicatedWorker"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Sensor", implemented, .{
            .{ "activated", "get_activated", null },
            .{ "hasReading", "get_hasReading", null },
            .{ "timestamp", "get_timestamp", null },
            .{ "onreading", "get_onreading", "set_onreading" },
            .{ "onactivate", "get_onactivate", "set_onactivate" },
            .{ "onerror", "get_onerror", "set_onerror" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "start", "call_start", 0 },
            .{ "stop", "call_stop", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "start",
            "stop",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Sensor", implemented, .{
            .{ "activated", "get_activated", null },
            .{ "hasReading", "get_hasReading", null },
            .{ "timestamp", "get_timestamp", null },
            .{ "onreading", "get_onreading", "set_onreading" },
            .{ "onactivate", "get_onactivate", "set_onactivate" },
            .{ "onerror", "get_onerror", "set_onerror" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Sensor", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SensorImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_activated = if (implemented.get_activated) &get_activated else null,
        .get_hasReading = if (implemented.get_hasReading) &get_hasReading else null,
        .get_onactivate = if (implemented.get_onactivate) &get_onactivate else null,
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_onreading = if (implemented.get_onreading) &get_onreading else null,
        .get_timestamp = if (implemented.get_timestamp) &get_timestamp else null,

        .set_onactivate = if (implemented.set_onactivate) &set_onactivate else null,
        .set_onerror = if (implemented.set_onerror) &set_onerror else null,
        .set_onreading = if (implemented.set_onreading) &set_onreading else null,

        .call_start = if (implemented.call_start) &call_start else null,
        .call_stop = if (implemented.call_stop) &call_stop else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Sensor has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SensorImpl, "init") and @hasDecl(SensorImpl, "initOwn")) @compileError("SensorImpl defines both init and initOwn");
        if (comptime @hasDecl(SensorImpl, "init")) return SensorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SensorImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SensorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SensorImpl, "init")) return false;
        if (comptime @hasDecl(SensorImpl, "construction_args")) {
            inline for (SensorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SensorImpl, "deinit") and @hasDecl(SensorImpl, "deinitOwn")) @compileError("SensorImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SensorImpl, "deinit")) return SensorImpl.deinit(instance);
        if (comptime @hasDecl(SensorImpl, "deinitOwn")) SensorImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Sensor")) {
            if (comptime @hasDecl(impls.Sensor, "installHooks")) impls.Sensor.installHooks();
        }
    }

    pub fn get_activated(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_activated) @compileError("SensorImpl declares no get_activated: Sensor.activated is not implemented");
        return try SensorImpl.get_activated(instance);
    }

    pub fn get_hasReading(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_hasReading) @compileError("SensorImpl declares no get_hasReading: Sensor.hasReading is not implemented");
        return try SensorImpl.get_hasReading(instance);
    }

    pub fn get_timestamp(instance: *runtime.Instance) anyerror!?DOMHighResTimeStamp {
        if (comptime !implemented.get_timestamp) @compileError("SensorImpl declares no get_timestamp: Sensor.timestamp is not implemented");
        return try SensorImpl.get_timestamp(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onreading(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SensorImpl, "get_onreading")) @compileError("SensorImpl.get_onreading was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onreading");
    }

    pub fn set_onreading(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SensorImpl, "set_onreading")) @compileError("SensorImpl.set_onreading was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onreading", value);
    }

    pub fn get_onactivate(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SensorImpl, "get_onactivate")) @compileError("SensorImpl.get_onactivate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onactivate");
    }

    pub fn set_onactivate(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SensorImpl, "set_onactivate")) @compileError("SensorImpl.set_onactivate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onactivate", value);
    }

    pub fn get_onerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SensorImpl, "get_onerror")) @compileError("SensorImpl.get_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onerror");
    }

    pub fn set_onerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SensorImpl, "set_onerror")) @compileError("SensorImpl.set_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onerror", value);
    }

    pub fn call_start(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_start) @compileError("SensorImpl declares no call_start: Sensor.start is not implemented");
        return try SensorImpl.call_start(instance);
    }

    pub fn call_stop(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_stop) @compileError("SensorImpl declares no call_stop: Sensor.stop is not implemented");
        return try SensorImpl.call_stop(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onreading", "set_onactivate", "set_onerror" };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_activated = false, // SensorImpl.get_activated is a NotImplemented stub
        .get_hasReading = false, // SensorImpl.get_hasReading is a NotImplemented stub
        .get_timestamp = @hasDecl(SensorImpl, "get_timestamp"),
        .get_onreading = true,
        .set_onreading = true,
        .get_onactivate = true,
        .set_onactivate = true,
        .get_onerror = true,
        .set_onerror = true,
        .call_start = false, // SensorImpl.call_start is a NotImplemented stub
        .call_stop = false, // SensorImpl.call_stop is a NotImplemented stub
    };
};
