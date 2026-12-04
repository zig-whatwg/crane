//! The engine protocol's traced edges (design 4.12, "Platform objects"), as
//! V8 draws them: `traceChild`, `traceValue`, `tracedValue` and
//! `forgetTracedChild`.
//!
//! Blink keeps a platform object's children alive by TRACING them from the
//! owner (LocalDOMWindow::Trace visits navigator_, TreeScope::Trace visits
//! selection_); a child is then reachable exactly while its owner is, and an
//! owner and child that refer to each other still die together. V8 offers the
//! same edge to an embedder without a C++ heap: a private property on the
//! owner's wrapper holding the child's wrapper. Script cannot see a private
//! property, the collector traces it like any other, and it is no root - the
//! difference from the strong Global a `same_object.Pin` holds, which keeps
//! the child (and through its map, its realm) alive whatever becomes of the
//! owner. The binding already draws this edge for the generated [SameObject]
//! caches (interface.zig, `recordSameObjectEdge`).
//!
//! The edge needs the owner's wrapper to live as long as the owner. A Window's
//! wrapper is its realm's global object, and a Window's edges hang from what
//! that object keeps: the retained store its GlobalAnchor traces
//! (realm_global.retainedStore; V8 >= 14 gives no handle to the global object
//! itself, crbug.com/333672197) - never the WindowProxy: a navigation hands the
//! proxy to the next Window (createWindowRealm, `.window_proxy_of`), and a
//! private property set through it lands on whichever global object it
//! reaches now (LookupIterator::GetStoreTarget), where the old Window's edge
//! in a slot would replace the new Window's.
//!
//! An owner script has not seen yet gets no wrapper here (`holderOf`): its
//! edges wait, the child held strongly, in its realm's wrapper cache, which
//! draws them on the wrapper when the binding makes it - a constructor's
//! `this` or a dispatched event's first wrap. An owner an isolated world's
//! script holds is no such owner: its wrapper in its realm is made for the
//! edge (`holderForEdge`), and every world's wrapper of it keeps that one
//! (protocol_worlds.wrapped) - Blink's every-world wrapper keeping the
//! object (lane worlds2, GitHub #108).

const std = @import("std");
const engine = @import("engine");

const ffi = @import("ffi.zig");
const support = @import("protocol_support.zig");
const protocol_realms = @import("protocol_realms.zig");
const protocol_worlds = @import("protocol_worlds.zig");
const WrapperCache = @import("wrapper_cache.zig").WrapperCache;

const Instance = engine.Instance;
const Context = engine.Context;
const Tracer = @import("node_wrappers.zig").Tracer;
const TracedSlot = engine.TracedSlot;

/// The private key of `slot`: one namespace, apart from the binding's
/// "crane:SameObject:" edges. Null when the name does not fit (no edge rather
/// than a truncated key two slots could share).
fn keyOf(buffer: []u8, slot: TracedSlot) ?[]const u8 {
    return std.fmt.bufPrint(buffer, "crane:traced:{s}", .{slot.name}) catch null;
}

/// What an owner's edges hang from.
const Holder = union(enum) {
    /// A Window's retained store, or an ordinary owner's wrapper: a Global
    /// the caller releases (v8_Global_Dispose).
    object: *ffi.Value,
    /// An owner script has not seen yet (no wrapper in its realm): its edges
    /// wait in its realm's wrapper cache for the wrapper (`deferEdge`).
    unwrapped: *WrapperCache,
    /// Nothing to hang an edge from (a Window whose global is gone, an owner
    /// whose realm has no cache).
    none,
};

/// Where `owner`'s edges hang. Never makes a wrapper: an owner's wrapper
/// made here, before script has seen the owner, is what the collector would
/// then free the owner with - a Zig-made event before its dispatch - and a
/// constructor's `this`, cached only once the constructor returns, would
/// replace it, edges and all. A Window's edges hang from its realm's retained
/// store, which lives with its global object.
fn holderOf(owner: *Instance) Holder {
    switch (protocol_realms.tracedEdgeHolderOfWindow(owner)) {
        .retained_store => |store| return .{ .object = store },
        .gone => return .none,
        .not_a_realm_window => {},
    }
    const storage = owner.ctx.getV8WrapperCacheStorage() orelse return .none;
    const cache: *WrapperCache = @ptrCast(@alignCast(storage));
    if (cache.is_tearing_down) return .none;
    // The wrapper the owner's realm already has: the cache's handle,
    // BORROWED, so cloned for the caller to release like the others.
    const cached = cache.get(owner) orelse return .{ .unwrapped = cache };
    const wrapper = ffi.v8_Global_Clone(@ptrCast(cached)) orelse return .none;
    if (!ffi.v8_Value_IsObject(wrapper)) {
        ffi.v8_Global_Dispose(wrapper);
        return .none;
    }
    return .{ .object = wrapper };
}

/// Where an edge `owner` draws now hangs (traceChildChecked,
/// traceValueChecked): `holderOf`'s answer - but for an owner its realm has
/// not wrapped while an isolated world of its realm group has, its wrapper
/// in its realm, made here (lane worlds2, queue 143, GitHub #108). That
/// owner is no owner script has not seen: a world's script holds it, and
/// waiting for its own realm's wrapper held the child STRONGLY until a
/// teardown that never came whenever the child kept the owner - by a counted
/// hold (an SVGAnimated* value holds its element), or through the world's
/// own wrappers (a TreeWalker the world kept on its root, an event on its
/// target): the owner and its tree stayed until the realm ended. Blink waits
/// for no world's wrapper: every world's wrapper keeps the object, whose
/// Trace visits its children (DOMDataStore's ephemeron map and the inline
/// main-world wrapper, platform/bindings/dom_data_store.h, dom_data_store.cc
/// DOMDataStore::Trace, script_wrappable.cc ScriptWrappable::Trace;
/// chromium 58b238199b93, BSD-3: the design, read - no code). Crane's object
/// is the wrapper made here, which every world's wrapper of the owner keeps
/// and is kept by: a node's through the walk (node_wrappers.traceHolder),
/// any other's by the links its wrap draws (protocol_worlds.wrapped). The
/// caller has `owner`'s realm entered, so the wrap is in that realm.
/// OutOfMemory when the wrap ran out; a wrap refused for any other reason
/// leaves the wait, as before.
fn holderForEdge(isolate: *ffi.Isolate, owner: *Instance) engine.Error!Holder {
    const holder = holderOf(owner);
    if (holder != .unwrapped) return holder;
    if (!protocol_worlds.realmMayHaveWorlds(owner.ctx) or !protocol_worlds.hasWrapperInOtherWorld(owner)) return holder;
    const made = support.relevantWrapper(isolate, owner) catch |err| {
        try onlyMemory(err);
        return holder;
    };
    if (!ffi.v8_Value_IsObject(made)) {
        ffi.v8_Global_Dispose(made);
        return holder;
    }
    return .{ .object = made };
}

/// engine.traceChildChecked: a private property on `owner`'s wrapper - its
/// retained store, for a Window - holding `child`'s wrapper, made in its
/// relevant realm if script has not seen it. An owner no realm of its group
/// has wrapped yet keeps the child strongly in its realm's wrapper cache
/// until it gets one; an owner an isolated world wrapped gets its wrapper in
/// its realm made for the edge (`holderForEdge`).
///
/// The failure reported is Crane's own bookkeeping running out of memory
/// (lane traceerr1; ruling traceerr1-2): the child's wrapper cache record,
/// or the hold an owner script has not seen keeps its child in. The edge
/// itself, a private property on V8's heap, cannot fail but by ending the
/// process, as in the browsers. A wrap that ran out of memory left the child
/// unwrapped (template_registry's discarded bind), so its owner still owns
/// it. What fails for any other reason - a realm being torn down, which
/// wraps nothing more, an object with no template - draws no edge and is no
/// failure, as before (`onlyMemory`).
///
/// An owner script has not seen keeps its child in its realm's wrapper
/// cache, whose storage for the edge is reserved BEFORE the child is wrapped
/// (WrapperCache.reserveDeferredEdge): a failure there wraps nothing, and a
/// wrap that succeeds is always kept.
pub fn traceChildChecked(owner: *Instance, child: *Instance, slot: TracedSlot) engine.Error!void {
    var buffer: [128]u8 = undefined;
    // A slot name too long for a key is a caller's bug, never memory: no
    // edge rather than one two slots could share.
    const key = keyOf(&buffer, slot) orelse return error.OperationFailed;
    // An owner whose realm ended has no wrapper left to hang an edge from.
    if (owner.ctx.engine_ctx == null) return;
    // The owner's realm, entered: SetPrivate needs a context, and the edge is
    // the owner's.
    const entered = support.enter(owner.ctx) catch |err| return onlyMemory(err);
    defer entered.leave();
    // What the edge hangs from, held for the length of the call: a Global of
    // the owner's wrapper (or its Window's retained store), so nothing made
    // below can collect it.
    const holder = try holderForEdge(entered.isolate, owner);
    defer switch (holder) {
        .object => |object| ffi.v8_Global_Dispose(object),
        .unwrapped, .none => {},
    };
    // An unwrapped owner's edge storage first, so a failure wraps nothing.
    if (holder == .unwrapped) try holder.unwrapped.reserveDeferredEdge(owner, key);
    // The child's wrapper, held for the length of the call too.
    const child_wrapper = support.relevantWrapper(entered.isolate, child) catch |err| {
        if (holder == .unwrapped) holder.unwrapped.cancelDeferredEdge(owner, key);
        return onlyMemory(err);
    };
    if (!ffi.v8_Value_IsObject(child_wrapper)) {
        ffi.v8_Global_Dispose(child_wrapper);
        if (holder == .unwrapped) holder.unwrapped.cancelDeferredEdge(owner, key);
        return;
    }
    switch (holder) {
        .object => |object| {
            defer ffi.v8_Global_Dispose(child_wrapper);
            ffi.v8_Object_SetPrivateRef(@ptrCast(object), key.ptr, @intCast(key.len), child_wrapper);
        },
        // The cache takes the child's Global over, on failure too.
        .unwrapped => |cache| try cache.fillDeferredEdge(owner, key, child_wrapper),
        .none => ffi.v8_Global_Dispose(child_wrapper),
    }
}

/// engine.traceChildFromWrappers (lane isoedge1, queue 124, GitHub #91;
/// [ruling isoedge1-1]): the private property `traceChildChecked` sets, on
/// EVERY wrapper `owner` has - its realm's (`holderOf`: a Window's retained
/// store) and each other realm's of its group
/// (protocol_worlds.setPrivateOnOtherWorldWrappers) - and never a wait: an
/// owner its realm has not wrapped holds nothing in its realm's cache
/// (`holderOf`'s `.unwrapped` is no holder here). The wait was what kept a
/// live collection of an owner only an isolated world wrapped: it held the
/// collection strongly, the collection held its owner, and the owner's
/// teardown that ends the wait never came. Blink keeps an object from any
/// world's wrapper (platform/bindings/dom_data_store.h: the main world's
/// inline, the others' in an ephemeron map), and its collections from the
/// object (core/dom/node_lists_node_data.h's Members).
///
/// The child's wrapper is made once, before any edge, and only for an
/// owner some wrapper of which can hold it: its failure changes nothing.
pub fn traceChildFromWrappers(owner: *Instance, child: *Instance, slot: TracedSlot) engine.Error!engine.TracedFrom {
    var buffer: [128]u8 = undefined;
    // A slot name too long for a key is a caller's bug, never memory.
    const key = keyOf(&buffer, slot) orelse return error.OperationFailed;
    if (owner.ctx.engine_ctx == null) return .none;
    const entered = support.enter(owner.ctx) catch |err| {
        try onlyMemory(err);
        return .none;
    };
    defer entered.leave();
    // The owner's realm's wrapper, held for the length of the call.
    const holder = holderOf(owner);
    defer switch (holder) {
        .object => |object| ffi.v8_Global_Dispose(object),
        .unwrapped, .none => {},
    };
    const own = holder == .object;
    // Another realm's: one load while the Browser has made no world.
    const others = protocol_worlds.realmMayHaveWorlds(owner.ctx) and protocol_worlds.hasWrapperInOtherWorld(owner);
    if (!own and !others) return .none;
    // The child's wrapper, held for the length of the call.
    const child_wrapper = support.relevantWrapper(entered.isolate, child) catch |err| {
        try onlyMemory(err);
        return .none;
    };
    defer ffi.v8_Global_Dispose(child_wrapper);
    if (!ffi.v8_Value_IsObject(child_wrapper)) return .none;
    if (own) ffi.v8_Object_SetPrivateRef(@ptrCast(holder.object), key.ptr, @intCast(key.len), child_wrapper);
    // Each other realm's wrapper read now: making the child's wrapper may
    // have collected one.
    const drawn = if (others) protocol_worlds.setPrivateOnOtherWorldWrappers(owner, key, child_wrapper) else 0;
    if (own) return .relevant_realm;
    return if (drawn > 0) .other_worlds else .none;
}

/// The checked operations' failure: out of memory only. Anything else a
/// step here meets - a realm being torn down, another agent's object - is
/// what the void forms answered with no edge and no failure, and still is.
fn onlyMemory(err: engine.Error) engine.Error!void {
    if (err == error.OutOfMemory) return error.OutOfMemory;
}

/// `traceChildChecked` with its failure dropped, for wrapper_cache's
/// keepOpaqueRoot (engine.keepOpaqueRoot's member that is not a node) until
/// that operation reports failure itself: DEBT, counted by
/// `zig build lint-traced-edges` (lane traceerr1).
pub fn traceChild(owner: *Instance, child: *Instance, slot: TracedSlot) void {
    traceChildChecked(owner, child, slot) catch {};
}

/// engine.traceValueChecked: a private property on `owner`'s wrapper - its
/// retained store, for a Window - holding `value` (a platform object as its
/// wrapper in its relevant realm), in `traceChildChecked`'s namespace. An
/// owner no realm of its group has wrapped yet keeps the value strongly in
/// its realm's wrapper cache until it gets one, as `traceChildChecked` does
/// - and `tracedValue` reads it there; one an isolated world wrapped gets
/// its wrapper in its realm made for the edge (`holderForEdge`). Its
/// failures are `traceChildChecked`'s.
pub fn traceValueChecked(owner: *Instance, value: engine.JSValue, slot: TracedSlot) engine.Error!void {
    var buffer: [128]u8 = undefined;
    const key = keyOf(&buffer, slot) orelse return error.OperationFailed;
    if (owner.ctx.engine_ctx == null) return;
    const entered = support.enter(owner.ctx) catch |err| return onlyMemory(err);
    defer entered.leave();
    const holder = try holderForEdge(entered.isolate, owner);
    defer switch (holder) {
        .object => |object| ffi.v8_Global_Dispose(object),
        .unwrapped, .none => {},
    };
    // An unwrapped owner's edge storage first, as traceChildChecked's.
    if (holder == .unwrapped) try holder.unwrapped.reserveDeferredEdge(owner, key);
    // Held for the length of the call, so nothing made below collects it.
    const held = support.ownGlobal(entered, value) catch |err| {
        if (holder == .unwrapped) holder.unwrapped.cancelDeferredEdge(owner, key);
        return onlyMemory(err);
    };
    switch (holder) {
        .object => |object| {
            defer ffi.v8_Global_Dispose(held);
            ffi.v8_Object_SetPrivateRef(@ptrCast(object), key.ptr, @intCast(key.len), held);
        },
        // The cache takes the Global over, on failure too.
        .unwrapped => |cache| try cache.fillDeferredEdge(owner, key, held),
        .none => ffi.v8_Global_Dispose(held),
    }
}

/// engine.tracedValue: the private property `traceValue` set on `owner`'s
/// wrapper, or the value waiting in its realm's wrapper cache for that
/// wrapper; null when there is neither. Never makes a wrapper.
pub fn tracedValue(owner: *Instance, slot: TracedSlot) ?engine.Owned {
    var buffer: [128]u8 = undefined;
    const key = keyOf(&buffer, slot) orelse return null;
    if (owner.ctx.engine_ctx == null) return null;
    const entered = support.enter(owner.ctx) catch return null;
    defer entered.leave();
    switch (holderOf(owner)) {
        .object => |holder| {
            defer ffi.v8_Global_Dispose(holder);
            const value = ffi.v8_Object_GetPrivateRef(@ptrCast(holder), key.ptr, @intCast(key.len)) orelse return null;
            return support.owned(value);
        },
        .unwrapped => |cache| {
            const waiting = cache.deferredEdge(owner, key) orelse return null;
            return support.owned(ffi.v8_Global_Clone(waiting) orelse return null);
        },
        .none => return null,
    }
}

/// engine.keepValueTraced on V8 (lane rc9): inline primitives take no handle;
/// heap values (.handle, .instance, .string) are kept in a HoldCell of the
/// agent's hold slab (no root in a full collection, a root in a young one).
pub fn keepValueTraced(realm: Context, value: engine.JSValue) engine.Error!engine.TracedValueHold {
    switch (value) {
        .undefined, .null, .boolean, .number => return .{ .inline_value = value },
        else => {},
    }
    const entered = try support.enter(realm);
    defer entered.leave();
    // Fast path for an existing V8 handle: copy directly into a HoldCell
    // without allocating an intermediate v8::Global.
    if (support.handleOf(value)) |handle| {
        const cell = ffi.v8_TracedHold_New(handle) orelse return error.OperationFailed;
        return .{ .traced = .{ .handle = cell } };
    }
    // A .string or .instance: materialize as a temporary Global in its
    // relevant realm, copy into a HoldCell, then dispose the temporary Global.
    const global = try support.ownGlobal(entered, value);
    defer ffi.v8_Global_Dispose(global);
    const cell = ffi.v8_TracedHold_New(global) orelse return error.OperationFailed;
    return .{ .traced = .{ .handle = cell } };
}

/// engine.noteUnwrappedTracedOwner on V8: register an unwrapped owner in its
/// realm's wrapper cache so full collections trace its TracedHold values until
/// it receives a wrapper; error.OutOfMemory when it could not be registered.
pub fn noteUnwrappedTracedOwner(owner: *Instance) engine.Error!void {
    return @import("wrapper_cache.zig").noteUnwrappedTracedOwner(owner);
}

/// engine.forgetUnwrappedTracedOwner on V8: remove a pending unwrapped-owner
/// registration on unwrapped teardown.
pub fn forgetUnwrappedTracedOwner(owner: *Instance) void {
    @import("wrapper_cache.zig").forgetUnwrappedTracedOwner(owner);
}

/// engine.TracedHold's value on V8: the hold's cell read through the
/// Global<Value> readers (v8_wrapper.cpp, "engine.TracedHold": one location
/// word each) - BORROWED; undefined once the collector took it (the cell was
/// written empty in that collection's pause) or the agent ended.
pub fn tracedHoldValue(hold: engine.TracedHold) engine.JSValue {
    const handle = hold.handle orelse return engine.JSValue.jsUndefined;
    if (ffi.v8_TracedHold_IsEmpty(handle)) return engine.JSValue.jsUndefined;
    return engine.JSValue.fromHandle(handle);
}

/// engine.TracedHold.isEmpty on V8.
pub fn tracedHoldIsEmpty(hold: engine.TracedHold) bool {
    return ffi.v8_TracedHold_IsEmpty(hold.handle);
}

/// engine.TracedHold.release on V8: the cell's TracedReference reset and the
/// cell given back to its agent's slab. A hold the collector took has no V8
/// handle left to reset, and one released after its agent's end makes no V8
/// call (v8_wrapper.cpp, "the agent's hold slab": the teardown order).
pub fn releaseTracedHold(hold: engine.TracedHold) void {
    ffi.v8_TracedHold_Dispose(hold.handle);
}

/// engine.traceHeld on V8: the visitor of the collection's atomic pause
/// traces the hold's TracedReference and its cell is stamped with the
/// collection's number - the pause's sweep empties every hold left unstamped
/// (V8 reports a traced reference's death in a full collection to nobody).
pub fn traceHeld(tracer: *Tracer, hold: engine.TracedHold) void {
    ffi.v8_Tracer_TraceHeld(tracer.visitor, hold.handle);
}

/// engine.traceWrapperOf on V8: a node's wrapper through its slot (and its
/// world wrappers, `traceNodeWrapper`); any other instance's wrapper through
/// the record its realm's cache keeps it by, and each isolated world's
/// (protocol_worlds.traceWorldWrappers' rule) - read-only lookups, in the
/// atomic pause. A record held by a weak Global (its wrapper was born
/// modified) is not traceable: its wrapper lives by script.
pub fn traceWrapperOf(tracer: *Tracer, instance: *Instance) void {
    if (instance.vtable.counted != null) {
        const slot = @import("node_wrappers.zig").slotOfInstance(instance) orelse return;
        @import("node_wrappers.zig").traceNodeWrapper(tracer, slot);
        return;
    }
    // The record's traced reference (WrapperCache.traceWorldEntry reads any
    // cache's record so - not only a world's).
    if (instance.ctx.getV8WrapperCacheStorage()) |storage| {
        const cache: *const WrapperCache = @ptrCast(@alignCast(storage));
        cache.traceWorldEntry(instance, tracer.visitor);
    }
    if (tracer.registry.worlds) |worlds| protocol_worlds.traceWorldWrappers(worlds, instance, tracer.visitor);
}

/// engine.forgetTracedChild: the edge waiting for `owner`'s wrapper, if any,
/// is dropped - no engine call, only a handle released - and then, for an
/// owner that has a wrapper, the private property `traceChild` set in `slot`
/// is deleted. Never makes a wrapper.
///
/// An owner that may be freed unwrapped calls this from its teardown. That
/// teardown can run while the collector does (the owner's own wrapper was
/// collected); the wrapper cache removed the owner's entry before freeing it,
/// so the owner reads as unwrapped then, and nothing past the first step runs.
pub fn forgetTracedChild(owner: *Instance, slot: TracedSlot) void {
    var buffer: [128]u8 = undefined;
    const key = keyOf(&buffer, slot) orelse return;
    const storage = owner.ctx.getV8WrapperCacheStorage() orelse return;
    const cache: *WrapperCache = @ptrCast(@alignCast(storage));
    if (cache.is_tearing_down) return;
    cache.forgetDeferredEdge(owner, key);
    // An owner with no wrapper has no edge on one.
    if (cache.get(owner) == null) return;
    if (owner.ctx.engine_ctx == null) return;
    const entered = support.enter(owner.ctx) catch return;
    defer entered.leave();
    switch (holderOf(owner)) {
        .object => |holder| {
            defer ffi.v8_Global_Dispose(holder);
            ffi.v8_Object_DeletePrivateRef(@ptrCast(holder), key.ptr, @intCast(key.len));
        },
        .unwrapped, .none => {},
    }
}
