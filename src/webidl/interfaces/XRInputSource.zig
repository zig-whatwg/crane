//! Generated from: webxr.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRInputSourceImpl = @import("impls").XRInputSource;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const XRHandedness = @import("enums").XRHandedness;
const Gamepad = @import("interfaces").Gamepad;
const XRSpace = @import("interfaces").XRSpace;
const XRHand = @import("interfaces").XRHand;
const XRTargetRayMode = @import("enums").XRTargetRayMode;
const DOMString = @import("typedefs").DOMString;

pub const XRInputSource = struct {
    pub const Meta = struct {
        pub const name = "XRInputSource";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XRInputSource", implemented, .{
            .{ "handedness", "get_handedness", null },
            .{ "targetRayMode", "get_targetRayMode", null },
            .{ "targetRaySpace", "get_targetRaySpace", null },
            .{ "gripSpace", "get_gripSpace", null },
            .{ "profiles", "get_profiles", null },
            .{ "skipRendering", "get_skipRendering", null },
            .{ "gamepad", "get_gamepad", null },
            .{ "hand", "get_hand", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "targetRaySpace",
            "gripSpace",
            "gamepad",
            "hand",
        };

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "profiles",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRInputSource", implemented, .{
            .{ "handedness", "get_handedness", null },
            .{ "targetRayMode", "get_targetRayMode", null },
            .{ "targetRaySpace", "get_targetRaySpace", null },
            .{ "gripSpace", "get_gripSpace", null },
            .{ "profiles", "get_profiles", null },
            .{ "skipRendering", "get_skipRendering", null },
            .{ "gamepad", "get_gamepad", null },
            .{ "hand", "get_hand", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRInputSource", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_targetRaySpace: ?*runtime.Instance = null,
            cached_gripSpace: ?*runtime.Instance = null,
            cached_profiles: ?runtime.JSValue = null,
            cached_gamepad: ?*runtime.Instance = null,
            cached_hand: ?*runtime.Instance = null,
            _internal: ?*XRInputSourceImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_gamepad = if (implemented.get_gamepad) &get_gamepad else null,
        .get_gripSpace = if (implemented.get_gripSpace) &get_gripSpace else null,
        .get_hand = if (implemented.get_hand) &get_hand else null,
        .get_handedness = if (implemented.get_handedness) &get_handedness else null,
        .get_profiles = if (implemented.get_profiles) &get_profiles else null,
        .get_skipRendering = if (implemented.get_skipRendering) &get_skipRendering else null,
        .get_targetRayMode = if (implemented.get_targetRayMode) &get_targetRayMode else null,
        .get_targetRaySpace = if (implemented.get_targetRaySpace) &get_targetRaySpace else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRInputSource has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRInputSourceImpl, "init") and @hasDecl(XRInputSourceImpl, "initOwn")) @compileError("XRInputSourceImpl defines both init and initOwn");
        if (comptime @hasDecl(XRInputSourceImpl, "init")) return XRInputSourceImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(XRInputSourceImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try XRInputSourceImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRInputSourceImpl, "init")) return false;
        if (comptime @hasDecl(XRInputSourceImpl, "construction_args")) {
            inline for (XRInputSourceImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRInputSourceImpl, "deinit") and @hasDecl(XRInputSourceImpl, "deinitOwn")) @compileError("XRInputSourceImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(XRInputSourceImpl, "deinit")) return XRInputSourceImpl.deinit(instance);
        if (comptime @hasDecl(XRInputSourceImpl, "deinitOwn")) XRInputSourceImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRInputSource")) {
            if (comptime @hasDecl(impls.XRInputSource, "installHooks")) impls.XRInputSource.installHooks();
        }
    }

    pub fn get_handedness(instance: *runtime.Instance) anyerror!XRHandedness {
        if (comptime !implemented.get_handedness) @compileError("XRInputSourceImpl declares no get_handedness: XRInputSource.handedness is not implemented");
        return try XRInputSourceImpl.get_handedness(instance);
    }

    pub fn get_targetRayMode(instance: *runtime.Instance) anyerror!XRTargetRayMode {
        if (comptime !implemented.get_targetRayMode) @compileError("XRInputSourceImpl declares no get_targetRayMode: XRInputSource.targetRayMode is not implemented");
        return try XRInputSourceImpl.get_targetRayMode(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_targetRaySpace(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_targetRaySpace) @compileError("XRInputSourceImpl declares no get_targetRaySpace: XRInputSource.targetRaySpace is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_targetRaySpace) |cached| {
            return cached;
        }
        const value = try XRInputSourceImpl.get_targetRaySpace(instance);
        try @import("dom").same_object_cache.made(instance, value, "targetRaySpace", .impl_keeps);
        state.own.cached_targetRaySpace = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_gripSpace(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_gripSpace) @compileError("XRInputSourceImpl declares no get_gripSpace: XRInputSource.gripSpace is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_gripSpace) |cached| {
            return cached;
        }
        const value = try XRInputSourceImpl.get_gripSpace(instance);
        if (value) |child| try @import("dom").same_object_cache.made(instance, child, "gripSpace", .impl_keeps);
        state.own.cached_gripSpace = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_profiles(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_profiles) @compileError("XRInputSourceImpl declares no get_profiles: XRInputSource.profiles is not implemented");
        return try XRInputSourceImpl.get_profiles(instance);
    }

    pub fn get_skipRendering(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_skipRendering) @compileError("XRInputSourceImpl declares no get_skipRendering: XRInputSource.skipRendering is not implemented");
        return try XRInputSourceImpl.get_skipRendering(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_gamepad(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_gamepad) @compileError("XRInputSourceImpl declares no get_gamepad: XRInputSource.gamepad is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_gamepad) |cached| {
            return cached;
        }
        const value = try XRInputSourceImpl.get_gamepad(instance);
        if (value) |child| try @import("dom").same_object_cache.made(instance, child, "gamepad", .impl_keeps);
        state.own.cached_gamepad = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_hand(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_hand) @compileError("XRInputSourceImpl declares no get_hand: XRInputSource.hand is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_hand) |cached| {
            return cached;
        }
        const value = try XRInputSourceImpl.get_hand(instance);
        if (value) |child| try @import("dom").same_object_cache.made(instance, child, "hand", .impl_keeps);
        state.own.cached_hand = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_handedness = false, // XRInputSourceImpl.get_handedness is a NotImplemented stub
        .get_targetRayMode = false, // XRInputSourceImpl.get_targetRayMode is a NotImplemented stub
        .get_targetRaySpace = false, // XRInputSourceImpl.get_targetRaySpace is a NotImplemented stub
        .get_gripSpace = @hasDecl(XRInputSourceImpl, "get_gripSpace"),
        .get_profiles = false, // XRInputSourceImpl.get_profiles is a NotImplemented stub
        .get_skipRendering = false, // XRInputSourceImpl.get_skipRendering is a NotImplemented stub
        .get_gamepad = @hasDecl(XRInputSourceImpl, "get_gamepad"),
        .get_hand = @hasDecl(XRInputSourceImpl, "get_hand"),
    };
};
