//! Generated from: webxr.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRPoseImpl = @import("impls").XRPose;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const XRRigidTransform = @import("interfaces").XRRigidTransform;
const DOMPointReadOnly = @import("interfaces").DOMPointReadOnly;

pub const XRPose = struct {
    pub const Meta = struct {
        pub const name = "XRPose";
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
        pub const properties = webidl.exposure.attributes("XRPose", implemented, .{
            .{ "transform", "get_transform", null },
            .{ "linearVelocity", "get_linearVelocity", null },
            .{ "angularVelocity", "get_angularVelocity", null },
            .{ "emulatedPosition", "get_emulatedPosition", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "transform",
            "linearVelocity",
            "angularVelocity",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRPose", implemented, .{
            .{ "transform", "get_transform", null },
            .{ "linearVelocity", "get_linearVelocity", null },
            .{ "angularVelocity", "get_angularVelocity", null },
            .{ "emulatedPosition", "get_emulatedPosition", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRPose", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_transform: ?*runtime.Instance = null,
            cached_linearVelocity: ?*runtime.Instance = null,
            cached_angularVelocity: ?*runtime.Instance = null,
            _internal: ?*XRPoseImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_angularVelocity = if (implemented.get_angularVelocity) &get_angularVelocity else null,
        .get_emulatedPosition = if (implemented.get_emulatedPosition) &get_emulatedPosition else null,
        .get_linearVelocity = if (implemented.get_linearVelocity) &get_linearVelocity else null,
        .get_transform = if (implemented.get_transform) &get_transform else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRPose has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRPoseImpl, "init") and @hasDecl(XRPoseImpl, "initOwn")) @compileError("XRPoseImpl defines both init and initOwn");
        if (comptime @hasDecl(XRPoseImpl, "init")) return XRPoseImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(XRPoseImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try XRPoseImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRPoseImpl, "init")) return false;
        if (comptime @hasDecl(XRPoseImpl, "construction_args")) {
            inline for (XRPoseImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRPoseImpl, "deinit") and @hasDecl(XRPoseImpl, "deinitOwn")) @compileError("XRPoseImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(XRPoseImpl, "deinit")) return XRPoseImpl.deinit(instance);
        if (comptime @hasDecl(XRPoseImpl, "deinitOwn")) XRPoseImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRPose")) {
            if (comptime @hasDecl(impls.XRPose, "installHooks")) impls.XRPose.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_transform(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_transform) @compileError("XRPoseImpl declares no get_transform: XRPose.transform is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_transform) |cached| {
            return cached;
        }
        const value = try XRPoseImpl.get_transform(instance);
        try @import("dom").same_object_cache.made(instance, value, "transform", .impl_keeps);
        state.own.cached_transform = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_linearVelocity(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_linearVelocity) @compileError("XRPoseImpl declares no get_linearVelocity: XRPose.linearVelocity is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_linearVelocity) |cached| {
            return cached;
        }
        const value = try XRPoseImpl.get_linearVelocity(instance);
        if (value) |child| try @import("dom").same_object_cache.made(instance, child, "linearVelocity", .impl_keeps);
        state.own.cached_linearVelocity = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_angularVelocity(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_angularVelocity) @compileError("XRPoseImpl declares no get_angularVelocity: XRPose.angularVelocity is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_angularVelocity) |cached| {
            return cached;
        }
        const value = try XRPoseImpl.get_angularVelocity(instance);
        if (value) |child| try @import("dom").same_object_cache.made(instance, child, "angularVelocity", .impl_keeps);
        state.own.cached_angularVelocity = value;
        return value;
    }

    pub fn get_emulatedPosition(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_emulatedPosition) @compileError("XRPoseImpl declares no get_emulatedPosition: XRPose.emulatedPosition is not implemented");
        return try XRPoseImpl.get_emulatedPosition(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_transform = false, // XRPoseImpl.get_transform is a NotImplemented stub
        .get_linearVelocity = @hasDecl(XRPoseImpl, "get_linearVelocity"),
        .get_angularVelocity = @hasDecl(XRPoseImpl, "get_angularVelocity"),
        .get_emulatedPosition = false, // XRPoseImpl.get_emulatedPosition is a NotImplemented stub
    };
};
