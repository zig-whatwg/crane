//! Auto-generated mixin: PaintTimingMixin
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PaintTimingMixinImpl = @import("impls").PaintTimingMixin;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;

const impl = @import("impls").PaintTimingMixin;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "PaintTimingMixin")) {
        if (comptime @hasDecl(impls.PaintTimingMixin, "installHooks")) impls.PaintTimingMixin.installHooks();
    }
}

pub fn get_paintTime(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
    if (comptime !implemented.get_paintTime) @compileError("PaintTimingMixinImpl declares no get_paintTime: PaintTimingMixin.paintTime is not implemented");
    return try PaintTimingMixinImpl.get_paintTime(instance);
}

pub fn get_presentationTime(instance: *runtime.Instance) anyerror!?DOMHighResTimeStamp {
    if (comptime !implemented.get_presentationTime) @compileError("PaintTimingMixinImpl declares no get_presentationTime: PaintTimingMixin.presentationTime is not implemented");
    return try PaintTimingMixinImpl.get_presentationTime(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_paintTime = @hasDecl(PaintTimingMixinImpl, "get_paintTime"),
    .get_presentationTime = @hasDecl(PaintTimingMixinImpl, "get_presentationTime"),
};
