//! Generated from: webxr.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRViewImpl = @import("impls").XRView;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const XRViewGeometry = @import("mixins").XRViewGeometry;
const XRRigidTransform = @import("interfaces").XRRigidTransform;
const XREye = @import("enums").XREye;
const XRCamera = @import("interfaces").XRCamera;

pub const XRView = struct {
    pub const Meta = struct {
        pub const name = "XRView";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            XRViewGeometry,
        };
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XRView", implemented, .{
            .{ "eye", "get_eye", null },
            .{ "index", "get_index", null },
            .{ "recommendedViewportScale", "get_recommendedViewportScale", null },
            .{ "camera", "get_camera", null },
            .{ "isFirstPersonObserver", "get_isFirstPersonObserver", null },
            .{ "projectionMatrix", "get_projectionMatrix", null },
            .{ "transform", "get_transform", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "camera",
            "transform",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "requestViewportScale", "call_requestViewportScale", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "requestViewportScale",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRView", implemented, .{
            .{ "eye", "get_eye", null },
            .{ "index", "get_index", null },
            .{ "recommendedViewportScale", "get_recommendedViewportScale", null },
            .{ "camera", "get_camera", null },
            .{ "isFirstPersonObserver", "get_isFirstPersonObserver", null },
            .{ "projectionMatrix", "get_projectionMatrix", null },
            .{ "transform", "get_transform", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRView", implemented, .{});

        pub const has_constructor = false;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "projectionMatrix",
            "transform",
        };
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "projectionMatrix", .{"Window"} },
            .{ "transform", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_camera: ?*runtime.Instance = null,
            cached_transform: ?*runtime.Instance = null,
            _internal: ?*XRViewImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_camera = if (implemented.get_camera) &get_camera else null,
        .get_eye = if (implemented.get_eye) &get_eye else null,
        .get_index = if (implemented.get_index) &get_index else null,
        .get_isFirstPersonObserver = if (implemented.get_isFirstPersonObserver) &get_isFirstPersonObserver else null,
        .get_projectionMatrix = if (implemented.get_projectionMatrix) &get_projectionMatrix else null,
        .get_recommendedViewportScale = if (implemented.get_recommendedViewportScale) &get_recommendedViewportScale else null,
        .get_transform = if (implemented.get_transform) &get_transform else null,

        .call_requestViewportScale = if (implemented.call_requestViewportScale) &call_requestViewportScale else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRView has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRViewImpl, "init") and @hasDecl(XRViewImpl, "initOwn")) @compileError("XRViewImpl defines both init and initOwn");
        if (comptime @hasDecl(XRViewImpl, "init")) return XRViewImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(XRViewImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try XRViewImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRViewImpl, "init")) return false;
        if (comptime @hasDecl(XRViewImpl, "construction_args")) {
            inline for (XRViewImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRViewImpl, "deinit") and @hasDecl(XRViewImpl, "deinitOwn")) @compileError("XRViewImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(XRViewImpl, "deinit")) return XRViewImpl.deinit(instance);
        if (comptime @hasDecl(XRViewImpl, "deinitOwn")) XRViewImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRView")) {
            if (comptime @hasDecl(impls.XRView, "installHooks")) impls.XRView.installHooks();
        }
    }

    pub fn get_eye(instance: *runtime.Instance) anyerror!XREye {
        if (comptime !implemented.get_eye) @compileError("XRViewImpl declares no get_eye: XRView.eye is not implemented");
        return try XRViewImpl.get_eye(instance);
    }

    pub fn get_index(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_index) @compileError("XRViewImpl declares no get_index: XRView.index is not implemented");
        return try XRViewImpl.get_index(instance);
    }

    pub fn get_recommendedViewportScale(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_recommendedViewportScale) @compileError("XRViewImpl declares no get_recommendedViewportScale: XRView.recommendedViewportScale is not implemented");
        return try XRViewImpl.get_recommendedViewportScale(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_camera(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_camera) @compileError("XRViewImpl declares no get_camera: XRView.camera is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_camera) |cached| {
            return cached;
        }
        const value = try XRViewImpl.get_camera(instance);
        if (value) |child| try @import("dom").same_object_cache.made(instance, child, "camera", .impl_keeps);
        state.own.cached_camera = value;
        return value;
    }

    pub fn get_isFirstPersonObserver(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isFirstPersonObserver) @compileError("XRViewImpl declares no get_isFirstPersonObserver: XRView.isFirstPersonObserver is not implemented");
        return try XRViewImpl.get_isFirstPersonObserver(instance);
    }

    /// Extended attributes: [SecureContext], [Exposed=Window]
    pub const get_projectionMatrix = mixins.XRViewGeometry.get_projectionMatrix;

    /// Extended attributes: [SameObject], [SecureContext], [Exposed=Window]
    pub fn get_transform(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_transform) |cached| {
            return cached;
        }
        const value = try mixins.XRViewGeometry.get_transform(instance);
        try @import("dom").same_object_cache.made(instance, value, "transform", .impl_keeps);
        state.own.cached_transform = value;
        return value;
    }

    pub fn call_requestViewportScale(instance: *runtime.Instance, scale: ?f64) anyerror!void {
        if (comptime !implemented.call_requestViewportScale) @compileError("XRViewImpl declares no call_requestViewportScale: XRView.requestViewportScale is not implemented");

        return try XRViewImpl.call_requestViewportScale(instance, scale);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "call_requestViewportScale", 0b1 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_eye = false, // XRViewImpl.get_eye is a NotImplemented stub
        .get_index = false, // XRViewImpl.get_index is a NotImplemented stub
        .get_recommendedViewportScale = @hasDecl(XRViewImpl, "get_recommendedViewportScale"),
        .get_camera = @hasDecl(XRViewImpl, "get_camera"),
        .get_isFirstPersonObserver = false, // XRViewImpl.get_isFirstPersonObserver is a NotImplemented stub
        .get_projectionMatrix = mixins.XRViewGeometry.implemented.get_projectionMatrix,
        .get_transform = mixins.XRViewGeometry.implemented.get_transform,
        .call_requestViewportScale = false, // XRViewImpl.call_requestViewportScale is a NotImplemented stub
    };
};
