//! Auto-generated mixin: Slottable
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SlottableImpl = @import("impls").Slottable;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;

const impl = @import("impls").Slottable;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "Slottable")) {
        if (comptime @hasDecl(impls.Slottable, "installHooks")) impls.Slottable.installHooks();
    }
}

pub fn get_assignedSlot(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    if (comptime !implemented.get_assignedSlot) @compileError("SlottableImpl declares no get_assignedSlot: Slottable.assignedSlot is not implemented");
    return try SlottableImpl.get_assignedSlot(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_assignedSlot = @hasDecl(SlottableImpl, "get_assignedSlot"),
};
