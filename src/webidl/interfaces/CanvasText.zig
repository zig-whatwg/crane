//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasTextImpl = @import("impls").CanvasText;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const TextMetrics = @import("interfaces").TextMetrics;
const DOMString = @import("typedefs").DOMString;

pub const CanvasText = struct {
    pub const Meta = struct {
        pub const name = "CanvasText";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CanvasText", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "fillText", "call_fillText", 3 },
            .{ "strokeText", "call_strokeText", 3 },
            .{ "measureText", "call_measureText", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "fillText",
            "strokeText",
            "measureText",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CanvasText", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CanvasText", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CanvasTextImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CanvasText")) {
            if (comptime @hasDecl(impls.CanvasText, "installHooks")) impls.CanvasText.installHooks();
        }
    }

    pub fn call_measureText(instance: *runtime.Instance, text: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_measureText) @compileError("CanvasTextImpl declares no call_measureText: CanvasText.measureText is not implemented");

        return try CanvasTextImpl.call_measureText(instance, text);
    }

    pub fn call_strokeText(instance: *runtime.Instance, text: runtime.DOMString, x: f64, y: f64, maxWidth: webidl.Opt(f64)) anyerror!void {
        if (comptime !implemented.call_strokeText) @compileError("CanvasTextImpl declares no call_strokeText: CanvasText.strokeText is not implemented");

        return try CanvasTextImpl.call_strokeText(instance, text, x, y, maxWidth);
    }

    pub fn call_fillText(instance: *runtime.Instance, text: runtime.DOMString, x: f64, y: f64, maxWidth: webidl.Opt(f64)) anyerror!void {
        if (comptime !implemented.call_fillText) @compileError("CanvasTextImpl declares no call_fillText: CanvasText.fillText is not implemented");

        return try CanvasTextImpl.call_fillText(instance, text, x, y, maxWidth);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_measureText = false, // CanvasTextImpl.call_measureText is a NotImplemented stub
        .call_strokeText = false, // CanvasTextImpl.call_strokeText is a NotImplemented stub
        .call_fillText = false, // CanvasTextImpl.call_fillText is a NotImplemented stub
    };
};
