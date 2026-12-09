//! Auto-generated mixin: CredentialUserData
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CredentialUserDataImpl = @import("impls").CredentialUserData;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const USVString = @import("typedefs").USVString;

const impl = @import("impls").CredentialUserData;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CredentialUserData")) {
        if (comptime @hasDecl(impls.CredentialUserData, "installHooks")) impls.CredentialUserData.installHooks();
    }
}

pub fn get_name(instance: *runtime.Instance) anyerror!runtime.USVString {
    if (comptime !implemented.get_name) @compileError("CredentialUserDataImpl declares no get_name: CredentialUserData.name is not implemented");
    return try CredentialUserDataImpl.get_name(instance);
}

pub fn get_iconURL(instance: *runtime.Instance) anyerror!runtime.USVString {
    if (comptime !implemented.get_iconURL) @compileError("CredentialUserDataImpl declares no get_iconURL: CredentialUserData.iconURL is not implemented");
    return try CredentialUserDataImpl.get_iconURL(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_name = false, // CredentialUserDataImpl.get_name is a NotImplemented stub
    .get_iconURL = false, // CredentialUserDataImpl.get_iconURL is a NotImplemented stub
};
