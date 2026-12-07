//! Implementation for FileList interface
//!
//! W3C File API: https://w3c.github.io/FileAPI/#filelist-section
//!
//! ```idl
//! [Exposed=(Window,Worker), Serializable]
//! interface FileList {
//!   getter File? item(unsigned long index);
//!   readonly attribute unsigned long length;
//! };
//! ```
//!
//! A FileList is read-only to script, and its contents are set natively: an
//! input's selected files (HTML 4.10.5.1.18), a DataTransfer's files (HTML
//! 6.11.3). Both browsers that share a list between owners empty it IN PLACE
//! rather than replacing it - Blink's FileInputType::SetValue does
//! `file_list_->clear()`, WebKit's FileInputType::setValue `files()->clear()`
//! - and Blink's DataTransfer rebuilds its one `files_` in place on every
//! item-list change (OnItemListChanged: clear, then Append each File). Those
//! steps have no IDL member, so FileList installs them as a hook
//! (dom.file_lists) for the input and DataTransfer impls to call.
//!
//! Lifetime. A FileList keeps its Files alive the browsers' way: Blink's
//! FileList holds `HeapVector<Member<File>> files_`, traced (FileList::Trace).
//! Here each File is held by an edge from the list's wrapper
//! (engine.traceChild, one slot per index: "file.<i>"), drawn when the File
//! is appended and ended when the list is emptied. The list never frees a
//! File: a File's lifetime is its wrapper's, and a File made natively in an
//! engine-free test is its maker's to free. The pointer kept beside each edge
//! carries the File's slab generation and realm (KeptInstance): only the
//! teardown net, so a File a realm's teardown freed reads as absent, never
//! as a freed or reissued object.
//!
//! A FileList is [Serializable] (File API 5): its record is its Files, each
//! a sub-serialization, and a deserialized list keeps the Files made for it
//! in the target realm the same way.

const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const engine = @import("engine");
const dom = @import("dom");
const KeptInstance = dom.custom_elements.KeptInstance;
const InternalStateAccessor = @import("webidl").utils.InternalStateAccessor;
const FileList = interfaces.FileList;

pub const State = FileList.State;

pub const ImplError = error{
    NotImplemented,
    InvalidState,
    OutOfMemory,
};

/// The list's Files, in order. Made on the first append: a list nothing was
/// ever appended to (an input's empty selection) has none, and reads as
/// empty.
pub const InternalState = struct {
    allocator: std.mem.Allocator,
    /// Each File, kept by the edge in slot "file.<index>".
    files: std.ArrayList(KeptInstance) = .empty,
};

/// The slot that keeps the File at `index`: Blink's `files_[index]`.
fn fileSlot(buffer: []u8, index: usize) engine.TracedSlot {
    return .{ .name = std.fmt.bufPrint(buffer, "file.{d}", .{index}) catch |err| invariant.unexpected(err, @src()) };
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

/// Deinitialize instance: the list's own storage, never its Files. A list
/// freed without ever being wrapped lets the holds waiting for its wrapper
/// go; a collected one's edges went with the wrapper.
pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return;
    state.own._internal = null;
    forgetEdges(instance, 0, internal.files.items.len);
    internal.files.deinit(internal.allocator);
    internal.allocator.destroy(internal);
    // NOTE: Do NOT call runtime.Instance.deinit() - GC layer handles slab freeing
}

/// The process-wide hook: FileList's steps with no IDL member.
pub fn installHooks() void {
    dom.file_lists.install(.{ .clear = &clear, .append = &append });
}

const Accessor = InternalStateAccessor(InternalState, State, *runtime.Instance);

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    return Accessor.get(instance);
}

fn ensureInternal(instance: *runtime.Instance) !*InternalState {
    const state = instance.stateAs(State) orelse return error.InvalidState;
    if (state.own._internal) |internal| return internal;
    const allocator = instance.ctx.allocator;
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator };
    state.own._internal = internal;
    return internal;
}

/// End the edges in slots [from, to).
fn forgetEdges(instance: *runtime.Instance, from: usize, to: usize) void {
    for (from..to) |index| {
        var buffer: [32]u8 = undefined;
        engine.forgetTracedChild(instance, fileSlot(&buffer, index));
    }
}

/// dom.file_lists.clear: empty `list` in place. It keeps its identity - an
/// input's `files` and a DataTransfer's `files` stay the same object - and
/// lets go of the edges to the Files it held.
fn clear(list: *runtime.Instance) void {
    const internal = getInternal(list) orelse return;
    const count = internal.files.items.len;
    internal.files.clearRetainingCapacity();
    forgetEdges(list, 0, count);
}

/// dom.file_lists.append: add `file` at the end of `list`, and keep it.
fn append(list: *runtime.Instance, file: *runtime.Instance) error{ OutOfMemory, InvalidState }!void {
    const internal = try ensureInternal(list);
    const index = internal.files.items.len;
    // Kept, then listed (lane traceerr1).
    var buffer: [32]u8 = undefined;
    engine.traceChildChecked(list, file, fileSlot(&buffer, index)) catch |err| return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => error.InvalidState,
    };
    internal.files.append(internal.allocator, KeptInstance.of(file)) catch |err| {
        engine.forgetTracedChild(list, fileSlot(&buffer, index));
        return err;
    };
}

/// Getter for length
///
/// Spec: https://w3c.github.io/FileAPI/#dfn-length
/// "must return the number of files in the FileList object. If there are no
/// files, this attribute must return 0."
pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
    const internal = getInternal(instance) orelse return 0;
    return @intCast(internal.files.items.len);
}

/// Operation: item
///
/// Spec: https://w3c.github.io/FileAPI/#dfn-item
/// "must return the indexth File object in the FileList. If there is no
/// indexth File object in the FileList, then this method must return null."
pub fn call_item(instance: *runtime.Instance, index: u32) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;
    if (index >= internal.files.items.len) return null;
    return internal.files.items[index].get();
}

// ============================================================================
// Serializable objects (HTML 2.7.1; File API 5: FileList is [Serializable])
// ============================================================================

/// File API, FileList's serialization steps, given `value` and `serialized`:
///
/// 1. Set serialized.[[Files]] to an empty list.
/// 2. For each file in value, append the sub-serialization of file to
///    serialized.[[Files]].
///
/// [[Files]] is written as its length, then each File handed to the adapter
/// as a sub-serialization - StructuredSerializeInternal with the same
/// memory, so a File the message also holds elsewhere stays one object. The
/// Files are this list's own (it keeps each), so they outlive the steps, as
/// a sub-serialization must. A File the list no longer holds (its realm
/// ended under it: `KeptInstance.get`) is not in the list, as `item()`
/// answers.
pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) !void {
    const files: []const KeptInstance = if (getInternal(value)) |internal| internal.files.items else &.{};
    var count: u32 = 0;
    for (files) |kept| {
        if (kept.get() != null) count += 1;
    }
    // Step 1.
    try serialized.writeUint32(count);
    // Step 2.
    for (files) |kept| {
        const file = kept.get() orelse continue;
        try serialized.subSerialize(.{ .instance = file });
    }
}

/// File API, FileList's deserialization steps, given `serialized` and
/// `value`:
///
/// 1. For each file of serialized.[[Files]], add the sub-deserialization of
///    file to value.
///
/// Each sub-deserialization is a File of `target_realm` (wrapped there by
/// the adapter); the list keeps it as it keeps any File it is given
/// (`append`: an edge from the list's wrapper, drawn when the list is
/// wrapped). Anything but a File did not come from the steps above: a
/// DataCloneError.
pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) !void {
    const count = try serialized.readUint32();
    // Step 1.
    for (0..count) |_| {
        const sub_value = try serialized.subDeserialize();
        const file = engine.convertToPlatformObject(target_realm, sub_value) orelse return error.DataCloneError;
        if (!file.implements(interfaces.File.State)) return error.DataCloneError;
        try append(value, file);
    }
}
