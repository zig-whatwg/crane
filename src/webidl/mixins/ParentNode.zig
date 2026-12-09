//! Auto-generated mixin: ParentNode
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ParentNodeImpl = @import("impls").ParentNode;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Element = @import("interfaces").Element;
const Node = @import("interfaces").Node;
const NodeList = @import("interfaces").NodeList;
const HTMLCollection = @import("interfaces").HTMLCollection;
const DOMString = @import("typedefs").DOMString;

const impl = @import("impls").ParentNode;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "ParentNode")) {
        if (comptime @hasDecl(impls.ParentNode, "installHooks")) impls.ParentNode.installHooks();
    }
}

pub const NodeOrString = impl.NodeOrString;

/// Extended attributes: [SameObject]
pub fn get_children(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_children) @compileError("ParentNodeImpl declares no get_children: ParentNode.children is not implemented");
    return try ParentNodeImpl.get_children(instance);
}

pub fn get_firstElementChild(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    if (comptime !implemented.get_firstElementChild) @compileError("ParentNodeImpl declares no get_firstElementChild: ParentNode.firstElementChild is not implemented");
    return try ParentNodeImpl.get_firstElementChild(instance);
}

pub fn get_lastElementChild(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    if (comptime !implemented.get_lastElementChild) @compileError("ParentNodeImpl declares no get_lastElementChild: ParentNode.lastElementChild is not implemented");
    return try ParentNodeImpl.get_lastElementChild(instance);
}

pub fn get_childElementCount(instance: *runtime.Instance) anyerror!u32 {
    if (comptime !implemented.get_childElementCount) @compileError("ParentNodeImpl declares no get_childElementCount: ParentNode.childElementCount is not implemented");
    return try ParentNodeImpl.get_childElementCount(instance);
}

pub fn call_querySelector(instance: *runtime.Instance, selectors: runtime.DOMString) anyerror!?*runtime.Instance {
    if (comptime !implemented.call_querySelector) @compileError("ParentNodeImpl declares no call_querySelector: ParentNode.querySelector is not implemented");

    return try ParentNodeImpl.call_querySelector(instance, selectors);
}

/// Extended attributes: [NewObject]
pub fn call_querySelectorAll(instance: *runtime.Instance, selectors: runtime.DOMString) anyerror!*runtime.Instance {
    if (comptime !implemented.call_querySelectorAll) @compileError("ParentNodeImpl declares no call_querySelectorAll: ParentNode.querySelectorAll is not implemented");
    // [NewObject] - Caller owns the returned object

    return try ParentNodeImpl.call_querySelectorAll(instance, selectors);
}

/// Extended attributes: [CEReactions], [Unscopable]
pub fn call_prepend(instance: *runtime.Instance, nodes: []const mixins.ParentNode.NodeOrString) anyerror!void {
    if (comptime !implemented.call_prepend) @compileError("ParentNodeImpl declares no call_prepend: ParentNode.prepend is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try ParentNodeImpl.call_prepend(instance, nodes);
}

/// Extended attributes: [CEReactions]
pub fn call_moveBefore(instance: *runtime.Instance, node: *runtime.Instance, child: ?*runtime.Instance) anyerror!void {
    if (comptime !implemented.call_moveBefore) @compileError("ParentNodeImpl declares no call_moveBefore: ParentNode.moveBefore is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try ParentNodeImpl.call_moveBefore(instance, node, child);
}

/// Extended attributes: [CEReactions], [Unscopable]
pub fn call_append(instance: *runtime.Instance, nodes: []const mixins.ParentNode.NodeOrString) anyerror!void {
    if (comptime !implemented.call_append) @compileError("ParentNodeImpl declares no call_append: ParentNode.append is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try ParentNodeImpl.call_append(instance, nodes);
}

/// Extended attributes: [CEReactions], [Unscopable]
pub fn call_replaceChildren(instance: *runtime.Instance, nodes: []const mixins.ParentNode.NodeOrString) anyerror!void {
    if (comptime !implemented.call_replaceChildren) @compileError("ParentNodeImpl declares no call_replaceChildren: ParentNode.replaceChildren is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try ParentNodeImpl.call_replaceChildren(instance, nodes);
}

/// WebIDL interface types: the interface each interface-typed argument
/// and attribute value converts to - a TypeError unless the value implements
/// it (function, argument index - an attribute setter's value is 0 -,
/// interface; a nullable, sequence or record value by its elements').
pub const interface_arguments = .{
    .{ "call_moveBefore", 0, "Node" },
    .{ "call_moveBefore", 1, "Node" },
};

/// WebIDL [NewObject] operations: a new platform object per call, which
/// the binding frees itself when it cannot wrap it.
pub const new_object_operations = .{
    "call_querySelectorAll",
};

/// HTML [CEReactions]: the functions that run a custom element reactions
/// bracket - the binding dispatches each in a catch scope, where
/// engine.withPendingExceptionSetAside sets aside what the member leaves
/// pending.
pub const ce_reactions = .{
    "call_prepend",
    "call_moveBefore",
    "call_append",
    "call_replaceChildren",
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_children = @hasDecl(ParentNodeImpl, "get_children"),
    .get_firstElementChild = @hasDecl(ParentNodeImpl, "get_firstElementChild"),
    .get_lastElementChild = @hasDecl(ParentNodeImpl, "get_lastElementChild"),
    .get_childElementCount = @hasDecl(ParentNodeImpl, "get_childElementCount"),
    .call_querySelector = @hasDecl(ParentNodeImpl, "call_querySelector"),
    .call_querySelectorAll = @hasDecl(ParentNodeImpl, "call_querySelectorAll"),
    .call_prepend = @hasDecl(ParentNodeImpl, "call_prepend"),
    .call_moveBefore = @hasDecl(ParentNodeImpl, "call_moveBefore"),
    .call_append = @hasDecl(ParentNodeImpl, "call_append"),
    .call_replaceChildren = @hasDecl(ParentNodeImpl, "call_replaceChildren"),
};
