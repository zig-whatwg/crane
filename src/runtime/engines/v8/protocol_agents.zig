//! The engine protocol's engine and agents on V8 (design 4.1): the platform
//! and the snapshot agents are made from, and an agent - an isolate - with
//! the host's hooks installed on it.
//!
//! protocol.zig forwards these operations here. V8 keeps its callbacks per
//! isolate but hands most of them no data, and an isolate's four data slots
//! are taken (the isolate allocator, its templates, the snapshot's data), so
//! each agent's hooks are found by its isolate in a process-wide table.
//! Agents live on different threads (a worker's is its own), hence the lock.

const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const engine = @import("engine");

const ffi = @import("ffi.zig");
const snapshot_loader = @import("snapshot_loader.zig");
const external_references = @import("external_references.zig");
const current_realm = @import("current_realm.zig");
const support = @import("protocol_support.zig");
const protocol_modules = @import("protocol_modules.zig");
const isolate_lifecycle = @import("isolate_lifecycle.zig");
const isolate_allocator = @import("isolate_allocator.zig");
const shadow_realm = @import("shadow_realm.zig");
const young_generation = @import("young_generation.zig");
const navigation_collection = @import("navigation_collection.zig");
const observable_array = @import("observable_array.zig");
const context_manager = @import("context_manager.zig");
/// worker_realm.zig's agent operations.
const worker_realm = @import("worker_realm.zig");
const protocol_realms = @import("protocol_realms.zig");
const protocol_webassembly = @import("protocol_webassembly.zig");
const protocol_script_stream = @import("protocol_script_stream.zig");
/// [repl_mode]: the agent's console session (AgentRecord `repl`).
const protocol_repl = @import("protocol_repl.zig");
/// The agent's inspector (AgentRecord `inspector`; engine section 4.2b).
const protocol_inspector = @import("protocol_inspector.zig");
/// An agent's WebAssembly streaming compilations (AgentRecord
/// `webassembly_compilations`), named for tests/v8.
pub const WebAssemblyCompilations = protocol_webassembly.Compilations;

const Context = engine.Context;
const Agent = engine.Agent;
const Error = engine.Error;

const log = std.log.scoped(.protocol_agents);

// ============================================================================
// initializeEngine / deinitializeEngine
// ============================================================================

/// V8's bytes of the snapshot initializeEngine was given (its stamp split
/// off), BORROWED until deinitializeEngine. Read by createAgent on any
/// thread, written only while no agent is being made. Every agent restored
/// from it reads these bytes IN PLACE for its whole life - no copy per
/// isolate (v8_Isolate_NewFromSnapshot) - which the protocol allows: the
/// host lends them until deinitializeEngine, and that comes after every
/// agent is destroyed (engine_protocol.zig). One blob for every isolate of
/// the process, as Chromium points every isolate's StartupData into its one
/// snapshot mapping (gin/v8_initializer.cc, GetMappedFileData).
// process-wide: the one blob every isolate of the process restores from (V8 keeps one read-only heap per process); written by initializeEngine/deinitializeEngine at the process start and end - and by snapshot tests, which run alone - only when it changes (setEngineSnapshot), so another Browser's createAgent reading it on its thread races no write
var engine_snapshot: ?[]const u8 = null;

/// Set `engine_snapshot`, writing nothing when it already holds `blob`. A
/// test's own initializeEngine(.{}) beside another Browser's createAgent (the
/// many-Browsers variant: tests/html's engine-starting tests, ev1 among them)
/// then puts the null that is there back as a read, not a write - the data
/// race ThreadSanitizer reported (lane gstate4's -Dsanitize-thread
/// -Dmany-browsers tests-html run). The same rule as every hook slot's
/// install (src/process/hook.zig). A test that CHANGES the snapshot restores
/// agents from it and runs alone (build.zig `snapshot_first`).
fn setEngineSnapshot(blob: ?[]const u8) void {
    if (sameBlob(engine_snapshot, blob)) return;
    engine_snapshot = blob;
}

/// Whether two snapshot blobs are the same bytes (the same pointer and
/// length; both absent counts as the same).
fn sameBlob(a: ?[]const u8, b: ?[]const u8) bool {
    const x = a orelse return b == null;
    const y = b orelse return false;
    return x.ptr == y.ptr and x.len == y.len;
}

test "the engine snapshot is the same blob only for the same bytes, or both absent" {
    const bytes = "0123456789";
    try std.testing.expect(sameBlob(null, null));
    try std.testing.expect(sameBlob(bytes[0..4], bytes[0..4]));
    try std.testing.expect(!sameBlob(null, bytes[0..4]));
    try std.testing.expect(!sameBlob(bytes[0..4], null));
    try std.testing.expect(!sameBlob(bytes[0..4], bytes[0..5]));
    try std.testing.expect(!sameBlob(bytes[0..4], bytes[1..5]));
}

/// Prepare V8 for agents: its flags and platform - once per process: V8
/// freezes its flags when the platform starts and cannot start again after
/// it stops - and the snapshot agents may be made from.
pub fn initializeEngine(options: engine.EngineOptions) Error!void {
    // The runtime flags, then the platform, in one start that any thread may
    // be first to (v8_Platform_Start). Started already - by an isolate made
    // before this (ffi.v8_Isolate_New starts V8 with these same flags), or by
    // an earlier initializeEngine - it is a no-op; started with other flags,
    // which then stay in effect, it says so at err level.
    snapshot_loader.initializePlatformForRuntime();
    // [code_generation_checks]: the process's dispatchers, once, before any
    // agent's thread runs; each agent enables its isolate's callbacks.
    ffi.v8_SetProtocolCodeGenerationDispatchers(onCodeGenerationFromStrings, onWasmCodeGeneration);
    // HostPromiseRejectionTracker's and [module_scripts]' (import(),
    // import.meta.url and .resolve), the same way. Every createAgent used to
    // set these - one process global written on each agent's own thread, a
    // data race between Browsers (ThreadSanitizer, lane tsanfix1;
    // docs/testing/test-variant-findings-2026-11-02.tsv F1); AGENTS.md
    // "Global state" rule 2: installed once, at process start.
    ffi.v8_SetProtocolPromiseRejectDispatcher(onPromiseReject);
    ffi.v8_SetProtocolModuleDispatchers(protocol_modules.onDynamicImport, protocol_modules.onImportMetaUrl, protocol_modules.onImportMetaResolve);
    // HostCreateShadowRealmContextCallback's, the same way.
    shadow_realm.installDispatcher();
    // [webassembly_streaming]: the WasmStreamingCallback's, the same way.
    ffi.v8_SetProtocolWasmStreamingDispatcher(protocol_webassembly.onWasmStreaming);
    // [cross_origin_objects]: the access checks' dispatch, the same way.
    @import("cross_origin.zig").installDispatch();
    const blob: ?[]const u8 = if (options.snapshot) |stamped| usableSnapshot(stamped) catch |err| {
        setEngineSnapshot(null);
        return err;
    } else null;
    setEngineSnapshot(blob);
}

/// The V8 blob inside `stamped_data`, when this build can restore it: a blob
/// this build's snapshot generator made (its stamp), that V8 accepts, made
/// against the external references this build registers. A blob restored
/// against another build's references wires every callback to whatever sits
/// at its index now (docs/lessons/
/// debugging-a-tracked-build-artifact-shadows-the-build.md).
fn usableSnapshot(stamped_data: []const u8) Error![]const u8 {
    const stamped = snapshot_loader.splitStamp(stamped_data) orelse {
        log.warn("the snapshot carries no build stamp - not made by this build's snapshot generator", .{});
        return error.OperationFailed;
    };
    if (stamped.blob.len < 8 or !ffi.v8_Snapshot_IsValid(stamped.blob.ptr, @intCast(stamped.blob.len))) {
        log.warn("V8 does not accept the snapshot", .{});
        return error.OperationFailed;
    }
    // Registered in the order the generator registered them: V8 resolves a
    // callback by its index.
    external_references.registerAllExternalReferences();
    const count = external_references.getExternalReferenceStats().count;
    // Another engine build's blob is refused before V8 sees it: V8 compares
    // only its version and would abort deserializing it (snapshot_loader.zig
    // stamp_magic).
    if (!snapshot_loader.stampMatches(stamped, count, snapshot_loader.build_id)) {
        snapshot_loader.warnRefused(stamped, count, snapshot_loader.build_id);
        return error.OperationFailed;
    }
    return stamped.blob;
}

/// The end of the engine for the host: the snapshot is forgotten (the host
/// may free it). V8's platform is kept - a V8 process cannot initialize it
/// again - so a later initializeEngine starts from where this left off.
///
/// The protocol calls this after every agent is destroyed. An agent restored
/// from the snapshot that is still alive reads the host's bytes in place, so
/// freeing them now would leave it a dangling blob for its next realm: said
/// loudly here, where the host broke the order, rather than as a crash in
/// whatever realm that agent makes next.
pub fn deinitializeEngine() void {
    if (engine_snapshot != null) {
        const live = liveSnapshotAgents();
        if (live != 0) log.err("deinitializeEngine with {d} agent(s) restored from the snapshot still alive: they read its bytes in place, so the host must destroy them before it frees the snapshot", .{live});
    }
    setEngineSnapshot(null);
}

// ============================================================================
// Agents
// ============================================================================

/// AgentRecord.read_path_counts: Debug builds' counts of the calls the
/// global's and a Document's read paths make into the binding.
pub const ReadPathCounts = struct {
    /// Document's named interceptor getter, run by V8 (WebIDL 3.9.1
    /// [[Get]] of a legacy platform object): a name neither the document
    /// nor its prototype chain has.
    document_named_interceptor_gets: u64 = 0,
    /// The getters of the Window attributes whose value the realm keeps on
    /// its global (`document`, `window`, `self`, `frames`): run only for a
    /// call of the getter itself, never for a property read.
    window_cached_getter_calls: u64 = 0,
};

/// Count one call on the current agent's `read_path_counts` - in Debug
/// builds; nothing at all in the others.
pub inline fn countReadPath(isolate: *ffi.Isolate, comptime field: []const u8) void {
    if (comptime @import("builtin").mode != .debug) return;
    const record = callbackRecordOf(isolate) orelse return;
    @field(record.read_path_counts, field) += 1;
}

/// The current isolate's agent's read path counts (diagnostics); zeros
/// with none.
pub fn readPathCountsOfCurrent() ReadPathCounts {
    const isolate = ffi.v8_Isolate_GetCurrent() orelse return .{};
    const record = callbackRecordOf(isolate) orelse return .{};
    return record.read_path_counts;
}

/// What the adapter keeps for an agent it made: the host's hooks.
pub const AgentRecord = struct {
    isolate: *ffi.Isolate,
    /// `createAgent` entered the isolate for the agent's life - the agent is
    /// its thread's (no other isolate was current there) - and
    /// `destroyAgent` exits it after every realm of the agent ended.
    entered_for_life: bool = false,
    hooks: *const engine.HostHooks,
    host: ?*anyopaque,
    /// AgentOptions.host_state: the embedder's state for the agent, BORROWED
    /// for its life (engine.hostStateOf).
    host_state: ?*engine.HostState = null,
    /// AgentOptions.allocator: the agent's own state.
    allocator: std.mem.Allocator,
    /// The isolate was restored from the engine's snapshot, whose bytes it
    /// reads in place for its whole life (v8_Isolate_NewFromSnapshot): the
    /// host may free them only after the agent is destroyed
    /// (`liveSnapshotAgents`, deinitializeEngine).
    from_snapshot: bool = false,
    /// navigation_collection.zig: how many bytes V8's heap must hold (its
    /// objects plus its ArrayBuffer backing stores) for the collection
    /// after a main frame's navigation; null: none is sent. The build's
    /// (-Dv8-navigation-collection-mb);
    /// tests/v8 give an agent another (`setNavigationCollectionThreshold`).
    navigation_collection_threshold: ?usize = navigation_collection.threshold,
    /// How many of those collections the agent was sent (tests).
    navigation_collections: u64 = 0,
    /// What the read paths of the global and of a Document called back
    /// into the binding for (lane docfast1, GitHub #556 and #559; the
    /// diagnostics counters of the same names). Counted in Debug builds only,
    /// where a test asks that an ordinary read made no such call and that the
    /// call still happens where it must.
    read_path_counts: ReadPathCounts = .{},
    /// How many of the agent's realms have a stale cached `document`
    /// (WrapperCache.document_cache_stale, lane docfast1): above 0, an entry
    /// into any realm of the agent points them again (realm_entry.enter).
    /// Read and written on the agent's own thread.
    stale_document_caches: u32 = 0,
    /// The agent's ShadowRealms (shadow_realm.zig): made with the agent,
    /// freed by its end. Null when ShadowRealm support was not installed.
    shadow_realms: ?*shadow_realm.ShadowRealmCallbackData = null,
    /// The regexp operations' utility context and compiled regexps
    /// (engine.matchesPatternAttribute, regExpCreateCheck,
    /// regExpBuiltinExecCaptures; v8_wrapper.cpp, PatternMatcher): made on
    /// first use, on the agent's thread; deleted by its end.
    pattern_matcher: ?*ffi.PatternMatcher = null,
    /// [repl_mode]: the agent's console session (protocol_repl.Session) - an
    /// inspector of this isolate and one session of it, through which
    /// engine.evaluateReplScript evaluates console input. Made on the
    /// console's first use (`replSessionOf`), on the agent's thread; ended by
    /// the agent's end in two steps (endAgent says when). Never made for an
    /// agent no console evaluates in.
    repl: ?*protocol_repl.Session = null,
    /// THE agent's inspector (protocol_inspector.Inspector; engine section
    /// 4.2b): its V8Inspector - one per isolate - which the console's REPL
    /// sessions and a host's inspector sessions share. Made on the first need
    /// (`inspectorOf`), on the agent's thread; ended by the agent's end in the
    /// console session's two steps, after it (endAgent).
    inspector: ?*protocol_inspector.Inspector = null,
    /// AgentOptions.deferred_teardown: the host's queue a garbage tree's
    /// teardown goes to (dom.refcount_teardown, refcount step 7), BORROWED;
    /// the agent's end drains and closes it. For an agent made without one,
    /// `own_deferred_teardown`.
    deferred_teardown: ?*runtime.gc.DeferredTeardown = null,
    /// The agent's own queue, OWNED, when the host gave none (only a test's
    /// own agent): the adapter frees no node since the wrapper redesign's P2,
    /// so every agent needs a queue for what its counts leave garbage. It
    /// drains as a host's does - at a requested collection, each realm's
    /// end, the agent's end - but no event loop slices it; `endAgent` frees
    /// it, before the isolate is disposed (lane wr1 batch 2, the integrator's
    /// decision (A)).
    own_deferred_teardown: ?*runtime.gc.DeferredTeardown = null,
    /// The WindowProperties named properties object's template
    /// (window_properties.zig): this isolate's, made by its first window
    /// realm and reused by every later one, as Blink keeps its templates in
    /// V8PerIsolateData; disposed by the agent's end. Read and written on
    /// the agent's own thread only.
    window_properties_template: ?*ffi.FunctionTemplate = null,
    /// The agent's live ObservableArray states (observable_array.Registry):
    /// made by its first array, on the agent's thread; freed by its end.
    observable_arrays: ?*observable_array.Registry = null,
    /// The Window realms the agent made and that have not ended, by realm
    /// (protocol_realms.zig): written by createWindowRealm and each realm's
    /// end, read and written on the agent's own thread only; its storage is
    /// freed with the record (forgetAgent). Every Window realm ends before
    /// its agent, so it is empty by then.
    window_realms: protocol_realms.WindowRealms = .empty,
    /// The agent's Window realms whose end is under way (protocol_realms.
    /// endRealm's re-entrancy guard): a stack of nodes on the endRealm
    /// frames' own stacks, innermost first. Read and written on the agent's
    /// own thread only, its end included. It was a `threadlocal`.
    ending_window_realms: ?*const protocol_realms.EndingRealm = null,
    /// The agent's isolated worlds (protocol_worlds.zig): its world realms,
    /// by realm and by main realm, the worlds' options, the WindowProxies a
    /// navigation kept for them, and the host's observer. Read and written on
    /// the agent's own thread only (the walk reads it in a collection's
    /// atomic pause); freed with the record (removeAgent).
    worlds: @import("protocol_worlds.zig").AgentWorlds,
    /// [webassembly_streaming]: the compilations handed to the host's
    /// compilePotentialWebAssemblyResponse that it has not ended
    /// (protocol_webassembly.zig); the agent's end ends and frees them,
    /// before the isolate is disposed.
    webassembly_compilations: protocol_webassembly.Compilations,
    /// engine.scriptStream*: the agent's streaming parses - its owners' and
    /// the released ones still running (protocol_script_stream.zig); reaped
    /// on the agent's turn, ended and waited for first at its end, before the
    /// isolate is disposed ([ruling orb1-18]).
    script_streams: protocol_script_stream.Streams = .{},
    /// engine.deferTeardowns: the walks holding this agent's teardowns, and
    /// the collected entries waiting for the last of them to end
    /// (wrapper_cache.TeardownHolds). Read and written on the agent's own
    /// thread only; its storage is freed with the record (forgetAgent).
    teardown_holds: @import("wrapper_cache.zig").TeardownHolds,
    /// The agent's realms (context_manager.Realms): the context manager's
    /// record of every context it hosts for the agent, live and retired -
    /// as Blink keeps an isolate's state on its V8PerIsolateData and WebKit
    /// on its VM's client data. Read and written on the agent's own thread
    /// only; ended by the agent's end (context_manager.endAgentRealms), which
    /// frees this agent's realms and no other's. It was a threadlocal, which
    /// the thread's host agent's end took down whole.
    realms: context_manager.Realms,
    /// The agent's module records alive, by identity hash
    /// (protocol_modules.Records), for the callbacks V8 hands a module - a
    /// Link's referrer, import.meta. Read and written on the agent's own
    /// thread only, through its end; its storage goes with the record. It
    /// was a `threadlocal`, every agent's on the thread in one map.
    modules: protocol_modules.Records = .empty,
    /// The agent's worker realms made and not yet destroyed
    /// (worker_realm.Records): what each one's end needs once the context
    /// manager has retired it. Read and written on the agent's own thread
    /// only; its storage goes with the record. It was a `threadlocal`.
    worker_realms: worker_realm.Records = .empty,
    /// The agent's live wrapper caches, one per realm (wrapper_cache.Caches):
    /// where a cache looks for another of the agent's realms still wrapping
    /// an instance before it frees it. Read and written on the agent's own
    /// thread only, through its end; its storage goes with the record. It was
    /// a `threadlocal`.
    caches: @import("wrapper_cache.zig").Caches = .empty,
    /// How many "prepare to run script"s are open on the agent without their
    /// "clean up" (protocol_scripts.zig): each a realm execution context on
    /// the agent's JavaScript execution context stack - an agent's own
    /// (ECMAScript 9.4 "an agent ... has its own execution context stack"),
    /// whether or not a JavaScript frame runs above it. Read and written on
    /// the agent's own thread only. It was a `threadlocal`: one agent's open
    /// prepare made another agent on the thread skip its checkpoint.
    prepared_scripts: u32 = 0,
    /// The isolate's default microtask queue and the host microtasks queued
    /// in it: every realm's queue but a window agent's - a worker agent's
    /// realms, a Window realm made with no window agent, the utility
    /// contexts. The agent's thread only.
    default_queue: MicrotaskQueueState = .{},
    /// [window_agent_microtask_queues] The agent's similar-origin window
    /// agents' queues (`WindowAgentQueue`), in the order they were made: one
    /// per WindowRealmOptions.agent_cluster key its live Window realms were
    /// made with, and the ones whose last realm ended until a checkpoint
    /// finds them done (`releaseEndedWindowAgents`). Null for an agent with
    /// none - a worker's, a test's - whose checkpoints are the default
    /// queue's alone, as before. The agent's thread only.
    window_agent_queues: ?*WindowAgentQueue = null,
    /// The event loop's checkpoint of every queue runs (`checkpointEveryQueue`):
    /// each queue's completion leaves HostHooks.afterMicrotaskCheckpoint
    /// (HTML "perform a microtask checkpoint" steps 5-8: rejected promises,
    /// IndexedDB transactions, Long Animation Frames' pending script) owed
    /// (`checkpoint_hook_owed`), and it runs once, after the last queue - as
    /// it ran once at the end of the one shared queue's checkpoint. Run after
    /// the default queue, before a window agent's jobs, it finished a pending
    /// script before the reaction that is its script ran
    /// (tests/html/loaf1_script_timing_test.zig). The agent's thread only.
    deferring_checkpoint_hook: bool = false,
    checkpoint_hook_owed: bool = false,
    /// An interrupt's abort in force (engine.abortInterruptedScript), and
    /// what ends it: the outermost clean up after running script, or the
    /// end of the checkpoint it was made in. The agent's thread only.
    interrupted_abort: InterruptedAbort = .none,
    /// Small L1-hot freelist of `.objects`-allocated `QueuedMicrotask` nodes
    /// (capped at `free_microtasks_cap`), avoiding per-microtask quarantine
    /// churn on tight microtask chains (`observers.mutation-deliver`). Every
    /// cached node is freed in `endAgent`.
    free_microtasks: ?*QueuedMicrotask = null,
    free_microtasks_count: u8 = 0,
    /// Small L1-hot freelist of `.objects`-allocated `Reaction` nodes (capped
    /// at `free_reactions_cap`), avoiding per-reaction quarantine churn in
    /// tight async pipelines (`streams.pipe-through-decoder`,
    /// `streams.transform-chain`). Freed in `endAgent`.
    free_reactions: ?*@import("protocol_promises.zig").Reaction = null,
    free_reactions_count: u8 = 0,
    /// Small L1-hot freelist of `.objects`-allocated `V8PromiseHandle` nodes
    /// (capped at `free_promise_handles_cap`), avoiding per-promise quarantine
    /// churn in tight async pipelines. Freed in `endAgent`.
    free_promise_handles: ?*@import("engine.zig").V8PromiseHandle = null,
    free_promise_handles_count: u8 = 0,
    /// The agent is ending (`endAgent`): its hooks are forgotten, and
    /// `recordOf` no longer finds it - nothing reaches the host from here on,
    /// and nothing is made for the agent - while its realms end, which still
    /// look their contexts up (`realmsOf`). Then `removeAgent` takes it out.
    ending: bool = false,
    /// [memory_limit] The agent's script reached its memory limit and the
    /// agent is killed (memory_limit.zig; GH #418): nothing of it runs again.
    /// The near-heap-limit callback's data is this record.
    memory_limit: memory_limit.State = .{},
};

/// What memory_limit.zig's callback reads of `data`, the agent's record. An
/// agent whose end began reaches its host no more: its hook is not called.
fn memoryLimitAgentOf(data: *anyopaque) memory_limit.Agent {
    const record: *AgentRecord = @ptrCast(@alignCast(data));
    return .{
        .isolate = record.isolate,
        .hooks = if (record.ending) &no_memory_limit_hooks else record.hooks,
        .host = record.host,
        .state = &record.memory_limit,
    };
}
const no_memory_limit_hooks: engine.HostHooks = .{};

/// [memory_limit] Whether `isolate`'s agent is killed - its script reached
/// its memory limit: no script, callback, microtask or engine task of it may
/// run (memory_limit.zig). False for an isolate createAgent did not make. On
/// the agent's thread: one load there while the agent lives
/// (`fastRecordOf`), the registry - its record found through its end too,
/// unlike `recordOf` - once its end began.
pub fn memoryLimitExceeded(isolate: *ffi.Isolate) bool {
    const record = fastRecordOf(isolate) orelse blk: {
        std.Io.Threaded.mutexLockUncancelable(&agents_lock);
        defer std.Io.Threaded.mutexUnlock(&agents_lock);
        break :blk agents.get(isolate) orelse return false;
    };
    return record.memory_limit.isExceeded();
}

/// [memory_limit] The agent's near-heap-limit callback again on top of any
/// added after it: V8's inspector adds its own on Debugger.enable
/// (src/inspector/v8-debugger.cc V8Debugger::enable), and V8 calls only the
/// newest (Heap::InvokeNearHeapLimitCallback) - which would pause, raise the
/// limit to four times the initial one, and end the process when that is
/// reached. Called after an inspector dispatch (protocol_inspector).
pub fn raiseMemoryLimitCallback(isolate: *ffi.Isolate) void {
    const record = callbackRecordOf(isolate) orelse return;
    memory_limit.raiseAbove(isolate, &record.memory_limit, record, memoryLimitAgentOf);
}

/// The agent's teardown holds (engine.deferTeardowns); null for an isolate
/// createAgent did not make, which then holds nothing. Called on the agent's
/// own thread only.
pub fn teardownHoldsOf(isolate: *ffi.Isolate) ?*@import("wrapper_cache.zig").TeardownHolds {
    const record = recordOf(isolate) orelse return null;
    return &record.teardown_holds;
}

/// The agent's PatternMatcher, made on its first use; null for an isolate
/// createAgent did not make (a test's own), which then matches in a context
/// made for the call. Called on the agent's own thread only.
pub fn patternMatcherOf(isolate: *ffi.Isolate) ?*ffi.PatternMatcher {
    const record = callbackRecordOf(isolate) orelse return null;
    if (record.pattern_matcher == null) record.pattern_matcher = ffi.v8_PatternMatcher_New();
    return record.pattern_matcher;
}

/// The agent's inspector (protocol_inspector.zig), made on its first need
/// with the agent's allocator; null for an isolate createAgent did not make,
/// for an agent whose end has begun, or when V8 could not make one. Called
/// on the agent's own thread only, with its isolate entered.
pub fn inspectorOf(isolate: *ffi.Isolate) ?*protocol_inspector.Inspector {
    const record = recordOf(isolate) orelse return null;
    if (record.inspector == null) record.inspector = protocol_inspector.Inspector.create(record.allocator, isolate) catch null;
    return record.inspector;
}

/// The agent's inspector if one was made (never makes one): what an
/// operation that has nothing to do without one asks.
pub fn existingInspectorOf(isolate: *ffi.Isolate) ?*protocol_inspector.Inspector {
    const record = recordOf(isolate) orelse return null;
    return record.inspector;
}

/// [repl_mode] The agent's console session, made on its first use with the
/// agent's allocator; null for an isolate createAgent did not make (a test's
/// own), for an agent whose end has begun, or when V8 could not make one.
/// Called on the agent's own thread only, with its isolate entered.
pub fn replSessionOf(isolate: *ffi.Isolate) ?*protocol_repl.Session {
    const record = recordOf(isolate) orelse return null;
    if (record.repl == null) record.repl = protocol_repl.Session.create(record.allocator, isolate) catch null;
    return record.repl;
}

/// The agent's ObservableArray registry, made on its first use with the
/// agent's allocator; null for an isolate createAgent did not make, or when
/// there is no memory for it. Called on the agent's own thread only.
pub fn observableArraysOf(isolate: *ffi.Isolate) ?*observable_array.Registry {
    const record = callbackRecordOf(isolate) orelse return null;
    if (record.observable_arrays == null) record.observable_arrays = observable_array.Registry.create(record.allocator) catch null;
    return record.observable_arrays;
}

// process-wide: the lock over `agents`, the process's one index of live agents, which every Browser's and worker's thread reaches
var agents_lock: std.Io.Mutex = .init;
/// Tests only (tests/v8/cb8_stack_roots_test.zig): hold the agents' lock
/// from a thread of the test's, to pin that a collection's atomic pause
/// takes no lock (refcount step 8's stack roots, walked there). A build that
/// is not a test refuses to compile a call.
pub fn lockAgentsForTest() void {
    if (!@import("builtin").is_test) @compileError("lockAgentsForTest is for tests only");
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
}

/// Tests only: end `lockAgentsForTest`'s hold.
pub fn unlockAgentsForTest() void {
    if (!@import("builtin").is_test) @compileError("unlockAgentsForTest is for tests only");
    std.Io.Threaded.mutexUnlock(&agents_lock);
}

/// Every agent made by createAgent and not yet destroyed, by isolate.
// process-wide: V8's isolates are the process's, and a hook dispatch finds its agent's record by isolate from any thread; each Browser and worker adds and removes only its own agents' records, always under agents_lock (the records themselves are their Browser's or WorkerHost's)
var agents: std.AutoHashMapUnmanaged(*ffi.Isolate, *AgentRecord) = .empty;

/// How many agents createAgent restored from the engine's snapshot and that
/// are not yet ended - each reads the snapshot's bytes in place, so the host
/// may free them only when this is 0 (deinitializeEngine checks it).
pub fn liveSnapshotAgents() usize {
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    var count: usize = 0;
    var records = agents.valueIterator();
    while (records.next()) |record| {
        if (record.*.from_snapshot) count += 1;
    }
    return count;
}

/// How many agents createAgent made that are not yet ended - each with its
/// realms, Browsers' and tests' alike. Diagnostics only (the adapter's
/// `live_agents` counter): the Crane test runner reads it after every test,
/// and an agent a test left alive fails that test by name.
pub fn liveAgentCount() usize {
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    return agents.count();
}

/// [memory_limit] The cage budget's nudge (cage_budget.zig; GH #422,
/// [ruling oom422-4]): V8's moderate memory-pressure notice to every live
/// agent but `except`, from this thread (v8_wrapper.cpp
/// v8_Isolate_NudgeMemoryPressure: V8 allows another thread). An agent whose
/// end began is skipped: `ending` is set under this lock (forgetAgent) and
/// removeAgent takes it before the isolate is disposed, so every isolate
/// nudged is alive. Never waits - it runs inside a collection's callbacks -
/// so a busy lock sends nothing: false.
pub fn nudgeAgents(except: ?*ffi.Isolate) bool {
    if (!agents_lock.tryLock()) return false;
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    var records = agents.iterator();
    while (records.next()) |entry| {
        if (entry.key_ptr.* != except and !entry.value_ptr.*.ending) ffi.v8_Isolate_NudgeMemoryPressure(entry.key_ptr.*);
    }
    return true;
}

/// [memory_limit] Whether `nudgeAgents` would nudge `isolate` now: false for
/// an isolate createAgent did not make or whose end began.
pub fn nudgeable(isolate: *ffi.Isolate) bool {
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    const record = agents.get(isolate) orelse return false;
    return !record.ending;
}

/// The hooks of the agent whose isolate this is; null for an isolate
/// createAgent did not make (a test's own), and for an agent whose end has
/// begun (`AgentRecord.ending`).
/// Whether `createAgent` entered `isolate` for its agent's life
/// (`AgentRecord.entered_for_life`): `destroyAgent` exits it last.
pub fn enteredForLife(isolate: *ffi.Isolate) bool {
    // Asked by destroyAgent, the agent's end: an end begun before it
    // (`forgetAgent`) hides nothing from it (`endingRecordOf`).
    const record = endingRecordOf(isolate) orelse return false;
    return record.entered_for_life;
}

/// The record of the agent whose isolate this is, whether or not its end
/// has begun (`AgentRecord.ending`); null for an isolate createAgent did not
/// make, or whose record `removeAgent` took out. For the agent's END alone
/// (destroyAgent, endAgent), which must find everything the record holds
/// whoever began the end: `recordOf` hides an ending agent from everything
/// else, and when the end itself used it after its own first step had run
/// (agents.forgetAgent), it skipped all the record's cleanup -
/// memory_limit.uninstall among it - and removeAgent freed the record with
/// V8's callbacks still holding it (GH #526).
fn endingRecordOf(isolate: *ffi.Isolate) ?*AgentRecord {
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    return agents.get(isolate);
}

/// The record of the agent whose isolate this is, from the agent registry
/// under its process-wide lock (about 127 ns: dom.mutation_observer_
/// algorithms.walk_before_asking): null for an isolate createAgent did not
/// make, and once its end has begun (`AgentRecord.ending`). Pure Zig - no
/// V8 call - so code an executable without V8 reaches (the src/dom module's
/// tests, through engine.hostStateOf) still links. Code that V8 itself
/// reaches - a callback, a binding - asks `callbackRecordOf`.
pub fn recordOf(isolate: *ffi.Isolate) ?*AgentRecord {
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    const record = agents.get(isolate) orelse return null;
    return if (record.ending) null else record;
}

/// `recordOf` for code only V8 reaches - a V8 callback, a binding, a
/// function that calls V8 already - which links V8 anyway: one load from
/// the isolate on the thread that has it entered (`fastRecordOf`), the
/// registry under its lock anywhere else (lane tpc; the integrator's
/// design (B), 5:17 PM ET: the realm's own answer for html and the DOM is
/// runtime.ContextData.host_state, a field read).
pub fn callbackRecordOf(isolate: *ffi.Isolate) ?*AgentRecord {
    return fastRecordOf(isolate) orelse recordOf(isolate);
}

/// The record with no lock, for the thread that has `isolate` entered: the
/// one createAgent put on the isolate's own storage
/// (isolate_templates.IsolateTemplates.agent_record). A thread with the
/// isolate entered has the isolate to itself - one thread uses an isolate
/// at a time - and the storage's record is set and cleared only with the
/// isolate entered (createAgent, forgetAgent), so no clear or free can run
/// while this reads it. Null on any other thread, before createAgent set it
/// and after forgetAgent cleared it: the caller asks the registry then.
pub fn fastRecordOf(isolate: *ffi.Isolate) ?*AgentRecord {
    if (ffi.v8_Isolate_GetCurrent() != isolate) return null;
    const storage = isolate_templates.getTemplateStorage(isolate) orelse return null;
    const record = storage.agent_record orelse return null;
    return @ptrCast(@alignCast(record));
}

/// The agent's allocator (AgentOptions.allocator: its Browser's or worker's
/// heap general allocator), available through the agent's end. The hot path
/// reads V8 embedder data slot 0 (`isolate_allocator`) directly, in one call
/// with no `GetCurrent` or mutex; while the slot is empty (createAgent has
/// not installed it yet, or installing it failed) the agent's record
/// answers (`agentAllocatorOf`).
///
/// An isolate with neither - one createAgent did not make, or whose agent
/// has ended - has no allocator to answer, and asking is a programming
/// error: it panics, naming the isolate, in every build mode. It answered
/// libc's allocator once, a path out of the hardened heap for anything
/// that reached it (lane alloc2, queue 169): the snapshot generator's
/// isolate did. An isolate the adapter allocates for without an agent - a
/// test's own, the SnapshotCreator's - is given its allocator explicitly
/// first (isolate_allocator.initIsolateAllocator).
pub inline fn allocatorOf(isolate: *ffi.Isolate) std.mem.Allocator {
    if (isolate_allocator.getIsolateAllocator(isolate)) |a| return a;
    return allocatorOfSlow(isolate);
}

fn allocatorOfSlow(isolate: *ffi.Isolate) std.mem.Allocator {
    @branchHint(.cold);
    return agentAllocatorOf(isolate) orelse noAgentAllocator(isolate);
}

/// The allocator `isolate`'s adapter state is made with: the isolate's slot
/// 0, else its agent's record (on the isolate's own storage for the thread
/// that has it entered, else the registry). Null for an isolate createAgent
/// did not make that was given none, and once its agent's record has gone -
/// never libc's.
pub fn agentAllocatorOf(isolate: *ffi.Isolate) ?std.mem.Allocator {
    if (isolate_allocator.getIsolateAllocator(isolate)) |a| return a;
    if (fastRecordOf(isolate)) |r| return r.allocator;
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    const record = agents.get(isolate) orelse return null;
    return record.allocator;
}

fn noAgentAllocator(isolate: *ffi.Isolate) noreturn {
    @branchHint(.cold);
    std.debug.panic("protocol_agents.allocatorOf: isolate {*} has no agent allocator - createAgent did not make it, or its agent has ended. An isolate the adapter allocates for without an agent is given its allocator first (isolate_allocator.initIsolateAllocator); there is no libc fallback", .{isolate});
}

/// The stack of the agent's Window realms whose end is under way
/// (`AgentRecord.ending_window_realms`), until the agent's record goes -
/// through its end too; null for an isolate createAgent did not make. Called
/// on the agent's own thread only.
pub fn endingWindowRealmsOf(isolate: *ffi.Isolate) ?*?*const protocol_realms.EndingRealm {
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    const record = agents.get(isolate) orelse return null;
    return &record.ending_window_realms;
}

/// The count of the agent's open "prepare to run script"s
/// (`AgentRecord.prepared_scripts`), until the agent's record goes - through
/// its end too; null for an isolate createAgent did not make. Called on the
/// agent's own thread only.
pub fn preparedScriptsOf(isolate: *ffi.Isolate) ?*u32 {
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    const record = agents.get(isolate) orelse return null;
    return &record.prepared_scripts;
}

/// The module records of the agent whose isolate this is
/// (protocol_modules.Records), until the agent's record goes - through its
/// end; null for an isolate createAgent did not make. Called on the agent's
/// own thread only.
pub fn modulesOf(isolate: *ffi.Isolate) ?*protocol_modules.Records {
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    const record = agents.get(isolate) orelse return null;
    return &record.modules;
}

/// The worker realms of the agent whose isolate this is
/// (worker_realm.Records), until the agent's record goes; null for an isolate
/// createAgent did not make. Called on the agent's own thread only.
pub fn workerRealmsOf(isolate: *ffi.Isolate) ?*worker_realm.Records {
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    const record = agents.get(isolate) orelse return null;
    return &record.worker_realms;
}

/// The live wrapper caches of the agent whose isolate this is
/// (wrapper_cache.Caches), until the agent's record goes - through its end,
/// while its realms' caches end; null for an isolate createAgent did not
/// make. Called on the agent's own thread only.
pub fn cachesOf(isolate: *ffi.Isolate) ?*@import("wrapper_cache.zig").Caches {
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    const record = agents.get(isolate) orelse return null;
    return &record.caches;
}

/// The realms of the agent whose isolate this is (context_manager.Realms),
/// until the agent's record goes - through the agent's end, while its realms
/// end; null for an isolate createAgent did not make. They allocate with the
/// agent's allocator unless a test chose another (context_manager.
/// useAllocator). Called on the agent's own thread only.
pub fn realmsOf(isolate: *ffi.Isolate) ?*context_manager.Realms {
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    const record = agents.get(isolate) orelse return null;
    return &record.realms;
}

/// The isolated worlds of the agent whose isolate this is
/// (`AgentRecord.worlds`), until its record goes - through its end too, as
/// `realmsOf`; null for an isolate createAgent did not make. Called on the
/// agent's own thread only.
pub fn worldsOf(isolate: *ffi.Isolate) ?*@import("protocol_worlds.zig").AgentWorlds {
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    const record = agents.get(isolate) orelse return null;
    return &record.worlds;
}

/// HostHooks.agentClusterOf for `realm` of the agent whose isolate this is:
/// the realm's agent cluster key, or 0 - no cluster known, nothing checked -
/// for an agent without the hook, or an isolate createAgent did not make.
pub fn agentClusterOf(isolate: *ffi.Isolate, realm: Context) u64 {
    const record = callbackRecordOf(isolate) orelse return 0;
    const call = record.hooks.agentClusterOf orelse return 0;
    return call(record.host, realm);
}

/// HostHooks.recordTimingInfoForUserCallback of the agent whose isolate this
/// is (Long Animation Frames 4.1): `function` is the callback about to run,
/// BORROWED for the call, in its associated realm `relevant` (null - a realm
/// the context manager does not host - is no settings object: nothing to
/// record). One load and a branch for an agent without the hook.
pub fn recordTimingInfoForUserCallback(isolate: *ffi.Isolate, relevant: ?Context, identifier: []const u8, function: *ffi.Value) void {
    const realm = relevant orelse return;
    const record = callbackRecordOf(isolate) orelse return;
    const hook = record.hooks.recordTimingInfoForUserCallback orelse return;
    hook(record.host, realm, identifier, runtime.JSValue.fromHandle(function));
}

/// HostHooks.recordTimingInfoForPromiseResolver of the agent whose isolate
/// this is (Long Animation Frames 4.1), for a promise made in `context`: its
/// relevant realm is the one the context manager hosts for it, looked up
/// only for an agent with the hook (none hosted: no settings object, nothing
/// recorded).
pub fn recordTimingInfoForPromiseResolver(isolate: *ffi.Isolate, context: *ffi.Context, kind: engine.PromiseResolverKind) void {
    const record = callbackRecordOf(isolate) orelse return;
    const hook = record.hooks.recordTimingInfoForPromiseResolver orelse return;
    const realm = context_manager.get(context) orelse return;
    hook(record.host, realm, kind);
}

/// HTML's cross-origin isolated capability; absent hooks deny shared memory.
pub fn crossOriginIsolatedCapability(isolate: *ffi.Isolate, realm: Context) bool {
    const record = callbackRecordOf(isolate) orelse return false;
    const call = record.hooks.crossOriginIsolatedCapability orelse return false;
    return call(record.host, realm);
}

/// HostHooks.htmlConstructor [html_constructor] of the agent whose isolate
/// this is, with the host it is handed - what an [HTMLConstructor]
/// interface's construction runs (interface.zig). Null for an agent without
/// the hook, or an isolate createAgent did not make.
pub const HTMLConstructorHook = struct {
    hooks: engine.HTMLConstructorHooks,
    host: ?*anyopaque,
};

pub fn htmlConstructorHookOf(isolate: *ffi.Isolate) ?HTMLConstructorHook {
    const record = callbackRecordOf(isolate) orelse return null;
    const hooks = record.hooks.htmlConstructor orelse return null;
    return .{ .hooks = hooks, .host = record.host };
}

/// engine.agentHost: the host pointer `agent` was made with; null once
/// endAgent has forgotten it, or for an isolate createAgent did not make.
pub fn agentHost(agent: *Agent) ?*anyopaque {
    const record = recordOf(@ptrCast(@alignCast(agent))) orelse return null;
    return record.host;
}

/// engine.hostStateOf: the host state `agent` was made with; null when none
/// was given, once endAgent has forgotten it, or for an isolate createAgent
/// did not make.
pub fn hostStateOf(agent: *Agent) ?*engine.HostState {
    const record = recordOf(@ptrCast(@alignCast(agent))) orelse return null;
    return record.host_state;
}

/// The deferred teardown queue of the agent whose isolate this is: the one
/// the host gave it (AgentOptions.deferred_teardown), else the agent's own
/// (AgentRecord.own_deferred_teardown); null for an isolate createAgent did
/// not make, once its record went (removeAgent), and - a host's queue - once
/// its agent's end began.
pub fn deferredTeardownOf(isolate: *ffi.Isolate) ?*runtime.gc.DeferredTeardown {
    std.Io.Threaded.mutexLockUncancelable(&agents_lock);
    defer std.Io.Threaded.mutexUnlock(&agents_lock);
    const record = agents.get(isolate) orelse return null;
    // A host's queue is not answered once the agent's end began: the host
    // drained it, and freed what was left of its DOM (a Browser's sweeps,
    // Browser.deinit), before ending the agent. The agent's OWN queue (a test
    // agent, which nothing sweeps) is answered through its end, until its
    // record goes: the realms that end inside it (isolate_lifecycle.
    // cleanupAll) release what their caches held - an event's target - and a
    // tree that leaves garbage is queued and drained there (context_manager.
    // endRealms), the queue closed only after.
    if (record.ending and record.own_deferred_teardown == null) return null;
    return record.deferred_teardown;
}

/// Run every teardown queued for `agent` now, its isolate entered: a full
/// collection (requestGarbageCollection) or the host short of memory asked
/// for everything the collector found to be freed.
pub fn drainDeferredTeardown(agent: *Agent) void {
    const queue = deferredTeardownOf(@ptrCast(@alignCast(agent))) orelse return;
    if (queue.isEmpty()) return;
    // Not inside a walk holding the agent's teardowns: what it queued is
    // torn down at the next turn instead (engine.deferTeardowns).
    if (teardownsHeld(@ptrCast(@alignCast(agent)))) return;
    const entered = EnteredIsolate.of(agent);
    defer entered.leave();
    queue.drainAll();
}

// The test build's hooks for tests outside the adapter, which may not name
// V8 (lint-engine): the runner V8 took for an agent's engine, a task posted
// to it from any thread - as the engine posts one from another thread - and
// the agent's next queued engine deadline
// (tests/browser/oom422_window_agent_wake_test.zig, GH #469). C symbols, so
// a test of the Browser - which reaches no adapter module - can call them.
// Exported from createAgentWithYoungGeneration's test branch (`exported`),
// not from a container-level comptime block: a function's comptime export
// is made only where the function is analyzed, so only a test executable
// that makes agents - and so links the engine - has them. At container
// level they were made in every test executable that compiles this file,
// and those that link no engine (the adapter's inline tests, src-v8;
// src-html_core) failed to link on the V8 symbols they call. TestHooks is a
// plain decl named only in that test branch, so a build that is not a test
// never analyzes it and interns no type for it (docs/lessons/testing-a-
// test-only-type-in-a-release-build-renumbers-zigs-generic-names.md).
const TestHooks = struct {
    fn exported() void {
        comptime {
            @export(&engineTaskRunner, .{ .name = "crane_test_engine_task_runner" });
            @export(&releaseEngineTaskRunner, .{ .name = "crane_test_release_engine_task_runner" });
            @export(&postEngineTask, .{ .name = "crane_test_post_engine_task" });
            @export(&nextEngineTaskDelay, .{ .name = "crane_test_next_engine_task_delay" });
        }
    }

    fn dropNothing(_: ?*anyopaque) callconv(.c) void {}

    /// The runner V8 asked for at `agent`'s start, retained for the caller
    /// (null: none). On the agent's thread: the lookup is foreground-only
    /// (v8_wrapper.cpp CranePlatform::GetForegroundTaskRunner).
    fn engineTaskRunner(agent: *anyopaque) callconv(.c) ?*anyopaque {
        return @ptrCast(ffi.v8_test_ForegroundTaskRunner(@ptrCast(@alignCast(agent))));
    }

    fn releaseEngineTaskRunner(runner: *anyopaque) callconv(.c) void {
        ffi.v8_test_TaskRunner_Release(@ptrCast(@alignCast(runner)));
    }

    /// Post `run(data)` to `runner` from any thread.
    fn postEngineTask(runner: *anyopaque, run: *const fn (?*anyopaque) callconv(.c) void, data: ?*anyopaque) callconv(.c) void {
        ffi.v8_test_TaskRunner_Post(@ptrCast(@alignCast(runner)), run, dropNothing, data, 0);
    }

    /// `agent`'s next queued engine deadline in nanoseconds, in `out`;
    /// false when none is queued. On the agent's thread.
    fn nextEngineTaskDelay(agent: *anyopaque, out: *u64) callconv(.c) bool {
        return ffi.v8_Isolate_NextForegroundTaskDelay(@ptrCast(@alignCast(agent)), out);
    }
};

/// The engine queued a task for the agent - from any thread, under its
/// queue's lock (v8_wrapper.cpp ForegroundTaskRunner::post): the host's loop
/// recomputes its wait bound (engine.nextEngineTaskDelay). A bare notify,
/// as the network thread's news of a fetch: the task is the engine's, run
/// by engine.runEngineTasks, so the wake carries none. It allocates
/// nothing and leaves nothing in the sink for the loop to take and run - a
/// post here was a no-op task per engine task, and under an allocation
/// failure the window loop's "out of memory taking posted tasks"
/// ([ruling oom422-9]). A loop sees it through the wake word it read
/// before its turn looked at anything (TaskSink.waitForWorkSince: the
/// window's loop, runOnceBlocking; the worker's, WorkerEventLoop.turn).
fn wakeEngineLoop(data: ?*anyopaque) callconv(.c) void {
    const sink: *runtime.TaskSink = @ptrCast(@alignCast(data.?));
    sink.notify();
}
fn releaseEngineSink(data: ?*anyopaque) callconv(.c) void {
    const sink: *runtime.TaskSink = @ptrCast(@alignCast(data.?));
    sink.release();
}

/// A restore from `blob` was refused or failed, and the agent is made without
/// the snapshot: said at warn, with why. V8 keeps ONE read-only heap per
/// process, made by the first live isolate from ITS snapshot (v8_wrapper.cpp
/// g_read_only_heap; V8 13.1 ReadOnlyHeap::SetUp): while isolates made from
/// another snapshot live, Crane's blob cannot be restored - it crashed V8
/// (docs/testing/test-variant-findings-2026-11-02.tsv M1). Normal use never
/// gets here: a Browser's window agent is its process's first isolate, and
/// its workers come after it.
fn warnSnapshotRefused(blob: []const u8) void {
    switch (ffi.readOnlyHeapOrigin(blob)) {
        .builtin => log.warn("an agent asked for the engine's snapshot ({d} bytes at {*}) is made without it: the process's first live isolate was made from V8's built-in snapshot, and V8 keeps one read-only heap per process (a Browser with snapshot_path \"\", or a bare isolate, made before any snapshot agent)", .{ blob.len, blob.ptr }),
        .other_blob => log.warn("an agent asked for the engine's snapshot ({d} bytes at {*}) is made without it: the process's first live isolate was made from another snapshot blob, and V8 keeps one read-only heap per process", .{ blob.len, blob.ptr }),
        .none, .same, _ => log.warn("V8 could not make an isolate from the engine's snapshot ({d} bytes at {*}); making one without it", .{ blob.len, blob.ptr }),
    }
}

/// Whether `agent` was restored from the engine's snapshot
/// (engine.agentRestoredFromSnapshot): only then can its Window realms be
/// restored from it.
pub fn restoredFromSnapshot(agent: *Agent) bool {
    const record = recordOf(@ptrCast(@alignCast(agent))) orelse return false;
    return record.from_snapshot;
}

/// HTML "obtain an agent" (a similar-origin window agent or a worker's): a
/// new isolate - restored from the engine's snapshot when asked for and one
/// was given - with [[CanBlock]] as the options say and the host's hooks
/// installed. The agent is its thread's: its isolate is entered here and
/// stays entered until `destroyAgent` (`AgentRecord.entered_for_life`), so
/// every operation on the agent's thread finds its engine current, whatever
/// realm is or is not entered - a renderer's main thread keeps its isolate
/// entered for the thread's life, and each worker thread its own. A realm's
/// own entries nest inside. (An agent made while another isolate is current
/// on the thread - a test's second agent - is not its thread's, and is
/// entered only per call, as before.)
pub fn createAgent(options: engine.AgentOptions) Error!*Agent {
    // Every agent of a build has the build's young generation
    // (-Dv8-young-generation-mb, young_generation.zig): the window agent's
    // isolate and every worker's are made here.
    return createAgentWithYoungGeneration(options, young_generation.limit);
}

/// `createAgent`, with the young generation's limit given - bytes of the
/// whole young generation, null for V8's own sizing - instead of read from
/// the build. The product has one limit, the build's, and calls
/// `createAgent`; this is the seam tests/v8/young_generation_limit_test.zig
/// pins other values through, since a test binary is one build.
pub fn createAgentWithYoungGeneration(options: engine.AgentOptions, young_generation_limit: ?usize) Error!*Agent {
    if (comptime @import("builtin").is_test) TestHooks.exported();
    // [seeded_random] and [host_clock]: in the isolate's record before it
    // initializes - V8 may make its random number generator then. None of
    // either: an isolate exactly as before (v8_wrapper.cpp IsolateData).
    // The young generation's limit: the isolate's ResourceConstraints, read
    // once when its heap is configured (young_generation.zig); null leaves
    // V8's own ceiling.
    // [memory_limit] The agent's share of the process's one
    // pointer-compression cage (cage_budget.zig; GH #422): its start
    // ceiling, or no agent. install takes the grant over; until then a
    // failure gives it back.
    const grant = memory_limit.grantAtStart(options.memory_limit) orelse return error.OutOfMemory;
    errdefer memory_limit.giveBack(grant);
    const isolate_options: ffi.IsolateOptions = .{
        .seeded = options.random_seed != null,
        .random_seed = options.random_seed orelse 0,
        .clock_context = if (options.clock) |agent_clock| agent_clock.context else null,
        .clock_wall_now = if (options.clock) |agent_clock| agent_clock.wall_now else null,
        .max_young_generation_bytes = young_generation.maxYoungGenerationBytes(young_generation_limit),
        // The agent's start ceiling, under its memory limit (GH #418): its
        // old generation's ceiling until the budget grants it more.
        .max_old_generation_bytes = grant.old,
    };
    const isolate: *ffi.Isolate = blk: {
        if (options.from_snapshot) {
            if (engine_snapshot) |blob| {
                if (ffi.v8_Isolate_NewFromSnapshotWithOptions(blob.ptr, @intCast(blob.len), external_references.getRuntimeExternalReferencesPtr(), &isolate_options)) |i| break :blk i;
                warnSnapshotRefused(blob);
            }
        }
        // The engine is started by initializeEngine; a host that has not
        // called it gets the platform here, as worker_realm's agents do.
        break :blk ffi.v8_Isolate_NewWithOptions(&isolate_options) orelse return support.protocolError(error.OperationFailed);
    };
    errdefer ffi.v8_Isolate_Dispose(isolate);
    // The thread's agent: entered for its life (above). Exited before the
    // isolate is disposed, on a failure too.
    const entered_for_life = ffi.v8_Isolate_GetCurrent() == null;
    if (entered_for_life) ffi.v8_Isolate_Enter(isolate);
    errdefer if (entered_for_life) ffi.v8_Isolate_Exit(isolate);
    if (options.engine_task_sink) |sink| {
        const retained = sink.retain();
        if (!ffi.v8_Isolate_AttachForegroundTaskSink(isolate, retained, wakeEngineLoop, releaseEngineSink)) {
            retained.release();
            return error.OperationFailed;
        }
    }

    // [[CanBlock]]: false for a similar-origin window agent, whose one thread
    // Atomics.wait() would freeze - it throws a TypeError instead.
    ffi.v8_Isolate_SetAllowAtomicsWait(isolate, options.can_block);
    // [cross_origin_objects]: what V8 hands no cross-origin interceptor - a
    // [[Delete]], [[DefineOwnProperty]] or security-checked call on another
    // realm's WindowProxy or Location - throws a SecurityError.
    @import("cross_origin.zig").installOnIsolate(isolate);

    // The queue the agent's garbage trees go to: the host's, else the
    // agent's own (AgentRecord.own_deferred_teardown).
    const own_queue: ?*runtime.gc.DeferredTeardown = if (options.deferred_teardown != null) null else blk: {
        const queue = options.allocator.create(runtime.gc.DeferredTeardown) catch return error.OutOfMemory;
        queue.* = runtime.gc.DeferredTeardown.init(options.allocator);
        break :blk queue;
    };
    errdefer if (own_queue) |queue| options.allocator.destroy(queue);
    const deferred_teardown = options.deferred_teardown orelse own_queue;
    const record = options.allocator.create(AgentRecord) catch return error.OutOfMemory;
    errdefer options.allocator.destroy(record);
    record.* = .{
        .isolate = isolate,
        .entered_for_life = entered_for_life,
        .hooks = options.hooks,
        .host = options.host,
        .host_state = options.host_state,
        .allocator = options.allocator,
        .from_snapshot = ffi.v8_Isolate_IsFromSnapshot(isolate),
        .deferred_teardown = deferred_teardown,
        .own_deferred_teardown = own_queue,
        .worlds = .{ .allocator = options.allocator },
        .teardown_holds = .{ .allocator = options.allocator },
        .realms = .{ .allocator = options.allocator },
        .webassembly_compilations = .{ .allocator = options.allocator },
    };
    record.default_queue.record = record;
    {
        std.Io.Threaded.mutexLockUncancelable(&agents_lock);
        defer std.Io.Threaded.mutexUnlock(&agents_lock);
        // direct-allocator: process-wide isolate -> *AgentRecord registry shared across all Browsers
        agents.put(std.heap.c_allocator, isolate, record) catch return error.OutOfMemory;
    }
    // The queue the "DOM algorithm active" depth is counted on, one load
    // from the isolate (dom_algorithm.zig; refcount design 9, risk 4).
    @import("dom_algorithm.zig").install(isolate, deferred_teardown);
    // [external_memory]: the host's native memory the agent's objects keep
    // alive, reported to V8 at the same safe points (external_memory.zig).
    @import("external_memory.zig").install(isolate, options.external_memory, deferred_teardown);
    // The finalizers of the agent's collected wrappers: V8's first pass
    // owes them to the queue, whose next binding exit into script runs them
    // (finalizer_safe_point.zig) - the safe point inside a task.
    @import("finalizer_safe_point.zig").install(isolate, deferred_teardown);

    // WebIDL (whatwg/webidl#1421): a DOMException has [[ErrorData]], so
    // Error.isError answers true for one - V8 asks the embedder for an API
    // wrapper (Chrome 157 and Firefox 160 pass
    // webidl/ecmascript-binding/es-exceptions/DOMException-is-error.any.js).
    ffi.v8_Isolate_SetNativeErrorInstancePredicate(isolate, &@import("conversions.zig").isDOMExceptionInstance);

    // The hooks the host supplied, and only those: a hook left null is the
    // host's choice to have no such behaviour.
    if (options.hooks.promiseRejectionTracker != null) {
        // The dispatcher is the process's (initializeEngine).
        ffi.v8_Isolate_SetProtocolPromiseRejectCallback(isolate);
    }
    // Every agent's, hook or none: a checkpoint that termination ended
    // marks the host microtasks it discarded (`onMicrotasksCompleted`).
    ffi.v8_Isolate_AddMicrotasksCompletedCallback(isolate, onMicrotasksCompleted, &record.default_queue);
    // [code_generation_checks]: HostEnsureCanCompileStrings (with
    // HostGetCodeForEval) and HostEnsureCanCompileWasmBytes. The strings
    // check reaches the host only from realms made with code generation
    // from strings disallowed (`restrictCodeGenerationFromStrings`).
    // The dispatchers they reach are the process's, set by initializeEngine.
    const strings = options.hooks.ensureCanCompileStrings != null;
    const wasm = options.hooks.ensureCanCompileWasmBytes != null;
    if (strings or wasm) ffi.v8_Isolate_SetProtocolCodeGenerationHooks(isolate, strings, wasm);
    // [module_scripts]: import() and import.meta.
    const load = options.hooks.loadImportedModule != null;
    const meta = options.hooks.importMetaUrl != null;
    const resolve = options.hooks.importMetaResolve != null;
    // [webassembly_streaming]: WebAssembly.compileStreaming and
    // instantiateStreaming, in every realm made from here on - V8 installs
    // them per context only on an isolate with the callback.
    if (options.hooks.compilePotentialWebAssemblyResponse != null) ffi.v8_Isolate_SetProtocolWasmStreaming(isolate);
    // The dispatchers are the process's (initializeEngine); import.meta.resolve
    // is made beside import.meta.url, so only with it.
    if (load or meta) ffi.v8_Isolate_SetProtocolModuleHooks(isolate, load, meta, meta and resolve);

    // What every agent's isolate has before a realm is made in it: the
    // isolate's allocator (the templates it caches), and ShadowRealm support
    // (HostCreateShadowRealmContextCallback, and the agent's own record of
    // its ShadowRealms). destroyAgent undoes them (the teardown steps are
    // isolate_lifecycle's constant table).
    {
        const entered = EnteredIsolate.of(@ptrCast(isolate));
        defer entered.leave();
        // The record on the isolate's own storage, for the thread that has
        // it entered (`fastRecordOf`): set with the isolate entered here.
        // Until now every lookup asked the registry, which has it.
        if (isolate_templates.storageFor(isolate)) |storage| {
            invariant.assert(ffi.v8_Isolate_GetCurrent() == isolate, @src());
            storage.agent_record = record;
        }
        // [memory_limit] An agent whose script reaches its memory limit is
        // killed, not the process (memory_limit.zig; GH #418): the record is
        // the callback's data, and endAgent takes the callback off before
        // the record goes. V8 calls it only near the limit: nothing runs
        // until then.
        memory_limit.install(isolate, &record.memory_limit, record, memoryLimitAgentOf, grant);
        isolate_allocator.initIsolateAllocator(isolate, options.allocator, false) catch |err| {
            // One restored from a snapshot may have it already.
            if (err != error.AllocatorAlreadyInitialized) log.warn("the isolate's allocator was not made: {}", .{err});
        };
        record.shadow_realms = shadow_realm.initializeShadowRealmSupport(isolate, options.allocator) catch |err| blk: {
            log.warn("ShadowRealm support was not installed: {}", .{err});
            break :blk null;
        };
        // An isolate restored from the snapshot takes the snapshot's
        // templates back into its registry, once - the templates its
        // restored contexts were made from, and its only copy of them; every
        // other template is made the first time a realm needs it (Blink:
        // V8ContextSnapshotImpl::InstallInterfaceTemplates; lane tmpl1).
        if (record.from_snapshot and !@import("interface_bindings.zig").takeSnapshotTemplates(isolate))
            log.warn("the snapshot holds no templates for this build to take back: its Window realms make their own", .{});
    }
    return @ptrCast(isolate);
}

/// The end of an agent, before its isolate is disposed: its hooks are
/// forgotten (no callback reaches the host from here on), what the adapter
/// keeps for the agent is released - its realms (context_manager), templates
/// and allocator among it, isolate_lifecycle's steps - and its garbage
/// collected twice with a checkpoint between. The isolate is left not
/// entered, as disposal requires.
///
/// Every agent's end is the same, and frees what is the agent's and nothing
/// else. The adapter kept its context manager per THREAD, and the thread's
/// host agent - the one made with no isolate entered, as a Browser's page
/// agent is - took it down at its end, with every realm the thread's other
/// agents had made (tests/v8/agent_realms_isolation_test.zig). The realms are
/// the agent's own now (`AgentRecord.realms`), as Blink keeps an isolate's
/// state on its V8PerIsolateData and WebKit on its VM's client data.
///
/// The agent's C++ heap (cppgc: every agent has one, made with its isolate -
/// v8_wrapper.cpp IsolateData::cpp_heap) ends last, with the isolate: V8
/// detaches and terminates it inside Isolate::Dispose, and the isolate's
/// record frees it after (worker_realm.destroyAgent). Nothing is allocated on
/// it yet, so nothing of the agent's state below depends on it (the wrapper
/// redesign, tmp/redesign/wrapper-redesign-design.md 4.9).
pub fn endAgent(agent: *Agent) void {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
    // The record whether or not the end began before this (`forgetAgent`,
    // which this repeats as a no-op): what it holds ends here either way
    // (`endingRecordOf`; GH #526).
    const record = endingRecordOf(isolate);
    // Its streaming parses first, while the isolate is whole: each ends and
    // is waited for - a bounded wait, a collection between its slices, as a
    // parse may wait for this thread to collect - and none of V8's side
    // outlives the isolate (protocol_script_stream.zig; [ruling orb1-18]).
    if (record) |r| if (r.script_streams.count != 0) {
        const entered_for_streams = EnteredIsolate.of(agent);
        defer entered_for_streams.leave();
        _ = r.script_streams.endAll(isolate);
    };
    ffi.v8_Isolate_CloseForegroundTasks(isolate);
    const allocator = if (record) |r| r.allocator else allocatorOf(isolate);
    const shadow_realms = if (record) |r| r.shadow_realms else null;
    const pattern_matcher = if (record) |r| r.pattern_matcher else null;
    const window_properties = if (record) |r| r.window_properties_template else null;
    const deferred_teardown = if (record) |r| r.deferred_teardown else null;
    const own_deferred_teardown = if (record) |r| r.own_deferred_teardown else null;
    const observable_arrays = if (record) |r| r.observable_arrays else null;
    const repl = if (record) |r| r.repl else null;
    const inspector = if (record) |r| r.inspector else null;
    // The compilations the host never ended: V8's side of each holds a
    // WasmStreaming, which must not outlive the isolate, and its record is
    // the agent's. Ended before the record goes with forgetAgent.
    if (record) |r| r.webassembly_compilations.endAll();
    // [repl_mode] The console session ends in two steps, in this order:
    // 1. Now, while the host is still reached: every evaluation still
    //    waiting is dropped (its host's `dropped` frees its data), and the
    //    inspector forgets every context it still knows, while the contexts
    //    exist - so no inspector weak callback is left for the collections
    //    below to start and the closed task runner never to finish.
    // 2. Last, after the final microtask checkpoints and before the isolate
    //    is disposed (`destroy`, below): the inspector is deleted. Not
    //    sooner: a promise job of the inspector's still queued would run in
    //    those checkpoints and find no inspector (13.1 injected-script.cc,
    //    thenCallback reads v8::debug::GetInspector). Answers that arrive in
    //    between find no evaluation and are released.
    if (repl) |session| session.end();
    // And the agent's inspector, the same step: its host sessions
    // disconnected, every context it knows forgotten while it exists.
    if (inspector) |i| i.end();
    // Its traced holds (engine.TracedHold: listeners' callbacks, handlers'
    // functions, observers' callbacks) end LAST, with the isolate itself:
    // v8_Isolate_Dispose resets every hold's reference while the isolate
    // lives and cuts the agent's hold slab from it (v8_wrapper.cpp
    // endHoldSlab), so an owner torn down after this - a realm's end below,
    // a node the host still counts - releases a hold that reads empty and
    // makes no V8 call. Nothing here releases holds: their owners do.
    // Its node wrappers end, every one's reference let go (engine.
    // releaseNodeWrappers, idempotent: a host that called it before its last
    // drain left nothing here) - before the agent is forgotten, while the
    // counts still find its queue (the wrapper redesign's P2, design 4.9
    // step 2).
    //
    // Then the queue's last drain, still before the agent is forgotten:
    // Browser.deinit's order (releaseNodeWrappers, the last drain, then
    // destroyAgent), kept here for a host that ended its agent without it
    // (docs/lessons/testing-close-a-test-agent-in-the-browsers-end-order.md).
    // A teardown in that drain can leave more garbage - a shadow tree whose
    // host it freed, a Document whose slice waited for a detached tree of it
    // (dom.refcount: a document goes after every tree that names it) - which
    // the counts queue again and the same drain frees (drainAll takes what a
    // teardown queues meanwhile). Once the agent is forgotten a host's queue
    // is not answered (`deferredTeardownOf`), and what such a teardown
    // queued then was lost: measured (lane docfree1, ruling docfree1-2) - a
    // Document whose last detached tree went in that drain found no queue
    // to go back to and was never freed. The drain after `forgetAgent`
    // below finds the queue empty, as it asserts.
    {
        const entered_for_wrappers = EnteredIsolate.of(agent);
        defer entered_for_wrappers.leave();
        @import("node_wrappers.zig").releaseNodeWrappers(isolate);
        if (deferred_teardown) |queue| queue.drainAll();
    }
    forgetAgent(agent);
    const entered = EnteredIsolate.of(agent);
    defer entered.leave();
    // Its ObservableArray states: their proxies' weak handles disarmed
    // before the collections below.
    if (observable_arrays) |registry| registry.destroy();
    // Its utility context and compiled patterns: handles of this isolate,
    // released before it is disposed.
    ffi.v8_PatternMatcher_Delete(pattern_matcher);
    // Its WindowProperties template: a handle of this isolate too.
    if (window_properties) |template| ffi.v8_FunctionTemplate_Dispose(template);
    // The deferred teardown queue: each realm's end drained its own (they end
    // before their agent), and what the counts queued after - a holder a
    // realm's coordinated teardown released (refcount step 7) - goes now, so
    // it is empty. It closes after the agent's remaining realms end (below).
    if (deferred_teardown) |queue| {
        queue.drainAll();
        invariant.assert(queue.isEmpty(), @src());
        // No binding entry counts on it from here on.
        @import("dom_algorithm.zig").install(entered.isolate, null);
    }
    // Nor does a collection owe it finalizers: what the collections below
    // find dead runs when each returns (finalizer_safe_point.zig).
    @import("finalizer_safe_point.zig").uninstall(entered.isolate, deferred_teardown);
    // [external_memory]: V8's count goes back to where it was before the
    // agent reported, and the host's figure is no longer the agent's -
    // before the storage it lives on goes with the templates (cleanupAll).
    @import("external_memory.zig").uninstall(entered.isolate);
    // This agent's ShadowRealms, whichever kind of agent it is: they were
    // every agent's once, cleared by whichever host agent ended first.
    if (shadow_realms) |data| shadow_realm.deinitializeShadowRealmSupport(data);
    // Its realms - every one still on its record torn down, the retired
    // ones freed - while the record is still found for them (`realmsOf`),
    // then its templates and its allocator. Then the record goes.
    isolate_lifecycle.cleanupAll(isolate, allocator);
    // The realms' ends drained what they left garbage (context_manager.
    // endRealms): the queue is empty, and closed from here on - what the
    // collections below find is torn down as each returns, as before.
    if (deferred_teardown) |queue| {
        queue.drainAll();
        invariant.assert(queue.isEmpty(), @src());
        queue.close();
    }
    // Transfer any queued callback microtasks off `record` before `removeAgent`
    // destroys it - every queue's, the window agents' too: clear `owner` so
    // microtasks running in the final checkpoints below destroy themselves
    // directly instead of touching freed `record`, and drain the small L1-hot
    // `free_microtasks` freelist now. The window agents' queues come off the
    // record too, for the final checkpoints and then their end.
    const window_agent_queues: ?*WindowAgentQueue = if (record) |r| blk: {
        const head = r.window_agent_queues;
        r.window_agent_queues = null;
        break :blk head;
    } else null;
    var pending_microtasks: ?*QueuedMicrotask = if (record) |r| blk: {
        while (r.free_microtasks) |cached| {
            r.free_microtasks = cached.next;
            cached.allocator.destroy(cached);
        }
        r.free_microtasks_count = 0;
        while (r.free_reactions) |cached| {
            r.free_reactions = cached.next_free;
            cached.allocator.destroy(cached);
        }
        r.free_reactions_count = 0;
        while (r.free_promise_handles) |cached| {
            r.free_promise_handles = cached.next_free;
            cached.allocator.destroy(cached);
        }
        r.free_promise_handles_count = 0;
        // One list of every queue's: each window agent's after the
        // default's.
        var head: ?*QueuedMicrotask = r.default_queue.takePending();
        var window_agent = window_agent_queues;
        while (window_agent) |queue| : (window_agent = queue.next) {
            head = QueuedMicrotask.concat(head, queue.state.takePending());
        }
        var cur = head;
        while (cur) |node| : (cur = node.next) node.owner = null;
        break :blk head;
    } else null;
    if (pending_microtasks) |first| first.prev_link = &pending_microtasks;
    // [memory_limit] The near-heap-limit callback off, before its data - the
    // record - goes; a killed agent's limit stays raised for the collections
    // below. And a killed agent's queues are dropped, not run: with the
    // termination in force, V8 deletes them unrun (MicrotaskQueue::
    // RunMicrotasks), so the runaway chain is not restarted here, and the
    // host microtasks among them are freed below with the rest.
    if (record) |r| {
        if (r.memory_limit.isExceeded()) ffi.v8_Isolate_TerminateExecution(isolate);
        memory_limit.uninstall(isolate, &r.memory_limit, memoryLimitAgentOf);
    }
    removeAgent(isolate);
    for (0..2) |_| {
        ffi.v8_Isolate_RequestGarbageCollection(isolate);
        ffi.v8_Isolate_PerformMicrotaskCheckpoint(isolate);
        // Each window agent's queue, unless a termination is in force (V8
        // would delete it unrun - and does nothing else here).
        var window_agent = window_agent_queues;
        while (window_agent) |queue| : (window_agent = queue.next) {
            if (ffi.v8_Isolate_IsExecutionTerminating(isolate)) break;
            ffi.v8_MicrotaskQueue_PerformCheckpoint(isolate, queue.v8Queue());
        }
    }
    while (pending_microtasks) |queued| {
        queued.unlink();
        queued.allocator.destroy(queued);
    }
    // The window agents' queues go, before the isolate's C++ heap does (a
    // Persistent outliving its heap is not allowed).
    var window_agent = window_agent_queues;
    while (window_agent) |queue| {
        window_agent = queue.next;
        queue.destroy();
    }
    // [repl_mode] Step 2 of the console session's end (above): the
    // inspector goes, with the isolate still entered and not yet disposed.
    if (repl) |session| session.destroy();
    // Then the agent's inspector itself: every V8 session of it went first.
    if (inspector) |i| i.destroy();
    // The agent's own queue (a host gave none): drained and closed above,
    // freed now - after the last collections, before the isolate is
    // disposed and its C++ heap freed (worker_realm.destroyAgent). What
    // those collections queued, if anything, goes first.
    if (own_deferred_teardown) |queue| {
        queue.drainAll();
        queue.deinit();
        allocator.destroy(queue);
    }
}

// ============================================================================
// Microtask checkpoints and memory
// ============================================================================

/// `agent` - its isolate - entered for the scope of a call, if it was not the
/// current one: V8 runs microtasks and collections only in the entered
/// isolate.
const isolate_templates = @import("isolate_templates.zig");
const memory_limit = @import("memory_limit.zig");

const EnteredIsolate = struct {
    isolate: *ffi.Isolate,
    entered: bool,

    fn of(agent: *Agent) EnteredIsolate {
        const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
        const entered = ffi.v8_Isolate_GetCurrent() != isolate;
        if (entered) ffi.v8_Isolate_Enter(isolate);
        return .{ .isolate = isolate, .entered = entered };
    }

    fn leave(self: EnteredIsolate) void {
        if (self.entered) ffi.v8_Isolate_Exit(self.isolate);
    }
};

/// A full collection of `agent`'s heap now (engine.requestGarbageCollection's
/// collection), with the agent's isolate entered for it as every other agent
/// operation here enters it: V8 15.7 checks that a collection runs on the
/// thread's current isolate (MainAllocator::identity, "Check failed: isolate_
/// == isolate" in Heap::FreeLinearAllocationAreas), which a worker agent made
/// on a thread whose current isolate is another, or none, is not - 13.1 did
/// not check.
pub fn collectGarbageNow(agent: *Agent) void {
    const entered = EnteredIsolate.of(agent);
    defer entered.leave();
    ffi.v8_Isolate_RequestGarbageCollection(entered.isolate);
}

/// `collectGarbageNow`'s collection with nothing of what it found dead run:
/// for a collection asked for while a DOM algorithm is on the agent's stack,
/// whose finalizers and trees the agent's queue owes to the outermost
/// binding exit (DeferredTeardown.oweRequestedCollection; GitHub #505).
pub fn collectGarbageOwing(agent: *Agent) void {
    const entered = EnteredIsolate.of(agent);
    defer entered.leave();
    ffi.v8_Isolate_RequestGarbageCollectionOwing(entered.isolate);
}

/// HTML "perform a microtask checkpoint" for the agent's event loop, at its
/// own points (a task's end, the parser's): every microtask queue of the
/// agent - the isolate's default, then each window agent's
/// (`checkpointEveryQueue`) - each microtask in its own context.
pub fn performMicrotaskCheckpoint(agent: *Agent) void {
    const entered = EnteredIsolate.of(agent);
    defer entered.leave();
    checkpointEveryQueue(entered.isolate);
    // A safe point after every task (the host's checkpoint after it): V8 is
    // told how the agent's DOM memory moved - not inside a DOM algorithm,
    // whose own binding exit tells it (external_memory.zig).
    const in_algorithm = if (deferredTeardownOf(entered.isolate)) |queue| queue.inAlgorithm() else false;
    if (!in_algorithm) @import("external_memory.zig").reportIfMovedOn(entered.isolate);
}

const free_microtasks_cap: u8 = 8;
const free_reactions_cap: u8 = 32;
const free_promise_handles_cap: u8 = 32;

/// Acquire a `.objects`-allocated `Reaction` from the agent's L1-hot freelist
/// (or allocate one from the agent's allocator on miss).
pub inline fn acquireReaction(isolate: *ffi.Isolate) error{OutOfMemory}!*@import("protocol_promises.zig").Reaction {
    const Reaction = @import("protocol_promises.zig").Reaction;
    if (fastRecordOf(isolate)) |r| {
        if (r.free_reactions) |cached| {
            r.free_reactions = cached.next_free;
            r.free_reactions_count -= 1;
            cached.next_free = null;
            return cached;
        }
        const made = r.allocator.create(Reaction) catch return error.OutOfMemory;
        made.allocator = r.allocator;
        return made;
    }
    const alloc = allocatorOf(isolate);
    const made = alloc.create(Reaction) catch return error.OutOfMemory;
    made.allocator = alloc;
    return made;
}

/// Return a finished `Reaction` to the agent's L1-hot `.objects` freelist when
/// running on its active isolate thread; otherwise destroy it directly.
pub inline fn releaseReaction(reaction: *@import("protocol_promises.zig").Reaction) void {
    if (fastRecordOf(reaction.isolate)) |r| {
        if (r.free_reactions_count < free_reactions_cap) {
            reaction.data = null;
            reaction.holder = null;
            reaction.next_free = r.free_reactions;
            r.free_reactions = reaction;
            r.free_reactions_count += 1;
            return;
        }
    }
    reaction.allocator.destroy(reaction);
}

/// Acquire a `.objects`-allocated `V8PromiseHandle` from the agent's L1-hot
/// freelist (or allocate one from the agent's allocator on miss).
pub inline fn acquirePromiseHandle(isolate: *ffi.Isolate, fallback: std.mem.Allocator) error{OutOfMemory}!*@import("engine.zig").V8PromiseHandle {
    const V8PromiseHandle = @import("engine.zig").V8PromiseHandle;
    if (fastRecordOf(isolate)) |r| {
        if (r.free_promise_handles) |cached| {
            r.free_promise_handles = cached.next_free;
            r.free_promise_handles_count -= 1;
            cached.next_free = null;
            return cached;
        }
        const made = r.allocator.create(V8PromiseHandle) catch return error.OutOfMemory;
        made.allocator = r.allocator;
        return made;
    }
    const made = fallback.create(V8PromiseHandle) catch return error.OutOfMemory;
    made.allocator = fallback;
    return made;
}

/// Return a disposed `V8PromiseHandle` to the agent's L1-hot `.objects`
/// freelist when running on its active isolate thread; otherwise destroy it.
pub inline fn releasePromiseHandle(handle: *@import("engine.zig").V8PromiseHandle) void {
    if (fastRecordOf(handle.isolate)) |r| {
        if (r.free_promise_handles_count < free_promise_handles_cap) {
            handle.next_free = r.free_promise_handles;
            r.free_promise_handles = handle;
            r.free_promise_handles_count += 1;
            return;
        }
    }
    handle.allocator.destroy(handle);
}

/// A queued microtask's steps and their data, until the microtask runs (or
/// `endAgent` frees discarded records after the final microtask checkpoint).
const QueuedMicrotask = struct {
    allocator: std.mem.Allocator,
    steps: engine.RealmSteps,
    data: ?*anyopaque,
    owner: ?*AgentRecord = null,
    prev_link: ?*?*QueuedMicrotask = null,
    next: ?*QueuedMicrotask = null,

    fn unlink(self: *QueuedMicrotask) void {
        const prev = self.prev_link orelse return;
        prev.* = self.next;
        if (self.next) |n| n.prev_link = prev;
        self.prev_link = null;
        self.next = null;
    }

    /// List `rest` after `list`'s last record; the head of the whole.
    fn concat(list: ?*QueuedMicrotask, rest: ?*QueuedMicrotask) ?*QueuedMicrotask {
        const head = list orelse return rest;
        const tail_rest = rest orelse return head;
        var last = head;
        while (last.next) |next| last = next;
        last.next = tail_rest;
        tail_rest.prev_link = &last.next;
        return head;
    }
};

/// One of an agent's microtask queues - the isolate's default, or a window
/// agent's - and the host microtasks (`QueuedMicrotask`) queued in it, so
/// that a checkpoint a termination ended marks only its own queue's as
/// discarded (`onMicrotasksCompleted`), and an interrupt's abort queues only
/// those again, in it (`requeueDiscardedMicrotasks`). The agent's thread
/// only.
pub const MicrotaskQueueState = struct {
    /// The window agent's V8 queue; null for the isolate's default, which is
    /// reached through the Isolate's own API.
    queue: ?*ffi.MicrotaskQueue = null,
    /// The agent's record; set as the record is made.
    record: ?*AgentRecord = null,
    /// Queued callback microtasks still owned by V8's queue (or discarded
    /// when a checkpoint aborted on script termination), newest first.
    /// Unlinked when `runQueuedMicrotask` runs; any still left after
    /// `endAgent`'s final microtask checkpoints are freed before the isolate
    /// is disposed.
    pending_microtasks: ?*QueuedMicrotask = null,
    /// `pending_microtasks` as it was when a checkpoint of this queue that
    /// execution termination ended deleted V8's ring
    /// (`onMicrotasksCompleted`): this record and every one after it were
    /// discarded with it, and an interrupt's abort queues them again
    /// (`requeueDiscardedMicrotasks`). Null otherwise.
    discarded_microtasks: ?*QueuedMicrotask = null,

    /// Its pending records, off it (endAgent).
    fn takePending(self: *MicrotaskQueueState) ?*QueuedMicrotask {
        const head = self.pending_microtasks;
        self.pending_microtasks = null;
        self.discarded_microtasks = null;
        return head;
    }

    /// `callback(data)` at the queue's next checkpoint.
    fn enqueue(self: *const MicrotaskQueueState, isolate: *ffi.Isolate, queued: *QueuedMicrotask) void {
        if (self.queue) |queue| {
            ffi.v8_MicrotaskQueue_EnqueueMicrotask(isolate, queue, &runQueuedMicrotask, queued);
        } else {
            ffi.v8_Isolate_EnqueueMicrotask(isolate, @ptrCast(&runQueuedMicrotask), queued);
        }
    }

    fn addCompletedCallback(self: *MicrotaskQueueState, isolate: *ffi.Isolate, callback: *const fn (*ffi.Isolate, ?*anyopaque) callconv(.c) void) void {
        if (self.queue) |queue| {
            ffi.v8_MicrotaskQueue_AddMicrotasksCompletedCallback(queue, callback, self);
        } else {
            ffi.v8_Isolate_AddMicrotasksCompletedCallback(isolate, callback, self);
        }
    }

    fn removeCompletedCallback(self: *MicrotaskQueueState, isolate: *ffi.Isolate, callback: *const fn (*ffi.Isolate, ?*anyopaque) callconv(.c) void) void {
        if (self.queue) |queue| {
            ffi.v8_MicrotaskQueue_RemoveMicrotasksCompletedCallback(queue, callback, self);
        } else {
            ffi.v8_Isolate_RemoveMicrotasksCompletedCallback(isolate, callback, self);
        }
    }
};

/// [window_agent_microtask_queues] A similar-origin window agent's microtask
/// queue (lane mtq1, GH #162). HTML gives each window agent an event loop,
/// and each event loop one microtask queue; a Browser runs every window
/// agent's realms in this one agent. Blink makes one v8::MicrotaskQueue per
/// WindowAgent and every context of the agent's windows with it
/// (window_agent.cc; local_window_proxy.cc LocalWindowProxy::CreateContext,
/// Chromium 157.0.8103.51, BSD-3: the design). So a checkpoint a termination
/// ends deletes only its own window agent's queue (V8 15.7
/// MicrotaskQueue::RunMicrotasks deletes the RUNNING queue's ring), and the
/// other window agents' jobs run after.
///
/// Made by the first Window realm with its key
/// (WindowRealmOptions.agent_cluster; `acquireWindowAgentQueue`), counted by
/// every Window realm made with it - a frame or popup made with 0 takes its
/// parent's or creator's - and given back at each one's end
/// (`releaseWindowAgentQueue`). With no realm left it stays listed until a
/// checkpoint of the agent has run it empty (`releaseEndedWindowAgents`),
/// as the one shared queue ran an ended realm's queued jobs before, and is
/// let go then; V8 keeps the queue itself for as long as an attached context
/// holds it (cppgc; v8_wrapper.cpp WindowAgentQueueHolder), so a context
/// that outlives the record never reaches a freed one. The agent's end lets
/// every one go, after its last checkpoints and before the isolate is
/// disposed.
pub const WindowAgentQueue = struct {
    state: MicrotaskQueueState,
    /// The adapter's hold of the V8 queue.
    holder: *ffi.WindowAgentQueueHolder,
    /// WindowRealmOptions.agent_cluster: the window agent's key.
    key: u64,
    /// The Window realms made with it that have not ended.
    realms: u32 = 0,
    allocator: std.mem.Allocator,
    next: ?*WindowAgentQueue = null,

    pub fn v8Queue(self: *const WindowAgentQueue) *ffi.MicrotaskQueue {
        return self.state.queue.?;
    }

    /// The hold goes, and the record with it.
    fn destroy(self: *WindowAgentQueue) void {
        ffi.v8_WindowAgentQueue_Delete(self.holder);
        self.allocator.destroy(self);
    }
};

/// The window agent whose key is `key`, made on its first use: one more
/// Window realm made with it. Null - the realm takes the default queue - for
/// an isolate createAgent did not make, or when the queue could not be made.
/// On the agent's thread, with its isolate entered.
pub fn acquireWindowAgentQueue(isolate: *ffi.Isolate, key: u64) ?*WindowAgentQueue {
    const record = callbackRecordOf(isolate) orelse return null;
    var last: ?*WindowAgentQueue = null;
    var it = record.window_agent_queues;
    while (it) |queue| : (it = queue.next) {
        if (queue.key == key) {
            queue.realms += 1;
            return queue;
        }
        last = queue;
    }
    const holder = ffi.v8_WindowAgentQueue_New(isolate) orelse return null;
    const v8_queue = ffi.v8_WindowAgentQueue_Get(holder) orelse {
        ffi.v8_WindowAgentQueue_Delete(holder);
        return null;
    };
    const made = record.allocator.create(WindowAgentQueue) catch {
        ffi.v8_WindowAgentQueue_Delete(holder);
        return null;
    };
    made.* = .{ .state = .{ .queue = v8_queue, .record = record }, .holder = holder, .key = key, .realms = 1, .allocator = record.allocator };
    // HTML "perform a microtask checkpoint" step 5 and the discard marks, as
    // for the default queue (createAgent).
    made.state.addCompletedCallback(isolate, onMicrotasksCompleted);
    // In the order made: the event loop's checkpoint runs them so.
    if (last) |tail| tail.next = made else record.window_agent_queues = made;
    return made;
}

/// One more Window realm made with `queue` (a frame or popup made with key 0,
/// in its parent's or creator's).
pub fn retainWindowAgentQueue(queue: *WindowAgentQueue) void {
    queue.realms += 1;
}

/// A Window realm made with `queue` ended. With none left, the queue is let
/// go at the agent's next checkpoint that finds it done
/// (`releaseEndedWindowAgents`).
pub fn releaseWindowAgentQueue(queue: *WindowAgentQueue) void {
    queue.realms -|= 1;
}

/// The window agents' queues whose last realm ended and that hold nothing
/// more of the host's, not running: let go. Called by the agent's
/// checkpoint, after it ran them.
fn releaseEndedWindowAgents(isolate: *ffi.Isolate, record: *AgentRecord) void {
    var link: *?*WindowAgentQueue = &record.window_agent_queues;
    while (link.*) |queue| {
        if (queue.realms != 0 or queue.state.pending_microtasks != null or ffi.v8_MicrotaskQueue_IsRunningMicrotasks(queue.v8Queue())) {
            link = &queue.next;
            continue;
        }
        link.* = queue.next;
        queue.state.removeCompletedCallback(isolate, onMicrotasksCompleted);
        queue.destroy();
    }
}

/// The queue whose checkpoint runs now, if one does.
fn runningQueue(isolate: *ffi.Isolate, record: *AgentRecord) ?*MicrotaskQueueState {
    if (ffi.v8_Isolate_IsRunningMicrotasks(isolate)) return &record.default_queue;
    var it = record.window_agent_queues;
    while (it) |queue| : (it = queue.next) {
        if (ffi.v8_MicrotaskQueue_IsRunningMicrotasks(queue.v8Queue())) return &queue.state;
    }
    return null;
}

/// Whether the host may perform a checkpoint now, with window agents' queues:
/// none of the agent's queues runs one, and no adapter suppression scope is
/// open - what V8's own check of the one default queue answered while every
/// realm shared it (SuppressHostMicrotasks in v8_wrapper.cpp). One call into
/// the adapter's C++, which lists the isolate's queues on its record: the
/// gate runs at every checkpoint, twice per task.
fn hostCheckpointAllowed(isolate: *ffi.Isolate) bool {
    return ffi.v8_Isolate_HostCheckpointAllowed(isolate);
}

/// The event loop's "perform a microtask checkpoint": the default queue,
/// then each window agent's in the order they were made - Blink's task end,
/// MainThreadSchedulerImpl::PerformMicrotaskCheckpoint (the isolate's
/// default, then every AgentGroupScheduler's agents). A queue is not run
/// while a termination is in force - V8 would delete it unrun - and waits for
/// the next checkpoint. Then the window agents done with are let go.
fn checkpointEveryQueue(isolate: *ffi.Isolate) void {
    const record = callbackRecordOf(isolate) orelse return ffi.v8_Isolate_PerformMicrotaskCheckpoint(isolate);
    // [memory_limit] A killed agent runs no microtask (memory_limit.zig).
    if (record.memory_limit.isExceeded()) return;
    // No window agent: the default queue alone, as before.
    if (record.window_agent_queues == null) return ffi.v8_Isolate_PerformMicrotaskCheckpoint(isolate);
    if (!hostCheckpointAllowed(isolate)) return;
    // The host's after-checkpoint steps run once, after every queue ran
    // (`AgentRecord.deferring_checkpoint_hook`).
    record.deferring_checkpoint_hook = true;
    record.checkpoint_hook_owed = false;
    defer {
        record.deferring_checkpoint_hook = false;
        if (record.checkpoint_hook_owed) {
            record.checkpoint_hook_owed = false;
            if (record.hooks.afterMicrotaskCheckpoint) |after| after(record.host, @ptrCast(isolate));
        }
    }
    ffi.v8_Isolate_PerformMicrotaskCheckpoint(isolate);
    // A microtask may make a realm, whose new window agent is listed last
    // and so run here too; none is let go during the walk.
    var it = record.window_agent_queues;
    while (it) |queue| : (it = queue.next) {
        if (ffi.v8_Isolate_IsExecutionTerminating(isolate)) return;
        ffi.v8_MicrotaskQueue_PerformCheckpoint(isolate, queue.v8Queue());
    }
    if (!ffi.v8_Isolate_IsExecutionTerminating(isolate)) releaseEndedWindowAgents(isolate, record);
}

/// HTML "clean up after running script" step 3's "perform a microtask
/// checkpoint" for the script or callback that ran in `context`: its realm's
/// event loop's - the queue of its window agent alone, as Blink's
/// V8ScriptRunner performs it with a v8::MicrotasksScope on the context's own
/// queue; another window agent's jobs wait for that agent's own checkpoint,
/// the event loop's at the end of the task. The isolate's default queue for
/// a realm made with none (`context` null too: the caller knows no context).
pub fn cleanUpCheckpoint(isolate: *ffi.Isolate, context: ?*ffi.Context) void {
    const record = callbackRecordOf(isolate) orelse return ffi.v8_Isolate_PerformMicrotaskCheckpoint(isolate);
    // [memory_limit] A killed agent runs no microtask (memory_limit.zig).
    if (record.memory_limit.isExceeded()) return;
    if (record.window_agent_queues == null) return ffi.v8_Isolate_PerformMicrotaskCheckpoint(isolate);
    if (!hostCheckpointAllowed(isolate)) return;
    // A detached context's queue is cleared (Context::DetachGlobal): its
    // window agent's jobs wait for the event loop's checkpoint.
    const queue = if (context) |c| ffi.v8_Context_GetMicrotaskQueue(c) else null;
    if (queue) |q| ffi.v8_MicrotaskQueue_PerformCheckpoint(isolate, q) else ffi.v8_Isolate_PerformMicrotaskCheckpoint(isolate);
}

/// Whether a checkpoint of any of `agent`'s queues runs now: the default
/// queue's, or one the isolate's record lists (v8_wrapper.cpp).
pub fn inMicrotaskCheckpoint(isolate: *ffi.Isolate) bool {
    return ffi.v8_Isolate_AnyMicrotaskQueueRunning(isolate);
}

/// V8 runs a callback microtask as `void (*)(void*)`.
fn runQueuedMicrotask(raw: ?*anyopaque) callconv(.c) void {
    const queued: *QueuedMicrotask = @ptrCast(@alignCast(raw orelse return));
    queued.unlink();
    const steps = queued.steps;
    const data = queued.data;
    if (queued.owner) |r| {
        if (r.free_microtasks_count < free_microtasks_cap) {
            queued.data = null;
            queued.next = r.free_microtasks;
            r.free_microtasks = queued;
            r.free_microtasks_count += 1;
            steps(data);
            return;
        }
    }
    queued.allocator.destroy(queued);
    steps(data);
}

/// Shared callback microtask enqueue on an entered `isolate`: tracks the record
/// on its `AgentRecord` so a discarded microtask (aborted checkpoint or isolate
/// disposal) is freed at `endAgent` instead of leaking.
///
/// The queue is the surrounding agent's (HTML "queue a microtask": "the
/// surrounding agent's event loop's microtask queue"): the current
/// context's - the realm whose script or native step queues it - as V8's own
/// Isolate::EnqueueMicrotask(Function) picks the current context's
/// (api.cc), so a microtask queued between two promise jobs of a realm runs
/// between them; the default queue with no window agent current.
pub fn enqueueMicrotask(isolate: *ffi.Isolate, steps: engine.RealmSteps, data: ?*anyopaque) Error!void {
    const record = callbackRecordOf(isolate);
    const state: ?*MicrotaskQueueState = if (record) |r| queueOfCurrentContext(isolate, r) else null;
    return enqueueMicrotaskIn(isolate, record, state, steps, data);
}

/// `enqueueMicrotask` in the queue of `realm`'s window agent
/// (runtime.ContextData.agent_cluster; a ShadowRealm's is its principal
/// realm's), else the agent's own: engine.queueAgentMicrotask. Found by the
/// realm's key, with no V8 call; a realm whose window agent's queue was let
/// go (its last realm ended) gets the agent's own.
pub fn enqueueAgentMicrotaskOf(isolate: *ffi.Isolate, realm: Context, steps: engine.RealmSteps, data: ?*anyopaque) Error!void {
    const record = callbackRecordOf(isolate);
    const state: ?*MicrotaskQueueState = if (record) |r| queueOfRealm(r, realm) else null;
    return enqueueMicrotaskIn(isolate, record, state, steps, data);
}

/// The queue of `realm`'s window agent, or the default one.
fn queueOfRealm(record: *AgentRecord, realm: Context) *MicrotaskQueueState {
    if (record.window_agent_queues == null) return &record.default_queue;
    const key = if (realm.agent_cluster != 0) realm.agent_cluster else if (realm.principal_realm) |principal| principal.agent_cluster else 0;
    if (key == 0) return &record.default_queue;
    var it = record.window_agent_queues;
    while (it) |queue| : (it = queue.next) {
        if (queue.key == key) return &queue.state;
    }
    return &record.default_queue;
}

fn enqueueMicrotaskIn(isolate: *ffi.Isolate, record: ?*AgentRecord, state: ?*MicrotaskQueueState, steps: engine.RealmSteps, data: ?*anyopaque) Error!void {
    const queued: *QueuedMicrotask = if (record) |r| blk: {
        if (r.free_microtasks) |cached| {
            r.free_microtasks = cached.next;
            r.free_microtasks_count -= 1;
            cached.steps = steps;
            cached.data = data;
            cached.owner = r;
            cached.prev_link = null;
            cached.next = null;
            break :blk cached;
        }
        const made = r.allocator.create(QueuedMicrotask) catch return error.OutOfMemory;
        made.* = .{ .allocator = r.allocator, .steps = steps, .data = data, .owner = r };
        break :blk made;
    } else blk: {
        const alloc = allocatorOf(isolate);
        const made = alloc.create(QueuedMicrotask) catch return error.OutOfMemory;
        made.* = .{ .allocator = alloc, .steps = steps, .data = data, .owner = null };
        break :blk made;
    };
    if (state) |queue| {
        queued.prev_link = &queue.pending_microtasks;
        queued.next = queue.pending_microtasks;
        if (queue.pending_microtasks) |first| first.prev_link = &queued.next;
        queue.pending_microtasks = queued;
        queue.enqueue(isolate, queued);
    } else {
        ffi.v8_Isolate_EnqueueMicrotask(isolate, @ptrCast(&runQueuedMicrotask), queued);
    }
}

/// The queue of the context current on `isolate`: its window agent's, or
/// the default one.
fn queueOfCurrentContext(isolate: *ffi.Isolate, record: *AgentRecord) *MicrotaskQueueState {
    if (record.window_agent_queues == null) return &record.default_queue;
    const current = ffi.v8_Isolate_CurrentContextMicrotaskQueue(isolate) orelse return &record.default_queue;
    var it = record.window_agent_queues;
    while (it) |queue| : (it = queue.next) {
        if (queue.state.queue == current) return &queue.state;
    }
    return &record.default_queue;
}

/// HTML "queue a microtask" on the agent (engine.queueMicrotask): the queue of
/// the context current on its isolate - the realm whose script or native step
/// queues it (`enqueueMicrotask`).
pub fn queueMicrotask(agent: *Agent, steps: engine.RealmSteps, data: ?*anyopaque) Error!void {
    const entered = EnteredIsolate.of(agent);
    defer entered.leave();
    return enqueueMicrotask(entered.isolate, steps, data);
}

/// HTML "queue a microtask" on the surrounding agent's event loop, the agent
/// being `realm`'s (engine.queueAgentMicrotask): [window_agent_microtask_queues]
/// its window agent's queue, whichever context is current - Blink queues a
/// mutation observer's delivery and a custom element backup queue's
/// processing on the relevant object's agent's EventLoop
/// (MutationObserverAgentData, CustomElementReactionStack: each a
/// Supplement<Agent>). The steps are the agent's: no dropped end, and the
/// realm's end does not drop them.
pub fn queueAgentMicrotask(realm: Context, steps: engine.RealmSteps, data: ?*anyopaque) Error!void {
    const agent = realm.agent orelse return error.NotSupported;
    const entered = EnteredIsolate.of(agent);
    defer entered.leave();
    return enqueueAgentMicrotaskOf(entered.isolate, realm, steps, data);
}

/// notifyMemoryPressure: Isolate::MemoryPressureNotification at both levels,
/// the one signal Blink sends V8 for memory pressure (content/renderer/
/// blink_isolates_pressure_listener.cc OnReleaseMemory ->
/// blink::MemoryPressureNotificationToAllIsolates, Chromium 157.0.8103.51;
/// Blink's MemoryPurgeManager reaches the same call with a critical notice
/// for a renderer left in the background). The agent's isolate is entered on
/// this thread, so V8 answers before the call returns (15.7 src/heap/heap.cc
/// Heap::CheckMemoryPressure):
/// - `.moderate` starts an incremental collection that reduces the footprint;
///   V8's marking job finishes it in foreground tasks, the event loop's
///   engine-task step. Nothing is collected here.
/// - `.critical` first ends the isolate's background optimizing compiles -
///   TurboFan's and Maglev's, waiting for the running ones (v8_wrapper.cpp
///   endConcurrentCompiles, GitHub #546): a running job holds the page whose
///   code it compiles, and V8's own notices abort without waiting, so the
///   collection took nothing of a page left while one ran. Blink does not
///   wait, and keeps such a page; SpiderMonkey and JavaScriptCore make their
///   collector wait. Then it drops V8's caches and collects everything now -
///   once, and a second time when the first left much to free
///   (Heap::CollectGarbageOnMemoryPressure) - with the weak callbacks' second
///   pass run inside it (kGCCallbackFlagCollectAllAvailableGarbage), so what
///   the collection found dead is finalized before it returns. Then the
///   reactions those finalizers queued run (a checkpoint), and the trees the
///   collection queued are torn down now - the host wants the memory back -
///   unless a walk holds the agent's teardowns, when they wait for its end or
///   the next turn (engine.deferTeardowns). What the teardown let go of is
///   V8's to collect at its next collection, as what a Blink finalizer lets
///   go of is.
/// Inside a DOM algorithm (a getter a binding's conversion ran, a callback a
/// native algorithm invoked), `.critical` collects and runs nothing it found
/// dead: no finalizer - a frame below may hold the object - no checkpoint -
/// HTML performs one only when the JavaScript execution context stack is
/// empty (8.1.4.4 "clean up after running script", step 3) - and no
/// teardown. The agent's queue owes them to the outermost binding exit, as
/// a requested collection's (DeferredTeardown.oweRequestedCollection;
/// GitHub #505).
/// It was three LowMemoryNotifications with checkpoints between at
/// `.critical` - at least six full collections for every page that ended -
/// and ContextDisposedNotification at `.moderate`, which starts no collection.
pub fn notifyMemoryPressure(agent: *Agent, level: engine.MemoryPressure) void {
    const entered = EnteredIsolate.of(agent);
    defer entered.leave();
    switch (level) {
        .critical => {
            // This collection takes the page a navigation left, too: what
            // that navigation owed is paid (navigation_collection.zig).
            _ = ffi.v8_Isolate_TakeNavigationCollectionOwed(entered.isolate);
            if (deferredTeardownOf(entered.isolate)) |queue| {
                if (queue.oweRequestedCollection()) {
                    ffi.v8_Isolate_MemoryPressureNotificationOwing(entered.isolate, .critical);
                    return;
                }
            }
            ffi.v8_Isolate_MemoryPressureNotification(entered.isolate, .critical);
            checkpointEveryQueue(entered.isolate);
            if (!teardownsHeld(entered.isolate)) {
                if (deferredTeardownOf(entered.isolate)) |queue| queue.drainAll();
            }
        },
        .moderate => ffi.v8_Isolate_MemoryPressureNotification(entered.isolate, .moderate),
    }
}

/// navigation_collection.zig, WHEN: a navigation gave a main frame's
/// navigable a new Window, and the old realm's context of `isolate` was
/// disposed (protocol_realms.zig `detach`). Nothing is collected here, in
/// the realm's end: the agent's next engine-task step looks.
pub fn oweNavigationCollection(isolate: *ffi.Isolate) void {
    ffi.v8_Isolate_OweNavigationCollection(isolate);
}

/// navigation_collection.zig, IF and WHAT: at the agent's engine-task step
/// (worker_realm.zig `runEngineTasks`) - the event loop's own turn, no DOM
/// algorithm on the stack. When a navigation's collection is owed and V8's
/// heap and the DOM the agent reports hold at least the agent's threshold
/// (v8::HeapStatistics used_heap_size + external_memory, + what V8 was last
/// told of the host's figure, external_memory.zig), one critical
/// memory-pressure notice (`notifyMemoryPressure`), as Blink sends
/// at a main frame's context disposal when the page being left used much
/// memory (v8_gc_for_context_dispose.cc:69-87, Chromium 157.0.8103.50).
/// Below the threshold, or with none, what was owed is forgotten: V8 was
/// told of the disposal, and collects by its own limits.
pub fn payNavigationCollection(agent: *Agent) void {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
    // Almost always false: one read of the isolate's own record.
    if (!ffi.v8_Isolate_TakeNavigationCollectionOwed(isolate)) return;
    const record = recordOf(isolate) orelse return;
    const threshold = record.navigation_collection_threshold orelse return;
    var used: usize = 0;
    var external: usize = 0;
    ffi.v8_Isolate_GetHeapUsage(isolate, &used, null, &external);
    // The DOM the agent reports: V8 counts it toward its own limit, and
    // HeapStatistics does not show it (navigation_collection.zig, IF).
    const dom = @import("external_memory.zig").reportedOn(isolate);
    if (used + external + dom < threshold) return;
    record.navigation_collections += 1;
    notifyMemoryPressure(agent, .critical);
}

/// For tests/v8: give `isolate`'s agent another threshold than the build's
/// (bytes; null: never) - a test binary is one build.
pub fn setNavigationCollectionThreshold(isolate: *ffi.Isolate, threshold: ?usize) void {
    const record = recordOf(isolate) orelse return;
    record.navigation_collection_threshold = threshold;
}

/// For tests/v8: the navigation collections `isolate`'s agent was sent; 0
/// for an isolate createAgent did not make.
pub fn navigationCollectionsOf(isolate: *ffi.Isolate) u64 {
    const record = recordOf(isolate) orelse return 0;
    return record.navigation_collections;
}

/// Whether a walk holds the agent's teardowns now (engine.deferTeardowns).
fn teardownsHeld(isolate: *ffi.Isolate) bool {
    const holds = teardownHoldsOf(isolate) orelse return false;
    return holds.count != 0;
}

/// Forget `agent`'s hooks, before its isolate is disposed: from here on
/// `recordOf` does not find it (`AgentRecord.ending`). The record itself stays
/// for the agent's realms, which end after this (endAgent), and goes with
/// `removeAgent`.
pub fn forgetAgent(agent: *Agent) void {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
    const record = blk: {
        std.Io.Threaded.mutexLockUncancelable(&agents_lock);
        defer std.Io.Threaded.mutexUnlock(&agents_lock);
        const record = agents.get(isolate) orelse return;
        if (record.ending) return;
        record.ending = true;
        break :blk record;
    };
    // Off the isolate's storage too (`fastRecordOf`), with the isolate
    // entered - the thread ending the agent is the one using its isolate -
    // and so before the storage (isolate_lifecycle.cleanupAll) and the
    // record (removeAgent) are freed.
    {
        const entered = EnteredIsolate.of(agent);
        defer entered.leave();
        invariant.assert(ffi.v8_Isolate_GetCurrent() == isolate, @src());
        if (isolate_templates.getTemplateStorage(isolate)) |storage| storage.agent_record = null;
    }
    // This isolate's tracker alone: the dispatcher is every agent's.
    if (record.hooks.promiseRejectionTracker != null) ffi.v8_Isolate_ClearProtocolPromiseRejectCallback(isolate);
    ffi.v8_Isolate_RemoveMicrotasksCompletedCallback(isolate, onMicrotasksCompleted, &record.default_queue);
    // And each window agent's queue's: nothing of a checkpoint reaches the
    // host from here on (endAgent's last checkpoints run without them).
    var window_agent = record.window_agent_queues;
    while (window_agent) |queue| : (window_agent = queue.next) {
        ffi.v8_MicrotaskQueue_RemoveMicrotasksCompletedCallback(queue.v8Queue(), onMicrotasksCompleted, &queue.state);
    }
    // Its Window realms' map: every one has ended, so only its storage is
    // left - which a thread-local map kept after its thread had gone.
    if (record.window_realms.count() != 0) log.err("the agent ended with {d} Window realm(s) still alive; the host must destroy them first", .{record.window_realms.count()});
    record.window_realms.deinit(record.allocator);
    // Its teardown holds: every walk ended (a hold is scoped to one), and
    // every entry it deferred was torn down by the last resume or by its
    // realm's end, which ran before.
    if (record.teardown_holds.count != 0) log.err("the agent ended inside {d} teardown hold(s); a walk did not release its engine.holdTeardowns", .{record.teardown_holds.count});
    record.teardown_holds.forgetCaches(&record.caches);
    record.teardown_holds.deinit();
}

/// The end of `isolate`'s agent record, once its realms have ended
/// (context_manager.endAgentRealms): taken out of the agents, and freed.
fn removeAgent(isolate: *ffi.Isolate) void {
    // endAgentRealms freed the lists and left them empty; a realm made in
    // the agent after that - by a teardown step - ends here, not with the
    // record's memory.
    if (realmsOf(isolate)) |realms| if (realms.contexts.count() != 0 or realms.retired.items.len != 0) {
        log.err("a realm was made in the agent while it ended; ending it now", .{});
        context_manager.endAgentRealms(isolate);
    };
    const record = blk: {
        std.Io.Threaded.mutexLockUncancelable(&agents_lock);
        defer std.Io.Threaded.mutexUnlock(&agents_lock);
        const kv = agents.fetchRemove(isolate) orelse return;
        break :blk kv.value;
    };
    invariant.assert(record.ending, @src());
    // V8 holds the record as the data of the memory limit's near-heap-limit
    // callback and collection epilogue until memory_limit.uninstall takes
    // them off: freed with them on, the end's own last collections run the
    // epilogue on freed memory (GH #526: a worker's object written over, the
    // cage budget's count underflowed). Corruption in any build, so checked
    // in every build.
    if (record.memory_limit.installed) std.debug.panic("removeAgent: the agent's record would be freed with its memory-limit callbacks still on its isolate (memory_limit.uninstall did not run)", .{});
    const alloc = record.allocator;
    @import("protocol_worlds.zig").endAgent(isolate, &record.worlds);
    protocol_modules.endAgent(&record.modules, alloc);
    worker_realm.endAgent(&record.worker_realms, alloc);
    @import("wrapper_cache.zig").endAgent(isolate, &record.caches, alloc);
    alloc.destroy(record);
}

// ============================================================================
// The hooks' dispatch
// ============================================================================

/// V8's PromiseRejectEvent values HostPromiseRejectionTracker has an
/// operation for; the other two (a resolve or reject of a promise already
/// resolved) are not the spec's.
const kPromiseRejectWithNoHandler = 0;
const kPromiseHandlerAddedAfterReject = 1;

/// ECMAScript HostPromiseRejectionTracker(promise, operation), for the host
/// of the agent whose isolate this is. HTML's steps 1-4 choose the settings
/// object - the running script's, or the current one: V8 hands the callback
/// neither script nor muted-errors flag, so the realm is the current realm
/// (the promise's own when no context is current), and step 2's return for a
/// muted-errors classic script is not taken.
fn onPromiseReject(isolate: *ffi.Isolate, event: c_int, promise: *ffi.Value, reason: ?*ffi.Value) callconv(.c) void {
    var handed_on = false;
    defer if (!handed_on) {
        ffi.v8_Global_Dispose(promise);
        if (reason) |r| ffi.v8_Global_Dispose(r);
    };

    // HTML HostPromiseRejectionTracker steps 1-2: a running script with
    // muted errors suppresses both reject and handle. Nothing is adopted.
    if (ffi.v8_Isolate_CurrentScriptHasMutedErrors(isolate)) return;

    // A V8 callback, on the isolate's thread: the record with no lock.
    const record = callbackRecordOf(isolate) orelse return;
    const tracker = record.hooks.promiseRejectionTracker orelse return;
    const operation: engine.RejectionOperation = switch (event) {
        kPromiseRejectWithNoHandler => .reject,
        kPromiseHandlerAddedAfterReject => .handle,
        else => return,
    };
    const realm: Context = current_realm.currentRealm() orelse support.associatedRealm(promise) orelse return;
    handed_on = true;
    // The rejection's value goes with "reject" (PromiseRejectionEvent's
    // reason); "handle" has none.
    const handed_reason: ?engine.Owned = switch (operation) {
        .reject => if (reason) |r| support.owned(r) else null,
        .handle => blk: {
            if (reason) |r| ffi.v8_Global_Dispose(r);
            break :blk null;
        },
    };
    tracker(record.host, realm, support.owned(promise), operation, handed_reason);
}

// ---- lane: cspenforce ----

/// A realm of `isolate`'s agent, just made as `context`: when the agent's
/// host checks string compilation (HostHooks.ensureCanCompileStrings), the
/// context disallows code generation from strings, which is when V8 asks
/// the ModifyCodeGenerationFromStringsCallback
/// (Compiler::ValidateDynamicCompilationSource) - so every eval and Function
/// call in it reaches the host. Every realm path calls this: a window realm
/// (fresh, restored from the snapshot, a frame's) and a worker realm. The
/// isolate is entered. A realm of an agent with no such hook keeps V8's
/// default and never asks.
pub fn restrictCodeGenerationFromStrings(isolate: *ffi.Isolate, context: *ffi.Context) void {
    const record = recordOf(isolate) orelse return;
    if (record.hooks.ensureCanCompileStrings == null) return;
    ffi.v8_Context_AllowCodeGenerationFromStrings(context, false);
}

/// The prefixes CreateDynamicFunction gives the source it compiles, one per
/// constructor: V8 wraps ECMAScript's sourceString in parentheses
/// (builtins-function.cc: "(" + token + " anonymous(" ... "\n})").
const dynamic_function_prefixes = [_][]const u8{
    "(function anonymous(",
    "(async function anonymous(",
    "(function* anonymous(",
    "(async function* anonymous(",
};

/// What HostEnsureCanCompileStrings is told of a source V8 hands its
/// callback, which names no compilationType: a source of
/// CreateDynamicFunction's shape is a constructor's, its outer parentheses
/// stripped to ECMAScript's sourceString; anything else is eval's. Stated
/// V8 deviation (docs/engine-protocol.md): an eval of a string of exactly
/// that shape is reported as a constructor's.
pub fn stringCompilationOf(source: []const u8, is_code_like: bool) engine.StringCompilation {
    if (std.mem.endsWith(u8, source, "\n})")) {
        for (dynamic_function_prefixes) |prefix| {
            if (std.mem.startsWith(u8, source, prefix)) return .{
                .compilation_type = .function,
                .code_string = source[1 .. source.len - 1],
                .arguments_are_code_like = is_code_like,
            };
        }
    }
    return .{ .compilation_type = .eval, .code_string = source, .arguments_are_code_like = is_code_like };
}

/// V8's ModifyCodeGenerationFromStringsCallback, through
/// v8_wrapper.cpp's dispatcher: HostEnsureCanCompileStrings for a string;
/// for an object, HostGetCodeForEval first - its code, if it has any, is
/// checked as eval's with every argument code-like, and compiled in the
/// object's place. 0 blocked, 1 allowed as given, 2 allowed with `code.*`
/// (malloc'd; the dispatcher frees it). A context with no realm - a scratch
/// context the adapter made - and an agent the host never hooked are
/// allowed.
fn onCodeGenerationFromStrings(
    isolate: *ffi.Isolate,
    context: *ffi.Context,
    source: ?[*]const u8,
    source_len: usize,
    object: ?*ffi.Value,
    is_code_like: bool,
    code: *?[*]u8,
    code_len: *usize,
) callconv(.c) c_int {
    const allowed: c_int = 1;
    const record = recordOf(isolate) orelse return allowed;
    const ensure = record.hooks.ensureCanCompileStrings orelse return allowed;
    const realm = context_manager.get(context) orelse return allowed;
    if (source) |bytes| {
        const compilation = stringCompilationOf(bytes[0..source_len], is_code_like);
        return if (ensure(record.host, realm, &compilation) == .allowed) allowed else 0;
    }
    // An object: HostGetCodeForEval(argument). No code: eval returns it.
    const get_code = record.hooks.getCodeForEval orelse return allowed;
    const argument = object orelse return allowed;
    const eval_code = get_code(record.host, realm, .{ .handle = .{ .ptr = argument } }, record.allocator) orelse return allowed;
    defer record.allocator.free(eval_code);
    // PerformEval: HostEnsureCanCompileStrings with the code, the object as
    // bodyArg - a TrustedScript, so isTrusted.
    const compilation: engine.StringCompilation = .{ .compilation_type = .eval, .code_string = eval_code, .arguments_are_code_like = true };
    if (ensure(record.host, realm, &compilation) != .allowed) return 0;
    // The code goes back as V8's modified source: malloc'd for the
    // dispatcher's free().
    const copy: [*]u8 = @ptrCast(std.c.malloc(eval_code.len + 1) orelse return 0);
    @memcpy(copy[0..eval_code.len], eval_code);
    copy[eval_code.len] = 0;
    code.* = copy;
    code_len.* = eval_code.len;
    return 2;
}

/// V8's AllowWasmCodeGenerationCallback: HostEnsureCanCompileWasmBytes.
fn onWasmCodeGeneration(isolate: *ffi.Isolate, context: *ffi.Context) callconv(.c) bool {
    const record = recordOf(isolate) orelse return true;
    const ensure = record.hooks.ensureCanCompileWasmBytes orelse return true;
    const realm = context_manager.get(context) orelse return true;
    return ensure(record.host, realm);
}

// ---- end lane: cspenforce ----

/// HTML "perform a microtask checkpoint" step 5 - "notify about rejected
/// promises" - after every checkpoint of the agent's queue: V8's automatic
/// ones (kAuto) and explicit ones alike.
///
/// First, before anything else the checkpoint's end runs could queue: a
/// checkpoint execution termination ended deleted V8's whole queue
/// (MicrotaskQueue::RunMicrotasks: the ring goes when execution terminates,
/// and V8 still calls this after), so every host microtask still listed was
/// discarded with it - marked for `requeueDiscardedMicrotasks`.
///
/// Every queue of the agent has it - the default's and each window agent's
/// ([window_agent_microtask_queues]) - with that queue's state: a
/// terminated checkpoint discards only its own queue's microtasks.
fn onMicrotasksCompleted(isolate: *ffi.Isolate, data: ?*anyopaque) callconv(.c) void {
    const queue: *MicrotaskQueueState = @ptrCast(@alignCast(data orelse return));
    if (queue.pending_microtasks != null and ffi.v8_Isolate_IsExecutionTerminating(isolate)) {
        queue.discarded_microtasks = queue.pending_microtasks;
    }
    const record = queue.record orelse return;
    // Inside the event loop's checkpoint of every queue: once, after the
    // last (`checkpointEveryQueue`).
    if (record.deferring_checkpoint_hook) {
        record.checkpoint_hook_owed = true;
        return;
    }
    const after = record.hooks.afterMicrotaskCheckpoint orelse return;
    after(record.host, @ptrCast(isolate));
}

// ---- lane: speed ----
/// engine.abortRunningScript: V8's Isolate::TerminateExecution, which any
/// thread may call without the isolate's lock (v8-isolate.h). The script
/// running on the isolate's thread throws V8's uncatchable termination
/// exception at its next interrupt check - a loop's back edge, a function
/// entry - so no `catch` or `finally` runs; every API call it is inside
/// returns empty, which callers treat as an abrupt completion.
pub fn abortRunningScript(agent: *Agent) void {
    ffi.v8_Isolate_TerminateExecution(@ptrCast(@alignCast(agent)));
}

/// engine.killAgent [agent_kill]: the agent ends for good, from any thread -
/// the same end as memory_limit.zig's kill at the agent's limit (GH #418),
/// without the host hook: the host asked. The killed state FIRST, under the
/// agents' lock (the record of an agent whose end began is not reached):
/// every withdrawal of a termination - resumeScripts, the interrupted
/// abort's ends - reads it and leaves the termination in force, and every
/// later entry into the agent's script, callback, checkpoint or engine task
/// refuses a killed agent; then Isolate::TerminateExecution, which any
/// thread may ask (v8-isolate.h), ends the script running now at its next
/// stack check, a microtask checkpoint with it. An isolate createAgent did
/// not make has no record: its running script is terminated, nothing more.
pub fn killAgent(agent: *Agent) void {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
    {
        std.Io.Threaded.mutexLockUncancelable(&agents_lock);
        defer std.Io.Threaded.mutexUnlock(&agents_lock);
        if (agents.get(isolate)) |record| {
            if (!record.ending) memory_limit.markKilled(&record.memory_limit);
        }
    }
    ffi.v8_Isolate_TerminateExecution(isolate);
}

/// engine.resumeScripts: Isolate::CancelTerminateExecution. V8 also ends the
/// termination by itself once it has unwound past the outermost script (a
/// TryCatch at call depth zero clears it); a termination requested while no
/// script ran stays pending until this.
pub fn resumeScripts(agent: *Agent) void {
    // [memory_limit] Never for a killed agent: its termination is for good.
    if (memoryLimitExceeded(@ptrCast(@alignCast(agent)))) return;
    ffi.v8_Isolate_CancelTerminateExecution(@ptrCast(@alignCast(agent)));
}
// ---- end lane: speed ----

/// engine.requestInterrupt: V8's Isolate::RequestInterrupt, which any thread
/// may call without the isolate's lock (v8-isolate.h: "can be invoked from
/// another thread"). V8 runs the callback on the isolate's thread at the
/// running script's next stack check, or when script next runs; an isolate
/// disposed with a request pending never runs it. The callback has V8's
/// InterruptCallback shape - the isolate is the agent - so nothing is
/// allocated per request.
pub fn requestInterrupt(agent: *Agent, callback: engine.InterruptCallback, data: ?*anyopaque) void {
    ffi.v8_Isolate_RequestInterrupt(@ptrCast(@alignCast(agent)), @ptrCast(callback), data);
}

/// What ends an interrupt's abort (`AgentRecord.interrupted_abort`).
pub const InterruptedAbort = enum {
    none,
    /// Made in a script: the outermost "clean up after running script"
    /// (`endInterruptedAbortAtCleanUp`), or V8's call-completed callback for
    /// a call made outside one.
    call,
    /// Made in a microtask: the checkpoint's end.
    checkpoint,
};

/// engine.interruptedInMicrotask: one of the agent's queues - the default,
/// or a window agent's - is running a checkpoint.
pub fn interruptedInMicrotask(agent: *Agent) bool {
    return inMicrotaskCheckpoint(@ptrCast(@alignCast(agent)));
}

/// engine.abortInterruptedScript: Isolate::TerminateExecution, ended by
/// Isolate::CancelTerminateExecution at the first moment the interrupted
/// script is over - V8's inspector's design for Runtime.terminateExecution
/// (src/inspector/v8-debugger.cc V8Debugger::terminateExecution,
/// installTerminateExecutionCallbacks and reportTermination; BSD-3,
/// reproduced, not copied). V8 delivers a termination at the next stack check
/// (stack-guard.cc HandleInterrupts fetches its flags once, TERMINATE before
/// API_INTERRUPT), so one asked for at a script's last check would otherwise
/// end whatever script runs next. Inside a microtask checkpoint, the moment is
/// the checkpoint's end (`endInterruptedAbortAfterCheckpoint`). Elsewhere it
/// is the outermost "clean up after running script"
/// (`endInterruptedAbortAtCleanUp`), a script's or a callback's: every script
/// the host runs is called inside a SuppressMicrotaskExecutionScope
/// (v8_RunWithMicrotasksSuppressed), and every callback it invokes too (the
/// call-catching helpers protocol_callbacks calls, whose clean up is
/// cleanUpAfterCallbackCall), which raises V8's call depth itself (api.cc),
/// so the call-completed callback V8's inspector waits for never comes for
/// them - that callback (`endInterruptedAbort`) ends only an abort made in a
/// call outside those.
pub fn abortInterruptedScript(agent: *Agent) void {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
    const record = callbackRecordOf(isolate);
    // The queue whose checkpoint runs - the default, or a window agent's:
    // the abort ends with that checkpoint, and only its microtasks are
    // discarded (and queued again).
    const running: ?*MicrotaskQueueState = if (record) |r| runningQueue(isolate, r) else null;
    if (running) |queue| {
        record.?.interrupted_abort = .checkpoint;
        queue.addCompletedCallback(isolate, endInterruptedAbortAfterCheckpoint);
    } else if (record == null and ffi.v8_Isolate_IsRunningMicrotasks(isolate)) {
        ffi.v8_Isolate_AddMicrotasksCompletedCallback(isolate, endInterruptedAbortAfterCheckpoint, null);
    } else {
        if (record) |r| r.interrupted_abort = .call;
        ffi.v8_Isolate_AddCallCompletedCallback(isolate, endInterruptedAbort);
    }
    ffi.v8_Isolate_TerminateExecution(isolate);
    if (comptime @import("builtin").is_test) probeAbortAsked(isolate);
}

/// A test build's notes on the agent's queue (runtime.gc.TeardownProbe) that
/// an interrupt's abort was asked, and that the script it was asked in is
/// over: how many binding entries that script made in between - more than
/// none while V8 delivers a termination asked for inside an interrupt at the
/// next check, not the one running the interrupt. Called only under
/// `comptime builtin.is_test`, so no other build analyzes them.
fn probeAbortAsked(isolate: *ffi.Isolate) void {
    const queue = (isolate_templates.getTemplateStorage(isolate) orelse return).deferred_teardown orelse return;
    queue.probe.abortAsked();
}

/// `probeAbortAsked`'s other half.
fn probeAbortEnded(isolate: *ffi.Isolate) void {
    const queue = (isolate_templates.getTemplateStorage(isolate) orelse return).deferred_teardown orelse return;
    queue.probe.abortEnded();
}

/// HTML "clean up after running script" emptied the agent's execution
/// context stack (protocol_scripts.cleanUpAfterRunningScript, and a
/// callback's: protocol_callbacks.cleanUpAfterCallbackCall), before its
/// checkpoint: the script an interrupt's abort was made in is over. Its
/// caller has read how it ended; a termination still pending - one that never
/// reached the script, which returned before its next stack check - is
/// withdrawn now, so neither the checkpoint (which a termination in force
/// ends at once, deleting every realm's queued jobs) nor the next script
/// sees it. One that did reach the script V8 has ended as before (hung tab
/// 12 passes without this too); withdrawing it again here is a no-op.
pub fn endInterruptedAbortAtCleanUp(record: *AgentRecord, isolate: *ffi.Isolate) void {
    if (record.interrupted_abort != .call) return;
    record.interrupted_abort = .none;
    if (comptime @import("builtin").is_test) probeAbortEnded(isolate);
    ffi.v8_Isolate_RemoveCallCompletedCallback(isolate, endInterruptedAbort);
    // [memory_limit] A killed agent's termination is never withdrawn.
    if (record.memory_limit.isExceeded()) return;
    ffi.v8_Isolate_CancelTerminateExecution(isolate);
}

/// A protocol message the host dispatched to the agent's inspector (or its
/// console session) has been handled: an evaluation it ran is over. It ran
/// inside the dispatch's NativeStepScope, which keeps V8's call depth from
/// zero, so neither the call-completed callback nor a clean up after running
/// script ends an interrupt's abort made in it - this does, unless the
/// dispatch was nested in script (a session message run while the agent is
/// paused inside one), whose own clean up ends it.
pub fn endInterruptedAbortAfterDispatch(isolate: *ffi.Isolate) void {
    const record = callbackRecordOf(isolate) orelse return;
    if (record.interrupted_abort != .call) return;
    if (record.prepared_scripts != 0 or ffi.v8_Isolate_HasJavaScriptOnStack(isolate)) return;
    endInterruptedAbortAtCleanUp(record, isolate);
}

/// The outermost call an interrupt's abort was made in has returned - a
/// call outside the host's scripts, callbacks and dispatches, whose clean
/// ups end theirs (`abortInterruptedScript`). A
/// termination that reached the script is unwinding still - the caller's
/// TryCatch reads it (HasTerminated) and V8 ends it as that TryCatch goes
/// at call depth zero, as for any abort - so it is left alone: cancelling it
/// here would reset that TryCatch before the caller had read it. One that
/// never reached the script (it returned before its next stack check) is
/// only V8's pending request, which CancelTerminateExecution withdraws
/// (StackGuard::ClearTerminateExecution).
fn endInterruptedAbort(isolate: *ffi.Isolate) callconv(.c) void {
    ffi.v8_Isolate_RemoveCallCompletedCallback(isolate, endInterruptedAbort);
    const record = callbackRecordOf(isolate);
    if (record) |r| {
        if (r.interrupted_abort != .call) return;
        r.interrupted_abort = .none;
        if (comptime @import("builtin").is_test) probeAbortEnded(isolate);
        // [memory_limit] A killed agent's termination is never withdrawn.
        if (r.memory_limit.isExceeded()) return;
    }
    if (ffi.v8_Isolate_IsExecutionTerminating(isolate)) return;
    ffi.v8_Isolate_CancelTerminateExecution(isolate);
}

/// The checkpoint an interrupt's abort was made in has ended - after
/// `onMicrotasksCompleted`, added before it was. The host microtasks the
/// termination discarded go back in the queue; then the termination is
/// withdrawn - unless the checkpoint ran inside script (a checkpoint the host
/// performed from within a script's call), whose outermost call it ends with.
fn endInterruptedAbortAfterCheckpoint(isolate: *ffi.Isolate, data: ?*anyopaque) callconv(.c) void {
    // The queue whose checkpoint it was (null: an isolate createAgent did not
    // make, whose default queue it was).
    const queue: ?*MicrotaskQueueState = if (data) |raw| @ptrCast(@alignCast(raw)) else null;
    if (queue) |q| q.removeCompletedCallback(isolate, endInterruptedAbortAfterCheckpoint) else ffi.v8_Isolate_RemoveMicrotasksCompletedCallback(isolate, endInterruptedAbortAfterCheckpoint, null);
    const record: ?*AgentRecord = if (queue) |q| q.record else null;
    if (queue) |q| requeueDiscardedMicrotasks(isolate, q);
    if (ffi.v8_Isolate_HasJavaScriptOnStack(isolate)) {
        if (record) |r| r.interrupted_abort = .call;
        ffi.v8_Isolate_AddCallCompletedCallback(isolate, endInterruptedAbort);
        return;
    }
    if (record) |r| {
        r.interrupted_abort = .none;
        if (comptime @import("builtin").is_test) probeAbortEnded(isolate);
        // [memory_limit] A killed agent's termination is never withdrawn.
        if (r.memory_limit.isExceeded()) return;
    }
    ffi.v8_Isolate_CancelTerminateExecution(isolate);
}

/// The host microtasks a terminated checkpoint of `queue` discarded (from
/// `queue.discarded_microtasks` to the oldest), queued again in it in the order
/// they were first queued: the agent's own bookkeeping - a mutation
/// observer's notify, a custom element reaction's backup queue, a timer's
/// nesting reset - each of which leaves its owner waiting on a flag until it
/// runs. Each record is still listed in `pending_microtasks`, newest first;
/// a record's `prev_link` is the `next` of the one queued after it.
fn requeueDiscardedMicrotasks(isolate: *ffi.Isolate, queue: *MicrotaskQueueState) void {
    const newest = queue.discarded_microtasks orelse return;
    queue.discarded_microtasks = null;
    var oldest = newest;
    while (oldest.next) |next| oldest = next;
    var node = oldest;
    while (true) {
        queue.enqueue(isolate, node);
        if (node == newest) break;
        const link = node.prev_link orelse break;
        node = @fieldParentPtr("next", link);
    }
}
