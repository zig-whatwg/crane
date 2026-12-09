//! Auto-generated mixin: GlobalPrivacyControl
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GlobalPrivacyControlImpl = @import("impls").GlobalPrivacyControl;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

const impl = @import("impls").GlobalPrivacyControl;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "GlobalPrivacyControl")) {
        if (comptime @hasDecl(impls.GlobalPrivacyControl, "installHooks")) impls.GlobalPrivacyControl.installHooks();
    }
}

pub fn get_globalPrivacyControl(instance: *runtime.Instance) anyerror!bool {
    if (comptime !implemented.get_globalPrivacyControl) @compileError("GlobalPrivacyControlImpl declares no get_globalPrivacyControl: GlobalPrivacyControl.globalPrivacyControl is not implemented");
    return try GlobalPrivacyControlImpl.get_globalPrivacyControl(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_globalPrivacyControl = false, // GlobalPrivacyControlImpl.get_globalPrivacyControl is a NotImplemented stub
};
