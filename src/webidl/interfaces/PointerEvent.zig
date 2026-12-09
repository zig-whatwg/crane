//! Generated from: pointerevents.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PointerEventImpl = @import("impls").PointerEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const MouseEvent = @import("interfaces").MouseEvent;
const UIEventInit = @import("dictionaries").UIEventInit;
const Window = @import("interfaces").Window;
const PointerEventInit = @import("dictionaries").PointerEventInit;
const EventTarget = @import("interfaces").EventTarget;
const InputDeviceCapabilities = @import("interfaces").InputDeviceCapabilities;
const MouseEventInit = @import("dictionaries").MouseEventInit;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const DOMString = @import("typedefs").DOMString;

pub const PointerEvent = struct {
    pub const Meta = struct {
        pub const name = "PointerEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = MouseEvent.State;
        pub const ParentInterface = MouseEvent;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PointerEvent", implemented, .{
            .{ "pointerId", "get_pointerId", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "pressure", "get_pressure", null },
            .{ "tangentialPressure", "get_tangentialPressure", null },
            .{ "tiltX", "get_tiltX", null },
            .{ "tiltY", "get_tiltY", null },
            .{ "twist", "get_twist", null },
            .{ "altitudeAngle", "get_altitudeAngle", null },
            .{ "azimuthAngle", "get_azimuthAngle", null },
            .{ "pointerType", "get_pointerType", null },
            .{ "isPrimary", "get_isPrimary", null },
            .{ "persistentDeviceId", "get_persistentDeviceId", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getCoalescedEvents", "call_getCoalescedEvents", 0 },
            .{ "getPredictedEvents", "call_getPredictedEvents", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getCoalescedEvents",
            "getPredictedEvents",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
            "initUIEvent",
            "getModifierState",
            "initMouseEvent",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PointerEvent", implemented, .{
            .{ "pointerId", "get_pointerId", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "pressure", "get_pressure", null },
            .{ "tangentialPressure", "get_tangentialPressure", null },
            .{ "tiltX", "get_tiltX", null },
            .{ "tiltY", "get_tiltY", null },
            .{ "twist", "get_twist", null },
            .{ "altitudeAngle", "get_altitudeAngle", null },
            .{ "azimuthAngle", "get_azimuthAngle", null },
            .{ "pointerType", "get_pointerType", null },
            .{ "isPrimary", "get_isPrimary", null },
            .{ "persistentDeviceId", "get_persistentDeviceId", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PointerEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "getCoalescedEvents",
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            pointerId: i32 = undefined,
            width: f64 = undefined,
            height: f64 = undefined,
            pressure: f32 = undefined,
            tangentialPressure: f32 = undefined,
            tiltX: i32 = undefined,
            tiltY: i32 = undefined,
            twist: i32 = undefined,
            altitudeAngle: f64 = undefined,
            azimuthAngle: f64 = undefined,
            pointerType: runtime.DOMString = undefined,
            isPrimary: bool = undefined,
            persistentDeviceId: i32 = undefined,
            _internal: ?*PointerEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_altitudeAngle = if (implemented.get_altitudeAngle) &get_altitudeAngle else null,
        .get_azimuthAngle = if (implemented.get_azimuthAngle) &get_azimuthAngle else null,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_isPrimary = if (implemented.get_isPrimary) &get_isPrimary else null,
        .get_persistentDeviceId = if (implemented.get_persistentDeviceId) &get_persistentDeviceId else null,
        .get_pointerId = if (implemented.get_pointerId) &get_pointerId else null,
        .get_pointerType = if (implemented.get_pointerType) &get_pointerType else null,
        .get_pressure = if (implemented.get_pressure) &get_pressure else null,
        .get_tangentialPressure = if (implemented.get_tangentialPressure) &get_tangentialPressure else null,
        .get_tiltX = if (implemented.get_tiltX) &get_tiltX else null,
        .get_tiltY = if (implemented.get_tiltY) &get_tiltY else null,
        .get_twist = if (implemented.get_twist) &get_twist else null,
        .get_width = if (implemented.get_width) &get_width else null,

        .call_getCoalescedEvents = if (implemented.call_getCoalescedEvents) &call_getCoalescedEvents else null,
        .call_getPredictedEvents = if (implemented.call_getPredictedEvents) &call_getPredictedEvents else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PointerEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PointerEventImpl, "init") and @hasDecl(PointerEventImpl, "initOwn")) @compileError("PointerEventImpl defines both init and initOwn");
        if (comptime @hasDecl(PointerEventImpl, "init")) return PointerEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(PointerEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try PointerEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PointerEventImpl, "init")) return false;
        if (comptime @hasDecl(PointerEventImpl, "construction_args")) {
            inline for (PointerEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PointerEventImpl, "deinit") and @hasDecl(PointerEventImpl, "deinitOwn")) @compileError("PointerEventImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PointerEventImpl, "deinit")) return PointerEventImpl.deinit(instance);
        if (comptime @hasDecl(PointerEventImpl, "deinitOwn")) PointerEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PointerEvent")) {
            if (comptime @hasDecl(impls.PointerEvent, "installHooks")) impls.PointerEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: webidl.Opt(PointerEventInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("PointerEventImpl declares no call_constructor: PointerEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(PointerEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try PointerEventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try PointerEventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    pub fn get_pointerId(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_pointerId) @compileError("PointerEventImpl declares no get_pointerId: PointerEvent.pointerId is not implemented");
        return try PointerEventImpl.get_pointerId(instance);
    }

    pub fn get_width(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_width) @compileError("PointerEventImpl declares no get_width: PointerEvent.width is not implemented");
        return try PointerEventImpl.get_width(instance);
    }

    pub fn get_height(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_height) @compileError("PointerEventImpl declares no get_height: PointerEvent.height is not implemented");
        return try PointerEventImpl.get_height(instance);
    }

    pub fn get_pressure(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_pressure) @compileError("PointerEventImpl declares no get_pressure: PointerEvent.pressure is not implemented");
        return try PointerEventImpl.get_pressure(instance);
    }

    pub fn get_tangentialPressure(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_tangentialPressure) @compileError("PointerEventImpl declares no get_tangentialPressure: PointerEvent.tangentialPressure is not implemented");
        return try PointerEventImpl.get_tangentialPressure(instance);
    }

    pub fn get_tiltX(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_tiltX) @compileError("PointerEventImpl declares no get_tiltX: PointerEvent.tiltX is not implemented");
        return try PointerEventImpl.get_tiltX(instance);
    }

    pub fn get_tiltY(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_tiltY) @compileError("PointerEventImpl declares no get_tiltY: PointerEvent.tiltY is not implemented");
        return try PointerEventImpl.get_tiltY(instance);
    }

    pub fn get_twist(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_twist) @compileError("PointerEventImpl declares no get_twist: PointerEvent.twist is not implemented");
        return try PointerEventImpl.get_twist(instance);
    }

    pub fn get_altitudeAngle(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_altitudeAngle) @compileError("PointerEventImpl declares no get_altitudeAngle: PointerEvent.altitudeAngle is not implemented");
        return try PointerEventImpl.get_altitudeAngle(instance);
    }

    pub fn get_azimuthAngle(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_azimuthAngle) @compileError("PointerEventImpl declares no get_azimuthAngle: PointerEvent.azimuthAngle is not implemented");
        return try PointerEventImpl.get_azimuthAngle(instance);
    }

    pub fn get_pointerType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_pointerType) @compileError("PointerEventImpl declares no get_pointerType: PointerEvent.pointerType is not implemented");
        return try PointerEventImpl.get_pointerType(instance);
    }

    pub fn get_isPrimary(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isPrimary) @compileError("PointerEventImpl declares no get_isPrimary: PointerEvent.isPrimary is not implemented");
        return try PointerEventImpl.get_isPrimary(instance);
    }

    pub fn get_persistentDeviceId(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_persistentDeviceId) @compileError("PointerEventImpl declares no get_persistentDeviceId: PointerEvent.persistentDeviceId is not implemented");
        return try PointerEventImpl.get_persistentDeviceId(instance);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_getCoalescedEvents(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getCoalescedEvents) @compileError("PointerEventImpl declares no call_getCoalescedEvents: PointerEvent.getCoalescedEvents is not implemented");
        return try PointerEventImpl.call_getCoalescedEvents(instance);
    }

    pub fn call_getPredictedEvents(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getPredictedEvents) @compileError("PointerEventImpl declares no call_getPredictedEvents: PointerEvent.getPredictedEvents is not implemented");
        return try PointerEventImpl.call_getPredictedEvents(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_pointerId = @hasDecl(PointerEventImpl, "get_pointerId"),
        .get_width = @hasDecl(PointerEventImpl, "get_width"),
        .get_height = @hasDecl(PointerEventImpl, "get_height"),
        .get_pressure = @hasDecl(PointerEventImpl, "get_pressure"),
        .get_tangentialPressure = @hasDecl(PointerEventImpl, "get_tangentialPressure"),
        .get_tiltX = @hasDecl(PointerEventImpl, "get_tiltX"),
        .get_tiltY = @hasDecl(PointerEventImpl, "get_tiltY"),
        .get_twist = @hasDecl(PointerEventImpl, "get_twist"),
        .get_altitudeAngle = @hasDecl(PointerEventImpl, "get_altitudeAngle"),
        .get_azimuthAngle = @hasDecl(PointerEventImpl, "get_azimuthAngle"),
        .get_pointerType = @hasDecl(PointerEventImpl, "get_pointerType"),
        .get_isPrimary = @hasDecl(PointerEventImpl, "get_isPrimary"),
        .get_persistentDeviceId = @hasDecl(PointerEventImpl, "get_persistentDeviceId"),
        .call_getCoalescedEvents = @hasDecl(PointerEventImpl, "call_getCoalescedEvents"),
        .call_getPredictedEvents = @hasDecl(PointerEventImpl, "call_getPredictedEvents"),
        .call_constructor = @hasDecl(PointerEventImpl, "call_constructor"),
    };
};
