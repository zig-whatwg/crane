//! The engine protocol's realms on V8 (design 4.2): a Window's realm made and
//! ended, and the realms HTML names from the running script - entry,
//! incumbent - and ECMAScript's GetFunctionRealm.
//!
//! protocol.zig forwards these operations here. The host keeps the spec state
//! - the Window, its Document, its browsing context - and hands the engine the
//! Window through `create_global_object`; the engine makes the context, binds
//! the Window as its global object and gives it what a Window global has.

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");

const ffi = @import("ffi.zig");
const shared_array_buffer_exposure = @import("shared_array_buffer_exposure.zig");
const context_manager = @import("context_manager.zig");
const interface_bindings = @import("interface_bindings.zig");
const window_properties = @import("window_properties.zig");
const WrapperCache = @import("wrapper_cache.zig").WrapperCache;
const realm_v8 = @import("realm_v8.zig");
const realm_global = @import("realm_global.zig");
const template_registry = @import("template_registry.zig");
const page_realm = @import("page_realm.zig");
const protocol_agents = @import("protocol_agents.zig");
const support = @import("protocol_support.zig");
const conversions = @import("conversions.zig");
const namespaces = @import("namespaces");

const Context = engine.Context;
const JSValue = engine.JSValue;
const Error = engine.Error;

const log = std.log.scoped(.protocol_realms);

/// What the adapter keeps for a Window realm it made, until its end.
const WindowRealmState = struct {
    /// The agent - the isolate. No realm keeps it entered: the agent's thread
    /// does, for the agent's life (protocol_agents createAgent).
    isolate: *ffi.Isolate,
    /// HTML IsPlatformObjectSameOrigin, as the host supplied it: asked by the
    /// access checks on this realm's WindowProxy and Locations
    /// (cross_origin.zig) on every access from another realm.
    is_platform_object_same_origin: ?*const fn (host: ?*anyopaque, current: Context, object: *engine.Instance) bool,
    /// HTML's access report check, as the host supplied it: asked by the
    /// bindings of this realm's Window (`reportWindowAccess`).
    report_window_access: ?*const fn (host: ?*anyopaque, accessor: Context, window: *engine.Instance, property: []const u8) void,
    host: ?*anyopaque,
    /// A later realm was built around this one's WindowProxy (a navigation
    /// that made a new Window): the proxy is that realm's now, so this one's
    /// end must not detach it again.
    window_proxy_handed_on: bool = false,
    /// The parent navigable's realm (WindowRealmOptions.parent) - a frame's
    /// container document's realm - or null: a top-level realm, the host's
    /// page or a popup. A parentless realm whose WindowProxy a later realm
    /// took over becomes that realm's child: its page is the later realm now,
    /// and it ends with it if the collector has not ended it first.
    parent: ?Context = null,
    /// A popup's realm (WindowRealmOptions.auxiliary): top-level and no
    /// realm's child - its creator gave it window operations while it was
    /// made, and nothing else. No realm's end ends it: it ends when its own
    /// navigable is destroyed, through destroyWindowRealm (lane rep1 b2;
    /// Blink: a popup's frame is the main frame of its own Page, its opener a
    /// weak link).
    auxiliary: bool = false,
    /// The realm's Window is its page's top-level one - a top-level
    /// traversable's, an auxiliary one's included (a popup is the main frame
    /// of its own page) - never a child navigable's: Blink's
    /// LocalFrame::IsMainFrame. Fixed at the realm's making: a top-level
    /// realm a later realm adopts (`parent` is set then) stays one. It
    /// decides what the realm's end tells V8 (`endRealm` step 4).
    top_level: bool,
    /// The realms made with this one as their parent that have not ended -
    /// its frames', and a top-level predecessor's (E1) - which end first when
    /// this one does. Never a popup's.
    children: std.ArrayListUnmanaged(Context) = .empty,
    /// The realm's Window, which the host made (create_global_object), and
    /// its slab generation then: the realm's end gives the Window's slot
    /// back only while it is still that Window's (`endRealm` step 5).
    window: ?*engine.Instance = null,
    window_generation: u64 = 0,
    /// The realm is detached (`detach`) - its navigable was destroyed, or a
    /// navigation replaced its document: it lives on for as long as script
    /// reaches it, and ends once the collector takes it.
    detached: ?*Detached = null,
    allocator: std.mem.Allocator,
    /// WindowRealmOptions.agent_cluster_cross_origin_isolated and
    /// .from_snapshot, as the realm was made with them: its world realms
    /// (protocol_worlds.zig) are made the same way.
    cross_origin_isolated: bool = false,
    from_snapshot: bool = false,
    /// [window_agent_microtask_queues] The window agent whose microtask queue
    /// the realm's context was made with (WindowRealmOptions.agent_cluster,
    /// or its parent's or creator's), counted by the realm until its end;
    /// null: the isolate's default queue.
    window_agent: ?*protocol_agents.WindowAgentQueue = null,
};

/// What protocol_worlds.zig needs of a Window realm to make a world realm
/// of it (`windowRealmFacts`).
pub const WindowRealmFacts = struct {
    isolate: *ffi.Isolate,
    /// The realm's Window, which the world realm's global wraps.
    window: *engine.Instance,
    allocator: std.mem.Allocator,
    cross_origin_isolated: bool,
    from_snapshot: bool,
    /// Detached (`detach`): its world realms ended, and no new one is made.
    detached: bool,
    /// [window_agent_microtask_queues] The realm's window agent's queue -
    /// every world's context of the Window is made with it, as Blink's
    /// LocalWindowProxy::CreateContext passes the window's queue for every
    /// world - and its key; null and 0 for the default queue.
    microtask_queue: ?*ffi.MicrotaskQueue,
    agent_cluster: u64,
};

/// `realm`'s facts while it is a Window realm made here with its Window
/// bound; null for any other realm.
pub fn windowRealmFacts(realm: Context) ?WindowRealmFacts {
    const state = stateOf(realm) orelse return null;
    const window = state.window orelse return null;
    return .{
        .isolate = state.isolate,
        .window = window,
        .allocator = state.allocator,
        .cross_origin_isolated = state.cross_origin_isolated,
        .from_snapshot = state.from_snapshot,
        .detached = state.detached != null,
        .microtask_queue = if (state.window_agent) |queue| queue.v8Queue() else null,
        .agent_cluster = if (state.window_agent) |queue| queue.key else 0,
    };
}

/// What a Window realm whose navigable was destroyed keeps until its end
/// (`detach`). Its own allocation: the weak callback that announces the
/// collection, and the task that callback queues, hold it after the realm's
/// state may be gone.
const Detached = struct {
    allocator: std.mem.Allocator,
    realm: Context,
    /// The realm's context handle (`realm.engine_ctx` until the collection),
    /// weak since the detach, empty once collected. Disposed at the end.
    context: *ffi.Context,
    /// The context manager's key for the context, read while it lived.
    key: usize,
    /// A task to end the realm is queued (`realmCollected`); it frees this
    /// record when it runs or is dropped.
    task_queued: bool = false,
    /// The realm has ended - its page's end, or that task: only the record is
    /// left, for a task still queued.
    ended: bool = false,

    fn destroy(self: *Detached) void {
        const alloc = self.allocator;
        alloc.destroy(self);
    }
};

/// The private key of the array on a detached realm's retained store (the
/// store its global's GlobalAnchor traces, realm_global.retainedStore) that
/// keeps its callbacks (WrapperCache.detach keeps its wrappers in the same).
const retained_key = "crane:retained";

/// Whether `realm`'s navigable was destroyed, so its tasks are not run any
/// more (HTML "destroy a document" step 7: they are removed from the task
/// queues without running).
pub fn isDetached(realm: Context) bool {
    const state = stateOf(realm) orelse return false;
    return state.detached != null;
}

/// Whether `realm` is a frame's realm - made under a parent realm, an
/// iframe's container document's - and not detached yet: the realms whose
/// document can be destroyed while they stay attached (a removed frame's
/// realm ends at a task of its own). A popup's realm is a top-level one: it
/// detaches when its navigable is destroyed (its window closed).
pub fn isAttachedFrame(realm: Context) bool {
    const state = stateOf(realm) orelse return false;
    return state.parent != null and state.detached == null;
}

/// The Window realms an agent made, by realm. Held on the agent's record
/// (protocol_agents.AgentRecord.window_realms) and freed with it, as Blink
/// keeps its per-isolate maps on V8PerIsolateData: it was a `threadlocal` on
/// c_allocator, whose entries every realm's end removed but whose capacity
/// nothing freed, so each thread that ever made a Window realm left its
/// storage behind when it ended (192 B a thread, Codex row 56's fresh-thread
/// test under leaks --atExit; docs/lessons/architecture-a-threadlocal-
/// container-outlives-its-thread-unless-its-capacity-goes.md). Read and
/// written on the agent's own thread only, as the record's other state is.
pub const WindowRealms = std.AutoHashMapUnmanaged(Context, *WindowRealmState);

/// The Window realms of the agent whose isolate this is; null for an isolate
/// createAgent did not make, which can make no Window realm.
fn realmsOfAgent(isolate: *ffi.Isolate) ?*WindowRealms {
    const record = protocol_agents.recordOf(isolate) orelse return null;
    return &record.window_realms;
}

/// The Window realms of `realm`'s agent.
fn realmsOf(realm: Context) ?*WindowRealms {
    const agent = realm.agent orelse return null;
    return realmsOfAgent(@ptrCast(@alignCast(agent)));
}

/// What the adapter keeps for `realm`, a Window realm it made and that has
/// not ended; null for any other realm.
fn stateOf(realm: Context) ?*WindowRealmState {
    const realms = realmsOf(realm) orelse return null;
    return realms.get(realm);
}

fn contextOf(realm: Context) ?*ffi.Context {
    const engine_ctx = realm.engine_ctx orelse return null;
    return @ptrCast(@alignCast(engine_ctx));
}

/// The runtime realm a V8 context is, releasing the context handle.
fn realmOfOwnedContext(context: ?*ffi.Context) ?Context {
    const ctx = context orelse return null;
    defer ffi.v8_Context_Dispose(ctx);
    return context_manager.get(ctx);
}

// ============================================================================
// createWindowRealm / destroyWindowRealm
// ============================================================================

/// HTML "create a new realm" (8.1.3.3) with a Window global:
///
/// 1. InitializeHostDefinedRealm() with the host's customizations - the
///    global object is a new Window (`create_global_object`), the global this
///    binding the browsing context's WindowProxy (`global_this`: a new one,
///    or the one a navigation keeps). V8 makes both in Context::New /
///    Context::FromSnapshot; the Window is bound to the global after.
/// 2-4. The realm is the context's; V8 never leaves a realm execution context
///    on the stack for it.
/// 5. If the agent cluster's cross-origin isolation mode is "none" (the
///    host's `agent_cluster_cross_origin_isolated` false), the global's
///    SharedArrayBuffer is deleted (shared_array_buffer_exposure.zig).
///
/// The realm's context is entered while it is made - its global is set up
/// inside it - and left before this returns, as every call into it after
/// enters and leaves it (engine.createWindowRealm): no realm is entered for
/// its life, the host's page included (lane bfh1, [ruling bfh1-2]). So it can
/// be made inside another realm's script - a popup's, a frame's, a
/// javascript: URL's document - and any two top-level realms end in either
/// order: V8 exits contexts only in the reverse order of entering them, and
/// none stays entered to be out of order. Blink enters a context per task
/// (ScriptState::Scope); the agent's thread keeps the isolate current for
/// the agent's life (protocol_agents createAgent).
pub fn createWindowRealm(options: *const engine.WindowRealmOptions) Error!Context {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(options.agent));
    const allocator = options.allocator;
    // The agent keeps its Window realms (`WindowRealms`): one createAgent
    // made, as WindowRealmOptions.agent says.
    const realms = realmsOfAgent(isolate) orelse {
        log.warn("createWindowRealm: the agent was not made by createAgent; it has no record to keep its Window realms in", .{});
        return error.OperationFailed;
    };

    // The agent is entered while the realm is made - a context can be entered
    // only in its own isolate - unless it is current already (its thread's
    // agent, createAgent), and left last, after the context. Declared before
    // the context's entry, so it runs after its exit on every path.
    const entered_isolate = ffi.v8_Isolate_GetCurrent() != isolate;
    if (entered_isolate) ffi.v8_Isolate_Enter(isolate);
    defer if (entered_isolate) ffi.v8_Isolate_Exit(isolate);

    // [reuse_window_proxy]: the WindowProxy of the realm this one replaces.
    // Blink's LocalWindowProxy::DisposeContext(kFrameWillBeReused): the proxy
    // is detached from the old context, then the new context is built around
    // it, so every reference to it - contentWindow, open()'s result - now
    // reaches the new Window. The old realm's end must then leave it alone.
    var reused_proxy: ?*ffi.Object = null;
    defer if (reused_proxy) |proxy| ffi.v8_Object_Dispose(proxy);
    // The realm whose WindowProxy this one takes over, while it is still a
    // Window realm made here: a parentless one becomes this realm's child
    // (lane newwin1, E1).
    var predecessor: ?*WindowRealmState = null;
    var predecessor_realm: ?Context = null;
    // ORDER (lane v8up b3e): the hand-on below - handOn and Context::DetachGlobal of the old realm - comes
    // BEFORE every fallible step that follows (the context, the realm record, the host's Window, its
    // binding, the realm state and lists), because V8's Context::New / FromSnapshot take a global proxy only
    // once it is detached, and V8 has no API that attaches a global to a context again. So a failure after
    // this point (out of memory) leaves the old realm alive and its Window active - the host keeps them
    // (HTMLIFrameElement replaceRealm) - but its WindowProxy reaching no Window until the next realm made
    // around it: script sees a proxy with no global (member reads throw V8's TypeError "no access": a detached
    // proxy has no access-check info; the errdefer below detaches a failed context's global so that every failure
    // point leaves this one state). Failure-atomic creation (every
    // fallible allocation before the detach) is queued as its own realm-lifetime work (the v8up handoff).
    switch (options.global_this) {
        .new_window_proxy => {},
        .window_proxy_of => |old| {
            const old_context = contextOf(old) orelse return error.OperationFailed;
            reused_proxy = ffi.v8_Context_Global(old_context) orelse return error.OperationFailed;
            const old_state = realms.get(old);
            if (old_state == null or !old_state.?.window_proxy_handed_on) {
                // Blink LocalWindowProxy::DisposeContext
                // (kGlobalObjectIsDetached, local_window_proxy.cc 171-235):
                // step 2, the proxy's native info is cleared - the old
                // hidden global object keeps its GlobalAnchor, and through it
                // the old Window's retained store, for as long as anything of
                // the old realm lives (no handle to it is kept: V8 >= 14 has
                // none to give, crbug.com/333672197) - then step 4, the
                // detach. This realm's attach wraps the proxy anew.
                realm_global.handOn(old_context);
                ffi.v8_Context_DetachGlobal(old_context);
            }
            if (old_state) |state| {
                state.window_proxy_handed_on = true;
                predecessor = state;
                predecessor_realm = old;
            }
        },
    }

    // [window_agent_microtask_queues] The window agent whose microtask queue
    // the context is made with: the one WindowRealmOptions.agent_cluster
    // names, or - made with 0 - its parent's (a frame's) or creator's (a
    // popup's); none, the isolate's default, when neither has one. A
    // context's queue is fixed when it is made (V8 Context::New's
    // microtask_queue; Blink: LocalWindowProxy::CreateContext).
    const window_agent: ?*protocol_agents.WindowAgentQueue = blk: {
        if (options.agent_cluster != 0) break :blk protocol_agents.acquireWindowAgentQueue(isolate, options.agent_cluster);
        const parent = options.parent orelse break :blk null;
        const parent_state = realms.get(parent) orelse break :blk null;
        const queue = parent_state.window_agent orelse break :blk null;
        protocol_agents.retainWindowAgentQueue(queue);
        break :blk queue;
    };
    errdefer if (window_agent) |queue| protocol_agents.releaseWindowAgentQueue(queue);
    const microtask_queue: ?*ffi.MicrotaskQueue = if (window_agent) |queue| queue.v8Queue() else null;

    // The context: restored from the snapshot, whose global already has the
    // WebIDL interfaces (~2 ms), or made afresh with them defined below
    // (~40 ms) - always on an engine without snapshots.
    const context: *ffi.Context = blk: {
        if (options.from_snapshot and @import("protocol.zig").capabilities.restores_snapshots != .unsupported) {
            const made = if (reused_proxy) |proxy|
                ffi.v8_Context_NewFromSnapshotWithGlobal(isolate, proxy, microtask_queue)
            else
                ffi.v8_Context_NewFromSnapshot(isolate, microtask_queue);
            if (made) |c| break :blk c;
            log.debug("the snapshot's context could not be made; building the realm afresh", .{});
        }
        // The global object is an instance of the Window interface object's
        // template, as the snapshot generator makes it: its [[Prototype]] is
        // Window.prototype from the start (WebIDL 3.8), its two internal
        // fields hold the Window and its type info, and it is immutable-
        // prototype - Object.setPrototypeOf(globalThis, {}) throws. Setting
        // the prototype afterwards cannot work: an immutable [[Prototype]]
        // refuses the change.
        const global_template = ffi.v8_FunctionTemplate_InstanceTemplate(windowTemplate(isolate));
        // The context keeps what it needs of the template; the handle is ours.
        defer ffi.v8_ObjectTemplate_Dispose(global_template);
        const made = if (reused_proxy) |proxy|
            ffi.v8_Context_NewWithGlobalTemplateAndProxy(isolate, global_template, proxy, microtask_queue)
        else
            ffi.v8_Context_NewWithGlobalTemplate(isolate, global_template, microtask_queue);
        break :blk made orelse return error.OperationFailed;
    };
    // Every realm keeps its own security token - V8's default, its global
    // object - frames included [cross_origin_objects]. V8 then asks the
    // access check (cross_origin.zig) on every access to this realm's
    // WindowProxy from another realm, and the check asks the host's
    // IsPlatformObjectSameOrigin each time. A shared token would let V8 skip
    // the check - an answer kept across document.domain changes - as a
    // frame once took its parent's.
    if (options.parent) |parent| _ = contextOf(parent) orelse return error.OperationFailed;
    // [code_generation_checks]: eval and Function in it reach the agent's
    // host, when the host checks them.
    @import("protocol_agents.zig").restrictCodeGenerationFromStrings(isolate, context);
    // WebAssembly constructors use NewTarget's realm for prototype fallback;
    // Memory/Table also adapt V8 13.1's old `index` descriptor spelling.
    ffi.v8_WebAssembly_InstallAddressDescriptors(isolate, context);
    // Entered while the realm is made, and left at the end (below), as every
    // Window realm's context is.
    ffi.v8_Context_Enter(context);
    var registered = false;
    // The host's Window, once it made one (below), and its slab generation
    // then: a realm undone after it was made ends it as a complete realm's
    // end does (`endRealm`).
    var made_window: ?*engine.Instance = null;
    var made_window_generation: u64 = 0;
    errdefer {
        // Every engine object that names the Window loses it before the
        // context manager tears it down - the global proxy's field 0 and the
        // realm's GlobalAnchor - as `endRealm` severs them first.
        if (made_window) |window| realm_global.clearInstance(context, window);
        if (registered) context_manager.removeContext(context);
        // A context made around the handed-on WindowProxy holds it: detach its global, so the proxy is
        // left with no global, as after the hand-on alone (the ORDER comment above), and script holding it
        // never reaches this half-made global, whose realm record is gone - a call into a binding there would
        // make platform objects in a realm no Browser owns. Blink: a failed LocalWindowProxy::Initialize
        // disposes the context it made, and DisposeContext detaches the global of a reused frame
        // (local_window_proxy.cc). Before this, a failure after the context was made left the proxy on the
        // half-made global: member reads gave undefined or a SecurityError, by how far the realm got
        // (iframe_policy_container_oom_test, failing allocation 144 on chat2 and 143 on server1).
        if (reused_proxy != null) ffi.v8_Context_DetachGlobal(context);
        ffi.v8_Context_Exit(context);
        ffi.v8_Context_Dispose(context);
        // `endRealm` step 5: the Window's storage goes back to its Browser's
        // heap - its teardown ran in removeContext, which marks it, and no
        // engine object names it any more. Without it, every Window a failed
        // realm's host had made stayed in the heap until its Browser ended
        // (GH #323: page_realm_operations_test's sweep left 4).
        if (made_window) |window| if (runtime.window_holders.reusable) runtime.gc.releaseSevered(window, made_window_generation);
    }

    // The runtime's realm for the context, recording the host's timers and
    // event loop (never run here), on the agent's record of its realms.
    const realm = context_manager.getOrCreateWithExternalEventLoop(context, options.timer, options.event_loop, allocator) catch
        return error.OperationFailed;
    registered = true;
    // The realm's Browser, before any platform object of it exists - its
    // Window comes from that Browser's slab and arena.
    realm.browser_scope = options.browser_scope;
    // [window_agent_microtask_queues] Its window agent's key, before its
    // Window is made: what the host finds its per-window-agent state by.
    realm.agent_cluster = if (window_agent) |queue| queue.key else 0;
    // HTML 8.1.3.5, as the host determined it: recorded before any interface
    // object is made, since a realm that is not a secure context exposes no
    // [SecureContext] construct (WebIDL 3.3.13).
    realm.secure_context = options.secure_context;

    // WebIDL 3.7: the global's exposed constructs. Those every Window
    // realm has are lazy data properties of Window's instance template, which
    // this context was made from - restored from the snapshot, whose context
    // the generator made from it, or afresh (windowTemplate): nothing to do
    // per realm, and an interface object is built when script first reads it
    // or a wrap first needs it (Blink: IDLMemberInstaller::
    // InstallExposedConstructs on the instance template, V8PerContextData::
    // ConstructorForType). Every Window realm, a page's as a frame's, takes
    // this one path: until lane tmpl1 a restored realm deserialized every
    // interface object of the snapshot and replaced them all - eagerly for a
    // page - keeping both (tmp/plans/tmpl1-measure.md). Intl and the
    // built-ins' toLocaleString are V8's own, from ICU, in every context
    // (lane icu1): a fresh context needs nothing the snapshot's has beside
    // the template's.
    // The constructs only some Window realms expose: the [SecureContext]
    // ones, in a realm that is a secure context (recorded above) - decided
    // here, as the realm is made; never installed and then hidden.
    interface_bindings.installConditionalConstructs(.Window, context);
    // The namespaces (console, WebAssembly, CSS...) are not in the snapshot.
    interface_bindings.registerNamespacesGeneric(namespaces, isolate, context);
    // Step 5: no SharedArrayBuffer global where the agent cluster is not
    // cross-origin isolated - decided as the realm is made, before any of
    // its script runs.
    shared_array_buffer_exposure.apply(isolate, context, options.agent_cluster_cross_origin_isolated);

    // Ours until the Window's wrapper-cache entry adopts it (bindWindowToGlobal),
    // which releases it at the realm's end; the host BORROWS it until then.
    const global = ffi.v8_Context_Global(context) orelse return error.OperationFailed;
    // No Window is bound until the host has made one - and a reused proxy
    // still names the Window it had. Undoing the realm reads field 0
    // (removeContext's Window), which must not find another realm's Window,
    // nor a field never set, which V8 refuses to read as a pointer.
    ffi.v8_Object_SetAlignedPointerInInternalField(global, 0, null);

    // HTML "create a new realm", the customization for the global object:
    // the host's new Window, bound to `global` (BORROWED by the host).
    const window = options.create_global_object(realm, .{ .handle = .{ .ptr = global } }, options.host) orelse {
        ffi.v8_Object_Dispose(global);
        return error.OperationFailed;
    };
    made_window = window;
    made_window_generation = runtime.SlabAllocator.generationOf(window);
    try bindWindowToGlobal(isolate, context, realm, global, window, allocator);

    // A popup's realm (`auxiliary`) names its creator as `parent` for the
    // window operations and the entry rule below, and is no child of it: no
    // realm's end ends a popup (WindowRealmOptions.auxiliary).
    const tree_parent: ?Context = if (options.auxiliary) null else options.parent;
    const state = allocator.create(WindowRealmState) catch return error.OutOfMemory;
    errdefer allocator.destroy(state);
    state.* = .{
        .isolate = isolate,
        .is_platform_object_same_origin = options.is_platform_object_same_origin,
        .report_window_access = options.report_window_access,
        .host = options.host,
        .parent = tree_parent,
        .auxiliary = options.auxiliary,
        .top_level = tree_parent == null,
        .window = window,
        .window_generation = runtime.SlabAllocator.generationOf(window),
        .allocator = allocator,
        .cross_origin_isolated = options.agent_cluster_cross_origin_isolated,
        .from_snapshot = options.from_snapshot,
        .window_agent = window_agent,
    };
    errdefer state.children.deinit(state.allocator);
    // Room for a parentless predecessor (E1 below), taken before the realm is
    // recorded: nothing fails once it is.
    if (predecessor) |old_state| {
        if (old_state.parent == null and !old_state.auxiliary) state.children.ensureTotalCapacity(state.allocator, 1) catch return error.OutOfMemory;
    }
    const parent_state: ?*WindowRealmState = if (tree_parent) |parent| realms.get(parent) else null;
    if (parent_state) |ps| appendChild(ps, realm) catch return error.OutOfMemory;
    errdefer if (parent_state) |ps| removeChild(ps, realm);
    realms.put(@import("protocol_agents.zig").allocatorOf(isolate), realm, state) catch return error.OutOfMemory;

    if (predecessor) |old_state| {
        // E1: a top-level predecessor's page is this realm now: detached by
        // its navigation (destroyWindowRealm .global_detached, as a frame's),
        // it ends when the collector takes it or when this realm ends. Not a
        // popup's: a popup's realm is no realm's child, its replaced one
        // included - it lives while script reaches it, whatever becomes of
        // the realm that replaced it (a second navigation, its collection),
        // and its host ends it if the collector has not (the popup's record
        // keeps it). Its popups are no concern of either: no realm's end
        // ends a popup.
        if (old_state.parent == null and !old_state.auxiliary) {
            old_state.parent = realm;
            state.children.appendAssumeCapacity(predecessor_realm.?);
        }
    }

    // A WindowProxy per (navigable, world): the worlds' proxies of the realm
    // this one took the main world's from go on with it (protocol_worlds).
    if (predecessor_realm) |old| @import("protocol_worlds.zig").handOnWorldProxies(old, realm);

    // A frame's window gets the window operations its parent's has, and a
    // popup's those of its creator's.
    if (options.parent) |parent| page_realm.defineOnFrame(isolate, context, realm, parent);
    // The context leaves the stack: the realm is entered for each call that
    // runs in it, the host's page's as a frame's, a popup's and a host tab's
    // (lane bfh1, [ruling bfh1-2]). It was the agent's entered realm for its
    // life when it was the Browser's first page - the WPT runner's and the
    // console's - and V8 exits contexts only in the reverse order of entering
    // them: a page the back/forward cache kept under the next page's realm
    // could then neither end first nor be shown again (GitHub #534). Made
    // inside another realm's script, it leaves that script's context on top
    // as it found it. The isolate entry made for the making goes last (the
    // `defer` above).
    ffi.v8_Context_Exit(context);
    return realm;
}

/// Whether `instance` is a Window realm's own Window - the global platform
/// object its realm bound - as the realm answers it: its realm record names
/// it from the moment its global is bound (`bindWindowToGlobal`, before the
/// global's wrapper-cache entry is made) until the realm's end retires the
/// record (context_manager), and the record is the realm's own, so a Window
/// of another realm, or any object of any type that is no realm's global,
/// answers false. It compared the vtable's NAME with "Window" (wrapper_cache,
/// `tracedEdgeHolderOfWindow`): any object whose interface read "Window" was
/// kept past its wrapper's death and lost its traced edges (lane smallrt1,
/// queue 36; tests/v8/smallrt1_window_by_realm_test.zig). Two loads, no
/// lookup: the wrapper cache asks it of every finalized wrapper.
pub fn isRealmWindow(instance: *const engine.Instance) bool {
    const record = instance.ctx.getRealm() orelse return false;
    if (!record.isWindow()) return false;
    const global = record.global_object orelse return false;
    return @as(*const anyopaque, global) == @as(*const anyopaque, instance);
}

/// Where `window`'s traced edges hang (protocol_tracing.zig): its realm's
/// retained store, which its global's GlobalAnchor traces - so they live
/// exactly while its global object does - never the WindowProxy, which a
/// navigation hands to the next Window (Blink: LocalDOMWindow's members are
/// traced from the global's CppHeap pointer, design 2.2).
pub const TracedEdgeHolder = union(enum) {
    /// `window` is no Window of a realm made here: its wrapper is an
    /// ordinary one.
    not_a_realm_window,
    /// Its global object is gone (collected after its WindowProxy went on)
    /// or unreachable: no edge.
    gone,
    /// The retained store, as a Global the caller releases
    /// (v8_Global_Dispose).
    retained_store: *ffi.Value,
};

pub fn tracedEdgeHolderOfWindow(window: *engine.Instance) TracedEdgeHolder {
    // Not the Window its realm bound as its global: an ordinary owner. Asked
    // of the realm, never of the type's name (lane smallrt1).
    if (!isRealmWindow(window)) return .not_a_realm_window;
    // Its realm's Window, its realm not finished (bound, its state not yet
    // recorded): never wrapped as an ordinary object - its wrapper is the
    // global object, whose retained store is not there yet.
    const state = stateOf(window.ctx) orelse return .gone;
    if (state.window != window) return .gone;
    // The store of this realm's own anchor - after a hand-on too: the
    // context's entry keeps the anchor the realm was attached with, which
    // reads gone once its global object is collected.
    return .{ .retained_store = realm_global.retainedStore(window.ctx) orelse return .gone };
}

fn removeChild(state: *WindowRealmState, child: Context) void {
    for (state.children.items, 0..) |c, i| {
        if (c != child) continue;
        _ = state.children.swapRemove(i);
        return;
    }
}

/// Add `child` to `state`'s children.
fn appendChild(state: *WindowRealmState, child: Context) error{OutOfMemory}!void {
    try state.children.append(state.allocator, child);
}

/// The agent's Window interface template, made and registered - EventTarget
/// first, so Window inherits the registered one - when no realm has made it
/// yet. A template made here gets the WindowProxy's indexed access
/// (`frames[i]`, HTML 7.2.3.1) on its instances, as the snapshot generator's
/// does; one an earlier realm made and used cannot change any more (V8 refuses
/// to alter an instantiated template).
pub fn windowTemplate(isolate: *ffi.Isolate) *ffi.FunctionTemplate {
    if (template_registry.getTemplateForIsolate("Window", isolate)) |made| return made;
    if (template_registry.getTemplateForIsolate("EventTarget", isolate) == null) {
        template_registry.register("EventTarget", interface_bindings.EventTarget.createTemplate(isolate), isolate);
    }
    const template = interface_bindings.Window.createTemplate(isolate);
    template_registry.register("Window", template, isolate);
    const instance_template = ffi.v8_FunctionTemplate_InstanceTemplate(template);
    defer ffi.v8_ObjectTemplate_Dispose(instance_template);
    // The deleter, setter and definer are WindowProxy [[Delete]]'s, [[Set]]'s
    // and [[DefineOwnProperty]]'s steps for an index
    // (context_manager.windowIndexedPropertyDeleter, -Setter, -Definer).
    ffi.v8_ObjectTemplate_SetIndexedPropertyHandlerWithDefiner(
        instance_template,
        context_manager.windowIndexedPropertyGetter,
        context_manager.windowIndexedPropertySetter,
        context_manager.windowIndexedPropertyQuery,
        context_manager.windowIndexedPropertyDeleter,
        context_manager.windowIndexedPropertyEnumerator,
        context_manager.windowIndexedPropertyDefiner,
        null,
    );
    // Every Window realm's exposed constructs, once per isolate, as the
    // snapshot generator puts them on the snapshot's Window template.
    interface_bindings.installExposedConstructs(.Window, instance_template);
    return template;
}

/// What the access checks ask for `realm`'s WindowProxy and Locations: the
/// host's IsPlatformObjectSameOrigin and its host. Null for a realm made
/// without one (it is reached as a same-origin one is) or not made here.
pub const SameOriginCheck = struct {
    is_platform_object_same_origin: *const fn (host: ?*anyopaque, current: Context, object: *engine.Instance) bool,
    host: ?*anyopaque,
};

/// HTML 7.1.3.3 "check if an access between two browsing contexts should be
/// reported" [window_access_reporting]: script used `property` of `window`
/// - a Window this adapter made a realm for - which the binding of a
/// CrossOriginProperties(Window) member, the indexed or named getter or the
/// opener setter says before the member's steps (Chromium's
/// DOMWindow::ReportCoopAccess, which those bindings call: make_report_coop_access
/// in bind_gen/interface.py). The accessor is the incumbent realm, as
/// Chromium's IncumbentDOMWindow; a use from `window`'s own realm reports
/// nothing and asks no host. Runs no script.
pub fn reportWindowAccess(window: *engine.Instance, property: []const u8) void {
    // Chromium's DOMWindow::ReportCoopAccess returns at once for a window
    // with no CoopAccessMonitor ("Fast early return. Very likely true.",
    // dom_window.cc:882): a use of a Window of a Browser where no access can
    // be reported looks nothing up - no realm state, no incumbent realm
    // (runtime.BrowserScope.window_access_monitored, which
    // dom.coop_reporting.startMonitoring sets). A realm of no Browser (a unit
    // test's) is always asked.
    if (!windowAccessMonitored(window)) return;
    const state = stateOf(window.ctx) orelse return;
    const report = state.report_window_access orelse return;
    const accessor = incumbentRealm() orelse return;
    if (accessor == window.ctx) return;
    report(state.host, accessor, window, property);
}

/// Whether a use of `window` may be reported: false only while its realm's
/// Browser has not started its access monitoring. Two loads, no lookup.
pub fn windowAccessMonitored(window: *engine.Instance) bool {
    const scope = window.ctx.browser_scope orelse return true;
    return scope.window_access_monitored.load(.monotonic);
}

pub fn sameOriginCheckOf(realm: Context) ?SameOriginCheck {
    const state = stateOf(realm) orelse return null;
    return .{
        .is_platform_object_same_origin = state.is_platform_object_same_origin orelse return null,
        .host = state.host,
    };
}

/// `window`'s WindowProxy - its realm's global proxy - as an owned handle
/// (v8_Object_Dispose), when `window` is the Window behind it; null for a
/// Window whose proxy went on to a later realm, or one not made here.
pub fn windowProxyOf(window: *engine.Instance) ?*ffi.Object {
    const state = stateOf(window.ctx) orelse return null;
    if (state.window != window or state.window_proxy_handed_on) return null;
    const context = contextOf(window.ctx) orelse return null;
    return ffi.v8_Context_Global(context);
}

/// Bind `window` as `global`'s platform object, and give the global what a
/// Window's global has - a Window realm's, and a world realm's
/// (protocol_worlds.zig: the main realm's Window, bound to the world's
/// global). `global` is the caller's handle, released here on every path but
/// the one where the global's cache entry adopts it.
///
/// A step that cannot be made fails the binding - and the realm, whose
/// making undoes it: a realm with no realm record, or whose global is in no
/// wrapper cache, would break object identity later (another wrapper for the
/// Window, `globalThis !== window`) instead of failing now [ruling
/// rfail1-8]. Blink has no such realm: LocalWindowProxy::CreateContext
/// CHECKs the context it makes (chromium local_window_proxy.cc @876ff39ffe).
pub fn bindWindowToGlobal(
    isolate: *ffi.Isolate,
    context: *ffi.Context,
    realm: Context,
    global: *ffi.Object,
    window: *engine.Instance,
    allocator: std.mem.Allocator,
) error{ OutOfMemory, OperationFailed }!void {
    // The global IS the Window's wrapper - and its cache entry takes the
    // handle over, releasing it when the realm ends (removeContext). Not
    // taken (no cache, or a failure before it), it is released here.
    var adopted = false;
    defer if (!adopted) ffi.v8_Object_Dispose(global);

    // THE attach function (realm_global.attach): the Window in the global
    // proxy's field 0 and a GlobalAnchor on the proxy and its hidden global
    // object (Object::WrapGlobal) - Blink's SetupWindowPrototypeChain
    // (local_window_proxy.cc 405-449), here for a fresh context and a
    // restored one alike, as Blink's LocalWindowProxy::Initialize does.
    realm_global.attach(context, window);

    // Cross-origin checks ask the context manager for an accessor's Window,
    // and the realm's end tears it down through it.
    context_manager.setWindowForContext(context, window) catch return error.OperationFailed;

    // What Window's cached accessors read (lane docfast1, GitHub #556):
    // `window`, `self` and `frames` the global proxy, `document` undefined
    // until the Window's document is set (windowDocumentChanged; a world
    // realm's own wrapper of it once the world realm is made,
    // `refreshCachedDocument`). Set before the accessors are installed below:
    // V8 CHECKs that a cached accessor's private is there when it is read.
    // The context was just made around its global proxy, so the proxy is
    // attached to its global object; anything but `.set` fails the realm
    // rather than leave an accessor with no private.
    if (realm_global.setCachedWindowAttribute(context, realm_global.window_proxy_cache_key, @ptrCast(global)) != .set or
        realm_global.setCachedWindowAttribute(context, realm_global.window_document_cache_key, null) != .set)
        return error.OperationFailed;

    // The realm record - context, agent, global object: cross-realm errors,
    // the realm's intrinsics, and "the realm's global object" - made before
    // the global's cache entry, so that the realm answers for its Window
    // (`isRealmWindow`) from that entry's first moment.
    if (realm.realm == null) {
        const record = runtime.Realm.init(allocator, .{
            .engine_realm = @ptrCast(context),
            .agent = @ptrCast(isolate),
            .context_type = .window,
            .global_object = @ptrCast(window),
        }) catch return error.OutOfMemory;
        // The context's entry owns the record from here: the realm's end
        // frees it (context_manager.removeContextByKey).
        context_manager.setRealmForContext(context, record) catch {
            record.deinit();
            return error.OperationFailed;
        };
        // The realm's intrinsics (%TypeError%, %Object%, %Array%...), for
        // making objects and errors in this realm from another.
        _ = realm_v8.populateIntrinsics(record);
        realm.setRealm(record);
    }

    if (realm.getV8WrapperCacheStorage()) |storage| {
        const cache: *WrapperCache = @ptrCast(@alignCast(storage));
        _ = cache.set(window, global, isolate) catch return error.OutOfMemory;
        adopted = true;
    }

    // WebIDL 3.7.6/3.7.7, [Global]: Window's regular attributes and
    // operations - its mixins' included - are own properties of the global
    // object, and Window.prototype has none (members_on_global_object in
    // interface.zig). EventTarget's are NOT the global's: Window only
    // inherits them, from EventTarget.prototype up the chain (global ->
    // Window.prototype -> WindowProperties -> EventTarget.prototype), so
    // `self.addEventListener === EventTarget.prototype.addEventListener`.
    interface_bindings.Window.registerPropertiesAsOwnOnObject(isolate, context, global);
    interface_bindings.Window.registerMethodsAsOwnOnObject(isolate, context, global);
    // Its [SecureContext] ones, in a realm that is not a secure context
    // (WebIDL 3.3.13): cookieStore, caches, showOpenFilePicker...
    interface_bindings.Window.hideSecureContextMembers(isolate, context, global);

    // HTML 7.3.3, named access on the Window: WindowProperties on the chain,
    // wrapped with the realm's anchor (Blink SetupWindowPrototypeChain 434-437).
    _ = window_properties.insertIntoPrototypeChain(isolate, context);

    // A Window that has its document already - set before its global was
    // bound, which windowDocumentChanged could not follow (the realm did not
    // answer for its Window yet) - is read from here: its cached `document`
    // points at it now. A Window with none reads undefined until
    // Window.setDocument. The main world's only: a world realm's is pointed
    // once the world realm is registered (protocol_worlds.makeWorldRealm),
    // when its world can wrap it. Wrapping for the world here, before that,
    // asked wrapperRealm for a world realm the world did not have yet, which
    // made it again, and bound it again - a recursion without end (every
    // isolated world's first realm crashed: tests/devtools, lane docfast1).
    if (realm.getRealm() != null and @import("protocol_worlds.zig").worldOfContext(context) == engine.main_world)
        _ = refreshCachedDocument(realm, window);

    // `self` and `frames`, like `window`, are own ACCESSORS of the global,
    // registered above (HTML 7.2.2: "[Replaceable] readonly attribute
    // WindowProxy self"; Chrome, Firefox and Safari expose a getter and a
    // setter - html/browsers/the-window-object/window-properties.https.html):
    // their getters answer the global this value (answerWindowGetter), so
    // `self === globalThis` still holds, and a detached frame's still answer.
}

/// engine.windowDocumentChanged: `window`'s associated Document changed
/// (Window.setDocument). Each realm of the Window - its own, and each of its
/// isolated worlds' - reads its `document` from its global (lane docfast1,
/// GitHub #556: a cached accessor, as Blink's LocalWindowProxy::
/// UpdateDocumentProperty keeps [CachedAccessor=kWindowDocument]): each is
/// pointed at the Document's wrapper in that realm. A Window no engine realm
/// is bound to (a test's own) has nothing to point.
pub fn windowDocumentChanged(window: *engine.Instance) Error!void {
    if (!isRealmWindow(window)) return;
    // The Window's agent current for the calls: on a thread with a second
    // agent the current isolate may be the other one ([ruling bfh1-4]) -
    // Window.setDocument runs inside a host step, outside any entry.
    const agent_entry = AgentEntry.of(window.ctx);
    defer agent_entry.leave();
    const main = window.ctx;
    // A realm whose wrapper could not be made is marked: the next entry into
    // it tries again (`refreshStaleDocument`), so the Window answers script
    // with its document once memory is back.
    var ok = refreshCachedDocument(main, window);
    var worlds: [16]Context = undefined;
    const count = @import("protocol_worlds.zig").worldRealmsOf(main, &worlds);
    if (count > worlds.len) {
        // More worlds than the buffer: a list of them all.
        const all = window.ctx.allocator.alloc(Context, count) catch {
            // None of them pointed: each is marked to try again.
            for (worlds) |world_realm| markDocumentCacheStale(world_realm);
            return error.OutOfMemory;
        };
        defer window.ctx.allocator.free(all);
        const listed = @import("protocol_worlds.zig").worldRealmsOf(main, all);
        for (all[0..@min(listed, all.len)]) |world_realm| {
            if (!refreshCachedDocument(world_realm, window)) ok = false;
        }
    } else for (worlds[0..count]) |world_realm| {
        if (!refreshCachedDocument(world_realm, window)) ok = false;
    }
    if (!ok) return error.OutOfMemory;
}

/// The wrapper cache of `realm`, an adapter realm's own; null for a realm
/// that has none.
fn wrapperCacheOf(realm: Context) ?*WrapperCache {
    const storage = realm.getV8WrapperCacheStorage() orelse return null;
    return @ptrCast(@alignCast(storage));
}

/// `realm`'s cached `document` could not be pointed: its agent's next entry
/// into any of its realms tries again (`refreshStaleDocuments`).
fn markDocumentCacheStale(realm: Context) void {
    const cache = wrapperCacheOf(realm) orelse return;
    if (cache.document_cache_stale != null) return;
    const agent = realm.agent orelse return;
    const record = protocol_agents.callbackRecordOf(@ptrCast(@alignCast(agent))) orelse return;
    record.stale_document_caches += 1;
    cache.document_cache_stale = &record.stale_document_caches;
}

fn clearDocumentCacheStale(realm: Context) void {
    const cache = wrapperCacheOf(realm) orelse return;
    if (cache.document_cache_stale) |count| count.* -|= 1;
    cache.document_cache_stale = null;
}

/// realm_entry.enter, while `record`'s agent has a realm whose cached
/// `document` is stale (AgentRecord.stale_document_caches above 0 - three
/// loads on every entry otherwise): each such realm - a Window realm or a
/// world realm of one - pointed at its Window's Document again, now that
/// memory may be back. Any entry tries, not only one into the stale realm: a
/// parent reads its frame's `w.document` in its own realm.
pub fn refreshStaleDocuments(record: *protocol_agents.AgentRecord) void {
    var it = record.window_realms.iterator();
    while (it.next()) |kv| {
        const main = kv.key_ptr.*;
        refreshStaleDocument(main);
        var worlds: [16]Context = undefined;
        const count = @import("protocol_worlds.zig").worldRealmsOf(main, &worlds);
        for (worlds[0..@min(count, worlds.len)]) |world_realm| refreshStaleDocument(world_realm);
        if (record.stale_document_caches == 0) return;
    }
}

/// `realm`'s stale cached `document`, if it is stale, pointed again: cleared
/// first - an entry the refresh itself makes (a wrap) finds it clear - and
/// marked again by a refresh that fails.
fn refreshStaleDocument(realm: Context) void {
    const cache = wrapperCacheOf(realm) orelse return;
    if (cache.document_cache_stale == null) return;
    clearDocumentCacheStale(realm);
    const realm_record = realm.getRealm() orelse return;
    if (!realm_record.isWindow()) return;
    const global = realm_record.global_object orelse return;
    const window: *engine.Instance = @ptrCast(@alignCast(global));
    _ = refreshCachedDocument(realm, window);
}

/// Point `realm`'s cached `document` (realm_global.window_document_cache_key)
/// at `window`'s associated Document's wrapper in `realm` - its own world's -
/// or undefined while the Window has none. False when the wrapper could not
/// be made: the realm reads the Document it read before until its next entry,
/// which tries again (WrapperCache.document_cache_stale).
///
/// A realm whose global proxy a navigation handed on, or detached, has
/// nothing to point: no path reaches its global object any more, which keeps
/// the document it last read, and a write through the proxy would land on the
/// next realm's global (realm_global.setCachedWindowAttribute). True, with no
/// wrapper made and nothing left to try again.
pub fn refreshCachedDocument(realm: Context, window: *engine.Instance) bool {
    const context: *ffi.Context = @ptrCast(@alignCast(realm.engine_ctx orelse return true));
    if (!realm_global.globalIsAttached(context)) {
        clearDocumentCacheStale(realm);
        return true;
    }
    const isolate = ffi.v8_Isolate_GetCurrent() orelse return false;
    const document = @import("interfaces").Window.get_document(window) catch null;
    const wrapper: ?*ffi.Value = if (document) |doc|
        (conversions.instanceToV8InWorld(isolate, doc, @import("protocol_worlds.zig").worldOfContext(context)) catch {
            markDocumentCacheStale(realm);
            return false;
        })
    else
        null;
    // An undefined the conversion made is ours. For a Document it is a wrap
    // that failed some other way than OutOfMemory (an anchor or a record that
    // could not be made - memory still, by another name; no wrapper cache
    // for the realm yet): the cached value stays as it was and the realm is
    // marked, so its agent's next entry tries again.
    const made_undefined = if (wrapper) |w| ffi.v8_Value_IsUndefined(w) else false;
    defer if (made_undefined) ffi.v8_Value_Dispose(wrapper.?);
    if (made_undefined) {
        markDocumentCacheStale(realm);
        return false;
    }
    switch (realm_global.setCachedWindowAttribute(context, realm_global.window_document_cache_key, wrapper)) {
        .set, .not_attached => {
            clearDocumentCacheStale(realm);
            return true;
        },
        .failed => {
            markDocumentCacheStale(realm);
            return false;
        },
    }
}

/// A Window realm whose end is under way: a stack, one node per `endRealm`
/// frame, innermost first, kept on the realm's agent's record
/// (protocol_agents.AgentRecord.ending_window_realms). It was a
/// `threadlocal`; a realm's end, and any end it reaches again, runs on its
/// agent's thread, in that agent.
pub const EndingRealm = struct {
    realm: Context,
    next: ?*const EndingRealm,
};

/// The stack of `realm`'s agent's Window realms whose end is under way - its
/// agent's own, found while the agent ends too; null for a realm of no agent
/// createAgent made, which is no Window realm.
fn endingRealmsOf(realm: Context) ?*?*const EndingRealm {
    const agent = realm.agent orelse return null;
    return protocol_agents.endingWindowRealmsOf(@ptrCast(@alignCast(agent)));
}

fn isEnding(ending_realms: ?*const EndingRealm, realm: Context) bool {
    var node = ending_realms;
    while (node) |n| : (node = n.next) {
        if (n.realm == realm) return true;
    }
    return false;
}

/// The end of a Window realm (Blink's LocalWindowProxy::DisposeContext order),
/// as `how` says (engine.WindowRealmEnd).
///
/// A frame's realm, or a popup's, does not end here when script may still
/// reach it:
/// - its navigable was destroyed (`.navigable_destroyed`): HTML keeps its
///   Window - `closed` answers true, and `document` its document - for as
///   long as script holds its WindowProxy;
/// - a navigation replaced its document and its WindowProxy went on to the
///   new realm (`.global_detached`, `window_proxy_handed_on`): HTML unloads
///   and destroys the old document, and the old Window and its realm live on
///   for as long as script reaches anything of them - the old document, a
///   node, a function. Ending it here, as Crane once did when its iframe
///   went, kept every realm a navigation replaced until then: 200
///   navigations of one iframe kept 200 contexts (crane/td-frame-navigation-
///   churn.html), and html/webappapis/scripting/events/compile-event-handler-
///   settings-objects.html, which renavigates its iframe in a loop, ran V8
///   out of memory.
/// Each is detached (`detach`), and ends once the collector takes it, or
/// with its page, whichever comes first (`endRealm`) - a popup's, having no
/// page, when the collector takes it or when its host ends it again (its
/// Browser's end). No realm's end ends a popup's realm: it is no realm's
/// child.
pub fn destroyWindowRealm(realm: Context, how: engine.WindowRealmEnd) void {
    // Its agent current for the end's engine calls (`AgentEntry`).
    const agent_entry = AgentEntry.of(realm);
    defer agent_entry.leave();
    if (stateOf(realm)) |state| {
        if ((state.parent != null or state.auxiliary) and state.detached == null) switch (how) {
            .navigable_destroyed => return detach(realm, state),
            .global_detached => if (state.window_proxy_handed_on) return detach(realm, state),
        };
    }
    endRealm(realm, how);
}

/// A realm's agent entered for its detach or end when it is not the thread's
/// current isolate, and left after. A Browser's agent is its thread's,
/// current for the agent's life (protocol_agents createAgent); an agent made
/// while another was current on its thread - a test's second agent - is
/// entered per call, as every call into its realms enters it
/// (protocol_support enter). Until every Window realm was entered per call
/// (lane bfh1), the first page's realm of such an agent kept its isolate
/// entered for the realm's life, and the realm's end found it current; its
/// tabs', frames' and popups' ends ran their engine calls under the thread's
/// other isolate.
const AgentEntry = struct {
    isolate: ?*ffi.Isolate = null,

    fn of(realm: Context) AgentEntry {
        const agent = realm.agent orelse return .{};
        const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
        if (ffi.v8_Isolate_GetCurrent() == isolate) return .{};
        ffi.v8_Isolate_Enter(isolate);
        return .{ .isolate = isolate };
    }

    fn leave(self: AgentEntry) void {
        if (self.isolate) |isolate| ffi.v8_Isolate_Exit(isolate);
    }
};

/// engine.detachWindowRealm: HTML "destroy a child navigable" for `realm`, a
/// realm whose navigable was destroyed - detached (`detach`) when it is still
/// attached, and left alone when it is detached already or has ended. A
/// navigable is destroyed twice over: its container removed and then its
/// container's document destroyed by a navigation (this realm detached by
/// its parent's `detach` first), or a navigation that destroys a document
/// whose <iframe> elements the collector frees later - whose teardown ended
/// their navigables' realms with `destroyWindowRealm`, whose call on a
/// detached realm ends it: a Window that script still held through its
/// WindowProxy was freed when the collector chose, and the next member call
/// threw "Illegal invocation" (lane flk4: event-listeners.window.js, 1 run
/// in 11). HTML keeps the Window for as long as a WindowProxy for it is
/// held; Chrome 157, Firefox 159 and Safari 27 answer through such a proxy
/// after collections (tmp/probes/flk4-navwin, 2026-11-22). A detached realm
/// ends once the collector takes it, or with its page (`endRealm`).
pub fn detachWindowRealm(realm: Context) void {
    // Ended (its state gone with it), or not a Window realm of this adapter:
    // nothing is left to detach.
    const state = stateOf(realm) orelse return;
    if (state.detached != null) return;
    destroyWindowRealm(realm, .navigable_destroyed);
}

/// HTML "destroy a child navigable" - or "destroy a document" for a document
/// a navigation replaced - for the realm: script activity stops - its timers
/// and animation frames, the callbacks its script registered, its tasks
/// (`isDetached`) - and Crane keeps NO strong handle into its context.
/// The wrapper cache keeps from the global object what it held strongly
/// (WrapperCache.detach); the realm's intrinsics and its context handle go
/// weak. The Window, its Document and the wrapper cache stay: script that
/// holds the WindowProxy keeps reaching them, as in Blink, where
/// LocalWindowProxy::DisposeContext(kFrameIsDetached) disposes per-context
/// data and leaves the global attached, and the LocalDOMWindow lives as long
/// as its wrapper. When the collector takes the context, `realmCollected`
/// queues the rest of the end - never run inside the collector.
///
/// Its frames' navigables are destroyed with it: each is detached too, and
/// stays in this realm's children, so whichever end comes first ends them.
fn detach(realm: Context, state: *WindowRealmState) void {
    const stack = endingRealmsOf(realm);
    if (stack) |top| if (isEnding(top.*, realm)) return;
    const ending: EndingRealm = .{ .realm = realm, .next = if (stack) |top| top.* else null };
    if (stack) |top| top.* = &ending;
    defer if (stack) |top| {
        top.* = ending.next;
    };

    // Its world realms end now (protocol_worlds.zig): Blink disposes every
    // world's context of a frame at its navigation or removal
    // (WindowProxyManager::ClearForNavigation, ClearForClose), and no world
    // realm is made for a detached realm.
    @import("protocol_worlds.zig").destroyWorldRealms(realm);

    // A child already detached - its iframe was removed before this realm's
    // document went - is left as it is: it ends when the collector takes it,
    // or with its page, like this one. Ending it here freed a Window script
    // may still reach, and took it off this list mid-walk (removeChild's
    // swapRemove leaves the vacated slot undefined): the walk read that slot
    // as a realm, 0xaaaa... (joint-session-history-only-fully-active.html,
    // srcdoc-history-entries.html). Backwards, so that a child that does end
    // (its detach failed) moves only an already-visited child into its slot.
    var i = state.children.items.len;
    while (i > 0) {
        i -= 1;
        if (i >= state.children.items.len) continue;
        const child = state.children.items[i];
        if (stateOf(child)) |child_state| {
            if (child_state.detached != null) continue;
        }
        destroyWindowRealm(child, .navigable_destroyed);
    }

    const context = contextOf(realm) orelse return;
    const key = context_manager.keyOf(context) orelse return;
    // How the realm ends if it cannot be detached: as before - a replaced
    // realm's proxy is already another realm's.
    const end_now: engine.WindowRealmEnd = if (state.window_proxy_handed_on) .global_detached else .navigable_destroyed;
    // What keeps the realm's objects from now on: its retained store, which
    // its global object keeps through its GlobalAnchor. Gone already (a
    // replaced realm's global, collected), nothing reaches the realm.
    const global = realm_global.retainedStore(realm) orelse {
        if (stack) |top| top.* = ending.next;
        return endRealm(realm, end_now);
    };
    defer ffi.v8_Global_Dispose(global);
    const record = state.allocator.create(Detached) catch {
        // No record to end it by later: end it now, as before.
        if (stack) |top| top.* = ending.next;
        return endRealm(realm, end_now);
    };
    record.* = .{ .allocator = state.allocator, .realm = realm, .context = context, .key = key };

    // 1. Script activity stops: the window operations (timers, animation
    // frames) - the window's own, through which a realm with a parent (a
    // frame, or a top-level predecessor, whose parent is the realm that
    // replaced it) or a popup's gives up its timers before they are
    // forgotten; a page's own realm ended them with its page. (The callbacks
    // its script registered are kept values, each realm-tagged when it was
    // kept: step 2's detach weakens them.)
    if (state.parent != null or state.auxiliary) page_realm.frameWindowDestroyed(realm);
    page_realm.endWindowOperations(realm);

    // 2. No strong handle into the context is left: what the wrapper cache
    // held strongly is kept from the retained store now, and the intrinsics
    // and the context handle are weak.
    if (realm.getV8WrapperCacheStorage()) |storage| {
        const cache: *WrapperCache = @ptrCast(@alignCast(storage));
        cache.detach(global);
    }
    if (realm.realm) |record_of_realm| realm_v8.weakenIntrinsics(record_of_realm);
    // Its module scripts' records: a module keeps its environment, and so
    // its native context (protocol_modules.weakenRealmRecords; lane rc10).
    @import("protocol_modules.zig").weakenRealmRecords(state.isolate, realm);
    // The callbacks this realm's objects store - its targets' listeners and
    // event handlers, whatever realm their functions are of - are kept from
    // the retained store too: a listener a parent registered on a frame's
    // object, closing over the frame, would otherwise keep it forever. Blink
    // traces each listener from its target.
    _ = ffi.v8_Object_WeakenTaggedHandles(global, key, retained_key.ptr, retained_key.len);
    // The context is disposed, in Blink's sense, now: V8 is told while it is
    // alive, before its handle goes weak.
    notifyContextDisposed(state.isolate, context, state);
    ffi.v8_Context_SetWeak(context, record, realmCollected);
    state.detached = record;
    // A navigation gave a MAIN frame's navigable a new Window - this realm's
    // WindowProxy went on to it, so the frame is reused (Blink's
    // WindowProxy::kFrameWillBeReused): the agent's next engine-task step
    // collects the page that was left if it left much
    // (navigation_collection.zig). Not a frame's realm, and not a realm
    // whose navigable is gone - a closed page's ends in `endRealm`, a
    // destroyed navigable's has handed nothing on.
    if (state.top_level and state.window_proxy_handed_on) protocol_agents.oweNavigationCollection(state.isolate);
}

/// Tell V8 a Window realm's context is disposed, and whether it had
/// dependants, as Blink does from LocalWindowProxy::DisposeContext
/// (V8GCForContextDispose::NotifyContextDisposed, bindings/core/v8/
/// v8_gc_for_context_dispose.cc: `is_main_frame ? kNoDependants :
/// kSomeDependants`): a page's top-level realm has none - V8 takes its
/// allocation limits back to their initial values, tells its memory reducer
/// and aborts the context's WebAssembly compilations - and a child
/// navigable's has some, its page living on - V8 runs a young collection by
/// task. A realm with no state is told as a child's, which resets nothing.
/// The context is entered for the call (ffi.v8_Isolate_
/// ContextDisposedNotification): V8 takes the current context for the
/// disposed one. Neither collects here: that a page's memory comes back when
/// it goes is the host's memory-pressure notice (Browser,
/// engine.notifyMemoryPressure).
fn notifyContextDisposed(isolate: *ffi.Isolate, context: *ffi.Context, state: ?*WindowRealmState) void {
    const has_dependants = if (state) |s| !s.top_level else true;
    ffi.v8_Isolate_ContextDisposedNotification(isolate, context, has_dependants);
}

/// The collector took a detached realm's context (its weak handle's first
/// pass: no engine call may be made). Nothing may enter the realm from now
/// on, and the rest of its end runs from a task.
fn realmCollected(data: ?*anyopaque, _: usize) callconv(.c) void {
    const record: *Detached = @ptrCast(@alignCast(data orelse return));
    // Every liveness test reads "ended" from here.
    record.realm.engine_ctx = null;
    record.realm.engine_gone = true;
    if (record.realm.realm) |r| r.engine_realm = null;
    // And its wrapper cache keeps what the collector took with the realm
    // until the realm's end (WrapperCache.realm_collected says why).
    if (record.realm.getV8WrapperCacheStorage()) |storage| {
        const cache: *WrapperCache = @ptrCast(@alignCast(storage));
        cache.realm_collected = true;
    }
    if (record.ended) return;
    // Its page's event loop. With none, the page's end ends it.
    const loop = record.realm.getOptionalEventLoop() orelse return;
    record.task_queued = true;
    loop.queueTask(.{ .callback = endCollectedRealm, .context = record, .drop = dropCollectedRealm, .source = .internal });
}

fn endCollectedRealm(data: ?*anyopaque) void {
    const record: *Detached = @ptrCast(@alignCast(data orelse return));
    record.task_queued = false;
    if (record.ended) return record.destroy();
    // A task of its page's loop, outside any call: its agent current for
    // the end (`AgentEntry`).
    const agent_entry = AgentEntry.of(record.realm);
    defer agent_entry.leave();
    // The collector took this realm because nothing reaches it - which says
    // nothing of its children: a realm it holds (a predecessor E1 hung under
    // it, a frame detached with its document) may still be reached by script
    // elsewhere, and ends with its page, or when the collector takes it in
    // turn - never with a realm that merely held it. So its children pass to
    // its parent first (lane rep1 b2: page A's realm, under page B's, ended
    // when B's was collected while a popup still held a function of A, whose
    // sessionStorage then read through a severed Window - SecurityError).
    passChildrenToParent(record.realm);
    // Ends the realm, and frees the record.
    endRealm(record.realm, .navigable_destroyed);
}

/// `realm`'s children become its parent's, in order - each ends with the
/// parent from now on, or when the collector takes it. With no parent (a
/// top-level realm), or out of memory, they stay and end with `realm`.
fn passChildrenToParent(realm: Context) void {
    const realms = realmsOf(realm) orelse return;
    const state = realms.get(realm) orelse return;
    const parent = state.parent orelse return;
    const parent_state = realms.get(parent) orelse return;
    parent_state.children.ensureUnusedCapacity(parent_state.allocator, state.children.items.len) catch return;
    for (state.children.items) |child| {
        parent_state.children.appendAssumeCapacity(child);
        if (realms.get(child)) |child_state| child_state.parent = parent;
    }
    state.children.clearRetainingCapacity();
}

fn dropCollectedRealm(data: ?*anyopaque) void {
    const record: *Detached = @ptrCast(@alignCast(data orelse return));
    record.task_queued = false;
    // Not ended yet: its page's end, still to come, ends it and frees this.
    if (record.ended) record.destroy();
}

/// A context handle that still reaches its context.
fn isLive(context: *ffi.Context) bool {
    return !ffi.v8_Global_IsEmpty(@ptrCast(context));
}

/// The context a realm's end enters for itself (`enterForEnd`). Every Window
/// realm is entered per call (`createWindowRealm`), so one can end outside
/// any call into it: its host closes the tab or navigates the page, the
/// back/forward cache evicts it, the collector's queue ends it. No context
/// is entered then, and the end runs in its own: Blink's
/// LocalWindowProxy::DisposeContext runs under a ScriptState::Scope on the
/// context it disposes (local_window_proxy.cc). Its agent's isolate is
/// current already: the agent's thread keeps it entered for the agent's life
/// (protocol_agents createAgent; lane tpg - before that, such an end read a
/// null isolate in its first HandleScope, SIGSEGV at 0x228, in
/// cdph_host_realm_entry_test and cdph_host_tabs_test).
const EndEntry = struct {
    /// The context this entry entered, if any: exited at the end's step 3
    /// (`exitContext`), or here, by an end that returned before it.
    context: ?*ffi.Context = null,

    /// Exit the context this entry entered, if it is still entered.
    fn exitContext(self: *EndEntry) void {
        const context = self.context orelse return;
        self.context = null;
        ffi.v8_Context_Exit(context);
    }

    fn leave(self: *EndEntry) void {
        self.exitContext();
    }
};

/// Enter `realm`'s context for its end when its agent is current and no
/// context is entered at all - an end outside any call. A realm whose end
/// runs inside an entered context (a frame's inside its parent's script) is
/// left as it was.
fn enterForEnd(realm: Context, state: ?*WindowRealmState) EndEntry {
    const s = state orelse return .{};
    if (ffi.v8_Isolate_GetCurrent() != s.isolate) return .{};
    if (ffi.v8_Isolate_GetEnteredOrMicrotaskContext(s.isolate)) |entered| {
        ffi.v8_Context_Dispose(entered);
        return .{};
    }
    // A detached realm's context is its record's handle - weak, and empty
    // once collected; entered, the collector cannot take it before the end
    // releases it.
    const context: *ffi.Context = if (s.detached) |d| d.context else contextOf(realm) orelse return .{};
    if (!isLive(context)) return .{};
    ffi.v8_Context_Enter(context);
    return .{ .context = context };
}

/// The end of a Window realm: its frames' realms first, then the Window,
/// its document and its wrapper cache (the context manager), then the
/// context. A detached realm (`detach`) ends here when the collector took it
/// or when its page ends, whichever is first; it keeps its global attached.
fn endRealm(realm: Context, how: engine.WindowRealmEnd) void {
    // A realm ends once, and its end can reach itself: the context manager's
    // teardown frees what the realm's wrapper cache holds, and a removed
    // iframe element wrapped only here (`frames[0].frameElement`) takes its
    // integration with it - whose cleanup is this realm's end. The inner call
    // does nothing; the outer one finishes. Blink's
    // LocalWindowProxy::DisposeContext likewise returns unless its lifecycle
    // is still kContextIsInitialized.
    const stack = endingRealmsOf(realm);
    if (stack) |top| if (isEnding(top.*, realm)) return;
    const ending: EndingRealm = .{ .realm = realm, .next = if (stack) |top| top.* else null };
    if (stack) |top| top.* = &ending;
    defer if (stack) |top| {
        top.* = ending.next;
    };

    // The end runs inside its context when it runs outside any call
    // (`enterForEnd`): every realm is entered per call, and may end with no
    // context entered. Left last - after its step 3, or on an early return.
    var end_entry = enterForEnd(realm, stateOf(realm));
    defer end_entry.leave();

    // Its world realms end before it (protocol_worlds.zig): each one's
    // global wraps this realm's Window, which the context manager frees below.
    @import("protocol_worlds.zig").destroyWorldRealms(realm);

    // Its frames' realms that are still alive end first, the same way: a
    // removed frame's frames are destroyed navigables too.
    const realms = realmsOf(realm);
    if (stateOf(realm)) |s| {
        while (s.children.pop()) |child| endRealm(child, how);
        s.children.deinit(s.allocator);
    }
    const state = if (realms) |r| (if (r.fetchRemove(realm)) |kv| kv.value else null) else null;
    const detached: ?*Detached = if (state) |s| s.detached else null;
    defer if (state) |s| s.allocator.destroy(s);
    // [window_agent_microtask_queues] Its window agent loses a realm; the
    // queue goes once a checkpoint finds it done.
    if (state) |s| if (s.window_agent) |queue| protocol_agents.releaseWindowAgentQueue(queue);
    if (state) |s| if (s.parent) |parent| {
        if (realms.?.get(parent)) |ps| removeChild(ps, realm);
    };
    // A detached realm's context is its record's handle - `engine_ctx` reads
    // null once the collector took it.
    const context: *ffi.Context = if (detached) |d| d.context else contextOf(realm) orelse return;
    // The record outlives this call only for a task still queued to end it.
    defer if (detached) |d| {
        if (d.task_queued) d.ended = true else d.destroy();
    };
    const key = if (detached) |d| d.key else context_manager.keyOf(context) orelse return;
    const isolate: *ffi.Isolate = if (state) |s| s.isolate else @ptrCast(@alignCast(ffi.v8_Isolate_GetCurrent() orelse return));

    // The realm's window operations end with it: a frame's window, or a
    // popup's, gives up its timers through them first - they are its own
    // until then (a detached realm did both at its detach).
    if (detached == null) {
        if (state) |s| if (s.parent != null or s.auxiliary) page_realm.frameWindowDestroyed(realm);
        page_realm.endWindowOperations(realm);
    }

    // The callbacks this realm's objects store - its nodes' event handlers,
    // tagged with its key (protocol_callbacks.tagWithCurrentRealm) - are kept
    // from its retained store and made weak, as `detach` makes them: since
    // refcount step 7b a realm's end frees none of its nodes whatever their
    // counts, so a handler kept strongly would keep its closure's context,
    // and through it the realm's global, its wrappers and its whole DOM, for
    // ever (an element's `onload` closing over the element). A handler of an
    // ended realm never runs again (HTML "check if we can run script"); Blink
    // traces its listeners from their targets and WebKit's JSEventListener
    // holds its function weakly, so neither roots a page's context with them.
    // A detached realm's were weakened at its detach. Before the global's
    // anchor is cleared below: the retained store is the anchor's.
    if (detached == null and isLive(context)) {
        if (realm_global.retainedStore(realm)) |global| {
            defer ffi.v8_Global_Dispose(global);
            _ = ffi.v8_Object_WeakenTaggedHandles(global, key, retained_key.ptr, retained_key.len);
        }
    }
    // Its module scripts' records go weak for the same reason (a detached
    // realm's went at its detach): a record keeps its module's environment,
    // a module scope that names a node keeps the node's document, and the
    // document's module map kept the record - a top-level page a navigation
    // ended, whose realm is no realm's child and is never detached, stayed
    // with its whole heap (lane rc10: cross-piping2 and the ReadableStream
    // cross-realm crashtests' opener pages).
    if (detached == null) @import("protocol_modules.zig").weakenRealmRecords(isolate, realm);

    // Every engine object that still names the Window loses it BEFORE the
    // context manager frees it (lane winslot1, E1/E2; Blink's DisposeContext
    // clears the global's native info, V8DOMWrapper::ClearNativeInfo, before
    // DetachGlobalObject): the WindowProxy's field 0 while it still names this
    // Window - a proxy handed on names the later realm's, and keeps it - and
    // this realm's GlobalAnchor, which the hidden global object and the
    // WindowProperties object are wrapped with (realm_global.clearInstance;
    // the context manager clears the anchor again, by key, for a context the
    // collector took). A realm ended with .global_detached and no hand-on - a
    // top-level page, a retired frame realm - used to keep the Window there,
    // and a getter of Window.prototype called on the detached proxy unwrapped
    // it.
    if (state) |s| if (s.window) |window| {
        if (isLive(context)) realm_global.clearInstance(context, window);
    };

    // 1. The context manager first: it tears down the Window, its document and
    // its frames, and retires the realm - which from here on has no engine
    // context, and may only be compared.
    context_manager.removeContextByKey(key);
    // 2. The context and its global proxy - the WindowProxy, which outlives
    // them - unless the collector took them already. A realm whose proxy went
    // on has nothing left to detach or sever through its context: the proxy
    // is a later realm's (its own global object was severed above).
    const handed_on = if (state) |s| s.window_proxy_handed_on else false;
    if (isLive(context) and !(detached != null and handed_on)) switch (if (detached != null) .navigable_destroyed else how) {
        // Break the link, unless a later realm already took the proxy over.
        .global_detached => if (state == null or !state.?.window_proxy_handed_on) ffi.v8_Context_DetachGlobal(context),
        // Blink's DisposeContext(kFrameIsDetached) leaves the global
        // attached: script that holds a removed frame's WindowProxy still
        // reads its own properties - `self`, `frames`, `globalThis` - and
        // `window` (self-et-al.window.js). The global outlives the Window the
        // context manager just freed - its page ended first - so it was
        // severed from it before (above): a member that needs the Window
        // finds none and throws a TypeError, rather than reading freed memory.
        .navigable_destroyed => {},
    };
    // 3. Exit the context entered for the end (`enterForEnd`), if it was:
    // nothing entered since is left entered. No realm is entered for its life
    // (`createWindowRealm`), so there is no other entry of the realm's to
    // exit - and none to exit out of the order V8 allows.
    end_entry.exitContext();
    // 4. Tell V8 the context is disposed (`notifyContextDisposed`) - unless
    // the realm was detached, when V8 was told then, at the moment Blink
    // tells it (the navigation, the frame's removal), or the collector took
    // the context, which V8 did itself. Never from a detached realm's later
    // end: that runs from the collector's queue, with another page's context
    // entered. Then release the handle - a detached realm's weak arm with it.
    if (detached == null and isLive(context)) notifyContextDisposed(isolate, context, state);
    ffi.v8_Context_Dispose(context);
    // 5. The Window's storage goes back to its Browser's slab: its teardown
    // ran (step 1, which marks it), every engine object that named it was
    // severed (above) and its realm's sweep is over - now, or, when this
    // end runs inside another realm's teardown, after that teardown's last
    // phase (runtime.gc.releaseSevered). Only once every holder that can
    // outlive the realm reads it through a generation check
    // (runtime.window_holders.reusable); until then it stays issued, as it
    // always was, until its Browser ends.
    if (runtime.window_holders.reusable) if (state) |s| if (s.window) |window| {
        runtime.gc.releaseSevered(window, s.window_generation);
    };
}

// ============================================================================
// entryRealm / incumbentRealm / functionRealm
// ============================================================================

/// HTML 8.1.3.3.1: the entry realm is the realm of the most recently pushed
/// realm execution context - V8's entered context (Context::Enter, which
/// "prepare to run script" performs), or a running microtask's.
pub fn entryRealm() ?Context {
    const isolate = ffi.v8_Isolate_GetCurrent() orelse return null;
    return realmOfOwnedContext(ffi.v8_Isolate_GetEnteredOrMicrotaskContext(isolate));
}

/// HTML 8.1.3.3.2: the incumbent realm - the topmost script-having execution
/// context's realm, or the backup incumbent settings object's when that
/// context is being skipped or there is none. V8's GetIncumbentContext is
/// those steps, with Context::BackupIncumbentScope as the backup stack
/// ("prepare to run a callback" pushes one).
pub fn incumbentRealm() ?Context {
    const isolate = ffi.v8_Isolate_GetCurrent() orelse return null;
    return realmOfOwnedContext(ffi.v8_Isolate_GetIncumbentContext(isolate));
}

/// ECMAScript GetFunctionRealm(`value`): its [[Realm]], through bound
/// functions and proxies. Null for a value that is no object, one whose realm
/// the context manager does not host, and at a revoked proxy (where the spec
/// throws a TypeError: the caller answers it). Deviation, as V8's own walk
/// makes it: an object that is no function answers its creation context
/// (a platform object: its relevant realm) where step 5 says the current
/// realm.
pub fn functionRealm(value: JSValue) ?Context {
    const handle: *ffi.Value = switch (value) {
        .handle => |h| @ptrCast(@alignCast(h.ptr)),
        .instance => |instance| return instance.ctx,
        else => return null,
    };
    var revoked = false;
    return realmOfOwnedContext(ffi.v8_Value_GetFunctionRealm(handle, &revoked));
}

// ============================================================================
// A global object's built-in functions
// ============================================================================

/// The engine protocol's globalBuiltinFunction: ECMAScript
/// CreateBuiltinFunction(steps, length, name, « », realm) for a function
/// `realm`'s global object is associated with (Streams 7.2.2 and 7.3.2, the
/// byte length and count queuing strategy size functions), made on the
/// first call for `key` and the same function on every later one.
///
/// Blink's GetCachedSizeFunction (core/streams/queuing_strategy_common.cc):
/// the function is kept under a private symbol by the realm's global - an
/// edge the collector traces from the global, never a root - so a realm
/// whose navigable is gone is still collected with it. Kept on the realm's
/// RETAINED STORE (realm_global.retainedStore), which the realm's own global
/// object keeps through its GlobalAnchor - not on the global PROXY: a
/// private symbol set through `context->Global()` lands on the global object
/// the proxy is attached to NOW (LookupIterator::GetStoreTarget), so once a
/// navigation handed the WindowProxy on, the old realm read and stored the
/// NEW realm's slot - its strategies answered the new realm's function, and
/// a function the old realm made first became the new realm's
/// (streams/queuing-strategies-size-function-navigation.window.js, 0/24;
/// Firefox and Safari 24/24, Chrome 6/24). The store is the realm's own after
/// a hand-on too (the context's entry keeps the anchor it was attached
/// with). With no store - no anchor, or its global object gone - the realm's
/// function is made anew on each call: nothing could keep it but a root.
/// Function::New with ConstructorBehavior::kThrow
/// (v8_Function_NewWithData): no [[Construct]] and no "prototype", and not
/// cached in the context's template instantiation cache. OWNED: a hold of
/// the function.
pub fn globalBuiltinFunction(realm: Context, key: []const u8, function_name: []const u8, length: u32, function: *const engine.BuiltinFunction) Error!engine.Owned {
    const entered = try support.enter(realm);
    defer entered.leave();
    const isolate = entered.isolate;
    // The realm's retained store: what its own global object keeps.
    const store = realm_global.retainedStore(realm);
    defer if (store) |held| ffi.v8_Global_Dispose(held);
    const holder: ?*ffi.Object = if (store) |held| @ptrCast(held) else null;
    // The function made for `key` before: the global object keeps it.
    if (holder) |h| {
        if (ffi.v8_Object_GetPrivateRef(h, key.ptr, @intCast(key.len))) |made| return support.owned(made);
    }

    // 2. Let F be ! CreateBuiltinFunction(steps, length, name, « »,
    //    globalObject's relevant Realm). The steps reach `function` through
    //    the closure's [[data]], an External the function keeps.
    const external = ffi.v8_External_New(isolate, @ptrCast(@constCast(function))) orelse return error.OperationFailed;
    defer ffi.v8_External_Dispose(external);
    const made = try support.newClosure(entered, builtinFunctionSteps, @ptrCast(external), @intCast(length));
    errdefer ffi.v8_Global_Dispose(made);
    const name = try support.newString(isolate, function_name);
    defer ffi.v8_String_Dispose(name);
    ffi.v8_Function_SetName(@ptrCast(made), name);
    // 3. Set globalObject's ... function to F: kept by the global object.
    if (holder) |h| ffi.v8_Object_SetPrivateRef(h, key.ptr, @intCast(key.len), made);
    return support.owned(made);
}

/// A built-in function's argument as its steps see it (engine.BuiltinSteps):
/// a primitive as itself, a string as its UTF-8 (owned by `allocator`),
/// anything else a handle BORROWED for the call.
fn builtinArgument(isolate: *ffi.Isolate, context: *ffi.Context, value: *ffi.Value, allocator: std.mem.Allocator) !JSValue {
    if (ffi.v8_Value_IsUndefined(value)) return JSValue.jsUndefined;
    if (ffi.v8_Value_IsNull(value)) return JSValue.jsNull;
    if (ffi.v8_Value_IsBoolean(value)) return .{ .boolean = ffi.v8_Value_BooleanValue(value, isolate) };
    if (ffi.v8_Value_IsNumber(value)) return .{ .number = ffi.v8_Value_NumberValue(value, context) };
    if (ffi.v8_Value_IsString(value)) {
        const str: *ffi.String = @ptrCast(value);
        const len = ffi.v8_String_Utf8Length(str);
        if (len <= 0) return JSValue.fromStringRef("");
        const buffer = try allocator.alloc(u8, @intCast(len));
        _ = ffi.v8_String_WriteUtf8(str, buffer.ptr, len);
        return JSValue.fromStringOwned(buffer);
    }
    return .{ .handle = .{ .ptr = @ptrCast(value) } };
}

/// What a globalBuiltinFunction's function runs: its steps, given its
/// arguments; what they return is its result.
fn builtinFunctionSteps(info: *const ffi.FunctionCallbackInfo) callconv(.c) void {
    const isolate = info.getIsolate();
    const data = info.getData();
    defer ffi.v8_Global_Dispose(data);
    const function: *const engine.BuiltinFunction = @ptrCast(@alignCast(ffi.v8_External_Value(@ptrCast(data)) orelse return));
    const context = ffi.v8_Isolate_GetCurrentContext(isolate) orelse return;
    defer ffi.v8_Context_Dispose(context);

    const allocator = @import("protocol_agents.zig").allocatorOf(isolate);
    const argc: usize = @intCast(@max(info.length(), 0));
    var handles_buf: [4]*ffi.Value = undefined;
    var values_buf: [4]JSValue = undefined;
    const handles = if (argc <= handles_buf.len) handles_buf[0..argc] else allocator.alloc(*ffi.Value, argc) catch return;
    defer if (argc > handles_buf.len) allocator.free(handles);
    const values = if (argc <= values_buf.len) values_buf[0..argc] else allocator.alloc(JSValue, argc) catch return;
    defer if (argc > values_buf.len) allocator.free(values);
    var made: usize = 0;
    defer for (handles[0..made], values[0..made]) |handle, *value| {
        value.deinit(allocator);
        ffi.v8_Global_Dispose(handle);
    };
    while (made < argc) : (made += 1) {
        // An owned Global for each argument; its value borrows it.
        handles[made] = info.get(@intCast(made));
        values[made] = builtinArgument(isolate, context, handles[made], allocator) catch {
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
    const returned = conversions.toV8Value(JSValue, isolate, context, result) catch return;
    info.setReturnValue(returned);
    // The result is the engine's (engine.BuiltinSteps): a value made for it,
    // or a handle the steps handed over, released now that V8 holds its own.
    // An instance's wrapper is the wrapper cache's.
    if (result != .instance) ffi.v8_Global_Dispose(returned);
}
