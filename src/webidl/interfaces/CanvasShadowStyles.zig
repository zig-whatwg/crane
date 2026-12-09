//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasShadowStylesImpl = @import("impls").CanvasShadowStyles;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const CanvasShadowStyles = struct {
    pub const Meta = struct {
        pub const name = "CanvasShadowStyles";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CanvasShadowStyles", implemented, .{
            .{ "shadowOffsetX", "get_shadowOffsetX", "set_shadowOffsetX" },
            .{ "shadowOffsetY", "get_shadowOffsetY", "set_shadowOffsetY" },
            .{ "shadowBlur", "get_shadowBlur", "set_shadowBlur" },
            .{ "shadowColor", "get_shadowColor", "set_shadowColor" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CanvasShadowStyles", implemented, .{
            .{ "shadowOffsetX", "get_shadowOffsetX", "set_shadowOffsetX" },
            .{ "shadowOffsetY", "get_shadowOffsetY", "set_shadowOffsetY" },
            .{ "shadowBlur", "get_shadowBlur", "set_shadowBlur" },
            .{ "shadowColor", "get_shadowColor", "set_shadowColor" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CanvasShadowStyles", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CanvasShadowStylesImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CanvasShadowStyles")) {
            if (comptime @hasDecl(impls.CanvasShadowStyles, "installHooks")) impls.CanvasShadowStyles.installHooks();
        }
    }

    pub fn get_shadowOffsetX(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_shadowOffsetX) @compileError("CanvasShadowStylesImpl declares no get_shadowOffsetX: CanvasShadowStyles.shadowOffsetX is not implemented");
        return try CanvasShadowStylesImpl.get_shadowOffsetX(instance);
    }

    pub fn set_shadowOffsetX(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_shadowOffsetX) @compileError("CanvasShadowStylesImpl declares no set_shadowOffsetX: CanvasShadowStyles.shadowOffsetX is not implemented");
        try CanvasShadowStylesImpl.set_shadowOffsetX(instance, value);
    }

    pub fn get_shadowOffsetY(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_shadowOffsetY) @compileError("CanvasShadowStylesImpl declares no get_shadowOffsetY: CanvasShadowStyles.shadowOffsetY is not implemented");
        return try CanvasShadowStylesImpl.get_shadowOffsetY(instance);
    }

    pub fn set_shadowOffsetY(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_shadowOffsetY) @compileError("CanvasShadowStylesImpl declares no set_shadowOffsetY: CanvasShadowStyles.shadowOffsetY is not implemented");
        try CanvasShadowStylesImpl.set_shadowOffsetY(instance, value);
    }

    pub fn get_shadowBlur(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_shadowBlur) @compileError("CanvasShadowStylesImpl declares no get_shadowBlur: CanvasShadowStyles.shadowBlur is not implemented");
        return try CanvasShadowStylesImpl.get_shadowBlur(instance);
    }

    pub fn set_shadowBlur(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_shadowBlur) @compileError("CanvasShadowStylesImpl declares no set_shadowBlur: CanvasShadowStyles.shadowBlur is not implemented");
        try CanvasShadowStylesImpl.set_shadowBlur(instance, value);
    }

    pub fn get_shadowColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_shadowColor) @compileError("CanvasShadowStylesImpl declares no get_shadowColor: CanvasShadowStyles.shadowColor is not implemented");
        return try CanvasShadowStylesImpl.get_shadowColor(instance);
    }

    pub fn set_shadowColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_shadowColor) @compileError("CanvasShadowStylesImpl declares no set_shadowColor: CanvasShadowStyles.shadowColor is not implemented");
        try CanvasShadowStylesImpl.set_shadowColor(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_shadowOffsetX = @hasDecl(CanvasShadowStylesImpl, "get_shadowOffsetX"),
        .set_shadowOffsetX = @hasDecl(CanvasShadowStylesImpl, "set_shadowOffsetX"),
        .get_shadowOffsetY = @hasDecl(CanvasShadowStylesImpl, "get_shadowOffsetY"),
        .set_shadowOffsetY = @hasDecl(CanvasShadowStylesImpl, "set_shadowOffsetY"),
        .get_shadowBlur = @hasDecl(CanvasShadowStylesImpl, "get_shadowBlur"),
        .set_shadowBlur = @hasDecl(CanvasShadowStylesImpl, "set_shadowBlur"),
        .get_shadowColor = @hasDecl(CanvasShadowStylesImpl, "get_shadowColor"),
        .set_shadowColor = @hasDecl(CanvasShadowStylesImpl, "set_shadowColor"),
    };
};
