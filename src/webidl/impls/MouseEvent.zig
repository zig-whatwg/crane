//! Implementation for MouseEvent interface
//!
//! Spec: https://w3c.github.io/uievents/#interface-mouseevent
//! MouseEvent inherits from UIEvent which inherits from Event

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const engine = @import("engine");
const MouseEvent = interfaces.MouseEvent;
const event_construction = @import("dom").event_construction;
const event_dispatch = @import("dom").event_dispatch;

pub const State = MouseEvent.State;

pub const ImplError = error{
    NotImplemented,
};

/// MouseEvent keeps little state of its own beyond the generated attributes:
/// the modifiers getModifierState() answers beyond the four attributes
/// (`extra`, made only for an event that has one), and its relatedTarget is
/// the event's (DOM 2.2 "relatedTarget"), which dispatch
/// retargets path item by path item, so the attribute reads the event's
/// dispatch state (dom.event_dispatch) and the event keeps what it holds.
/// The event keeps it alive with an edge from its wrapper - Blink:
/// MouseEvent::Trace visits related_target_; WebKit: MouseRelatedEvent's
/// RefPtr<EventTarget>. It was a bare pointer in the generated state once,
/// and a held `new MouseEvent(t, {relatedTarget})` read a freed or reissued
/// node once the target's tree was collected (lane ownerdoc,
/// crane/od-event-keeps-its-targets.html); then a copy of its own, with its
/// own edge, which dispatch never retargeted (lane events1).
pub const InternalState = struct {
    /// The modifier state EventModifierInit's modifier* members gave, beyond
    /// Control, Shift, Alt and Meta, which the generated attributes hold
    /// (dom.modifier_state, shared with KeyboardEvent).
    extra: modifier_state.Set = .{},
};

const modifier_state = @import("dom").modifier_state;

/// Record the modifier state `set` gives beyond the four attributes - the
/// rest of an EventModifierInit - for getModifierState(). Kept only when it
/// holds something. Also PointerEvent's and WheelEvent's constructors' step
/// (dom.event_construction.setMouseModifierState): they fill MouseEvent's
/// attributes themselves.
fn setModifierState(instance: *runtime.Instance, set: modifier_state.Set) error{OutOfMemory}!void {
    var extra = set;
    inline for (.{ .Control, .Shift, .Alt, .Meta }) |held_by_attribute| extra.remove(held_by_attribute);
    if (extra.count() == 0) return;
    const state = instance.stateAs(State) orelse return;
    if (state.own._internal) |internal| {
        internal.extra = extra;
        return;
    }
    const internal = try runtime.arenaOf(instance).create(InternalState);
    internal.* = .{ .extra = extra };
    state.own._internal = internal;
}

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

/// The extra modifier state goes with the event.
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.stateAs(State) orelse return;
    const internal = state.own._internal orelse return;
    state.own._internal = null;
    runtime.arenaOf(instance).destroy(InternalState, internal);
}

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md):
/// PointerEvent and WheelEvent set their relatedTarget through it.
pub fn installHooks() void {
    event_construction.installMouseEvent(.{ .set_related_target = &setRelatedTarget, .set_modifier_state = &setModifierState });
}

/// Initialize the event's relatedTarget to `target`, and keep it: the edge
/// from the event to it replaces the one to the target it had.
fn setRelatedTarget(instance: *runtime.Instance, target: ?*runtime.Instance) error{OutOfMemory}!void {
    const state = event_dispatch.of(instance) orelse return;
    state.setRelatedTarget(instance, target);
}

/// Borrowed constructor facts, also passed by DragEvent through the generated
/// chain. UIEvent/Event create their part before MouseEvent fills its own.
pub const construction_args = .{ "mouse_type", "mouse_init" };

pub fn initOwn(
    instance: *runtime.Instance,
    allocator: std.mem.Allocator,
    comptime StateType: type,
    args: anytype,
) !void {
    _ = allocator;
    _ = StateType;
    if (@hasField(@TypeOf(args), "mouse_type")) {
        const dictionary: dictionaries.MouseEventInit = if (@hasField(@TypeOf(args), "mouse_init")) args.mouse_init else .{ .base = .{ .base = .{ .base = .{} } } };
        try initialize(instance, args.mouse_type, dictionary);
    }
}

/// Constructor implementation
/// Spec: https://w3c.github.io/uievents/#dom-mouseevent-mouseevent
///
/// The MouseEvent(type, eventInitDict) constructor steps are:
/// 1. Set this's initialized flag.
/// 2. Initialize this with type, bubbles, and cancelable.
/// 3. Initialize mouse event properties from eventInitDict.
pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: webidl.Opt(dictionaries.MouseEventInit)) !*runtime.Instance {
    const dictionary: dictionaries.MouseEventInit = if (eventInitDict.was_passed) eventInitDict.value else .{ .base = .{ .base = .{ .base = .{} } } };
    return MouseEvent.initWith(ctx.allocator, ctx, .{
        .mouse_type = @"type",
        .mouse_init = dictionary,
    });
}

/// DOM event constructor steps 1–2 and inner event creation step 4: fill
/// the inherited dictionary members once for MouseEvent and its descendants.
/// WebKit's DragEvent constructor likewise delegates its MouseEventInit to
/// MouseEvent. Event's generated teardown releases the type and relatedTarget.
fn initialize(instance: *runtime.Instance, event_type: runtime.DOMString, event_init: dictionaries.MouseEventInit) !void {
    const state = instance.getState(State);

    // Access nested base fields for inherited dictionary properties
    const modifier_init = event_init.base;
    const ui_init = modifier_init.base;
    const base_init = ui_init.base;

    // DOM "inner event creation steps" and the constructor's step 2 - Event's
    // part: its internal state, the initialized flag, the timeStamp,
    // EventInit's members and the type - through Event's own steps
    // (dom.event_construction), never its state's type.
    try event_construction.innerEventCreationSteps(instance, event_type, event_construction.eventInitFrom(base_init));

    // Initialize UIEvent attributes (in state.base.own): view, detail and the
    // legacy which.
    event_construction.initializeUIEvent(instance, event_construction.uiEventInitFrom(ui_init));

    // Initialize MouseEvent attributes (in state.own). MouseEventInit's
    // coordinates are longs (pointerevents.idl, which now defines MouseEvent).
    const screenX: i32 = event_init.screenX orelse 0;
    const screenY: i32 = event_init.screenY orelse 0;
    const clientX: i32 = event_init.clientX orelse 0;
    const clientY: i32 = event_init.clientY orelse 0;

    state.own.screenX = screenX;
    state.own.screenY = screenY;
    state.own.clientX = clientX;
    state.own.clientY = clientY;
    state.own.ctrlKey = modifier_init.ctrlKey orelse false;
    state.own.shiftKey = modifier_init.shiftKey orelse false;
    state.own.altKey = modifier_init.altKey orelse false;
    state.own.metaKey = modifier_init.metaKey orelse false;
    // The other modifier states getModifierState() is queried for (UI Events
    // 3.5.3 "Event Modifier Initializers", as dom.modifier_state reads them).
    try setModifierState(instance, modifier_state.fromInit(modifier_init));
    state.own.button = event_init.button orelse 0;
    state.own.buttons = event_init.buttons orelse 0;
    try setRelatedTarget(instance, event_init.relatedTarget orelse null);

    // Initialize additional MouseEvent properties from CSSOM View Module
    state.own.movementX = event_init.movementX orelse 0.0;
    state.own.movementY = event_init.movementY orelse 0.0;

    // Computed properties (these might need layout info, default to clientX/Y)
    state.own.pageX = @floatFromInt(clientX);
    state.own.pageY = @floatFromInt(clientY);
    state.own.x = @floatFromInt(clientX);
    state.own.y = @floatFromInt(clientY);
    state.own.offsetX = @floatFromInt(clientX);
    state.own.offsetY = @floatFromInt(clientY);
    state.own.layerX = clientX;
    state.own.layerY = clientY;
}

/// Getter for screenX
pub fn get_screenX(instance: *runtime.Instance) anyerror!i32 {
    const state = instance.getState(State);
    return state.own.screenX;
}

/// Getter for screenY
pub fn get_screenY(instance: *runtime.Instance) anyerror!i32 {
    const state = instance.getState(State);
    return state.own.screenY;
}

/// Getter for clientX
pub fn get_clientX(instance: *runtime.Instance) anyerror!i32 {
    const state = instance.getState(State);
    return state.own.clientX;
}

/// Getter for clientY
pub fn get_clientY(instance: *runtime.Instance) anyerror!i32 {
    const state = instance.getState(State);
    return state.own.clientY;
}

/// Getter for layerX
pub fn get_layerX(instance: *runtime.Instance) anyerror!i32 {
    const state = instance.getState(State);
    return state.own.layerX;
}

/// Getter for layerY
pub fn get_layerY(instance: *runtime.Instance) anyerror!i32 {
    const state = instance.getState(State);
    return state.own.layerY;
}

/// Getter for ctrlKey
pub fn get_ctrlKey(instance: *runtime.Instance) anyerror!bool {
    const state = instance.getState(State);
    return state.own.ctrlKey;
}

/// Getter for shiftKey
pub fn get_shiftKey(instance: *runtime.Instance) anyerror!bool {
    const state = instance.getState(State);
    return state.own.shiftKey;
}

/// Getter for altKey
pub fn get_altKey(instance: *runtime.Instance) anyerror!bool {
    const state = instance.getState(State);
    return state.own.altKey;
}

/// Getter for metaKey
pub fn get_metaKey(instance: *runtime.Instance) anyerror!bool {
    const state = instance.getState(State);
    return state.own.metaKey;
}

/// Getter for button
pub fn get_button(instance: *runtime.Instance) anyerror!i16 {
    const state = instance.getState(State);
    return state.own.button;
}

/// Getter for buttons
pub fn get_buttons(instance: *runtime.Instance) anyerror!u16 {
    const state = instance.getState(State);
    return state.own.buttons;
}

/// Getter for relatedTarget: "return this's relatedTarget" - the event's
/// (UI Events; DOM 2.2: "Other specifications use relatedTarget to define a
/// relatedTarget attribute"), retargeted while it is dispatched.
pub fn get_relatedTarget(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const state = event_dispatch.of(instance) orelse return null;
    return state.relatedTarget();
}

/// Getter for movementX
pub fn get_movementX(instance: *runtime.Instance) anyerror!f64 {
    const state = instance.getState(State);
    return state.own.movementX;
}

/// Getter for movementY
pub fn get_movementY(instance: *runtime.Instance) anyerror!f64 {
    const state = instance.getState(State);
    return state.own.movementY;
}

/// Getter for pageX
pub fn get_pageX(instance: *runtime.Instance) anyerror!f64 {
    const state = instance.getState(State);
    return state.own.pageX;
}

/// Getter for pageY
pub fn get_pageY(instance: *runtime.Instance) anyerror!f64 {
    const state = instance.getState(State);
    return state.own.pageY;
}

/// Getter for x
pub fn get_x(instance: *runtime.Instance) anyerror!f64 {
    const state = instance.getState(State);
    return state.own.x;
}

/// Getter for y
pub fn get_y(instance: *runtime.Instance) anyerror!f64 {
    const state = instance.getState(State);
    return state.own.y;
}

/// Getter for offsetX
pub fn get_offsetX(instance: *runtime.Instance) anyerror!f64 {
    const state = instance.getState(State);
    return state.own.offsetX;
}

/// Getter for offsetY
pub fn get_offsetY(instance: *runtime.Instance) anyerror!f64 {
    const state = instance.getState(State);
    return state.own.offsetY;
}

/// Operation: initMouseEvent
/// UI Events 6.1 (legacy event initializers): "Initializes attributes of a
/// MouseEvent object. This method has the same behavior as
/// UIEvent.initUIEvent()" - nothing while the event is being dispatched -
/// and sets screenX, screenY, clientX, clientY, the four modifier keys,
/// button and relatedTarget from its arguments (each defaulting to 0, false
/// or null). Blink's MouseEvent::initMouseEvent and Gecko's do the same; the
/// coordinates derived from clientX/Y follow them as the constructor's do.
pub fn call_initMouseEvent(instance: *runtime.Instance, typeArg: runtime.DOMString, bubblesArg: webidl.Opt(bool), cancelableArg: webidl.Opt(bool), viewArg: webidl.Opt(?*runtime.Instance), detailArg: webidl.Opt(i32), screenXArg: webidl.Opt(i32), screenYArg: webidl.Opt(i32), clientXArg: webidl.Opt(i32), clientYArg: webidl.Opt(i32), ctrlKeyArg: webidl.Opt(bool), altKeyArg: webidl.Opt(bool), shiftKeyArg: webidl.Opt(bool), metaKeyArg: webidl.Opt(bool), buttonArg: webidl.Opt(i16), relatedTargetArg: webidl.Opt(?*runtime.Instance)) anyerror!void {
    if (event_construction.dispatchFlag(instance)) return;
    try interfaces.UIEvent.call_initUIEvent(instance, typeArg, bubblesArg, cancelableArg, viewArg, detailArg);
    const state = instance.getState(State);
    const client_x = clientXArg.getOrDefault(0);
    const client_y = clientYArg.getOrDefault(0);
    state.own.screenX = screenXArg.getOrDefault(0);
    state.own.screenY = screenYArg.getOrDefault(0);
    state.own.clientX = client_x;
    state.own.clientY = client_y;
    state.own.pageX = @floatFromInt(client_x);
    state.own.pageY = @floatFromInt(client_y);
    state.own.x = @floatFromInt(client_x);
    state.own.y = @floatFromInt(client_y);
    state.own.offsetX = @floatFromInt(client_x);
    state.own.offsetY = @floatFromInt(client_y);
    state.own.layerX = client_x;
    state.own.layerY = client_y;
    state.own.ctrlKey = ctrlKeyArg.getOrDefault(false);
    state.own.altKey = altKeyArg.getOrDefault(false);
    state.own.shiftKey = shiftKeyArg.getOrDefault(false);
    state.own.metaKey = metaKeyArg.getOrDefault(false);
    state.own.button = buttonArg.getOrDefault(0);
    try setRelatedTarget(instance, relatedTargetArg.getOrDefault(null));
}

/// Operation: getModifierState(keyArg) - Pointer Events 4 11.1 (which now
/// defines MouseEvent): "Returns true if it is a modifier key and the
/// modifier is activated, false otherwise", keyArg a modifier key value as
/// for KeyboardEvent's getModifierState - the one query they share
/// (dom.modifier_state, with the per-key browser majority).
pub fn call_getModifierState(instance: *runtime.Instance, keyArg: runtime.DOMString) anyerror!bool {
    // The whole modifier state: the four attributes, read as their getters
    // read them (initMouseEvent may have set them since construction), and
    // the rest from construction.
    var set: modifier_state.Set = if (getInternal(instance)) |internal| internal.extra else .{};
    if (try get_ctrlKey(instance)) set.insert(.Control);
    if (try get_shiftKey(instance)) set.insert(.Shift);
    if (try get_altKey(instance)) set.insert(.Alt);
    if (try get_metaKey(instance)) set.insert(.Meta);
    return modifier_state.query(set, keyArg.asSlice());
}
