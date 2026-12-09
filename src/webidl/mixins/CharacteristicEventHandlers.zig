//! Auto-generated mixin: CharacteristicEventHandlers
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CharacteristicEventHandlersImpl = @import("impls").CharacteristicEventHandlers;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventHandler = @import("typedefs").EventHandler;

const impl = @import("impls").CharacteristicEventHandlers;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CharacteristicEventHandlers")) {
        if (comptime @hasDecl(impls.CharacteristicEventHandlers, "installHooks")) impls.CharacteristicEventHandlers.installHooks();
    }
}

const event_handlers = @import("dom").event_handlers;

pub fn get_oncharacteristicvaluechanged(instance: *runtime.Instance) anyerror!EventHandler {
    if (comptime !@hasDecl(CharacteristicEventHandlersImpl, "get_oncharacteristicvaluechanged")) @compileError("CharacteristicEventHandlersImpl.get_oncharacteristicvaluechanged was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
    return event_handlers.value(EventHandler, instance, "oncharacteristicvaluechanged");
}

pub fn set_oncharacteristicvaluechanged(instance: *runtime.Instance, value: EventHandler) anyerror!void {
    if (comptime !@hasDecl(CharacteristicEventHandlersImpl, "set_oncharacteristicvaluechanged")) @compileError("CharacteristicEventHandlersImpl.set_oncharacteristicvaluechanged was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
    try event_handlers.setValue(EventHandler, instance, "oncharacteristicvaluechanged", value);
}

/// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
pub const legacy_treat_non_object_as_null = .{"set_oncharacteristicvaluechanged"};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_oncharacteristicvaluechanged = true,
    .set_oncharacteristicvaluechanged = true,
};
