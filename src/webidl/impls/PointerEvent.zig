//! Implementation for PointerEvent interface
//!
//! Spec: https://w3c.github.io/pointerevents/#pointerevent-interface
//! PointerEvent inherits from MouseEvent which inherits from UIEvent which inherits from Event

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const event_construction = @import("dom").event_construction;
const PointerEvent = interfaces.PointerEvent;

pub const State = PointerEvent.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
pub const InternalState = struct {};

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    const instance = try runtime.Instance.init(allocator, StateType, vtable, ctx);
    return instance;
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    // The event's own copy of pointerType (empty unless the init dictionary
    // gave one).
    instance.getState(State).own.pointerType.deinit(instance.ctx.allocator);
    // MouseEvent's teardown (the related target it keeps), then Event's.
    interfaces.MouseEvent.deinit(instance);
}

/// Constructor implementation
/// Spec: https://w3c.github.io/pointerevents/#dom-pointerevent-pointerevent
pub fn call_constructor(instance: *runtime.Instance, @"type": runtime.DOMString, eventInitDict: webidl.Opt(dictionaries.PointerEventInit)) !void {
    const ctx = instance.ctx;
    // Its state: the UIEvent, MouseEvent and own attributes are set below
    const state = instance.getState(State);

    // Build default dictionary chain
    // PointerEventInit extends MouseEventInit extends EventModifierInit extends UIEventInit extends EventInit
    const default_event_init = dictionaries.EventInit{};
    const default_ui_init = dictionaries.UIEventInit{ .base = default_event_init };
    const default_modifier_init = dictionaries.EventModifierInit{ .base = default_ui_init };
    const default_mouse_init = dictionaries.MouseEventInit{ .base = default_modifier_init };
    const default_pointer_init = dictionaries.PointerEventInit{ .base = default_mouse_init };

    const event_init = if (eventInitDict.was_passed) eventInitDict.value else default_pointer_init;

    // Access nested base fields for inherited dictionary properties
    const mouse_init = event_init.base;
    const modifier_init = mouse_init.base;
    const ui_init = modifier_init.base;
    const base_init = ui_init.base;

    // DOM "inner event creation steps" and the constructor's step 2 - Event's
    // part: its internal state, the initialized flag, the timeStamp,
    // EventInit's members and the type - through Event's own steps
    // (dom.event_construction), never its state's type.
    try event_construction.innerEventCreationSteps(instance, @"type", event_construction.eventInitFrom(base_init));

    // UIEventInit's members, through UIEvent's own steps
    // (dom.event_construction): it keeps another realm's view as its
    // WindowProxy, which a write into its state would not.
    event_construction.initializeUIEvent(instance, event_construction.uiEventInitFrom(ui_init));

    // Initialize MouseEvent attributes (in state.base.own)
    const screenX: i32 = mouse_init.screenX orelse 0;
    const screenY: i32 = mouse_init.screenY orelse 0;
    const clientX: i32 = mouse_init.clientX orelse 0;
    const clientY: i32 = mouse_init.clientY orelse 0;

    state.base.own.screenX = screenX;
    state.base.own.screenY = screenY;
    state.base.own.clientX = clientX;
    state.base.own.clientY = clientY;
    state.base.own.ctrlKey = modifier_init.ctrlKey orelse false;
    state.base.own.shiftKey = modifier_init.shiftKey orelse false;
    state.base.own.altKey = modifier_init.altKey orelse false;
    state.base.own.metaKey = modifier_init.metaKey orelse false;
    state.base.own.button = mouse_init.button orelse 0;
    state.base.own.buttons = mouse_init.buttons orelse 0;
    // MouseEvent keeps it (dom.event_construction): an edge from this event.
    try event_construction.setMouseRelatedTarget(instance, mouse_init.relatedTarget orelse null);
    // The rest of the modifier state, for getModifierState() (UI Events
    // 3.5.3), kept by MouseEvent as its own constructor keeps it.
    try event_construction.setMouseModifierState(instance, @import("dom").modifier_state.fromInit(modifier_init));
    state.base.own.movementX = mouse_init.movementX orelse 0.0;
    state.base.own.movementY = mouse_init.movementY orelse 0.0;
    state.base.own.pageX = @floatFromInt(clientX);
    state.base.own.pageY = @floatFromInt(clientY);
    state.base.own.x = @floatFromInt(clientX);
    state.base.own.y = @floatFromInt(clientY);
    state.base.own.offsetX = @floatFromInt(clientX);
    state.base.own.offsetY = @floatFromInt(clientY);
    state.base.own.layerX = clientX;
    state.base.own.layerY = clientY;

    // Initialize PointerEvent-specific attributes (in state.own)
    state.own.pointerId = event_init.pointerId orelse 0;
    state.own.width = event_init.width orelse 1.0;
    state.own.height = event_init.height orelse 1.0;
    state.own.pressure = event_init.pressure orelse 0.0;
    state.own.tangentialPressure = event_init.tangentialPressure orelse 0.0;
    state.own.tiltX = event_init.tiltX orelse 0;
    state.own.tiltY = event_init.tiltY orelse 0;
    state.own.twist = event_init.twist orelse 0;
    state.own.altitudeAngle = event_init.altitudeAngle orelse (std.math.pi / 2.0);
    state.own.azimuthAngle = event_init.azimuthAngle orelse 0.0;
    // The dictionary's string is the binding's, freed when the constructor
    // returns: the event keeps a copy. Storing it made every read of
    // pointerType a read of freed memory.
    state.own.pointerType = if (event_init.pointerType) |pt| try pt.clone(ctx.allocator) else runtime.DOMString.initEmpty();
    state.own.isPrimary = event_init.isPrimary orelse false;
    state.own.persistentDeviceId = event_init.persistentDeviceId orelse 0;
}

/// Getter for pointerId
pub fn get_pointerId(instance: *runtime.Instance) anyerror!i32 {
    const state = instance.getState(State);
    return state.own.pointerId;
}

/// Getter for width
pub fn get_width(instance: *runtime.Instance) anyerror!f64 {
    const state = instance.getState(State);
    return state.own.width;
}

/// Getter for height
pub fn get_height(instance: *runtime.Instance) anyerror!f64 {
    const state = instance.getState(State);
    return state.own.height;
}

/// Getter for pressure
pub fn get_pressure(instance: *runtime.Instance) anyerror!f32 {
    const state = instance.getState(State);
    return state.own.pressure;
}

/// Getter for tangentialPressure
pub fn get_tangentialPressure(instance: *runtime.Instance) anyerror!f32 {
    const state = instance.getState(State);
    return state.own.tangentialPressure;
}

/// Getter for tiltX
pub fn get_tiltX(instance: *runtime.Instance) anyerror!i32 {
    const state = instance.getState(State);
    return state.own.tiltX;
}

/// Getter for tiltY
pub fn get_tiltY(instance: *runtime.Instance) anyerror!i32 {
    const state = instance.getState(State);
    return state.own.tiltY;
}

/// Getter for twist
pub fn get_twist(instance: *runtime.Instance) anyerror!i32 {
    const state = instance.getState(State);
    return state.own.twist;
}

/// Getter for altitudeAngle
pub fn get_altitudeAngle(instance: *runtime.Instance) anyerror!f64 {
    const state = instance.getState(State);
    return state.own.altitudeAngle;
}

/// Getter for azimuthAngle
pub fn get_azimuthAngle(instance: *runtime.Instance) anyerror!f64 {
    const state = instance.getState(State);
    return state.own.azimuthAngle;
}

/// Getter for pointerType
pub fn get_pointerType(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const state = instance.getState(State);
    // A view of the event's own copy: the binding frees an owned DOMString
    // it is handed, and the event keeps this one.
    return runtime.DOMString.initInterned(state.own.pointerType.asSlice());
}

/// Getter for isPrimary
pub fn get_isPrimary(instance: *runtime.Instance) anyerror!bool {
    const state = instance.getState(State);
    return state.own.isPrimary;
}

/// Getter for persistentDeviceId
pub fn get_persistentDeviceId(instance: *runtime.Instance) anyerror!i32 {
    const state = instance.getState(State);
    return state.own.persistentDeviceId;
}

/// Operation: getCoalescedEvents
///
/// No pointer event list is kept yet (an untrusted event's is empty), so this
/// returns the empty sequence<PointerEvent>.
pub fn call_getCoalescedEvents(instance: *runtime.Instance) anyerror!runtime.JSValue {
    return sequenceOfPointerEvents(instance, &.{});
}

/// Operation: getPredictedEvents
///
/// No pointer event list is kept yet (an untrusted event's is empty), so this
/// returns the empty sequence<PointerEvent>.
pub fn call_getPredictedEvents(instance: *runtime.Instance) anyerror!runtime.JSValue {
    return sequenceOfPointerEvents(instance, &.{});
}

/// `events` converted to a JS value as a sequence<PointerEvent>: a new array
/// of the current realm - the operation's, where WebIDL converts its result.
/// OWNED: the binding takes it.
fn sequenceOfPointerEvents(instance: *runtime.Instance, events: []const *runtime.Instance) !runtime.JSValue {
    const sequence = try engine.createSequenceOfPlatformObjects(engine.currentRealm() orelse instance.ctx, events);
    return sequence.take();
}
