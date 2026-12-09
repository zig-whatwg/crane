//! Auto-generated mixin: TextDecoderCommon
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const TextDecoderCommonImpl = @import("impls").TextDecoderCommon;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

const impl = @import("impls").TextDecoderCommon;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "TextDecoderCommon")) {
        if (comptime @hasDecl(impls.TextDecoderCommon, "installHooks")) impls.TextDecoderCommon.installHooks();
    }
}

pub fn get_encoding(instance: *runtime.Instance) anyerror!runtime.DOMString {
    if (comptime !implemented.get_encoding) @compileError("TextDecoderCommonImpl declares no get_encoding: TextDecoderCommon.encoding is not implemented");
    return try TextDecoderCommonImpl.get_encoding(instance);
}

pub fn get_fatal(instance: *runtime.Instance) anyerror!bool {
    if (comptime !implemented.get_fatal) @compileError("TextDecoderCommonImpl declares no get_fatal: TextDecoderCommon.fatal is not implemented");
    return try TextDecoderCommonImpl.get_fatal(instance);
}

pub fn get_ignoreBOM(instance: *runtime.Instance) anyerror!bool {
    if (comptime !implemented.get_ignoreBOM) @compileError("TextDecoderCommonImpl declares no get_ignoreBOM: TextDecoderCommon.ignoreBOM is not implemented");
    return try TextDecoderCommonImpl.get_ignoreBOM(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_encoding = @hasDecl(TextDecoderCommonImpl, "get_encoding"),
    .get_fatal = @hasDecl(TextDecoderCommonImpl, "get_fatal"),
    .get_ignoreBOM = @hasDecl(TextDecoderCommonImpl, "get_ignoreBOM"),
};
