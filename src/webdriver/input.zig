//! W3C WebDriver 15, "Actions": the input state of a top-level browsing
//! context (15.3), "extract an action sequence" from a request's JSON
//! (15.5), and dispatching a tick's actions (15.6) - the events themselves,
//! and every default action they have, are the engine's
//! (src/html/user_input.zig, focus.zig): the remote end decides which input
//! an action is, the user agent what that input does.
//!
//! Moved from the WPT runner's test driver (tests/wpt_runner/test_driver.zig,
//! lanes testdriver, loaf2, quick2), which played the remote end for the
//! page, into Crane's shipped remote end (lane vendor1, GH #283).
//!
//! Pointer input sources (15.2.3): every mouse source moves the one mouse;
//! each pen or touch source is a pointer of its own, its pointerId from "get
//! a pointer id". A tick's touch actions are one touch frame
//! (user_input.touchFrame), as a platform reports all of a touch screen's
//! contacts in one event.
//!
//! Crane has no layout. By the user's 2026-10-27 ruling, a viewport
//! pointerMove targets the document root at every coordinate; an element
//! origin targets the element (or an image map's area: user_input.hitTest);
//! a pointer-origin move needs zero offsets (anything else is "unsupported
//! operation"). A real host hit-tests through its layout backend.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const html = @import("html");
const keys = @import("keys.zig");
const protocol = @import("protocol.zig");

const Instance = runtime.Instance;
const user_input = html.user_input;
pub const Weak = user_input.Weak;
const ErrorCode = protocol.ErrorCode;

pub const Failure = @import("remote_end.zig").Failure;

/// What "get a WebElement origin" gives: the element, or why there is none.
pub const Resolved = union(enum) { element: *Instance, failure: Failure };

pub fn invalid(message: []const u8) Failure {
    return .{ .code = .invalid_argument, .message = message };
}

pub const out_of_memory: Failure = .{ .code = .unknown_error, .message = "out of memory" };

/// A key input source (15.2.2).
pub const KeySource = struct {
    id: []u8,
    pressed: std.ArrayListUnmanaged([]u8) = .empty,
    alt: bool = false,
    shift: bool = false,
    ctrl: bool = false,
    meta: bool = false,

    fn deinit(self: *KeySource, allocator: std.mem.Allocator) void {
        for (self.pressed.items) |key| allocator.free(key);
        self.pressed.deinit(allocator);
        allocator.free(self.id);
    }

    fn isPressed(self: *const KeySource, key: []const u8) ?usize {
        for (self.pressed.items, 0..) |pressed, i| if (std.mem.eql(u8, pressed, key)) return i;
        return null;
    }
};

/// A pen or touch pointer input source (15.2.3): its id, and the pointer it
/// drives - its subtype (pointer_type), its pointerId and the device's state.
pub const PointerSource = struct {
    id: []u8,
    pointer: user_input.Pointer,

    fn destroy(self: *PointerSource, allocator: std.mem.Allocator) void {
        user_input.pointerGone(&self.pointer);
        allocator.free(self.id);
        allocator.destroy(self);
    }
};

/// The mouse of one top-level browsing context: the device, whose element
/// under it is the browser's own and outlives every input state (Release
/// Actions resets the sources, not where the mouse is: Blink keeps it in
/// EventHandler's last node under the mouse, third_party/blink/renderer/
/// core/input/event_handler.cc; Gecko in EventStateManager's
/// mLastMouseOverElement, dom/events/EventStateManager.cpp). Its remote end
/// owns it, and gives it up when the session ends (`gone`).
pub const Mouse = struct {
    top: u64,
    pointer: user_input.Pointer = .{},

    pub fn gone(self: *Mouse) void {
        user_input.pointerGone(&self.pointer);
    }
};

/// An input state (15.3) of one top-level browsing context.
pub const InputState = struct {
    allocator: std.mem.Allocator,
    /// The top-level browsing context it is the input state of.
    top: u64,
    /// Every mouse source moves the one mouse (a page has one): the
    /// context's, BORROWED from the remote end.
    mouse: *user_input.Pointer,
    /// Whether a move of this input state's mouse sources has placed the
    /// mouse. A pointer input source starts at the viewport's (0, 0)
    /// (15.2.3), wherever the device was left: until a move places it, a
    /// press is at that origin.
    mouse_placed: bool = false,
    pointer_sources: std.ArrayListUnmanaged(*PointerSource) = .empty,
    keyboard: user_input.Keyboard = .{},
    key_sources: std.ArrayListUnmanaged(KeySource) = .empty,
    /// The input cancel list: an undo action for each keyDown and
    /// pointerDown dispatched (15.6 "dispatch tick actions" steps 9-10),
    /// which Release Actions dispatches in reverse order.
    cancel_list: std.ArrayListUnmanaged(Action) = .empty,

    pub fn create(allocator: std.mem.Allocator, top: u64, mouse: *user_input.Pointer) error{OutOfMemory}!*InputState {
        const self = try allocator.create(InputState);
        self.* = .{ .allocator = allocator, .top = top, .mouse = mouse };
        return self;
    }

    /// "Reset the input state": every source goes, and with a pen or touch
    /// source its device. The mouse stays over what it was over; only where
    /// WebDriver last put it, for the drag threshold, is forgotten.
    pub fn destroy(self: *InputState) void {
        for (self.cancel_list.items) |*action| action.deinit(self.allocator);
        self.cancel_list.deinit(self.allocator);
        for (self.key_sources.items) |*source| source.deinit(self.allocator);
        self.key_sources.deinit(self.allocator);
        for (self.pointer_sources.items) |source| source.destroy(self.allocator);
        self.pointer_sources.deinit(self.allocator);
        self.mouse.position = null;
        self.allocator.destroy(self);
    }

    /// The pen or touch source `id`, made with "get a pointer id" (the
    /// smallest id >= 2 no source has; 0 and 1 are the mouse's) when new.
    /// Null: out of memory.
    pub fn pointerSource(self: *InputState, id: []const u8, kind: user_input.PointerType) ?*PointerSource {
        for (self.pointer_sources.items) |source| if (std.mem.eql(u8, source.id, id)) return source;
        var pointer_id: i32 = 2;
        while (true) : (pointer_id += 1) {
            const taken = for (self.pointer_sources.items) |source| {
                if (source.pointer.pointer_id == pointer_id) break true;
            } else false;
            if (!taken) break;
        }
        const source = self.allocator.create(PointerSource) catch return null;
        source.* = .{
            .id = self.allocator.dupe(u8, id) catch {
                self.allocator.destroy(source);
                return null;
            },
            .pointer = .{ .pointer_id = pointer_id, .pointer_type = kind },
        };
        self.pointer_sources.append(self.allocator, source) catch {
            source.destroy(self.allocator);
            return null;
        };
        return source;
    }

    pub fn existingPointerSource(self: *InputState, id: []const u8) ?*PointerSource {
        for (self.pointer_sources.items) |source| if (std.mem.eql(u8, source.id, id)) return source;
        return null;
    }

    fn keySource(self: *InputState, id: []const u8) ?*KeySource {
        for (self.key_sources.items) |*source| if (std.mem.eql(u8, source.id, id)) return source;
        const copy = self.allocator.dupe(u8, id) catch return null;
        self.key_sources.append(self.allocator, .{ .id = copy }) catch {
            self.allocator.free(copy);
            return null;
        };
        return &self.key_sources.items[self.key_sources.items.len - 1];
    }

    /// "Remove an input source": a command's own source (Element Send
    /// Keys'), with the undo actions it left.
    pub fn removeSource(self: *InputState, id: []const u8) void {
        var i: usize = 0;
        while (i < self.cancel_list.items.len) {
            if (std.mem.eql(u8, self.cancel_list.items[i].source_id, id)) {
                var removed = self.cancel_list.orderedRemove(i);
                removed.deinit(self.allocator);
            } else i += 1;
        }
        for (self.key_sources.items, 0..) |*source, k| {
            if (!std.mem.eql(u8, source.id, id)) continue;
            source.deinit(self.allocator);
            _ = self.key_sources.orderedRemove(k);
            return;
        }
    }

    /// "Get the global key state": every key source's modifiers.
    pub fn globalModifiers(self: *const InputState) user_input.Modifiers {
        var modifiers: user_input.Modifiers = .{};
        for (self.key_sources.items) |source| {
            modifiers.alt = modifiers.alt or source.alt;
            modifiers.shift = modifiers.shift or source.shift;
            modifiers.ctrl = modifiers.ctrl or source.ctrl;
            modifiers.meta = modifiers.meta or source.meta;
        }
        return modifiers;
    }

    /// Steps 9-10 of "dispatch tick actions": a keyDown's keyUp, a
    /// pointerDown's pointerUp, to the input cancel list.
    fn appendUndo(self: *InputState, action: *const Action) void {
        const subtype: Subtype = switch (action.subtype) {
            .key_down => .key_up,
            .pointer_down => .pointer_up,
            else => return,
        };
        var copy = action.clone(self.allocator) catch return;
        copy.subtype = subtype;
        self.cancel_list.append(self.allocator, copy) catch copy.deinit(self.allocator);
    }
};

// ============================================================================
// Actions (15.5 "Processing actions")
// ============================================================================

pub const SourceType = enum { none, key, pointer };
pub const Subtype = enum { pause, key_down, key_up, pointer_down, pointer_up, pointer_move, pointer_cancel };

/// A pointer action's properties (15.5 "process a pointer up or pointer down
/// action" steps 4-30, "process a pointer move action"): null where the
/// action has none.
pub const PointerProperties = struct {
    width: ?f64 = null,
    height: ?f64 = null,
    pressure: ?f64 = null,
    tangential_pressure: ?f64 = null,
    tilt_x: ?i32 = null,
    tilt_y: ?i32 = null,
    twist: ?i32 = null,
    altitude_angle: ?f64 = null,
    azimuth_angle: ?f64 = null,
};

pub const Origin = union(enum) {
    viewport,
    pointer,
    /// A web element reference (its id, OWNED), resolved when the action
    /// is dispatched ("get a WebElement origin").
    reference: []u8,
    /// An element itself (Element Click's), weakly.
    element: Weak,
};

pub const Action = struct {
    source_type: SourceType,
    /// The input source's id. OWNED.
    source_id: []u8,
    subtype: Subtype,
    /// A key action's raw key, one code point, UTF-8. OWNED.
    value: []u8 = &.{},
    button: u3 = 0,
    origin: Origin = .viewport,
    x: f64 = 0,
    y: f64 = 0,
    duration: ?f64 = null,
    /// A pointer action's source's subtype ("pointerType").
    pointer_type: user_input.PointerType = .mouse,
    properties: PointerProperties = .{},

    pub fn deinit(self: *Action, allocator: std.mem.Allocator) void {
        allocator.free(self.source_id);
        allocator.free(self.value);
        if (self.origin == .reference) allocator.free(self.origin.reference);
    }

    fn clone(self: *const Action, allocator: std.mem.Allocator) error{OutOfMemory}!Action {
        var copy = self.*;
        copy.source_id = try allocator.dupe(u8, self.source_id);
        errdefer allocator.free(copy.source_id);
        copy.value = try allocator.dupe(u8, self.value);
        errdefer allocator.free(copy.value);
        if (self.origin == .reference) copy.origin = .{ .reference = try allocator.dupe(u8, self.origin.reference) };
        return copy;
    }
};

pub const Tick = struct {
    actions: std.ArrayListUnmanaged(Action) = .empty,

    pub fn deinit(self: *Tick, allocator: std.mem.Allocator) void {
        for (self.actions.items) |*action| action.deinit(allocator);
        self.actions.deinit(allocator);
    }

    /// "Compute the tick duration".
    pub fn duration(self: *const Tick) f64 {
        var max: f64 = 0;
        for (self.actions.items) |action| {
            const counts = action.subtype == .pause or action.subtype == .pointer_move;
            if (counts) {
                if (action.duration) |d| max = @max(max, d);
            }
        }
        return max;
    }
};

pub fn freeTicks(allocator: std.mem.Allocator, ticks: *std.ArrayListUnmanaged(Tick)) void {
    for (ticks.items) |*tick| tick.deinit(allocator);
    ticks.deinit(allocator);
}

/// "Extract an action sequence" (15.5) from Perform Actions' parameters,
/// into `ticks`: the actions by tick. Sources it names are made in `state`
/// ("get or create an input source").
pub fn extractActionSequence(state: *InputState, allocator: std.mem.Allocator, parameters: std.json.Value, ticks: *std.ArrayListUnmanaged(Tick)) ?Failure {
    const object = switch (parameters) {
        .object => |o| o,
        else => return invalid("the parameters are not an object"),
    };
    // Steps 1-2: "actions" is a list.
    const sources = switch (object.get("actions") orelse return invalid("actions is missing")) {
        .array => |a| a.items,
        else => return invalid("actions is not a list"),
    };
    for (sources) |source_value| {
        // "Process an input source action sequence".
        const source = switch (source_value) {
            .object => |o| o,
            else => return invalid("an input source action sequence is not an object"),
        };
        const source_type_name = stringOf(source.get("type")) orelse return invalid("an input source has no type");
        const source_type: SourceType = if (std.mem.eql(u8, source_type_name, "none"))
            .none
        else if (std.mem.eql(u8, source_type_name, "key"))
            .key
        else if (std.mem.eql(u8, source_type_name, "pointer"))
            .pointer
        else if (std.mem.eql(u8, source_type_name, "wheel"))
            .none // a wheel source's pauses are pauses; a scroll is refused below
        else
            return invalid("unknown input source type");
        const is_wheel = std.mem.eql(u8, source_type_name, "wheel");
        const id = stringOf(source.get("id")) orelse return invalid("an input source has no id");
        var pointer_type: user_input.PointerType = .mouse;
        if (source_type == .pointer) {
            // "Process pointer parameters": pointerType is mouse (the
            // default), pen or touch.
            if (source.get("parameters")) |parameters_value| switch (parameters_value) {
                .object => |p| if (p.get("pointerType")) |name_value| {
                    const name = stringOf(name_value) orelse return invalid("pointerType is not a string");
                    pointer_type = std.meta.stringToEnum(user_input.PointerType, name) orelse return invalid("pointerType is not mouse, pen or touch");
                },
                .null => {},
                else => return invalid("parameters is not an object"),
            };
            // "Get or create an input source": a source with the same id
            // keeps its subtype.
            if (pointer_type == .mouse) {
                if (state.existingPointerSource(id) != null) return invalid("an input source changed its pointerType");
            } else {
                const pointer_source = state.pointerSource(id, pointer_type) orelse return out_of_memory;
                if (pointer_source.pointer.pointer_type != pointer_type) return invalid("an input source changed its pointerType");
            }
        }
        const items = switch (source.get("actions") orelse return invalid("an input source has no actions")) {
            .array => |a| a.items,
            else => return invalid("an input source's actions is not a list"),
        };
        for (items, 0..) |item, index| {
            while (ticks.items.len <= index) {
                const tick = ticks.addOne(allocator) catch return out_of_memory;
                tick.* = .{};
            }
            var action = parseAction(item, source_type, is_wheel, id, allocator) catch |err| switch (err) {
                error.Invalid => return invalid("an action is not well formed"),
                error.Unsupported => return .{ .code = .unsupported_operation, .message = "wheel actions are not supported" },
                error.OutOfMemory => return out_of_memory,
            };
            action.pointer_type = pointer_type;
            ticks.items[index].actions.append(allocator, action) catch {
                action.deinit(allocator);
                return out_of_memory;
            };
        }
    }
    return null;
}

fn stringOf(value: ?std.json.Value) ?[]const u8 {
    return switch (value orelse return null) {
        .string => |s| s,
        else => null,
    };
}

fn numberOf(value: ?std.json.Value) error{Invalid}!?f64 {
    return switch (value orelse return null) {
        .integer => |i| @floatFromInt(i),
        .float => |f| f,
        .number_string => |s| std.fmt.parseFloat(f64, s) catch return error.Invalid,
        .null => null,
        else => error.Invalid,
    };
}

const element_identifier = "element-6066-11e4-a52e-4f735466cecf";

fn parseAction(value: std.json.Value, source_type: SourceType, is_wheel: bool, id: []const u8, allocator: std.mem.Allocator) error{ Invalid, Unsupported, OutOfMemory }!Action {
    const object = switch (value) {
        .object => |o| o,
        else => return error.Invalid,
    };
    const subtype_name = stringOf(object.get("type")) orelse return error.Invalid;
    const Name = struct { []const u8, Subtype };
    const names = [_]Name{
        .{ "pause", .pause },                  .{ "keyDown", .key_down },     .{ "keyUp", .key_up },
        .{ "pointerDown", .pointer_down },     .{ "pointerUp", .pointer_up }, .{ "pointerMove", .pointer_move },
        .{ "pointerCancel", .pointer_cancel },
    };
    const subtype: Subtype = for (names) |n| {
        if (std.mem.eql(u8, subtype_name, n[0])) break n[1];
    } else {
        if (std.mem.eql(u8, subtype_name, "scroll")) return error.Unsupported;
        return error.Invalid;
    };
    // Each subtype belongs to its source type.
    const allowed = switch (subtype) {
        .pause => true,
        .key_down, .key_up => source_type == .key,
        .pointer_down, .pointer_up, .pointer_move, .pointer_cancel => source_type == .pointer and !is_wheel,
    };
    if (!allowed) return error.Invalid;
    var action: Action = .{
        .source_type = source_type,
        .source_id = try allocator.dupe(u8, id),
        .subtype = subtype,
    };
    errdefer action.deinit(allocator);
    switch (subtype) {
        .pause => action.duration = try numberOf(object.get("duration")),
        .key_down, .key_up => {
            const key = stringOf(object.get("value")) orelse return error.Invalid;
            if (firstCodePoint(key) == null) return error.Invalid;
            action.value = try allocator.dupe(u8, key);
        },
        .pointer_cancel => {},
        .pointer_down, .pointer_up => {
            const button = (try numberOf(object.get("button"))) orelse 0;
            if (button < 0 or button > 4 or @floor(button) != button) return error.Invalid;
            action.button = @intFromFloat(button);
            action.properties = try pointerProperties(object);
        },
        .pointer_move => {
            action.properties = try pointerProperties(object);
            action.x = (try numberOf(object.get("x"))) orelse 0;
            action.y = (try numberOf(object.get("y"))) orelse 0;
            action.duration = try numberOf(object.get("duration"));
            // An absent origin is "viewport" ("process a pointer move
            // action" step 6); else "viewport", "pointer" or a web element
            // reference object.
            if (object.get("origin")) |origin| switch (origin) {
                .null => action.origin = .viewport,
                .string => |name| {
                    if (std.mem.eql(u8, name, "viewport")) {
                        action.origin = .viewport;
                    } else if (std.mem.eql(u8, name, "pointer")) {
                        action.origin = .pointer;
                    } else return error.Invalid;
                },
                .object => |o| {
                    const reference = stringOf(o.get(element_identifier)) orelse return error.Invalid;
                    action.origin = .{ .reference = try allocator.dupe(u8, reference) };
                },
                else => return error.Invalid,
            };
        },
    }
    return action;
}

/// 15.5 "process a pointer up or pointer down action" steps 4-30 (and
/// "process a pointer move action"'s): each property absent, or a number in
/// its range - an integer for the tilts and twist.
fn pointerProperties(object: std.json.ObjectMap) error{Invalid}!PointerProperties {
    const Range = struct { min: f64, max: f64, integer: bool = false };
    const Get = struct {
        fn number(o: std.json.ObjectMap, name: []const u8, range: Range) error{Invalid}!?f64 {
            const n = (try numberOf(o.get(name))) orelse return null;
            if (!(n >= range.min and n <= range.max)) return error.Invalid;
            if (range.integer and @floor(n) != n) return error.Invalid;
            return n;
        }
    };
    const pi = std.math.pi;
    const inf = std.math.inf(f64);
    const tilt_x = try Get.number(object, "tiltX", .{ .min = -90, .max = 90, .integer = true });
    const tilt_y = try Get.number(object, "tiltY", .{ .min = -90, .max = 90, .integer = true });
    const twist = try Get.number(object, "twist", .{ .min = 0, .max = 359, .integer = true });
    return .{
        .width = try Get.number(object, "width", .{ .min = 0, .max = inf }),
        .height = try Get.number(object, "height", .{ .min = 0, .max = inf }),
        .pressure = try Get.number(object, "pressure", .{ .min = 0, .max = 1 }),
        .tangential_pressure = try Get.number(object, "tangentialPressure", .{ .min = -1, .max = 1 }),
        .tilt_x = if (tilt_x) |t| @intFromFloat(t) else null,
        .tilt_y = if (tilt_y) |t| @intFromFloat(t) else null,
        .twist = if (twist) |t| @intFromFloat(t) else null,
        .altitude_angle = try Get.number(object, "altitudeAngle", .{ .min = 0, .max = pi / 2.0 }),
        .azimuth_angle = try Get.number(object, "azimuthAngle", .{ .min = 0, .max = 2 * pi }),
    };
}

pub fn firstCodePoint(text: []const u8) ?u21 {
    if (text.len == 0) return null;
    var view = std.unicode.Utf8View.init(text) catch return null;
    var it = view.iterator();
    const cp = it.nextCodepoint() orelse return null;
    if (it.nextCodepoint() != null) return null;
    return cp;
}

// ============================================================================
// Dispatching a tick (15.6)
// ============================================================================

/// What a tick's dispatch reads: the input state, where key events go and
/// where a viewport move lands, and how an element origin is found.
pub const DispatchContext = struct {
    state: *InputState,
    /// The document whose top-level traversable key events are routed in,
    /// and whose root a viewport move targets.
    document: ?*Instance,
    /// "Get a WebElement origin" for a reference: the known element, or a
    /// failure (no such element, stale element reference).
    resolver: *const fn (context: *anyopaque, reference: []const u8) Resolved,
    resolver_context: *anyopaque,
    /// Whether the dispatched keyDowns and pointerDowns join the input
    /// cancel list (Release Actions' own undo actions do not).
    record_undo: bool = true,
};

/// "Dispatch tick actions" for one tick.
pub fn dispatchTick(ctx: DispatchContext, tick: *Tick) ?Failure {
    var touched = false;
    for (tick.actions.items) |*action| {
        if (action.source_type == .pointer and action.pointer_type == .touch) {
            if (touchAction(ctx, action)) |failure| return failure;
            touched = true;
        } else if (dispatchAction(ctx, action)) |failure| return failure;
        // Steps 9-10: the undo action, for Release Actions.
        if (ctx.record_undo) ctx.state.appendUndo(action);
    }
    // The tick's touch actions happen at one moment: one touch frame, every
    // touch source's contact in it, as a touch screen reports them.
    if (touched) deliverTouchFrame(ctx.state);
    return null;
}

/// The pointer a pointer action of a mouse or pen source drives.
fn actionPointer(state: *InputState, action: *const Action) ?*user_input.Pointer {
    if (action.pointer_type == .mouse) return state.mouse;
    const source = state.existingPointerSource(action.source_id) orelse return null;
    return &source.pointer;
}

/// The element a pointerMove action's origin and offset put the pointer
/// over, or null to stay where it is (a pointer origin with no offset).
fn moveTarget(ctx: DispatchContext, action: *const Action) union(enum) { target: struct { hit: *Instance, origin: *Instance }, stay, failure: Failure } {
    switch (action.origin) {
        .reference => |reference| {
            const element = switch (ctx.resolver(ctx.resolver_context, reference)) {
                .element => |e| e,
                .failure => |f| return .{ .failure = f },
            };
            // The element at the origin's in-view centre plus the offset:
            // the origin itself, or an image map's area.
            return .{ .target = .{ .hit = user_input.hitTest(element, action.x, action.y), .origin = element } };
        },
        .element => |weak| {
            const element = knownElement(weak) orelse return .{ .failure = staleElement() };
            return .{ .target = .{ .hit = user_input.hitTest(element, action.x, action.y), .origin = element } };
        },
        .pointer => {
            if (action.x != 0 or action.y != 0) return .{ .failure = unsupportedMove() };
            return .stay;
        },
        .viewport => {
            // The user's ruling, 2026-10-27: without layout, a viewport
            // point hits the document element.
            const document = ctx.document orelse return .{ .failure = noSuchWindow() };
            const root = (interfaces.Document.get_documentElement(document) catch return .{ .failure = out_of_memory }) orelse
                return .{ .failure = .{ .code = .no_such_element, .message = "the document has no root element" } };
            return .{ .target = .{ .hit = root, .origin = root } };
        },
    }
}

fn dispatchAction(ctx: DispatchContext, action: *Action) ?Failure {
    const state = ctx.state;
    switch (action.subtype) {
        .pause => return null,
        .pointer_move => {
            const pointer = actionPointer(state, action) orelse return out_of_memory;
            if (action.pointer_type != .mouse) applyProperties(pointer, action.properties);
            switch (moveTarget(ctx, action)) {
                .target => |t| {
                    // Where the move put the pointer, for what compares
                    // positions (the drag threshold): an offset from the
                    // origin's centre (the root element for the viewport).
                    pointer.position = .{ .origin = Weak.of(t.origin), .x = action.x, .y = action.y };
                    if (action.pointer_type == .mouse) state.mouse_placed = true;
                    user_input.pointerMove(pointer, t.hit, state.globalModifiers());
                },
                // The source stays where it is: for a mouse no move of
                // this input state has placed, the viewport's origin.
                .stay => if (action.pointer_type == .mouse and !state.mouse_placed) {
                    if (placeAtViewportOrigin(ctx, pointer)) |failure| return failure;
                },
                .failure => |failure| return failure,
            }
            return null;
        },
        .pointer_down => {
            const pointer = actionPointer(state, action) orelse return out_of_memory;
            // A source no move has placed is at the viewport's origin: a
            // pointer input source's x and y start at 0 (15.2.3), and every
            // action sequence after a local end's first follows a Release
            // Actions, which resets the sources (wptrunner's
            // ActionSequenceAction). Without layout that point hits the root
            // element (the user's 2026-10-27 ruling), and the press lands
            // there as a browser's does once its hit test has set the
            // element under the pointer.
            // The mouse a previous input state left over an element is no
            // placed source either: its press moves it to the origin first,
            // with the boundary events a browser's hit test there fires.
            const unplaced = if (action.pointer_type == .mouse) !state.mouse_placed else pointer.currentTarget() == null;
            if (unplaced) if (placeAtViewportOrigin(ctx, pointer)) |failure| return failure;
            if (action.pointer_type != .mouse) applyProperties(pointer, action.properties);
            user_input.pointerDown(pointer, action.button, state.globalModifiers());
            return null;
        },
        .pointer_up => {
            const pointer = actionPointer(state, action) orelse return out_of_memory;
            user_input.pointerUp(pointer, action.button, state.globalModifiers());
            return null;
        },
        // A mouse or a hovering pen has no contact to cancel: the
        // pointerCancel of a source that is not touch changes nothing here
        // (WebDriver leaves "cancelling any action of the pointer" to the
        // implementation).
        .pointer_cancel => return null,
        .key_down, .key_up => return dispatchKeyAction(ctx, action),
    }
}

/// Move `pointer` to the viewport's (0, 0), where a source starts: the root
/// element without layout (the user's ruling, 2026-10-27).
fn placeAtViewportOrigin(ctx: DispatchContext, pointer: *user_input.Pointer) ?Failure {
    const root = viewportRoot(ctx) orelse return noSuchWindow();
    pointer.position = .{ .origin = Weak.of(root), .x = 0, .y = 0 };
    if (pointer.pointer_type == .mouse) ctx.state.mouse_placed = true;
    user_input.pointerMove(pointer, root, ctx.state.globalModifiers());
    if (pointer.currentTarget() == null) return unsupportedMove();
    return null;
}

/// A touch source's action in this tick: its contact's change in the tick's
/// touch frame (`deliverTouchFrame`), and the element under it.
fn touchAction(ctx: DispatchContext, action: *Action) ?Failure {
    const source = ctx.state.existingPointerSource(action.source_id) orelse return out_of_memory;
    const pointer = &source.pointer;
    switch (action.subtype) {
        .pause, .key_down, .key_up => {},
        .pointer_move => {
            applyProperties(pointer, action.properties);
            switch (moveTarget(ctx, action)) {
                .target => |t| pointer.touch_hit = Weak.of(t.hit),
                .stay => {},
                .failure => |failure| return failure,
            }
            // A touch out of contact has no hover: moving it only says where
            // it will touch.
            if (pointer.in_contact) pointer.touch_change = .moved;
        },
        .pointer_down => {
            // "If the source's pressed property contains button": a touch
            // already in contact.
            if (pointer.in_contact) return null;
            // A touch no move has placed is at the viewport's origin, the
            // root element without layout (as a mouse's press, above).
            if ((if (pointer.touch_hit) |weak| weak.get() else null) == null) {
                const root = viewportRoot(ctx) orelse return noSuchWindow();
                pointer.touch_hit = Weak.of(root);
            }
            applyProperties(pointer, action.properties);
            pointer.touch_change = .pressed;
        },
        .pointer_up => {
            if (!pointer.in_contact) return null;
            pointer.touch_change = .released;
        },
        .pointer_cancel => {
            if (!pointer.in_contact) return null;
            pointer.touch_change = .cancelled;
        },
    }
    return null;
}

/// The touch sources one touch frame carries (a touch screen's contacts).
const touch_points = 16;

/// Deliver the tick's touch frame: every touch source's contact.
fn deliverTouchFrame(state: *InputState) void {
    var points: [touch_points]*user_input.Pointer = undefined;
    var count: usize = 0;
    for (state.pointer_sources.items) |source| {
        if (source.pointer.pointer_type != .touch or count == points.len) continue;
        points[count] = &source.pointer;
        count += 1;
    }
    user_input.touchFrame(points[0..count], state.globalModifiers());
}

/// "Dispatch a keyDown action" / "dispatch a keyUp action".
fn dispatchKeyAction(ctx: DispatchContext, action: *Action) ?Failure {
    const state = ctx.state;
    const allocator = state.allocator;
    const source = state.keySource(action.source_id) orelse return out_of_memory;
    const raw = firstCodePoint(action.value) orelse return invalid("a key value is one code point");
    // Steps 1-2: the normalized key.
    const key = keys.normalizedKey(raw, action.value);
    const down = action.subtype == .key_down;
    // Keyup step 3: "If the source's pressed item does not contain key,
    // return."
    const pressed_index = source.isPressed(key);
    if (!down and pressed_index == null) return null;
    // Keydown step 3: repeat.
    const repeat = down and pressed_index != null;
    // Steps 4-6: code, location, keyCode.
    const code = keys.code(raw);
    const location = keys.location(raw);
    const key_code = keys.keyCode(key, code);
    // Steps 7-10: the modifiers.
    if (std.mem.eql(u8, key, "Alt")) source.alt = down;
    if (std.mem.eql(u8, key, "Shift")) source.shift = down;
    if (std.mem.eql(u8, key, "Control")) source.ctrl = down;
    if (std.mem.eql(u8, key, "Meta")) source.meta = down;
    // Step 11: pressed.
    if (down) {
        if (pressed_index == null) {
            const copy = allocator.dupe(u8, key) catch return out_of_memory;
            source.pressed.append(allocator, copy) catch {
                allocator.free(copy);
                return out_of_memory;
            };
        }
    } else if (pressed_index) |i| {
        allocator.free(source.pressed.orderedRemove(i));
    }
    // Step 12: the events, where key events are routed.
    const document = ctx.document orelse return .{ .code = .no_such_window, .message = "the document to type into is gone" };
    const is_character = std.unicode.utf8CountCodepoints(key) catch 0;
    const input_key: user_input.Key = .{
        .key = key,
        .code = code orelse "",
        .location = location,
        .key_code = key_code,
        .text = if (is_character == 1) key else null,
        .repeat = repeat,
    };
    if (down) {
        user_input.keyDown(&state.keyboard, document, input_key, state.globalModifiers());
    } else {
        user_input.keyUp(&state.keyboard, document, input_key, state.globalModifiers());
    }
    return null;
}

/// A pen's or touch's pointer properties from the action that moves or
/// presses it (15.6 "dispatch a pointerDown action" steps 7-15, "dispatch a
/// pointerMove action"): each the action's, or "the default value specified
/// for hardware that doesn't support that property".
fn applyProperties(pointer: *user_input.Pointer, properties: PointerProperties) void {
    pointer.width = properties.width orelse 1;
    pointer.height = properties.height orelse 1;
    pointer.pressure = if (properties.pressure) |p| @floatCast(p) else null;
    pointer.tangential_pressure = if (properties.tangential_pressure) |p| @floatCast(p) else 0;
    pointer.tilt_x = properties.tilt_x;
    pointer.tilt_y = properties.tilt_y;
    pointer.twist = properties.twist orelse 0;
    pointer.altitude_angle = properties.altitude_angle;
    pointer.azimuth_angle = properties.azimuth_angle;
}

/// The element a viewport point hits without layout: the document element
/// of the document key events go to (the user's 2026-10-27 ruling).
fn viewportRoot(ctx: DispatchContext) ?*Instance {
    const document = ctx.document orelse return null;
    return (interfaces.Document.get_documentElement(document) catch null) orelse null;
}

pub fn staleElement() Failure {
    return .{ .code = .stale_element_reference, .message = "the element is not connected to its document" };
}

pub fn unsupportedMove() Failure {
    return .{ .code = .unsupported_operation, .message = "Crane has no layout: relative pointer offsets and actions without a target are unsupported" };
}

pub fn noSuchWindow() Failure {
    return .{ .code = .no_such_window, .message = "the window is gone" };
}

/// An element held weakly, while it is alive, connected and in a document
/// some browsing context shows.
pub fn knownElement(weak_in: ?Weak) ?*Instance {
    const weak = weak_in orelse return null;
    const element = weak.get() orelse return null;
    if (!(interfaces.Node.get_isConnected(element) catch false)) return null;
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return null;
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return null;
    if (@import("dom").browser_state.browsingContextOf(window) == null) return null;
    return element;
}

test "a tick's duration is its longest pause or pointerMove" {
    var tick: Tick = .{};
    defer tick.deinit(std.testing.allocator);
    const allocator = std.testing.allocator;
    try tick.actions.append(allocator, .{ .source_type = .none, .source_id = try allocator.dupe(u8, "a"), .subtype = .pause, .duration = 40 });
    try tick.actions.append(allocator, .{ .source_type = .pointer, .source_id = try allocator.dupe(u8, "b"), .subtype = .pointer_move, .duration = 90 });
    try tick.actions.append(allocator, .{ .source_type = .key, .source_id = try allocator.dupe(u8, "c"), .subtype = .key_down, .duration = 500 });
    try std.testing.expectEqual(@as(f64, 90), tick.duration());
}
