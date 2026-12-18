//! A worker's agent and realm, as V8 makes them: the engine half of HTML
//! "run a worker" (10.2.4), behind the engine protocol (AGENTS.md, "The
//! engine boundary").
//!
//! The HTML half - the WorkerGlobalScope's settings, the worker's event loop
//! and its tasks, its ports, its lifecycle, closing and terminating - lives in
//! src/html (the worker host) and reaches the engine only through the Engine
//! table. What is here is what only the engine can do:
//!
//! - an agent: a V8 isolate of the worker's own (made by
//!   protocol_agents.createAgent; destroyAgent disposes it);
//! - a realm in it whose global object is a DedicatedWorkerGlobalScope, a
//!   SharedWorkerGlobalScope or a ServiceWorkerGlobalScope platform object
//!   (createWorkerRealm), and the
//!   realm's end (destroyWorkerRealm);
//! - the engine's own work for the agent - V8's posted platform tasks, such as
//!   an asynchronous WebAssembly compile settling its promise
//!   (hasPendingEngineWork, runEngineTasks);
//! - built-in functions a host installs on a global (defineBuiltinFunction),
//!   and IsCallable (isCallable).
//!
//! An agent is an isolate: `runtime.Agent` is `v8::Isolate` here.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
// [Exposed] scopes (GlobalScope), as installForScope takes them.
const webidl_helpers = @import("webidl").helpers;
const EngineError = runtime.EngineError;

const ffi = @import("ffi.zig");
const realm_global = @import("realm_global.zig");
const engine = @import("engine.zig");
const conversions = @import("conversions.zig");
const value_operations = @import("value_operations.zig");
const context_manager = @import("context_manager.zig");
const template_registry = @import("template_registry.zig");
const interface_bindings = @import("interface_bindings.zig");
const V8Interface = @import("interface.zig").V8Interface;
const WrapperCache = @import("wrapper_cache.zig").WrapperCache;
const helpers = @import("helpers.zig");
const isolate_templates = @import("isolate_templates.zig");
const isolate_allocator = @import("isolate_allocator.zig");
const event_loop = @import("event_loop.zig");
const wrapper_cache = @import("wrapper_cache.zig");
const realm_v8 = @import("realm_v8.zig");

fn isolateOf(agent: *runtime.Agent) *ffi.Isolate {
    return @ptrCast(@alignCast(agent));
}

// ============================================================================
// Agents
// ============================================================================

// An agent is made by protocol_agents.createAgent, with the allocator its
// owner gives (AgentOptions.allocator). The bare isolate this file made once
// had no agent allocator: the adapter's first allocation for it took libc's
// (lane alloc2, queue 169).

/// The last step of an agent's end (protocol.destroyAgent): dispose the
/// isolate. Every realm in it has been destroyed, and nothing the process
/// keeps holds one of its handles.
pub fn destroyAgent(agent: *runtime.Agent) void {
    ffi.v8_Isolate_Dispose(isolateOf(agent));
}

/// Engine table `hasRunningScript`: whether `agent`'s execution context stack
/// may be non-empty here - V8's answer is whether its isolate is the one
/// entered on this thread.
pub fn hasRunningScript(agent: *runtime.Agent) bool {
    return ffi.v8_Isolate_GetCurrent() == isolateOf(agent);
}

/// `agent` entered for the scope of a call, if it was not the current one.
const EnteredAgent = struct {
    isolate: *ffi.Isolate,
    entered: bool,

    fn enter(agent: *runtime.Agent) EnteredAgent {
        const isolate = isolateOf(agent);
        const entered = ffi.v8_Isolate_GetCurrent() != isolate;
        if (entered) ffi.v8_Isolate_Enter(isolate);
        return .{ .isolate = isolate, .entered = entered };
    }

    fn leave(self: EnteredAgent) void {
        if (self.entered) ffi.v8_Isolate_Exit(self.isolate);
    }
};

/// Engine table `hasPendingEngineWork`: whether V8 has background work for
/// `agent` that will post a task when it is done (an asynchronous compile) -
/// a host keeps pumping (`runEngineTasks`) while it does, as d8's message
/// loop waits on the same test (Shell::CompleteMessageLoop).
pub fn hasPendingEngineWork(agent: *runtime.Agent) bool {
    const entered = EnteredAgent.enter(agent);
    defer entered.leave();
    return ffi.v8_Isolate_HasPendingBackgroundTasks(entered.isolate);
}

/// Engine table `runEngineTasks`: run the tasks V8 has posted to the platform
/// for `agent`; whether any ran.
pub fn runEngineTasks(agent: *runtime.Agent) bool {
    // The collection a navigation owed, when its page left much behind
    // (navigation_collection.zig): here, at the event loop's own turn.
    @import("protocol_agents.zig").payNavigationCollection(agent);
    const entered = EnteredAgent.enter(agent);
    defer entered.leave();
    // Streaming parses released while they ran (engine.scriptStreamRelease):
    // joined and freed once stopped - a field read when there are none.
    if (@import("protocol_agents.zig").fastRecordOf(entered.isolate)) |record| {
        if (record.script_streams.count != 0) record.script_streams.reap();
    }
    return event_loop.pumpPlatformTasks(entered.isolate);
}

// ============================================================================
// Worker realms
// ============================================================================

/// A realm this file made: what its end needs after the context manager has
/// retired it (and `engine_ctx` reads null).
const Record = struct {
    realm: runtime.Context,
    isolate: *ffi.Isolate,
    context: *ffi.Context,
    allocator: std.mem.Allocator,
};

/// One agent's worker realms made and not yet destroyed: a field of its
/// record (protocol_agents.AgentRecord.worker_realms). It was a
/// `threadlocal`, every agent's on the thread in one list.
pub const Records = std.ArrayListUnmanaged(Record);

/// The worker realms of the agent whose isolate this is; null for an isolate
/// createAgent did not make, which makes no realm.
fn recordsOf(isolate: *ffi.Isolate) ?*Records {
    return @import("protocol_agents.zig").workerRealmsOf(isolate);
}

fn take(realm: runtime.Context) ?Record {
    const agent = realm.agent orelse return null;
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
    const records = recordsOf(isolate) orelse return null;
    for (records.items, 0..) |record, i| {
        if (record.realm != realm) continue;
        const taken = records.swapRemove(i);
        // The list's memory goes with its last record (and with the agent,
        // `endAgent`).
        if (records.items.len == 0) records.clearAndFree(@import("protocol_agents.zig").allocatorOf(isolate));
        return taken;
    }
    return null;
}

/// The agent's end (protocol_agents.removeAgent): the list's storage goes. A
/// realm still on it was not destroyed before its agent; the context manager
/// tore it down with the agent's realms.
pub fn endAgent(records: *Records, allocator: std.mem.Allocator) void {
    records.deinit(allocator);
    records.* = .empty;
}

/// What differs between the kinds of worker global scope
/// (`WorkerRealmOptions.WorkerGlobal`): the interface the global object is a
/// platform object of, the [Exposed] set installed in the realm, and the
/// realm record's context type. Everything else about a worker realm is the
/// same for every kind.
fn GlobalKind(comptime global: runtime.WorkerRealmOptions.WorkerGlobal) type {
    return switch (global) {
        .dedicated => struct {
            const Interface = interfaces.DedicatedWorkerGlobalScope;
            const scope: webidl_helpers.GlobalScope = .DedicatedWorker;
            const context_type: runtime.realm.ContextType = .dedicated_worker;
        },
        .shared => struct {
            const Interface = interfaces.SharedWorkerGlobalScope;
            const scope: webidl_helpers.GlobalScope = .SharedWorker;
            const context_type: runtime.realm.ContextType = .shared_worker;
        },
        .service => struct {
            const Interface = interfaces.ServiceWorkerGlobalScope;
            const scope: webidl_helpers.GlobalScope = .ServiceWorker;
            const context_type: runtime.realm.ContextType = .service_worker;
        },
    };
}

/// The global scope interface's template in `isolate`, which must be
/// entered. Templates belong to one isolate, and the registry is where every
/// later lookup - the global's `<Interface>` interface object, a subclass's
/// Inherit() - finds this one, so the global object and
/// `<Interface>.prototype` share a template. Made here, its instance
/// template - the template of every global of `scope` in the isolate -
/// carries `scope`'s exposed constructs as lazy data properties
/// (interface_bindings.installExposedConstructs; Blink:
/// IDLMemberInstaller::InstallExposedConstructs on the global's instance
/// template, for a worker's as for a Window's).
pub fn globalScopeTemplate(comptime Interface: type, comptime scope: webidl_helpers.GlobalScope, isolate: *ffi.Isolate) *ffi.FunctionTemplate {
    const name = Interface.Meta.name;
    if (template_registry.getTemplateForIsolate(name, isolate)) |template| return template;
    const template = V8Interface(Interface).createTemplate(isolate);
    const instance_template = ffi.v8_FunctionTemplate_InstanceTemplate(template);
    defer ffi.v8_ObjectTemplate_Dispose(instance_template);
    interface_bindings.installExposedConstructs(scope, instance_template);
    template_registry.register(name, template, isolate);
    return template;
}

/// The protocol's `createWorkerRealm`: HTML "run a worker" step 5 - a new
/// realm in `agent` whose global object is a new DedicatedWorkerGlobalScope,
/// or a new SharedWorkerGlobalScope when `options.global` is `.shared`, or a
/// new ServiceWorkerGlobalScope when it is `.service` - with
/// every interface [Exposed] to that kind of worker installed on it. OWNED:
/// `destroyWorkerRealm`.
pub fn createWorkerRealm(agent: *runtime.Agent, options: runtime.WorkerRealmOptions) EngineError!runtime.WorkerRealm {
    return switch (options.global) {
        inline else => |global| createWorkerRealmOf(GlobalKind(global), agent, options),
    };
}

fn createWorkerRealmOf(comptime Kind: type, agent: *runtime.Agent, options: runtime.WorkerRealmOptions) EngineError!runtime.WorkerRealm {
    const isolate = isolateOf(agent);
    ffi.v8_Isolate_Enter(isolate);
    defer ffi.v8_Isolate_Exit(isolate);
    // Any API call that creates a Local needs a HandleScope.
    const handle_scope = ffi.v8_HandleScope_New(isolate) orelse return EngineError.OperationFailed;
    defer ffi.v8_HandleScope_Dispose(handle_scope);

    // The realm's global object is a platform object of the global scope
    // interface: the context is created from that interface's template,
    // which makes the global object one of its platform objects, with its
    // internal fields - Blink's WorkerOrWorkletScriptController::Initialize
    // does the same with the interface template's InstanceTemplate().
    const context = ffi.v8_Context_NewWithGlobalConstructor(isolate, globalScopeTemplate(Kind.Interface, Kind.scope, isolate)) orelse
        return EngineError.OperationFailed;
    // [code_generation_checks]: eval and Function in it reach the agent's
    // host, when the host checks them.
    @import("protocol_agents.zig").restrictCodeGenerationFromStrings(isolate, context);
    // WebAssembly constructors use NewTarget's realm for prototype fallback;
    // Memory/Table also adapt V8 13.1's old `index` descriptor spelling.
    ffi.v8_WebAssembly_InstallAddressDescriptors(isolate, context);
    ffi.v8_Context_Enter(context);
    defer ffi.v8_Context_Exit(context);

    // `self` as a data property equal to the global object, as the window
    // does: testharness.js runs `(function(global_scope){...})(self)` and
    // needs `self === globalThis`.
    defineSelf(isolate, context);

    // The realm's runtime context: the context manager's entry for it, on
    // the agent's record of its realms. Every Instance created in the realm
    // points here - the global scope first. (An isolate createAgent did not
    // make has no such record, and makes no realm.)
    const realm = context_manager.getOrCreateWithExternalEventLoop(context, options.timer, options.event_loop, options.allocator) catch {
        ffi.v8_Context_Dispose(context);
        return EngineError.OperationFailed;
    };
    const records = recordsOf(isolate) orelse {
        context_manager.removeContext(context);
        ffi.v8_Context_Dispose(context);
        return EngineError.OperationFailed;
    };
    records.append(@import("protocol_agents.zig").allocatorOf(isolate), .{
        .realm = realm,
        .isolate = isolate,
        .context = context,
        .allocator = options.allocator,
    }) catch {
        context_manager.removeContext(context);
        ffi.v8_Context_Dispose(context);
        return EngineError.OutOfMemory;
    };
    // Tasks the engine runs into this realm from outside it end the host's way.
    realm.end_of_task = options.end_of_task;
    // HTML 8.1.3.5 for a worker - its owner's answer, as the host passes it:
    // recorded before the realm's interface objects are made (WebIDL 3.3.13).
    realm.secure_context = options.secure_context;
    // The worker's script URL is the realm's API base URL.
    realm.setDocumentUrl(options.url) catch {};
    // The host records the realm's settings before its global object exists:
    // the global scope reads them as it is made.
    if (options.on_realm) |hook| hook(options.data, realm);

    // Every construct exposed in the worker's scope, per WebIDL's [Exposed]:
    // those every such realm has are on the global's template
    // (globalScopeTemplate), and a secure realm adds its [SecureContext]
    // ones - built when script first reads them.
    interface_bindings.installForScope(isolate, context, Kind.scope);
    interface_bindings.registerNamespacesGeneric(@import("namespaces"), isolate, context);
    // HTML "create a new realm" step 5: no SharedArrayBuffer global where the
    // worker's agent cluster is not cross-origin isolated.
    @import("shared_array_buffer_exposure.zig").apply(isolate, context, options.agent_cluster_cross_origin_isolated);

    // The platform object behind the global, its prototype chain and its own
    // members - after the interface objects, whose prototypes it links.
    const global_scope = bindGlobalScope(Kind.Interface, isolate, context, realm) catch |err| {
        destroyWorkerRealmIn(isolate, context, realm, options.allocator, null, null);
        return err;
    };
    recordRealm(isolate, context, realm, global_scope, Kind.context_type) catch |err| {
        destroyWorkerRealmIn(isolate, context, realm, options.allocator, null, null);
        return err;
    };
    return .{ .realm = realm, .global_scope = global_scope };
}

/// The realm record (runtime.Realm) of a worker realm: of `context_type` -
/// a dedicated or a shared worker's - whose global object is the global
/// scope and whose intrinsics
/// are the context's - as a window realm's record has its Window and its
/// intrinsics (protocol_realms.bindWindowToGlobal). The host reaches "the
/// realm's global object" through it (report_exception: an exception a
/// listener threw in the worker is reported to the global scope). Attached to
/// the realm (ContextData.realm) and to the context manager's entry, whose
/// removal - destroyWorkerRealm's removeContext - releases the intrinsics and
/// frees the record.
pub fn recordRealm(
    isolate: *ffi.Isolate,
    context: *ffi.Context,
    realm: runtime.Context,
    global_scope: *runtime.Instance,
    context_type: runtime.realm.ContextType,
) EngineError!void {
    const record = runtime.Realm.init(realm.allocator, .{
        .engine_realm = @ptrCast(context),
        .agent = @ptrCast(isolate),
        .context_type = context_type,
        .global_object = @ptrCast(global_scope),
    }) catch return EngineError.OutOfMemory;
    // %Promise%, %TypeError% and friends, read while the context is entered.
    _ = realm_v8.populateIntrinsics(record);
    context_manager.setRealmForContext(context, record) catch {
        realm_v8.disposeIntrinsics(record);
        record.deinit();
        return EngineError.OperationFailed;
    };
    realm.setRealm(record);
}

fn defineSelf(isolate: *ffi.Isolate, context: *ffi.Context) void {
    const global = ffi.v8_Context_Global(context) orelse return;
    defer ffi.v8_Object_Dispose(global);
    const key = ffi.v8_String_NewFromUtf8(isolate, "self", 4) orelse return;
    defer ffi.v8_String_Dispose(key);
    _ = ffi.v8_Object_Set(global, context, @ptrCast(key), @ptrCast(global));
}

/// The other half of "run a worker" step 6: the platform object behind the
/// global object, and what V8 does not set up for a global made from an
/// interface template.
///
/// - The global scope Instance (`Interface`'s), created through its interface
///   in the realm's own runtime context, is bound by THE attach function
///   (`bindGlobalFields`, realm_global.attach): internal field 0 of the
///   global proxy - which the bindings read for every [Global] member and
///   every receiver check - and a GlobalAnchor on the proxy and the global
///   object behind it (Blink's SetNativeInfoForGlobal, Object::WrapGlobal).
/// - The realm's wrapper cache maps it to the global proxy, so handing the
///   scope to script (`self`, an event's currentTarget) returns the global
///   itself - as protocol_realms.bindWindowToGlobal does for a Window.
/// - The prototype chain: global -> `Interface`.prototype ->
///   WorkerGlobalScope.prototype -> EventTarget.prototype.
/// - `Interface`'s own members as own properties of the global: WebIDL puts
///   a [Global] interface's members on the object.
pub fn bindGlobalScope(comptime Interface: type, isolate: *ffi.Isolate, context: *ffi.Context, realm: runtime.Context) EngineError!*runtime.Instance {
    const instance = Interface.init(realm.allocator, realm) catch
        return EngineError.OperationFailed;
    bindGlobalFields(context, instance);

    // The cache takes this Global.
    const global = ffi.v8_Context_Global(context) orelse return EngineError.OperationFailed;
    const cache_storage = realm.getV8WrapperCacheStorage() orelse {
        ffi.v8_Object_Dispose(global);
        return EngineError.OperationFailed;
    };
    const cache: *WrapperCache = @ptrCast(@alignCast(cache_storage));
    _ = cache.set(instance, global, isolate) catch return EngineError.OutOfMemory;

    const global_obj = ffi.v8_Context_Global(context) orelse return EngineError.OperationFailed;
    defer ffi.v8_Object_Dispose(global_obj);
    linkGlobalPrototype(Interface, isolate, context, global_obj);

    const Binding = V8Interface(Interface);
    Binding.registerPropertiesAsOwnOnObject(isolate, context, global_obj);
    Binding.registerMethodsAsOwnOnObject(isolate, context, global_obj);
    Binding.hideSecureContextMembers(isolate, context, global_obj);
    return instance;
}

/// Bind `instance` - the realm's global scope - to its global through THE
/// attach function every realm global goes through (realm_global.attach:
/// field 0 of the proxy and a GlobalAnchor on the proxy and its hidden global
/// object, Object::WrapGlobal - Blink's WorkerOrWorkletScriptController
/// SetNativeInfoForGlobal, worker_or_worklet_script_controller.cc 205-213); or,
/// with null, let go of it before it is freed (Blink's DisposeContextIfNeeded
/// ClearNativeInfoForGlobal, :83-107: both pointers - here field 0 and the
/// anchor's instance, one write for the proxy and the hidden global).
///
/// Never the hidden global object's own field: on V8 >= 14 no API reaches it
/// (crbug.com/333672197) - the V1 GetPrototype that once wrote it answers
/// Object.getPrototypeOf on 15.7, the WorkerGlobalScope.prototype, which has
/// no internal field ("Internal field out of bounds": design 2.1's RED, 42
/// tests/v8 crashes in worker and worklet realms).
pub fn bindGlobalFields(context: *ffi.Context, instance: ?*runtime.Instance) void {
    if (instance) |bound| return realm_global.attach(context, bound);
    realm_global.clearInstance(context, null);
}

/// Make `Interface`.prototype - the global scope interface's - the global
/// object's prototype, as script sees it.
///
/// A [Global] object has an immutable prototype (WebIDL), so the global
/// object's [[Prototype]] is fixed when the context is created - and V8 fixes
/// it to a placeholder: for a global made from a template, it builds the
/// global object's constructor function itself, and that function's prototype
/// is a fresh object on Object.prototype, holding only `constructor`. The
/// placeholder is an ordinary object, so it is what gets linked, exactly as
/// window_properties.zig does for a Window:
///   global -> placeholder -> DedicatedWorkerGlobalScope.prototype -> ...
/// (or SharedWorkerGlobalScope.prototype, for a shared worker's realm).
/// Its `constructor` goes, so `self.constructor` is the interface object.
/// Only the V2 prototype calls: the V1 ones reach the hidden global object.
fn linkGlobalPrototype(comptime Interface: type, isolate: *ffi.Isolate, context: *ffi.Context, global: *ffi.Object) void {
    const name = Interface.Meta.name;
    const name_key = ffi.v8_String_NewFromUtf8(isolate, name.ptr, name.len) orelse return;
    defer ffi.v8_String_Dispose(name_key);
    const interface_val = ffi.v8_Object_Get(global, context, @ptrCast(name_key)) orelse return;
    defer ffi.v8_Value_Dispose(interface_val);
    const interface_obj = helpers.asObject(interface_val) orelse return;
    const proto_key = ffi.v8_String_NewFromUtf8(isolate, "prototype", 9) orelse return;
    defer ffi.v8_String_Dispose(proto_key);
    const proto = ffi.v8_Object_Get(interface_obj, context, @ptrCast(proto_key)) orelse return;
    defer ffi.v8_Value_Dispose(proto);

    if (ffi.v8_Object_SetPrototypeV2(global, context, proto)) return;
    const placeholder_val = ffi.v8_Object_GetPrototypeV2(global) orelse return;
    defer ffi.v8_Value_Dispose(placeholder_val);
    if (ffi.v8_Value_StrictEquals(placeholder_val, proto)) return;
    const placeholder = helpers.asObject(placeholder_val) orelse return;
    if (!ffi.v8_Object_SetPrototypeV2(placeholder, context, proto)) return;
    const ctor_key = ffi.v8_String_NewFromUtf8(isolate, "constructor", 11) orelse return;
    defer ffi.v8_String_Dispose(ctor_key);
    _ = ffi.v8_Object_Delete(placeholder, context, @ptrCast(ctor_key));
}

/// Engine table `destroyWorkerRealm`: the realm's end - what Blink's
/// WorkerOrWorkletScriptController::DisposeContextIfNeeded does: clear the
/// global's native info, then release the per-context data (the callbacks
/// its script registered, its wrapper cache and every Instance in it - the
/// global scope last). `retire(data)` runs once nothing can run in the realm
/// any more but its agent's handles are still live, with the agent entered -
/// for what a host releases with the realm (its fetches in flight). Then
/// what the process keeps per isolate for the realm goes. The agent stays:
/// `destroyAgent`.
pub fn destroyWorkerRealm(realm: runtime.Context, retire: ?runtime.RealmSteps, data: ?*anyopaque) void {
    const record = take(realm) orelse return;
    destroyWorkerRealmIn(record.isolate, record.context, realm, record.allocator, retire, data);
}

fn destroyWorkerRealmIn(
    isolate: *ffi.Isolate,
    context: *ffi.Context,
    realm: runtime.Context,
    allocator: std.mem.Allocator,
    retire: ?runtime.RealmSteps,
    data: ?*anyopaque,
) void {
    _ = realm;
    {
        ffi.v8_Isolate_Enter(isolate);
        defer ffi.v8_Isolate_Exit(isolate);
        const handle_scope = ffi.v8_HandleScope_New(isolate);
        defer if (handle_scope) |scope| ffi.v8_HandleScope_Dispose(scope);
        ffi.v8_Context_Enter(context);
        defer ffi.v8_Context_Exit(context);

        // The global scope is freed just below, after the rest of the
        // realm's wrapper cache (context_manager.removeContextByKey); the
        // global object must not point at it after.
        bindGlobalFields(context, null);

        // The entry is retired, so `engine_ctx` reads null from here on:
        // that is how anything holding the realm across turns learns it has
        // gone.
        context_manager.removeContext(context);
        if (retire) |steps| steps(data);
    }
    ffi.v8_Context_Dispose(context);

    // What the adapter keeps in the isolate's data slots: its template
    // storage - the registry's templates disposed with it, Globals of this
    // isolate - and its allocator.
    isolate_templates.cleanupTemplateStorage(isolate, allocator);
    isolate_allocator.deinitIsolateAllocator(isolate);
}

// ============================================================================
// Built-in functions and callback functions
// ============================================================================

/// Engine table `defineBuiltinFunction`: ECMAScript CreateBuiltinFunction for
/// `function`, defined as the own data property `name` of `realm`'s global
/// object. `function` is BORROWED for the realm's life: the built-in reads it
/// on every call.
pub fn defineBuiltinFunction(realm: runtime.Context, name: []const u8, length: u32, function: *const runtime.BuiltinFunction) EngineError!void {
    const entered = try engine.enterRealm(realm);
    defer entered.leaveAgent();
    defer entered.leaveScope();
    const isolate = entered.isolate;
    const context = entered.scope.context;

    const external = ffi.v8_External_New(isolate, @ptrCast(@constCast(function))) orelse return EngineError.OperationFailed;
    // The template keeps its own reference to its data; ours goes here.
    defer ffi.v8_External_Dispose(external);
    const template = ffi.v8_FunctionTemplate_New(isolate, builtinCallback, @ptrCast(external)) orelse return EngineError.OperationFailed;
    defer ffi.v8_FunctionTemplate_Dispose(template);
    ffi.v8_FunctionTemplate_SetLength(template, @intCast(length));
    const created = ffi.v8_FunctionTemplate_GetFunction(template, context) orelse return EngineError.OperationFailed;
    defer ffi.v8_Function_Dispose(created);
    const key = ffi.v8_String_NewFromUtf8(isolate, name.ptr, @intCast(name.len)) orelse return EngineError.OperationFailed;
    defer ffi.v8_String_Dispose(key);
    const global = ffi.v8_Context_Global(context) orelse return EngineError.OperationFailed;
    defer ffi.v8_Object_Dispose(global);
    if (!ffi.v8_Object_Set(global, context, @ptrCast(key), @ptrCast(created))) return EngineError.OperationFailed;
}

/// A script argument as the built-in's steps see it: a primitive as itself, a
/// string as its UTF-8 (owned here), anything else a borrowed handle.
fn argumentValue(isolate: *ffi.Isolate, context: *ffi.Context, value: *ffi.Value, allocator: std.mem.Allocator) !runtime.JSValue {
    if (ffi.v8_Value_IsUndefined(value)) return runtime.JSValue.jsUndefined;
    if (ffi.v8_Value_IsNull(value)) return runtime.JSValue.jsNull;
    if (ffi.v8_Value_IsBoolean(value)) return .{ .boolean = ffi.v8_Value_BooleanValue(value, isolate) };
    if (ffi.v8_Value_IsNumber(value)) return .{ .number = ffi.v8_Value_NumberValue(value, context) };
    if (ffi.v8_Value_IsString(value)) {
        const str: *ffi.String = @ptrCast(value);
        const len = ffi.v8_String_Utf8Length(str);
        if (len <= 0) return runtime.JSValue.fromStringRef("");
        const buffer = try allocator.alloc(u8, @intCast(len));
        _ = ffi.v8_String_WriteUtf8(str, buffer.ptr, len);
        return runtime.JSValue.fromStringOwned(buffer);
    }
    return .{ .handle = .{ .ptr = @ptrCast(value) } };
}

fn builtinCallback(info: *const ffi.FunctionCallbackInfo) callconv(.c) void {
    const isolate = info.getIsolate();
    const data = info.getData();
    defer ffi.v8_Global_Dispose(data);
    const function: *const runtime.BuiltinFunction = @ptrCast(@alignCast(ffi.v8_External_Value(@ptrCast(data)) orelse return));
    const context = ffi.v8_Isolate_GetCurrentContext(isolate) orelse return;
    defer ffi.v8_Context_Dispose(context);

    // The arguments' values live for this call. No realm allocator is in
    // reach of a builtin's callback (its data names the function only):
    // libc's, never std.heap.page_allocator's page per string argument
    // (docs/lessons/architecture-std-heap-page-allocator-maps-a-page-per-allocation.md).
    const allocator = @import("protocol_agents.zig").allocatorOf(isolate);
    const argc: usize = @intCast(@max(info.length(), 0));
    var handles_buf: [8]*ffi.Value = undefined;
    var values_buf: [8]runtime.JSValue = undefined;
    const handles = if (argc <= handles_buf.len) handles_buf[0..argc] else allocator.alloc(*ffi.Value, argc) catch return;
    defer if (argc > handles_buf.len) allocator.free(handles);
    const values = if (argc <= values_buf.len) values_buf[0..argc] else allocator.alloc(runtime.JSValue, argc) catch return;
    defer if (argc > values_buf.len) allocator.free(values);
    var made: usize = 0;
    defer for (handles[0..made], values[0..made]) |handle, *value| {
        value.deinit(allocator);
        ffi.v8_Global_Dispose(handle);
    };
    while (made < argc) : (made += 1) {
        // Owned Global for each argument; its value borrows it.
        handles[made] = info.get(@intCast(made));
        values[made] = argumentValue(isolate, context, handles[made], allocator) catch {
            ffi.v8_Global_Dispose(handles[made]);
            return;
        };
    }

    const result = function.steps(function.data, values) catch |err| switch (err) {
        // Already thrown: leave it in flight.
        error.ExceptionPending => return,
        else => {
            conversions.throwWebIDLErrorFromContext(isolate, context, @errorName(err));
            return;
        },
    };
    const returned = conversions.toV8Value(runtime.JSValue, isolate, context, result) catch return;
    info.setReturnValue(returned);
    // A value made for the return, or the handle the steps handed over (the
    // result is the engine's - BuiltinSteps), is released now that V8 holds
    // its own reference. An instance's wrapper is the wrapper cache's.
    if (result != .instance) ffi.v8_Global_Dispose(returned);
}

/// Engine table `isCallable`: ECMAScript IsCallable(`value`).
pub fn isCallable(value: runtime.JSValue) bool {
    // A `.handle` is a Global either way it is tagged (value_operations.handleOf).
    const handle = value_operations.handleOf(value) orelse return false;
    // Empty: a callback of a realm the collector took (protocol_realms).
    if (ffi.v8_Global_IsEmpty(handle)) return false;
    return ffi.v8_Value_IsFunction(handle);
}

/// ECMAScript IsConstructor: v8::Object::IsConstructor, false for anything
/// that is not an object (a primitive has no handle to ask).
pub fn isConstructor(value: runtime.JSValue) bool {
    const handle = value_operations.handleOf(value) orelse return false;
    return ffi.v8_Value_IsConstructor(handle);
}

/// Engine table `keepPlatformObjectAlive`: the wrapper cache holds
/// `instance`'s wrapper for its pending activity (Blink's
/// ActiveScriptWrappable), until `releasePlatformObject` or the realm's end.
///
/// FALLIBLE (lane traceerr1): OutOfMemory when the keep could not be
/// recorded, with nothing taken (wrapper_cache.holdForPendingActivity).
pub fn keepPlatformObjectAlive(instance: *runtime.Instance) error{OutOfMemory}!void {
    return wrapper_cache.holdForPendingActivity(instance);
}

/// Engine table `releasePlatformObject`: the pending activity has ended; the
/// wrapper is weak again unless another reason holds it.
pub fn releasePlatformObject(instance: *runtime.Instance) void {
    wrapper_cache.releasePendingActivity(instance);
}
