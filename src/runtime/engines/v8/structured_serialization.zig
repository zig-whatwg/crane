//! HTML StructuredSerializeWithTransfer and StructuredDeserializeWithTransfer
//! (2.7.5, 2.7.7) as V8 implements them for the Engine table - what
//! MessagePort, Worker and the worker's global scope post.
//!
//! One serializer: the same V8 ValueSerializer path as the table's
//! structuredSerializeForStorage / structuredDeserialize
//! (`v8_Value_StructuredSerializeWithTransfer`, whose delegate throws the
//! spec's "DataCloneError" DOMException and runs a [Serializable] platform
//! object's steps - serializable_objects.zig), here with a transfer list. The
//! transferred ArrayBuffers' contents leave the engine as bytes the caller
//! owns; the transferred platform objects leave as the Instances they are,
//! for the caller to run their transfer steps (a MessagePort's) - which
//! platform objects are transferable is the caller's knowledge, asked through
//! `runtime.TransferableCheck`.

const std = @import("std");
const runtime = @import("runtime");
const protocol = @import("engine");
const EngineError = runtime.EngineError;

const ffi = @import("ffi.zig");
const engine = @import("engine.zig");
const conversions = @import("conversions.zig");
const value_operations = @import("value_operations.zig");
const serializable_objects = @import("serializable_objects.zig");
const protocol_agents = @import("protocol_agents.zig");

/// A Global of our own for `value` - always one the caller disposes.
fn ownGlobal(isolate: *ffi.Isolate, context: *ffi.Context, value: runtime.JSValue) EngineError!*ffi.Value {
    return value_operations.ownHandle(isolate, context, value);
}

/// Engine table `structuredSerializeWithTransfer`.
pub fn structuredSerializeWithTransfer(
    realm: runtime.Context,
    value: runtime.JSValue,
    transfer_list: []const runtime.JSValue,
    check: runtime.TransferableCheck,
    check_data: ?*anyopaque,
    allocator: std.mem.Allocator,
) EngineError!runtime.SerializedWithTransfer {
    const entered = try engine.enterRealm(realm);
    defer entered.leaveAgent();
    defer entered.leaveScope();
    const isolate = entered.isolate;
    const context = entered.scope.context;

    // The transfer list, split: ArrayBuffers go to V8's serializer, platform
    // objects to the caller's transfer steps. Every Global here is ours.
    var buffers: std.ArrayListUnmanaged(*ffi.Value) = .empty;
    defer {
        for (buffers.items) |buffer| ffi.v8_Global_Dispose(buffer);
        buffers.deinit(allocator);
    }
    var objects: std.ArrayListUnmanaged(*runtime.Instance) = .empty;
    errdefer objects.deinit(allocator);

    // Step 2: For each transferable of transferList:
    for (transfer_list) |item| {
        const transferable = try ownGlobal(isolate, context, item);
        if (ffi.v8_Value_IsArrayBuffer(transferable)) {
            // An ArrayBuffer: the adapter's serializer refuses a buffer
            // listed twice (step 2.3) before the serialization and a
            // detached one (step 5.1) after it.
            buffers.append(allocator, transferable) catch {
                ffi.v8_Global_Dispose(transferable);
                return EngineError.OutOfMemory;
            };
            continue;
        }
        defer ffi.v8_Global_Dispose(transferable);
        // Step 2.1: neither [[ArrayBufferData]] nor [[Detached]] - not a
        // transferable platform object (a SharedArrayBuffer lands here too,
        // step 2.2) - is a DataCloneError.
        if (!ffi.v8_Value_IsObject(transferable)) return EngineError.DataCloneError;
        const instance = conversions.platformObjectOf(transferable) orelse
            return EngineError.DataCloneError;
        switch (check(check_data, instance)) {
            .not_transferable => return EngineError.DataCloneError,
            // An object whose [[Detached]] is true already is refused at step
            // 5.2, AFTER StructuredSerializeInternal - "transferable is not
            // transferred yet as transferring has side effects and
            // StructuredSerializeInternal needs to be able to throw first" -
            // by the caller's transfer steps (dom.transferables.transfer), as
            // one detached by script during the serialization is. Chrome,
            // Firefox and Safari surface a getter's exception before it
            // (transfer-errors.window.html, "Serialize should throw before a
            // detached MessagePort is found", wpt.fyi 2358bd4835).
            .detached, .transferable => {},
        }
        // Step 2.3: If memory[transferable] exists, throw a DataCloneError.
        for (objects.items) |seen| {
            if (seen == instance) return EngineError.DataCloneError;
        }
        objects.append(allocator, instance) catch return EngineError.OutOfMemory;
    }

    // Step 3: Let serialized be ? StructuredSerializeInternal(value, false,
    // memory). Steps 5.1-5.4 for the ArrayBuffers: their contents are copied
    // out and the originals detached.
    const subject = try ownGlobal(isolate, context, value);
    defer ffi.v8_Global_Dispose(subject);
    const buffer_data = allocator.alloc(ffi.ArrayBufferTransferData, buffers.items.len) catch return EngineError.OutOfMemory;
    defer allocator.free(buffer_data);
    var size: usize = 0;
    var code: c_int = 0;
    var attachments: ?*runtime.SerializedAttachments = null;
    errdefer if (attachments) |a| a.release();
    // StructuredSerializeInternal(value, false, memory): a [Serializable]
    // platform object runs its interface's serialization steps, forStorage
    // false (serializable_objects.zig); one of the transfer list's platform
    // objects is in memory already (step 2.4) and is written as a reference
    // to its data holder, by its index among `objects`.
    var host: serializable_objects.Host = .{
        .realm = realm,
        .for_storage = false,
        .allocator = allocator,
        .transferred = objects.items,
        .write_attachments = &attachments,
        .attachments_allocator = allocator,
    };
    // A WebAssembly.Module's [[AgentCluster]]: the current realm's.
    const options: ffi.StructuredSerializeOptions = .{ .for_storage = false, .agent_cluster = protocol_agents.agentClusterOf(isolate, realm), .cross_origin_isolated = protocol_agents.crossOriginIsolatedCapability(isolate, realm) };
    var shared_memory: ?*ffi.SharedMemory = null;
    errdefer if (shared_memory) |memory| ffi.v8_SharedMemory_Release(memory);
    const bytes = ffi.v8_Value_StructuredSerializeWithSharedMemory(
        subject,
        buffers.items.ptr,
        buffers.items.len,
        &size,
        buffer_data.ptr,
        &code,
        host.hostObjectSteps(),
        &options,
        &shared_memory,
    ) orelse return switch (code) {
        1 => EngineError.DataCloneError,
        3 => EngineError.ExceptionPending,
        else => EngineError.OperationFailed,
    };
    defer ffi.v8_Free_SerializedBuffer(bytes);
    defer ffi.v8_Free_ArrayBufferTransferData(buffer_data.ptr, buffer_data.len);

    // Step 6: the result, in memory the caller owns.
    const serialized = allocator.dupe(u8, bytes[0..size]) catch return EngineError.OutOfMemory;
    errdefer allocator.free(serialized);
    const contents = allocator.alloc([]u8, buffer_data.len) catch return EngineError.OutOfMemory;
    var copied: usize = 0;
    errdefer {
        for (contents[0..copied]) |c| allocator.free(c);
        allocator.free(contents);
    }
    for (buffer_data, 0..) |data, i| {
        const source: [*]const u8 = if (data.data) |d| @ptrCast(d) else undefined;
        contents[i] = allocator.dupe(u8, if (data.size > 0) source[0..data.size] else &.{}) catch return EngineError.OutOfMemory;
        copied += 1;
    }
    return .{
        .serialized = serialized,
        .array_buffers = contents,
        .platform_objects = objects.toOwnedSlice(allocator) catch return EngineError.OutOfMemory,
        .shared_memory = if (shared_memory) |memory| @ptrCast(memory) else null,
        .attachments = attachments,
    };
}

/// Engine table `structuredDeserializeWithTransfer`: OWNED `.handle`.
/// `transferred`: the transferred platform objects as their
/// transfer-receiving steps made them in `realm`, in transfer-list order -
/// memory's values for their data holders (step 3.5) - BORROWED for the call.
pub fn structuredDeserializeWithTransfer(
    realm: runtime.Context,
    serialized: []const u8,
    array_buffers: []const []const u8,
    transferred: []const *runtime.Instance,
) EngineError!runtime.JSValue {
    return structuredDeserializeWithOptions(realm, serialized, .{ .array_buffers = array_buffers, .transferred = transferred });
}

pub fn structuredDeserializeWithOptions(realm: runtime.Context, serialized: []const u8, options: protocol.StructuredDeserializeOptions) EngineError!runtime.JSValue {
    const array_buffers = options.array_buffers;
    const transferred = options.transferred;
    const entered = try engine.enterRealm(realm);
    defer entered.leaveAgent();
    defer entered.leaveScope();
    // targetRealm's agent cluster, which a WebAssembly.Module's record must name.
    const agent_cluster = protocol_agents.agentClusterOf(entered.isolate, realm);
    // Step 2: each transferred ArrayBuffer made anew in the target realm, from
    // its contents (V8 copies them). Step 3: StructuredDeserialize.
    var stack: [16]ffi.ArrayBufferTransferData = undefined;
    const heap = if (array_buffers.len > stack.len)
        realm.allocator.alloc(ffi.ArrayBufferTransferData, array_buffers.len) catch return EngineError.OutOfMemory
    else
        null;
    defer if (heap) |h| realm.allocator.free(h);
    const data = heap orelse stack[0..array_buffers.len];
    for (array_buffers, 0..) |contents, i| {
        data[i] = .{ .data = if (contents.len > 0) @ptrCast(@constCast(contents.ptr)) else null, .size = contents.len };
    }
    var code: c_int = 0;
    // Step 4, StructuredDeserialize(serialized, targetRealm = `realm`,
    // memory): a platform object is made there by its interface's
    // deserialization steps; a transferred one is memory's.
    var host: serializable_objects.Host = .{
        .realm = realm,
        .for_storage = false,
        .allocator = realm.allocator,
        .transferred = transferred,
        .read_attachments = options.attachments,
    };
    const value = ffi.v8_Value_DeserializeWithSharedMemory(serialized.ptr, serialized.len, data.ptr, data.len, &code, host.hostObjectSteps(), agent_cluster, if (options.shared_memory) |memory| @ptrCast(memory) else null, protocol_agents.crossOriginIsolatedCapability(entered.isolate, realm)) orelse
        return EngineError.DataCloneError;
    return .{ .handle = .{ .ptr = @ptrCast(value) } };
}
