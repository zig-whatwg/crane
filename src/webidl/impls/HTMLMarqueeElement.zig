//! Implementation for HTMLMarqueeElement interface

const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const HTMLMarqueeElement = interfaces.HTMLMarqueeElement;

pub const State = HTMLMarqueeElement.State;

/// HTML 16.3.1: "A marquee element can be turned on or turned off. When it
/// is created, it is turned on." Kept by value in the element's own State
/// (runtime.OwnState), set the first time stop() turns it off; a marquee with
/// none is turned on. The state is the rendering layer's to read (it
/// animates only a marquee that is turned on); Crane renders nothing, so
/// nothing reads it yet. It owns nothing, so an orphan leaves nothing behind.
pub const InternalState = struct {
    pub const embedded_in_state = true;
    turned_on: bool = true,
};

const Registry = runtime.OwnState(State, InternalState);

fn setTurnedOn(instance: *runtime.Instance, on: bool) !void {
    if (Registry.get(instance)) |internal| {
        internal.turned_on = on;
        return;
    }
    // Created turned on: nothing to record until it is turned off.
    if (on) return;
    const internal = try Registry.create(instance);
    internal.* = .{ .turned_on = on };
}

/// The marquee's own part of its destruction: its turned-on state, which
/// owns nothing, is cleared.
pub fn deinitOwn(instance: *runtime.Instance) void {
    Registry.remove(instance);
}

/// Constructor implementation
/// This is called when the interface is constructed from JavaScript
pub fn call_constructor(instance: *runtime.Instance) !void {
    _ = instance;
    // TODO: Implement constructor logic with parameters
}

/// HTML 16.3.1: the marquee loop count is a positive HTML integer, or -1.
pub fn get_loop(instance: *runtime.Instance) anyerror!i32 {
    var value = (try interfaces.Element.call_getAttribute(instance, .initInterned("loop"))) orelse return -1;
    defer value.deinit(instance.ctx.allocator);
    const parsed = @import("dom").reflection.parseInteger(value.asSlice()) orelse return -1;
    // Blink and WebKit parse into a signed int; overflow uses the default.
    if (parsed <= 0 or parsed > std.math.maxInt(i32)) return -1;
    return @intCast(parsed);
}

/// Serialize a valid loop value; reject other values without changing the attr.
/// Golden rule 2: Chrome and Safari throw IndexSizeError and serialize even an
/// equal value. Firefox ignores invalid values. This is a longstanding split,
/// not spec lag: HTML5 (2014) already said to ignore invalid/equal values.
/// https://github.com/chromium/chromium/blob/main/third_party/blink/renderer/core/html/html_marquee_element.cc
/// https://github.com/WebKit/WebKit/blob/main/Source/WebCore/html/HTMLMarqueeElement.cpp
/// https://www.w3.org/TR/2014/REC-html5-20141028/obsolete.html#the-marquee-element
pub fn set_loop(instance: *runtime.Instance, value: i32) anyerror!void {
    if (value <= 0 and value != -1) return error.IndexSizeError;
    var buffer: [12]u8 = undefined;
    const text = std.fmt.bufPrint(&buffer, "{d}", .{value}) catch |err| invariant.unexpected(err, @src());
    try interfaces.Element.call_setAttribute(instance, .initInterned("loop"), .{ .domstring = .initInterned(text) });
}

/// HTML 16.3.1: "When the stop() method is called, the marquee element must
/// be turned off."
pub fn call_stop(instance: *runtime.Instance) anyerror!void {
    try setTurnedOn(instance, false);
}

/// HTML 16.3.1: "When the start() method is called, the marquee element must
/// be turned on."
pub fn call_start(instance: *runtime.Instance) anyerror!void {
    try setTurnedOn(instance, true);
}
