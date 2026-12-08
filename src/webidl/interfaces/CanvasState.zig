//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasStateImpl = @import("impls").CanvasState;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

pub const CanvasState = struct {
    pub const Meta = struct {
        pub const name = "CanvasState";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CanvasState", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "save", "call_save", 0 },
            .{ "restore", "call_restore", 0 },
            .{ "reset", "call_reset", 0 },
            .{ "isContextLost", "call_isContextLost", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "save",
            "restore",
            "reset",
            "isContextLost",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CanvasState", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CanvasState", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CanvasStateImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CanvasState")) {
            if (comptime @hasDecl(impls.CanvasState, "installHooks")) impls.CanvasState.installHooks();
        }
    }

    pub fn call_reset(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_reset) @compileError("CanvasStateImpl declares no call_reset: CanvasState.reset is not implemented");
        return try CanvasStateImpl.call_reset(instance);
    }

    pub fn call_save(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_save) @compileError("CanvasStateImpl declares no call_save: CanvasState.save is not implemented");
        return try CanvasStateImpl.call_save(instance);
    }

    pub fn call_restore(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_restore) @compileError("CanvasStateImpl declares no call_restore: CanvasState.restore is not implemented");
        return try CanvasStateImpl.call_restore(instance);
    }

    pub fn call_isContextLost(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_isContextLost) @compileError("CanvasStateImpl declares no call_isContextLost: CanvasState.isContextLost is not implemented");
        return try CanvasStateImpl.call_isContextLost(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_reset = @hasDecl(CanvasStateImpl, "call_reset"),
        .call_save = @hasDecl(CanvasStateImpl, "call_save"),
        .call_restore = @hasDecl(CanvasStateImpl, "call_restore"),
        .call_isContextLost = @hasDecl(CanvasStateImpl, "call_isContextLost"),
    };
};
