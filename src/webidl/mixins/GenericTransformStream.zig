//! Auto-generated mixin: GenericTransformStream
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GenericTransformStreamImpl = @import("impls").GenericTransformStream;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ReadableStream = @import("interfaces").ReadableStream;
const WritableStream = @import("interfaces").WritableStream;

const impl = @import("impls").GenericTransformStream;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "GenericTransformStream")) {
        if (comptime @hasDecl(impls.GenericTransformStream, "installHooks")) impls.GenericTransformStream.installHooks();
    }
}

pub fn get_readable(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_readable) @compileError("GenericTransformStreamImpl declares no get_readable: GenericTransformStream.readable is not implemented");
    return try GenericTransformStreamImpl.get_readable(instance);
}

pub fn get_writable(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_writable) @compileError("GenericTransformStreamImpl declares no get_writable: GenericTransformStream.writable is not implemented");
    return try GenericTransformStreamImpl.get_writable(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_readable = @hasDecl(GenericTransformStreamImpl, "get_readable"),
    .get_writable = @hasDecl(GenericTransformStreamImpl, "get_writable"),
};
