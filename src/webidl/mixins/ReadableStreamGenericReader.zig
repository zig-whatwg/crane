//! Auto-generated mixin: ReadableStreamGenericReader
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ReadableStreamGenericReaderImpl = @import("impls").ReadableStreamGenericReader;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

const impl = @import("impls").ReadableStreamGenericReader;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "ReadableStreamGenericReader")) {
        if (comptime @hasDecl(impls.ReadableStreamGenericReader, "installHooks")) impls.ReadableStreamGenericReader.installHooks();
    }
}

pub fn get_closed(instance: *runtime.Instance) anyerror!runtime.JSValue {
    if (comptime !implemented.get_closed) @compileError("ReadableStreamGenericReaderImpl declares no get_closed: ReadableStreamGenericReader.closed is not implemented");
    return try ReadableStreamGenericReaderImpl.get_closed(instance);
}

pub fn call_cancel(instance: *runtime.Instance, reason: webidl.Opt(runtime.JSValue)) anyerror!runtime.JSValue {
    if (comptime !implemented.call_cancel) @compileError("ReadableStreamGenericReaderImpl declares no call_cancel: ReadableStreamGenericReader.cancel is not implemented");

    return try ReadableStreamGenericReaderImpl.call_cancel(instance, reason);
}

/// WebIDL: operations whose return type is a promise - an exception in
/// their steps becomes a rejected promise.
/// So does a promise-typed attribute's getter.
pub const promise_returning = .{
    "get_closed",
    "call_cancel",
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_closed = @hasDecl(ReadableStreamGenericReaderImpl, "get_closed"),
    .call_cancel = @hasDecl(ReadableStreamGenericReaderImpl, "call_cancel"),
};
