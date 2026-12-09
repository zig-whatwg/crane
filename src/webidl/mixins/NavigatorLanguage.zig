//! Auto-generated mixin: NavigatorLanguage
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorLanguageImpl = @import("impls").NavigatorLanguage;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

const impl = @import("impls").NavigatorLanguage;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NavigatorLanguage")) {
        if (comptime @hasDecl(impls.NavigatorLanguage, "installHooks")) impls.NavigatorLanguage.installHooks();
    }
}

pub fn get_language(instance: *runtime.Instance) anyerror!runtime.DOMString {
    if (comptime !implemented.get_language) @compileError("NavigatorLanguageImpl declares no get_language: NavigatorLanguage.language is not implemented");
    return try NavigatorLanguageImpl.get_language(instance);
}

pub fn get_languages(instance: *runtime.Instance) anyerror!runtime.JSValue {
    if (comptime !implemented.get_languages) @compileError("NavigatorLanguageImpl declares no get_languages: NavigatorLanguage.languages is not implemented");
    return try NavigatorLanguageImpl.get_languages(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_language = @hasDecl(NavigatorLanguageImpl, "get_language"),
    .get_languages = @hasDecl(NavigatorLanguageImpl, "get_languages"),
};
