//! Implementation for DataTransferItem interface
//!
//! Spec: HTML 6.11.3.2 The DataTransferItem interface
//! https://html.spec.whatwg.org/multipage/dnd.html#the-datatransferitem-interface
//!
//! ```idl
//! [Exposed=Window]
//! interface DataTransferItem {
//!   readonly attribute DOMString kind;
//!   readonly attribute DOMString type;
//!   undefined getAsString(FunctionStringCallback? _callback);
//!   File? getAsFile();
//! };
//! ```
//!
//! Represents one item of its DataTransfer's drag data store, named by the
//! item's id (dom.drag_data_store): while the store still holds that item
//! (and its DataTransfer is associated with the store - always, for a
//! constructed one), the item's mode is the store's; once the item is
//! removed, it is in the disabled mode. Made by the item list through the
//! hook this impl installs.
//!
//! The item keeps its DataTransfer alive - and with it the store - by an
//! edge (slot "dataTransfer"), as Blink's DataTransferItem::Trace visits
//! data_transfer_. The KeptInstance beside it is only the teardown net.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const engine = @import("engine");
const dom = @import("dom");
const drag_data_store = dom.drag_data_store;
const KeptInstance = dom.custom_elements.KeptInstance;
const DataTransferItem = interfaces.DataTransferItem;

pub const State = DataTransferItem.State;

pub const ImplError = error{
    NotImplemented,
};

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    data_transfer: KeptInstance,
    store: *drag_data_store.Store,
    /// The store item this object represents.
    id: u32,
};

const data_transfer_slot: engine.TracedSlot = .{ .name = "dataTransfer" };

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

/// The store and the item this object represents, unless it is in the
/// disabled mode: its DataTransfer gone (the teardown net), or the item
/// removed from the store.
fn representedItem(instance: *runtime.Instance) ?struct { store: *drag_data_store.Store, item: *drag_data_store.Item } {
    const internal = getInternal(instance) orelse return null;
    const data_transfer = internal.data_transfer.get() orelse return null;
    // Its DataTransfer still associated with the store (HTML 6.11.4 step 15
    // breaks a DND event's association; the store may have gone since).
    if (drag_data_store.storeOf(data_transfer) != internal.store) return null;
    const item = internal.store.itemById(internal.id) orelse return null;
    return .{ .store = internal.store, .item = item };
}

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    return runtime.Instance.init(allocator, StateType, vtable, ctx);
}

/// Deinitialize instance. Never touches the store: its DataTransfer may
/// have been torn down first. An item freed unwrapped lets the hold on its
/// DataTransfer that waited for its wrapper go.
pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return;
    state.own._internal = null;
    engine.forgetTracedChild(instance, data_transfer_slot);
    internal.allocator.destroy(internal);
    // GC layer handles slab freeing - do NOT call runtime.Instance.deinit()
}

/// The process-wide hook: how an item list makes the object for an item.
pub fn installHooks() void {
    drag_data_store.installItem(.{ .make = &make });
}

/// drag_data_store.makeItem: the object representing item `id` of `store`,
/// "associated with the same DataTransfer object as the
/// DataTransferItemList object when it is first created".
fn make(data_transfer: *runtime.Instance, store: *drag_data_store.Store, id: u32) anyerror!*runtime.Instance {
    const ctx = data_transfer.ctx;
    const instance = try interfaces.DataTransferItem.init(ctx.allocator, ctx);
    errdefer runtime.Instance.deinit(instance);
    const internal = try ctx.allocator.create(InternalState);
    internal.* = .{ .allocator = ctx.allocator, .data_transfer = KeptInstance.of(data_transfer), .store = store, .id = id };
    instance.getState(State).own._internal = internal;
    // The DataTransfer already has its wrapper: script reached this item
    // through its `items`.
    try engine.traceChildChecked(instance, data_transfer, data_transfer_slot);
    return instance;
}

/// Getter for kind: the empty string in the disabled mode; otherwise
/// "string" for a text item and "file" for a file item.
pub fn get_kind(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const found = representedItem(instance) orelse return runtime.DOMString.initEmpty();
    return runtime.DOMString.initInterned(found.item.kind.name());
}

/// Getter for type: the empty string in the disabled mode; otherwise the
/// drag data item type string.
pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const found = representedItem(instance) orelse return runtime.DOMString.initEmpty();
    return runtime.DOMString.initDupe(instance.ctx.allocator, found.item.type_string);
}

/// Operation: getAsString(callback) - HTML 6.11.3.2, "The DataTransferItem
/// interface".
/// Spec: https://html.spec.whatwg.org/multipage/dnd.html#dom-datatransferitem-getasstring
pub fn call_getAsString(instance: *runtime.Instance, _callback: ?callbacks.FunctionStringCallback) anyerror!void {
    // 1. "If the callback is null, return."
    const given = _callback orelse return;
    // 2. "If the DataTransferItem object is not in the read/write mode or the
    //    read-only mode, return. The callback is never invoked."
    const found = representedItem(instance) orelse return;
    if (found.store.mode == .protected) return;
    // 3. "If the drag data item kind is not text, then return. The callback
    //    is never invoked."
    const text = switch (found.item.data) {
        .text => |t| t,
        .file => return,
    };
    // 4. "Otherwise, queue a task to invoke callback, passing the actual data
    //    of the item represented by the DataTransferItem object as the
    //    argument." The data is read now, as Blink's
    //    DataTransferItem::getAsString reads item_->GetAsString() when called
    //    and posts it with the task (chromium/chromium 1509ea574,
    //    third_party/blink/renderer/core/clipboard/data_transfer_item.cc), so
    //    a later change of the store does not reach the callback. The task
    //    goes on the DOM manipulation task source.
    const global = realmGlobal(instance.ctx) orelse return;
    const allocator = instance.ctx.allocator;
    const callback = given.keep();
    errdefer callback.release();
    const data = try allocator.dupe(u8, text);
    errdefer allocator.free(data);
    const task = try allocator.create(StringTask);
    task.* = .{
        .allocator = allocator,
        .global = global,
        .global_generation = runtime.SlabAllocator.generationOf(global),
        .callback = callback,
        .data = data,
    };
    runtime.global_tasks.queueGlobalTask(global, .dom_manipulation, StringTask.run, task, StringTask.drop) catch StringTask.drop(task);
}

/// The global of `realm`.
fn realmGlobal(realm: runtime.Context) ?*runtime.Instance {
    const record = realm.getRealm() orelse return null;
    return @ptrCast(@alignCast(record.global_object orelse return null));
}

/// getAsString step 4's task: the callback and the item's data, OWNED until
/// it runs or is dropped. It keeps this object's relevant global, whose realm
/// the callback is invoked in.
const StringTask = struct {
    allocator: std.mem.Allocator,
    global: *runtime.Instance,
    global_generation: u64,
    callback: engine.CallbackFunction,
    data: []u8,

    fn deinit(self: *StringTask) void {
        self.callback.release();
        self.allocator.free(self.data);
        self.allocator.destroy(self);
    }

    fn drop(context: ?*anyopaque) void {
        const self: *StringTask = @ptrCast(@alignCast(context.?));
        self.deinit();
    }

    fn run(context: ?*anyopaque) void {
        const self: *StringTask = @ptrCast(@alignCast(context.?));
        defer self.deinit();
        // A realm that has gone runs nothing.
        if (runtime.SlabAllocator.generationOf(self.global) != self.global_generation) return;
        const realm = self.global.ctx;
        if (!realm.hasEngine()) return;
        // "invoke callback, passing the actual data" - WebIDL "invoke a
        // callback function" with "report" for an exception it throws.
        const returned = callbacks.call.FunctionStringCallback.invoke(realm, &self.callback, .undefined, .{ .data = runtime.DOMString.initInterned(self.data) }, .{
            .report = .{ .report = reportCallbackException, .host = realm },
        }, self.allocator) catch return;
        switch (returned) {
            .normal => |held| held.release(self.allocator),
            .throw => |thrown| thrown.release(),
        }
    }
};

/// HTML "report an exception" for the global of the realm the engine names -
/// the callback's - or else this object's (`host`).
fn reportCallbackException(host: ?*anyopaque, info: *const engine.ErrorInfo) void {
    const item_realm: runtime.Context = @ptrCast(@alignCast(host orelse return));
    const realm = info.realm orelse item_realm;
    const global = realmGlobal(realm) orelse return;
    const extracted: runtime.ErrorInfo = .{
        .message = info.message,
        .filename = info.filename,
        .lineno = info.lineno,
        .colno = info.colno,
        .error_value = if (info.error_value == .undefined) null else info.error_value,
    };
    _ = @import("html").report_exception.reportErrorInfo(global, &extracted, .{});
}

/// Operation: getAsFileSystemHandle
pub fn call_getAsFileSystemHandle(instance: *runtime.Instance) anyerror!runtime.JSValue {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: webkitGetAsEntry
pub fn call_webkitGetAsEntry(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = instance;
    return null;
}

/// Operation: getAsFile.
///
/// Deviation (golden rule 2): step 3 says "a new File object representing
/// the actual data"; all three browsers return the File that was added, the
/// same object each time - Blink's DataObjectItem::GetAsFile returns its
/// `file_` for an internal source, WebKit's DataTransferItem::getAsFile its
/// `m_file`, Gecko's DataTransferItem::GetAsFile the stored Blob's
/// ToFile(), which is the Blob itself when it is a File.
pub fn call_getAsFile(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    // 1. If the DataTransferItem object is not in the read/write mode or the
    //    read-only mode, then return null.
    const found = representedItem(instance) orelse return null;
    if (found.store.mode == .protected) return null;
    // 2. If the drag data item kind is not File, then return null.
    // 3. Return the File.
    return drag_data_store.Store.fileOf(found.item);
}
