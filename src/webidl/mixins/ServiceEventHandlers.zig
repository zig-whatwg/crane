//! Auto-generated mixin: ServiceEventHandlers
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ServiceEventHandlersImpl = @import("impls").ServiceEventHandlers;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventHandler = @import("typedefs").EventHandler;

const impl = @import("impls").ServiceEventHandlers;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "ServiceEventHandlers")) {
        if (comptime @hasDecl(impls.ServiceEventHandlers, "installHooks")) impls.ServiceEventHandlers.installHooks();
    }
}

const event_handlers = @import("dom").event_handlers;

pub fn get_onserviceadded(instance: *runtime.Instance) anyerror!EventHandler {
    if (comptime !@hasDecl(ServiceEventHandlersImpl, "get_onserviceadded")) @compileError("ServiceEventHandlersImpl.get_onserviceadded was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
    return event_handlers.value(EventHandler, instance, "onserviceadded");
}

pub fn set_onserviceadded(instance: *runtime.Instance, value: EventHandler) anyerror!void {
    if (comptime !@hasDecl(ServiceEventHandlersImpl, "set_onserviceadded")) @compileError("ServiceEventHandlersImpl.set_onserviceadded was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
    try event_handlers.setValue(EventHandler, instance, "onserviceadded", value);
}

pub fn get_onservicechanged(instance: *runtime.Instance) anyerror!EventHandler {
    if (comptime !@hasDecl(ServiceEventHandlersImpl, "get_onservicechanged")) @compileError("ServiceEventHandlersImpl.get_onservicechanged was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
    return event_handlers.value(EventHandler, instance, "onservicechanged");
}

pub fn set_onservicechanged(instance: *runtime.Instance, value: EventHandler) anyerror!void {
    if (comptime !@hasDecl(ServiceEventHandlersImpl, "set_onservicechanged")) @compileError("ServiceEventHandlersImpl.set_onservicechanged was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
    try event_handlers.setValue(EventHandler, instance, "onservicechanged", value);
}

pub fn get_onserviceremoved(instance: *runtime.Instance) anyerror!EventHandler {
    if (comptime !@hasDecl(ServiceEventHandlersImpl, "get_onserviceremoved")) @compileError("ServiceEventHandlersImpl.get_onserviceremoved was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
    return event_handlers.value(EventHandler, instance, "onserviceremoved");
}

pub fn set_onserviceremoved(instance: *runtime.Instance, value: EventHandler) anyerror!void {
    if (comptime !@hasDecl(ServiceEventHandlersImpl, "set_onserviceremoved")) @compileError("ServiceEventHandlersImpl.set_onserviceremoved was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
    try event_handlers.setValue(EventHandler, instance, "onserviceremoved", value);
}

/// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
pub const legacy_treat_non_object_as_null = .{ "set_onserviceadded", "set_onservicechanged", "set_onserviceremoved" };

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_onserviceadded = true,
    .set_onserviceadded = true,
    .get_onservicechanged = true,
    .set_onservicechanged = true,
    .get_onserviceremoved = true,
    .set_onserviceremoved = true,
};
