//! Implementation for Clipboard interface
//!
//! Clipboard API and events 7.3 (specs/w3c/clipboard-apis.md): read(),
//! readText(), write() and writeText() on navigator.clipboard. The steps are
//! html.async_clipboard's, shared with ClipboardItem; this impl supplies what
//! only it may read - the Browser's clipboard-read permission state.
//!
//! A Clipboard is an EventTarget made by the generated construction chain
//! (Navigator's getter, `interfaces.Clipboard.init`): it has no state of its
//! own. Lane clip1 (GitHub #125): every method was the codegen stub, and its
//! hand-written `init` skipped EventTarget's part of the chain.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const webidl = @import("webidl");
const dom = @import("dom");
const engine = @import("engine");
const permissions = @import("permissions");
const async_clipboard = @import("html").async_clipboard;
const Clipboard = interfaces.Clipboard;

pub const State = Clipboard.State;

pub const ImplError = error{
    NotImplemented,
};

pub const InternalState = struct {};

/// Operation: read
pub fn call_read(instance: *runtime.Instance, formats: webidl.Opt(dictionaries.ClipboardUnsanitizedFormats)) anyerror!runtime.JSValue {
    const unsanitized: ?[]const runtime.DOMString = if (formats.was_passed) formats.value.unsanitized else null;
    return async_clipboard.read(instance, unsanitized, readPermission(instance));
}

/// Operation: write
/// `data` is ClipboardItems, a typedef'd sequence<ClipboardItem>, which the
/// binding passes unconverted as it does a direct sequence (codegen, lane
/// clip1 [ruling clip1-3]): WebIDL 3.2.21 converts it here - any iterable,
/// each element a platform object - and write's steps check each is a
/// ClipboardItem (3.2.15), as AbortSignal.any does.
pub fn call_write(instance: *runtime.Instance, data: runtime.JSValue) anyerror!runtime.JSValue {
    const allocator = instance.ctx.allocator;
    const items = try engine.convertToSequenceOfPlatformObjects(instance.ctx, data, allocator);
    defer allocator.free(items);
    return async_clipboard.write(instance, items);
}

/// Operation: readText
pub fn call_readText(instance: *runtime.Instance) anyerror!runtime.JSValue {
    return async_clipboard.readText(instance, readPermission(instance));
}

/// Operation: writeText
pub fn call_writeText(instance: *runtime.Instance, data: runtime.DOMString) anyerror!runtime.JSValue {
    return async_clipboard.writeText(instance, data.asSlice());
}

/// The clipboard-read permission state the Browser's permission store holds
/// for this realm's permission key (Permissions 5.1 step 5: the top-level
/// origin), "prompt" when it holds none - [ruling clip1-1] R3: Chrome's
/// CLIPBOARD_READ_WRITE permission and Gecko's exact ALLOW/DENY site
/// permission ("clipboard-read", widget/nsBaseClipboard.cpp GetDataSnapshot)
/// decide a read before the same-origin rule does. permissions.query still
/// refuses the name (permissions/query.zig supportedName: Firefox and Safari).
fn readPermission(instance: *runtime.Instance) async_clipboard.PermissionState {
    const scope = instance.ctx.browserScope() orelse return .prompt;
    const store = scope.existing(permissions.BrowserStore) orelse return .prompt;
    const window = @import("html").user_activation.windowOfRealm(instance.ctx) orelse return .prompt;
    const settings = dom.global_settings.of(window) orelse return .prompt;
    const top_level_origin = settings.top_level_origin orelse return .prompt;
    // The settings hooks allocate with the global's allocator.
    const key = (top_level_origin(window) catch return .prompt) orelse return .prompt;
    defer window.ctx.allocator.free(key);
    const state = store.get(key, permissions.PermissionDescriptor.simple(.clipboard_read)) orelse return .prompt;
    return switch (state) {
        .granted => .granted,
        .denied => .denied,
        .prompt => .prompt,
    };
}
