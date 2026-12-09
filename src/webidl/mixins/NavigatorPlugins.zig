//! Auto-generated mixin: NavigatorPlugins
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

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

const impl = @import("impls").NavigatorPlugins;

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
    return try NavigatorPluginsImpl.get_plugins(instance);
}

/// Extended attributes: [SameObject]
pub fn get_mimeTypes(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_mimeTypes) @compileError("NavigatorPluginsImpl declares no get_mimeTypes: NavigatorPlugins.mimeTypes is not implemented");
    return try NavigatorPluginsImpl.get_mimeTypes(instance);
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
