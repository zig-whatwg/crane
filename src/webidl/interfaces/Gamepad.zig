//! Generated from: gamepad.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GamepadImpl = @import("impls").Gamepad;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GamepadHapticActuator = @import("interfaces").GamepadHapticActuator;
const GamepadPose = @import("interfaces").GamepadPose;
const GamepadButton = @import("interfaces").GamepadButton;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const GamepadMappingType = @import("enums").GamepadMappingType;
const GamepadHand = @import("enums").GamepadHand;
const DOMString = @import("typedefs").DOMString;
const GamepadTouch = @import("dictionaries").GamepadTouch;

pub const Gamepad = struct {
    pub const Meta = struct {
        pub const name = "Gamepad";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Gamepad", implemented, .{
            .{ "id", "get_id", null },
            .{ "index", "get_index", null },
            .{ "connected", "get_connected", null },
            .{ "timestamp", "get_timestamp", null },
            .{ "mapping", "get_mapping", null },
            .{ "axes", "get_axes", null },
            .{ "buttons", "get_buttons", null },
            .{ "touches", "get_touches", null },
            .{ "vibrationActuator", "get_vibrationActuator", null },
            .{ "hand", "get_hand", null },
            .{ "hapticActuators", "get_hapticActuators", null },
            .{ "pose", "get_pose", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "vibrationActuator",
        };

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "axes",
            "buttons",
            "touches",
            "hapticActuators",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Gamepad", implemented, .{
            .{ "id", "get_id", null },
            .{ "index", "get_index", null },
            .{ "connected", "get_connected", null },
            .{ "timestamp", "get_timestamp", null },
            .{ "mapping", "get_mapping", null },
            .{ "axes", "get_axes", null },
            .{ "buttons", "get_buttons", null },
            .{ "touches", "get_touches", null },
            .{ "vibrationActuator", "get_vibrationActuator", null },
            .{ "hand", "get_hand", null },
            .{ "hapticActuators", "get_hapticActuators", null },
            .{ "pose", "get_pose", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Gamepad", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_vibrationActuator: ?*runtime.Instance = null,
            _internal: ?*GamepadImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_axes = if (implemented.get_axes) &get_axes else null,
        .get_buttons = if (implemented.get_buttons) &get_buttons else null,
        .get_connected = if (implemented.get_connected) &get_connected else null,
        .get_hand = if (implemented.get_hand) &get_hand else null,
        .get_hapticActuators = if (implemented.get_hapticActuators) &get_hapticActuators else null,
        .get_id = if (implemented.get_id) &get_id else null,
        .get_index = if (implemented.get_index) &get_index else null,
        .get_mapping = if (implemented.get_mapping) &get_mapping else null,
        .get_pose = if (implemented.get_pose) &get_pose else null,
        .get_timestamp = if (implemented.get_timestamp) &get_timestamp else null,
        .get_touches = if (implemented.get_touches) &get_touches else null,
        .get_vibrationActuator = if (implemented.get_vibrationActuator) &get_vibrationActuator else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Gamepad has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(GamepadImpl, "init") and @hasDecl(GamepadImpl, "initOwn")) @compileError("GamepadImpl defines both init and initOwn");
        if (comptime @hasDecl(GamepadImpl, "init")) return GamepadImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(GamepadImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try GamepadImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(GamepadImpl, "init")) return false;
        if (comptime @hasDecl(GamepadImpl, "construction_args")) {
            inline for (GamepadImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return false;
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(GamepadImpl, "deinit") and @hasDecl(GamepadImpl, "deinitOwn")) @compileError("GamepadImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(GamepadImpl, "deinit")) return GamepadImpl.deinit(instance);
        if (comptime @hasDecl(GamepadImpl, "deinitOwn")) GamepadImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Gamepad")) {
            if (comptime @hasDecl(impls.Gamepad, "installHooks")) impls.Gamepad.installHooks();
        }
    }

    pub fn get_id(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_id) @compileError("GamepadImpl declares no get_id: Gamepad.id is not implemented");
        return try GamepadImpl.get_id(instance);
    }

    pub fn get_index(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_index) @compileError("GamepadImpl declares no get_index: Gamepad.index is not implemented");
        return try GamepadImpl.get_index(instance);
    }

    pub fn get_connected(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_connected) @compileError("GamepadImpl declares no get_connected: Gamepad.connected is not implemented");
        return try GamepadImpl.get_connected(instance);
    }

    pub fn get_timestamp(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_timestamp) @compileError("GamepadImpl declares no get_timestamp: Gamepad.timestamp is not implemented");
        return try GamepadImpl.get_timestamp(instance);
    }

    pub fn get_mapping(instance: *runtime.Instance) anyerror!GamepadMappingType {
        if (comptime !implemented.get_mapping) @compileError("GamepadImpl declares no get_mapping: Gamepad.mapping is not implemented");
        return try GamepadImpl.get_mapping(instance);
    }

    pub fn get_axes(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_axes) @compileError("GamepadImpl declares no get_axes: Gamepad.axes is not implemented");
        return try GamepadImpl.get_axes(instance);
    }

    pub fn get_buttons(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_buttons) @compileError("GamepadImpl declares no get_buttons: Gamepad.buttons is not implemented");
        return try GamepadImpl.get_buttons(instance);
    }

    pub fn get_touches(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_touches) @compileError("GamepadImpl declares no get_touches: Gamepad.touches is not implemented");
        return try GamepadImpl.get_touches(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_vibrationActuator(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_vibrationActuator) @compileError("GamepadImpl declares no get_vibrationActuator: Gamepad.vibrationActuator is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_vibrationActuator) |cached| {
            return cached;
        }
        const value = try GamepadImpl.get_vibrationActuator(instance);
        try @import("dom").same_object_cache.made(instance, value, "vibrationActuator", .impl_keeps);
        state.own.cached_vibrationActuator = value;
        return value;
    }

    pub fn get_hand(instance: *runtime.Instance) anyerror!GamepadHand {
        if (comptime !implemented.get_hand) @compileError("GamepadImpl declares no get_hand: Gamepad.hand is not implemented");
        return try GamepadImpl.get_hand(instance);
    }

    pub fn get_hapticActuators(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_hapticActuators) @compileError("GamepadImpl declares no get_hapticActuators: Gamepad.hapticActuators is not implemented");
        return try GamepadImpl.get_hapticActuators(instance);
    }

    pub fn get_pose(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_pose) @compileError("GamepadImpl declares no get_pose: Gamepad.pose is not implemented");
        return try GamepadImpl.get_pose(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_id = false, // GamepadImpl.get_id is a NotImplemented stub
        .get_index = false, // GamepadImpl.get_index is a NotImplemented stub
        .get_connected = false, // GamepadImpl.get_connected is a NotImplemented stub
        .get_timestamp = false, // GamepadImpl.get_timestamp is a NotImplemented stub
        .get_mapping = false, // GamepadImpl.get_mapping is a NotImplemented stub
        .get_axes = false, // GamepadImpl.get_axes is a NotImplemented stub
        .get_buttons = false, // GamepadImpl.get_buttons is a NotImplemented stub
        .get_touches = false, // GamepadImpl.get_touches is a NotImplemented stub
        .get_vibrationActuator = false, // GamepadImpl.get_vibrationActuator is a NotImplemented stub
        .get_hand = false, // GamepadImpl.get_hand is a NotImplemented stub
        .get_hapticActuators = false, // GamepadImpl.get_hapticActuators is a NotImplemented stub
        .get_pose = @hasDecl(GamepadImpl, "get_pose"),
    };
};
