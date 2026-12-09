//! Generated from: webxr.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRViewGeometryImpl = @import("impls").XRViewGeometry;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const XRRigidTransform = @import("interfaces").XRRigidTransform;

pub const XRViewGeometry = struct {
    pub const Meta = struct {
        pub const name = "XRViewGeometry";
        pub const is_mixin = true;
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
        pub const properties = webidl.exposure.attributes("XRViewGeometry", implemented, .{
            .{ "projectionMatrix", "get_projectionMatrix", null },
            .{ "transform", "get_transform", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRViewGeometry", implemented, .{
            .{ "projectionMatrix", "get_projectionMatrix", null },
            .{ "transform", "get_transform", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRViewGeometry", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_transform: ?*runtime.Instance = null,
            _internal: ?*XRViewGeometryImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRViewGeometry")) {
            if (comptime @hasDecl(impls.XRViewGeometry, "installHooks")) impls.XRViewGeometry.installHooks();
        }
    }

    pub fn get_projectionMatrix(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_projectionMatrix) @compileError("XRViewGeometryImpl declares no get_projectionMatrix: XRViewGeometry.projectionMatrix is not implemented");
        return try XRViewGeometryImpl.get_projectionMatrix(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_transform(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_transform) @compileError("XRViewGeometryImpl declares no get_transform: XRViewGeometry.transform is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_transform) |cached| {
            return cached;
        }
        const value = try XRViewGeometryImpl.get_transform(instance);
        try @import("dom").same_object_cache.made(instance, value, "transform", .impl_keeps);
        state.own.cached_transform = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_projectionMatrix = false, // XRViewGeometryImpl.get_projectionMatrix is a NotImplemented stub
        .get_transform = false, // XRViewGeometryImpl.get_transform is a NotImplemented stub
    };
};
