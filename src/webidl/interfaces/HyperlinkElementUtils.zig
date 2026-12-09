//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HyperlinkElementUtilsImpl = @import("impls").HyperlinkElementUtils;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const USVString = @import("typedefs").USVString;
const DOMString = @import("typedefs").DOMString;

pub const HyperlinkElementUtils = struct {
    pub const Meta = struct {
        pub const name = "HyperlinkElementUtils";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HyperlinkElementUtils", implemented, .{
            .{ "origin", "get_origin", null },
            .{ "protocol", "get_protocol", "set_protocol" },
            .{ "username", "get_username", "set_username" },
            .{ "password", "get_password", "set_password" },
            .{ "host", "get_host", "set_host" },
            .{ "hostname", "get_hostname", "set_hostname" },
            .{ "port", "get_port", "set_port" },
            .{ "pathname", "get_pathname", "set_pathname" },
            .{ "search", "get_search", "set_search" },
            .{ "hash", "get_hash", "set_hash" },
            .{ "hreflang", "get_hreflang", "set_hreflang" },
            .{ "type", "get_type", "set_type" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("HyperlinkElementUtils", implemented, .{
            .{ "origin", "get_origin", null },
            .{ "protocol", "get_protocol", "set_protocol" },
            .{ "username", "get_username", "set_username" },
            .{ "password", "get_password", "set_password" },
            .{ "host", "get_host", "set_host" },
            .{ "hostname", "get_hostname", "set_hostname" },
            .{ "port", "get_port", "set_port" },
            .{ "pathname", "get_pathname", "set_pathname" },
            .{ "search", "get_search", "set_search" },
            .{ "hash", "get_hash", "set_hash" },
            .{ "hreflang", "get_hreflang", "set_hreflang" },
            .{ "type", "get_type", "set_type" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HyperlinkElementUtils", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*HyperlinkElementUtilsImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HyperlinkElementUtils")) {
            if (comptime @hasDecl(impls.HyperlinkElementUtils, "installHooks")) impls.HyperlinkElementUtils.installHooks();
        }
    }

    pub fn get_origin(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_origin) @compileError("HyperlinkElementUtilsImpl declares no get_origin: HyperlinkElementUtils.origin is not implemented");
        return try HyperlinkElementUtilsImpl.get_origin(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_protocol(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_protocol) @compileError("HyperlinkElementUtilsImpl declares no get_protocol: HyperlinkElementUtils.protocol is not implemented");
        return try HyperlinkElementUtilsImpl.get_protocol(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_protocol(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_protocol) @compileError("HyperlinkElementUtilsImpl declares no set_protocol: HyperlinkElementUtils.protocol is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HyperlinkElementUtilsImpl.set_protocol(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_username(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_username) @compileError("HyperlinkElementUtilsImpl declares no get_username: HyperlinkElementUtils.username is not implemented");
        return try HyperlinkElementUtilsImpl.get_username(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_username(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_username) @compileError("HyperlinkElementUtilsImpl declares no set_username: HyperlinkElementUtils.username is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HyperlinkElementUtilsImpl.set_username(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_password(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_password) @compileError("HyperlinkElementUtilsImpl declares no get_password: HyperlinkElementUtils.password is not implemented");
        return try HyperlinkElementUtilsImpl.get_password(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_password(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_password) @compileError("HyperlinkElementUtilsImpl declares no set_password: HyperlinkElementUtils.password is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HyperlinkElementUtilsImpl.set_password(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_host(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_host) @compileError("HyperlinkElementUtilsImpl declares no get_host: HyperlinkElementUtils.host is not implemented");
        return try HyperlinkElementUtilsImpl.get_host(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_host(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_host) @compileError("HyperlinkElementUtilsImpl declares no set_host: HyperlinkElementUtils.host is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HyperlinkElementUtilsImpl.set_host(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_hostname(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_hostname) @compileError("HyperlinkElementUtilsImpl declares no get_hostname: HyperlinkElementUtils.hostname is not implemented");
        return try HyperlinkElementUtilsImpl.get_hostname(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_hostname(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_hostname) @compileError("HyperlinkElementUtilsImpl declares no set_hostname: HyperlinkElementUtils.hostname is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HyperlinkElementUtilsImpl.set_hostname(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_port(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_port) @compileError("HyperlinkElementUtilsImpl declares no get_port: HyperlinkElementUtils.port is not implemented");
        return try HyperlinkElementUtilsImpl.get_port(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_port(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_port) @compileError("HyperlinkElementUtilsImpl declares no set_port: HyperlinkElementUtils.port is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HyperlinkElementUtilsImpl.set_port(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_pathname(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_pathname) @compileError("HyperlinkElementUtilsImpl declares no get_pathname: HyperlinkElementUtils.pathname is not implemented");
        return try HyperlinkElementUtilsImpl.get_pathname(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_pathname(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_pathname) @compileError("HyperlinkElementUtilsImpl declares no set_pathname: HyperlinkElementUtils.pathname is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HyperlinkElementUtilsImpl.set_pathname(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_search(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_search) @compileError("HyperlinkElementUtilsImpl declares no get_search: HyperlinkElementUtils.search is not implemented");
        return try HyperlinkElementUtilsImpl.get_search(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_search(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_search) @compileError("HyperlinkElementUtilsImpl declares no set_search: HyperlinkElementUtils.search is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HyperlinkElementUtilsImpl.set_search(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_hash(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_hash) @compileError("HyperlinkElementUtilsImpl declares no get_hash: HyperlinkElementUtils.hash is not implemented");
        return try HyperlinkElementUtilsImpl.get_hash(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_hash(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_hash) @compileError("HyperlinkElementUtilsImpl declares no set_hash: HyperlinkElementUtils.hash is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HyperlinkElementUtilsImpl.set_hash(instance, value);
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_hreflang(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HyperlinkElementUtilsImpl, "get_hreflang")) return try HyperlinkElementUtilsImpl.get_hreflang(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "hreflang" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_hreflang(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HyperlinkElementUtilsImpl, "set_hreflang")) return try HyperlinkElementUtilsImpl.set_hreflang(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "hreflang" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HyperlinkElementUtilsImpl, "get_type")) return try HyperlinkElementUtilsImpl.get_type(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "type" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_type(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HyperlinkElementUtilsImpl, "set_type")) return try HyperlinkElementUtilsImpl.set_type(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "type" }, value);
    }

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_protocol",
        "set_username",
        "set_password",
        "set_host",
        "set_hostname",
        "set_port",
        "set_pathname",
        "set_search",
        "set_hash",
        "set_hreflang",
        "set_type",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_origin = @hasDecl(HyperlinkElementUtilsImpl, "get_origin"),
        .get_protocol = @hasDecl(HyperlinkElementUtilsImpl, "get_protocol"),
        .set_protocol = @hasDecl(HyperlinkElementUtilsImpl, "set_protocol"),
        .get_username = @hasDecl(HyperlinkElementUtilsImpl, "get_username"),
        .set_username = @hasDecl(HyperlinkElementUtilsImpl, "set_username"),
        .get_password = @hasDecl(HyperlinkElementUtilsImpl, "get_password"),
        .set_password = @hasDecl(HyperlinkElementUtilsImpl, "set_password"),
        .get_host = @hasDecl(HyperlinkElementUtilsImpl, "get_host"),
        .set_host = @hasDecl(HyperlinkElementUtilsImpl, "set_host"),
        .get_hostname = @hasDecl(HyperlinkElementUtilsImpl, "get_hostname"),
        .set_hostname = @hasDecl(HyperlinkElementUtilsImpl, "set_hostname"),
        .get_port = @hasDecl(HyperlinkElementUtilsImpl, "get_port"),
        .set_port = @hasDecl(HyperlinkElementUtilsImpl, "set_port"),
        .get_pathname = @hasDecl(HyperlinkElementUtilsImpl, "get_pathname"),
        .set_pathname = @hasDecl(HyperlinkElementUtilsImpl, "set_pathname"),
        .get_search = @hasDecl(HyperlinkElementUtilsImpl, "get_search"),
        .set_search = @hasDecl(HyperlinkElementUtilsImpl, "set_search"),
        .get_hash = @hasDecl(HyperlinkElementUtilsImpl, "get_hash"),
        .set_hash = @hasDecl(HyperlinkElementUtilsImpl, "set_hash"),
        .get_hreflang = true,
        .set_hreflang = true,
        .get_type = true,
        .set_type = true,
    };
};
