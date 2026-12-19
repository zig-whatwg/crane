//! The engine protocol's modules on V8 (design 4.3, [module_scripts]): the
//! ECMAScript Module Record operations - ParseModule, a JSON module's
//! record, [[RequestedModules]], Link(), Evaluate() - and the host hooks that
//! reach modules: HostLoadImportedModule for import() (finished by
//! FinishLoadingImportedModule) and HostGetImportMetaProperties.
//!
//! HTML keeps the module map and fetches the graph; the engine keeps the
//! records. V8 names a module only by its object, so each record the adapter
//! hands out is registered here by the module's identity hash, for the
//! callbacks that are handed a module - a Link's referrer, import.meta - to
//! find the host's record for it.
//!
//! protocol.zig forwards these operations here; protocol_agents.zig installs
//! the hooks on each agent that has them.

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");

const ffi = @import("ffi.zig");
const realm_entry = @import("realm_entry.zig");
const context_manager = @import("context_manager.zig");
const support = @import("protocol_support.zig");
const protocol_values = @import("protocol_values.zig");
const protocol_agents = @import("protocol_agents.zig");

const Context = engine.Context;
const JSValue = engine.JSValue;
const Owned = engine.Owned;
const Error = engine.Error;
const Allocator = std.mem.Allocator;

// ============================================================================
// Module Records
// ============================================================================

/// The adapter's Module Record: the host's `*engine.ModuleRecord`.
const Record = struct {
    allocator: std.mem.Allocator,
    /// The module, OWNED.
    module: *ffi.Module,
    /// The realm it was parsed in: its [[Realm]].
    realm: Context,
    /// [[HostDefined]]: the host's module script.
    host_defined: ?*anyopaque,
    identity_hash: c_int,
    /// Its agent's isolate: the agent whose `Records` it is on.
    isolate: *ffi.Isolate,
    /// Its realm was detached (`weakenRealmRecords`), or the host let it go
    /// while its module may live on (`orphan`): `module` is a weak handle
    /// from then on, and reads empty once the collector took it.
    weak: bool = false,
    /// The URL a JavaScript module was parsed with (ParseModule's), OWNED:
    /// HTML's module script's base URL - createJavaScriptModuleScript hands
    /// the one string to both - which import.meta.url serializes once the
    /// host's script is gone (`onImportMetaUrl`). Null for a JSON or
    /// synthetic module, which has no import.meta.
    url: ?[]u8 = null,
    /// The host released it while its module may still be reached
    /// (`orphan`): the adapter's own, freed when its module is collected
    /// (`moduleCollected`) or with its agent (`endAgent`).
    orphaned: bool = false,
};

fn recordOf(record: *engine.ModuleRecord) *Record {
    return @ptrCast(@alignCast(record));
}

/// The record's module - null once the collector took a weak one (its realm
/// detached and nothing reached the module any more), when no operation can
/// use it: whatever asks for it fails as it would in an ended realm.
fn liveModule(r: *const Record) ?*ffi.Module {
    if (r.weak and ffi.v8_Global_IsEmpty(@ptrCast(r.module))) return null;
    return r.module;
}

/// A Window realm is detached (protocol_realms.detach: HTML "destroy a child
/// navigable", or "destroy a document" for one a navigation replaced): its
/// module scripts' records stop being roots. A SourceTextModule keeps its
/// module environment, whose chain ends in the realm's native context, so a
/// strong record kept the realm - and everything its module scope names, a
/// popup's WindowProxy, an opener's streams - for as long as its document's
/// module map lived, and the map lives with the realm: neither could go
/// (tools/wpt_handle_leaks_baseline.txt held five such files, lane rc10).
///
/// Each record of the realm goes weak, as the realm's intrinsics and tagged
/// handles do at the same step: the module lives exactly as long as script
/// reaches it - one of its functions, its namespace, an importer - and its
/// record, import.meta included, answers while it does. Blink lets a
/// detached context's module map go at the same moment: LocalWindowProxy::
/// DisposeContext calls ScriptState::DisposePerContextData, and the context's
/// Modulator - its module map - is held only in that V8PerContextData
/// (Modulator::From/SetModulator, kPerContextDataKey "Modulator"), while a
/// ModuleScript keeps its v8::Module as a TraceWrapperV8Reference<v8::Data>
/// record_, never a root (Chromium 3ce178b971b5, main of 2026-11-27:
/// third_party/blink/renderer/bindings/core/v8/local_window_proxy.cc,
/// core/script/modulator.cc, core/script/module_script.h). Unlike Blink, whose
/// Modulator::From answers null from then on, the module map is kept: only an
/// operation that needs a record the collector took fails (`liveModule`), as
/// it would in an ended realm - a document that is not fully active fetches
/// nothing anyway.
pub fn weakenRealmRecords(isolate: *ffi.Isolate, realm: Context) void {
    const records = protocol_agents.modulesOf(isolate) orelse return;
    var lists = records.map.valueIterator();
    while (lists.next()) |list| {
        for (list.items) |r| {
            if (r.realm == realm) weaken(r);
        }
    }
}

fn weaken(r: *Record) void {
    if (r.weak) return;
    r.weak = true;
    // A finalizer arm (v8_Global_SetWeakFinalizer): V8's first pass resets
    // the handle (v8_wrapper.cpp WeakCallbackWrapper - V8's Reset
    // obligation is the wrapper's there), and `moduleCollected` runs at the
    // agent's next safe point. Disposing the handle first - the host's
    // release, an orphan's end - ends the arm with it and cancels the
    // finalizer (releaseWeakArm, the handle not surviving: docs/lessons/
    // architecture-whoever-ends-a-weak-arm-inherits-v8-s-reset.md).
    ffi.v8_Global_SetWeakFinalizer(@ptrCast(r.module), r, null, moduleCollected);
}

/// The collector took a weak record's module; this is its agent's safe
/// point after the collection, where engine work is allowed. The handle
/// reads empty. A record the host still holds stays its host's to release;
/// an orphan - the host let it go - is the adapter's, and goes now.
fn moduleCollected(data: ?*anyopaque, _: usize) callconv(.c) void {
    const r: *Record = @ptrCast(@alignCast(data orelse return));
    if (!r.orphaned) return;
    if (protocol_agents.modulesOf(r.isolate)) |records| records.forgetOrphan(r);
    freeRecord(r);
}

/// One agent's module records alive, by their module's identity hash (which
/// V8 does not promise unique: a collision is told apart with Equals): a
/// field of its record (protocol_agents.AgentRecord.modules), as modules
/// belong to an agent. It was a `threadlocal`, every agent's on the thread
/// in one map. Its storage goes with its last record, and with its agent
/// (`endAgent`). The orphans - records the host let go while their module
/// may live on (`orphan`) - are the adapter's: off the map, listed apart,
/// and found after the host's records (`find`).
pub const Records = struct {
    /// The host's records.
    // tombstones: freed (clearAndFree) with its last record, which each page's end brings (its module map releases every record), and with its agent
    map: std.AutoHashMapUnmanaged(c_int, std.ArrayListUnmanaged(*Record)) = .empty,
    /// The orphans, in no order: each freed by its module's collection
    /// (`moduleCollected`) or by the agent's end.
    orphans: std.ArrayListUnmanaged(*Record) = .empty,

    pub const empty: Records = .{};

    /// The host's records, a list per identity hash.
    pub fn valueIterator(self: *const Records) std.AutoHashMapUnmanaged(c_int, std.ArrayListUnmanaged(*Record)).ValueIterator {
        return self.map.valueIterator();
    }

    /// `r` is an orphan no more (its module was collected).
    fn forgetOrphan(self: *Records, r: *Record) void {
        for (self.orphans.items, 0..) |o, i| {
            if (o != r) continue;
            _ = self.orphans.swapRemove(i);
            break;
        }
        if (self.orphans.items.len == 0) self.orphans.clearAndFree(r.allocator);
    }

    /// How many records the agent keeps - the host's and the orphans - for
    /// the tests that a record goes with its module.
    pub fn count(self: *const Records) usize {
        var n: usize = self.orphans.items.len;
        var lists = self.map.valueIterator();
        while (lists.next()) |list| n += list.items.len;
        return n;
    }
};

fn register(record: *Record) Error!void {
    // Every record is parsed in a realm, and every realm is an agent's.
    const records = protocol_agents.modulesOf(record.isolate) orelse return error.OperationFailed;
    const entry = records.map.getOrPut(record.allocator, record.identity_hash) catch return error.OutOfMemory;
    if (!entry.found_existing) entry.value_ptr.* = .empty;
    entry.value_ptr.append(record.allocator, record) catch return error.OutOfMemory;
}

fn unregister(record: *Record) void {
    const records = protocol_agents.modulesOf(record.isolate) orelse return;
    const list = records.map.getPtr(record.identity_hash) orelse return;
    for (list.items, 0..) |r, i| {
        if (r == record) {
            _ = list.swapRemove(i);
            break;
        }
    }
    if (list.items.len == 0) {
        list.deinit(record.allocator);
        _ = records.map.remove(record.identity_hash);
    }
    // The map's own memory goes with its last record.
    if (records.map.count() == 0) records.map.clearAndFree(record.allocator);
}

/// The agent's end, once its realms have ended (protocol_agents.removeAgent),
/// its isolate still alive: its orphans go - their handles disposed, which
/// ends their arms and cancels a finalizer still queued - and the map's
/// storage with them. A record still on it is the host's to release.
pub fn endAgent(records: *Records, allocator: std.mem.Allocator) void {
    const orphans = records.orphans;
    records.orphans = .empty;
    for (orphans.items) |r| freeRecord(r);
    var owned = orphans;
    owned.deinit(allocator);
    var lists = records.map.valueIterator();
    while (lists.next()) |list| list.deinit(allocator);
    records.map.deinit(allocator);
    records.* = .empty;
}

/// The record whose module `module` is (a handle V8 lent a callback), of the
/// agent whose isolate this is.
fn find(isolate: *ffi.Isolate, module: *ffi.Module, identity_hash: c_int) ?*Record {
    const records = protocol_agents.modulesOf(isolate) orelse return null;
    if (records.map.get(identity_hash)) |list| {
        for (list.items) |r| {
            const live = liveModule(r) orelse continue;
            if (ffi.v8_Module_Equals(live, module)) return r;
        }
    }
    // An orphan: rare, and only import.meta asks for one.
    for (records.orphans.items) |r| {
        if (r.identity_hash != identity_hash) continue;
        const live = liveModule(r) orelse continue;
        if (ffi.v8_Module_Equals(live, module)) return r;
    }
    return null;
}

/// `url`: a JavaScript module's (ParseModule's), kept for import.meta; null
/// for a module that has no import.meta.
fn newRecord(isolate: *ffi.Isolate, module: *ffi.Module, realm: Context, host_defined: ?*anyopaque, url: ?[]const u8) Error!*engine.ModuleRecord {
    const alloc = protocol_agents.allocatorOf(isolate);
    const record = alloc.create(Record) catch return error.OutOfMemory;
    errdefer alloc.destroy(record);
    const owned_url: ?[]u8 = if (url) |u| alloc.dupe(u8, u) catch return error.OutOfMemory else null;
    errdefer if (owned_url) |u| alloc.free(u);
    record.* = .{
        .allocator = alloc,
        .module = module,
        .realm = realm,
        .host_defined = host_defined,
        .identity_hash = ffi.v8_Module_GetIdentityHash(module),
        .isolate = isolate,
        .url = owned_url,
    };
    try register(record);
    // A record made in a realm detached already is no root from the start.
    if (@import("protocol_realms.zig").isDetached(realm)) weaken(record);
    return @ptrCast(record);
}

/// The parse error V8 caught, OWNED.
fn caughtError(info: ?*ffi.V8ErrorInfo) Error!Owned {
    const caught = info orelse return error.OperationFailed;
    const exception = caught.exception orelse return error.OperationFailed;
    return support.owned(ffi.v8_Global_Clone(exception) orelse return error.OperationFailed);
}

/// ECMAScript ParseModule(sourceText, realm, hostDefined), as HTML "create a
/// JavaScript module script" uses it: the record, or the SyntaxError that is
/// the script's parse error. The module's ScriptOrigin carries `host_defined`,
/// so that an import() in it names the module as its referrer, and `start`'s
/// offsets, so that what an inline module script throws is reported in its
/// document's lines.
pub fn parseModule(realm: Context, source: []const u8, start: engine.SourcePosition, url: []const u8, host_defined: ?*anyopaque) Error!engine.ParseResult {
    const entered = try support.enter(realm);
    defer entered.leave();
    const isolate = entered.isolate;

    const text = try support.newString(isolate, source);
    defer ffi.v8_String_Dispose(text);
    var name: ?*ffi.String = null;
    defer if (name) |n| ffi.v8_String_Dispose(n);
    if (url.len > 0) name = try support.newString(isolate, url);

    const offsets = @import("protocol_scripts.zig").originOffsets(start);
    const compiled = ffi.v8_Module_CompileWithHostDefined_Safe(entered.context(), text, name, offsets.line, offsets.column, host_defined);
    defer ffi.v8_FreeModuleCompileResult(compiled);
    const module = compiled.module orelse return .{ .parse_error = try caughtError(compiled.error_info) };

    // HTML "create a JavaScript module script": a request whose import
    // attributes name a key other than "type" (HostGetSupportedImportAttributes
    // is « "type" ») is a SyntaxError, and the script's parse error - its
    // dependencies are never fetched.
    const count = ffi.v8_Module_GetModuleRequestsLength(module);
    var index: c_int = 0;
    while (index < count) : (index += 1) {
        var status: c_int = 0;
        ffi.v8_FreeString(ffi.v8_Module_GetModuleRequestType(module, index, &status));
        if (status == -1) {
            ffi.v8_Module_Dispose(module);
            return .{ .parse_error = try protocol_values.createSyntaxError(realm, "Import attribute is not supported") };
        }
    }

    return .{ .record = newRecord(entered.isolate, module, realm, host_defined, if (url.len > 0) url else null) catch |err| {
        ffi.v8_Module_Dispose(module);
        return err;
    } };
}

/// HTML "create a JSON module script" steps 4-5: ParseJSONModule(source) - a
/// Synthetic Module Record whose default export is the parsed value - or the
/// SyntaxError JSON.parse threw.
pub fn parseJSONModule(realm: Context, source: []const u8, url: []const u8, host_defined: ?*anyopaque) Error!engine.ParseResult {
    const entered = try support.enter(realm);
    defer entered.leave();
    var parse_error: ?*ffi.V8ErrorInfo = null;
    defer ffi.v8_FreeErrorInfo(parse_error);
    const module = ffi.v8_Module_CreateJsonModule(
        entered.context(),
        source.ptr,
        @intCast(source.len),
        url.ptr,
        @intCast(url.len),
        &parse_error,
    ) orelse return .{ .parse_error = try caughtError(parse_error) };
    return .{ .record = newRecord(entered.isolate, module, realm, host_defined, null) catch |err| {
        ffi.v8_Module_Dispose(module);
        return err;
    } };
}

/// ECMA-262 CreateDefaultExportSyntheticModule(defaultExport): a synthetic
/// module whose "default" export is `value`, set by its evaluation steps
/// (the same machinery a JSON module's value takes).
pub fn createDefaultExportSyntheticModule(realm: Context, value: JSValue, url: []const u8, host_defined: ?*anyopaque) Error!*engine.ModuleRecord {
    const entered = try support.enter(realm);
    defer entered.leave();
    const default_export = realm_entry.EngineValue.of(entered.isolate, entered.context(), value) catch return error.OperationFailed;
    defer default_export.release();
    const module = ffi.v8_Module_CreateDefaultExportSyntheticModule(
        entered.context(),
        default_export.ptr,
        url.ptr,
        @intCast(url.len),
    ) orelse return error.OperationFailed;
    return newRecord(entered.isolate, module, realm, host_defined, null) catch |err| {
        ffi.v8_Module_Dispose(module);
        return err;
    };
}

/// A Module Record's [[RequestedModules]], in source order: the slice and
/// every string in it allocated with `allocator` - the caller frees each
/// specifier and type attribute, then the slice.
pub fn moduleRequests(record: *engine.ModuleRecord, allocator: Allocator) Error![]engine.ModuleRequest {
    const r = recordOf(record);
    const entered = try support.enter(r.realm);
    defer entered.leave();
    const module = liveModule(r) orelse return error.OperationFailed;

    const count: usize = @intCast(@max(ffi.v8_Module_GetModuleRequestsLength(module), 0));
    const requests = try allocator.alloc(engine.ModuleRequest, count);
    var filled: usize = 0;
    errdefer {
        for (requests[0..filled]) |request| freeRequest(request, allocator);
        allocator.free(requests);
    }
    while (filled < count) : (filled += 1) {
        const index: c_int = @intCast(filled);
        const specifier_z = ffi.v8_Module_GetModuleRequest(module, index) orelse return error.OperationFailed;
        defer ffi.v8_FreeString(specifier_z);
        var status: c_int = 0;
        const type_z = ffi.v8_Module_GetModuleRequestType(module, index, &status);
        defer ffi.v8_FreeString(type_z);
        const specifier = try allocator.dupe(u8, std.mem.span(specifier_z));
        errdefer allocator.free(specifier);
        const type_attribute: ?[]const u8 = if (type_z) |t| try allocator.dupe(u8, std.mem.span(t)) else null;
        requests[filled] = .{ .specifier = specifier, .type_attribute = type_attribute };
    }
    return requests;
}

fn freeRequest(request: engine.ModuleRequest, allocator: Allocator) void {
    allocator.free(request.specifier);
    if (request.type_attribute) |t| allocator.free(t);
}

/// The Link in progress: the host's resolve, and a place for a failure of
/// its own (out of memory) to be kept.
const Resolving = struct {
    resolve: engine.ResolveModule,
    data: ?*anyopaque,

    fn callback(data: ?*anyopaque, referrer: *ffi.Module, specifier: [*]const u8, specifier_len: c_int, type_attribute: ?[*:0]const u8) callconv(.c) ?*ffi.Module {
        const self: *Resolving = @ptrCast(@alignCast(data orelse return null));
        // The referrer is a record the host holds: every record in its graph
        // came from parseModule or parseJSONModule.
        // Linking runs with the graph's agent current.
        const isolate = ffi.v8_Isolate_GetCurrent() orelse return null;
        const referrer_record = find(isolate, referrer, ffi.v8_Module_GetIdentityHash(referrer)) orelse return null;
        const resolved = self.resolve(self.data, @ptrCast(referrer_record), .{
            .specifier = specifier[0..@intCast(specifier_len)],
            .type_attribute = if (type_attribute) |t| std.mem.span(t) else null,
        }) orelse return null;
        return liveModule(recordOf(resolved));
    }
};

/// ECMAScript Link() on `record`: each of the graph's requests resolved
/// through the host's `resolve` - HTML has fetched the whole graph by then,
/// and V8 13.1 resolves static imports synchronously, inside Link (docs/
/// lessons/architecture-v8-13-1-resolves-static-imports-synchronously.md).
/// The link error (OWNED) - a request `resolve` could not answer is a
/// TypeError - or null.
pub fn linkModule(realm: Context, record: *engine.ModuleRecord, resolve: engine.ResolveModule, data: ?*anyopaque) Error!?Owned {
    const entered = try support.enter(realm);
    defer entered.leave();
    const module = liveModule(recordOf(record)) orelse return error.OperationFailed;
    var resolving = Resolving{ .resolve = resolve, .data = data };
    var exception: ?*ffi.Value = null;
    if (ffi.v8_Module_LinkWithResolver(entered.context(), module, Resolving.callback, &resolving, &exception)) return null;
    const thrown = exception orelse return error.OperationFailed;
    return support.owned(thrown);
}

/// ECMAScript Evaluate() on a linked `record`: completed, rejected with the
/// reason, or pending on top-level await with the promise (the host reacts
/// to it). A rejected evaluation promise is marked as handled - it is never
/// script's to observe, and its reason is the host's to report - so it is not
/// also an unhandled rejection.
///
/// The host runs this between prepareToRunScript and
/// cleanUpAfterRunningScript (HTML "run a module script" steps 5-9): V8's
/// automatic microtask checkpoint is held off until that clean up, as it is
/// for a classic script.
pub fn evaluateModule(realm: Context, record: *engine.ModuleRecord) Error!engine.ModuleEvaluation {
    const entered = try support.enter(realm);
    defer entered.leave();
    const module = liveModule(recordOf(record)) orelse return error.OperationFailed;
    var call = EvaluateCall{ .context = entered.context(), .module = module };
    ffi.v8_RunWithMicrotasksSuppressed(entered.isolate, EvaluateCall.run, &call);
    return switch (call.outcome) {
        0 => .completed,
        1 => .{ .rejected = support.owned(call.value orelse return error.OperationFailed) },
        2 => .{ .pending = support.owned(call.value orelse return error.OperationFailed) },
        // Nothing: the host's abort ended the evaluation (HTML 8.1.4.5,
        // "without an exception") - no rejection for the host to report
        // (engine.Error.ScriptAborted; GitHub #612).
        else => error.ScriptAborted,
    };
}

const EvaluateCall = struct {
    context: *ffi.Context,
    module: *ffi.Module,
    outcome: c_int = -1,
    value: ?*ffi.Value = null,

    fn run(data: ?*anyopaque) callconv(.c) void {
        const self: *EvaluateCall = @ptrCast(@alignCast(data orelse return));
        self.outcome = ffi.v8_Module_EvaluateForProtocol(self.context, self.module, &self.value);
    }
};

/// The end of the host's hold on a record. The module lives on while V8
/// needs it (another module's import of it, a namespace object, one of its
/// functions script still holds), and so does a JavaScript module's record
/// (`orphan`): HTML's module script is its Module Record's [[HostDefined]],
/// which lives with the record - HostGetImportMetaProperties reads its base
/// URL whenever import.meta is first touched, its document destroyed or
/// not. The host lets its scripts go with its document's module map (lane
/// smallrt1, queue 35: a navigated-away frame's module read import.meta.url
/// undefined, tests/html/smallrt1_import_meta_destroyed_test.zig).
pub fn releaseModuleRecord(record: *engine.ModuleRecord) void {
    const r = recordOf(record);
    if (r.url != null and orphan(r)) return;
    freeRecord(r);
}

/// Keep `r`, which its host let go, while its module may still be reached:
/// weak, with no host script, listed among its agent's orphans until its
/// module's collection frees it (`moduleCollected`) or its agent ends. False
/// when it cannot be kept - its module is collected already, or no room to
/// list it: the caller frees it, as before.
fn orphan(r: *Record) bool {
    const records = protocol_agents.modulesOf(r.isolate) orelse return false;
    if (liveModule(r) == null) return false;
    records.orphans.append(r.allocator, r) catch return false;
    // The host's no more: off its map.
    unregister(r);
    r.host_defined = null;
    r.orphaned = true;
    weaken(r);
    return true;
}

/// Free `r`: off its agent's map (an orphan is not on it), its handle
/// disposed (ending a weak arm and any finalizer it queued), its URL and
/// itself.
fn freeRecord(r: *Record) void {
    const alloc = r.allocator;
    if (!r.orphaned) unregister(r);
    ffi.v8_Module_Dispose(r.module);
    if (r.url) |url| alloc.free(url);
    alloc.destroy(r);
}

/// How many module records `isolate`'s agent keeps, its orphans included:
/// for the tests that an orphan goes with its module and with its agent.
pub fn recordCount(isolate: *ffi.Isolate) usize {
    const records = protocol_agents.modulesOf(isolate) orelse return 0;
    return records.count();
}

// ============================================================================
// import() - HostLoadImportedModule and FinishLoadingImportedModule
// ============================================================================

/// An import() in flight: the host's `*engine.ImportRequest`.
const ImportRequest = struct {
    allocator: std.mem.Allocator,
    /// The context import() was called in, and the promise's resolver: V8
    /// handles, consumed when the import is finished.
    context: *ffi.Context,
    resolver: *anyopaque,
    realm: Context,
};

/// HostLoadImportedModule(referrer, moduleRequest, loadState: undefined,
/// payload) for an import(), handed to the host of the agent whose isolate
/// this is. HTML's step 1 settings object is the current one - the realm
/// import() was called in - and step 6 replaces it with the referrer's when
/// there is a referrer (the host's, through `referrer`).
pub fn onDynamicImport(
    isolate: *ffi.Isolate,
    context: *ffi.Context,
    referrer_kind: c_int,
    referrer: ?*anyopaque,
    specifier: [*]const u8,
    specifier_len: c_int,
    type_attribute: ?[*:0]const u8,
    resolver: *anyopaque,
) callconv(.c) void {
    const fail = struct {
        fn with(ctx: *ffi.Context, res: *anyopaque, message: []const u8) void {
            ffi.v8_DynamicImport_Reject(ctx, res, message.ptr, @intCast(message.len));
        }
    };
    const agent = protocol_agents.callbackRecordOf(isolate) orelse return fail.with(context, resolver, "import() is not supported here");
    const load = agent.hooks.loadImportedModule orelse return fail.with(context, resolver, "import() is not supported here");
    const realm = context_manager.get(context) orelse return fail.with(context, resolver, "import() from a realm that has ended");

    const request = agent.allocator.create(ImportRequest) catch return fail.with(context, resolver, "out of memory");
    request.* = .{ .allocator = agent.allocator, .context = context, .resolver = resolver, .realm = realm };
    const import_referrer: engine.ImportReferrer = switch (referrer_kind) {
        0 => if (referrer) |p| .{ .script = p } else .realm,
        1 => if (referrer) |p| .{ .module = p } else .realm,
        // [[ScriptOrModule]] is null: an event handler, eval, a timer's
        // string handler, or script compiled outside the protocol.
        else => .realm,
    };
    load(
        agent.host,
        realm,
        import_referrer,
        specifier[0..@intCast(specifier_len)],
        if (type_attribute) |t| std.mem.span(t) else null,
        @ptrCast(request),
    );
}

/// FinishLoadingImportedModule(referrer, moduleRequest, payload, result) for
/// an import(): ContinueDynamicImport - reject with the failure, or Link,
/// Evaluate and resolve with the module namespace once evaluation settles.
/// Ends the host's hold on `request`.
pub fn finishDynamicImport(request: *engine.ImportRequest, outcome: engine.DynamicImportOutcome) void {
    const pending: *ImportRequest = @ptrCast(@alignCast(request));
    const alloc = pending.allocator;
    defer alloc.destroy(pending);
    const entered = support.enter(pending.realm) catch {
        // The realm has ended: nothing can observe the promise any more.
        ffi.v8_DynamicImport_Reject(pending.context, pending.resolver, "", 0);
        return;
    };
    defer entered.leave();
    switch (outcome) {
        .module => |record| if (liveModule(recordOf(record))) |module|
            ffi.v8_DynamicImport_ContinueWithModule(pending.context, pending.resolver, module)
        else
            ffi.v8_DynamicImport_Reject(pending.context, pending.resolver, "", 0),
        .failure => |reason| {
            const value = realm_entry.EngineValue.of(entered.isolate, entered.context(), reason) catch {
                ffi.v8_DynamicImport_Reject(pending.context, pending.resolver, "", 0);
                return;
            };
            defer value.release();
            ffi.v8_DynamicImport_RejectWithValue(pending.context, pending.resolver, value.ptr);
        },
    }
}

/// The import's document was destroyed: end the host's hold on `request`
/// without settling its promise (engine.discardDynamicImport). The request's
/// context and resolver handles go, and nothing runs: no realm is entered,
/// so this holds for a realm that has ended too.
pub fn discardDynamicImport(request: *engine.ImportRequest) void {
    const pending: *ImportRequest = @ptrCast(@alignCast(request));
    const alloc = pending.allocator;
    defer alloc.destroy(pending);
    ffi.v8_DynamicImport_Discard(pending.context, pending.resolver);
}

// ============================================================================
// import.meta - HostGetImportMetaProperties
// ============================================================================

/// HostGetImportMetaProperties(moduleRecord), step 1-3: import.meta.url is
/// the host's module script's base URL. (Steps 4-6, import.meta.resolve, are
/// `onImportMetaResolve`.)
pub fn onImportMetaUrl(isolate: *ffi.Isolate, module: *ffi.Module, identity_hash: c_int, len: *usize) callconv(.c) ?[*]const u8 {
    const agent = protocol_agents.callbackRecordOf(isolate) orelse return null;
    const url_of = agent.hooks.importMetaUrl orelse return null;
    const record = find(isolate, module, identity_hash) orelse return null;
    // The host's script while it has it ("" once it has not: its document's
    // module map let it go first) - or what the host answers for a record
    // with no URL of its own.
    if (record.host_defined) |host_defined| {
        const url = url_of(agent.host, host_defined);
        if (url.len != 0 or record.url == null) {
            len.* = url.len;
            return url.ptr;
        }
    }
    // Its own: the URL it was parsed with, the script's base URL - which
    // outlives the script's document, as the module script outlives it in
    // HTML (its record's [[HostDefined]]). Firefox 161 and Safari 27 answer
    // it after a frame's removal or navigation; Chrome 157 makes an empty
    // import.meta (v8_initializer.cc HostGetImportMetaProperties returns
    // once its Modulator is gone). The spec and the majority: the user's
    // ruling smallrt1-2.
    const own = record.url orelse return null;
    len.* = own.len;
    return own.ptr;
}

/// HostGetImportMetaProperties(moduleRecord), steps 4-6: the steps of the
/// builtin import.meta.resolve, after its ToString - "resolving a module
/// specifier given moduleScript and specifier", which the host's
/// `importMetaResolve` does from the module's settings object (the realm the
/// function was made in, `context`) and its base URL (import.meta.url,
/// `base_url`). The serialized URL, allocated with malloc - the wrapper
/// copies it into a string and frees it - or null for failure, which the
/// wrapper throws as a TypeError.
pub fn onImportMetaResolve(
    isolate: *ffi.Isolate,
    context: *ffi.Context,
    base_url: [*]const u8,
    base_url_len: usize,
    specifier: [*]const u8,
    specifier_len: usize,
    len: *usize,
) callconv(.c) ?[*]u8 {
    const agent = protocol_agents.callbackRecordOf(isolate) orelse return null;
    const resolve = agent.hooks.importMetaResolve orelse return null;
    const realm = context_manager.get(context) orelse return null;
    const url = resolve(agent.host, realm, base_url[0..base_url_len], specifier[0..specifier_len], agent.allocator) orelse return null;
    defer agent.allocator.free(url);
    const out: [*]u8 = @ptrCast(std.c.malloc(@max(url.len, 1)) orelse return null);
    @memcpy(out[0..url.len], url);
    len.* = url.len;
    return out;
}
