//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasFillStrokeStylesImpl = @import("impls").CanvasFillStrokeStyles;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMStringOrCanvasGradientOrCanvasPattern = @import("typedefs").DOMStringOrCanvasGradientOrCanvasPattern;
const CanvasGradient = @import("interfaces").CanvasGradient;
const CanvasImageSource = @import("typedefs").CanvasImageSource;
const CanvasPattern = @import("interfaces").CanvasPattern;
const DOMString = @import("typedefs").DOMString;

pub const CanvasFillStrokeStyles = struct {
    pub const Meta = struct {
        pub const name = "CanvasFillStrokeStyles";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CanvasFillStrokeStyles", implemented, .{
            .{ "strokeStyle", "get_strokeStyle", "set_strokeStyle" },
            .{ "fillStyle", "get_fillStyle", "set_fillStyle" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "createLinearGradient", "call_createLinearGradient", 4 },
            .{ "createRadialGradient", "call_createRadialGradient", 6 },
            .{ "createConicGradient", "call_createConicGradient", 3 },
            .{ "createPattern", "call_createPattern", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "createLinearGradient",
            "createRadialGradient",
            "createConicGradient",
            "createPattern",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CanvasFillStrokeStyles", implemented, .{
            .{ "strokeStyle", "get_strokeStyle", "set_strokeStyle" },
            .{ "fillStyle", "get_fillStyle", "set_fillStyle" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CanvasFillStrokeStyles", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CanvasFillStrokeStylesImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CanvasFillStrokeStyles")) {
            if (comptime @hasDecl(impls.CanvasFillStrokeStyles, "installHooks")) impls.CanvasFillStrokeStyles.installHooks();
        }
    }

    pub fn get_strokeStyle(instance: *runtime.Instance) anyerror!DOMStringOrCanvasGradientOrCanvasPattern {
        if (comptime !implemented.get_strokeStyle) @compileError("CanvasFillStrokeStylesImpl declares no get_strokeStyle: CanvasFillStrokeStyles.strokeStyle is not implemented");
        return try CanvasFillStrokeStylesImpl.get_strokeStyle(instance);
    }

    pub fn set_strokeStyle(instance: *runtime.Instance, value: DOMStringOrCanvasGradientOrCanvasPattern) anyerror!void {
        if (comptime !implemented.set_strokeStyle) @compileError("CanvasFillStrokeStylesImpl declares no set_strokeStyle: CanvasFillStrokeStyles.strokeStyle is not implemented");
        try CanvasFillStrokeStylesImpl.set_strokeStyle(instance, value);
    }

    pub fn get_fillStyle(instance: *runtime.Instance) anyerror!DOMStringOrCanvasGradientOrCanvasPattern {
        if (comptime !implemented.get_fillStyle) @compileError("CanvasFillStrokeStylesImpl declares no get_fillStyle: CanvasFillStrokeStyles.fillStyle is not implemented");
        return try CanvasFillStrokeStylesImpl.get_fillStyle(instance);
    }

    pub fn set_fillStyle(instance: *runtime.Instance, value: DOMStringOrCanvasGradientOrCanvasPattern) anyerror!void {
        if (comptime !implemented.set_fillStyle) @compileError("CanvasFillStrokeStylesImpl declares no set_fillStyle: CanvasFillStrokeStyles.fillStyle is not implemented");
        try CanvasFillStrokeStylesImpl.set_fillStyle(instance, value);
    }

    pub fn call_createRadialGradient(instance: *runtime.Instance, x0: f64, y0: f64, r0: f64, x1: f64, y1: f64, r1: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createRadialGradient) @compileError("CanvasFillStrokeStylesImpl declares no call_createRadialGradient: CanvasFillStrokeStyles.createRadialGradient is not implemented");

        return try CanvasFillStrokeStylesImpl.call_createRadialGradient(instance, x0, y0, r0, x1, y1, r1);
    }

    pub fn call_createConicGradient(instance: *runtime.Instance, startAngle: f64, x: f64, y: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createConicGradient) @compileError("CanvasFillStrokeStylesImpl declares no call_createConicGradient: CanvasFillStrokeStyles.createConicGradient is not implemented");

        return try CanvasFillStrokeStylesImpl.call_createConicGradient(instance, startAngle, x, y);
    }

    pub fn call_createLinearGradient(instance: *runtime.Instance, x0: f64, y0: f64, x1: f64, y1: f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createLinearGradient) @compileError("CanvasFillStrokeStylesImpl declares no call_createLinearGradient: CanvasFillStrokeStyles.createLinearGradient is not implemented");

        return try CanvasFillStrokeStylesImpl.call_createLinearGradient(instance, x0, y0, x1, y1);
    }

    pub fn call_createPattern(instance: *runtime.Instance, image: CanvasImageSource, repetition: runtime.DOMString) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_createPattern) @compileError("CanvasFillStrokeStylesImpl declares no call_createPattern: CanvasFillStrokeStyles.createPattern is not implemented");

        return try CanvasFillStrokeStylesImpl.call_createPattern(instance, image, repetition);
    }

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "call_createPattern", 0b10 },
    };

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "call_createRadialGradient", 0b111111 },
        .{ "call_createConicGradient", 0b111 },
        .{ "call_createLinearGradient", 0b1111 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_strokeStyle = @hasDecl(CanvasFillStrokeStylesImpl, "get_strokeStyle"),
        .set_strokeStyle = @hasDecl(CanvasFillStrokeStylesImpl, "set_strokeStyle"),
        .get_fillStyle = @hasDecl(CanvasFillStrokeStylesImpl, "get_fillStyle"),
        .set_fillStyle = @hasDecl(CanvasFillStrokeStylesImpl, "set_fillStyle"),
        .call_createRadialGradient = false, // CanvasFillStrokeStylesImpl.call_createRadialGradient is a NotImplemented stub
        .call_createConicGradient = false, // CanvasFillStrokeStylesImpl.call_createConicGradient is a NotImplemented stub
        .call_createLinearGradient = false, // CanvasFillStrokeStylesImpl.call_createLinearGradient is a NotImplemented stub
        .call_createPattern = @hasDecl(CanvasFillStrokeStylesImpl, "call_createPattern"),
    };
};
