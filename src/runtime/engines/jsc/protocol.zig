//! The JavaScriptCore adapter's protocol root: module `engine_impl` in a
//! `-Dengine=jsc` build (`protocol`, below, is what the engine protocol -
//! src/runtime/engine_protocol.zig - forwards to).
//!
//! No engine is linked yet, so every operation is explicit (AGENTS.md, "The
//! engine boundary"): NotSupported where it can fail, and the answer
//! "nothing" where it cannot - no realm, nothing callable, nothing to release,
//! destroy or collect; a value's type and identity read from its IDL arm.
//! Where the design says JSC has nothing to do - initializeEngine, and
//! performMicrotaskCheckpoint (JSC drains microtasks as its outermost call
//! returns) - that is the answer here too. The operations gated on a
//! capability JSC lacks are declared anyway (the protocol checks every
//! signature) and never reachable. tests/runtime/engine_protocol_test.zig is
//! compiled against this file, which is what checks it against the protocol.
//!
//! Teardown and the collector (engine_protocol.zig 4.12): nothing is wrapped,
//! so no instance is ever torn down from a collection here. When this adapter
//! wraps platform objects, its JSObjectFinalizeCallback runs inside JSC's
//! collector ("must not call any JSC API"), so it may only take the instance
//! off the wrapper map there and queue the teardown for a point where engine
//! calls are allowed - as V8's second pass does, which runs not only at a
//! turn of the host's event loop but also in the prologue of the next
//! collection, inside whichever engine call allocated (engine_protocol 4.12).

const std = @import("std");
const engine = @import("engine");

pub const protocol = @This();

pub const name = "JavaScriptCore";

/// engine.log_scope.
pub const log_scope = .jsc_engine;

/// What the public JavaScriptCore C API offers. The first three were
/// requested of Apple and WebKit on 2026-09-26: flip each to `.native` when an
/// iOS release makes its API public - or to `.emulated`, with the deviations
/// listed here, when this adapter builds it on the public API.
pub const capabilities: engine.Capabilities = .{
    // No module loader in the public API: FB24953657,
    // https://bugs.webkit.org/show_bug.cgi?id=191121#c31
    .module_scripts = .unsupported,
    // No public promise rejection tracker: FB24953666,
    // https://bugs.webkit.org/show_bug.cgi?id=197172#c60
    .promise_rejection_tracking = .unsupported,
    // No global proxy distinct from the global: FB24953676,
    // https://bugs.webkit.org/show_bug.cgi?id=325379
    .reuse_window_proxy = .unsupported,
    // JSC drains microtasks when its outermost call returns.
    .microtask_checkpoint_control = .unsupported,
    // GetFunctionRealm is SPI.
    .exact_function_realm = .unsupported,
    .restores_snapshots = .unsupported,
    .can_block_control = .unsupported,
    .heap_statistics = .unsupported,
    .heap_snapshots = .unsupported,
    .diagnostic_counters = .unsupported,
    // The public C API has no way to end a running script from outside
    // (JSContextGroupSetExecutionTimeLimit is SPI).
    .script_abort = .unsupported,
    .script_interrupt = .unsupported,
    .agent_kill = .unsupported,
    .window_agent_microtask_queues = .unsupported,
    // The public C API has no hook before eval, the Function constructor or
    // WebAssembly compilation compiles: CSP's 'unsafe-eval' and
    // 'wasm-unsafe-eval', and Trusted Types' eval sink, go unenforced.
    .code_generation_checks = .unsupported,
    // A JSObjectCallAsConstructorCallback is handed no NewTarget, so
    // `super()` from a custom element class cannot reach the host: custom
    // element construction is unavailable until the C API offers it.
    .html_constructor = .unsupported,
    // No access-check API and no WindowProxy apart from the global
    // (reuse_window_proxy). Emulation is possible through JSClassDefinition
    // callbacks (getProperty, setProperty, deleteProperty, getPropertyNames,
    // hasProperty) except for [[GetPrototypeOf]], which no callback reaches.
    .cross_origin_objects = .unsupported,
    // Without cross_origin_objects no binding tells another realm's use of
    // a Window's members apart; nothing calls report_window_access.
    .window_access_reporting = .unsupported,
    // No streaming hook in the public C API: WebKit's compileStreaming and
    // instantiateStreaming are JSGlobalObject's private
    // GlobalObjectMethodTable entries, so the two functions are absent.
    .webassembly_streaming = .unsupported,
    // Not until this adapter marks every object it binds an instance to
    // (runtime.instance_lifecycle.markWrapped): until then a missing mark
    // proves nothing, and a realm's end keeps what it kept before.
    .wrap_tracking = .unsupported,
    // The public C API has no clock hook: Date reads WTF's wall clock.
    .host_clock = .unsupported,
    // JSGlobalObject's weak random is seeded from cryptographicallyRandom-
    // Number unless the private, process-wide forceWeakRandomSeed option is
    // set (JSGlobalObject.cpp). Emulation is possible: replace Math.random
    // in each global with a seeded JSObjectMakeFunctionWithCallback.
    .seeded_random = .unsupported,
    // No REPL mode in the public C API (JSEvaluateScript is a classic
    // script's evaluation; Web Inspector's console evaluation is private).
    .repl_mode = .unsupported,
    .external_memory = .unsupported,
    .external_memory_at_collection = .unsupported,
    // Node wrapper reachability (the wrapper redesign's P5): JavaScriptCore placeholder: no engine is linked, so no collector ever calls the hook.
    .wrapper_tracing = .unsupported,
    .inspector_protocol = .unsupported,
    // No heap limit in JavaScriptCore's public C API.
    .memory_limit = .unsupported,
};

/// No engine is linked yet: every operation answers without one.
pub const links_engine = false;

/// Nothing runs script, so nothing is ever prepared to.
pub const ScriptScope = struct {};

/// engine.NodeWrapperSlot: 8 opaque bytes, never written - this adapter wraps
/// no platform object yet (the wrapper redesign's P1,
/// tmp/redesign/wrapper-redesign-design.md section 3.3), so every node's
/// slot stays `.empty`.
pub const NodeWrapperSlot = extern struct {
    bytes: u64 = 0,

    pub const empty: NodeWrapperSlot = .{};

    pub fn isEmpty(self: *const NodeWrapperSlot) bool {
        return self.bytes == 0;
    }
};

/// engine.Tracer: never made - nothing here calls runtime.lifetime's
/// traceTree hook (`capabilities.wrapper_tracing` is unsupported).
pub const Tracer = opaque {};

const Context = engine.Context;
const JSValue = engine.JSValue;
const Owned = engine.Owned;
const Error = engine.Error;
const Agent = engine.Agent;
const Instance = engine.Instance;
const Allocator = std.mem.Allocator;

// 4.1 Engine and agents
/// JSC keeps no per-process state that threads inherit.
pub fn initializeBeforeThreadCreation() void {}
/// JSC has no process-wide state to set up.
pub fn initializeEngine(_: engine.EngineOptions) Error!void {}
pub fn deinitializeEngine() void {}

/// engine.engineVersion: JavaScriptCore's public C API names no version
/// (the integrator's ruling, 2026-11-21: NotSupported until the adapter
/// exists).
pub fn engineVersion() error{NotSupported}![]const u8 {
    return error.NotSupported;
}
pub fn createAgent(_: engine.AgentOptions) Error!*Agent {
    return error.NotSupported;
}
pub fn destroyAgent(_: *Agent) void {}
/// engine.releaseNodeWrappers: this adapter keeps no node wrapper in an agent.
pub fn releaseNodeWrappers(_: *Agent) void {}
/// No agent is made here (createAgent is NotSupported), and JavaScriptCore
/// restores nothing from a snapshot (`restores_snapshots` unsupported).
pub fn agentRestoredFromSnapshot(_: *Agent) bool {
    return false;
}
/// No agent is made here (createAgent is NotSupported): no host to hand
/// back. When agents are made, the adapter keeps AgentOptions.host to call
/// the hooks with, and answers it.
pub fn agentHost(_: *Agent) ?*anyopaque {
    return null;
}
/// No agent is made here (createAgent is NotSupported): none has host state.
/// When agents are made, the adapter keeps AgentOptions.host_state beside
/// the host and answers it, as agentHost does.
pub fn hostStateOf(_: *Agent) ?*engine.HostState {
    return null;
}
/// No agent is made here (createAgent is NotSupported, so the adapter has no
/// agent record to keep AgentOptions.deferred_teardown in): none has a queue.
/// When agents are made, the adapter keeps the option beside the host and
/// answers it, as agentHost does.
pub fn deferredTeardownOf(_: *Agent) ?*engine.DeferredTeardown {
    return null;
}
pub fn hasRunningScript(_: *Agent) bool {
    return false;
}
pub fn hasPendingEngineWork(_: *Agent) bool {
    return false;
}
pub fn runEngineTasks(_: *Agent) bool {
    return false;
}
pub fn nextEngineTaskDelay(_: *Agent) ?u64 {
    return null;
}

pub fn requestGarbageCollection(_: *Agent) void {}
// TODO(protocol): JSGarbageCollect(ctx) once the adapter keeps a context per
// agent; nothing to hint until then.
pub fn notifyMemoryPressure(_: *Agent, _: engine.MemoryPressure) void {}

// 4.2 Realms
/// TODO (once linked): honour `secure_context` - a realm made with false
/// exposes no [SecureContext] interface object or member (WebIDL 3.3.13), as
/// the V8 adapter's does (tests/v8/secure_context_exposure_test.zig).
/// TODO (once linked): install a namespace codegen marks `testing_only`
/// (TestUtils) only where the realm's ContextData.exposesTestUtils() says so
/// (GitHub #601), as the V8 adapter's namespaceIsExposed does
/// (tests/v8/tu1_test_utils_exposure_test.zig).
/// `auxiliary` (window.open's realm follows its parent's WindowProxy) needs
/// [reuse_window_proxy], declared unsupported here: the host keeps one Window
/// per navigable - the declared fallback - so no realm is ever adopted.
/// TODO (once linked): honour `agent_cluster_cross_origin_isolated` - with
/// false, delete the global's SharedArrayBuffer once it exists (HTML "create
/// a new realm" step 5), in Window, worker and worklet realms alike, as the
/// V8 adapter does (src/runtime/engines/v8/shared_array_buffer_exposure.zig).
pub fn createWindowRealm(_: *const engine.WindowRealmOptions) Error!Context {
    return error.NotSupported;
}
pub fn destroyWindowRealm(_: Context, _: engine.WindowRealmEnd) void {}
pub fn detachWindowRealm(_: Context) void {}
/// Nothing to point: this adapter keeps no Window attribute's value on the
/// global (lane docfast1; the V8 adapter's cached accessors).
pub fn windowDocumentChanged(_: *engine.Instance) Error!void {}
/// Nothing to keep: this adapter holds no named property as an own property
/// of a document's wrapper (lane docfast1; the V8 adapter's named shadows).
pub fn documentNamedPropertyChanged(_: *engine.Instance, _: []const u8) Error!void {}
/// TODO (once linked): honour `secure_context` - a realm made with false
/// exposes no [SecureContext] interface object or member (WebIDL 3.3.13), as
/// the V8 adapter's does (tests/v8/secure_context_exposure_test.zig).
/// TODO (once linked): install a namespace codegen marks `testing_only`
/// (TestUtils) only where the realm's ContextData.exposesTestUtils() says so
/// (GitHub #601), as the V8 adapter's namespaceIsExposed does
/// (tests/v8/tu1_test_utils_exposure_test.zig).
pub fn createWorkerRealm(_: *Agent, _: *const engine.WorkerRealmOptions) Error!engine.WorkerRealm {
    return error.NotSupported;
}
pub fn destroyWorkerRealm(_: Context, _: ?engine.RealmSteps, _: ?*anyopaque) void {}
/// No worklet realm: HTML 11.3.1.2's realm is made only where the adapter
/// runs module scripts and binds worklet global scopes, which this one does
/// not yet; addModule then rejects.
pub fn createWorkletRealm(_: *Agent, _: *const engine.WorkletRealmOptions) Error!engine.WorkletRealm {
    return error.NotSupported;
}
pub fn destroyWorkletRealm(_: Context) void {}
pub fn currentRealm() ?Context {
    return null;
}
pub fn entryRealm() ?Context {
    return null;
}
pub fn incumbentRealm() ?Context {
    return null;
}
pub fn functionRealm(_: JSValue) ?Context {
    return null;
}
pub fn installWindowOperations(_: Context, _: *const engine.WindowOperations) Error!void {
    return error.NotSupported;
}
pub fn defineBuiltinFunction(_: Context, _: []const u8, _: u32, _: *const engine.BuiltinFunction) Error!void {
    return error.NotSupported;
}

pub fn globalBuiltinFunction(_: Context, _: []const u8, _: []const u8, _: u32, _: *const engine.BuiltinFunction) Error!engine.Owned {
    return error.NotSupported;
}
// Isolated worlds (engine.createWorldRealm and the rest): no engine linked,
// no world realm - the host has no worlds (engine-protocol.md, "Isolated
// worlds").
pub fn createWorldRealm(_: Context, _: *const engine.WorldRealmOptions) Error!Context {
    return error.NotSupported;
}
pub fn worldRealmFor(main: Context, world: engine.WorldId) ?Context {
    return if (world == engine.main_world) main else null;
}
pub fn worldOf(_: Context) engine.WorldId {
    return engine.main_world;
}
pub fn mainRealmOf(realm: Context) Context {
    return realm;
}
pub fn worldInfoOf(_: Context) ?engine.WorldInfo {
    return null;
}
pub fn worldRealmsOf(_: Context, _: []Context) usize {
    return 0;
}
pub fn installWorldObserver(_: *Agent, _: ?*const engine.WorldObserver, _: ?*anyopaque) void {}
// [inspector_protocol] (engine section 4.2b): unsupported - no inspector, no
// JavaScript domains of CDP.
pub fn installInspectorClient(_: *Agent, _: ?*const engine.InspectorClient) void {}
pub fn inspectorConnect(_: *Agent, _: engine.InspectorGroup, _: engine.InspectorChannel) Error!*engine.InspectorSession {
    return error.NotSupported;
}
pub fn inspectorConnectWithState(_: *Agent, _: engine.InspectorGroup, _: engine.InspectorChannel, _: []const u8) Error!*engine.InspectorSession {
    return error.NotSupported;
}
pub fn inspectorSessionState(_: *engine.InspectorSession, _: std.mem.Allocator) Error![]u8 {
    return error.NotSupported;
}
pub fn inspectorDisconnect(_: *engine.InspectorSession) void {}
pub fn inspectorDispatch(_: *engine.InspectorSession, _: []const u8) void {}
pub fn inspectorCanDispatch(_: []const u8) bool {
    return false;
}
pub fn inspectorContextCreated(_: *const engine.InspectorContext) Error!i64 {
    return error.NotSupported;
}
pub fn inspectorContextDestroyed(_: Context) void {}
pub fn inspectorResetGroup(_: *Agent, _: engine.InspectorGroup) void {}
pub fn inspectorContextId(_: Context) ?i64 {
    return null;
}
pub fn inspectorRealmOfContextId(_: *Agent, _: i64) ?Context {
    return null;
}
pub fn inspectorWrap(_: *engine.InspectorSession, _: Context, _: JSValue, _: []const u8, _: std.mem.Allocator) Error![]u8 {
    return error.NotSupported;
}
pub fn inspectorUnwrap(_: *engine.InspectorSession, _: []const u8) Error!?engine.InspectorUnwrapped {
    return error.NotSupported;
}
pub fn inspectorUnwrapWithGroup(_: *engine.InspectorSession, _: []const u8, _: std.mem.Allocator) Error!?engine.InspectorUnwrappedWithGroup {
    return error.NotSupported;
}
pub fn inspectorFunctionLocation(_: Context, _: JSValue) Error!?engine.InspectorFunctionLocation {
    return error.NotSupported;
}
pub fn inspectorConsoleMessage(_: Context, _: []const u8, _: []const JSValue) void {}
pub fn inspectorExceptionThrown(_: Context, _: JSValue, _: *const engine.InspectorExceptionDetails) u32 {
    return 0;
}
pub fn inspectorExceptionRevoked(_: Context, _: u32, _: []const u8) void {}
pub fn inspectorCaptureStack(_: Context) ?*engine.InspectorStack {
    return null;
}
pub fn inspectorReleaseStack(_: *engine.InspectorStack) void {}
pub fn inspectorStackTrace(_: *Agent, _: u32, _: std.mem.Allocator) Error!?[]u8 {
    return null;
}

// 4.3 Running script
/// Runs no script yet. The route: JSEvaluateScript, with an `.embedded`
/// source's start line as its startingLineNumber - JSC takes no column, so
/// the first line's columns are the script's own (docs/engine-protocol.md
/// 7a).
pub fn runClassicScript(_: Context, _: engine.ScriptSource, _: []const u8, _: ?*anyopaque, _: engine.Reporter) Error!void {
    return error.NotSupported;
}
/// Runs no script yet, as runClassicScript. The route: the engine's own
/// rethrow - an error object carries the location it was thrown at.
pub fn runClassicScriptWithOptions(_: Context, _: engine.ScriptSource, _: []const u8, _: engine.ClassicScriptOptions, _: engine.Reporter) Error!void {
    return error.NotSupported;
}

pub fn runClassicScriptRethrowingErrors(_: Context, _: engine.ScriptSource, _: []const u8, _: ?*anyopaque, _: bool) Error!void {
    return error.NotSupported;
}
pub fn evaluateClassicScript(_: Context, _: engine.ScriptSource, _: []const u8, _: ?*anyopaque, _: engine.Reporter) Error!Owned {
    return error.NotSupported;
}
pub fn evaluateClassicScriptToString(_: Context, _: engine.ScriptSource, _: []const u8, _: ?*anyopaque, _: Allocator, _: engine.Reporter) Error![]u8 {
    return error.NotSupported;
}
pub fn evaluateReplScript(_: Context, _: []const u8, _: *const engine.PromiseReactionSteps, _: ?*anyopaque) Error!engine.ReplInput {
    return error.NotSupported;
}
pub fn compileEventHandler(_: Context, _: *const engine.EventHandlerSource, _: engine.Reporter) Error!?Owned {
    return error.NotSupported;
}
pub fn prepareToRunScript(_: Context) Error!ScriptScope {
    return error.NotSupported;
}
pub fn cleanUpAfterRunningScript(_: ScriptScope) void {}
pub fn runInRealm(_: Context, _: engine.RealmSteps, _: ?*anyopaque) Error!void {
    return error.NotSupported;
}
pub fn runTaskInRealm(_: Context, _: engine.RealmSteps, _: ?*anyopaque) Error!void {
    return error.NotSupported;
}
pub fn performMicrotaskCheckpoint(_: *Agent) Error!void {}
pub fn queueMicrotask(_: *Agent, _: engine.RealmSteps, _: ?*anyopaque) Error!void {
    return error.NotSupported;
}
pub fn queueAgentMicrotask(_: Context, _: engine.RealmSteps, _: ?*anyopaque) Error!void {
    return error.NotSupported;
}
pub fn extractErrorInformation(_: Context, _: JSValue, _: Allocator) Error!engine.ErrorInfo {
    return error.NotSupported;
}
/// The public C API has no stack inspection but JSContextCreateBacktrace,
/// a formatted string (URL and line, no column) - the route for this later.
/// Until then a violation carries no source location here.
pub fn runningScriptLocation(_: *Agent, _: Allocator) Error!?engine.ScriptLocation {
    return null;
}
/// Long Animation Frames "apply source location" needs where a function was
/// defined; this adapter cannot say.
pub fn functionDefinitionLocation(_: Context, _: JSValue, _: Allocator) Error!?engine.FunctionDefinitionLocation {
    return null;
}
pub fn parseModule(_: Context, _: []const u8, _: engine.SourcePosition, _: []const u8, _: ?*anyopaque) Error!engine.ParseResult {
    return error.NotSupported;
}
pub fn parseJSONModule(_: Context, _: []const u8, _: []const u8, _: ?*anyopaque) Error!engine.ParseResult {
    return error.NotSupported;
}
pub fn createDefaultExportSyntheticModule(_: Context, _: JSValue, _: []const u8, _: ?*anyopaque) Error!*engine.ModuleRecord {
    return error.NotSupported;
}
pub fn moduleRequests(_: *engine.ModuleRecord, _: Allocator) Error![]engine.ModuleRequest {
    return error.NotSupported;
}
pub fn linkModule(_: Context, _: *engine.ModuleRecord, _: engine.ResolveModule, _: ?*anyopaque) Error!?Owned {
    return error.NotSupported;
}
pub fn evaluateModule(_: Context, _: *engine.ModuleRecord) Error!engine.ModuleEvaluation {
    return error.NotSupported;
}
pub fn finishDynamicImport(_: *engine.ImportRequest, _: engine.DynamicImportOutcome) void {}
pub fn discardDynamicImport(_: *engine.ImportRequest) void {}
pub fn releaseModuleRecord(_: *engine.ModuleRecord) void {}

// 4.4 Invoking callbacks
/// TODO (once linked): refuse a callback whose associated realm's global is
/// a Window whose associated Document is not fully active - a Window realm
/// destroyWindowRealm detached - with OperationFailed, nothing called, thrown
/// or reported, as the V8 adapter does (engine_protocol.zig
/// invokeCallbackFunction; tests/v8/page_realm_operations_test.zig pins it).
/// TODO (once linked, with [script_abort] and [agent_kill]): a call the
/// host's abort ended answers error.ScriptAborted, never OperationFailed and
/// never a throw (engine.Error; GitHub #612). The adapter asks the abort
/// itself - JSContextGroupSetExecutionTimeLimit's callback returns true -
/// so it knows the call JSObjectCallAsFunction then ends is its abort's,
/// not a script's throw; WebKit's own bindings ask vm.isTerminationException
/// (JSDOMExceptionHandling.cpp reportException), which the public C API does
/// not expose. A killed agent's callback is refused with ScriptAborted too.
// TODO(refcount step 7, docs/engine-protocol.md "Deferred teardown"): when
// this adapter binds platform objects and invokes callbacks, it counts every
// binding entry and every native-to-script callback invocation on the agent's
// DeferredTeardown.algorithm_depth (enterAlgorithm; leaveAlgorithmToScript at
// a binding's return, leaveAlgorithmToNative at a callback's), and
// requestGarbageCollection finalizes and drains only at depth zero
// (oweRequestedCollection) - as the V8 adapter's dom_algorithm.zig does.
pub fn invokeCallbackFunction(_: Context, _: []const u8, _: *const engine.CallbackFunction, _: engine.CallbackThis, _: []const JSValue, _: engine.ExceptionBehavior) Error!engine.Completion {
    return error.NotSupported;
}

/// WebIDL "construct a callback function". Linked: JSObjectIsConstructor
/// (false is a TypeError of the realm, the throw completion), then, in the
/// function's context with the callback context pushed as the incumbent,
/// JSObjectCallAsConstructor(ctx, F, argc, argv, &exception) - a non-null
/// `exception` is the throw completion, else the result is the normal one
/// (JSValueProtect'ed as the Owned).
pub fn constructCallbackFunction(_: Context, _: []const u8, _: *const engine.CallbackFunction, _: []const JSValue) Error!engine.Completion {
    return error.NotSupported;
}
pub fn callUserObjectOperation(_: Context, _: []const u8, _: *const engine.CallbackInterface, _: []const u8, _: engine.CallbackThis, _: []const JSValue, _: engine.ExceptionBehavior) Error!engine.Completion {
    return error.NotSupported;
}
pub fn invokeCallbackFunctionAs(comptime R: type, comptime _: engine.ReturnOptions, _: Context, _: *const engine.CallbackFunction, _: engine.CallbackThis, _: anytype, _: engine.ExceptionBehavior, _: std.mem.Allocator) Error!engine.Returned(R) {
    return error.NotSupported;
}
pub fn invokeCallbackFunctionToPromise(comptime _: engine.PromiseResolution, comptime _: []const u8, _: Context, _: *const engine.CallbackFunction, _: engine.CallbackThis, _: anytype) Error!Owned {
    return error.NotSupported;
}
pub fn constructCallbackFunctionAs(comptime R: type, comptime _: engine.ReturnOptions, _: Context, _: *const engine.CallbackFunction, _: anytype, _: std.mem.Allocator) Error!engine.Returned(R) {
    return error.NotSupported;
}
pub fn callUserObjectOperationAs(comptime R: type, comptime _: engine.ReturnOptions, _: Context, _: *const engine.CallbackInterface, _: []const u8, _: engine.CallbackThis, _: anytype, _: engine.ExceptionBehavior, _: std.mem.Allocator) Error!engine.Returned(R) {
    return error.NotSupported;
}
pub fn convertFromJS(comptime T: type, comptime _: engine.ReturnOptions, _: Context, _: JSValue, _: std.mem.Allocator) Error!engine.Returned(T) {
    return error.NotSupported;
}
pub fn releaseReturned(comptime R: type, _: std.mem.Allocator, held: engine.Held(R)) void {
    held.js.release();
}
pub fn isCallable(_: Context, _: JSValue) bool {
    return false;
}
/// JSObjectIsConstructor answers it once this adapter's values reach a
/// JSContextRef; like isCallable, there is none behind them yet.
pub fn isConstructor(_: Context, _: JSValue) bool {
    return false;
}
/// The binding's callback-function value is BORROWED for the call; the take
/// is a hold of the caller's own, released once. No engine is linked, so
/// there is no binding value to take: undefined, nothing to release.
// No engine to hold a function in: the kept value is undefined, with no
// callback context.
pub fn keepCallbackFunction(_: engine.BorrowedCallbackFunction) engine.CallbackFunction {
    return .{ .function = .{ .value = JSValue.jsUndefined }, .context = null };
}
pub fn keepCallbackInterface(_: engine.BorrowedCallbackInterface) engine.CallbackInterface {
    return .{ .object = .{ .value = JSValue.jsUndefined }, .context = null };
}

// 4.5 ECMAScript values
pub fn getProperty(_: Context, _: JSValue, _: []const u8) Error!Owned {
    return error.NotSupported;
}
pub fn setProperty(_: Context, _: JSValue, _: []const u8, _: JSValue) Error!void {
    return error.NotSupported;
}
pub fn defineOwnProperty(_: Context, _: JSValue, _: []const u8, _: JSValue, _: engine.PropertyAttributes) Error!void {
    return error.NotSupported;
}
pub fn hasProperty(_: Context, _: JSValue, _: []const u8) Error!bool {
    return error.NotSupported;
}
/// Read from the value's IDL arm; with no engine, a handle or a platform
/// object is an object.
pub fn typeOf(_: Context, value: JSValue) engine.ValueType {
    return switch (value) {
        .undefined => .undefined,
        .null => .null,
        .boolean => .boolean,
        .number => .number,
        .string => .string,
        .handle, .instance => .object,
    };
}
/// SameValue over the IDL arms: numbers by SameValue (NaN is NaN, +0 is not
/// -0), strings by their code units, objects by identity.
pub fn sameValue(_: Context, a: JSValue, b: JSValue) bool {
    return switch (a) {
        .undefined => b == .undefined,
        .null => b == .null,
        .boolean => |x| b == .boolean and b.boolean == x,
        .number => |x| b == .number and (if (std.math.isNan(x)) std.math.isNan(b.number) else x == b.number and std.math.signbit(x) == std.math.signbit(b.number)),
        .string => |x| b == .string and std.mem.eql(u8, x.data, b.string.data),
        .handle => |x| b == .handle and x.ptr == b.handle.ptr,
        .instance => |x| b == .instance and x == b.instance,
    };
}
/// engine.identityHash (lane rejprom1): NotSupported, as engine.WeakHold.
pub fn identityHash(_: Context, _: JSValue) Error!u32 {
    return error.NotSupported;
}
/// ECMAScript ToBoolean over the IDL arms. Only an engine makes a handle,
/// and this adapter has none: a handle is an object.
pub fn toBoolean(_: Context, value: JSValue) bool {
    return switch (value) {
        .undefined, .null => false,
        .boolean => |b| b,
        .number => |n| !(n == 0 or std.math.isNan(n)),
        .string => |text| text.data.len != 0,
        .handle, .instance => true,
    };
}
pub fn retainValue(_: Context, value: JSValue) Error!Owned {
    return switch (value) {
        // No engine resource: held by value (the protocol's contract).
        .undefined, .null, .boolean, .number => .{ .value = value },
        else => error.NotSupported,
    };
}
pub fn releaseValue(_: Owned) void {}
pub fn throwValue(_: Context, _: JSValue) Error!void {
    return error.NotSupported;
}
pub fn completionOf(_: Context, _: *const fn (data: ?*anyopaque) Error!void, _: ?*anyopaque) Error!?Owned {
    return error.NotSupported;
}
/// No engine is linked, so nothing is ever pending (throwValue is
/// NotSupported): the steps run. Linked, JSC reports a throw through each
/// call's `JSValueRef* exception` out-parameter, never as engine state: the
/// adapter keeps the value an operation's call reported in its own pending
/// slot (that is what ExceptionPending means here), and this stashes it
/// around the steps and puts it back.
pub fn withPendingExceptionSetAside(_: *engine.Agent, steps: *const fn (data: ?*anyopaque) void, data: ?*anyopaque) Error!void {
    steps(data);
}
pub fn parseJsonToValue(_: Context, _: []const u8) Error!Owned {
    return error.NotSupported;
}
/// JSC: JSGlobalContextCreateInGroup(the realm's context group, null) - a new
/// global object - then JSValueMakeFromJSONString in it, JSValueProtect the
/// result and JSGlobalContextRelease the context (the result keeps its
/// global alive). JSValueMakeFromJSONString answers null with no exception for
/// invalid JSON, so the caller's SyntaxError is made in the caller's context
/// (a generic message) and thrown there.
pub fn parseJsonInNewGlobal(_: Context, _: []const u8) Error!Owned {
    return error.NotSupported;
}
/// JSC: JSObjectGetPropertyForKey would run getters; the C API's
/// JSObjectHasPropertyForKey is HasProperty, not HasOwnProperty - an own-key
/// check needs JSObjectCopyPropertyNames or the Reflect intrinsic.
pub fn hasOwnProperty(_: Context, _: JSValue, _: []const u8) Error!bool {
    return error.NotSupported;
}
/// JSC: JSValueIsDate, then the Date's valueOf through the intrinsic
/// Date.prototype.valueOf (the C API has no [[DateValue]] accessor).
pub fn thisTimeValue(_: Context, _: JSValue) ?f64 {
    return null;
}
/// JSC: JSValueIsArray is ECMAScript IsArray (it looks through a Proxy); an
/// Array exotic object check needs the Proxy excluded first.
pub fn isArrayExoticObject(_: Context, _: JSValue) bool {
    return false;
}
/// JSC: JSValueIsArray (IsArray), JSValueIsDate and JSValueGetTypedArrayType
/// answer some kinds; the C API has no Map, Set, Promise, Proxy or Error
/// test, so a linked JSC needs the intrinsics' brand checks for the rest.
pub fn objectKind(_: Context, _: JSValue) engine.ObjectKind {
    return .other;
}
/// JSC: the C API cannot read [[MapData]] or [[SetData]] without running
/// %MapIteratorPrototype%.next.
pub fn collectionEntries(_: Context, _: JSValue) Error!Owned {
    return error.NotSupported;
}
/// JSC: JSObjectMakeDate(ctx, 1, &number, &exception).
pub fn createDate(_: Context, _: f64) Error!Owned {
    return error.NotSupported;
}
/// JSC: JSValueCreateJSONString(ctx, value, 0, &exception) - null with no
/// exception is JSON.stringify's undefined (TypeError) - then
/// JSStringGetUTF8CString.
pub fn serializeJsonToBytes(_: Context, _: JSValue, _: Allocator) Error![]u8 {
    return error.NotSupported;
}
/// HTML's pattern attribute: TODO(protocol): implement (JSC: JSObjectMakeRegExp
/// in a context group of the adapter's own, so the page's RegExp is not reached).
pub fn matchesPatternAttribute(_: Context, _: []const u8, _: []const u8) error{ InvalidPattern, NotSupported, OutOfMemory }!bool {
    return error.NotSupported;
}
/// URLPattern's RegExpCreate: TODO(protocol): implement once JavaScriptCore is
/// linked (JSObjectMakeRegExp with the pattern and "v" or "vi" in a global
/// context of the adapter's own, so the page's RegExp is not reached; the
/// exception it fills in is InvalidPattern). No engine is linked yet.
pub fn regExpCreateCheck(_: Context, _: []const u8, _: bool) error{ InvalidPattern, NotSupported, OutOfMemory }!void {
    return error.NotSupported;
}
/// URLPattern's RegExpBuiltinExec: TODO(protocol): implement once JavaScriptCore
/// is linked (that context's own RegExp.prototype.exec, called with
/// JSObjectCallAsFunction on the JSObjectMakeRegExp object; its elements read
/// with JSObjectGetPropertyAtIndex). No engine is linked yet.
pub fn regExpBuiltinExecCaptures(_: Context, _: []const u8, _: bool, _: []const u8, _: Allocator) error{ InvalidPattern, NotSupported, OutOfMemory }!?[]?[]u8 {
    return error.NotSupported;
}
/// ORB's ParseText(sourceText, Script): TODO(protocol): implement once
/// JavaScriptCore is linked (JSCheckScriptSyntax - public C API - in a global
/// context of the adapter's own, its exception set aside: false for a
/// SyntaxError). No engine is linked yet.
pub fn parseTextAsScript(_: *Agent, _: []const u8) error{ NotSupported, OutOfMemory }!bool {
    return error.NotSupported;
}

/// engine.scriptStream*: no streaming parse here - Fetch parses the whole
/// text with parseTextAsScript ([ruling orb1-18]). TODO(GH #569): JavaScriptCore has no public streaming parse; JSCheckScriptSyntax over the whole text is its parse.
pub fn scriptStreamBegin(_: *Agent) error{ NotSupported, Busy, OutOfMemory }!*engine.ScriptStream {
    return error.NotSupported;
}
// No stream is ever begun here: the rest answer as a parse that found
// errors would, and hold nothing.
pub fn scriptStreamPush(_: *engine.ScriptStream, _: []const u8) error{OutOfMemory}!void {}
pub fn scriptStreamEnd(_: *engine.ScriptStream) void {}
pub fn scriptStreamState(_: *engine.ScriptStream) engine.ScriptStreamState {
    return .rejected;
}
pub fn scriptStreamFinish(_: *Agent, _: *engine.ScriptStream, _: []const u8) error{OutOfMemory}!bool {
    return false;
}
pub fn scriptStreamRelease(_: *Agent, _: *engine.ScriptStream) void {}

// 4.6 WebIDL: ECMAScript to IDL
pub fn convertToDOMString(_: Context, _: JSValue, _: Allocator) Error![]u8 {
    return error.NotSupported;
}
pub fn convertToUSVString(_: Context, _: JSValue, _: Allocator) Error![]u8 {
    return error.NotSupported;
}
pub fn convertToUnrestrictedDouble(_: Context, _: JSValue) Error!f64 {
    return error.NotSupported;
}
pub fn convertToPlatformObject(_: Context, _: JSValue) ?*Instance {
    return null;
}
pub fn convertToSequenceOfPlatformObjects(_: Context, _: JSValue, _: Allocator) Error![]*Instance {
    return error.NotSupported;
}
pub fn convertToSequenceOfObjects(_: Context, _: JSValue, _: Allocator) Error![]Owned {
    return error.NotSupported;
}
pub fn convertToSequenceOfDOMStrings(_: Context, _: JSValue, _: Allocator) Error!?[][]u8 {
    return error.NotSupported;
}
pub fn convertToRecordOfStrings(_: Context, _: JSValue, _: engine.StringConversion, _: engine.StringConversion, _: Allocator) Error![]engine.StringRecordEntry {
    return error.NotSupported;
}
pub fn enumerableOwnPropertyKeys(_: Context, _: JSValue, _: Allocator) Error![][]u8 {
    return error.NotSupported;
}
pub fn getCopyOfBufferSourceBytes(_: Context, _: JSValue, _: Allocator) Error!?[]u8 {
    return error.NotSupported;
}
/// JSC: JSValueGetTypedArrayType, then JSObjectGetArrayBufferBytesPtr /
/// JSObjectGetTypedArrayBytesPtr (a SharedArrayBuffer is an ArrayBuffer to
/// the C API) - copied at once.
pub fn getCopyOfAllowSharedBufferSourceBytes(_: Context, _: JSValue, _: Allocator) Error!?[]u8 {
    return error.NotSupported;
}
pub fn borrowBufferSourceBytes(_: Context, _: JSValue) ?[]const u8 {
    return null;
}
pub fn convertToSequence(_: Context, _: JSValue, _: Allocator) Error![]Owned {
    return error.NotSupported;
}
pub fn convertToSequenceOfStringPairs(_: Context, _: JSValue, _: engine.StringConversion, _: Allocator) Error!?[]engine.StringRecordEntry {
    return error.NotSupported;
}
pub fn iterate(_: Context, _: JSValue, _: engine.IterateSteps, _: ?*anyopaque) Error!bool {
    return error.NotSupported;
}
pub fn getIterator(_: Context, _: JSValue, _: engine.IteratorKind) Error!*engine.IteratorRecord {
    return error.NotSupported;
}
pub fn iteratorNext(_: Context, _: *engine.IteratorRecord) Error!Owned {
    return error.NotSupported;
}
pub fn iteratorReturn(_: Context, _: *engine.IteratorRecord, _: JSValue) Error!?Owned {
    return error.NotSupported;
}
pub fn iteratorResult(_: Context, _: JSValue) Error!engine.IteratorResult {
    return error.NotSupported;
}
pub fn releaseIteratorRecord(_: *engine.IteratorRecord) void {}
pub fn keepIteratorRecordTraced(_: *Instance, _: *engine.IteratorRecord) Error!void {
    return error.NotSupported;
}
pub fn traceIteratorRecord(_: *Tracer, _: *const engine.IteratorRecord) void {}

// 4.7 WebIDL: IDL to ECMAScript
pub fn createSequenceOfValues(_: Context, _: []const JSValue) Error!Owned {
    return error.NotSupported;
}
pub fn createSequenceOfPlatformObjects(_: Context, _: []const *Instance) Error!Owned {
    return error.NotSupported;
}
pub fn createLocationObject(_: Context, _: JSValue) Error!Owned {
    return error.NotSupported;
}
pub fn createDictionaryObject(_: Context, _: []const engine.DictionaryMember) Error!Owned {
    return error.NotSupported;
}
pub fn createObservableArray(_: Context, _: engine.ObservableArrayOptions) Error!JSValue {
    return error.NotSupported;
}
pub fn observableArrayItems(_: JSValue, _: std.mem.Allocator, _: *std.ArrayList(*Instance)) Error!void {
    return error.NotSupported;
}
pub fn replaceObservableArrayItems(_: JSValue, _: []const JSValue) Error!void {
    return error.NotSupported;
}
pub fn createFrozenArray(_: Context, _: []const JSValue) Error!Owned {
    return error.NotSupported;
}
pub fn createAsyncIterator(_: Context, _: *const engine.AsyncIteratorSteps, _: ?*anyopaque) Error!Owned {
    return error.NotSupported;
}

// 4.8 Exceptions
pub fn createSimpleException(_: Context, _: engine.SimpleExceptionKind, _: []const u8) Error!Owned {
    return error.NotSupported;
}
pub fn createDOMException(_: Context, _: []const u8, _: []const u8) Error!Owned {
    return error.NotSupported;
}

// 4.9 Promises
pub fn createPromise(_: Context) Error!engine.PromiseCapability {
    return error.NotSupported;
}
pub fn resolvePromise(_: *engine.PromiseCapability, _: JSValue) Error!void {
    return error.NotSupported;
}
pub fn rejectPromise(_: *engine.PromiseCapability, _: JSValue) Error!void {
    return error.NotSupported;
}
pub fn releasePromiseCapability(_: *engine.PromiseCapability) void {}
pub fn capabilityPromise(_: *const engine.PromiseCapability) ?JSValue {
    return null;
}
/// Lane leak2: no capability is ever kept traced here - it keeps its strong
/// handles (the protocol's NotSupported answer).
pub fn keepPromiseCapabilityTraced(_: *Instance, _: *engine.PromiseCapability) Error!void {
    return error.NotSupported;
}
pub fn tracePromiseCapability(_: *Tracer, _: *const engine.PromiseCapability) void {}
pub fn keepPromiseCapabilityStrong(_: *engine.PromiseCapability) Error!void {}
pub fn createResolvedPromise(_: Context, _: JSValue) Error!Owned {
    return error.NotSupported;
}
pub fn createRejectedPromise(_: Context, _: JSValue) Error!Owned {
    return error.NotSupported;
}
pub fn promiseResolve(_: Context, _: JSValue) Error!engine.Completion {
    return error.NotSupported;
}
/// Fails: no step and no `dropped` ever runs, and the data stays the
/// caller's (engine.PromiseReactionSteps).
pub fn reactToPromise(_: Context, _: JSValue, _: *const engine.PromiseReactionSteps, _: ?*anyopaque) Error!void {
    return error.NotSupported;
}

pub fn queueRealmMicrotask(_: Context, _: *const engine.PromiseReactionSteps, _: ?*anyopaque) Error!void {
    return error.NotSupported;
}
pub fn markPromiseAsHandled(_: Context, _: JSValue) void {}
pub fn promiseIsHandled(_: Context, _: JSValue) bool {
    return false;
}

// 4.10 Buffers
pub fn createArrayBuffer(_: Context, _: []const u8) Error!Owned {
    return error.NotSupported;
}
pub fn allocateArrayBuffer(_: Context, _: usize) Error!Owned {
    return error.NotSupported;
}
pub fn createArrayBufferView(_: Context, _: engine.ViewType, _: JSValue, _: usize, _: usize) Error!Owned {
    return error.NotSupported;
}
pub fn describeArrayBufferView(_: Context, _: JSValue) ?engine.ArrayBufferViewDescription {
    return null;
}
pub fn writeIntoArrayBufferView(_: Context, _: JSValue, _: []const u8, _: usize) Error!void {
    return error.NotSupported;
}
pub fn borrowArrayBufferBytes(_: Context, _: JSValue) ?[]u8 {
    return null;
}
pub fn isDetachedBuffer(_: Context, _: JSValue) bool {
    return false;
}
pub fn canTransferArrayBuffer(_: Context, _: JSValue) bool {
    return false;
}
pub fn transferArrayBuffer(_: Context, _: JSValue) Error!Owned {
    return error.NotSupported;
}
pub fn getViewedArrayBuffer(_: Context, _: JSValue) Error!Owned {
    return error.NotSupported;
}

// 4.11 Structured serialization
pub fn structuredSerializeForStorage(_: Context, _: JSValue, _: Allocator) Error![]u8 {
    return error.NotSupported;
}
pub fn structuredSerializeForStorageWithAttachments(_: Context, _: JSValue, _: Allocator) Error!engine.SerializedForStorage {
    return error.NotSupported;
}
pub fn structuredDeserialize(_: Context, _: []const u8) Error!Owned {
    return error.NotSupported;
}
pub fn structuredSerializeWithTransfer(_: Context, _: JSValue, _: []const JSValue, _: engine.TransferableCheck, _: ?*anyopaque, _: Allocator) Error!engine.SerializedWithTransfer {
    return error.NotSupported;
}
pub fn structuredDeserializeWithTransfer(_: Context, _: []const u8, _: []const []const u8, _: []const *Instance) Error!Owned {
    return error.NotSupported;
}
pub fn structuredDeserializeWithOptions(_: Context, _: []const u8, _: engine.StructuredDeserializeOptions) Error!Owned {
    return error.NotSupported;
}
pub fn retainSharedMemory(_: *engine.SharedMemory) void {
    @panic("this adapter cannot produce shared memory");
}
pub fn releaseSharedMemory(_: *engine.SharedMemory) void {
    @panic("this adapter cannot produce shared memory");
}

// 4.11a WebAssembly Web API 2 [webassembly_streaming]: unsupported, so the
// hook is never called and nothing is ever handed a compilation.
pub fn appendWebAssemblyResponseBytes(_: *engine.WebAssemblyResponseCompilation, _: []const u8) Error!void {
    return error.NotSupported;
}

pub fn finishWebAssemblyResponse(_: *engine.WebAssemblyResponseCompilation, _: []const u8) void {}

pub fn abortWebAssemblyResponse(_: *engine.WebAssemblyResponseCompilation, _: ?JSValue) void {}

// 4.12 Platform objects
pub fn hasWrapper(_: *Instance) bool {
    return false;
}
/// Nothing is wrapped, so there is no wrapper to keep. Once the adapter wraps
/// platform objects, a keep is a `JSValueProtect` of the wrapper, which is
/// counted as the protocol is ("must be unprotected an equal number of times",
/// JSValueRef.h; refcount design 2.5 item 4).
/// Nothing to record, so nothing can fail (engine.keepPlatformObjectAliveChecked).
pub fn keepPlatformObjectAliveChecked(_: *Instance) Error!void {}
pub fn releasePlatformObject(_: *Instance) void {}
pub fn platformObjectDestroyed(_: *Instance) void {}
/// Nothing is wrapped, so no collection tears anything down: nothing to hold.
/// With JavaScriptCore linked, the teardowns its JSObjectFinalizeCallback
/// queues (4.12) wait while a hold lasts and run at the last resume, as V8's
/// do.
pub fn deferTeardowns(_: Context) void {}
pub fn resumeTeardowns(_: Context) void {}
/// Nothing is wrapped, so nothing is collected: there is no edge to draw.
/// With JavaScriptCore linked this is the owner relation of a managed
/// reference (`-[JSVirtualMachine addManagedReference:withOwner:]`, the public
/// API built for exactly this: the value lives while its owner's wrapper is
/// reachable).
/// Nothing to record, so nothing can fail (engine.traceChildChecked).
pub fn traceChildChecked(_: *Instance, _: *Instance, _: engine.TracedSlot) Error!void {}
pub fn forgetTracedChild(_: *Instance, _: engine.TracedSlot) void {}
/// No wrappers to hang an edge on (engine.traceChildFromWrappers): none.
pub fn traceChildFromWrappers(_: *Instance, _: *Instance, _: engine.TracedSlot) Error!engine.TracedFrom {
    return .none;
}
/// No traced values kept (the protocol's contract): the slot reads empty.
/// Nothing to record, so nothing can fail (engine.traceValueChecked).
pub fn traceValueChecked(_: *Instance, _: JSValue, _: engine.TracedSlot) Error!void {}
pub fn tracedValue(_: *Instance, _: engine.TracedSlot) ?Owned {
    return null;
}
/// No node is wrapped yet, so there is no opaque root to keep. Designed
/// (refcount design 2.5 item 3, decision D5): a per-realm WeakMap from the
/// pristine intrinsics maps each wrapper to an edge record holding its
/// parent's wrapper and its children's - an ephemeron, invisible to script.
pub fn joinOpaqueRoot(_: *Instance, _: *Instance) void {}
pub fn leaveOpaqueRoot(_: *Instance, _: *Instance) void {}
pub fn keepOpaqueRoot(_: *Instance, _: *Instance, _: engine.TracedSlot) void {}

/// No wrapper tracing: no collector consults the host (the wrapper
/// redesign's P5, design 3.3).
pub fn traceNodeWrapper(_: *Tracer, _: *const NodeWrapperSlot) void {}
/// engine.keepWrapperInYoungCollections: no wrapper is dropped in a
/// young collection here, so there is nothing to keep.
pub fn keepWrapperInYoungCollections(_: *Instance, _: bool) void {}

/// engine.TracedHold (refcount step 8). JavaScriptCore traces no values: a hold would
/// be a strong one, kept until released - with no engine linked there is no
/// value to keep, so the hold is empty and reads undefined.
pub fn keepCallbackFunctionTraced(_: engine.BorrowedCallbackFunction) engine.TracedCallback {
    return .{ .hold = .{}, .context = null };
}
pub fn keepCallbackInterfaceTraced(_: engine.BorrowedCallbackInterface) engine.TracedCallback {
    return .{ .hold = .{}, .context = null };
}
pub fn keepValueTraced(_: Context, value: JSValue) Error!engine.TracedValueHold {
    return switch (value) {
        .undefined, .null, .boolean, .number => .{ .inline_value = value },
        else => error.NotSupported,
    };
}
pub fn noteUnwrappedTracedOwner(_: *Instance) Error!void {}
pub fn forgetUnwrappedTracedOwner(_: *Instance) void {}
pub fn tracedHoldValue(_: engine.TracedHold) JSValue {
    return JSValue.jsUndefined;
}
pub fn tracedHoldIsEmpty(_: engine.TracedHold) bool {
    return true;
}
pub fn releaseTracedHold(_: engine.TracedHold) void {}
/// No collector tracing (the holds are strong): nothing to trace.
pub fn traceHeld(_: *Tracer, _: engine.TracedHold) void {}

/// engine.WeakHold (lane rejprom1): NotSupported. JavaScriptCore holds no value
/// weakly here; the one host that does (html.rejected_promises) runs only on
/// an engine with `promise_rejection_tracking`, which this one does not have.
pub fn keepValueWeak(_: Context, _: JSValue) Error!engine.WeakHold {
    return error.NotSupported;
}
pub fn weakHoldValue(_: Context, _: engine.WeakHold) Error!?Owned {
    return error.NotSupported;
}
pub fn weakHoldIs(_: Context, _: engine.WeakHold, _: JSValue) bool {
    return false;
}
pub fn weakHoldIsEmpty(_: engine.WeakHold) bool {
    return true;
}
pub fn releaseWeakHold(_: engine.WeakHold) void {}
pub fn traceWrapperOf(_: *Tracer, _: *Instance) void {}
pub fn traceVisitOnce(_: *Tracer, _: *const anyopaque) bool {
    return true;
}

// 4.13 Diagnostics tier
pub fn heapStatistics(_: *Agent) engine.HeapStatistics {
    return .{ .used = 0, .total = 0, .external = 0, .realm_count = 0, .detached_realm_count = 0 };
}
pub fn writeHeapSnapshot(_: *Agent, _: [:0]const u8) bool {
    return false;
}
/// [script_abort] is unsupported: never reached (the protocol gates it).
pub fn abortRunningScript(_: *Agent) void {}
pub fn resumeScripts(_: *Agent) void {}
/// [script_interrupt] is unsupported: never reached (the protocol gates it).
pub fn requestInterrupt(_: *Agent, _: engine.InterruptCallback, _: ?*anyopaque) void {}
pub fn interruptedInMicrotask(_: *Agent) bool {
    return false;
}
pub fn abortInterruptedScript(_: *Agent) void {}
/// [agent_kill] is unsupported: never reached (the protocol gates it).
pub fn killAgent(_: *Agent) void {}
pub fn diagnosticCounters(_: Allocator) Error![]engine.Counter {
    return error.NotSupported;
}
