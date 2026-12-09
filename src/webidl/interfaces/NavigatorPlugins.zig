//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorPluginsImpl = @import("impls").NavigatorPlugins;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const MimeTypeArray = @import("interfaces").MimeTypeArray;
const PluginArray = @import("interfaces").PluginArray;

pub const NavigatorPlugins = struct {
    pub const Meta = struct {
        pub const name = "NavigatorPlugins";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("NavigatorPlugins", implemented, .{
            .{ "plugins", "get_plugins", null },
            .{ "mimeTypes", "get_mimeTypes", null },
            .{ "pdfViewerEnabled", "get_pdfViewerEnabled", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "javaEnabled", "call_javaEnabled", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "javaEnabled",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("NavigatorPlugins", implemented, .{
            .{ "plugins", "get_plugins", null },
            .{ "mimeTypes", "get_mimeTypes", null },
            .{ "pdfViewerEnabled", "get_pdfViewerEnabled", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("NavigatorPlugins", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_plugins: ?*runtime.Instance = null,
            cached_mimeTypes: ?*runtime.Instance = null,
            _internal: ?*NavigatorPluginsImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "NavigatorPlugins")) {
            if (comptime @hasDecl(impls.NavigatorPlugins, "installHooks")) impls.NavigatorPlugins.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_plugins(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_plugins) @compileError("NavigatorPluginsImpl declares no get_plugins: NavigatorPlugins.plugins is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_plugins) |cached| {
            return cached;
        }
        const value = try NavigatorPluginsImpl.get_plugins(instance);
        try @import("dom").same_object_cache.made(instance, value, "plugins", .per_miss);
        state.own.cached_plugins = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_mimeTypes(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_mimeTypes) @compileError("NavigatorPluginsImpl declares no get_mimeTypes: NavigatorPlugins.mimeTypes is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_mimeTypes) |cached| {
            return cached;
        }
        const value = try NavigatorPluginsImpl.get_mimeTypes(instance);
        try @import("dom").same_object_cache.made(instance, value, "mimeTypes", .per_miss);
        state.own.cached_mimeTypes = value;
        return value;
    }

    pub fn get_pdfViewerEnabled(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_pdfViewerEnabled) @compileError("NavigatorPluginsImpl declares no get_pdfViewerEnabled: NavigatorPlugins.pdfViewerEnabled is not implemented");
        return try NavigatorPluginsImpl.get_pdfViewerEnabled(instance);
    }

    pub fn call_javaEnabled(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_javaEnabled) @compileError("NavigatorPluginsImpl declares no call_javaEnabled: NavigatorPlugins.javaEnabled is not implemented");
        return try NavigatorPluginsImpl.call_javaEnabled(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_plugins = @hasDecl(NavigatorPluginsImpl, "get_plugins"),
        .get_mimeTypes = @hasDecl(NavigatorPluginsImpl, "get_mimeTypes"),
        .get_pdfViewerEnabled = @hasDecl(NavigatorPluginsImpl, "get_pdfViewerEnabled"),
        .call_javaEnabled = @hasDecl(NavigatorPluginsImpl, "call_javaEnabled"),
    };
};
