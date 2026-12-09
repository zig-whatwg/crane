//! Auto-generated mixin: CanvasSettings
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasSettingsImpl = @import("impls").CanvasSettings;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CanvasRenderingContext2DSettings = @import("dictionaries").CanvasRenderingContext2DSettings;

const impl = @import("impls").CanvasSettings;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CanvasSettings")) {
        if (comptime @hasDecl(impls.CanvasSettings, "installHooks")) impls.CanvasSettings.installHooks();
    }
}

pub fn call_getContextAttributes(instance: *runtime.Instance) anyerror!CanvasRenderingContext2DSettings {
    if (comptime !implemented.call_getContextAttributes) @compileError("CanvasSettingsImpl declares no call_getContextAttributes: CanvasSettings.getContextAttributes is not implemented");
    return try CanvasSettingsImpl.call_getContextAttributes(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_getContextAttributes = false, // CanvasSettingsImpl.call_getContextAttributes is a NotImplemented stub
};
