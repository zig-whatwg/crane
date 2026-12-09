//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorContentUtilsImpl = @import("impls").NavigatorContentUtils;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const USVString = @import("typedefs").USVString;
const DOMString = @import("typedefs").DOMString;

pub const NavigatorContentUtils = struct {
    pub const Meta = struct {
        pub const name = "NavigatorContentUtils";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("NavigatorContentUtils", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "registerProtocolHandler", "call_registerProtocolHandler", 2 },
            .{ "unregisterProtocolHandler", "call_unregisterProtocolHandler", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "registerProtocolHandler",
            "unregisterProtocolHandler",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("NavigatorContentUtils", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("NavigatorContentUtils", implemented, .{});

        pub const has_constructor = false;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "registerProtocolHandler",
            "unregisterProtocolHandler",
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*NavigatorContentUtilsImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "NavigatorContentUtils")) {
            if (comptime @hasDecl(impls.NavigatorContentUtils, "installHooks")) impls.NavigatorContentUtils.installHooks();
        }
    }

    /// Extended attributes: [SecureContext]
    pub fn call_registerProtocolHandler(instance: *runtime.Instance, scheme: runtime.DOMString, url: runtime.USVString) anyerror!void {
        if (comptime !implemented.call_registerProtocolHandler) @compileError("NavigatorContentUtilsImpl declares no call_registerProtocolHandler: NavigatorContentUtils.registerProtocolHandler is not implemented");

        return try NavigatorContentUtilsImpl.call_registerProtocolHandler(instance, scheme, url);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_unregisterProtocolHandler(instance: *runtime.Instance, scheme: runtime.DOMString, url: runtime.USVString) anyerror!void {
        if (comptime !implemented.call_unregisterProtocolHandler) @compileError("NavigatorContentUtilsImpl declares no call_unregisterProtocolHandler: NavigatorContentUtils.unregisterProtocolHandler is not implemented");

        return try NavigatorContentUtilsImpl.call_unregisterProtocolHandler(instance, scheme, url);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_registerProtocolHandler = @hasDecl(NavigatorContentUtilsImpl, "call_registerProtocolHandler"),
        .call_unregisterProtocolHandler = @hasDecl(NavigatorContentUtilsImpl, "call_unregisterProtocolHandler"),
    };
};
