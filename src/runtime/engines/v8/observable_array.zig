//! ObservableArray Exotic Object - the V8 half
//!
//! WebIDL 3.10 "Observable array exotic objects": a Proxy whose target is an
//! Array and whose handler - a null-prototype object - has the eight traps
//! WebIDL defines (defineProperty, deleteProperty, get,
//! getOwnPropertyDescriptor, has, ownKeys, preventExtensions, set), each
//! with its steps numbered below. It is engine machinery, so it lives in the
//! adapter; host code reaches it through the engine protocol's
//! `createObservableArray`. The backing list is the handler's, as WebIDL's
//! [[BackingList]] is: a V8 Array the handler keeps under a private key, so
//! the collector traces the values from the Proxy and none is a root
//! (`ObservableArrayState.backing_list`).
//!
//! The traps are here, with the backing list; what they ask of the engine's
//! own objects - the target's internal methods, a descriptor object, a key's
//! kind, the length conversions - is v8_wrapper.cpp's "Observable array
//! exotic objects" section, which reads each trap's arguments from its
//! callback info and answers into its return slot with no handle made.
//!
//! Spec: https://webidl.spec.whatwg.org/#es-observable-array
//! (specs/whatwg/webidl.md 3.10; "is an array index" 3.9.7; the attribute
//! setter's steps 4.5.10.10). Where the browsers differ from the steps the
//! comments say how; the two places they split are the user's rulings
//! (`forward_receiver`, `descriptor_from`).

const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const engine = @import("engine");
const v8 = @import("ffi.zig");
const conversions = @import("conversions.zig");
const Context = runtime.Context;
const JSValue = runtime.JSValue;
const EngineError = runtime.EngineError;
/// The agent records, where each agent's registry lives.
const protocol_agents = @import("protocol_agents.zig");

/// A value the set steps were given, converted to the array's T: for an
/// ObservableArray<I>, its platform object.
const ConvertedValue = union(enum) {
    any,
    instance: *runtime.Instance,
};

/// The private key the handler keeps its [[BackingList]] under.
const backing_list_key = "crane:observableArray:backingList";

/// The state of an ObservableArray exotic object, found from its Proxy
/// through its agent's registry.
///
/// WebIDL's [[BackingList]] is a slot of the Proxy's handler (WebIDL 3.10
/// "create an observable array exotic object", step 2): its values live
/// exactly as long as the array. Two halves keep it here, and every change
/// writes both, in the same step:
///
/// - `backing_list`: the values as JavaScript values, in a V8 Array the
///   handler keeps under a private key - Proxy -> handler -> Array -> each
///   value, edges the collector traces, never a root. For an
///   ObservableArray<any> this IS the backing list; for an
///   ObservableArray<I> it is what keeps each platform object's wrapper (and
///   so the platform object) alive for as long as the array.
/// - `instances`: for an ObservableArray<I>, the backing list's IDL values -
///   for an interface type the IDL value is the platform object - in order:
///   what the owner's hooks and the host read, with no engine call. Links,
///   not holds: `backing_list` keeps each wrapper, and with it the object.
///
/// The list was native strong engine handles, each value a root: an adopted
/// CSSStyleSheet reaches its realm's native context through its map, the
/// realm reaches the array (its owner's traced slot), and the collection
/// that would have freed the list waited on the list - every popup, frame
/// or page that left a sheet adopted kept its realm for its agent's life
/// (lane hleakcss1; heap snapshots: each leaked native context reached only
/// by (Global handles) -> CSSStyleSheet). Blink splits it the same way:
/// ObservableArrayImplHelper::backing_list_ holds the IDL values (traced
/// Members), and the Proxy's target keeps the backing list object's wrapper
/// under a private property (chromium 70d757bc028e, third_party/blink/
/// renderer/platform/bindings/observable_array.cc, ObservableArrayExoticObject
/// ::Wrap; observable_array.h, ObservableArrayImplHelper::Trace).
pub const ObservableArrayState = struct {
    allocator: std.mem.Allocator,

    /// The V8 Array of the backing list's JavaScript values, made at the
    /// first value stored (an array that stays empty makes none) and kept by
    /// the handler under `backing_list_key`. This is the state's WEAK handle
    /// to it, for its own reads: only the handler reaches it, so it is never
    /// empty while the Proxy lives - both go in one collection.
    backing_list: ?*v8.Array = null,

    /// For an ObservableArray<I>: the backing list's platform objects, the
    /// same length and order as `backing_list` (empty for <any>).
    instances: std.ArrayList(*runtime.Instance) = .empty,

    /// The V8 Proxy object this state is associated with
    /// Used to clear weak callback during cleanup
    proxy: ?*v8.Object = null,

    /// The agent's registry this state is in (null for an isolate
    /// createAgent did not make, whose states only the collector frees).
    registry: ?*Registry = null,

    /// The array's T, and its owner's algorithms (engine.createObservableArray).
    element: engine.ObservableArrayElement = .any,
    hooks: ?*const engine.ObservableArrayHooks = null,
    /// A link to the owner, with its slab generation: no hook runs for an
    /// owner that has been freed.
    owner: ?*runtime.Instance = null,
    owner_generation: u64 = 0,

    pub fn init(allocator: std.mem.Allocator) ObservableArrayState {
        return .{ .allocator = allocator };
    }

    /// The list's handle and the Proxy's (whose disposal ends its weak arm)
    /// go with the state; the values are the list's, in the engine's heap.
    /// V8 API calls: never from a first-pass weak callback.
    fn destroyWithHandles(self: *ObservableArrayState) void {
        if (self.backing_list) |list| v8.v8_Value_Dispose(@ptrCast(list));
        self.backing_list = null;
        self.instances.deinit(self.allocator);
        if (self.proxy) |proxy| v8.v8_Value_Dispose(@ptrCast(proxy));
        self.proxy = null;
        self.allocator.destroy(self);
    }

    fn liveOwner(self: *const ObservableArrayState) ?*runtime.Instance {
        const owner = self.owner orelse return null;
        if (runtime.SlabAllocator.generationOf(owner) != self.owner_generation) return null;
        return owner;
    }

    /// The backing list's size.
    fn length(self: *const ObservableArrayState) usize {
        return switch (self.element) {
            .platform_object => self.instances.items.len,
            .any => if (self.backing_list) |list| v8.v8_Array_Length(list) else 0,
        };
    }

    /// The backing list's JavaScript value at `index` (< length), OWNED;
    /// null when the engine could not read it.
    fn item(self: *const ObservableArrayState, context: *v8.Context, index: usize) ?*v8.Value {
        const list = self.backing_list orelse return null;
        return v8.v8_Array_Get(context, list, @intCast(index));
    }

    /// The context the list was made in (the array's realm), for a native
    /// read or write outside script; OWNED. Alive while the list is: the
    /// list reaches it through its map.
    fn listContext(self: *const ObservableArrayState) ?*v8.Context {
        const list = self.backing_list orelse return null;
        return v8.v8_Object_GetCreationContext(@ptrCast(list));
    }

    /// The V8 Array the values go in: made, and kept by `handler` under
    /// `backing_list_key`, at the first value stored.
    fn ensureList(self: *ObservableArrayState, isolate: *v8.Isolate, handler: *v8.Object) *v8.Array {
        if (self.backing_list) |list| return list;
        const list = v8.v8_Array_New(isolate, 0);
        // An edge from the handler (v8_Array_Set defines each element: no
        // Array.prototype setter runs on it).
        v8.v8_Object_SetPrivateRef(handler, backing_list_key.ptr, backing_list_key.len, @ptrCast(list));
        // The handler keeps the list from here: the state's handle is weak.
        v8.v8_Global_SetWeak(@ptrCast(list), null, backingListCollected);
        self.backing_list = list;
        return list;
    }

    /// The backing list's size is now `new_length` (<= its size): the
    /// values past it go - in the engine's heap and here, in one step. The
    /// caller ran their delete steps.
    fn truncate(self: *ObservableArrayState, context: *v8.Context, new_length: usize) void {
        if (self.backing_list) |list| _ = v8.v8_Array_SetLength(list, context, @intCast(new_length));
        if (new_length < self.instances.items.len) self.instances.shrinkRetainingCapacity(new_length);
    }

    /// WebIDL "set the length" for a new length at or under the size, and
    /// the setter's "set the length of the backing list to 0": each value
    /// from the end down to `new_length` deleted (its delete steps), then
    /// the list shortened once.
    fn removeFrom(self: *ObservableArrayState, context: *v8.Context, new_length: usize) void {
        var index = self.length();
        while (index > new_length) {
            index -= 1;
            self.deleteIndexedValue(context, index);
        }
        self.truncate(context, new_length);
    }

    /// WebIDL "set the indexed value" step 1 for `value`: converted to T -
    /// for an ObservableArray<I>, the platform object; null (a TypeError
    /// pending) when it is not one.
    fn convert(self: *const ObservableArrayState, isolate: *v8.Isolate, value: *v8.Value) ?ConvertedValue {
        switch (self.element) {
            .any => return .any,
            .platform_object => |brand| {
                const instance = conversions.platformObjectOf(value) orelse {
                    conversions.throwTypeError(isolate, "The value is not of the observable array's type");
                    return null;
                };
                if (!brand(instance)) {
                    conversions.throwTypeError(isolate, "The value is not of the observable array's type");
                    return null;
                }
                return .{ .instance = instance };
            },
        }
    }

    /// WebIDL "set the indexed value" steps 2-4 for the converted `value`
    /// (BORROWED: the list keeps the value itself, in the engine's heap) at
    /// `index` (<= length), `handler` the Proxy's (needed only while the
    /// list is still to be made): the replaced value's delete steps, the owner's
    /// set steps, then the value stored - in the V8 Array and, for an
    /// ObservableArray<I>, as its platform object. False, with nothing
    /// stored, when a set step threw (its exception pending) or the engine
    /// could not store it.
    fn storeIndexedValue(self: *ObservableArrayState, isolate: *v8.Isolate, context: *v8.Context, handler: ?*v8.Object, index: usize, converted: ConvertedValue, value: *v8.Value) bool {
        const list = self.backing_list orelse self.ensureList(isolate, handler orelse return false);
        const len = self.length();
        // Room first, so that the two halves never disagree.
        if (converted == .instance and index == len) self.instances.ensureUnusedCapacity(self.allocator, 1) catch return false;
        if (index < len) self.deleteIndexedValue(context, index);
        if (!self.runSetSteps(isolate, index, converted)) return false;
        if (!v8.v8_Array_Set(list, context, @intCast(index), value)) return false;
        switch (converted) {
            .any => {},
            .instance => |instance| if (index < self.instances.items.len) {
                self.instances.items[index] = instance;
            } else {
                self.instances.appendAssumeCapacity(instance);
            },
        }
        return true;
    }

    /// WebIDL 3.10.9 "set the length" given handler and newLen, after its
    /// steps 1-3 (ToUint32, ToNumber, the RangeError:
    /// v8_ObservableArray_ToLength) gave `uint32_len`.
    fn setTheLength(self: *ObservableArrayState, context: *v8.Context, uint32_len: u32) bool {
        // 4. Let oldLen be handler.[[BackingList]]'s size.
        const old_len = self.length();
        // 5. If uint32Len > oldLen, then return false.
        if (uint32_len > old_len) return false;
        // 6. Let indexToDelete be oldLen - 1.
        // 7. While indexToDelete >= uint32Len: the delete steps for
        //    handler.[[BackingList]][indexToDelete], then the last item
        //    removed - every delete step from the end down, then the list
        //    shortened once (removeFrom).
        if (uint32_len < old_len) {
            self.removeFrom(context, uint32_len);
            self.notifyChanged(context);
        }
        // 8. Return true.
        return true;
    }

    /// WebIDL 3.10.9 "set the indexed value" given handler, P (`index`, an
    /// array index) and V (`value`, BORROWED); `handler` the Proxy's, needed
    /// only while the list is still to be made. Null with an exception
    /// pending (a value that is no T, a set step that threw).
    fn setTheIndexedValue(self: *ObservableArrayState, isolate: *v8.Isolate, context: *v8.Context, handler: ?*v8.Object, index: u32, value: *v8.Value) ?bool {
        // 1. Let oldLen be handler.[[BackingList]]'s size.
        const old_len = self.length();
        // 2. Let index be ! ToUint32(P).
        // 3. If index > oldLen, return false.
        if (index > old_len) return false;
        // 4. Let idlValue be the result of converting V to the type given by
        //    handler.[[Type]].
        const converted = self.convert(isolate, value) orelse return null;
        // 5. If index < oldLen, then perform the algorithm steps given by
        //    handler.[[DeleteAlgorithm]], given handler.[[BackingList]][index]
        //    and index.
        // 6. Perform the algorithm steps given by handler.[[SetAlgorithm]],
        //    given idlValue and index.
        // 7. If index = oldLen, then append idlValue to handler.[[BackingList]].
        // 8. Otherwise, set handler.[[BackingList]][index] to idlValue.
        // (False from the store: a set step's error is pending - or the
        // engine could not store the value, and the trap's undefined answer
        // is a false.)
        if (!self.storeIndexedValue(isolate, context, handler, index, converted, value)) return null;
        self.notifyChanged(context);
        // 9. Return true.
        return true;
    }

    /// The owner's set steps ([[SetAlgorithm]]) for the converted value at
    /// `index`, and the error they returned, not yet thrown: no engine call
    /// may run while an exception is pending, and the setter stores the
    /// values before it first (`throwSetStepsError`).
    fn setSteps(self: *ObservableArrayState, index: usize, converted: ConvertedValue) anyerror!void {
        switch (converted) {
            .any => {},
            .instance => |instance| if (self.hooks) |hooks| if (hooks.set_indexed_value) |set| if (self.liveOwner()) |owner| {
                try set(owner, index, instance);
            },
        }
    }

    /// A set step's error, thrown in the realm: a DOMException of its name
    /// (error.NotAllowedError is a NotAllowedError).
    fn throwSetStepsError(isolate: *v8.Isolate, err: anyerror) void {
        conversions.throwDOMException(isolate, @errorName(err), "The value cannot be set");
    }

    /// The set steps, thrown at once: false with the exception pending.
    fn runSetSteps(self: *ObservableArrayState, isolate: *v8.Isolate, index: usize, converted: ConvertedValue) bool {
        self.setSteps(index, converted) catch |err| {
            throwSetStepsError(isolate, err);
            return false;
        };
        return true;
    }

    /// Whether the owner's hooks read the values of an ObservableArray<any>
    /// (its platform objects, read through the engine): only then do the
    /// setter's delete steps and its `changed` call need a context.
    fn readsAnyValues(self: *const ObservableArrayState) bool {
        return self.element == .any and self.hooks != null and self.liveOwner() != null;
    }

    /// The attribute setter's store (WebIDL 4.5.10.10 step 5.2 for each of
    /// `values`, BORROWED, the values whose set steps ran): the backing list
    /// becomes exactly `values` - its platform objects here and its V8 Array
    /// in one call (v8_ObservableArray_AssignList: the indices written in
    /// place, the length shortened only when the list shrinks), where the
    /// list was emptied and each value stored by an engine call of its own.
    /// `handler` the Proxy's, needed only to make the list.
    fn assignValues(self: *ObservableArrayState, isolate: *v8.Isolate, handler: ?*v8.Object, values: []const JSValue) EngineError!void {
        switch (self.element) {
            .any => {},
            .platform_object => {
                self.instances.ensureTotalCapacity(self.allocator, values.len) catch return EngineError.OutOfMemory;
                self.instances.clearRetainingCapacity();
                for (values) |value| {
                    const instance = conversions.platformObjectOf(@ptrCast(value.handle.ptr)) orelse return EngineError.OperationFailed;
                    self.instances.appendAssumeCapacity(instance);
                }
            },
        }
        if (values.len == 0 and self.backing_list == null) return;
        const list = self.backing_list orelse self.ensureList(isolate, handler orelse return EngineError.OperationFailed);
        // The handles, in order: on the stack for a short list.
        var few: [16]*v8.Value = undefined;
        const handles: []*v8.Value = if (values.len <= few.len) few[0..values.len] else self.allocator.alloc(*v8.Value, values.len) catch return EngineError.OutOfMemory;
        defer if (values.len > few.len) self.allocator.free(handles);
        for (values, handles) |value, *handle| handle.* = @ptrCast(value.handle.ptr);
        if (!v8.v8_ObservableArray_AssignList(list, handles.ptr, @intCast(handles.len))) return EngineError.OperationFailed;
    }

    /// The owner's `changed` hook, with the list's values now. `context`
    /// reads an ObservableArray<any>'s values; null when there is none.
    fn notifyChanged(self: *ObservableArrayState, context: ?*v8.Context) void {
        const hooks = self.hooks orelse return;
        const changed = hooks.changed orelse return;
        const owner = self.liveOwner() orelse return;
        switch (self.element) {
            .platform_object => changed(owner, self.instances.items),
            .any => {
                const c = context orelse return;
                var values: std.ArrayList(*runtime.Instance) = .empty;
                defer values.deinit(self.allocator);
                for (0..self.length()) |index| {
                    const value = self.item(c, index) orelse continue;
                    defer v8.v8_Value_Dispose(value);
                    if (conversions.platformObjectOf(value)) |instance| values.append(self.allocator, instance) catch return;
                }
                changed(owner, values.items);
            },
        }
    }

    /// WebIDL "delete an indexed value": the owner's delete steps for the
    /// value at `index`.
    fn deleteIndexedValue(self: *ObservableArrayState, context: ?*v8.Context, index: usize) void {
        const hooks = self.hooks orelse return;
        const delete = hooks.delete_indexed_value orelse return;
        const owner = self.liveOwner() orelse return;
        switch (self.element) {
            .platform_object => delete(owner, index, self.instances.items[index]),
            .any => {
                const value = self.item(context orelse return, index) orelse return;
                defer v8.v8_Value_Dispose(value);
                const instance = conversions.platformObjectOf(value) orelse return;
                delete(owner, index, instance);
            },
        }
    }
};

/// One agent's live ObservableArray states (instances B2): kept on its agent
/// record (protocol_agents.observableArraysOf), made by its first array, and
/// freed by its end (`destroy`) - whichever kind of agent it is - before its
/// isolate's last collections. Read and written on the agent's own thread
/// only, where V8 also runs the arrays' weak callbacks: no lock.
///
/// It was one map for the process, under a mutex every thread took - and
/// every collected array's weak callback scanned the whole map, every
/// agent's entries, to find its own; only a thread's host agent's end freed
/// what was left (context_manager.deinit), so a worker agent's arrays waited
/// for the collector.
pub const Registry = struct {
    allocator: std.mem.Allocator,
    states: std.AutoHashMapUnmanaged(*ObservableArrayState, void) = .empty,

    pub fn create(allocator: std.mem.Allocator) !*Registry {
        const self = try allocator.create(Registry);
        self.* = .{ .allocator = allocator };
        return self;
    }

    /// The agent's end: every state still alive is freed, its proxy's weak
    /// handle disarmed first so that no collection reaches a freed state.
    /// The agent's isolate is entered.
    pub fn destroy(self: *Registry) void {
        // Disposing each Proxy's Global ends its arm (no finalizer runs for
        // it later); each list's weak handle goes with its state.
        var states = self.states.keyIterator();
        while (states.next()) |state| state.*.destroyWithHandles();
        self.states.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    /// How many of the agent's arrays are alive.
    pub fn count(self: *const Registry) usize {
        return self.states.count();
    }
};

/// How many ObservableArrays of the agent whose isolate this is are alive;
/// 0 for an isolate createAgent did not make. On the agent's thread.
pub fn liveCount(isolate: *v8.Isolate) usize {
    const registry = protocol_agents.observableArraysOf(isolate) orelse return 0;
    return registry.count();
}

/// The Proxy was collected - V8's first pass, where no V8 API may run
/// (ffi.v8_Global_SetWeakFinalizer): only the registry's entry goes, so the
/// agent's end cannot reach the state as well.
fn unlinkCollected(data: ?*anyopaque, _: usize) callconv(.c) void {
    const state: *ObservableArrayState = @ptrCast(@alignCast(data orelse return));
    if (state.registry) |registry| _ = registry.states.remove(state);
    state.registry = null;
}

/// After that collection, at the agent's safe point (never inside V8's
/// collector: ffi.v8_Global_SetWeakFinalizer), V8 API allowed: the list's
/// weak handle, the Proxy's Global, and the state go. The list and its
/// values went with the Proxy, in the engine's heap.
fn finalizeCollected(data: ?*anyopaque, _: usize) callconv(.c) void {
    const state: *ObservableArrayState = @ptrCast(@alignCast(data orelse return));
    state.destroyWithHandles();
}

/// WebIDL 3.10 "create an observable array exotic object" in the realm `ctx`
/// (v8_wrapper.cpp v8_ObservableArray_New: steps 1-22 - an Array target, a
/// null-prototype handler with the eight traps below, the Proxy), with this
/// array's state as every trap's data: [[Type]] (`options.element`) and the
/// owner's [[SetAlgorithm]] and [[DeleteAlgorithm]] (`options.hooks`). Its
/// [[BackingList]] starts empty: the V8 Array of its values is made, and kept
/// by the handler, at the first value stored (`ensureList`).
pub fn create(ctx: Context, options: engine.ObservableArrayOptions) !JSValue {
    const allocator = ctx.allocator;
    const v8_ctx: *v8.Context = ctx.getEngineContextAs(v8.Context) orelse return error.NoContext;
    const isolate = v8.v8_Isolate_GetCurrent() orelse return error.NoIsolate;

    const state = try allocator.create(ObservableArrayState);
    errdefer allocator.destroy(state);
    state.* = ObservableArrayState.init(allocator);
    state.element = options.element;
    state.hooks = options.hooks;
    if (options.owner) |owner| {
        state.owner = owner;
        state.owner_generation = runtime.SlabAllocator.generationOf(owner);
    }

    // The Proxy's Global, handed over below.
    const proxy = v8.v8_ObservableArray_New(v8_ctx, state, &trap_table) orelse return error.OutOfMemory;
    errdefer v8.v8_Object_Dispose(proxy);
    state.proxy = proxy;

    // The agent's: its end frees what the collector has not.
    if (protocol_agents.observableArraysOf(isolate)) |registry| {
        try registry.states.put(registry.allocator, state, {});
        state.registry = registry;
    }

    // The Proxy's collection frees the state (unlinkCollected, then
    // finalizeCollected at the agent's next safe point).
    v8.v8_Global_SetWeakFinalizer(@ptrCast(proxy), @ptrCast(state), unlinkCollected, finalizeCollected);
    return JSValue{ .handle = .{ .ptr = @ptrCast(proxy) } };
}

/// The list's weak arm: nothing to do. It goes in the collection that takes
/// its Proxy, whose finalizer releases this handle with the state.
fn backingListCollected(_: ?*anyopaque, _: usize) callconv(.c) void {}

/// The Engine table's `createObservableArray` (WebIDL "create an observable
/// array exotic object" in `realm`). The object is the engine's: the weak
/// callback frees its state when script can no longer reach it, and the
/// agent's end frees what is left (`Registry.destroy`).
pub fn createObservableArray(realm: Context, options: engine.ObservableArrayOptions) EngineError!JSValue {
    return create(realm, options) catch |err| switch (err) {
        error.OutOfMemory => EngineError.OutOfMemory,
        else => EngineError.OperationFailed,
    };
}

// ============================================================================
// The two choices the browsers split on (golden rule 2; both the user's
// rulings)
// ============================================================================

/// [ruling oarray2-2] (the user, 2026-11-29: spec + majority). get step 5 and set step 4 call the
/// target's [[Get]](P, Receiver) and [[Set]](P, V, Receiver) with the trap's
/// Receiver, as WebIDL 3.10.3 and 3.10.8 say - Firefox
/// (ObservableArrayProxyHandler.cpp: ForwardingProxyHandler::get/set with the
/// receiver) and Safari (JSObservableArray.cpp: a JSArray whose put keeps
/// its PutPropertySlot) do the same. false: the target as receiver, as
/// Blink's TrapGet/TrapSet (v8_target->Get(context, property)) do. With it,
/// an Array.prototype accessor's `this` is the array (or the object reading
/// through it), and a primitive Receiver (Reflect.get(array, P, 1)) is
/// walked by hand (v8_wrapper.cpp ObservableArrayOrdinaryGet; R3, the same
/// ruling).
pub const forward_receiver = true;

/// How defineProperty's step 2 reads descriptorObj (oarray2 R2).
pub const DescriptorFrom = enum {
    /// Its own fields: descriptorObj is FromPropertyDescriptor of the
    /// caller's descriptor (V8's Proxy [[DefineOwnProperty]], ES 10.5.6 step
    /// 7), so its own fields are that descriptor exactly and step 2's "!"
    /// holds - what Firefox and Safari do, neither of which hands the trap an
    /// object.
    own_fields,
    /// ToPropertyDescriptor's [[HasProperty]] reads, as the text says and
    /// Blink does (V8ObjectToPropertyDescriptor): a getter a page put on
    /// Object.prototype as "get" between the caller's conversion and the
    /// trap's makes the trap throw a TypeError ("!" notwithstanding).
    has_property,
};

/// [ruling oarray2-3] (the user, 2026-11-29): the descriptor object's own
/// fields - the caller's descriptor, as Firefox and Safari read it, which
/// keeps 3.10.1 step 2's "!" true; Chrome's [[HasProperty]] re-read and its
/// TypeError are not followed. So
/// css/cssom/adoptedstylesheets-observablearray.html "defineProperty should
/// reject accessors that become non-callable during descriptor conversion"
/// fails here as in Firefox 161 and Safari 27.2; Chrome 158 passes it
/// (wpt.fyi, 2026-11-29). The subtest asserts a throw from a "!" step.
pub const descriptor_from: DescriptorFrom = .own_fields;

// ============================================================================
// The traps (WebIDL 3.10.1-3.10.8)
// ============================================================================
//
// Each trap is a native function V8 calls with (target, P, ...) and the
// handler as its this value; its data is this array's state (step 1 of each:
// "Let handler be the this value" - the handler's slots are the state).
// Every argument is read in place (v8_ObservableArray_Key, the Target*
// helpers): a trap makes no handle for its target, key or data. A value a
// trap stores is read with info.get - an owned Global, released - and a
// result it makes is set into the return slot.

/// The traps, in the order v8_ObservableArray_New takes them.
const trap_table = [8]v8.FunctionCallback{
    definePropertyTrap,
    deletePropertyTrap,
    getTrap,
    getOwnPropertyDescriptorTrap,
    hasTrap,
    ownKeysTrap,
    preventExtensionsTrap,
    setTrap,
};

/// What a trap's P is: "length", an array index (WebIDL 3.9.7 - a canonical
/// numeric string below 2^32 - 1, read in v8_wrapper.cpp
/// ObservableArrayKeyOf), or anything else (a Symbol, any other String).
const Key = union(enum) {
    other,
    index: u32,
    length,

    fn of(info: *const v8.FunctionCallbackInfo) Key {
        var index: u32 = 0;
        return switch (v8.v8_ObservableArray_Key(info, 1, &index)) {
            1 => .{ .index = index },
            2 => .length,
            else => .other,
        };
    }
};

/// The array's state, from the trap's data (no handle).
fn stateOfTrap(info: *const v8.FunctionCallbackInfo) ?*ObservableArrayState {
    const state = v8.v8_ObservableArray_State(info) orelse return null;
    return @ptrCast(@alignCast(state));
}

/// The trap's result is undefined; no handle is made for it.
fn returnUndefined(info: *const v8.FunctionCallbackInfo) void {
    v8.FunctionCallbackInfo.v8_FunctionCallbackInfo_SetReturnValueGlobal(info, null);
}

fn returnBoolean(info: *const v8.FunctionCallbackInfo, value: bool) void {
    v8.FunctionCallbackInfo.v8_FunctionCallbackInfo_SetReturnValueBool(info, value);
}

/// The size of the backing list as the u32 every index is (an index is
/// below 2^32 - 1, so the size is at most 2^32 - 1).
fn sizeOf(state: *const ObservableArrayState) u32 {
    return @intCast(state.length());
}

/// The realm's context, for a step that changes the backing list; OWNED.
fn currentContext(info: *const v8.FunctionCallbackInfo) ?*v8.Context {
    return v8.v8_Isolate_GetCurrentContext(info.getIsolate());
}

/// WebIDL 3.10.1 defineProperty, given O, P and descriptorObj.
fn definePropertyTrap(info: *const v8.FunctionCallbackInfo) callconv(.c) void {
    // 1. Let handler be the this value.
    const state = stateOfTrap(info) orelse return returnBoolean(info, false);
    const key = Key.of(info);
    // 2. Let descriptor be ! ToPropertyDescriptor(descriptorObj) - and, for
    //    a P that is neither "length" nor an array index, step 5 (5. Return
    //    ? O.[[DefineOwnProperty]](P, descriptor)), both in
    //    v8_ObservableArray_DefineProperty.
    const key_kind: c_int = switch (key) {
        .other => 0,
        .index => 1,
        .length => 2,
    };
    var descriptor: v8.ObservableArrayDescriptor = .{};
    switch (v8.v8_ObservableArray_DefineProperty(info, key_kind, descriptor_from == .own_fields, &descriptor)) {
        // An exception is pending.
        0 => return,
        // Step 5 answered.
        2 => return,
        else => {},
    }
    defer if (descriptor.value) |value| v8.v8_Value_Dispose(value);
    switch (key) {
        .other => invariant.fail(@src(), "the key is an index or length here"),
        // 3. If P is "length", then:
        .length => {
            // 1. If IsAccessorDescriptor(descriptor) is true, then return false.
            if (descriptor.is_accessor) return returnBoolean(info, false);
            // 2. If descriptor.[[Configurable]] is present and has the value true, then return false.
            if (descriptor.has_configurable and descriptor.configurable) return returnBoolean(info, false);
            // 3. If descriptor.[[Enumerable]] is present and has the value true, then return false.
            if (descriptor.has_enumerable and descriptor.enumerable) return returnBoolean(info, false);
            // 4. If descriptor.[[Writable]] is present and has the value false, then return false.
            if (descriptor.has_writable and !descriptor.writable) return returnBoolean(info, false);
            // 5. If descriptor.[[Value]] is present, then return the result of
            //    setting the length given handler and descriptor.[[Value]].
            //    (Blink sets the length even with no [[Value]], from
            //    undefined - a RangeError; Firefox, Safari and the steps return
            //    true.)
            if (descriptor.value) |value| {
                var new_len: u32 = 0;
                if (!v8.v8_ObservableArray_ToLength(info, -1, value, &new_len)) return;
                const context = currentContext(info) orelse return;
                defer v8.v8_Context_Dispose(context);
                return returnBoolean(info, state.setTheLength(context, new_len));
            }
            // 6. Return true.
            return returnBoolean(info, true);
        },
        // 4. If P is an array index, then:
        .index => |index| {
            // 1. If IsAccessorDescriptor(descriptor) is true, then return false.
            if (descriptor.is_accessor) return returnBoolean(info, false);
            // 2. If descriptor.[[Configurable]] is present and has the value false, then return false.
            if (descriptor.has_configurable and !descriptor.configurable) return returnBoolean(info, false);
            // 3. If descriptor.[[Enumerable]] is present and has the value false, then return false.
            if (descriptor.has_enumerable and !descriptor.enumerable) return returnBoolean(info, false);
            // 4. If descriptor.[[Writable]] is present and has the value false, then return false.
            if (descriptor.has_writable and !descriptor.writable) return returnBoolean(info, false);
            // 5. If descriptor.[[Value]] is present, then return the result of
            //    setting the indexed value given handler, P, and
            //    descriptor.[[Value]]. (Blink sets it even with no [[Value]],
            //    converting undefined - a TypeError for an interface type;
            //    Firefox, Safari and the steps return true.)
            if (descriptor.value) |value| {
                const result = setIndexedValueInTrap(info, state, index, value) orelse return;
                return returnBoolean(info, result);
            }
            // 6. Return true.
            return returnBoolean(info, true);
        },
    }
}

/// WebIDL 3.10.2 deleteProperty, given O and P.
fn deletePropertyTrap(info: *const v8.FunctionCallbackInfo) callconv(.c) void {
    // 1. Let handler be the this value.
    const state = stateOfTrap(info) orelse return returnBoolean(info, false);
    switch (Key.of(info)) {
        // 2. If P is "length", then return false.
        .length => return returnBoolean(info, false),
        // 3. If P is an array index, then:
        .index => |index| {
            // 1. Let oldLen be handler.[[BackingList]]'s size.
            const old_len = sizeOf(state);
            // 2. Let index be ! ToUint32(P).
            // 3. If index != oldLen - 1, then return false.
            if (old_len == 0 or index != old_len - 1) return returnBoolean(info, false);
            // 4. Perform the algorithm steps given by handler.[[DeleteAlgorithm]],
            //    given handler.[[BackingList]][index] and index.
            // 5. Remove the last item from handler.[[BackingList]].
            const context = currentContext(info) orelse return;
            defer v8.v8_Context_Dispose(context);
            state.removeFrom(context, index);
            state.notifyChanged(context);
            // 6. Return true.
            return returnBoolean(info, true);
        },
        // 4. Return ? O.[[Delete]](P).
        .other => v8.v8_ObservableArray_TargetDelete(info),
    }
}

/// WebIDL 3.10.3 get, given O, P, and Receiver.
fn getTrap(info: *const v8.FunctionCallbackInfo) callconv(.c) void {
    // 1. Let handler be the this value.
    const state = stateOfTrap(info) orelse return returnUndefined(info);
    // 2. Let length be handler.[[BackingList]]'s size.
    const length = sizeOf(state);
    switch (Key.of(info)) {
        // 3. If P is "length", then return length.
        .length => v8.FunctionCallbackInfo.v8_FunctionCallbackInfo_SetReturnValueUint32(info, length),
        // 4. If P is an array index, then:
        .index => |index| {
            // 1. Let index be ! ToUint32(P).
            // 2. If index >= length, then return undefined.
            if (index >= length) return returnUndefined(info);
            // 3. Let jsValue be the result of converting
            //    handler.[[BackingList]][index] to a JavaScript value.
            // 4. Assert: the above step never throws an exception.
            // 5. Return jsValue.
            // Straight from the list into the return slot: no handle made.
            const list = state.backing_list orelse return returnUndefined(info);
            v8.FunctionCallbackInfo.v8_FunctionCallbackInfo_SetReturnValueArrayElement(info, list, index);
        },
        // 5. Return ? O.[[Get]](P, Receiver).
        .other => v8.v8_ObservableArray_TargetGet(info, forward_receiver),
    }
}

/// WebIDL 3.10.4 getOwnPropertyDescriptor, given O and P.
fn getOwnPropertyDescriptorTrap(info: *const v8.FunctionCallbackInfo) callconv(.c) void {
    // 1. Let handler be the this value.
    const state = stateOfTrap(info) orelse return returnUndefined(info);
    // 2. Let length be handler.[[BackingList]]'s size.
    const length = sizeOf(state);
    switch (Key.of(info)) {
        // 3. If P is "length", then return ! FromPropertyDescriptor(
        //    PropertyDescriptor{[[Configurable]]: false, [[Enumerable]]:
        //    false, [[Writable]]: true, [[Value]]: length }).
        .length => v8.v8_ObservableArray_ReturnLengthDescriptor(info, length),
        // 4. If P is an array index, then
        .index => |index| {
            // 1. Let index be ! ToUint32(P).
            // 2. If index >= length, then return undefined.
            if (index >= length) return returnUndefined(info);
            // 3. Let jsValue be the result of converting
            //    handler.[[BackingList]][index] to a JavaScript value.
            // 4. Assert: the above step never throws an exception.
            // 5. Return FromPropertyDescriptor(PropertyDescriptor{
            //    [[Configurable]]: true, [[Enumerable]]: true, [[Writable]]:
            //    true, [[Value]]: jsValue }).
            const list = state.backing_list orelse return returnUndefined(info);
            v8.v8_ObservableArray_ReturnElementDescriptor(info, list, index);
        },
        // 5. Return FromPropertyDescriptor(? O.[[GetOwnProperty]](P)).
        .other => v8.v8_ObservableArray_TargetGetOwnPropertyDescriptor(info),
    }
}

/// WebIDL 3.10.5 has, given O and P.
fn hasTrap(info: *const v8.FunctionCallbackInfo) callconv(.c) void {
    // 1. Let handler be the this value.
    const state = stateOfTrap(info) orelse return returnBoolean(info, false);
    switch (Key.of(info)) {
        // 2. If P is "length", then return true.
        .length => returnBoolean(info, true),
        // 3. If P is an array index, then:
        //    1. Let index be ! ToUint32(P).
        //    2. If index < handler.[[BackingList]]'s size, then return true.
        //    3. Return false.
        .index => |index| returnBoolean(info, index < sizeOf(state)),
        // 4. Return ? O.[[HasProperty]](P).
        .other => v8.v8_ObservableArray_TargetHas(info),
    }
}

/// WebIDL 3.10.6 ownKeys, given O.
fn ownKeysTrap(info: *const v8.FunctionCallbackInfo) callconv(.c) void {
    // 1. Let handler be the this value.
    const state = stateOfTrap(info) orelse return;
    // 2. Let length be handler.[[BackingList]]'s size.
    // 3-7. The strings of 0 to length - 1, then ! O.[[OwnPropertyKeys]](),
    //      as one Array (v8_ObservableArray_ReturnOwnKeys).
    v8.v8_ObservableArray_ReturnOwnKeys(info, sizeOf(state));
}

/// WebIDL 3.10.7 preventExtensions: "1. Return false." The array stays
/// extensible, so its indices can always be reported (Chrome and Firefox
/// agree; Safari's JSObservableArray lets Object.preventExtensions succeed).
fn preventExtensionsTrap(info: *const v8.FunctionCallbackInfo) callconv(.c) void {
    returnBoolean(info, false);
}

/// WebIDL 3.10.8 set, given O, P, V, and Receiver.
fn setTrap(info: *const v8.FunctionCallbackInfo) callconv(.c) void {
    // 1. Let handler be the this value.
    const state = stateOfTrap(info) orelse return returnBoolean(info, false);
    switch (Key.of(info)) {
        // 2. If P is "length", then return the result of setting the length
        //    given handler and V.
        .length => {
            var new_len: u32 = 0;
            if (!v8.v8_ObservableArray_ToLength(info, 2, null, &new_len)) return;
            const context = currentContext(info) orelse return;
            defer v8.v8_Context_Dispose(context);
            returnBoolean(info, state.setTheLength(context, new_len));
        },
        // 3. If P is an array index, then return the result of setting the
        //    indexed value given handler, P, and V.
        .index => |index| {
            if (info.length() < 3) return returnBoolean(info, false);
            // The value is the list's once stored (in the engine's heap): the
            // handle is released on every path.
            const value = info.get(2);
            defer v8.v8_Value_Dispose(value);
            const result = setIndexedValueInTrap(info, state, index, value) orelse return;
            returnBoolean(info, result);
        },
        // 4. Return ? O.[[Set]](P, V, Receiver).
        .other => v8.v8_ObservableArray_TargetSet(info, forward_receiver),
    }
}

/// "Set the indexed value" from a trap (the set trap's step 3,
/// defineProperty's 4.5): its handler - the trap's this value - keeps the
/// list, made at the first value stored. Null with an exception pending.
fn setIndexedValueInTrap(info: *const v8.FunctionCallbackInfo, state: *ObservableArrayState, index: u32, value: *v8.Value) ?bool {
    const isolate = info.getIsolate();
    const context = currentContext(info) orelse return null;
    defer v8.v8_Context_Dispose(context);
    const handler: ?*v8.Object = if (state.backing_list == null) info.getThis() else null;
    defer if (handler) |h| v8.v8_Object_Dispose(h);
    return state.setTheIndexedValue(isolate, context, handler, index, value);
}

/// The state of the observable array whose Proxy `array` is.
fn stateOf(array: JSValue) ?*ObservableArrayState {
    const handle = switch (array) {
        .handle => |h| h.ptr,
        else => return null,
    };
    const isolate = v8.v8_Isolate_GetCurrent() orelse return null;
    const registry = protocol_agents.observableArraysOf(isolate) orelse return null;
    // A holder's handle is a Global of its own for the same Proxy: compared
    // by identity, not by address.
    var it = registry.states.keyIterator();
    while (it.next()) |state| {
        const proxy = state.*.proxy orelse continue;
        if (@intFromPtr(proxy) == @intFromPtr(handle) or v8.v8_Value_StrictEquals(@ptrCast(proxy), @ptrCast(handle))) return state.*;
    }
    return null;
}

/// engine.observableArrayItems: the backing list's platform objects.
pub fn observableArrayItems(array: JSValue, allocator: std.mem.Allocator, out: *std.ArrayList(*runtime.Instance)) EngineError!void {
    const state = stateOf(array) orelse return EngineError.OperationFailed;
    switch (state.element) {
        .platform_object => out.appendSlice(allocator, state.instances.items) catch return EngineError.OutOfMemory,
        .any => {
            // No list yet: no values.
            const context = state.listContext() orelse return;
            defer v8.v8_Context_Dispose(context);
            for (0..state.length()) |index| {
                const value = state.item(context, index) orelse continue;
                defer v8.v8_Value_Dispose(value);
                // The platform object outlives the handle: the list keeps
                // its wrapper.
                if (conversions.platformObjectOf(value)) |instance| {
                    out.append(allocator, instance) catch return EngineError.OutOfMemory;
                }
            }
        },
    }
}

/// engine.replaceObservableArrayItems: WebIDL's attribute setter steps for an
/// attribute of observable array type with type argument T (4.5.10.10), given
/// `values`, V converted to sequence<object> by the binding.
pub fn replaceObservableArrayItems(array: JSValue, values: []const JSValue) EngineError!void {
    const state = stateOf(array) orelse return EngineError.OperationFailed;
    const isolate = v8.v8_Isolate_GetCurrent() orelse return EngineError.NoEngine;
    // 1. Let newValues be the result of converting V to an IDL value of type
    //    sequence<T>: each value converted to T now, before the backing list
    //    changes - a value that is no T throws with the list as it was
    //    (Blink's PerformAttributeSet converts the whole sequence first too;
    //    the list used to be emptied, and the values before it stored, first).
    for (values) |value| {
        const handle = switch (value) {
            .handle => |h| h.ptr,
            else => return EngineError.TypeError,
        };
        _ = state.convert(isolate, @ptrCast(handle)) orelse return EngineError.ExceptionPending;
    }
    // 2. Let oa be idlObject's attribute's backing observable array exotic
    //    object. (A context only for hooks that read an ObservableArray<any>'s
    //    values: the list's own realm once it has a list, else the realm
    //    script runs in.)
    const context: ?*v8.Context = if (state.readsAnyValues()) state.listContext() orelse v8.v8_Isolate_GetCurrentContext(isolate) else null;
    defer if (context) |c| v8.v8_Context_Dispose(c);
    defer state.notifyChanged(context);
    // 3. Set the length of oa.[[ProxyHandler]] to 0: each value's delete
    //    steps, from the last ("set the length" step 7); the list itself is
    //    written once, below.
    var index = state.length();
    while (index > 0) {
        index -= 1;
        state.deleteIndexedValue(context, index);
    }
    // 4. Let i be 0.
    // 5. While i < newValues's size:
    //    1. Perform the algorithm steps given by
    //       oa.[[ProxyHandler]].[[SetAlgorithm]], given newValues[i] and i.
    //    2. Append newValues[i] to oa.[[ProxyHandler]].[[BackingList]].
    // A set step's error stops there and throws, the values before it
    // appended. The set steps run no script, so the appends are made after
    // them, as one store (assignValues) - the list ends the same - and the
    // error is thrown after the store: no engine call runs with an exception
    // pending (an API store made then lost the NotAllowedError).
    var kept: usize = 0;
    var set_error: ?anyerror = null;
    for (values) |value| {
        // Converted in step 1: this cannot fail.
        const converted = state.convert(isolate, @ptrCast(value.handle.ptr)) orelse return EngineError.ExceptionPending;
        state.setSteps(kept, converted) catch |err| {
            set_error = err;
            break;
        };
        kept += 1;
    }
    // The handler keeps the list: needed only to make it.
    const handler: ?*v8.Value = if (state.backing_list == null and kept > 0) blk: {
        const proxy = state.proxy orelse return EngineError.OperationFailed;
        break :blk v8.v8_Proxy_GetHandler(proxy) orelse return EngineError.OperationFailed;
    } else null;
    defer if (handler) |h| v8.v8_Value_Dispose(h);
    try state.assignValues(isolate, @ptrCast(handler), values[0..kept]);
    if (set_error) |err| {
        ObservableArrayState.throwSetStepsError(isolate, err);
        return EngineError.ExceptionPending;
    }
    // 6. Return undefined.
}
