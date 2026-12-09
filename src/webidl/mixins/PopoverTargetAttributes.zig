//! Auto-generated mixin: PopoverTargetAttributes
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PopoverTargetAttributesImpl = @import("impls").PopoverTargetAttributes;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Element = @import("interfaces").Element;
const DOMString = @import("typedefs").DOMString;

const impl = @import("impls").PopoverTargetAttributes;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "PopoverTargetAttributes")) {
        if (comptime @hasDecl(impls.PopoverTargetAttributes, "installHooks")) impls.PopoverTargetAttributes.installHooks();
    }
}

/// Extended attributes: [CEReactions], [Reflect="popovertarget"]
pub fn get_popoverTargetElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    if (comptime !implemented.get_popoverTargetElement) @compileError("PopoverTargetAttributesImpl declares no get_popoverTargetElement: PopoverTargetAttributes.popoverTargetElement is not implemented");
    return try PopoverTargetAttributesImpl.get_popoverTargetElement(instance);
}

/// Extended attributes: [CEReactions], [Reflect="popovertarget"]
pub fn set_popoverTargetElement(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
    if (comptime !implemented.set_popoverTargetElement) @compileError("PopoverTargetAttributesImpl declares no set_popoverTargetElement: PopoverTargetAttributes.popoverTargetElement is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    try PopoverTargetAttributesImpl.set_popoverTargetElement(instance, value);
}

/// Extended attributes: [CEReactions]
pub fn get_popoverTargetAction(instance: *runtime.Instance) anyerror!runtime.DOMString {
    if (comptime !implemented.get_popoverTargetAction) @compileError("PopoverTargetAttributesImpl declares no get_popoverTargetAction: PopoverTargetAttributes.popoverTargetAction is not implemented");
    return try PopoverTargetAttributesImpl.get_popoverTargetAction(instance);
}

/// Extended attributes: [CEReactions]
pub fn set_popoverTargetAction(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    if (comptime !implemented.set_popoverTargetAction) @compileError("PopoverTargetAttributesImpl declares no set_popoverTargetAction: PopoverTargetAttributes.popoverTargetAction is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    try PopoverTargetAttributesImpl.set_popoverTargetAction(instance, value);
}

/// WebIDL interface types: the interface each interface-typed argument
/// and attribute value converts to - a TypeError unless the value implements
/// it (function, argument index - an attribute setter's value is 0 -,
/// interface; a nullable, sequence or record value by its elements').
pub const interface_arguments = .{
    .{ "set_popoverTargetElement", 0, "Element" },
};

/// HTML [CEReactions]: the functions that run a custom element reactions
/// bracket - the binding dispatches each in a catch scope, where
/// engine.withPendingExceptionSetAside sets aside what the member leaves
/// pending.
pub const ce_reactions = .{
    "set_popoverTargetElement",
    "set_popoverTargetAction",
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_popoverTargetElement = @hasDecl(PopoverTargetAttributesImpl, "get_popoverTargetElement"),
    .set_popoverTargetElement = @hasDecl(PopoverTargetAttributesImpl, "set_popoverTargetElement"),
    .get_popoverTargetAction = @hasDecl(PopoverTargetAttributesImpl, "get_popoverTargetAction"),
    .set_popoverTargetAction = @hasDecl(PopoverTargetAttributesImpl, "set_popoverTargetAction"),
};
