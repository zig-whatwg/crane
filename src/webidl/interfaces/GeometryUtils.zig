//! Generated from: cssom-view.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GeometryUtilsImpl = @import("impls").GeometryUtils;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMPoint = @import("interfaces").DOMPoint;
const BoxQuadOptions = @import("dictionaries").BoxQuadOptions;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const DOMQuadInit = @import("dictionaries").DOMQuadInit;
const DOMPointInit = @import("dictionaries").DOMPointInit;
const GeometryNode = @import("typedefs").GeometryNode;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;

pub const GeometryUtils = struct {
    pub const Meta = struct {
        pub const name = "GeometryUtils";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("GeometryUtils", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getBoxQuads", "call_getBoxQuads", 0 },
            .{ "convertQuadFromNode", "call_convertQuadFromNode", 2 },
            .{ "convertRectFromNode", "call_convertRectFromNode", 2 },
            .{ "convertPointFromNode", "call_convertPointFromNode", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getBoxQuads",
            "convertQuadFromNode",
            "convertRectFromNode",
            "convertPointFromNode",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GeometryUtils", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GeometryUtils", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GeometryUtilsImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GeometryUtils")) {
            if (comptime @hasDecl(impls.GeometryUtils, "installHooks")) impls.GeometryUtils.installHooks();
        }
    }

    pub fn call_convertQuadFromNode(instance: *runtime.Instance, quad: DOMQuadInit, from: GeometryNode, options: webidl.Opt(ConvertCoordinateOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_convertQuadFromNode) @compileError("GeometryUtilsImpl declares no call_convertQuadFromNode: GeometryUtils.convertQuadFromNode is not implemented");

        return try GeometryUtilsImpl.call_convertQuadFromNode(instance, quad, from, options);
    }

    pub fn call_convertRectFromNode(instance: *runtime.Instance, rect: *runtime.Instance, from: GeometryNode, options: webidl.Opt(ConvertCoordinateOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_convertRectFromNode) @compileError("GeometryUtilsImpl declares no call_convertRectFromNode: GeometryUtils.convertRectFromNode is not implemented");

        return try GeometryUtilsImpl.call_convertRectFromNode(instance, rect, from, options);
    }

    pub fn call_getBoxQuads(instance: *runtime.Instance, options: webidl.Opt(BoxQuadOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getBoxQuads) @compileError("GeometryUtilsImpl declares no call_getBoxQuads: GeometryUtils.getBoxQuads is not implemented");

        return try GeometryUtilsImpl.call_getBoxQuads(instance, options);
    }

    pub fn call_convertPointFromNode(instance: *runtime.Instance, point: DOMPointInit, from: GeometryNode, options: webidl.Opt(ConvertCoordinateOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_convertPointFromNode) @compileError("GeometryUtilsImpl declares no call_convertPointFromNode: GeometryUtils.convertPointFromNode is not implemented");

        return try GeometryUtilsImpl.call_convertPointFromNode(instance, point, from, options);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_convertRectFromNode", 0, "DOMRectReadOnly" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_convertQuadFromNode = false, // GeometryUtilsImpl.call_convertQuadFromNode is a NotImplemented stub
        .call_convertRectFromNode = false, // GeometryUtilsImpl.call_convertRectFromNode is a NotImplemented stub
        .call_getBoxQuads = @hasDecl(GeometryUtilsImpl, "call_getBoxQuads"),
        .call_convertPointFromNode = false, // GeometryUtilsImpl.call_convertPointFromNode is a NotImplemented stub
    };
};
