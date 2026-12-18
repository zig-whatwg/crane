//! Auto-generated mixin: SVGPathData
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGPathDataImpl = @import("impls").SVGPathData;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGPathDataSettings = @import("dictionaries").SVGPathDataSettings;
const SVGPathSegment = @import("interfaces").SVGPathSegment;

const impl = @import("impls").SVGPathData;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "SVGPathData")) {
        if (comptime @hasDecl(impls.SVGPathData, "installHooks")) impls.SVGPathData.installHooks();
    }
}

pub fn call_setPathData(instance: *runtime.Instance, pathData: []const *runtime.Instance) anyerror!void {
    if (comptime !implemented.call_setPathData) @compileError("SVGPathDataImpl declares no call_setPathData: SVGPathData.setPathData is not implemented");

    return try SVGPathDataImpl.call_setPathData(instance, pathData);
}

pub fn call_getPathData(instance: *runtime.Instance, settings: webidl.Opt(SVGPathDataSettings)) anyerror!runtime.JSValue {
    if (comptime !implemented.call_getPathData) @compileError("SVGPathDataImpl declares no call_getPathData: SVGPathData.getPathData is not implemented");

    return try SVGPathDataImpl.call_getPathData(instance, settings);
}

/// WebIDL sequence arguments: the slice parameters that are one sequence
/// argument, converted in their place, never a variadic (bit i = argument i).
pub const sequence_arguments = .{
    .{ "call_setPathData", 0b1 },
};

/// WebIDL interface types: the interface each interface-typed argument
/// and attribute value converts to - a TypeError unless the value implements
/// it (function, argument index - an attribute setter's value is 0 -,
/// interface; a nullable, sequence or record value by its elements').
pub const interface_arguments = .{
    .{ "call_setPathData", 0, "SVGPathSegment" },
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_setPathData = false, // SVGPathDataImpl.call_setPathData is a NotImplemented stub
    .call_getPathData = false, // SVGPathDataImpl.call_getPathData is a NotImplemented stub
};
