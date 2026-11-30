//! The engine protocol's weak holds (`engine.WeakHold`, lane rejprom1,
//! ruling rejprom1-1) and `identityHash`, as V8 gives them.
//!
//! A weak hold never keeps its value alive: HTML's "outstanding rejected
//! promises weak set" (8.1.4.7: "must not create strong references to any of
//! its members"). V8: a heap cell holding a v8::Global made weak with NO
//! callback - a phantom handle, which V8 resets in the collection that finds
//! its value dead (v8-persistent-handle.h, PersistentBase::SetWeak(): "the
//! handle will be reset automatically when the garbage collector detects
//! that the object is no longer reachable"). Nothing of Crane's runs inside
//! the collection: no first pass to keep from the engine
//! (docs/lessons/debugging-a-fault-at-0xca10-is-a-handle-v8-zapped-in-this-
//! collection.md), no Reset owed by a callback
//! (docs/lessons/architecture-whoever-ends-a-weak-arm-inherits-v8-s-reset.md).
//! The owner reads emptiness when it needs it. Blink's RejectedPromises
//! makes its Message's promise and exception weak WITH a callback, to set a
//! `collected_` flag it then reads (rejected_promises.cc MakePromiseWeak,
//! chromium/src 6262b2534c82; BSD-3 - reproduced, not copied): reading the
//! handle's emptiness is that flag. WebKit's set is a JSC::WeakGCMap
//! (RejectedPromiseTracker.h, WebKit 3975f44b9b66).
//!
//! The cells are counted on their agent's record (v8_Debug_LiveWeakHolds),
//! never with the process's live-handle counters: a counted handle the
//! collector resets would lose the class id its count is read back by.

const std = @import("std");
const engine = @import("engine");
const ffi = @import("ffi.zig");
const support = @import("protocol_support.zig");

const Context = engine.Context;
const JSValue = engine.JSValue;
const Error = engine.Error;

/// engine.keepValueWeak on V8.
pub fn keepValueWeak(realm: Context, value: JSValue) Error!engine.WeakHold {
    switch (value) {
        // Nothing the collector takes: kept by value.
        .undefined, .null, .boolean, .number => return .{ .inline_value = value },
        // A host string has no engine identity to hold weakly.
        .string => return error.TypeError,
        .handle, .instance => {},
    }
    const entered = try support.enter(realm);
    defer entered.leave();
    if (support.handleOf(value)) |handle| {
        return .{ .weak = ffi.v8_WeakHold_New(entered.isolate, handle) orelse return error.OperationFailed };
    }
    // A platform object: its wrapper in its relevant realm, held weakly.
    const global = try support.ownGlobal(entered, value);
    defer ffi.v8_Global_Dispose(global);
    return .{ .weak = ffi.v8_WeakHold_New(entered.isolate, global) orelse return error.OperationFailed };
}

/// engine.weakHoldValue on V8: a new strong Global of the value, or null
/// once the collector took it.
pub fn weakHoldValue(realm: Context, hold: engine.WeakHold) Error!?engine.Owned {
    switch (hold) {
        .inline_value => |value| return .{ .value = value },
        .weak => |cell| {
            if (ffi.v8_WeakHold_IsEmpty(cell)) return null;
            const entered = try support.enter(realm);
            defer entered.leave();
            const global = ffi.v8_WeakHold_Get(entered.isolate, cell) orelse return null;
            return support.owned(global);
        },
    }
}

/// engine.weakHoldIs on V8: SameValue of the held value and `value`, made in
/// the adapter without a strong handle of the held one.
pub fn weakHoldIs(realm: Context, hold: engine.WeakHold, value: JSValue) bool {
    switch (hold) {
        .inline_value => |held| return engine.sameValue(realm, held, value),
        .weak => |cell| {
            if (ffi.v8_WeakHold_IsEmpty(cell)) return false;
            const entered = support.enter(realm) catch return false;
            defer entered.leave();
            if (support.handleOf(value)) |handle| return ffi.v8_WeakHold_Is(entered.isolate, cell, handle);
            const global = support.ownGlobal(entered, value) catch return false;
            defer ffi.v8_Global_Dispose(global);
            return ffi.v8_WeakHold_Is(entered.isolate, cell, global);
        },
    }
}

/// engine.weakHoldIsEmpty on V8.
pub fn weakHoldIsEmpty(hold: engine.WeakHold) bool {
    return switch (hold) {
        .inline_value => false,
        .weak => |cell| ffi.v8_WeakHold_IsEmpty(cell),
    };
}

/// engine.releaseWeakHold on V8: the cell's Global reset - a no-op for one
/// the collector reset - and the cell freed, on the agent's thread.
pub fn releaseWeakHold(hold: engine.WeakHold) void {
    switch (hold) {
        .inline_value => {},
        .weak => |cell| ffi.v8_WeakHold_Dispose(cell),
    }
}

/// engine.identityHash on V8: Object::GetIdentityHash, which V8 keeps on the
/// object for its life (moved or not by a collection).
pub fn identityHash(realm: Context, value: JSValue) Error!u32 {
    switch (value) {
        .handle, .instance => {},
        else => return error.TypeError,
    }
    const entered = try support.enter(realm);
    defer entered.leave();
    var hash: u32 = 0;
    if (support.handleOf(value)) |handle| {
        if (!ffi.v8_Object_IdentityHash(entered.isolate, handle, &hash)) return error.TypeError;
        return hash;
    }
    const global = try support.ownGlobal(entered, value);
    defer ffi.v8_Global_Dispose(global);
    if (!ffi.v8_Object_IdentityHash(entered.isolate, global, &hash)) return error.TypeError;
    return hash;
}
