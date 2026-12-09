//! Generated from: orientation-event.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DeviceMotionEventImpl = @import("impls").DeviceMotionEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const PermissionState = @import("enums").PermissionState;
const DeviceMotionEventRotationRate = @import("interfaces").DeviceMotionEventRotationRate;
const DeviceMotionEventInit = @import("dictionaries").DeviceMotionEventInit;
const EventTarget = @import("interfaces").EventTarget;
const DeviceMotionEventAcceleration = @import("interfaces").DeviceMotionEventAcceleration;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const DOMString = @import("typedefs").DOMString;

pub const DeviceMotionEvent = struct {
    pub const Meta = struct {
        pub const name = "DeviceMotionEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Event.State;
        pub const ParentInterface = Event;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("DeviceMotionEvent", implemented, .{
            .{ "acceleration", "get_acceleration", null },
            .{ "accelerationIncludingGravity", "get_accelerationIncludingGravity", null },
            .{ "rotationRate", "get_rotationRate", null },
            .{ "interval", "get_interval", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "requestPermission", "call_static_requestPermission", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "requestPermission",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("DeviceMotionEvent", implemented, .{
            .{ "acceleration", "get_acceleration", null },
            .{ "accelerationIncludingGravity", "get_accelerationIncludingGravity", null },
            .{ "rotationRate", "get_rotationRate", null },
            .{ "interval", "get_interval", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("DeviceMotionEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*DeviceMotionEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_acceleration = if (implemented.get_acceleration) &get_acceleration else null,
        .get_accelerationIncludingGravity = if (implemented.get_accelerationIncludingGravity) &get_accelerationIncludingGravity else null,
        .get_interval = if (implemented.get_interval) &get_interval else null,
        .get_rotationRate = if (implemented.get_rotationRate) &get_rotationRate else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("DeviceMotionEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(DeviceMotionEventImpl, "init") and @hasDecl(DeviceMotionEventImpl, "initOwn")) @compileError("DeviceMotionEventImpl defines both init and initOwn");
        if (comptime @hasDecl(DeviceMotionEventImpl, "init")) return DeviceMotionEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(DeviceMotionEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try DeviceMotionEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(DeviceMotionEventImpl, "init")) return false;
        if (comptime @hasDecl(DeviceMotionEventImpl, "construction_args")) {
            inline for (DeviceMotionEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(DeviceMotionEventImpl, "deinit") and @hasDecl(DeviceMotionEventImpl, "deinitOwn")) @compileError("DeviceMotionEventImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(DeviceMotionEventImpl, "deinit")) return DeviceMotionEventImpl.deinit(instance);
        if (comptime @hasDecl(DeviceMotionEventImpl, "deinitOwn")) DeviceMotionEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "DeviceMotionEvent")) {
            if (comptime @hasDecl(impls.DeviceMotionEvent, "installHooks")) impls.DeviceMotionEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: webidl.Opt(DeviceMotionEventInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("DeviceMotionEventImpl declares no call_constructor: DeviceMotionEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(DeviceMotionEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try DeviceMotionEventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try DeviceMotionEventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    pub fn get_acceleration(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_acceleration) @compileError("DeviceMotionEventImpl declares no get_acceleration: DeviceMotionEvent.acceleration is not implemented");
        return try DeviceMotionEventImpl.get_acceleration(instance);
    }

    pub fn get_accelerationIncludingGravity(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_accelerationIncludingGravity) @compileError("DeviceMotionEventImpl declares no get_accelerationIncludingGravity: DeviceMotionEvent.accelerationIncludingGravity is not implemented");
        return try DeviceMotionEventImpl.get_accelerationIncludingGravity(instance);
    }

    pub fn get_rotationRate(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_rotationRate) @compileError("DeviceMotionEventImpl declares no get_rotationRate: DeviceMotionEvent.rotationRate is not implemented");
        return try DeviceMotionEventImpl.get_rotationRate(instance);
    }

    pub fn get_interval(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_interval) @compileError("DeviceMotionEventImpl declares no get_interval: DeviceMotionEvent.interval is not implemented");
        return try DeviceMotionEventImpl.get_interval(instance);
    }

    pub fn call_static_requestPermission(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_requestPermission) @compileError("DeviceMotionEventImpl declares no call_static_requestPermission: DeviceMotionEvent.requestPermission is not implemented");
        return try DeviceMotionEventImpl.call_static_requestPermission(instance);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_static_requestPermission",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_acceleration = @hasDecl(DeviceMotionEventImpl, "get_acceleration"),
        .get_accelerationIncludingGravity = @hasDecl(DeviceMotionEventImpl, "get_accelerationIncludingGravity"),
        .get_rotationRate = @hasDecl(DeviceMotionEventImpl, "get_rotationRate"),
        .get_interval = false, // DeviceMotionEventImpl.get_interval is a NotImplemented stub
        .call_static_requestPermission = false, // DeviceMotionEventImpl.call_static_requestPermission is a NotImplemented stub
        .call_constructor = @hasDecl(DeviceMotionEventImpl, "call_constructor"),
    };
};
