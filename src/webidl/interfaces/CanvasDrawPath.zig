//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasDrawPathImpl = @import("impls").CanvasDrawPath;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CanvasFillRule = @import("enums").CanvasFillRule;
const Path2D = @import("interfaces").Path2D;

pub const CanvasDrawPath = struct {
    pub const Meta = struct {
        pub const name = "CanvasDrawPath";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CanvasDrawPath", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "beginPath", "call_beginPath", 0 },
            .{ "fill", "call_fill", 0 },
            .{ "stroke", "call_stroke", 0 },
            .{ "clip", "call_clip", 0 },
            .{ "isPointInPath", "call_isPointInPath", 2 },
            .{ "isPointInStroke", "call_isPointInStroke", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "beginPath",
            "fill",
            "stroke",
            "clip",
            "isPointInPath",
            "isPointInStroke",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CanvasDrawPath", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CanvasDrawPath", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CanvasDrawPathImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CanvasDrawPath")) {
            if (comptime @hasDecl(impls.CanvasDrawPath, "installHooks")) impls.CanvasDrawPath.installHooks();
        }
    }

    pub fn call_clip(instance: *runtime.Instance, fillRule: webidl.Opt(CanvasFillRule)) anyerror!void {
        if (comptime !implemented.call_clip) @compileError("CanvasDrawPathImpl declares no call_clip: CanvasDrawPath.clip is not implemented");

        return try CanvasDrawPathImpl.call_clip(instance, fillRule);
    }

    pub fn call_isPointInStroke(instance: *runtime.Instance, x: f64, y: f64) anyerror!bool {
        if (comptime !implemented.call_isPointInStroke) @compileError("CanvasDrawPathImpl declares no call_isPointInStroke: CanvasDrawPath.isPointInStroke is not implemented");

        return try CanvasDrawPathImpl.call_isPointInStroke(instance, x, y);
    }

    pub fn call_beginPath(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_beginPath) @compileError("CanvasDrawPathImpl declares no call_beginPath: CanvasDrawPath.beginPath is not implemented");
        return try CanvasDrawPathImpl.call_beginPath(instance);
    }

    pub fn call_isPointInPath(instance: *runtime.Instance, x: f64, y: f64, fillRule: webidl.Opt(CanvasFillRule)) anyerror!bool {
        if (comptime !implemented.call_isPointInPath) @compileError("CanvasDrawPathImpl declares no call_isPointInPath: CanvasDrawPath.isPointInPath is not implemented");

        return try CanvasDrawPathImpl.call_isPointInPath(instance, x, y, fillRule);
    }

    pub fn call_fill(instance: *runtime.Instance, fillRule: webidl.Opt(CanvasFillRule)) anyerror!void {
        if (comptime !implemented.call_fill) @compileError("CanvasDrawPathImpl declares no call_fill: CanvasDrawPath.fill is not implemented");

        return try CanvasDrawPathImpl.call_fill(instance, fillRule);
    }

    pub fn call_stroke(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_stroke) @compileError("CanvasDrawPathImpl declares no call_stroke: CanvasDrawPath.stroke is not implemented");
        return try CanvasDrawPathImpl.call_stroke(instance);
    }

    pub fn call_isPointInPath__1(instance: *runtime.Instance, path: *runtime.Instance, x: f64, y: f64, fillRule: webidl.Opt(CanvasFillRule)) anyerror!bool {
        if (comptime @hasDecl(CanvasDrawPathImpl, "call_isPointInPath__1")) {
            return try CanvasDrawPathImpl.call_isPointInPath__1(instance, path, x, y, fillRule);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_stroke__1(instance: *runtime.Instance, path: *runtime.Instance) anyerror!void {
        if (comptime @hasDecl(CanvasDrawPathImpl, "call_stroke__1")) {
            return try CanvasDrawPathImpl.call_stroke__1(instance, path);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_isPointInStroke__1(instance: *runtime.Instance, path: *runtime.Instance, x: f64, y: f64) anyerror!bool {
        if (comptime @hasDecl(CanvasDrawPathImpl, "call_isPointInStroke__1")) {
            return try CanvasDrawPathImpl.call_isPointInStroke__1(instance, path, x, y);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_fill__1(instance: *runtime.Instance, path: *runtime.Instance, fillRule: webidl.Opt(CanvasFillRule)) anyerror!void {
        if (comptime @hasDecl(CanvasDrawPathImpl, "call_fill__1")) {
            return try CanvasDrawPathImpl.call_fill__1(instance, path, fillRule);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_clip__1(instance: *runtime.Instance, path: *runtime.Instance, fillRule: webidl.Opt(CanvasFillRule)) anyerror!void {
        if (comptime @hasDecl(CanvasDrawPathImpl, "call_clip__1")) {
            return try CanvasDrawPathImpl.call_clip__1(instance, path, fillRule);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "isPointInPath", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_isPointInPath", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.string}, .optionality = .optional } } },
            .{ .function = "call_isPointInPath__1", .implemented = @hasDecl(CanvasDrawPathImpl, "call_isPointInPath__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Path2D")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Path2D.State) } else .other)} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.string}, .optionality = .optional } } },
        } },
        .{ "stroke", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_stroke", .args = &.{} },
            .{ .function = "call_stroke__1", .implemented = @hasDecl(CanvasDrawPathImpl, "call_stroke__1"), .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Path2D")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Path2D.State) } else .other)} }} },
        } },
        .{ "isPointInStroke", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_isPointInStroke", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_isPointInStroke__1", .implemented = @hasDecl(CanvasDrawPathImpl, "call_isPointInStroke__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Path2D")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Path2D.State) } else .other)} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
        } },
        .{ "fill", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_fill", .args = &.{.{ .kinds = &.{.string}, .optionality = .optional }} },
            .{ .function = "call_fill__1", .implemented = @hasDecl(CanvasDrawPathImpl, "call_fill__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Path2D")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Path2D.State) } else .other)} }, .{ .kinds = &.{.string}, .optionality = .optional } } },
        } },
        .{ "clip", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_clip", .args = &.{.{ .kinds = &.{.string}, .optionality = .optional }} },
            .{ .function = "call_clip__1", .implemented = @hasDecl(CanvasDrawPathImpl, "call_clip__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Path2D")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Path2D.State) } else .other)} }, .{ .kinds = &.{.string}, .optionality = .optional } } },
        } },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_isPointInPath__1", 0, "Path2D" },
        .{ "call_stroke__1", 0, "Path2D" },
        .{ "call_isPointInStroke__1", 0, "Path2D" },
        .{ "call_fill__1", 0, "Path2D" },
        .{ "call_clip__1", 0, "Path2D" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_clip = webidl.exposure.overloadSet("CanvasDrawPath", "clip", .{ @hasDecl(CanvasDrawPathImpl, "call_clip"), @hasDecl(CanvasDrawPathImpl, "call_clip__1") }),
        .call_isPointInStroke = webidl.exposure.overloadSet("CanvasDrawPath", "isPointInStroke", .{ @hasDecl(CanvasDrawPathImpl, "call_isPointInStroke"), @hasDecl(CanvasDrawPathImpl, "call_isPointInStroke__1") }),
        .call_beginPath = @hasDecl(CanvasDrawPathImpl, "call_beginPath"),
        .call_isPointInPath = webidl.exposure.overloadSet("CanvasDrawPath", "isPointInPath", .{ @hasDecl(CanvasDrawPathImpl, "call_isPointInPath"), @hasDecl(CanvasDrawPathImpl, "call_isPointInPath__1") }),
        .call_fill = webidl.exposure.overloadSet("CanvasDrawPath", "fill", .{ @hasDecl(CanvasDrawPathImpl, "call_fill"), @hasDecl(CanvasDrawPathImpl, "call_fill__1") }),
        .call_stroke = webidl.exposure.overloadSet("CanvasDrawPath", "stroke", .{ @hasDecl(CanvasDrawPathImpl, "call_stroke"), @hasDecl(CanvasDrawPathImpl, "call_stroke__1") }),
    };
};
