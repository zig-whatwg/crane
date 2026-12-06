//! Implementation for ClipboardItem interface
//!
//! Clipboard API and events 7.2 (specs/w3c/clipboard-apis.md): a
//! ClipboardItem's clipboard item - its representations and presentation
//! style - its types array, and for one read() made its clipboard change
//! count at read, unsanitized MIME types and representations with resolvers.
//! That state is an html.async_clipboard.Item, kept here and reached by
//! Clipboard through the hook this impl installs (read() makes
//! ClipboardItems, write() reads them); the steps are async_clipboard's.
//!
//! Lane clip1 (GitHub #125): this was the codegen stub - a constructor that
//! did nothing and members answering NotImplemented.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const webidl = @import("webidl");
const engine = @import("engine");
const async_clipboard = @import("html").async_clipboard;
const ClipboardItem = interfaces.ClipboardItem;

pub const State = ClipboardItem.State;

pub const ImplError = error{
    NotImplemented,
};

/// The clipboard item, and every engine value it keeps, traced from this
/// object.
pub const InternalState = struct {
    item: async_clipboard.Item,

    /// VTable.trace_held_nodes: the representations' promises, the types
    /// array and getType's cached promises.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const internal = getInternal(instance) orelse return;
        internal.item.trace(tracer);
    }
};

/// The hooks this type owns, installed once, at process start, by
/// crane.Process through the generated interface.
pub fn installHooks() void {
    async_clipboard.installItemSteps(.{ .create = create, .itemOf = itemOf });
}

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

/// The generated chain makes the object; its clipboard item starts empty.
pub fn initOwn(
    instance: *runtime.Instance,
    allocator: std.mem.Allocator,
    comptime StateType: type,
    args: anytype,
) !void {
    _ = StateType;
    _ = args;
    const internal = try allocator.create(InternalState);
    internal.* = .{ .item = .init(allocator) };
    instance.getState(State).own._internal = internal;
}

/// The clipboard item's teardown, its engine values released.
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return;
    engine.forgetUnwrappedTracedOwner(instance);
    const allocator = internal.item.allocator;
    internal.item.deinit();
    allocator.destroy(internal);
    state.own._internal = null;
}

/// async_clipboard's hook: 7.2 "create a ClipboardItem object" in `realm`,
/// its clipboard item empty for read() to fill.
fn create(realm: runtime.Context) anyerror!*runtime.Instance {
    return ClipboardItem.init(realm.allocator, realm);
}

/// async_clipboard's hook: `object`'s clipboard item, or null when it is no
/// ClipboardItem.
fn itemOf(object: *runtime.Instance) ?*async_clipboard.Item {
    const internal = getInternal(object) orelse return null;
    return &internal.item;
}

/// Constructor: 7.2 "new ClipboardItem(items, options)".
pub fn call_constructor(instance: *runtime.Instance, items: runtime.JSValue, options: webidl.Opt(dictionaries.ClipboardItemOptions)) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // 2. "If options is empty, then set options["presentationStyle"] =
    // "unspecified"" - the member's default.
    const style: enums.PresentationStyle = if (options.was_passed) options.value.presentationStyle orelse ._unspecified_ else ._unspecified_;
    try async_clipboard.construct(instance, &internal.item, items, switch (style) {
        ._unspecified_ => .unspecified,
        ._inline_ => .@"inline",
        ._attachment_ => .attachment,
    });
}

/// Getter for presentationStyle: 7.2.1 "this's clipboard item's
/// presentation style" - Firefox and Safari have it; Chrome does not
/// ([ruling clip1-1] R9).
pub fn get_presentationStyle(instance: *runtime.Instance) anyerror!enums.PresentationStyle {
    const internal = getInternal(instance) orelse return ._unspecified_;
    return switch (internal.item.presentation_style) {
        .unspecified => ._unspecified_,
        .@"inline" => ._inline_,
        .attachment => ._attachment_,
    };
}

/// Getter for types: 7.2.2 "this's types array".
pub fn get_types(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return async_clipboard.types(instance, &internal.item);
}

/// Operation: getType (7.2.3)
pub fn call_getType(instance: *runtime.Instance, @"type": runtime.DOMString) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return async_clipboard.getType(instance, &internal.item, @"type".asSlice());
}

/// Operation: supports (7.2.4), a static operation.
pub fn call_static_supports(instance: *runtime.Instance, @"type": runtime.DOMString) anyerror!bool {
    return async_clipboard.supports(instance.ctx.allocator, @"type".asSlice());
}
