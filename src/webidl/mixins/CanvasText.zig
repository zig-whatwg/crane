//! Auto-generated mixin: CanvasText
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasTextImpl = @import("impls").CanvasText;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const TextMetrics = @import("interfaces").TextMetrics;
const DOMString = @import("typedefs").DOMString;

const impl = @import("impls").CanvasText;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CanvasText")) {
        if (comptime @hasDecl(impls.CanvasText, "installHooks")) impls.CanvasText.installHooks();
    }
}

pub fn call_measureText(instance: *runtime.Instance, text: runtime.DOMString) anyerror!*runtime.Instance {
    if (comptime !implemented.call_measureText) @compileError("CanvasTextImpl declares no call_measureText: CanvasText.measureText is not implemented");

    return try CanvasTextImpl.call_measureText(instance, text);
}

pub fn call_strokeText(instance: *runtime.Instance, text: runtime.DOMString, x: f64, y: f64, maxWidth: webidl.Opt(f64)) anyerror!void {
    if (comptime !implemented.call_strokeText) @compileError("CanvasTextImpl declares no call_strokeText: CanvasText.strokeText is not implemented");

    return try CanvasTextImpl.call_strokeText(instance, text, x, y, maxWidth);
}

pub fn call_fillText(instance: *runtime.Instance, text: runtime.DOMString, x: f64, y: f64, maxWidth: webidl.Opt(f64)) anyerror!void {
    if (comptime !implemented.call_fillText) @compileError("CanvasTextImpl declares no call_fillText: CanvasText.fillText is not implemented");

    return try CanvasTextImpl.call_fillText(instance, text, x, y, maxWidth);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_measureText = false, // CanvasTextImpl.call_measureText is a NotImplemented stub
    .call_strokeText = false, // CanvasTextImpl.call_strokeText is a NotImplemented stub
    .call_fillText = false, // CanvasTextImpl.call_fillText is a NotImplemented stub
};
