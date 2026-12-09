//! Auto-generated mixin: XPathEvaluatorBase
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XPathEvaluatorBaseImpl = @import("impls").XPathEvaluatorBase;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const XPathNSResolver = @import("interfaces").XPathNSResolver;
const XPathExpression = @import("interfaces").XPathExpression;
const Node = @import("interfaces").Node;
const XPathResult = @import("interfaces").XPathResult;
const DOMString = @import("typedefs").DOMString;

const impl = @import("impls").XPathEvaluatorBase;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "XPathEvaluatorBase")) {
        if (comptime @hasDecl(impls.XPathEvaluatorBase, "installHooks")) impls.XPathEvaluatorBase.installHooks();
    }
}

pub fn call_createNSResolver(instance: *runtime.Instance, nodeResolver: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.call_createNSResolver) @compileError("XPathEvaluatorBaseImpl declares no call_createNSResolver: XPathEvaluatorBase.createNSResolver is not implemented");

    return try XPathEvaluatorBaseImpl.call_createNSResolver(instance, nodeResolver);
}

pub fn call_evaluate(instance: *runtime.Instance, expression: runtime.DOMString, contextNode: *runtime.Instance, resolver: webidl.Opt(?runtime.BorrowedCallbackInterface), @"type": webidl.Opt(u16), result: webidl.Opt(?*runtime.Instance)) anyerror!*runtime.Instance {
    if (comptime !implemented.call_evaluate) @compileError("XPathEvaluatorBaseImpl declares no call_evaluate: XPathEvaluatorBase.evaluate is not implemented");

    return try XPathEvaluatorBaseImpl.call_evaluate(instance, expression, contextNode, resolver, @"type", result);
}

/// Extended attributes: [NewObject]
pub fn call_createExpression(instance: *runtime.Instance, expression: runtime.DOMString, resolver: webidl.Opt(?runtime.BorrowedCallbackInterface)) anyerror!*runtime.Instance {
    if (comptime !implemented.call_createExpression) @compileError("XPathEvaluatorBaseImpl declares no call_createExpression: XPathEvaluatorBase.createExpression is not implemented");
    // [NewObject] - Caller owns the returned object

    return try XPathEvaluatorBaseImpl.call_createExpression(instance, expression, resolver);
}

/// WebIDL interface types: the interface each interface-typed argument
/// and attribute value converts to - a TypeError unless the value implements
/// it (function, argument index - an attribute setter's value is 0 -,
/// interface; a nullable, sequence or record value by its elements').
pub const interface_arguments = .{
    .{ "call_createNSResolver", 0, "Node" },
    .{ "call_evaluate", 1, "Node" },
    .{ "call_evaluate", 4, "XPathResult" },
};

/// WebIDL [NewObject] operations: a new platform object per call, which
/// the binding frees itself when it cannot wrap it.
pub const new_object_operations = .{
    "call_createExpression",
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_createNSResolver = @hasDecl(XPathEvaluatorBaseImpl, "call_createNSResolver"),
    .call_evaluate = @hasDecl(XPathEvaluatorBaseImpl, "call_evaluate"),
    .call_createExpression = @hasDecl(XPathEvaluatorBaseImpl, "call_createExpression"),
};
