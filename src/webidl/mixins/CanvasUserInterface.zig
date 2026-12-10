//! Auto-generated mixin: CanvasUserInterface
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasUserInterfaceImpl = @import("impls").CanvasUserInterface;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Element = @import("interfaces").Element;
const Path2D = @import("interfaces").Path2D;

const impl = @import("impls").CanvasUserInterface;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CanvasUserInterface")) {
        if (comptime @hasDecl(impls.CanvasUserInterface, "installHooks")) impls.CanvasUserInterface.installHooks();
    }
}

pub fn call_drawFocusIfNeeded(instance: *runtime.Instance, element: *runtime.Instance) anyerror!void {
    if (comptime !implemented.call_drawFocusIfNeeded) @compileError("CanvasUserInterfaceImpl declares no call_drawFocusIfNeeded: CanvasUserInterface.drawFocusIfNeeded is not implemented");

    return try CanvasUserInterfaceImpl.call_drawFocusIfNeeded(instance, element);
}

pub fn call_drawFocusIfNeeded__1(instance: *runtime.Instance, path: *runtime.Instance, element: *runtime.Instance) anyerror!void {
    if (comptime @hasDecl(CanvasUserInterfaceImpl, "call_drawFocusIfNeeded__1")) {
        return try CanvasUserInterfaceImpl.call_drawFocusIfNeeded__1(instance, path, element);
    } else {
        return error.NotImplemented;
    }
}

/// WebIDL overload sets: every overload of each overloaded operation,
/// in IDL order, for the overload resolution algorithm
/// (webidl.overload_resolution). The binding is installed for the first
/// overload and forwards to the one the arguments select.
pub const overloads = .{
    .{ "drawFocusIfNeeded", &[_]webidl.overload_resolution.Overload{
        .{ .function = "call_drawFocusIfNeeded", .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Element")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Element.State) } else .other)} }} },
        .{ .function = "call_drawFocusIfNeeded__1", .implemented = @hasDecl(CanvasUserInterfaceImpl, "call_drawFocusIfNeeded__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Path2D")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Path2D.State) } else .other)} }, .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Element")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Element.State) } else .other)} } } },
    } },
};

/// WebIDL interface types: the interface each interface-typed argument
/// and attribute value converts to - a TypeError unless the value implements
/// it (function, argument index - an attribute setter's value is 0 -,
/// interface; a nullable, sequence or record value by its elements').
pub const interface_arguments = .{
    .{ "call_drawFocusIfNeeded", 0, "Element" },
    .{ "call_drawFocusIfNeeded__1", 0, "Path2D" },
    .{ "call_drawFocusIfNeeded__1", 1, "Element" },
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_drawFocusIfNeeded = webidl.exposure.overloadSet("CanvasUserInterface", "drawFocusIfNeeded", .{ @hasDecl(CanvasUserInterfaceImpl, "call_drawFocusIfNeeded"), @hasDecl(CanvasUserInterfaceImpl, "call_drawFocusIfNeeded__1") }),
};
