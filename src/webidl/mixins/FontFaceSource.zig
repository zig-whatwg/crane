//! Auto-generated mixin: FontFaceSource
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const FontFaceSourceImpl = @import("impls").FontFaceSource;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const FontFaceSet = @import("interfaces").FontFaceSet;

const impl = @import("impls").FontFaceSource;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "FontFaceSource")) {
        if (comptime @hasDecl(impls.FontFaceSource, "installHooks")) impls.FontFaceSource.installHooks();
    }
}

pub fn get_fonts(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_fonts) @compileError("FontFaceSourceImpl declares no get_fonts: FontFaceSource.fonts is not implemented");
    return try FontFaceSourceImpl.get_fonts(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_fonts = @hasDecl(FontFaceSourceImpl, "get_fonts"),
};
