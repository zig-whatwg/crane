//! Implementation for CSSColor interface
//!
//! Not implemented, on purpose (lane smalls3 item 3, ruling smalls3-5): no
//! browser ships CSSColor, so its members - `channels`, an
//! ObservableArray<CSSColorPercent>, among them - stay NotImplemented and
//! whether Crane should expose the interface at all is queue 79's audit of
//! exposed interfaces no browser ships (tmp/plans/queue-0.1-post-audit.md).
//! Read 2026-12-01: Chromium 326d2dd5776a has no CSSColor interface, and
//! its CSSColorValue and CSSRGB are RuntimeEnabled=CSSColorTypedOM, status
//! "experimental" (core/css/cssom/css_color_value.idl,
//! platform/runtime_enabled_features.json5); WebKit c5a00e68aeab's
//! (css/typedom/color/CSSOMColor.idl, InterfaceName=CSSColor) is
//! EnabledBySetting=CSSTypedOMColorEnabled, defaultValue false, status
//! testable (WTF/Scripts/Preferences/UnifiedWebPreferences.yaml), with its
//! `channels` attribute commented out; Gecko 364f744e37ec's
//! (dom/webidl/CSSColor.webidl) is behind CSSColorValue::IsEnabled, pref
//! layout.css.typed-om-color.enabled false (modules/libpref/init/
//! StaticPrefList.yaml). No worklist file tests it.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const CSSColor = interfaces.CSSColor;

pub const State = CSSColor.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    const instance = try runtime.Instance.init(allocator, StateType, vtable, ctx);
    // TODO: Initialize your instance state here if needed
    return instance;
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    // TODO: Clean up your instance resources here
    _ = instance; // GC layer handles slab freeing - do NOT call runtime.Instance.deinit()
}

/// Constructor implementation
/// This is called when the interface is constructed from JavaScript
pub fn call_constructor(instance: *runtime.Instance, colorSpace: typedefs.CSSKeywordish, channels: []const typedefs.CSSColorPercent, alpha: webidl.Opt(typedefs.CSSNumberish)) !void {
    _ = instance;
    _ = colorSpace;
    _ = channels;
    _ = alpha;
    // TODO: Implement constructor logic with parameters
}

/// Getter for colorSpace
pub fn get_colorSpace(instance: *runtime.Instance) anyerror!typedefs.CSSKeywordish {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for channels
pub fn get_channels(instance: *runtime.Instance) anyerror!runtime.JSValue {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for alpha
pub fn get_alpha(instance: *runtime.Instance) anyerror!typedefs.CSSNumberish {
    _ = instance;
    return error.NotImplemented;
}

/// Setter for colorSpace
pub fn set_colorSpace(instance: *runtime.Instance, value: typedefs.CSSKeywordish) anyerror!void {
    _ = instance;
    _ = value;
    return error.NotImplemented;
}

/// Setter for channels
pub fn set_channels(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
    _ = instance;
    _ = value;
    return error.NotImplemented;
}

/// Setter for alpha
pub fn set_alpha(instance: *runtime.Instance, value: typedefs.CSSNumberish) anyerror!void {
    _ = instance;
    _ = value;
    return error.NotImplemented;
}
