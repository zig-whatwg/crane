//! The V8 adapter's side of the engine protocol: in a V8 build `engine_impl`
//! is the v8 module, and its root re-exports this file as `protocol` - what
//! the engine protocol (src/runtime/engine_protocol.zig) forwards to. Every
//! operation has the protocol's signature exactly; the facade checks it.
//!
//! A file of the v8 module, so it calls the adapter functions it wraps by
//! name. Each operation is one of:
//!
//! - wired: the existing adapter function that does the job, with the
//!   protocol's types around it (Owned results, the protocol's Error, the
//!   realm entered where the function works on the current context);
//! - partly wired: the existing function covers some of the operation, and
//!   the rest answers NotSupported;
//! - a stub: nothing does the job yet. It answers NotSupported - or, for an
//!   operation that cannot fail, panics - and is marked
//!   `TODO(protocol): implement - design <section>` (grep for it; step B of
//!   the plan fills them in by area).

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");

const ffi = @import("ffi.zig");
const dom_algorithm = @import("dom_algorithm.zig");
const v8_engine = @import("engine.zig");
const realm_entry = @import("realm_entry.zig");
const context_manager = @import("context_manager.zig");
const current_realm = @import("current_realm.zig");
const value_construction = @import("value_construction.zig");
const page_realm = @import("page_realm.zig");
const array_buffer_views = @import("array_buffer_views.zig");
const observable_array = @import("observable_array.zig");
const webidl_conversions = @import("webidl_conversions.zig");
const webidl_conversions_numeric = @import("webidl_conversions_numeric.zig");
const value_operations = @import("value_operations.zig");
const structured_serialization = @import("structured_serialization.zig");
const isolate_ownership = @import("isolate_ownership.zig");
const protocol_agents = @import("protocol_agents.zig");
const cage_budget = @import("cage_budget.zig");
const protocol_modules = @import("protocol_modules.zig");
const builtin = @import("builtin");
const protocol_realms = @import("protocol_realms.zig");
const protocol_worlds = @import("protocol_worlds.zig");
const protocol_inspector = @import("protocol_inspector.zig");
const protocol_scripts = @import("protocol_scripts.zig");
/// [repl_mode]: console input in REPL mode, through the agent's inspector
/// session.
const protocol_repl = @import("protocol_repl.zig");
const protocol_webassembly = @import("protocol_webassembly.zig");
const support = @import("protocol_support.zig");

/// The worker and agent operations.
const worker_realm = @import("worker_realm.zig");
const worklet_realm = @import("worklet_realm.zig");

const Context = engine.Context;
const JSValue = engine.JSValue;
const Owned = engine.Owned;
const Error = engine.Error;
const Agent = engine.Agent;
const Instance = engine.Instance;
const Allocator = std.mem.Allocator;
const EngineError = runtime.EngineError;

pub const name = "V8";

/// engine.log_scope: engine.zig logs under it.
pub const log_scope = .v8_engine;

pub const capabilities: engine.Capabilities = .{
    .module_scripts = .native,
    .promise_rejection_tracking = .native,
    .reuse_window_proxy = .native,
    .microtask_checkpoint_control = .native,
    .exact_function_realm = .native,
    .restores_snapshots = .native,
    .can_block_control = .native,
    .heap_statistics = .native,
    .heap_snapshots = .native,
    .diagnostic_counters = .native,
    .script_abort = .native,
    // Isolate::RequestInterrupt (protocol_agents.zig).
    .script_interrupt = .native,
    // memory_limit.zig's killed state, set by the host, then
    // Isolate::TerminateExecution (protocol_agents.killAgent).
    .agent_kill = .native,
    .window_agent_microtask_queues = .native,
    // Isolate::SetModifyCodeGenerationFromStringsCallback and
    // SetAllowWasmCodeGenerationCallback (protocol_agents.zig).
    .code_generation_checks = .native,
    // The construct callback sees NewTarget (FunctionCallbackInfo::NewTarget).
    .html_constructor = .native,
    // ObjectTemplate::SetAccessCheckCallbackAndHandler on the Window global
    // and Location templates, per-realm security tokens, and
    // FunctionTemplate::SetAcceptAnyReceiver (cross_origin.zig).
    .cross_origin_objects = .emulated,
    // The binding of each CrossOriginProperties(Window) member, the
    // indexed and named getters and the opener setter call the realm's
    // report_window_access (protocol_realms.reportWindowAccess).
    .window_access_reporting = .native,
    // Isolate::SetWasmStreamingCallback: V8 defines compileStreaming and
    // instantiateStreaming and hands each fulfilled source to the host
    // (protocol_webassembly.zig).
    .webassembly_streaming = .native,
    // runtime.instance_lifecycle.markWrapped where the instance is written
    // into the object: template_registry.wrapInstanceAsV8Object (every
    // outcome of its cache step), interface.zig setInstance (constructors,
    // custom element construction and upgrade), and the Window and worker
    // global bindings
    // (tests/v8/wrap_tracking_test.zig).
    .wrap_tracking = .native,
    // AgentOptions.clock: CranePlatform's CurrentClockTimeMilli* read the
    // current isolate's clock (v8_wrapper.cpp IsolateData), which Date reads
    // (JSDate::CurrentTimeValue).
    .host_clock = .native,
    // AgentOptions.random_seed: the isolate's own random number generator,
    // which seeds Math.random per context (math-random.cc), is seeded from
    // the agent's seed through V8::SetEntropySource (v8_wrapper.cpp
    // craneEntropySource), not the process-wide --random-seed.
    .seeded_random = .native,
    // REPL mode through an in-process inspector session of the agent's own
    // (protocol_repl.zig): Runtime.evaluate with replMode, as Deno's REPL
    // does - V8's REPL scripts (v8::debug::EvaluateGlobal's repl mode) are
    // public only through the inspector.
    .repl_mode = .native,
    // AgentOptions.external_memory: the change of the host's figure goes to
    // the agent's v8::ExternalMemoryAccounter at the outermost binding exit
    // and each microtask checkpoint (external_memory.zig); V8 counts it
    // toward its global allocation limit, starts incremental marking when
    // that is reached and collects when it is overshot by a large margin
    // (V8 15.7 heap.cc Heap::UpdateExternalMemory).
    .external_memory = .native,
    // The figure is told in time for V8's next limits: at the end of a
    // full collection's marking (the node anchors' weak processing) the
    // owner of the counts says which trees die with the wrappers found
    // dead, and one ExternalMemoryAccounter::Decrease takes them off V8's
    // count before Heap::RecomputeLimits (external_memory.zig endOfMarking,
    // node_wrappers.zig markedCallback).
    .external_memory_at_collection = .native,
    // Node wrapper reachability (the wrapper redesign, design 3.3): the walk
    // alone keeps trees (dom.wrapper_tracing, reached from NodeAnchor::Trace,
    // HolderAnchor::Trace and the anchors' registry in cppgc's atomic pause:
    // Blink's Node::Trace). P7 deleted node tracing's JS edges, so the host's
    // joinOpaqueRoot / leaveOpaqueRoot / keepOpaqueRoot calls for nodes
    // compile out here (they are the .emulated engines' path).
    .wrapper_tracing = .native,
    // V8's inspector (protocol_inspector.zig), with -Dcdp only: without it
    // the per-session machinery compiles out; the REPL's use of the agent's
    // inspector (repl_mode) stays.
    .inspector_protocol = if (@import("build_options").cdp) .native else .unsupported,
    // AgentOptions.memory_limit (ResourceConstraints' old generation) and
    // HostHooks.scriptExceededMemoryLimit: an isolate that reaches its
    // heap limit is killed, not the process (memory_limit.zig; GH #418).
    .memory_limit = .native,
};

/// Every operation is V8 code: a test binary that compiles them all links V8.
pub const links_engine = true;

/// HTML "prepare to run script" entered `realm`: undone by "clean up".
pub const ScriptScope = protocol_scripts.ScriptScope;
pub const NodeWrapperSlot = @import("node_wrappers.zig").NodeWrapperSlot;
/// engine.Tracer: the collection's cppgc visitor and the agent's registry.
pub const Tracer = @import("node_wrappers.zig").Tracer;

// ============================================================================
// Helpers
// ============================================================================

/// The adapter's internal errors (runtime.EngineError) as the protocol's:
/// its own failure codes (NoEngine, PromiseError, ...) are all the engine
/// failing.
fn protocolError(err: EngineError) Error {
    return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        error.TypeError => error.TypeError,
        error.ExceptionPending => error.ExceptionPending,
        error.DataCloneError => error.DataCloneError,
        error.NotSupported => error.NotSupported,
        error.NoEngine,
        error.OperationFailed,
        error.PromiseError,
        error.AsyncIteratorError,
        error.RegistrationFailed,
        error.ObjectCreationFailed,
        => error.OperationFailed,
    };
}

fn owned(value: JSValue) Owned {
    return .{ .value = value };
}

/// An OWNED handle for a Global the FFI made.
fn ownedGlobal(ptr: *anyopaque) Owned {
    return owned(realm_entry.owned(ptr));
}

fn handleOf(value: JSValue) ?*ffi.Value {
    return switch (value) {
        .handle => |h| @ptrCast(@alignCast(h.ptr)),
        else => null,
    };
}

fn isolateOf(agent: *Agent) *ffi.Isolate {
    return @ptrCast(@alignCast(agent));
}

/// Enter `realm` for an adapter function that works on the current context.
fn enter(realm: Context) Error!realm_entry.Entered {
    return realm_entry.enter(realm) catch |err| protocolError(err);
}

/// `isolate` made the current one, until `leave`, for an adapter function
/// whose V8 calls open their own HandleScope and need no context: no
/// Context::Enter, no HandleScope of its own.
const IsolateEntered = struct {
    isolate: *ffi.Isolate,
    entered: bool,

    fn leave(self: IsolateEntered) void {
        if (self.entered) ffi.v8_Isolate_Exit(self.isolate);
    }
};

fn enterIsolate(isolate: *ffi.Isolate) IsolateEntered {
    const entered = ffi.v8_Isolate_GetCurrent() != isolate;
    if (entered) ffi.v8_Isolate_Enter(isolate);
    return .{ .isolate = isolate, .entered = entered };
}

/// An operation that cannot fail, reached before it is built: fail loudly.
fn notImplemented(comptime operation: []const u8, comptime section: []const u8) noreturn {
    @panic("engine." ++ operation ++ " is not implemented on V8 yet (TODO(protocol): design " ++ section ++ ")");
}

// ============================================================================
// 4.1 Engine and agents
// ============================================================================

/// V8's platform, made now on the calling thread - the process's main
/// thread, before it creates any other - so V8 runs with thread isolation
/// where the CPU has memory protection keys (v8_wrapper.cpp CranePlatform).
pub fn initializeBeforeThreadCreation() void {
    ffi.v8_Platform_InitializeBeforeThreadCreation();
}

pub fn initializeEngine(options: engine.EngineOptions) Error!void {
    return protocol_agents.initializeEngine(options);
}

/// engine.engineVersion: v8::V8::GetVersion, the version of the V8 this
/// binary links (a static string of V8's).
pub fn engineVersion() error{NotSupported}![]const u8 {
    return std.mem.span(ffi.v8_V8_GetVersion());
}

pub fn deinitializeEngine() void {
    protocol_agents.deinitializeEngine();
}

pub fn createAgent(options: engine.AgentOptions) Error!*Agent {
    return protocol_agents.createAgent(options);
}

/// The agent ends (its hooks forgotten, the adapter's per-isolate modules
/// torn down, its garbage collected) before its isolate is disposed.
pub fn destroyAgent(agent: *Agent) void {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
    // Read before endAgent forgets the agent's record.
    const entered_for_life = protocol_agents.enteredForLife(isolate);
    protocol_agents.endAgent(agent);
    // The entry createAgent made for the agent's life, last: every realm's
    // own entry is gone by now, so it is the thread's current one - an agent
    // ended out of the order its thread made its agents in would leave
    // another isolate current under a stale entry.
    if (entered_for_life) {
        if (ffi.v8_Isolate_GetCurrent() != isolate) std.debug.panic("destroyAgent: the agent's isolate is not its thread's current one - an isolate entered after it is still entered", .{});
        ffi.v8_Isolate_Exit(isolate);
    }
    worker_realm.destroyAgent(agent);
}

/// engine.releaseNodeWrappers: the agent's node wrappers end - every one's
/// slot severed and emptied, its counted reference let go - and no node is
/// wrapped from here on (node_wrappers.releaseNodeWrappers; the wrapper
/// redesign, design 4.9). The isolate is entered for the call.
pub fn releaseNodeWrappers(agent: *Agent) void {
    const isolate = isolateOf(agent);
    const entering = ffi.v8_Isolate_GetCurrent() != isolate;
    if (entering) ffi.v8_Isolate_Enter(isolate);
    defer if (entering) ffi.v8_Isolate_Exit(isolate);
    @import("node_wrappers.zig").releaseNodeWrappers(isolate);
}

pub fn agentRestoredFromSnapshot(agent: *Agent) bool {
    return protocol_agents.restoredFromSnapshot(agent);
}

pub fn agentHost(agent: *Agent) ?*anyopaque {
    return protocol_agents.agentHost(agent);
}

pub fn hostStateOf(agent: *Agent) ?*engine.HostState {
    return protocol_agents.hostStateOf(agent);
}

pub fn deferredTeardownOf(agent: *Agent) ?*engine.DeferredTeardown {
    return protocol_agents.deferredTeardownOf(isolateOf(agent));
}

/// The protocol's contract: whether `agent`'s JavaScript execution context
/// stack is non-empty. Only the current agent can have one on this thread;
/// then a realm execution context the host pushed ("prepare to run script",
/// not yet cleaned up) or a JavaScript frame is on it - the test "clean up
/// after running script" makes. Being entered is not running script: the
/// page's agent is entered for its whole life, and answering yes for that
/// skipped every "if the JavaScript execution context stack is empty,
/// perform a microtask checkpoint" step of the HTML parser.
pub fn hasRunningScript(agent: *Agent) bool {
    if (!worker_realm.hasRunningScript(agent)) return false;
    return protocol_scripts.hasPreparedScript(isolateOf(agent)) or ffi.v8_Isolate_HasJavaScriptOnStack(isolateOf(agent));
}

pub fn hasPendingEngineWork(agent: *Agent) bool {
    return worker_realm.hasPendingEngineWork(agent);
}

pub fn runEngineTasks(agent: *Agent) bool {
    // [memory_limit] A killed agent's engine tasks - a FinalizationRegistry's
    // cleanup, a WebAssembly compilation's end - would run its script: they
    // wait, and go with the agent (memory_limit.zig; GH #418).
    if (protocol_agents.memoryLimitExceeded(isolateOf(agent))) return false;
    return worker_realm.runEngineTasks(agent);
}
pub fn nextEngineTaskDelay(agent: *Agent) ?u64 {
    var delay: u64 = undefined;
    return if (ffi.v8_Isolate_NextForegroundTaskDelay(isolateOf(agent), &delay)) delay else null;
}

/// A realm's agent is its isolate (context_manager records it so).
/// LowMemoryNotification: a full, synchronous collection.
pub fn requestGarbageCollection(agent: *Agent) void {
    // "As completely as the engine can": what the collection found dead is
    // finalized, and the trees it queued for deferred teardown are freed,
    // before it returns - unless a DOM algorithm is on the agent's stack
    // (TestUtils.gc() from script is itself a binding entry; a getter a
    // binding's conversion ran may call it), when both run at the outermost
    // binding exit instead, before script resumes: a frame below may hold an
    // object the collection found dead (dom_algorithm.zig; refcount design
    // 9, risk 4; GitHub #505, finalizer_safe_point.zig).
    if (protocol_agents.deferredTeardownOf(isolateOf(agent))) |queue| {
        if (queue.oweRequestedCollection()) {
            protocol_agents.collectGarbageOwing(agent);
            return;
        }
    }
    protocol_agents.collectGarbageNow(agent);
    protocol_agents.drainDeferredTeardown(agent);
}

pub fn notifyMemoryPressure(agent: *Agent, level: engine.MemoryPressure) void {
    protocol_agents.notifyMemoryPressure(agent, level);
}

// ============================================================================
// 4.2 Realms
// ============================================================================

pub fn createWindowRealm(options: *const engine.WindowRealmOptions) Error!Context {
    return protocol_realms.createWindowRealm(options);
}

pub fn destroyWindowRealm(realm: Context, how: engine.WindowRealmEnd) void {
    protocol_realms.destroyWindowRealm(realm, how);
}

pub fn detachWindowRealm(realm: Context) void {
    protocol_realms.detachWindowRealm(realm);
}

/// engine.windowDocumentChanged: the cached `document` of each of the
/// Window's realms points at its new Document (protocol_realms).
pub fn windowDocumentChanged(window: *engine.Instance) Error!void {
    return protocol_realms.windowDocumentChanged(window);
}

/// engine.documentNamedPropertyChanged: Document's binding keeps the named
/// shadow of a name its prototype chain has on each wrapper of `document`
/// (interface.zig, `shadows_as_own_properties`).
pub fn documentNamedPropertyChanged(document: *engine.Instance, property_name: []const u8) Error!void {
    return @import("interface_bindings.zig").Document.syncNamedShadow(document, property_name);
}

pub fn createWorkerRealm(agent: *Agent, options: *const engine.WorkerRealmOptions) Error!engine.WorkerRealm {
    return worker_realm.createWorkerRealm(agent, options.*) catch |err| protocolError(err);
}

pub fn destroyWorkerRealm(realm: Context, retire: ?engine.RealmSteps, data: ?*anyopaque) void {
    worker_realm.destroyWorkerRealm(realm, retire, data);
}

pub fn createWorkletRealm(agent: *Agent, options: *const engine.WorkletRealmOptions) Error!engine.WorkletRealm {
    return worklet_realm.createWorkletRealm(agent, options.*) catch |err| protocolError(err);
}

pub fn destroyWorkletRealm(realm: Context) void {
    worklet_realm.destroyWorkletRealm(realm);
}

pub fn currentRealm() ?Context {
    return current_realm.currentRealm();
}

pub fn entryRealm() ?Context {
    return protocol_realms.entryRealm();
}

pub fn incumbentRealm() ?Context {
    return protocol_realms.incumbentRealm();
}

pub fn functionRealm(value: JSValue) ?Context {
    return protocol_realms.functionRealm(value);
}

pub fn installWindowOperations(realm: Context, operations: *const engine.WindowOperations) Error!void {
    return page_realm.installWindowOperations(realm, operations) catch |err| protocolError(err);
}

pub fn defineBuiltinFunction(realm: Context, function_name: []const u8, length: u32, function: *const engine.BuiltinFunction) Error!void {
    return worker_realm.defineBuiltinFunction(realm, function_name, length, function) catch |err| protocolError(err);
}

pub fn globalBuiltinFunction(realm: Context, key: []const u8, function_name: []const u8, length: u32, function: *const engine.BuiltinFunction) Error!engine.Owned {
    return protocol_realms.globalBuiltinFunction(realm, key, function_name, length, function);
}

// ============================================================================
// 4.2a Isolated worlds (protocol_worlds.zig)
// ============================================================================

pub fn createWorldRealm(main: Context, options: *const engine.WorldRealmOptions) Error!Context {
    return protocol_worlds.createWorldRealm(main, options);
}

pub fn worldRealmFor(main: Context, world: engine.WorldId) ?Context {
    return protocol_worlds.worldRealmFor(main, world);
}

pub fn worldOf(realm: Context) engine.WorldId {
    return protocol_worlds.worldOf(realm);
}

pub fn mainRealmOf(realm: Context) Context {
    return protocol_worlds.mainRealmOf(realm);
}

pub fn worldInfoOf(realm: Context) ?engine.WorldInfo {
    return protocol_worlds.worldInfoOf(realm);
}

pub fn worldRealmsOf(main: Context, out: []Context) usize {
    return protocol_worlds.worldRealmsOf(main, out);
}

pub fn installWorldObserver(agent: *Agent, observer: ?*const engine.WorldObserver, host: ?*anyopaque) void {
    protocol_worlds.installWorldObserver(agent, observer, host);
}

// ============================================================================
// 4.2b Inspector protocol [inspector_protocol] (protocol_inspector.zig)
// ============================================================================

pub fn installInspectorClient(agent: *Agent, client: ?*const engine.InspectorClient) void {
    protocol_inspector.installInspectorClient(agent, client);
}

pub fn inspectorConnect(agent: *Agent, group: engine.InspectorGroup, channel: engine.InspectorChannel) Error!*engine.InspectorSession {
    return protocol_inspector.inspectorConnect(agent, group, channel);
}

pub fn inspectorConnectWithState(agent: *Agent, group: engine.InspectorGroup, channel: engine.InspectorChannel, state: []const u8) Error!*engine.InspectorSession {
    return protocol_inspector.inspectorConnectWithState(agent, group, channel, state);
}

pub fn inspectorSessionState(session: *engine.InspectorSession, allocator: std.mem.Allocator) Error![]u8 {
    return protocol_inspector.inspectorSessionState(session, allocator);
}

pub fn inspectorDisconnect(session: *engine.InspectorSession) void {
    protocol_inspector.inspectorDisconnect(session);
}

pub fn inspectorDispatch(session: *engine.InspectorSession, message: []const u8) void {
    protocol_inspector.inspectorDispatch(session, message);
}

pub fn inspectorCanDispatch(method: []const u8) bool {
    return protocol_inspector.inspectorCanDispatch(method);
}

pub fn inspectorContextCreated(context: *const engine.InspectorContext) Error!i64 {
    return protocol_inspector.inspectorContextCreated(context);
}

pub fn inspectorContextDestroyed(realm: Context) void {
    protocol_inspector.inspectorContextDestroyed(realm);
}

pub fn inspectorResetGroup(agent: *Agent, group: engine.InspectorGroup) void {
    protocol_inspector.inspectorResetGroup(agent, group);
}

pub fn inspectorContextId(realm: Context) ?i64 {
    return protocol_inspector.inspectorContextId(realm);
}

pub fn inspectorRealmOfContextId(agent: *Agent, id: i64) ?Context {
    return protocol_inspector.inspectorRealmOfContextId(agent, id);
}

pub fn inspectorWrap(session: *engine.InspectorSession, realm: Context, value: JSValue, object_group: []const u8, allocator: std.mem.Allocator) Error![]u8 {
    return protocol_inspector.inspectorWrap(session, realm, value, object_group, allocator);
}

pub fn inspectorUnwrap(session: *engine.InspectorSession, object_id: []const u8) Error!?engine.InspectorUnwrapped {
    return protocol_inspector.inspectorUnwrap(session, object_id);
}

pub fn inspectorUnwrapWithGroup(session: *engine.InspectorSession, object_id: []const u8, allocator: std.mem.Allocator) Error!?engine.InspectorUnwrappedWithGroup {
    return protocol_inspector.inspectorUnwrapWithGroup(session, object_id, allocator);
}

pub fn inspectorFunctionLocation(realm: Context, callback: JSValue) Error!?engine.InspectorFunctionLocation {
    return protocol_inspector.inspectorFunctionLocation(realm, callback);
}

pub fn inspectorConsoleMessage(realm: Context, method: []const u8, args: []const JSValue) void {
    protocol_inspector.inspectorConsoleMessage(realm, method, args);
}

pub fn inspectorExceptionThrown(realm: Context, exception: JSValue, details: *const engine.InspectorExceptionDetails) u32 {
    return protocol_inspector.inspectorExceptionThrown(realm, exception, details);
}

pub fn inspectorExceptionRevoked(realm: Context, exception_id: u32, message: []const u8) void {
    protocol_inspector.inspectorExceptionRevoked(realm, exception_id, message);
}

pub fn inspectorCaptureStack(realm: Context) ?*engine.InspectorStack {
    return protocol_inspector.inspectorCaptureStack(realm);
}

pub fn inspectorReleaseStack(stack: *engine.InspectorStack) void {
    protocol_inspector.inspectorReleaseStack(stack);
}

pub fn inspectorStackTrace(agent: *Agent, max_frames: u32, allocator: std.mem.Allocator) Error!?[]u8 {
    return protocol_inspector.inspectorStackTrace(agent, max_frames, allocator);
}

// ============================================================================
// 4.3 Running script
// ============================================================================

/// engine.holdTeardowns' rule that a hold never spans script, checked in
/// Debug builds where this adapter runs script: the operations below that
/// run a script, a module, a callback, a realm's steps or a microtask
/// checkpoint. Blink's ScriptForbiddenScope
/// (third_party/blink/renderer/platform/bindings/script_forbidden_scope.h)
/// is checked the same way, at Blink's own script entry points
/// (V8ScriptRunner). V8's v8::Isolate::DisallowJavascriptExecutionScope
/// cannot serve: it also refuses the builtins V8's API invokes - v8::Set::Add,
/// which a new wrapper's tree edges use - and a walk legitimately wraps the
/// node a range moves to (lane rangeuaf).
fn forbidScriptInHold(realm: Context) void {
    if (builtin.mode != std.builtin.OptimizeMode.Debug) return;
    if (@import("wrapper_cache.zig").teardownsHeldInRealm(realm)) @panic("script inside a teardown hold (engine.holdTeardowns)");
}

fn forbidScriptInAgentHold(agent: *Agent) void {
    if (builtin.mode != std.builtin.OptimizeMode.Debug) return;
    const holds = protocol_agents.teardownHoldsOf(isolateOf(agent)) orelse return;
    if (holds.count != 0) @panic("script inside a teardown hold (engine.holdTeardowns)");
}

pub fn runClassicScript(realm: Context, source: engine.ScriptSource, url: []const u8, host_defined: ?*anyopaque, reporter: engine.Reporter) Error!void {
    return runClassicScriptWithOptions(realm, source, url, .{ .host_defined = host_defined }, reporter);
}

pub fn runClassicScriptWithOptions(realm: Context, source: engine.ScriptSource, url: []const u8, options: engine.ClassicScriptOptions, reporter: engine.Reporter) Error!void {
    forbidScriptInHold(realm);
    return protocol_scripts.runClassicScriptWithOptions(realm, source, url, options, reporter);
}

pub fn runClassicScriptRethrowingErrors(realm: Context, source: engine.ScriptSource, url: []const u8, host_defined: ?*anyopaque, muted_errors: bool) Error!void {
    forbidScriptInHold(realm);
    return protocol_scripts.runClassicScriptRethrowingErrors(realm, source, url, host_defined, muted_errors);
}

pub fn evaluateClassicScript(realm: Context, source: engine.ScriptSource, url: []const u8, host_defined: ?*anyopaque, reporter: engine.Reporter) Error!Owned {
    forbidScriptInHold(realm);
    return protocol_scripts.evaluateClassicScript(realm, source, url, host_defined, reporter);
}

pub fn evaluateClassicScriptToString(realm: Context, source: engine.ScriptSource, url: []const u8, host_defined: ?*anyopaque, allocator: Allocator, reporter: engine.Reporter) Error![]u8 {
    forbidScriptInHold(realm);
    return protocol_scripts.evaluateClassicScriptToString(realm, source, url, host_defined, allocator, reporter);
}

pub fn evaluateReplScript(realm: Context, source: []const u8, steps: *const engine.PromiseReactionSteps, data: ?*anyopaque) Error!engine.ReplInput {
    forbidScriptInHold(realm);
    return protocol_repl.evaluateReplScript(realm, source, steps, data);
}

pub fn compileEventHandler(realm: Context, source: *const engine.EventHandlerSource, reporter: engine.Reporter) Error!?Owned {
    return protocol_scripts.compileEventHandler(realm, source, reporter);
}

pub fn prepareToRunScript(realm: Context) Error!ScriptScope {
    return protocol_scripts.prepareToRunScript(realm);
}

pub fn cleanUpAfterRunningScript(scope: ScriptScope) void {
    protocol_scripts.cleanUpAfterRunningScript(scope);
}

pub fn runInRealm(realm: Context, steps: engine.RealmSteps, data: ?*anyopaque) Error!void {
    forbidScriptInHold(realm);
    return v8_engine.v8RunInRealm(realm, steps, data) catch |err| protocolError(err);
}

pub fn runTaskInRealm(realm: Context, steps: engine.RealmSteps, data: ?*anyopaque) Error!void {
    forbidScriptInHold(realm);
    return v8_engine.v8RunTaskInRealm(realm, steps, data) catch |err| protocolError(err);
}

pub fn performMicrotaskCheckpoint(agent: *Agent) Error!void {
    forbidScriptInAgentHold(agent);
    protocol_agents.performMicrotaskCheckpoint(agent);
}

pub fn queueMicrotask(agent: *Agent, steps: engine.RealmSteps, data: ?*anyopaque) Error!void {
    return protocol_agents.queueMicrotask(agent, steps, data);
}

pub fn queueAgentMicrotask(realm: Context, steps: engine.RealmSteps, data: ?*anyopaque) Error!void {
    return protocol_agents.queueAgentMicrotask(realm, steps, data);
}

pub fn extractErrorInformation(realm: Context, value: JSValue, allocator: Allocator) Error!engine.ErrorInfo {
    return protocol_scripts.extractErrorInformation(realm, value, allocator);
}

pub fn runningScriptLocation(agent: *Agent, allocator: Allocator) Error!?engine.ScriptLocation {
    return protocol_scripts.runningScriptLocation(agent, allocator);
}

pub fn functionDefinitionLocation(realm: Context, function: JSValue, allocator: Allocator) Error!?engine.FunctionDefinitionLocation {
    return protocol_scripts.functionDefinitionLocation(realm, function, allocator);
}

pub const parseModule = protocol_modules.parseModule;
pub const parseJSONModule = protocol_modules.parseJSONModule;
pub const createDefaultExportSyntheticModule = protocol_modules.createDefaultExportSyntheticModule;
pub const moduleRequests = protocol_modules.moduleRequests;
pub const linkModule = protocol_modules.linkModule;
pub fn evaluateModule(realm: Context, record: *engine.ModuleRecord) Error!engine.ModuleEvaluation {
    forbidScriptInHold(realm);
    return protocol_modules.evaluateModule(realm, record);
}
pub const finishDynamicImport = protocol_modules.finishDynamicImport;
pub const discardDynamicImport = protocol_modules.discardDynamicImport;
pub const releaseModuleRecord = protocol_modules.releaseModuleRecord;

// ============================================================================
// 4.4 Invoking callbacks
// ============================================================================

const protocol_callbacks = @import("protocol_callbacks.zig");

// WebIDL "invoke a callback function" (3.12) step 14, "Return", under
// "report": 14.1 clean up after running a callback, 14.2 clean up after
// running script, and only then 14.6.2 report an exception for the realm's
// global object ("call a user object's operation", 3.11: 15.1, 15.2, then
// 15.4.2). The invocation keeps what it threw
// (protocol_callbacks.DeferredReport), and the report runs here once the
// invocation is over - its DOM-algorithm scope too, which is what this
// adapter's clean up reads to know whether the JavaScript execution context
// stack is empty (protocol_callbacks.outermostCallbackCall): the "error"
// event's listeners then run at their caller's depth, as the spec has them,
// and each performs its own microtask checkpoint when that stack is empty.
// Deferred calls run last first: `leaveCallback`, then `deferred.run`.

pub fn invokeCallbackFunction(realm: Context, identifier: []const u8, callback: *const engine.CallbackFunction, this_arg: engine.CallbackThis, args: []const JSValue, behavior: engine.ExceptionBehavior) Error!engine.Completion {
    forbidScriptInHold(realm);
    // 14.6.2, after the invocation (above).
    var deferred: protocol_callbacks.DeferredReport = .{};
    defer deferred.run();
    // A native algorithm calls script: a DOM algorithm on the agent's stack
    // until the callback returns to it (dom_algorithm.zig, risk 4).
    const algorithm = dom_algorithm.enterCallback(realm);
    defer dom_algorithm.leaveCallback(algorithm);
    return protocol_callbacks.invokeCallbackFunction(realm, identifier, callback, this_arg, args, behavior, &deferred);
}

pub fn constructCallbackFunction(realm: Context, identifier: []const u8, callback: *const engine.CallbackFunction, args: []const JSValue) Error!engine.Completion {
    forbidScriptInHold(realm);
    // A native algorithm calls script: a DOM algorithm on the agent's stack
    // until the callback returns to it (dom_algorithm.zig, risk 4).
    const algorithm = dom_algorithm.enterCallback(realm);
    defer dom_algorithm.leaveCallback(algorithm);
    return protocol_callbacks.constructCallbackFunction(realm, identifier, callback, args);
}

pub fn callUserObjectOperation(realm: Context, identifier: []const u8, callback: *const engine.CallbackInterface, operation: []const u8, this_arg: engine.CallbackThis, args: []const JSValue, behavior: engine.ExceptionBehavior) Error!engine.Completion {
    forbidScriptInHold(realm);
    // 15.4.2, after the invocation (above invokeCallbackFunction).
    var deferred: protocol_callbacks.DeferredReport = .{};
    defer deferred.run();
    // A native algorithm calls script: a DOM algorithm on the agent's stack
    // until the callback returns to it (dom_algorithm.zig, risk 4).
    const algorithm = dom_algorithm.enterCallback(realm);
    defer dom_algorithm.leaveCallback(algorithm);
    return protocol_callbacks.callUserObjectOperation(realm, identifier, callback, operation, this_arg, args, behavior, &deferred);
}

pub fn invokeCallbackFunctionAs(comptime R: type, comptime return_options: engine.ReturnOptions, realm: Context, callback: *const engine.CallbackFunction, this_arg: engine.CallbackThis, args: anytype, behavior: engine.ExceptionBehavior, allocator: std.mem.Allocator) Error!engine.Returned(R) {
    forbidScriptInHold(realm);
    // 14.6.2, after the invocation (above invokeCallbackFunction).
    var deferred: protocol_callbacks.DeferredReport = .{};
    defer deferred.run();
    const algorithm = dom_algorithm.enterCallback(realm);
    defer dom_algorithm.leaveCallback(algorithm);
    return protocol_callbacks.invokeCallbackFunctionAs(R, return_options, realm, callback, this_arg, args, behavior, allocator, &deferred);
}

pub fn invokeCallbackFunctionToPromise(comptime resolution: engine.PromiseResolution, comptime identifier: []const u8, realm: Context, callback: *const engine.CallbackFunction, this_arg: engine.CallbackThis, args: anytype) Error!Owned {
    forbidScriptInHold(realm);
    const algorithm = dom_algorithm.enterCallback(realm);
    defer dom_algorithm.leaveCallback(algorithm);
    return protocol_callbacks.invokeCallbackFunctionToPromise(resolution, identifier, realm, callback, this_arg, args);
}

pub fn constructCallbackFunctionAs(comptime R: type, comptime return_options: engine.ReturnOptions, realm: Context, callback: *const engine.CallbackFunction, args: anytype, allocator: std.mem.Allocator) Error!engine.Returned(R) {
    forbidScriptInHold(realm);
    const algorithm = dom_algorithm.enterCallback(realm);
    defer dom_algorithm.leaveCallback(algorithm);
    return protocol_callbacks.constructCallbackFunctionAs(R, return_options, realm, callback, args, allocator);
}

pub fn callUserObjectOperationAs(comptime R: type, comptime return_options: engine.ReturnOptions, realm: Context, callback: *const engine.CallbackInterface, operation: []const u8, this_arg: engine.CallbackThis, args: anytype, behavior: engine.ExceptionBehavior, allocator: std.mem.Allocator) Error!engine.Returned(R) {
    forbidScriptInHold(realm);
    // 15.4.2, after the invocation (above invokeCallbackFunction).
    var deferred: protocol_callbacks.DeferredReport = .{};
    defer deferred.run();
    const algorithm = dom_algorithm.enterCallback(realm);
    defer dom_algorithm.leaveCallback(algorithm);
    return protocol_callbacks.callUserObjectOperationAs(R, return_options, realm, callback, operation, this_arg, args, behavior, allocator, &deferred);
}

pub fn convertFromJS(comptime T: type, comptime options: engine.ReturnOptions, realm: Context, value: JSValue, allocator: std.mem.Allocator) Error!engine.Returned(T) {
    forbidScriptInHold(realm);
    const algorithm = dom_algorithm.enterCallback(realm);
    defer dom_algorithm.leaveCallback(algorithm);
    return protocol_callbacks.convertFromJS(T, options, realm, value, allocator);
}

pub fn releaseReturned(comptime R: type, allocator: std.mem.Allocator, held: engine.Held(R)) void {
    protocol_callbacks.releaseReturned(R, allocator, held);
}

/// In `realm`'s agent: a realm that cannot be entered reads nothing.
pub fn isCallable(realm: Context, value: JSValue) bool {
    const entered = enter(realm) catch return false;
    defer entered.leave();
    return worker_realm.isCallable(value);
}

/// In `realm`'s agent, as isCallable.
pub fn isConstructor(realm: Context, value: JSValue) bool {
    const entered = enter(realm) catch return false;
    defer entered.leave();
    return worker_realm.isConstructor(value);
}

pub const keepCallbackFunction = protocol_callbacks.keepCallbackFunction;
pub const keepCallbackInterface = protocol_callbacks.keepCallbackInterface;
pub const keepCallbackFunctionTraced = protocol_callbacks.keepCallbackFunctionTraced;
pub const keepCallbackInterfaceTraced = protocol_callbacks.keepCallbackInterfaceTraced;
pub const keepValueTraced = protocol_tracing.keepValueTraced;
pub const noteUnwrappedTracedOwner = protocol_tracing.noteUnwrappedTracedOwner;
pub const forgetUnwrappedTracedOwner = protocol_tracing.forgetUnwrappedTracedOwner;
pub const tracedHoldValue = protocol_tracing.tracedHoldValue;
pub const tracedHoldIsEmpty = protocol_tracing.tracedHoldIsEmpty;
pub const releaseTracedHold = protocol_tracing.releaseTracedHold;
pub const traceHeld = protocol_tracing.traceHeld;
pub const traceWrapperOf = protocol_tracing.traceWrapperOf;

const protocol_weak_holds = @import("protocol_weak_holds.zig");
pub const keepValueWeak = protocol_weak_holds.keepValueWeak;
pub const weakHoldValue = protocol_weak_holds.weakHoldValue;
pub const weakHoldIs = protocol_weak_holds.weakHoldIs;
pub const weakHoldIsEmpty = protocol_weak_holds.weakHoldIsEmpty;
pub const releaseWeakHold = protocol_weak_holds.releaseWeakHold;

// ============================================================================
// 4.5 ECMAScript values
// ============================================================================

const protocol_values = @import("protocol_values.zig");
const protocol_script_stream = @import("protocol_script_stream.zig");
pub const getProperty = protocol_values.getProperty;
pub const setProperty = protocol_values.setProperty;
pub const defineOwnProperty = protocol_values.defineOwnProperty;
pub const hasProperty = protocol_values.hasProperty;
pub const hasOwnProperty = protocol_values.hasOwnProperty;
pub const thisTimeValue = protocol_values.thisTimeValue;
pub const isArrayExoticObject = protocol_values.isArrayExoticObject;
pub const objectKind = protocol_values.objectKind;
pub const collectionEntries = protocol_values.collectionEntries;
pub const createDate = protocol_values.createDate;
pub const typeOf = protocol_values.typeOf;
pub const sameValue = protocol_values.sameValue;
pub const identityHash = protocol_weak_holds.identityHash;
pub const toBoolean = protocol_values.toBoolean;

pub fn retainValue(realm: Context, value: JSValue) Error!Owned {
    switch (value) {
        // No engine resource to hold: by value, with nothing entered, so a
        // realm with no engine behind it (a host's stack context) will do.
        .undefined, .null, .boolean, .number => return .{ .value = value },
        else => {},
    }
    const entered = try enter(realm);
    defer entered.leave();
    // A platform object: its wrapper in its relevant realm.
    return support.owned(try support.ownGlobal(entered, value));
}

pub fn releaseValue(value: Owned) void {
    v8_engine.v8ReleaseValue(value.value);
}

pub fn throwValue(realm: Context, value: JSValue) Error!void {
    const entered = try enter(realm);
    defer entered.leave();
    const relevant = try support.Relevant.of(entered.isolate, value);
    defer relevant.release();
    return value_operations.throwValue(realm, relevant.value) catch |err| protocolError(err);
}

pub const completionOf = @import("protocol_completion.zig").completionOf;

/// The innermost binding catch scope's exception set aside around `steps`
/// (v8_wrapper.cpp, "Binding catch scopes"): V8 hands a thrown exception only
/// to a TryCatch made before the throw, so the binding dispatches every
/// [CEReactions] member in one, and this sets aside and restores what it
/// holds.
pub fn withPendingExceptionSetAside(agent: *Agent, steps: *const fn (data: ?*anyopaque) void, data: ?*anyopaque) Error!void {
    const Trampoline = struct {
        steps: *const fn (data: ?*anyopaque) void,
        data: ?*anyopaque,
        fn call(raw: ?*anyopaque) callconv(.c) void {
            const self: *@This() = @ptrCast(@alignCast(raw.?));
            self.steps(self.data);
        }
    };
    var trampoline: Trampoline = .{ .steps = steps, .data = data };
    switch (ffi.v8_WithBindingExceptionSetAside(isolateOf(agent), Trampoline.call, &trampoline)) {
        // The steps ran - 1: and a termination began inside them, which stays
        // in force for the caller's script to unwind. Not an error: an error
        // says the steps did not run, and a [CEReactions] end told that pops
        // the scope the steps already popped (GH #468).
        0, 1 => return,
        // Pending outside any binding catch scope: V8 cannot reach it.
        -1 => return error.NotSupported,
        // Terminating before the steps: nothing ran.
        else => return error.ExceptionPending,
    }
}

pub const parseJsonToValue = protocol_values.parseJsonToValue;
pub const parseJsonInNewGlobal = protocol_values.parseJsonInNewGlobal;
pub const serializeJsonToBytes = protocol_values.serializeJsonToBytes;
pub const matchesPatternAttribute = protocol_values.matchesPatternAttribute;
pub const regExpCreateCheck = protocol_values.regExpCreateCheck;
pub const regExpBuiltinExecCaptures = protocol_values.regExpBuiltinExecCaptures;
pub const parseTextAsScript = protocol_values.parseTextAsScript;
pub const scriptStreamBegin = protocol_script_stream.scriptStreamBegin;
pub const scriptStreamPush = protocol_script_stream.scriptStreamPush;
pub const scriptStreamEnd = protocol_script_stream.scriptStreamEnd;
pub const scriptStreamState = protocol_script_stream.scriptStreamState;
pub const scriptStreamFinish = protocol_script_stream.scriptStreamFinish;
pub const scriptStreamRelease = protocol_script_stream.scriptStreamRelease;

// ============================================================================
// 4.6 WebIDL: ECMAScript to IDL
// ============================================================================

pub fn convertToDOMString(realm: Context, value: JSValue, allocator: Allocator) Error![]u8 {
    return webidl_conversions.convertToDOMString(realm, value, allocator) catch |err| protocolError(err);
}

pub fn convertToUSVString(realm: Context, value: JSValue, allocator: Allocator) Error![]u8 {
    return webidl_conversions.convertToUSVString(realm, value, allocator) catch |err| protocolError(err);
}

pub fn convertToUnrestrictedDouble(realm: Context, value: JSValue) Error!f64 {
    return webidl_conversions_numeric.convertToUnrestrictedDouble(realm, value) catch |err| protocolError(err);
}

pub fn convertToPlatformObject(realm: Context, value: JSValue) ?*Instance {
    return webidl_conversions.convertToPlatformObject(realm, value);
}

pub fn convertToSequenceOfPlatformObjects(realm: Context, value: JSValue, allocator: Allocator) Error![]*Instance {
    return webidl_conversions.convertToSequenceOfPlatformObjects(realm, value, allocator) catch |err| protocolError(err);
}

/// The conversion's OWNED handles, re-typed as Owned.
pub fn convertToSequenceOfObjects(realm: Context, value: JSValue, allocator: Allocator) Error![]Owned {
    const values = webidl_conversions.convertToSequenceOfObjects(realm, value, allocator) catch |err| return protocolError(err);
    defer allocator.free(values);
    const items = allocator.alloc(Owned, values.len) catch {
        for (values) |item| v8_engine.v8ReleaseValue(item);
        return error.OutOfMemory;
    };
    for (values, items) |item, *out| out.* = owned(item);
    return items;
}

pub fn convertToSequenceOfDOMStrings(realm: Context, value: JSValue, allocator: Allocator) Error!?[][]u8 {
    return webidl_conversions.convertToSequenceOfDOMStrings(realm, value, allocator) catch |err| protocolError(err);
}

pub fn convertToRecordOfStrings(realm: Context, value: JSValue, keys: engine.StringConversion, values: engine.StringConversion, allocator: Allocator) Error![]engine.StringRecordEntry {
    return webidl_conversions.convertToRecordOfStrings(realm, value, keys, values, allocator) catch |err| protocolError(err);
}

pub fn enumerableOwnPropertyKeys(realm: Context, object: JSValue, allocator: Allocator) Error![][]u8 {
    return webidl_conversions.enumerableOwnPropertyKeys(realm, object, allocator) catch |err| protocolError(err);
}

pub fn getCopyOfBufferSourceBytes(realm: Context, value: JSValue, allocator: Allocator) Error!?[]u8 {
    return webidl_conversions.getCopyOfBufferSourceBytes(realm, value, allocator) catch |err| protocolError(err);
}

pub fn getCopyOfAllowSharedBufferSourceBytes(realm: Context, value: JSValue, allocator: Allocator) Error!?[]u8 {
    return webidl_conversions.getCopyOfAllowSharedBufferSourceBytes(realm, value, allocator) catch |err| protocolError(err);
}

/// engine.borrowBufferSourceBytes: an ArrayBuffer's backing store, or a
/// view's window of its ArrayBuffer (a view over an on-heap typed array is
/// given an off-heap store by its Buffer() first, so the address holds) - for
/// a buffer that is not shared. One FFI call: TextDecoder.decode makes it per
/// call.
pub fn borrowBufferSourceBytes(realm: Context, value: JSValue) ?[]const u8 {
    const target = handleOf(value) orelse return null;
    const entered = enter(realm) catch return null;
    defer entered.leave();
    var data: ?*anyopaque = null;
    var length: usize = 0;
    if (!ffi.v8_BufferSource_UnsharedBytes(target, &data, &length)) return null;
    if (length == 0 or data == null) return &.{};
    return @as([*]const u8, @ptrCast(data.?))[0..length];
}

const protocol_conversions = @import("protocol_conversions.zig");
pub const convertToSequence = protocol_conversions.convertToSequence;
pub const convertToSequenceOfStringPairs = protocol_conversions.convertToSequenceOfStringPairs;
pub const iterate = protocol_conversions.iterate;
pub const getIterator = protocol_conversions.getIterator;
pub const iteratorNext = protocol_conversions.iteratorNext;
pub const iteratorReturn = protocol_conversions.iteratorReturn;
pub const iteratorResult = protocol_conversions.iteratorResult;
pub const releaseIteratorRecord = protocol_conversions.releaseIteratorRecord;
pub const keepIteratorRecordTraced = protocol_conversions.keepIteratorRecordTraced;
pub const traceIteratorRecord = protocol_conversions.traceIteratorRecord;

// ============================================================================
// 4.7 WebIDL: IDL to ECMAScript
// ============================================================================

/// Each platform object becomes its wrapper in its relevant realm
/// (support.RelevantList), not the realm the array is made in.
pub fn createSequenceOfValues(realm: Context, values: []const JSValue) Error!Owned {
    const entered = try enter(realm);
    defer entered.leave();
    var relevant: support.RelevantList = undefined;
    try relevant.init(entered.isolate, values);
    defer relevant.release();
    return owned(webidl_conversions.createSequenceOfValues(realm, relevant.slice()) catch |err| return protocolError(err));
}

pub fn createSequenceOfPlatformObjects(realm: Context, instances: []const *Instance) Error!Owned {
    var stack: [16]JSValue = undefined;
    const heap_buf: ?[]JSValue = if (instances.len <= stack.len) null else blk: {
        @branchHint(.cold);
        break :blk realm.allocator.alloc(JSValue, instances.len) catch return error.OutOfMemory;
    };
    defer if (heap_buf) |b| realm.allocator.free(b);
    const values = heap_buf orelse stack[0..instances.len];
    for (instances, values) |instance, *value| value.* = .{ .instance = instance };
    return createSequenceOfValues(realm, values);
}

pub fn createLocationObject(realm: Context, ordinary_target: JSValue) Error!Owned {
    const target = handleOf(ordinary_target) orelse return error.TypeError;
    const entered = try enter(realm);
    defer entered.leave();
    const object = ffi.v8_CreateLocationObject(entered.context(), @ptrCast(target)) orelse return error.OperationFailed;
    return owned(JSValue.fromHandle(object));
}

pub fn createDictionaryObject(realm: Context, members: []const engine.DictionaryMember) Error!Owned {
    const entered = try enter(realm);
    defer entered.leave();
    var stack_values: [16]JSValue = undefined;
    const heap_values: ?[]JSValue = if (members.len <= stack_values.len) null else blk: {
        @branchHint(.cold);
        break :blk realm.allocator.alloc(JSValue, members.len) catch return error.OutOfMemory;
    };
    defer if (heap_values) |b| realm.allocator.free(b);
    const values = heap_values orelse stack_values[0..members.len];
    for (members, values) |member, *value| value.* = member.value;
    var relevant: support.RelevantList = undefined;
    try relevant.init(entered.isolate, values);
    defer relevant.release();
    var stack_members: [16]engine.DictionaryMember = undefined;
    const heap_members: ?[]engine.DictionaryMember = if (members.len <= stack_members.len) null else blk: {
        @branchHint(.cold);
        break :blk realm.allocator.alloc(engine.DictionaryMember, members.len) catch return error.OutOfMemory;
    };
    defer if (heap_members) |b| realm.allocator.free(b);
    const relevant_members = heap_members orelse stack_members[0..members.len];
    for (members, relevant.slice(), relevant_members) |member, value, *out| out.* = .{ .name = member.name, .value = value };
    return owned(value_construction.createDictionaryObject(realm, relevant_members) catch |err| return protocolError(err));
}

pub fn createObservableArray(realm: Context, options: engine.ObservableArrayOptions) Error!JSValue {
    return observable_array.createObservableArray(realm, options) catch |err| protocolError(err);
}

pub fn observableArrayItems(array: JSValue, allocator: Allocator, out: *std.ArrayList(*Instance)) Error!void {
    return observable_array.observableArrayItems(array, allocator, out) catch |err| protocolError(err);
}

/// Entered in the array's realm by its caller's binding (a setter runs in
/// script).
pub fn replaceObservableArrayItems(array: JSValue, values: []const JSValue) Error!void {
    return observable_array.replaceObservableArrayItems(array, values) catch |err| protocolError(err);
}

pub const createFrozenArray = protocol_conversions.createFrozenArray;

pub const createAsyncIterator = @import("protocol_async_iterator.zig").createAsyncIterator;

// ============================================================================
// 4.8 Exceptions
// ============================================================================

/// V8's embedder API reaches no EvalError or URIError intrinsic; those are
/// NotSupported.
pub fn createSimpleException(realm: Context, kind: engine.SimpleExceptionKind, message: []const u8) Error!Owned {
    const adapter_kind: runtime.SimpleExceptionKind = switch (kind) {
        .EvalError => .EvalError,
        .RangeError => .RangeError,
        .ReferenceError => .ReferenceError,
        .TypeError => .TypeError,
        .URIError => .URIError,
        .SyntaxError => return @import("protocol_values.zig").createSyntaxError(realm, message),
    };
    return owned(value_construction.createSimpleException(realm, adapter_kind, message) catch |err| return protocolError(err));
}

pub fn createDOMException(realm: Context, exception_name: []const u8, message: []const u8) Error!Owned {
    return owned(v8_engine.v8CreateDOMException(realm, exception_name, message) catch |err| return protocolError(err));
}

// ============================================================================
// 4.9 Promises
// ============================================================================

pub fn createPromise(realm: Context) Error!engine.PromiseCapability {
    const entered = try enter(realm);
    defer entered.leave();
    const state = v8_engine.v8CreatePromise(@ptrCast(entered.context()), protocol_agents.allocatorOf(entered.isolate)) catch |err| return protocolError(err);
    // The capability owns the promise's Global; capabilityPromise reads it
    // from the state, which every copy of the capability shares.
    return .{ .state = state };
}

pub fn resolvePromise(capability: *engine.PromiseCapability, value: JSValue) Error!void {
    // A detached realm's promise the collector took: nothing to settle, and
    // its context must not be entered (v8_engine.v8CreatePromise).
    if (v8_engine.promiseCollected(@ptrCast(@alignCast(capability.state)))) return;
    // LoAF 4.1, prepended to WebIDL "resolve a promise": record timing info
    // for promise resolver given p and "resolve-promise".
    recordPromiseResolver(capability, .resolve);
    const resolved = switch (value) {
        // Its wrapper in its relevant realm, not the promise's.
        .instance => |instance| blk: {
            const handle: *v8_engine.V8PromiseHandle = @ptrCast(@alignCast(capability.state));
            // The promise's own agent, then its context: never the current
            // isolate in its place ([ruling bfh1-4]; realm_entry.enterContext).
            const entered = realm_entry.enterContext(handle.isolate, handle.context) catch return error.OperationFailed;
            defer entered.leave();
            const wrapper = try support.relevantWrapper(handle.isolate, instance);
            defer ffi.v8_Global_Dispose(wrapper);
            break :blk v8_engine.v8ResolvePromise(capability.state, capability.state, wrapper);
        },
        .handle => |h| v8_engine.v8ResolvePromise(capability.state, capability.state, h.ptr),
        .undefined => v8_engine.v8ResolvePromise(capability.state, capability.state, null),
        else => resolveWithConverted(capability.state, value),
    };
    return resolved catch |err| protocolError(err);
}

/// A primitive or string, converted in the promise's realm - as
/// v8RejectPromiseWithValue converts a reason.
fn resolveWithConverted(state: *anyopaque, value: JSValue) EngineError!void {
    const handle: *v8_engine.V8PromiseHandle = @ptrCast(@alignCast(state));
    // The promise's own agent, then its context ([ruling bfh1-4]).
    const entered = try realm_entry.enterContext(handle.isolate, handle.context);
    defer entered.leave();
    const converted = try realm_entry.EngineValue.of(handle.isolate, handle.context, value);
    defer converted.release();
    if (!ffi.v8_PromiseResolver_Resolve(handle.resolver, handle.context, converted.ptr)) return EngineError.PromiseError;
}

pub fn rejectPromise(capability: *engine.PromiseCapability, reason: JSValue) Error!void {
    const handle: *v8_engine.V8PromiseHandle = @ptrCast(@alignCast(capability.state));
    // A detached realm's promise the collector took: nothing to settle, and
    // its context must not be entered (v8_engine.v8CreatePromise).
    if (v8_engine.promiseCollected(handle)) return;
    // LoAF 4.1, prepended to WebIDL "reject a promise": record timing info
    // for promise resolver given p and "reject-promise".
    recordPromiseResolver(capability, .reject);
    // The promise's own agent, then its context ([ruling bfh1-4]).
    const entered = realm_entry.enterContext(handle.isolate, handle.context) catch return error.OperationFailed;
    defer entered.leave();
    const relevant = try support.Relevant.of(handle.isolate, reason);
    defer relevant.release();
    return v8_engine.v8RejectPromiseWithValue(capability.state, relevant.value) catch |err| protocolError(err);
}

/// HostHooks.recordTimingInfoForPromiseResolver for the capability's
/// promise, whose relevant realm is the context it was made in
/// (`createPromise`). A context the context manager hosts no realm for has
/// no settings object: nothing is recorded.
fn recordPromiseResolver(capability: *engine.PromiseCapability, kind: engine.PromiseResolverKind) void {
    const handle: *v8_engine.V8PromiseHandle = @ptrCast(@alignCast(capability.state));
    protocol_agents.recordTimingInfoForPromiseResolver(handle.isolate, handle.context, kind);
}

pub fn releasePromiseCapability(capability: *engine.PromiseCapability) void {
    const handle: *v8_engine.V8PromiseHandle = @ptrCast(@alignCast(capability.state));
    // v8_Global_Dispose drops the realm tag createPromise put on it. A traced
    // capability has no promise Global: its one hold cell is the resolver's
    // too, ended by v8DestroyPromiseHandle.
    if (!handle.traced and !handle.one_global) ffi.v8_Global_Dispose(@ptrCast(handle.promise));
    v8_engine.v8DestroyPromiseHandle(capability.state, handle.allocator);
}

/// engine.capabilityPromise on V8: the state's promise handle - a Global, or
/// the traced hold cell read as one - null once the collector took it.
pub fn capabilityPromise(capability: *const engine.PromiseCapability) ?JSValue {
    const handle: *const v8_engine.V8PromiseHandle = @ptrCast(@alignCast(capability.state));
    if (v8_engine.promiseCollected(handle)) return null;
    return .{ .handle = .{ .ptr = @ptrCast(handle.promise) } };
}

/// engine.keepPromiseCapabilityTraced on V8: one hold cell of the agent's
/// hold slab for the JSPromise (resolver and promise are one object), the
/// two realm-tagged Globals ended (v8_Global_Dispose untags them). An owner
/// with no wrapper yet is registered first (noteUnwrappedTracedOwner), as
/// engine.keepValueTracedFor does: its trace hook runs for it until it is
/// wrapped. Nothing changes on any failure.
pub fn keepPromiseCapabilityTraced(owner: *Instance, capability: *engine.PromiseCapability) Error!void {
    const handle: *v8_engine.V8PromiseHandle = @ptrCast(@alignCast(capability.state));
    if (handle.traced or v8_engine.promiseCollected(handle)) return;
    // The promise's agent only: v8_TracedHold_New opens its own HandleScope
    // and needs no context - entering the realm (a Context::Enter and a
    // heap-allocated HandleScope) was a fifth of this step's cost on every
    // read that waits (lane leak2's profile of streams.enqueue-read, [ruling
    // leak2-c3]).
    const entered = enterIsolate(handle.isolate);
    defer entered.leave();
    const cell = ffi.v8_TracedHold_New(@ptrCast(handle.promise)) orelse return error.OutOfMemory;
    @import("wrapper_cache.zig").noteUnwrappedTracedOwner(owner) catch |err| {
        ffi.v8_TracedHold_Dispose(cell);
        return err;
    };
    ffi.v8_Global_Dispose(@ptrCast(handle.resolver));
    if (!handle.one_global) ffi.v8_Global_Dispose(@ptrCast(handle.promise));
    handle.resolver = @ptrCast(cell);
    handle.promise = @ptrCast(cell);
    handle.traced = true;
    handle.one_global = false;
}

/// engine.tracePromiseCapability on V8: the hold cell traced and stamped, as
/// engine.traceHeld does.
pub fn tracePromiseCapability(tracer: *Tracer, capability: *const engine.PromiseCapability) void {
    const handle: *const v8_engine.V8PromiseHandle = @ptrCast(@alignCast(capability.state));
    if (!handle.traced) return;
    ffi.v8_Tracer_TraceHeld(tracer.visitor, @ptrCast(handle.resolver));
}

/// engine.keepPromiseCapabilityStrong on V8: one realm-tagged Global again
/// - the resolver is the promise, so one serves as both (`one_global`) -
/// made from the cell (a Global is made in the isolate's global handle
/// blocks: no JavaScript heap allocation, so no collection), then the cell
/// ended. A cell the collector already emptied is left as it is - its
/// settle does nothing, as for any collected capability.
pub fn keepPromiseCapabilityStrong(capability: *engine.PromiseCapability) Error!void {
    const handle: *v8_engine.V8PromiseHandle = @ptrCast(@alignCast(capability.state));
    if (!handle.traced or v8_engine.promiseCollected(handle)) return;
    // The agent only, as keepPromiseCapabilityTraced: v8_Global_Clone opens
    // its own HandleScope. The tag is the one the capability was made with
    // (V8PromiseHandle.realm_key) - kept: a pending abort's promise stays
    // strong across tasks, where its realm's detach must find it.
    const entered = enterIsolate(handle.isolate);
    defer entered.leave();
    const global = ffi.v8_Global_Clone(@ptrCast(handle.resolver)) orelse return error.OutOfMemory;
    if (handle.realm_key != 0) ffi.v8_Global_TagRealm(global, handle.realm_key);
    ffi.v8_TracedHold_Dispose(@ptrCast(handle.resolver));
    handle.resolver = @ptrCast(global);
    handle.promise = @ptrCast(global);
    handle.traced = false;
    handle.one_global = true;
}

pub fn createResolvedPromise(realm: Context, value: JSValue) Error!Owned {
    const entered = try enter(realm);
    defer entered.leave();
    const relevant = try support.Relevant.of(entered.isolate, value);
    defer relevant.release();
    return owned(value_construction.createResolvedPromise(realm, relevant.value) catch |err| return protocolError(err));
}

pub fn createRejectedPromise(realm: Context, reason: JSValue) Error!Owned {
    const entered = try enter(realm);
    defer entered.leave();
    const relevant = try support.Relevant.of(entered.isolate, reason);
    defer relevant.release();
    return owned(value_construction.createRejectedPromise(realm, relevant.value) catch |err| return protocolError(err));
}

/// ECMAScript PromiseResolve(%Promise%, x) in `realm`
/// (protocol_support.promiseResolve).
pub fn promiseResolve(realm: Context, value: JSValue) Error!engine.Completion {
    const entered = try enter(realm);
    defer entered.leave();
    const x = try support.ownGlobal(entered, value);
    defer ffi.v8_Global_Dispose(x);
    return switch (try support.promiseResolve(entered, x)) {
        .normal => |promise| .{ .normal = support.owned(promise) },
        .thrown => |thrown| .{ .throw = support.owned(thrown) },
    };
}

pub const reactToPromise = @import("protocol_promises.zig").reactToPromise;

pub fn queueRealmMicrotask(realm: Context, steps: *const engine.PromiseReactionSteps, data: ?*anyopaque) Error!void {
    const isolate = realm_entry.agentOf(realm) orelse return error.OperationFailed;
    var pending: struct {
        realm: Context,
        steps: *const engine.PromiseReactionSteps,
        data: ?*anyopaque,
        result: Error!void = error.OperationFailed,

        fn run(raw: ?*anyopaque) callconv(.c) void {
            const self: *@This() = @ptrCast(@alignCast(raw.?));
            const promise = createResolvedPromise(self.realm, .undefined) catch |err| {
                self.result = err;
                return;
            };
            defer promise.release();
            self.result = reactToPromise(self.realm, promise.value, self.steps, self.data);
        }
    } = .{ .realm = realm, .steps = steps, .data = data };
    // V8's automatic policy may checkpoint when either nested API call
    // leaves. Hold it off until both operations have returned to the host.
    ffi.v8_RunWithMicrotasksSuppressed(isolate, @TypeOf(pending).run, &pending);
    return pending.result;
}

/// A `.handle` is a Global either way it is tagged; the FFI leaves anything
/// but a promise alone.
pub fn markPromiseAsHandled(realm: Context, promise: JSValue) void {
    const value = handleOf(promise) orelse return;
    const entered = enter(realm) catch return;
    defer entered.leave();
    ffi.v8_Promise_MarkAsHandled(value);
}

pub fn promiseIsHandled(realm: Context, promise: JSValue) bool {
    const value = handleOf(promise) orelse return false;
    const entered = enter(realm) catch return false;
    defer entered.leave();
    return ffi.v8_Promise_HasHandler(value);
}

// ============================================================================
// 4.10 Buffers
// ============================================================================

pub fn createArrayBuffer(realm: Context, bytes: []const u8) Error!Owned {
    const entered = try enter(realm);
    defer entered.leave();
    return ownedGlobal(v8_engine.v8CreateArrayBuffer(@ptrCast(entered.context()), bytes) catch |err| return protocolError(err));
}

pub fn allocateArrayBuffer(realm: Context, byte_length: usize) Error!Owned {
    const entered = try enter(realm);
    defer entered.leave();
    return ownedGlobal(ffi.v8_ArrayBuffer_Allocate(byte_length) orelse return error.OperationFailed);
}

pub fn createArrayBufferView(realm: Context, view_type: engine.ViewType, buffer: JSValue, byte_offset: usize, length: usize) Error!Owned {
    const target = handleOf(buffer) orelse return error.TypeError;
    const kind: ffi.ViewKind = switch (view_type) {
        .int8_array => .int8,
        .uint8_array => .uint8,
        .uint8_clamped_array => .uint8_clamped,
        .int16_array => .int16,
        .uint16_array => .uint16,
        .int32_array => .int32,
        .uint32_array => .uint32,
        .float32_array => .float32,
        .float64_array => .float64,
        .bigint64_array => .bigint64,
        .biguint64_array => .biguint64,
        .data_view => .data_view,
        .float16_array => .float16,
    };
    const entered = try enter(realm);
    defer entered.leave();
    return ownedGlobal(ffi.v8_ArrayBufferView_New(kind, target, byte_offset, length) orelse return error.OperationFailed);
}

pub fn describeArrayBufferView(realm: Context, value: JSValue) ?engine.ArrayBufferViewDescription {
    const entered = enter(realm) catch return null;
    defer entered.leave();
    return array_buffer_views.describeArrayBufferView(value);
}

pub fn writeIntoArrayBufferView(realm: Context, view: JSValue, bytes: []const u8, starting_offset: usize) Error!void {
    const entered = try enter(realm);
    defer entered.leave();
    return array_buffer_views.writeIntoArrayBufferView(view, bytes, starting_offset) catch |err| protocolError(err);
}

pub fn borrowArrayBufferBytes(realm: Context, buffer: JSValue) ?[]u8 {
    const target = handleOf(buffer) orelse return null;
    const entered = enter(realm) catch return null;
    defer entered.leave();
    var data: ?*anyopaque = null;
    var byte_length: usize = 0;
    if (!ffi.v8_ArrayBuffer_Bytes(target, &data, &byte_length)) return null;
    const bytes: [*]u8 = @ptrCast(data orelse return @constCast(&[_]u8{}));
    return bytes[0..byte_length];
}

pub fn isDetachedBuffer(realm: Context, buffer: JSValue) bool {
    const target = handleOf(buffer) orelse return false;
    const entered = enter(realm) catch return false;
    defer entered.leave();
    return ffi.v8_ArrayBuffer_IsDetachedValue(target);
}

pub fn canTransferArrayBuffer(realm: Context, buffer: JSValue) bool {
    const target = handleOf(buffer) orelse return false;
    const entered = enter(realm) catch return false;
    defer entered.leave();
    return ffi.v8_ArrayBuffer_CanTransfer(target);
}

pub fn transferArrayBuffer(realm: Context, buffer: JSValue) Error!Owned {
    const target = handleOf(buffer) orelse return error.TypeError;
    const entered = try enter(realm);
    defer entered.leave();
    return ownedGlobal(ffi.v8_ArrayBuffer_Transfer(target) orelse return error.TypeError);
}

pub fn getViewedArrayBuffer(realm: Context, view: JSValue) Error!Owned {
    const target = handleOf(view) orelse return error.TypeError;
    const entered = try enter(realm);
    defer entered.leave();
    return ownedGlobal(ffi.v8_ArrayBufferView_Buffer(target) orelse return error.TypeError);
}

// ============================================================================
// 4.11 Structured serialization
// ============================================================================

pub fn structuredSerializeForStorage(realm: Context, value: JSValue, allocator: Allocator) Error![]u8 {
    return v8_engine.v8StructuredSerializeForStorage(realm, value, allocator) catch |err| protocolError(err);
}

pub fn structuredSerializeForStorageWithAttachments(realm: Context, value: JSValue, allocator: Allocator) Error!engine.SerializedForStorage {
    return v8_engine.v8StructuredSerializeForStorageWithAttachments(realm, value, allocator) catch |err| protocolError(err);
}

pub fn structuredDeserialize(realm: Context, bytes: []const u8) Error!Owned {
    return owned(v8_engine.v8StructuredDeserialize(realm, bytes) catch |err| return protocolError(err));
}

pub fn structuredSerializeWithTransfer(realm: Context, value: JSValue, transfer_list: []const JSValue, check: engine.TransferableCheck, check_data: ?*anyopaque, allocator: Allocator) Error!engine.SerializedWithTransfer {
    return structured_serialization.structuredSerializeWithTransfer(realm, value, transfer_list, check, check_data, allocator) catch |err| protocolError(err);
}

pub fn structuredDeserializeWithTransfer(realm: Context, serialized: []const u8, array_buffers: []const []const u8, transferred: []const *Instance) Error!Owned {
    return structuredDeserializeWithOptions(realm, serialized, .{ .array_buffers = array_buffers, .transferred = transferred });
}

pub fn structuredDeserializeWithOptions(realm: Context, serialized: []const u8, options: engine.StructuredDeserializeOptions) Error!Owned {
    return owned(structured_serialization.structuredDeserializeWithOptions(realm, serialized, options) catch |err| return protocolError(err));
}
pub fn retainSharedMemory(memory: *engine.SharedMemory) void {
    ffi.v8_SharedMemory_Retain(@ptrCast(memory));
}
pub fn releaseSharedMemory(memory: *engine.SharedMemory) void {
    ffi.v8_SharedMemory_Release(@ptrCast(memory));
}

// ============================================================================
// 4.11a WebAssembly Web API 2 [webassembly_streaming] (protocol_webassembly.zig)
// ============================================================================

pub const appendWebAssemblyResponseBytes = protocol_webassembly.appendWebAssemblyResponseBytes;
pub const finishWebAssemblyResponse = protocol_webassembly.finishWebAssemblyResponse;
pub const abortWebAssemblyResponse = protocol_webassembly.abortWebAssemblyResponse;

// ============================================================================
// 4.12 Platform objects
// ============================================================================

/// engine.hasWrapper: a wrapper in ANY world - the wrapper cache of the
/// realm it was created in, or a node's own slot, then (once its Browser made
/// an isolated world: one load until then) each world realm's cache of its
/// realm group (protocol_worlds.hasWrapperInOtherWorld). "Has script seen
/// it" asks every world: a caller that frees an instance it finds unwrapped
/// must not free one only a world's wrapper reaches (main's ruling of
/// 2026-11-23 12:17 PM ET, lane rc8; Blink keeps a wrapper per world in each
/// world's DOMDataStore, and any of them keeps its object).
pub fn hasWrapper(instance: *Instance) bool {
    if (hasOwnRealmWrapper(instance)) return true;
    if (!protocol_worlds.realmMayHaveWorlds(instance.ctx)) return false;
    return protocol_worlds.hasWrapperInOtherWorld(instance);
}

/// A wrapper in `instance`'s own realm's cache - a node's, in its own slot
/// (node_wrappers).
fn hasOwnRealmWrapper(instance: *Instance) bool {
    const cache = instance.ctx.getV8WrapperCacheStorage() orelse return false;
    if (instance.vtable.counted != null) return @import("node_wrappers.zig").hasWrapper(instance);
    return v8_engine.v8GetWrapperForInstance(cache, cache, instance) != null;
}

/// engine.keepPlatformObjectAliveChecked: a node's keep in its agent's keep
/// table (node_wrappers.keepChecked); any other instance's on its realm's
/// wrapper cache record, or in the table its wrapper takes it from
/// (wrapper_cache.holdForPendingActivity).
pub fn keepPlatformObjectAliveChecked(instance: *Instance) Error!void {
    return worker_realm.keepPlatformObjectAlive(instance);
}

pub fn releasePlatformObject(instance: *Instance) void {
    worker_realm.releasePlatformObject(instance);
}

pub fn platformObjectDestroyed(instance: *Instance) void {
    context_manager.markInstanceCleanedUp(instance);
}

/// engine.deferTeardowns: the agent's finalizers flag their entries
/// instead of tearing them down (wrapper_cache.TeardownHolds).
pub fn deferTeardowns(realm: Context) void {
    @import("wrapper_cache.zig").deferTeardowns(realm);
}

/// engine.resumeTeardowns: the last resume runs the flagged teardowns.
pub fn resumeTeardowns(realm: Context) void {
    @import("wrapper_cache.zig").resumeTeardowns(realm);
}

const protocol_tracing = @import("protocol_tracing.zig");
pub const traceChildChecked = protocol_tracing.traceChildChecked;
pub const traceChildFromWrappers = protocol_tracing.traceChildFromWrappers;
pub const forgetTracedChild = protocol_tracing.forgetTracedChild;
pub const traceValueChecked = protocol_tracing.traceValueChecked;
pub const tracedValue = protocol_tracing.tracedValue;
pub const joinOpaqueRoot = @import("wrapper_cache.zig").joinOpaqueRoot;
pub const leaveOpaqueRoot = @import("wrapper_cache.zig").leaveOpaqueRoot;
pub const keepOpaqueRoot = @import("wrapper_cache.zig").keepOpaqueRoot;

/// engine.traceNodeWrapper / traceVisitOnce (the wrapper redesign's P5,
/// design 4.4): the walk names wrappers through the cppgc visitor of the
/// collection's atomic pause, deduplicated per collection in the agent's
/// registry (node_wrappers.zig "The walk").
pub const traceNodeWrapper = @import("node_wrappers.zig").traceNodeWrapper;
/// engine.keepWrapperInYoungCollections (refcount step 8; lane worlds2,
/// GitHub #112): a node's slot (node_wrappers.zig), or any other object's
/// wrapper cache records (wrapper_cache.zig), made references young
/// collections keep.
pub const keepWrapperInYoungCollections = @import("wrapper_cache.zig").keepWrapperInYoungCollections;
pub const traceVisitOnce = @import("node_wrappers.zig").traceVisitOnce;

// ============================================================================
// 4.13 Diagnostics tier
// ============================================================================

pub fn heapStatistics(agent: *Agent) engine.HeapStatistics {
    const isolate = isolateOf(agent);
    var statistics: engine.HeapStatistics = .{ .used = 0, .total = 0, .external = 0, .realm_count = 0, .detached_realm_count = 0 };
    ffi.v8_Isolate_GetHeapUsage(isolate, &statistics.used, &statistics.total, null);
    // External: all V8 counts toward its collections - its ArrayBuffers'
    // backing stores and the host's DOM it was told about (external_memory.zig) -
    // not HeapStatistics' figure, which is the backing stores alone in 13.1.
    statistics.external = ffi.v8_Isolate_GetExternalMemory(isolate);
    ffi.v8_Isolate_GetContextCounts(isolate, &statistics.realm_count, &statistics.detached_realm_count);
    return statistics;
}

pub fn writeHeapSnapshot(agent: *Agent, path: [:0]const u8) bool {
    return ffi.v8_Debug_WriteHeapSnapshot(isolateOf(agent), path.ptr);
}

/// The adapter's counters, every one cumulative or live as its comment says:
/// - live handles by kind: Globals created minus disposed - counted where
///   each kind is made and released, so a handle made or released past
///   those points drifts them (the object count reads below zero);
///   `live_string_globals` is counted per handle instead, exact, and only in
///   gc_bench's build (-DCRANE_TRACK_GLOBALS=1; 0 in every other);
/// - `global_handle_bytes`: V8's used global handle bytes for the current
///   isolate (0 with none), which counts every Global whoever made it;
/// - `global_handle_capacity_bytes`: the bytes of every block V8's global
///   handle table holds for the current isolate (0 with none), in use or
///   not - it never falls, so it is the most Globals alive at one moment so
///   far, to the next block of 256 (v8_Isolate_GetGlobalHandleCapacityBytes);
/// - `wrapper_cache_entries`: the wrappers every realm's wrapper cache on this
///   thread holds, each keeping its instance alive until the wrapper dies;
/// - `wrapper_cache_pool_bytes`: the memory of the record pools of those
///   caches, in use or not (a pool gives a chunk back when its last record is
///   freed: wrapper_cache.zig `Chunk`);
/// - `node_wrappers`: the current isolate's agent's node wrappers alive, each
///   in its node's own slot and holding one counted reference on the node
///   (node_wrappers.zig; never in a wrapper cache since the wrapper
///   redesign's P2);
/// - `full_gc_count`, `full_gc_pause_max_us`, `full_gc_pause_p95_us`: the
///   current isolate's (its agent's) full collections since it was made, the
///   longest pause and the 95th percentile of the last 1,024, in
///   microseconds; a pause is V8's GC prologue to its epilogue for one
///   mark-compact, which brackets the atomic pause (v8_wrapper.cpp
///   GCPauses); 0 with no isolate current. The wrapper redesign's baseline
///   (tmp/redesign/wrapper-redesign-design.md section 7, P0);
/// - `minor_gc_count`: the current isolate's young-generation collections
///   (scavenges and minor mark-sweeps) since it was made, cumulative - where
///   V8 may drop an unmodified node wrapper (design 4.11, P8); 0 with no
///   isolate current;
/// - `node_wrapper_walks`, `wrapper_trace_check_failures`: the current
///   isolate's walks so far - anchors and keeps whose tree the collector
///   asked the host about (the wrapper redesign's P5, node_wrappers.zig "The
///   walk") - and the walk oracle's findings (-Dv8-wrapper-trace-check; 0 in
///   every other build), cumulative; 0 with no isolate current;
/// - `node_wrapper_table_bytes`: what the current isolate's V8 is told, as
///   external memory, of the pointer-table entries left by node wrappers
///   dropped since its last full collection began (v8_wrapper.cpp
///   `reportDroppedTableEntries`); 0 with no isolate current;
/// - `wrapped_instance_bytes_live`, `wrapped_instance_bytes_reported`,
///   `wrapped_instance_mispredictions`: what the instances behind the
///   current isolate's live non-node wrappers hold (v8_wrapper.cpp, "What
///   the instances behind non-node wrappers hold"), how much of it V8 holds
///   now as external memory, and how many times a full collection took a
///   record's share out while its wrapper lived (wrapper_cache.zig
///   `heldAgain`; expected 0); 0 with no isolate current;
/// - `node_anchors_registered`: the current isolate's node anchors in its
///   registry - those whose wrapper may still live - now;
/// - `node_anchors_dropped_waiting`, `node_anchors_freed`,
///   `node_anchor_frees_deferred`: anchors whose wrapper a scavenge dropped
///   and that wait for their free now, those freed so far, and the frees
///   cppgc refused because its heap was collecting (v8_wrapper.cpp
///   freeDroppedAnchors);
/// - `node_anchor_weak_ns_max`, `node_anchor_weak_slots_max`: the anchors'
///   weak processing in one full collection at most - its walk over the
///   registry's slots, and the slots (v8_wrapper.cpp GCPhaseStats);
/// - `gc_atomic_*_us_max`, `cpp_atomic_*_us_max`: one full collection's
///   atomic pause at most, whole and by phase (mark, weak, compact, sweep),
///   for the whole heap and for the C++ heap's share, as V8 reports them to
///   the isolate's metrics recorder (GCPhaseStats; gc_bench's build only,
///   0 in every other) - with the two above, where a pause goes (lane wr1
///   batch 8); 0 with no isolate current;
/// - `globals_created`: Globals made through the wrapper's tracked path,
///   cumulative - 0 unless v8_wrapper.cpp is built with
///   -DCRANE_TRACK_GLOBALS=1, as gc_bench's is;
/// - `object_globals_from.<entry point>`: Global<Object> creations by the FFI
///   entry point that made them, cumulative - which of them a per-element
///   leak comes from;
/// - `live_agents`: agents createAgent made that are not yet destroyed, each
///   with its realms (protocol_agents.liveAgentCount);
/// - `cpp_heap_used_bytes`: the bytes of the objects on the current isolate's
///   C++ heap (cppgc, every agent's since the wrapper redesign's P3), 0 with
///   no isolate current - counted by V8 itself, which collects by it
///   (Heap::GlobalSizeOfObjects);
/// - `cage_budget_capacity_bytes`, `cage_budget_granted_bytes`,
///   `cage_budget_refusals`: the process's budget for V8's one
///   pointer-compression cage (cage_budget.zig; GH #422) - its capacity, what
///   the live agents' grants hold of it, and the asks it refused,
///   cumulative;
/// - `flag_writes`: how many times V8 flags were set outside the start
///   (v8_SetFlagsFromString) - V8 cannot read its flags back, and they
///   freeze when it starts, so a write before the start is the one way to
///   change the flags of every later user of the process;
/// and, where the Phase 5 instrument is compiled in, how many agent-ownership
/// checks ran and how many failed (isolate_ownership.zig) - hosts read "not
/// measured" when those are not reported.
pub fn diagnosticCounters(allocator: Allocator) Error![]engine.Counter {
    var full_gcs: u64 = 0;
    var full_gc_max_us: u64 = 0;
    var full_gc_p95_us: u64 = 0;
    ffi.v8_Debug_FullGCPauses(ffi.v8_Isolate_GetCurrent(), &full_gcs, &full_gc_max_us, &full_gc_p95_us);
    var anchors: ffi.NodeAnchorStats = .{};
    ffi.v8_Debug_NodeAnchorStats(ffi.v8_Isolate_GetCurrent(), &anchors);
    const walk_counts = @import("node_wrappers.zig").walkCountsOfCurrent();
    const handles = [_]engine.Counter{
        .{ .name = "live_string_globals", .value = ffi.v8_Debug_LiveStringGlobals() },
        .{ .name = "live_context_globals", .value = ffi.v8_Debug_LiveContextGlobals() },
        .{ .name = "live_object_globals", .value = ffi.v8_Debug_LiveObjectGlobals() },
        .{ .name = "live_weak_callback_data", .value = ffi.v8_Debug_LiveWeakCallbackData() },
        // V8's own count (used_global_handles_size) for the current isolate:
        // no bookkeeping of ours in it, so it is the cross-check on the
        // counters above.
        .{ .name = "global_handle_bytes", .value = if (ffi.v8_Isolate_GetCurrent()) |isolate| @intCast(ffi.v8_Isolate_GetGlobalHandleBytes(isolate)) else 0 },
        // What V8 keeps for the table whether the handles live or not: the
        // peak, which only the isolate's end gives back.
        .{ .name = "global_handle_capacity_bytes", .value = if (ffi.v8_Isolate_GetCurrent()) |isolate| @intCast(ffi.v8_Isolate_GetGlobalHandleCapacityBytes(isolate)) else 0 },
        .{ .name = "wrapper_cache_entries", .value = @intCast(@import("wrapper_cache.zig").liveEntryCount()) },
        .{ .name = "node_wrappers", .value = @intCast(@import("node_wrappers.zig").liveCount()) },
        .{ .name = "full_gc_count", .value = @intCast(full_gcs) },
        .{ .name = "full_gc_pause_max_us", .value = @intCast(full_gc_max_us) },
        .{ .name = "full_gc_pause_p95_us", .value = @intCast(full_gc_p95_us) },
        .{ .name = "minor_gc_count", .value = @intCast(ffi.v8_Debug_MinorGCCount(ffi.v8_Isolate_GetCurrent())) },
        .{ .name = "node_wrapper_walks", .value = @intCast(walk_counts.walks) },
        .{ .name = "node_wrapper_holder_traces", .value = @intCast(walk_counts.holder_traces) },
        .{ .name = "wrapper_trace_check_failures", .value = @intCast(walk_counts.check_failures) },
        .{ .name = "node_anchors_registered", .value = @intCast(anchors.registered) },
        .{ .name = "node_anchors_dropped_waiting", .value = @intCast(anchors.dropped_waiting) },
        .{ .name = "node_wrapper_table_bytes", .value = @intCast(ffi.v8_Debug_NodeWrapperTableBytes(ffi.v8_Isolate_GetCurrent())) },
        .{ .name = "wrapped_instance_bytes_live", .value = @intCast(ffi.v8_Debug_WrappedInstanceBytes(ffi.v8_Isolate_GetCurrent(), false)) },
        .{ .name = "wrapped_instance_bytes_reported", .value = @intCast(ffi.v8_Debug_WrappedInstanceBytes(ffi.v8_Isolate_GetCurrent(), true)) },
        .{ .name = "wrapped_instance_bytes_dead", .value = @intCast(ffi.v8_Debug_WrappedInstanceDeadBytes(ffi.v8_Isolate_GetCurrent())) },
        .{ .name = "wrapped_instance_mispredictions", .value = @intCast(@import("wrapper_cache.zig").liveMispredictionCount()) },
        .{ .name = "wrapper_cache_pending", .value = @intCast(@import("wrapper_cache.zig").livePendingCount()) },
        .{ .name = "wrapper_cache_pool_bytes", .value = @intCast(@import("wrapper_cache.zig").livePoolBytes()) },
        .{ .name = "node_anchors_freed", .value = @intCast(anchors.freed) },
        .{ .name = "node_anchor_frees_deferred", .value = @intCast(anchors.frees_deferred) },
        .{ .name = "node_anchor_weak_ns_max", .value = @intCast(anchors.weak_ns_max) },
        .{ .name = "node_anchor_weak_slots_max", .value = @intCast(anchors.weak_slots_max) },
        .{ .name = "gc_atomic_us_max", .value = anchors.atomic_us_max },
        .{ .name = "gc_atomic_mark_us_max", .value = anchors.atomic_mark_us_max },
        .{ .name = "gc_atomic_weak_us_max", .value = anchors.atomic_weak_us_max },
        .{ .name = "gc_atomic_compact_us_max", .value = anchors.atomic_compact_us_max },
        .{ .name = "gc_atomic_sweep_us_max", .value = anchors.atomic_sweep_us_max },
        .{ .name = "cpp_atomic_us_max", .value = anchors.cpp_us_max },
        .{ .name = "cpp_atomic_mark_us_max", .value = anchors.cpp_mark_us_max },
        .{ .name = "cpp_atomic_weak_us_max", .value = anchors.cpp_weak_us_max },
        .{ .name = "cpp_atomic_compact_us_max", .value = anchors.cpp_compact_us_max },
        .{ .name = "cpp_atomic_sweep_us_max", .value = anchors.cpp_sweep_us_max },
        .{ .name = "globals_created", .value = ffi.v8_Debug_CreatedGlobals() },
        // v8_wrapper.cpp's g_obj_src slots, in its order. Nothing counts 3 and 4
        // since their functions went (lane gcp1: a wrap looks no prototype up).
        .{ .name = "object_globals_from.FunctionCallbackInfo_This", .value = ffi.v8_Debug_ObjSrc(0) },
        .{ .name = "object_globals_from.PropertyCallbackInfo_Holder", .value = ffi.v8_Debug_ObjSrc(1) },
        .{ .name = "object_globals_from.Context_Global", .value = ffi.v8_Debug_ObjSrc(2) },
        .{ .name = "object_globals_from.GetGlobalPrototype", .value = ffi.v8_Debug_ObjSrc(3) },
        .{ .name = "object_globals_from.FunctionTemplate_GetPrototypeObject", .value = ffi.v8_Debug_ObjSrc(4) },
        .{ .name = "object_globals_from.ObjectTemplate_NewInstance", .value = ffi.v8_Debug_ObjSrc(5) },
        .{ .name = "live_agents", .value = @intCast(protocol_agents.liveAgentCount()) },
        // Lane docfast1 (GitHub #556, #559): Debug builds' counts of the calls
        // the global's and a Document's read paths make into the binding.
        .{ .name = "document_named_interceptor_gets", .value = @intCast(protocol_agents.readPathCountsOfCurrent().document_named_interceptor_gets) },
        .{ .name = "window_cached_getter_calls", .value = @intCast(protocol_agents.readPathCountsOfCurrent().window_cached_getter_calls) },
        .{ .name = "cpp_heap_used_bytes", .value = if (ffi.v8_Isolate_GetCurrent()) |isolate| @intCast(ffi.v8_Isolate_CppHeapUsedBytes(isolate)) else 0 },
        .{ .name = "flag_writes", .value = ffi.v8_Platform_FlagWrites() },
        // [memory_limit] The process's cage budget (cage_budget.zig; GH
        // #422): its capacity, what every live agent's grant holds of it,
        // and the asks it refused (each a refused start or a killed agent).
        .{ .name = "cage_budget_capacity_bytes", .value = @intCast(cage_budget.process().capacityBytes()) },
        .{ .name = "cage_budget_granted_bytes", .value = @intCast(cage_budget.process().grantedBytes()) },
        .{ .name = "cage_budget_refusals", .value = @intCast(cage_budget.process().refusals.load(.monotonic)) },
    };
    const ownership = [_]engine.Counter{
        .{ .name = "ownership_checks", .value = @intCast(isolate_ownership.checks()) },
        .{ .name = "ownership_violations", .value = @intCast(isolate_ownership.violations()) },
    };
    const measured = isolate_ownership.mode != .off;
    const counters = allocator.alloc(engine.Counter, handles.len + if (measured) ownership.len else 0) catch return error.OutOfMemory;
    @memcpy(counters[0..handles.len], &handles);
    if (measured) @memcpy(counters[handles.len..], &ownership);
    return counters;
}

// ---- lane: speed ----
// 4.1 "abort a running script" (protocol_agents.zig).

pub fn abortRunningScript(agent: *Agent) void {
    protocol_agents.abortRunningScript(agent);
}

pub fn resumeScripts(agent: *Agent) void {
    protocol_agents.resumeScripts(agent);
}

pub fn killAgent(agent: *Agent) void {
    protocol_agents.killAgent(agent);
}
// ---- end lane: speed ----

// 4.1 an interrupt of the agent's running script (protocol_agents.zig).
pub fn requestInterrupt(agent: *Agent, callback: engine.InterruptCallback, data: ?*anyopaque) void {
    protocol_agents.requestInterrupt(agent, callback, data);
}

pub fn interruptedInMicrotask(agent: *Agent) bool {
    return protocol_agents.interruptedInMicrotask(agent);
}

pub fn abortInterruptedScript(agent: *Agent) void {
    protocol_agents.abortInterruptedScript(agent);
}
