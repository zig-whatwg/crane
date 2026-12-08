//! Auto-generated mixin: ARIANotifyMixin
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ARIANotifyMixinImpl = @import("impls").ARIANotifyMixin;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AriaNotificationOptions = @import("dictionaries").AriaNotificationOptions;
const DOMString = @import("typedefs").DOMString;

const impl = @import("impls").ARIANotifyMixin;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "ARIANotifyMixin")) {
        if (comptime @hasDecl(impls.ARIANotifyMixin, "installHooks")) impls.ARIANotifyMixin.installHooks();
    }
}

pub fn call_ariaNotify(instance: *runtime.Instance, announcement: runtime.DOMString, options: webidl.Opt(AriaNotificationOptions)) anyerror!void {
    if (comptime !implemented.call_ariaNotify) @compileError("ARIANotifyMixinImpl declares no call_ariaNotify: ARIANotifyMixin.ariaNotify is not implemented");

    return try ARIANotifyMixinImpl.call_ariaNotify(instance, announcement, options);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_ariaNotify = false, // ARIANotifyMixinImpl.call_ariaNotify is a NotImplemented stub
};
