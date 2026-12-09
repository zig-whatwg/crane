//! Auto-generated mixin: ChildNode
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ChildNodeImpl = @import("impls").ChildNode;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Node = @import("interfaces").Node;
const DOMString = @import("typedefs").DOMString;

const impl = @import("impls").ChildNode;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "ChildNode")) {
        if (comptime @hasDecl(impls.ChildNode, "installHooks")) impls.ChildNode.installHooks();
    }
}

/// Extended attributes: [CEReactions], [Unscopable]
pub fn call_before(instance: *runtime.Instance, nodes: []const mixins.ParentNode.NodeOrString) anyerror!void {
    if (comptime !implemented.call_before) @compileError("ChildNodeImpl declares no call_before: ChildNode.before is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try ChildNodeImpl.call_before(instance, nodes);
}

/// Extended attributes: [CEReactions], [Unscopable]
pub fn call_replaceWith(instance: *runtime.Instance, nodes: []const mixins.ParentNode.NodeOrString) anyerror!void {
    if (comptime !implemented.call_replaceWith) @compileError("ChildNodeImpl declares no call_replaceWith: ChildNode.replaceWith is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try ChildNodeImpl.call_replaceWith(instance, nodes);
}

/// Extended attributes: [CEReactions], [Unscopable]
pub fn call_remove(instance: *runtime.Instance) anyerror!void {
    if (comptime !implemented.call_remove) @compileError("ChildNodeImpl declares no call_remove: ChildNode.remove is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try ChildNodeImpl.call_remove(instance);
}

/// Extended attributes: [CEReactions], [Unscopable]
pub fn call_after(instance: *runtime.Instance, nodes: []const mixins.ParentNode.NodeOrString) anyerror!void {
    if (comptime !implemented.call_after) @compileError("ChildNodeImpl declares no call_after: ChildNode.after is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try ChildNodeImpl.call_after(instance, nodes);
}

/// HTML [CEReactions]: the functions that run a custom element reactions
/// bracket - the binding dispatches each in a catch scope, where
/// engine.withPendingExceptionSetAside sets aside what the member leaves
/// pending.
pub const ce_reactions = .{
    "call_before",
    "call_replaceWith",
    "call_remove",
    "call_after",
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_before = @hasDecl(ChildNodeImpl, "call_before"),
    .call_replaceWith = @hasDecl(ChildNodeImpl, "call_replaceWith"),
    .call_remove = @hasDecl(ChildNodeImpl, "call_remove"),
    .call_after = @hasDecl(ChildNodeImpl, "call_after"),
};
