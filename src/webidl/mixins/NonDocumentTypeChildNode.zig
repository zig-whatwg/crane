//! Auto-generated mixin: NonDocumentTypeChildNode
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NonDocumentTypeChildNodeImpl = @import("impls").NonDocumentTypeChildNode;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Element = @import("interfaces").Element;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const WritableStream = @import("interfaces").WritableStream;
const DOMString = @import("typedefs").DOMString;

const impl = @import("impls").NonDocumentTypeChildNode;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NonDocumentTypeChildNode")) {
        if (comptime @hasDecl(impls.NonDocumentTypeChildNode, "installHooks")) impls.NonDocumentTypeChildNode.installHooks();
    }
}

pub fn get_previousElementSibling(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    if (comptime !implemented.get_previousElementSibling) @compileError("NonDocumentTypeChildNodeImpl declares no get_previousElementSibling: NonDocumentTypeChildNode.previousElementSibling is not implemented");
    return try NonDocumentTypeChildNodeImpl.get_previousElementSibling(instance);
}

pub fn get_nextElementSibling(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    if (comptime !implemented.get_nextElementSibling) @compileError("NonDocumentTypeChildNodeImpl declares no get_nextElementSibling: NonDocumentTypeChildNode.nextElementSibling is not implemented");
    return try NonDocumentTypeChildNodeImpl.get_nextElementSibling(instance);
}

/// Extended attributes: [CEReactions]
pub fn call_replaceWithHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(SetHTMLOptions)) anyerror!void {
    if (comptime !implemented.call_replaceWithHTML) @compileError("NonDocumentTypeChildNodeImpl declares no call_replaceWithHTML: NonDocumentTypeChildNode.replaceWithHTML is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try NonDocumentTypeChildNodeImpl.call_replaceWithHTML(instance, html, options);
}

/// Extended attributes: [CEReactions]
pub fn call_afterHTMLUnsafe(instance: *runtime.Instance, html: TrustedHTMLOrDOMString, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!void {
    if (comptime !implemented.call_afterHTMLUnsafe) @compileError("NonDocumentTypeChildNodeImpl declares no call_afterHTMLUnsafe: NonDocumentTypeChildNode.afterHTMLUnsafe is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try NonDocumentTypeChildNodeImpl.call_afterHTMLUnsafe(instance, html, options);
}

/// Extended attributes: [NewObject]
pub fn call_streamBeforeHTML(instance: *runtime.Instance, options: webidl.Opt(SetHTMLOptions)) anyerror!*runtime.Instance {
    if (comptime !implemented.call_streamBeforeHTML) @compileError("NonDocumentTypeChildNodeImpl declares no call_streamBeforeHTML: NonDocumentTypeChildNode.streamBeforeHTML is not implemented");
    // [NewObject] - Caller owns the returned object

    return try NonDocumentTypeChildNodeImpl.call_streamBeforeHTML(instance, options);
}

/// Extended attributes: [CEReactions], [NewObject]
pub fn call_streamReplaceWithHTML(instance: *runtime.Instance, options: webidl.Opt(SetHTMLOptions)) anyerror!*runtime.Instance {
    if (comptime !implemented.call_streamReplaceWithHTML) @compileError("NonDocumentTypeChildNodeImpl declares no call_streamReplaceWithHTML: NonDocumentTypeChildNode.streamReplaceWithHTML is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    // [NewObject] - Caller owns the returned object

    const result = NonDocumentTypeChildNodeImpl.call_streamReplaceWithHTML(instance, options) catch |err| {
        runtime.CEReactions.end(ce_scope);
        return err;
    };
    // A result the reactions freed (its realm ended) is not returned.
    const result_generation = runtime.SlabAllocator.generationOf(result);
    runtime.CEReactions.end(ce_scope);
    if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
    return result;
}

/// Extended attributes: [CEReactions]
pub fn call_replaceWithHTMLUnsafe(instance: *runtime.Instance, html: TrustedHTMLOrDOMString, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!void {
    if (comptime !implemented.call_replaceWithHTMLUnsafe) @compileError("NonDocumentTypeChildNodeImpl declares no call_replaceWithHTMLUnsafe: NonDocumentTypeChildNode.replaceWithHTMLUnsafe is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try NonDocumentTypeChildNodeImpl.call_replaceWithHTMLUnsafe(instance, html, options);
}

/// Extended attributes: [CEReactions]
pub fn call_afterHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(SetHTMLOptions)) anyerror!void {
    if (comptime !implemented.call_afterHTML) @compileError("NonDocumentTypeChildNodeImpl declares no call_afterHTML: NonDocumentTypeChildNode.afterHTML is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try NonDocumentTypeChildNodeImpl.call_afterHTML(instance, html, options);
}

/// Extended attributes: [NewObject]
pub fn call_streamAfterHTML(instance: *runtime.Instance, options: webidl.Opt(SetHTMLOptions)) anyerror!*runtime.Instance {
    if (comptime !implemented.call_streamAfterHTML) @compileError("NonDocumentTypeChildNodeImpl declares no call_streamAfterHTML: NonDocumentTypeChildNode.streamAfterHTML is not implemented");
    // [NewObject] - Caller owns the returned object

    return try NonDocumentTypeChildNodeImpl.call_streamAfterHTML(instance, options);
}

/// Extended attributes: [NewObject]
pub fn call_streamAfterHTMLUnsafe(instance: *runtime.Instance, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
    if (comptime !implemented.call_streamAfterHTMLUnsafe) @compileError("NonDocumentTypeChildNodeImpl declares no call_streamAfterHTMLUnsafe: NonDocumentTypeChildNode.streamAfterHTMLUnsafe is not implemented");
    // [NewObject] - Caller owns the returned object

    return try NonDocumentTypeChildNodeImpl.call_streamAfterHTMLUnsafe(instance, options);
}

/// Extended attributes: [CEReactions]
pub fn call_beforeHTMLUnsafe(instance: *runtime.Instance, html: TrustedHTMLOrDOMString, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!void {
    if (comptime !implemented.call_beforeHTMLUnsafe) @compileError("NonDocumentTypeChildNodeImpl declares no call_beforeHTMLUnsafe: NonDocumentTypeChildNode.beforeHTMLUnsafe is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try NonDocumentTypeChildNodeImpl.call_beforeHTMLUnsafe(instance, html, options);
}

/// Extended attributes: [CEReactions]
pub fn call_beforeHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(SetHTMLOptions)) anyerror!void {
    if (comptime !implemented.call_beforeHTML) @compileError("NonDocumentTypeChildNodeImpl declares no call_beforeHTML: NonDocumentTypeChildNode.beforeHTML is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    defer runtime.CEReactions.end(ce_scope);

    return try NonDocumentTypeChildNodeImpl.call_beforeHTML(instance, html, options);
}

/// Extended attributes: [NewObject]
pub fn call_streamBeforeHTMLUnsafe(instance: *runtime.Instance, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
    if (comptime !implemented.call_streamBeforeHTMLUnsafe) @compileError("NonDocumentTypeChildNodeImpl declares no call_streamBeforeHTMLUnsafe: NonDocumentTypeChildNode.streamBeforeHTMLUnsafe is not implemented");
    // [NewObject] - Caller owns the returned object

    return try NonDocumentTypeChildNodeImpl.call_streamBeforeHTMLUnsafe(instance, options);
}

/// Extended attributes: [CEReactions], [NewObject]
pub fn call_streamReplaceWithHTMLUnsafe(instance: *runtime.Instance, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
    if (comptime !implemented.call_streamReplaceWithHTMLUnsafe) @compileError("NonDocumentTypeChildNodeImpl declares no call_streamReplaceWithHTMLUnsafe: NonDocumentTypeChildNode.streamReplaceWithHTMLUnsafe is not implemented");
    // [CEReactions] - Trigger Custom Element lifecycle callbacks
    const ce_scope = runtime.CEReactions.begin(instance);
    // [NewObject] - Caller owns the returned object

    const result = NonDocumentTypeChildNodeImpl.call_streamReplaceWithHTMLUnsafe(instance, options) catch |err| {
        runtime.CEReactions.end(ce_scope);
        return err;
    };
    // A result the reactions freed (its realm ended) is not returned.
    const result_generation = runtime.SlabAllocator.generationOf(result);
    runtime.CEReactions.end(ce_scope);
    if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
    return result;
}

/// WebIDL [NewObject] operations: a new platform object per call, which
/// the binding frees itself when it cannot wrap it.
pub const new_object_operations = .{
    "call_streamBeforeHTML",
    "call_streamReplaceWithHTML",
    "call_streamAfterHTML",
    "call_streamAfterHTMLUnsafe",
    "call_streamBeforeHTMLUnsafe",
    "call_streamReplaceWithHTMLUnsafe",
};

/// HTML [CEReactions]: the functions that run a custom element reactions
/// bracket - the binding dispatches each in a catch scope, where
/// engine.withPendingExceptionSetAside sets aside what the member leaves
/// pending.
pub const ce_reactions = .{
    "call_replaceWithHTML",
    "call_afterHTMLUnsafe",
    "call_streamReplaceWithHTML",
    "call_replaceWithHTMLUnsafe",
    "call_afterHTML",
    "call_beforeHTMLUnsafe",
    "call_beforeHTML",
    "call_streamReplaceWithHTMLUnsafe",
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_previousElementSibling = @hasDecl(NonDocumentTypeChildNodeImpl, "get_previousElementSibling"),
    .get_nextElementSibling = @hasDecl(NonDocumentTypeChildNodeImpl, "get_nextElementSibling"),
    .call_replaceWithHTML = @hasDecl(NonDocumentTypeChildNodeImpl, "call_replaceWithHTML"),
    .call_afterHTMLUnsafe = @hasDecl(NonDocumentTypeChildNodeImpl, "call_afterHTMLUnsafe"),
    .call_streamBeforeHTML = @hasDecl(NonDocumentTypeChildNodeImpl, "call_streamBeforeHTML"),
    .call_streamReplaceWithHTML = @hasDecl(NonDocumentTypeChildNodeImpl, "call_streamReplaceWithHTML"),
    .call_replaceWithHTMLUnsafe = @hasDecl(NonDocumentTypeChildNodeImpl, "call_replaceWithHTMLUnsafe"),
    .call_afterHTML = @hasDecl(NonDocumentTypeChildNodeImpl, "call_afterHTML"),
    .call_streamAfterHTML = @hasDecl(NonDocumentTypeChildNodeImpl, "call_streamAfterHTML"),
    .call_streamAfterHTMLUnsafe = @hasDecl(NonDocumentTypeChildNodeImpl, "call_streamAfterHTMLUnsafe"),
    .call_beforeHTMLUnsafe = @hasDecl(NonDocumentTypeChildNodeImpl, "call_beforeHTMLUnsafe"),
    .call_beforeHTML = @hasDecl(NonDocumentTypeChildNodeImpl, "call_beforeHTML"),
    .call_streamBeforeHTMLUnsafe = @hasDecl(NonDocumentTypeChildNodeImpl, "call_streamBeforeHTMLUnsafe"),
    .call_streamReplaceWithHTMLUnsafe = @hasDecl(NonDocumentTypeChildNodeImpl, "call_streamReplaceWithHTMLUnsafe"),
};
