//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasPathImpl = @import("impls").CanvasPath;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const UnrestrictedDoubleOrDOMPointInitOrSequenceOfUnrestrictedDoubleOrDOMPointInit = @import("typedefs").UnrestrictedDoubleOrDOMPointInitOrSequenceOfUnrestrictedDoubleOrDOMPointInit;

pub const CanvasPath = struct {
    pub const Meta = struct {
        pub const name = "CanvasPath";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CanvasPath", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "closePath", "call_closePath", 0 },
            .{ "moveTo", "call_moveTo", 2 },
            .{ "lineTo", "call_lineTo", 2 },
            .{ "quadraticCurveTo", "call_quadraticCurveTo", 4 },
            .{ "bezierCurveTo", "call_bezierCurveTo", 6 },
            .{ "arcTo", "call_arcTo", 5 },
            .{ "rect", "call_rect", 4 },
            .{ "roundRect", "call_roundRect", 4 },
            .{ "arc", "call_arc", 5 },
            .{ "ellipse", "call_ellipse", 7 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "closePath",
            "moveTo",
            "lineTo",
            "quadraticCurveTo",
            "bezierCurveTo",
            "arcTo",
            "rect",
            "roundRect",
            "arc",
            "ellipse",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CanvasPath", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CanvasPath", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CanvasPathImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CanvasPath")) {
            if (comptime @hasDecl(impls.CanvasPath, "installHooks")) impls.CanvasPath.installHooks();
        }
    }

    pub fn call_arc(instance: *runtime.Instance, x: f64, y: f64, radius: f64, startAngle: f64, endAngle: f64, counterclockwise: webidl.Opt(bool)) anyerror!void {
        if (comptime !implemented.call_arc) @compileError("CanvasPathImpl declares no call_arc: CanvasPath.arc is not implemented");

        return try CanvasPathImpl.call_arc(instance, x, y, radius, startAngle, endAngle, counterclockwise);
    }

    pub fn call_rect(instance: *runtime.Instance, x: f64, y: f64, w: f64, h: f64) anyerror!void {
        if (comptime !implemented.call_rect) @compileError("CanvasPathImpl declares no call_rect: CanvasPath.rect is not implemented");

        return try CanvasPathImpl.call_rect(instance, x, y, w, h);
    }

    pub fn call_closePath(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_closePath) @compileError("CanvasPathImpl declares no call_closePath: CanvasPath.closePath is not implemented");
        return try CanvasPathImpl.call_closePath(instance);
    }

    pub fn call_moveTo(instance: *runtime.Instance, x: f64, y: f64) anyerror!void {
        if (comptime !implemented.call_moveTo) @compileError("CanvasPathImpl declares no call_moveTo: CanvasPath.moveTo is not implemented");

        return try CanvasPathImpl.call_moveTo(instance, x, y);
    }

    pub fn call_bezierCurveTo(instance: *runtime.Instance, cp1x: f64, cp1y: f64, cp2x: f64, cp2y: f64, x: f64, y: f64) anyerror!void {
        if (comptime !implemented.call_bezierCurveTo) @compileError("CanvasPathImpl declares no call_bezierCurveTo: CanvasPath.bezierCurveTo is not implemented");

        return try CanvasPathImpl.call_bezierCurveTo(instance, cp1x, cp1y, cp2x, cp2y, x, y);
    }

    pub fn call_roundRect(instance: *runtime.Instance, x: f64, y: f64, w: f64, h: f64, radii: webidl.Opt(UnrestrictedDoubleOrDOMPointInitOrSequenceOfUnrestrictedDoubleOrDOMPointInit)) anyerror!void {
        if (comptime !implemented.call_roundRect) @compileError("CanvasPathImpl declares no call_roundRect: CanvasPath.roundRect is not implemented");

        return try CanvasPathImpl.call_roundRect(instance, x, y, w, h, radii);
    }

    pub fn call_quadraticCurveTo(instance: *runtime.Instance, cpx: f64, cpy: f64, x: f64, y: f64) anyerror!void {
        if (comptime !implemented.call_quadraticCurveTo) @compileError("CanvasPathImpl declares no call_quadraticCurveTo: CanvasPath.quadraticCurveTo is not implemented");

        return try CanvasPathImpl.call_quadraticCurveTo(instance, cpx, cpy, x, y);
    }

    pub fn call_ellipse(instance: *runtime.Instance, x: f64, y: f64, radiusX: f64, radiusY: f64, rotation: f64, startAngle: f64, endAngle: f64, counterclockwise: webidl.Opt(bool)) anyerror!void {
        if (comptime !implemented.call_ellipse) @compileError("CanvasPathImpl declares no call_ellipse: CanvasPath.ellipse is not implemented");

        return try CanvasPathImpl.call_ellipse(instance, x, y, radiusX, radiusY, rotation, startAngle, endAngle, counterclockwise);
    }

    pub fn call_lineTo(instance: *runtime.Instance, x: f64, y: f64) anyerror!void {
        if (comptime !implemented.call_lineTo) @compileError("CanvasPathImpl declares no call_lineTo: CanvasPath.lineTo is not implemented");

        return try CanvasPathImpl.call_lineTo(instance, x, y);
    }

    pub fn call_arcTo(instance: *runtime.Instance, x1: f64, y1: f64, x2: f64, y2: f64, radius: f64) anyerror!void {
        if (comptime !implemented.call_arcTo) @compileError("CanvasPathImpl declares no call_arcTo: CanvasPath.arcTo is not implemented");

        return try CanvasPathImpl.call_arcTo(instance, x1, y1, x2, y2, radius);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_arc = false, // CanvasPathImpl.call_arc is a NotImplemented stub
        .call_rect = false, // CanvasPathImpl.call_rect is a NotImplemented stub
        .call_closePath = false, // CanvasPathImpl.call_closePath is a NotImplemented stub
        .call_moveTo = false, // CanvasPathImpl.call_moveTo is a NotImplemented stub
        .call_bezierCurveTo = false, // CanvasPathImpl.call_bezierCurveTo is a NotImplemented stub
        .call_roundRect = false, // CanvasPathImpl.call_roundRect is a NotImplemented stub
        .call_quadraticCurveTo = false, // CanvasPathImpl.call_quadraticCurveTo is a NotImplemented stub
        .call_ellipse = false, // CanvasPathImpl.call_ellipse is a NotImplemented stub
        .call_lineTo = false, // CanvasPathImpl.call_lineTo is a NotImplemented stub
        .call_arcTo = false, // CanvasPathImpl.call_arcTo is a NotImplemented stub
    };
};
