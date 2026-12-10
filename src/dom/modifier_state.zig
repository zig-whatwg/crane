//! An input event's modifier state and getModifierState(keyArg), shared by
//! KeyboardEvent and MouseEvent (and MouseEvent's descendants: PointerEvent,
//! WheelEvent, DragEvent), so the two cannot drift apart.
//!
//! Spec: https://w3c.github.io/uievents/#dom-keyboardevent-getmodifierstate
//!       https://w3c.github.io/uievents/#dictdef-eventmodifierinit
//!       https://w3c.github.io/pointerevents/#dom-mouseevent-getmodifierstate
//!
//! Golden rule 2 [ruling survey1-7]: no newer spec is involved, and the
//! browsers split from the spec text key by key, so each key follows the
//! majority of Chrome, Firefox and Safari. Measured 2026-12-10 on macOS with
//! `new MouseEvent('click', {...every EventModifierInit member true})` and the
//! same KeyboardEvent (each browser answers both alike) - Chrome 157 headless,
//! Firefox 161 headless, Safari 27.0:
//!
//!   key         Chrome  Firefox  Safari  -> Crane
//!   AltGraph    true    true     true       from init
//!   CapsLock    true    true     true       from init
//!   Fn          true    true     false      from init
//!   NumLock     true    true     false      from init
//!   ScrollLock  true    true     false      from init
//!   Symbol      true    true     false      from init
//!   FnLock      false   true     false      false
//!   SymbolLock  false   true     false      false
//!   Hyper       false   false    false      false
//!   Super       false   false    false      false
//!   Accel       true    true     false      Meta on macOS, Control elsewhere
//!
//! Chrome's table is UIEventWithKeyState::getModifierState (chromium/chromium
//! 1509ea574, third_party/blink/renderer/core/events/ui_event_with_key_state.cc:
//! no FnLock, SymbolLock, Hyper or Super, and "Accel" is kMetaKey under
//! BUILDFLAG(IS_MAC), kControlKey otherwise). Firefox's "Accel" is
//! WidgetInputEvent::AccelModifier (mozilla-firefox/firefox 931381b11,
//! widget/WidgetEventImpl.cpp: the ui.key.accelKey pref, by default
//! MODIFIER_META under XP_MACOSX and MODIFIER_CONTROL otherwise, Linux
//! included). Crane names its platform through navigator.platform's identity
//! (platform.identity), as its editing commands' command modifier does
//! (html.user_input `isCommandModifier`).
//!
//! Key values are case-sensitive: "control" is no modifier.

const std = @import("std");
const platform = @import("platform");

/// The modifier keys an event's modifier state records: the four with
/// attributes of their own and the EventModifierInit modifiers the browser
/// majority reads.
pub const Modifier = enum(u4) { Alt, AltGraph, CapsLock, Control, Fn, Meta, NumLock, ScrollLock, Shift, Symbol };

pub const Set = std.EnumSet(Modifier);

/// The modifier state an EventModifierInit gives (UI Events 3.5.3): ctrlKey
/// is "Control", shiftKey "Shift", altKey "Alt", metaKey "Meta", and each
/// modifierX member read by the majority is "X" (the table above: FnLock,
/// SymbolLock, Hyper and Super are not).
pub fn fromInit(init: anytype) Set {
    var set: Set = .{};
    if (init.ctrlKey orelse false) set.insert(.Control);
    if (init.shiftKey orelse false) set.insert(.Shift);
    if (init.altKey orelse false) set.insert(.Alt);
    if (init.metaKey orelse false) set.insert(.Meta);
    if (init.modifierAltGraph orelse false) set.insert(.AltGraph);
    if (init.modifierCapsLock orelse false) set.insert(.CapsLock);
    if (init.modifierFn orelse false) set.insert(.Fn);
    if (init.modifierNumLock orelse false) set.insert(.NumLock);
    if (init.modifierScrollLock orelse false) set.insert(.ScrollLock);
    if (init.modifierSymbol orelse false) set.insert(.Symbol);
    return set;
}

/// getModifierState(keyArg): "Returns true if it is a modifier key and the
/// modifier is activated, false otherwise" - for the keys this state records,
/// and "Accel", the platform's command modifier.
pub fn query(set: Set, key: []const u8) bool {
    if (std.mem.eql(u8, key, "Accel")) return set.contains(if (accelIsMeta()) .Meta else .Control);
    const modifier = std.meta.stringToEnum(Modifier, key) orelse return false;
    return set.contains(modifier);
}

/// Whether "Accel" is Meta: on a Mac, as navigator.platform names it.
fn accelIsMeta() bool {
    return std.mem.indexOf(u8, platform.identity.navigator_platform.slice(), "Mac") != null;
}

test "query answers the recorded keys, case-sensitively, and Accel as the platform's command key" {
    var set: Set = .{};
    set.insert(.Control);
    set.insert(.CapsLock);
    try std.testing.expect(query(set, "Control"));
    try std.testing.expect(query(set, "CapsLock"));
    try std.testing.expect(!query(set, "control"));
    try std.testing.expect(!query(set, "Shift"));
    try std.testing.expect(!query(set, "Hyper"));
    try std.testing.expect(!query(set, "FnLock"));
    try std.testing.expectEqual(!accelIsMeta(), query(set, "Accel"));
}
