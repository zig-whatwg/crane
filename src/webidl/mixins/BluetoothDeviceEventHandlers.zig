//! Auto-generated mixin: BluetoothDeviceEventHandlers
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BluetoothDeviceEventHandlersImpl = @import("impls").BluetoothDeviceEventHandlers;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventHandler = @import("typedefs").EventHandler;

const impl = @import("impls").BluetoothDeviceEventHandlers;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "BluetoothDeviceEventHandlers")) {
        if (comptime @hasDecl(impls.BluetoothDeviceEventHandlers, "installHooks")) impls.BluetoothDeviceEventHandlers.installHooks();
    }
}

const event_handlers = @import("dom").event_handlers;

pub fn get_onadvertisementreceived(instance: *runtime.Instance) anyerror!EventHandler {
    if (comptime !@hasDecl(BluetoothDeviceEventHandlersImpl, "get_onadvertisementreceived")) @compileError("BluetoothDeviceEventHandlersImpl.get_onadvertisementreceived was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
    return event_handlers.value(EventHandler, instance, "onadvertisementreceived");
}

pub fn set_onadvertisementreceived(instance: *runtime.Instance, value: EventHandler) anyerror!void {
    if (comptime !@hasDecl(BluetoothDeviceEventHandlersImpl, "set_onadvertisementreceived")) @compileError("BluetoothDeviceEventHandlersImpl.set_onadvertisementreceived was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
    try event_handlers.setValue(EventHandler, instance, "onadvertisementreceived", value);
}

pub fn get_ongattserverdisconnected(instance: *runtime.Instance) anyerror!EventHandler {
    if (comptime !@hasDecl(BluetoothDeviceEventHandlersImpl, "get_ongattserverdisconnected")) @compileError("BluetoothDeviceEventHandlersImpl.get_ongattserverdisconnected was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
    return event_handlers.value(EventHandler, instance, "ongattserverdisconnected");
}

pub fn set_ongattserverdisconnected(instance: *runtime.Instance, value: EventHandler) anyerror!void {
    if (comptime !@hasDecl(BluetoothDeviceEventHandlersImpl, "set_ongattserverdisconnected")) @compileError("BluetoothDeviceEventHandlersImpl.set_ongattserverdisconnected was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
    try event_handlers.setValue(EventHandler, instance, "ongattserverdisconnected", value);
}

/// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
pub const legacy_treat_non_object_as_null = .{ "set_onadvertisementreceived", "set_ongattserverdisconnected" };

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_onadvertisementreceived = true,
    .set_onadvertisementreceived = true,
    .get_ongattserverdisconnected = true,
    .set_ongattserverdisconnected = true,
};
