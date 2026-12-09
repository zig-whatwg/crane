//! Auto-generated mixin: PushManagerAttribute
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PushManagerAttributeImpl = @import("impls").PushManagerAttribute;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PushManager = @import("interfaces").PushManager;

const impl = @import("impls").PushManagerAttribute;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "PushManagerAttribute")) {
        if (comptime @hasDecl(impls.PushManagerAttribute, "installHooks")) impls.PushManagerAttribute.installHooks();
    }
}

pub fn get_pushManager(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_pushManager) @compileError("PushManagerAttributeImpl declares no get_pushManager: PushManagerAttribute.pushManager is not implemented");
    return try PushManagerAttributeImpl.get_pushManager(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_pushManager = false, // PushManagerAttributeImpl.get_pushManager is a NotImplemented stub
};
