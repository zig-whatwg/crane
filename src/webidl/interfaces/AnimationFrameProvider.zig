//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AnimationFrameProviderImpl = @import("impls").AnimationFrameProvider;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const FrameRequestCallback = @import("callbacks").FrameRequestCallback;

pub const AnimationFrameProvider = struct {
    pub const Meta = struct {
        pub const name = "AnimationFrameProvider";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("AnimationFrameProvider", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "requestAnimationFrame", "call_requestAnimationFrame", 1 },
            .{ "cancelAnimationFrame", "call_cancelAnimationFrame", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "requestAnimationFrame",
            "cancelAnimationFrame",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("AnimationFrameProvider", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("AnimationFrameProvider", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*AnimationFrameProviderImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "AnimationFrameProvider")) {
            if (comptime @hasDecl(impls.AnimationFrameProvider, "installHooks")) impls.AnimationFrameProvider.installHooks();
        }
    }

    pub fn call_cancelAnimationFrame(instance: *runtime.Instance, handle: u32) anyerror!void {
        if (comptime !implemented.call_cancelAnimationFrame) @compileError("AnimationFrameProviderImpl declares no call_cancelAnimationFrame: AnimationFrameProvider.cancelAnimationFrame is not implemented");

        return try AnimationFrameProviderImpl.call_cancelAnimationFrame(instance, handle);
    }

    pub fn call_requestAnimationFrame(instance: *runtime.Instance, callback: FrameRequestCallback) anyerror!u32 {
        if (comptime !implemented.call_requestAnimationFrame) @compileError("AnimationFrameProviderImpl declares no call_requestAnimationFrame: AnimationFrameProvider.requestAnimationFrame is not implemented");

        return try AnimationFrameProviderImpl.call_requestAnimationFrame(instance, callback);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_cancelAnimationFrame = @hasDecl(AnimationFrameProviderImpl, "call_cancelAnimationFrame"),
        .call_requestAnimationFrame = @hasDecl(AnimationFrameProviderImpl, "call_requestAnimationFrame"),
    };
};
