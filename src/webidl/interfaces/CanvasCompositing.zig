//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasCompositingImpl = @import("impls").CanvasCompositing;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const CanvasCompositing = struct {
    pub const Meta = struct {
        pub const name = "CanvasCompositing";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CanvasCompositing", implemented, .{
            .{ "globalAlpha", "get_globalAlpha", "set_globalAlpha" },
            .{ "globalCompositeOperation", "get_globalCompositeOperation", "set_globalCompositeOperation" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CanvasCompositing", implemented, .{
            .{ "globalAlpha", "get_globalAlpha", "set_globalAlpha" },
            .{ "globalCompositeOperation", "get_globalCompositeOperation", "set_globalCompositeOperation" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CanvasCompositing", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CanvasCompositingImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CanvasCompositing")) {
            if (comptime @hasDecl(impls.CanvasCompositing, "installHooks")) impls.CanvasCompositing.installHooks();
        }
    }

    pub fn get_globalAlpha(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_globalAlpha) @compileError("CanvasCompositingImpl declares no get_globalAlpha: CanvasCompositing.globalAlpha is not implemented");
        return try CanvasCompositingImpl.get_globalAlpha(instance);
    }

    pub fn set_globalAlpha(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_globalAlpha) @compileError("CanvasCompositingImpl declares no set_globalAlpha: CanvasCompositing.globalAlpha is not implemented");
        try CanvasCompositingImpl.set_globalAlpha(instance, value);
    }

    pub fn get_globalCompositeOperation(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_globalCompositeOperation) @compileError("CanvasCompositingImpl declares no get_globalCompositeOperation: CanvasCompositing.globalCompositeOperation is not implemented");
        return try CanvasCompositingImpl.get_globalCompositeOperation(instance);
    }

    pub fn set_globalCompositeOperation(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_globalCompositeOperation) @compileError("CanvasCompositingImpl declares no set_globalCompositeOperation: CanvasCompositing.globalCompositeOperation is not implemented");
        try CanvasCompositingImpl.set_globalCompositeOperation(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_globalAlpha = @hasDecl(CanvasCompositingImpl, "get_globalAlpha"),
        .set_globalAlpha = @hasDecl(CanvasCompositingImpl, "set_globalAlpha"),
        .get_globalCompositeOperation = @hasDecl(CanvasCompositingImpl, "get_globalCompositeOperation"),
        .set_globalCompositeOperation = @hasDecl(CanvasCompositingImpl, "set_globalCompositeOperation"),
    };
};
