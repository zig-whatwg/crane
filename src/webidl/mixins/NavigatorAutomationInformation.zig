//! Auto-generated mixin: NavigatorAutomationInformation
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorAutomationInformationImpl = @import("impls").NavigatorAutomationInformation;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

const impl = @import("impls").NavigatorAutomationInformation;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NavigatorAutomationInformation")) {
        if (comptime @hasDecl(impls.NavigatorAutomationInformation, "installHooks")) impls.NavigatorAutomationInformation.installHooks();
    }
}

pub fn get_webdriver(instance: *runtime.Instance) anyerror!bool {
    if (comptime !implemented.get_webdriver) @compileError("NavigatorAutomationInformationImpl declares no get_webdriver: NavigatorAutomationInformation.webdriver is not implemented");
    return try NavigatorAutomationInformationImpl.get_webdriver(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_webdriver = false, // NavigatorAutomationInformationImpl.get_webdriver is a NotImplemented stub
};
