//! Entering a realm, and handing a runtime.JSValue to V8 - shared by the
//! runtime-impls lane's adapter files (value_construction.zig,
//! webidl_conversions_numeric.zig).
//!
//! A realm is entered as engine.zig's realm operations enter one: its agent
//! (isolate) when it is not the current one, then a HandleScope with its
//! context entered.

const runtime = @import("runtime");
const EngineError = runtime.EngineError;
const JSValue = runtime.JSValue;

const ffi = @import("ffi.zig");
const js_scope = @import("js_scope.zig");
const conversions = @import("conversions.zig");

/// A realm entered, until `leave`.
pub const Entered = struct {
    isolate: *ffi.Isolate,
    entered_isolate: bool,
    scope: js_scope.JsScope,

    pub fn context(self: Entered) *ffi.Context {
        return self.scope.context;
    }

    pub fn leave(self: Entered) void {
        self.scope.deinit();
        if (self.entered_isolate) ffi.v8_Isolate_Exit(self.isolate);
    }
};

/// The agent `realm` belongs to: the isolate recorded on it (a worker realm on
/// this thread needs that), else the current one.
pub fn agentOf(realm: runtime.Context) ?*ffi.Isolate {
    // The agent the context manager recorded when it registered the realm
    // (ContextData.agent) - which a realm with no Realm record has too. The
    // current isolate is right only for a realm of the current agent: for
    // another agent's it put a handle scope of the wrong isolate around
    // that agent's context.
    if (realm.agent) |agent| return @ptrCast(@alignCast(agent));
    if (realm.realm) |r| {
        if (r.agent) |agent| return @ptrCast(@alignCast(agent));
    }
    return ffi.v8_Isolate_GetCurrent();
}

pub fn enter(realm: runtime.Context) EngineError!Entered {
    const engine_ctx = realm.engine_ctx orelse return EngineError.OperationFailed;
    const context: *ffi.Context = @ptrCast(@alignCast(engine_ctx));
    const isolate = agentOf(realm) orelse return EngineError.OperationFailed;
    const entered = try enterContext(isolate, context);
    // A Window realm of the agent whose cached `document` could not be
    // pointed at its Document (memory ran out in Window.setDocument; lane
    // docfast1) is pointed again before script runs: three loads otherwise
    // (the realm's cache, its agent's live caches - a field of the agent's
    // record - and the record's count).
    if (realm.getV8WrapperCacheStorage()) |storage| {
        const cache: *@import("wrapper_cache.zig").WrapperCache = @ptrCast(@alignCast(storage));
        if (cache.peers) |peers| {
            const record: *@import("protocol_agents.zig").AgentRecord = @fieldParentPtr("caches", peers);
            if (record.stale_document_caches != 0) @import("protocol_realms.zig").refreshStaleDocuments(record);
        }
    }
    return entered;
}

/// Enter `context`, a context of `isolate`'s: the isolate first when it is
/// not the current one, then a HandleScope with the context entered - for a
/// holder that records an isolate and a context but no realm (a promise
/// capability). Never the current isolate in its place: no realm keeps its
/// agent entered between calls (every Window realm is entered per call, lane
/// bfh1), so on a thread with a second agent the current isolate may be the
/// other one ([ruling bfh1-4]).
pub fn enterContext(isolate: *ffi.Isolate, context: *ffi.Context) EngineError!Entered {
    const entered_isolate = ffi.v8_Isolate_GetCurrent() != isolate;
    if (entered_isolate) ffi.v8_Isolate_Enter(isolate);
    const scope = js_scope.JsScope.initFromV8Context(context) orelse {
        if (entered_isolate) ffi.v8_Isolate_Exit(isolate);
        return EngineError.OperationFailed;
    };
    return .{ .isolate = isolate, .entered_isolate = entered_isolate, .scope = scope };
}

/// `value` as a V8 value (a Global), and whether it was made for this call. A
/// handle and an instance's wrapper are borrowed as they are; anything else is
/// a new value `release` disposes.
pub const EngineValue = struct {
    ptr: *ffi.Value,
    made: bool,

    pub fn of(isolate: *ffi.Isolate, context: *ffi.Context, value: JSValue) EngineError!EngineValue {
        const ptr = conversions.toV8Value(JSValue, isolate, context, value) catch
            return EngineError.OperationFailed;
        return .{ .ptr = ptr, .made = switch (value) {
            .handle, .instance => false,
            else => true,
        } };
    }

    pub fn release(self: EngineValue) void {
        if (self.made) ffi.v8_Value_Dispose(self.ptr);
    }
};

/// A persistent handle the caller owns, as a JSValue.
pub fn owned(ptr: *anyopaque) JSValue {
    return .{ .handle = .{ .ptr = ptr } };
}
