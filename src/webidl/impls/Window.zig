//! Implementation for Window interface
//!
//! Implements the Window interface per HTML Standard §7.2.
//! Spec: https://html.spec.whatwg.org/multipage/window-object.html
//!
//! ## Overview
//!
//! The Window object is the primary global object in the browser environment.
//! It represents a browsing context's active document's Window, and provides
//! access to document, navigation, timers, UI prompts, and more.
//!
//! ## Architecture
//!
//! The Window implementation uses pluggable backends:
//! - BrowsingContext: Manages window relationships (parent, opener, etc.)
//! - Simple dialogs (alert/confirm/prompt) and print: html.simple_dialogs
//! - requestAnimationFrame: the Browser's frame clock (src/browser/rendering.zig),
//!   bound on every Window realm through the engine's window operations
//! - TimerManager: Handles setTimeout/setInterval (from event_loop)

const std = @import("std");
const log = std.log.scoped(.window);
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const Window = interfaces.Window;

// Import parent class impl for initialization chain
// Window inherits from EventTarget per WebIDL

// Import WindowOrWorkerGlobalScope mixin impl for shared global methods

// HTML Window infrastructure modules (html_core - interface-free)
const html_core = @import("html_core");
const BrowsingContext = html_core.window.BrowsingContext;

// requestIdleCallback's idle periods: the event loop's and IdleDeadline's
// halves (src/dom/idle_periods.zig).
const idle_periods = @import("dom").idle_periods;

// Web Storage types for localStorage/sessionStorage
const web_storage = html_core.web_storage;
const WebStorage = web_storage.Storage;
const getLocalStorageBackend = web_storage.getLocalStorage;
const getSessionStorageBackend = web_storage.getSessionStorage;

// IndexedDB types for window.indexedDB
const storage = @import("storage");
const InternalStateAccessor = @import("webidl").utils.InternalStateAccessor;

// Cache Storage types for window.caches
// TODO: Add service_worker module to impls in build.zig to enable CacheStorage
// const service_worker_cache = @import("service_worker").cache;
// const CacheStorageBackend = service_worker_cache.CacheStorage;

pub const State = Window.State;

/// Whether this interface should have an immutable prototype.
/// Per WebIDL §3.8, global objects and their prototype chain must be immutable.
/// This constant is checked by the V8 interface binding generator.
pub const has_immutable_prototype = true;

pub const ImplError = error{
    NotImplemented,
    WindowClosed,
    SecurityError,
    InvalidAccess,
    InvalidStateError,
    OutOfMemory,
};

/// Internal state for Window implementation
/// Contains private data not exposed via WebIDL attributes.
pub const InternalState = struct {
    /// Allocator for this window's resources
    allocator: Allocator,

    /// The associated browsing context (§7.1)
    browsing_context: *BrowsingContext,

    /// Whether we own the browsing context and should free it in deinit.
    /// Set to false when replaceBrowsingContext() assigns an external BC.
    /// This prevents double-free when iframe cleanup also frees the BC.
    owns_browsing_context: bool = true,

    /// [window_agent_microtask_queues] The agent host and window agent key
    /// this Window holds the window agent's state of
    /// (html AgentHost.retainWindow), given back at its end
    /// (`dropWindowAgent`); null when it holds none (a realm with no agent
    /// host, or key 0).
    window_agent_host: ?*html_core.agent_host.AgentHost = null,
    window_agent_key: u64 = 0,

    /// Whether this window is closed
    closed: bool = false,

    /// The window's name (target name for links)
    name: []const u8 = "",

    /// The status bar text
    status: []const u8 = "",

    /// The associated document (lazily set)
    document: ?*runtime.Instance = null,
    /// The Window's counted reference on its associated Document (refcount
    /// step 5i, lane refcount8; H-RC8-WIN-DOCREF): WebKit's LocalDOMWindow
    /// keeps `RefPtr<Document> m_document`, Blink's LocalDOMWindow traces
    /// document_. Taken by `setDocument` - it takes the document's born
    /// reference over - and released when a document replaces it and at the
    /// Window's end (deinitOwn), the realm's. SHADOW MODE: counted only; the
    /// Window frees its document itself (deinitOwn) until step 7.
    document_ref: @import("dom").node_holds.RefHold = .{},

    /// DOM 2.3's "current event" ("Each Window object has an associated
    /// current event"), which `window.event` returns: the event whose listener DOM's
    /// inner invoke is calling in this Window's realm (steps 2.9-2.10, 2.15,
    /// through dom.window_globals.swapCurrentEvent), or null for undefined.
    /// BORROWED: set only while the dispatch that holds the event runs the
    /// listener. Blink's LocalDOMWindow::current_event_, Gecko's
    /// nsGlobalWindowInner::mEvent; it was a field of every EventTarget's
    /// state until lane perf2 batch 7.
    current_event: ?*runtime.Instance = null,

    /// The opener Window (if opened via window.open()), as it was when set:
    /// the IDL getter's fallback when the browsing context's opener has no
    /// active window to answer with. Held with its slab generation
    /// (runtime.window_holders.Link), beside a traced edge from this Window
    /// to the opener's WindowProxy when the opener is another realm's
    /// (`opener_slot`) - the proxy is what the getter answers (lane winslot1,
    /// kind 2).
    opener: ?runtime.window_holders.Link = null,

    /// The Window's Location and History ([SameObject] in effect: one each
    /// for the Window's life), each kept by an edge from the Window's global
    /// object (engine.traceChildChecked, slots "location" and "history"),
    /// as DOMWindow::Trace visits location_ and LocalDOMWindow::Trace visits
    /// history_ (third_party/blink/renderer/core/frame/dom_window.cc,
    /// local_dom_window.cc). The Window still frees both whole at its own
    /// end (deinitOwn). Until GitHub #146 the V8 wrapper cache held their
    /// wrappers strongly by their type's name instead (isWindowOwned), and
    /// the page's first Window also stored its Location on a script-visible
    /// `__internal` object.
    location: ?*runtime.Instance = null,
    history: ?*runtime.Instance = null,
    /// A Navigator this Window made itself (`get_navigator`) is kept by an
    /// edge from the Window's global object (engine.traceChild), as
    /// LocalDOMWindow::Trace visits navigator_ - so are the Location and
    /// History above, the navigation API, the CustomElementRegistry, the six
    /// BarProps and both Storage objects below. Each pointer is a native one V8 cannot see; the edge is what
    /// keeps the object it names alive, for exactly as long as the Window's
    /// global object - never a root, so a removed frame's whole heap can go
    /// once nothing else holds it (tmp/plans/frame-realm-tracing-design.md).
    navigator: ?*runtime.Instance = null,
    /// The navigation API ([SameObject]), made on first use and kept alive
    /// for the Window's life the same way.
    navigation: ?*runtime.Instance = null,
    /// The global's Performance, made on first use (`settingsPerformance`)
    /// and traced from the global object for its whole lifetime, as
    /// LocalDOMWindow::Trace visits performance_.
    own_performance: ?struct {
        owner: *runtime.Instance,
        value: *runtime.Instance,
        edge: @import("dom").same_object.Traced = .{ .slot = .{ .name = "performance" } },
    } = null,
    /// The time origin of this window's environment settings object, a
    /// monotonic moment (ns, unsafe: Performance coarsens it). HTML: the
    /// associated Document's load timing info's navigation start time;
    /// recorded when the Window is made, which stands in for it until the
    /// navigation's timing records its start.
    time_origin_ns: i64 = 0,
    /// Its Browser's clock (platform.BrowserClock, set by initOwn): what its
    /// idle callbacks read "now" from, as the Browser's event loop measures
    /// its idle periods. The platform's own clocks unless the Browser has
    /// one of its own. BORROWED from the Browser's platform state.
    browser_clock: @import("platform").BrowserClock = .real,
    /// WebCrypto §10: this global's Crypto, traced for its whole lifetime.
    crypto: ?struct {
        owner: *runtime.Instance,
        value: *runtime.Instance,
        edge: @import("dom").same_object.Traced = .{ .slot = .{ .name = "crypto" } },
    } = null,
    /// Trusted Types 4.1: this global's trusted type policy factory, traced
    /// for its whole lifetime.
    trusted_types: ?struct {
        owner: *runtime.Instance,
        value: *runtime.Instance,
        edge: @import("dom").same_object.Traced = .{ .slot = .{ .name = "trustedTypes" } },
    } = null,
    /// The six BarProp objects, each made on first read and kept for the
    /// Window's life.
    locationbar: ?*runtime.Instance = null,
    menubar: ?*runtime.Instance = null,
    personalbar: ?*runtime.Instance = null,
    scrollbars: ?*runtime.Instance = null,
    statusbar: ?*runtime.Instance = null,
    toolbar: ?*runtime.Instance = null,

    /// Screen-related (lazily created)
    visual_viewport: ?*runtime.Instance = null,

    /// requestIdleCallback's lists and identifier.
    /// Spec: https://w3c.github.io/requestidlecallback/#window_extensions
    idle: IdleCallbacks = .{},

    /// Storage instances (lazily created)
    /// HTML Standard § 12.2.2 (sessionStorage), § 12.2.3 (localStorage)
    local_storage: ?*runtime.Instance = null,
    session_storage: ?*runtime.Instance = null,
    /// Both Storage objects are kept for the Window's life - they are its
    /// Document's local and session storage holders - as Blink's
    /// DOMWindowStorage::Trace visits local_storage_ and session_storage_.
    /// Unkept, a collection freed the Storage under these pointers and the
    /// next read wrapped whatever the slab had put there: `sessionStorage`
    /// read undefined.
    local_storage_backend: ?*WebStorage = null,
    session_storage_backend: ?*WebStorage = null,
    /// The settings object's storage key for non-storage purposes,
    /// serialized (storage.StorageKey.serialize): computed once, on first
    /// use, for the environment the Window's document is
    /// (`settingsStorageKey`), and dropped when its document changes. OWNED.
    storage_key: ?[]u8 = null,

    /// IndexedDB factory (lazily created)
    /// IndexedDB spec: window.indexedDB getter
    indexeddb_factory: ?*runtime.Instance = null,

    /// Service Workers 5.3: this global's CacheStorage, made on first use
    /// and traced for its whole lifetime.
    cache_storage: ?struct {
        owner: *runtime.Instance,
        value: *runtime.Instance,
        edge: @import("dom").same_object.Traced = .{ .slot = .{ .name = "caches" } },
    } = null,

    /// The secure context answer of the window whose page created this
    /// window's browsing context - a popup's opener, noopener or not - taken
    /// when it was made. An about:blank document with no parent inherits it
    /// (WebKit Document::initSecurityContext copies its owner's
    /// m_isSecureContext). Null when nothing created it (`secureContext`).
    creator_is_secure_context: ?bool = null,

    /// Dimensions (defaults, can be updated by platform)
    inner_width: i32 = 1024,
    inner_height: i32 = 768,
    /// CSSOM View "run the resize steps": the viewport size the last run saw
    /// for this window's document, null before its first.
    resize_seen: ?[2]i32 = null,
    outer_width: i32 = 1024,
    outer_height: i32 = 768,
    screen_x: i32 = 0,
    screen_y: i32 = 0,
    scroll_x: f64 = 0.0,
    scroll_y: f64 = 0.0,

    /// V8 global object that this Window IS bound to (for cross-realm support)
    /// When this is set, `instanceToV8` returns this global directly instead of
    /// creating a new wrapper. This enables `iframe.contentWindow.DOMRectReadOnly`
    /// to work correctly because the global has all interface constructors.
    /// Set by context_manager.createWindowBoundToGlobal().
    bound_v8_global: ?*anyopaque = null,

    /// HTML 6.4.1: the last activation timestamp and the last
    /// history-action activation timestamp, positive infinity until the
    /// first activation notification. Read and written by
    /// src/html/user_activation.zig through dom.user_activation_state.
    user_activation: @import("dom").user_activation_state.Timestamps = .{},
    /// How many trusted user-input dispatches this Window is inside (GitHub
    /// #560): read and written by src/html/user_activation.zig through
    /// dom.user_activation_state, read by dom.global_settings.requestClient.
    user_input_depth: u32 = 0,
    /// HTML 6.10.2: "Each Window has a close watcher manager." Read and
    /// written by src/html/close_watchers.zig through
    /// dom.close_watcher_manager.
    close_watcher_manager: @import("dom").close_watcher_manager.Manager,
    reporting: @import("dom").reporting.State = .{},
    /// Fetch 2.4: this global's settings object's fetch group - its
    /// in-flight keepalive bytes (dom.keepalive_fetch). Plain data.
    fetch_group: @import("dom").document_fetches.FetchGroup = .{},

    pub fn init(allocator: Allocator, navigables: *html_core.Navigables) !InternalState {
        return .{
            .allocator = allocator,
            .browsing_context = try BrowsingContext.initTopLevel(allocator, navigables),
            .time_origin_ns = @intCast(@import("hr_time").MonotonicClock.unsafeCurrentTime()),
            .close_watcher_manager = @import("dom").close_watcher_manager.Manager.init(allocator),
        };
    }

    pub fn deinit(self: *InternalState) void {
        // The close watchers stop being active, and let their owners go.
        self.close_watcher_manager.deinit();
        self.reporting.deinit(self.allocator);
        // Its fetch group's deferred fetch records still pending go unsent
        // (dom.deferred_fetches: the unloading cleanup steps sent them).
        self.fetch_group.deinit();
        if (self.crypto) |*crypto| crypto.edge.release(crypto.owner);
        if (self.own_performance) |*performance| performance.edge.release(performance.owner);
        if (self.trusted_types) |*factory| factory.edge.release(factory.owner);
        // The children traced from the global object need nothing here: the
        // edges go with it, and the realm's end frees the children. The
        // popups this window opened are not its: their Browser keeps them
        // (dom.auxiliary_navigables.Popups).

        // Clean up browsing context ONLY if we own it.
        // When replaceBrowsingContext() was called, we borrowed an external BC
        // (from iframe integration) which will be cleaned up by the iframe.
        // NOTE: BrowsingContext.deinit() already calls self.allocator.destroy(self)
        // so we only need to call deinit() here.
        if (self.owns_browsing_context) {
            self.browsing_context.deinit();
        }

        // Clean up event handlers

        // The idle callbacks normally ended with the window's document
        // (endIdleCallbacks, an unloading document cleanup step, which also
        // cancels their timeouts while the event loop lives). Whatever is
        // left is released here; a timeout's record cannot be: its timer is
        // on a loop that may already be gone.
        self.idle.releaseCallbacks(self.allocator);

        if (self.storage_key) |key| self.allocator.free(key);
        self.storage_key = null;

        // Clean up storage backends
        if (self.local_storage_backend) |storage_backend| {
            storage_backend.deinit();
            self.allocator.destroy(storage_backend);
        }
        if (self.session_storage_backend) |storage_backend| {
            storage_backend.deinit();
            self.allocator.destroy(storage_backend);
        }

        if (self.cache_storage) |*caches| caches.edge.release(caches.owner);

        // Free name if allocated
        if (self.name.len > 0) {
            self.allocator.free(self.name);
        }

        // Free status if allocated
        if (self.status.len > 0) {
            self.allocator.free(self.status);
        }
    }
};

/// Get internal state from instance using shared accessor
const Accessor = InternalStateAccessor(InternalState, State, *runtime.Instance);

pub fn getInternal(instance: *runtime.Instance) ?*InternalState {
    return Accessor.get(instance);
}

/// This window's origin: its associated Document's origin.
///
/// HTML "set up a window environment settings object": the settings
/// object's origin is the associated Document's origin, which "create and
/// initialize a Document object" decided ("determining the origin"): a
/// fetched document's URL's origin, a new opaque origin when sandboxed, and
/// for about:blank, about:srcdoc and a javascript: URL's result the
/// creator's, the container document's or the initiator's origin itself -
/// which the document's origin record (dom.origin_record) holds, shared.
/// The record is the one source: a frame's srcdoc child nested in a
/// cross-origin document has that document's origin, and an about:blank
/// child of a frame its creator's, whatever window made them
/// (webstorage/localstorage-share-data-unrelated-origins.html passes in
/// Chrome 155, Firefox 158 and Safari 27).
///
/// The Window keeps no origin of its own (lane loadpath1). It kept the
/// origin it was created with, which a frame's later Windows inherited from
/// its first container and which only the embedder's own load ever set for
/// the host page: a page the console had navigated to, or a frame that
/// navigated to another origin, then handed window.open() an origin that
/// was not its document's. A document whose record was made unresolved
/// resolves it now from its URL (dom.document_origin.shareable); a window
/// with no document - only while it is being made - is opaque.
///
/// The slice lives while the document holds its record; copy it to keep it.
fn effectiveOrigin(instance: *runtime.Instance, internal: *InternalState) []const u8 {
    _ = instance; // the callers' shape: a window and its state
    const document = internal.document orelse return "null";
    const record = (@import("dom").document_origin.shareable(document) catch return "null") orelse return "null";
    return record.serialized orelse "null";
}

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
fn windowHasInternal(instance: *runtime.Instance) bool {
    return getInternal(instance) != null;
}

pub fn installHooks() void {
    // HTML update the rendering step 8: CSSOM View's resize steps, the
    // window's (it keeps the size they last saw).
    @import("dom").update_the_rendering.installStep(.resize, &resizeStep);
    // "Destroy a document" and "unload a document" end the window's idle
    // callbacks and their timeouts (an unloading document cleanup step).
    @import("dom").unloading_cleanup.install(&endIdleCallbacks);
    // Fetch "when a fetch group is terminated" step 2, "process deferred
    // fetches", as the window's document goes - and as the back/forward
    // cache stores it (dom.deferred_fetches).
    @import("dom").unloading_cleanup.install(&@import("dom").deferred_fetches.terminate);
    @import("dom").bfcache.installStoreStep(&@import("dom").deferred_fetches.storeInCache);
    // Other types reach a window's container through this hook.
    @import("dom").navigable_container.install(.{ .of = &containerOf });
    // A frame's host binds the Window to the global its realm made here.
    @import("dom").window_globals.install(.{
        .bind = &setBoundV8Global,
        .set_document = &setDocument,
        .bound_global = &getBoundV8Global,
        .release_browsing_context = &releaseBrowsingContext,
        .adopt_browsing_context = &replaceBrowsingContext,
        .swap_current_event = &swapCurrentEvent,
        .location = &locationOf,
        .perform_scroll = &performViewportScroll,
        .local_storage = &localStorageOf,
        .session_storage = &sessionStorageOf,
        .has_internal = &windowHasInternal,
    });
    // A hyperlink's or form's target that names no frame: the popups this
    // window keeps, or a new one (the rules for choosing a navigable).
    @import("dom").auxiliary_navigables.installTopLevelChooser(.{ .choose = &chooseTopLevelTraversable });
    // The user activation algorithms (src/html/user_activation.zig) keep a
    // window's activation timestamps here, on its Browser's clock.
    @import("dom").user_activation_state.install(.{ .get = &userActivationTimestamps, .set = &setUserActivationTimestamps, .now = &userActivationNow, .input_depth = &userInputDepth, .set_input_depth = &setUserInputDepth });
    // The close watcher algorithms (src/html/close_watchers.zig) keep a
    // window's close watcher manager here.
    @import("dom").close_watcher_manager.install(.{ .of = &closeWatcherManager });
    // The WindowOrWorkerGlobalScope mixin reads a window's settings here.
    @import("dom").global_settings.install(.{
        .owns = &isWindow,
        .origin = &settingsOrigin,
        .origin_record = &settingsOriginRecord,
        .is_secure_context = &settingsIsSecureContext,
        .associated_document = &settingsAssociatedDocument,
        .cross_origin_isolated = &settingsCrossOriginIsolated,
        .indexed_db = &settingsIndexedDB,
        .caches = &settingsCaches,
        .performance = &settingsPerformance,
        .time_origin = &settingsTimeOrigin,
        .crypto = &settingsCrypto,
        .trusted_types = &settingsTrustedTypes,
        .cookie_jar = &settingsCookieJar,
        .policy_container = &settingsPolicyContainer,
        .referrer_source = &settingsReferrerSource,
        .cookie_url = &settingsCookieUrl,
        .reporting = &settingsReporting,
        .fetch_group = &settingsFetchGroup,
        .prohibits_mixed_security_contexts = &settingsProhibitsMixedSecurityContexts,
        .top_level_site = &settingsTopLevelSite,
        .top_level_origin = &settingsTopLevelOrigin,
        .storage_key = &settingsStorageKey,
    });
}

/// Window's own construction steps: the generated chain runs EventTarget's
/// first, so window.addEventListener() finds EventTarget's state.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    _ = args;
    // Initialize Window's own internal state
    const state = instance.getState(State);
    const internal = try runtime.arenaOf(instance).create(InternalState);
    // A step below that fails gives the block back: the generated chain's
    // errdefer unwinds EventTarget's part and the slot, never this block,
    // which only `state.own._internal` - set last - hands to deinitOwn
    // (GH #313: a failed top-level browsing context left it in the heap).
    errdefer runtime.arenaOf(instance).destroy(InternalState, internal);
    // The Window's own top-level context, on its Browser's list - until a
    // navigable it is shown in replaces it (replaceBrowsingContext).
    const navigables = @import("dom").browser_state.navigablesOf(instance.ctx) orelse return error.NoBrowserScope;
    internal.* = try InternalState.init(allocator, navigables);
    // Its Browser's clock (html.platform_state.clockOf), which its idle
    // callbacks read, as the event loop's idle periods do. A Browser with a
    // clock of its own (the testing platform's opt-in virtual clock) has
    // the time origin recorded on it, as performance.now() reads it.
    internal.browser_clock = @import("html").platform_state.browserClockOf(instance.ctx);
    if (!internal.browser_clock.isReal()) internal.time_origin_ns = @intCast(internal.browser_clock.monotonicNow().ns);
    state.own._internal = internal;
    carryWindowAgent(instance, internal);
}

/// [window_agent_microtask_queues] The Window holds its similar-origin window
/// agent's state - its mutation observers' and custom elements' (html
/// AgentHost.WindowAgent; lane mtq1, GH #162) - from its making to its end
/// (`dropWindowAgent`): a window agent no Window holds goes once idle. The
/// realm's key is the engine's (runtime.ContextData.agent_cluster, set
/// before the Window is made).
fn carryWindowAgent(instance: *runtime.Instance, internal: *InternalState) void {
    const key = instance.ctx.agent_cluster;
    if (key == 0) return;
    const host = @import("dom").agent_hosts.ofOwnAgent(instance.ctx) orelse return;
    const window_agent = host.retainWindow(key) orelse return;
    internal.window_agent_host = host;
    internal.window_agent_key = key;
    // Found from the realm in one load while held (ContextData.window_agent_state).
    instance.ctx.window_agent_state = window_agent;
}

/// The Window ends: it holds its window agent's state no more
/// (`carryWindowAgent`) - nor does its realm, which the engine may keep
/// past the Window's end.
fn dropWindowAgent(instance: *runtime.Instance, internal: *InternalState) void {
    const host = internal.window_agent_host orelse return;
    internal.window_agent_host = null;
    instance.ctx.window_agent_state = null;
    host.releaseWindow(internal.window_agent_key);
}

// ============================================================================
// This window's environment settings, for the WindowOrWorkerGlobalScope mixin
// (dom.global_settings).
// ============================================================================

fn isWindow(global: *runtime.Instance) bool {
    return global.stateAs(State) != null;
}

/// dom.user_activation_state: `window`'s activation timestamps.
fn userActivationTimestamps(window: *runtime.Instance) ?@import("dom").user_activation_state.Timestamps {
    if (!isWindow(window)) return null;
    const internal = getInternal(window) orelse return null;
    return internal.user_activation;
}

/// dom.user_activation_state: set `window`'s activation timestamps.
fn setUserActivationTimestamps(window: *runtime.Instance, timestamps: @import("dom").user_activation_state.Timestamps) void {
    if (!isWindow(window)) return;
    const internal = getInternal(window) orelse return;
    internal.user_activation = timestamps;
}

/// dom.user_activation_state: how many trusted user-input dispatches
/// `window` is inside (GitHub #560).
fn userInputDepth(window: *runtime.Instance) ?u32 {
    if (!isWindow(window)) return null;
    const internal = getInternal(window) orelse return null;
    return internal.user_input_depth;
}

/// dom.user_activation_state: set that count.
fn setUserInputDepth(window: *runtime.Instance, depth: u32) void {
    if (!isWindow(window)) return;
    const internal = getInternal(window) orelse return;
    internal.user_input_depth = depth;
}

/// dom.user_activation_state: now on `window`'s Browser's clock
/// (`browser_clock`, the platform's own unless the Browser has one of its
/// own), in milliseconds - the clock its activation timestamps are on (GH
/// #462).
fn userActivationNow(window: *runtime.Instance) ?f64 {
    if (!isWindow(window)) return null;
    const internal = getInternal(window) orelse return null;
    return @as(f64, @floatFromInt(internal.browser_clock.monotonicNow().ns)) / std.time.ns_per_ms;
}

/// dom.close_watcher_manager: `window`'s close watcher manager.
fn closeWatcherManager(window: *runtime.Instance) ?*@import("dom").close_watcher_manager.Manager {
    if (!isWindow(window)) return null;
    const internal = getInternal(window) orelse return null;
    internal.close_watcher_manager.window = window;
    return &internal.close_watcher_manager;
}

/// The settings object's origin, serialized; the caller owns it.
fn settingsOrigin(instance: *runtime.Instance) anyerror!runtime.USVString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return instance.ctx.allocator.dupe(u8, effectiveOrigin(instance, internal));
}

/// The settings object's origin as an object: the associated Document's
/// origin record (borrowed), or null before the window has a document.
fn settingsOriginRecord(instance: *runtime.Instance) ?*@import("dom").origin_record.OriginRecord {
    if (!isWindow(instance)) return null;
    const internal = getInternal(instance) orelse return null;
    const document = internal.document orelse return null;
    return @import("dom").document_origin.record(document);
}

/// Mixed Content 4.3: any authenticated embedding document prohibits
/// mixed content, even when this document's own origin is opaque.
fn settingsProhibitsMixedSecurityContexts(instance: *runtime.Instance) error{OutOfMemory}!bool {
    const internal = getInternal(instance) orelse return false;
    const mixed = @import("fetch").mixed_content;
    // 1. Check this environment settings object's origin.
    if (try mixed.isOriginAuthenticated(instance.ctx.allocator, effectiveOrigin(instance, internal))) return true;
    // Deviation, stated (golden rule 2): an origin made opaque by the
    // document's sandboxed origin browsing context flag is judged by its
    // precursor, the tuple origin of the document's URL, as Blink does
    // (MixedContentChecker::IsMixedContent asks
    // GetOriginOrPrecursorOriginIfOpaque). The text's opaque origin is never
    // potentially trustworthy, which would let an https page under a CSP
    // sandbox load http subresources; Chrome 154, Firefox 157 and Safari 27
    // each pass mixed-content/csp.https.window.html 3/3 (aligned wpt.fyi
    // revision cc74d2669f), whose top-level page is exactly that.
    if (try sandboxedPrecursorIsAuthenticated(internal)) return true;
    // 2.2.1. Check each ancestor navigable's active document origin. This is not
    // isSecureContext: one authenticated ancestor is sufficient.
    const navigable = navigableOf(instance, internal) orelse return false;
    var parent = navigable.parent;
    while (parent) |ancestor| : (parent = ancestor.parent) {
        const active = ancestor.getActiveWindow() orelse continue;
        const global: *runtime.Instance = @ptrCast(@alignCast(active));
        const settings = @import("dom").global_settings.of(global) orelse continue;
        const ancestor_origin = settings.origin(global) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            // An unreadable embedding origin must not authorize a downgrade.
            else => return true,
        };
        defer global.ctx.allocator.free(ancestor_origin);
        if (try mixed.isOriginAuthenticated(instance.ctx.allocator, ancestor_origin)) return true;
    }
    // 3. Does not restrict mixed security contexts.
    return false;
}

/// Whether the window's document is sandboxed into an opaque origin (its
/// active sandboxing flag set has the sandboxed origin browsing context flag)
/// and its URL's origin - the opaque origin's precursor - is potentially
/// trustworthy.
fn sandboxedPrecursorIsAuthenticated(internal: *InternalState) error{OutOfMemory}!bool {
    const document = internal.document orelse return false;
    if (!@import("dom").document_scripts.activeSandboxingFlags(document).origin) return false;
    const url = interfaces.Document.get_URL(document) catch return false;
    defer document.ctx.allocator.free(url);
    const allocator = internal.allocator;
    // An unreadable precursor must not authorize a downgrade.
    const precursor = @import("fetch").internal.origins.serializedOriginOf(allocator, url) catch return true;
    defer allocator.free(precursor);
    return @import("fetch").mixed_content.isOriginAuthenticated(allocator, precursor);
}

/// The user agent's cookie jar, which a window reaches through its browsing
/// context (a frame's is its top-level context's).
fn settingsCookieJar(instance: *runtime.Instance) ?*@import("cookiestore").CookieJar {
    const internal = getInternal(instance) orelse return null;
    return internal.browsing_context.cookieJar();
}

fn settingsReporting(instance: *runtime.Instance) ?*@import("dom").reporting.State {
    const internal = getInternal(instance) orelse return null;
    return &internal.reporting;
}

/// The settings object's associated Document (HTML 7.2.2.1), for Fetch step
/// 11's map of preloaded resources.
fn settingsAssociatedDocument(instance: *runtime.Instance) ?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;
    return internal.document;
}

fn settingsFetchGroup(instance: *runtime.Instance) ?*@import("dom").document_fetches.FetchGroup {
    const internal = getInternal(instance) orelse return null;
    return &internal.fetch_group;
}

/// The settings object's policy container: the window's associated
/// Document's (HTML 7.1.6), reached through dom.policy_containers.
///
/// A container that cannot be found - a Window with no state, or one whose
/// document has no Document state (a Registry entry gone) - answers the
/// static PolicyContainer.unavailable, against which every CSP decision is
/// "Blocked". Null read as "this global keeps none": its requests stayed on
/// "client" and main fetch checked no CSP, and its eval, Function, wasm and
/// Trusted Types checks allowed everything (lane leaks4's report).
///
/// A Window not given a document yet keeps none (null), as before: nothing
/// has delivered a policy to it. HTML has no such Window; Crane makes one
/// while a realm is set up, and tests/v8 realms run script in one (an
/// innerHTML there is not a Trusted Types violation).
fn settingsPolicyContainer(instance: *runtime.Instance) ?*const @import("fetch").internal.PolicyContainer {
    const unavailable = &@import("fetch").internal.PolicyContainer.unavailable;
    const internal = getInternal(instance) orelse return unavailable;
    const document = internal.document orelse return null;
    return @import("dom").policy_containers.of(document) orelse unavailable;
}

/// Referrer Policy 8.3 step 3.1.3: while the document is srcdoc, use its
/// container's node document. Borrow the first non-srcdoc document URL;
/// neither a base element nor the opaque-origin rule changes this walk.
fn settingsReferrerSource(instance: *runtime.Instance) ?[]const u8 {
    var window = instance;
    var source = window.ctx.documentUrl() orelse return null;
    while (std.mem.eql(u8, source, "about:srcdoc") or std.mem.startsWith(u8, source, "about:srcdoc#")) {
        const internal = getInternal(window) orelse break;
        if (internal.document == null) break;
        const navigable = navigableOf(window, internal) orelse break;
        const parent = navigable.parent orelse break;
        const active = parent.getActiveWindow() orelse break;
        const parent_window: *runtime.Instance = @ptrCast(@alignCast(active));
        const parent_internal = getInternal(parent_window) orelse break;
        if (parent_internal.document == null) break;
        const parent_url = parent_window.ctx.documentUrl() orelse break;
        window = parent_window;
        source = parent_url;
    }
    return source;
}

/// The cookie URL (dom.global_settings.cookieUrlOf): the realm's creation
/// URL - its document's URL when it was made, never a same-document change's
/// - walked to the parent's for an about:blank or about:srcdoc document, as
/// Blink (DocumentInit::GetCookieUrl, the owner document's) and WebKit
/// (initSecurityContext, the owner document's cookieURL) inherit it. A
/// top-level about:blank has no creator here: its own, cookie-averse URL.
fn settingsCookieUrl(instance: *runtime.Instance) ?[]const u8 {
    var window = instance;
    var depth: usize = 0;
    while (depth < 64) : (depth += 1) {
        // A window whose realm recorded no URL shows its initial
        // about:blank document (Document.get_URL answers so).
        const url = window.ctx.creationUrl() orelse window.ctx.documentUrl() orelse "about:blank";
        if (!inheritsCookieUrl(url)) return url;
        const internal = getInternal(window) orelse return url;
        const navigable = navigableOf(window, internal) orelse return url;
        const parent = navigable.parent orelse return url;
        const active = parent.getActiveWindow() orelse return url;
        window = @ptrCast(@alignCast(active));
    }
    return null;
}

/// about:blank and about:srcdoc, with any query or fragment: the documents
/// whose cookie URL is their creator's.
fn inheritsCookieUrl(url: []const u8) bool {
    inline for (.{ "about:blank", "about:srcdoc" }) |prefix| {
        if (std.ascii.startsWithIgnoreCase(url, prefix)) {
            const rest = url[prefix.len..];
            if (rest.len == 0 or rest[0] == '#' or rest[0] == '?') return true;
        }
    }
    return false;
}

fn settingsIsSecureContext(instance: *runtime.Instance) bool {
    return secureContext(instance, 0);
}

/// HTML 8.1.3.5 "secure context" for this window's environment settings
/// object, decided as the browsers do (html.secure_context): its document's
/// own URL is potentially trustworthy and its parent's active window is a
/// secure context; about:blank and about:srcdoc take the parent's answer,
/// else the creator's. Decided from the document the window has NOW - a
/// Crane top-level Window keeps its object across its page's loads - so
/// nothing has to set it at each creation path.
fn secureContext(instance: *runtime.Instance, depth: usize) bool {
    const internal = getInternal(instance) orelse return false;
    // The parent's answer, walking up the navigable tree (bounded).
    const parent: ?bool = if (parentWindowOf(internal)) |parent_window|
        (if (depth < 64) secureContext(parent_window, depth + 1) else false)
    else
        null;
    // The getter clones the URL into the document's context allocator.
    const document = internal.document;
    const url: ?[]const u8 = if (document) |d| interfaces.Document.get_URL(d) catch return false else null;
    defer if (url) |owned| document.?.ctx.allocator.free(owned);
    return @import("html").secure_context.ofDocument(instance.ctx.allocator, .{
        .url = url orelse "about:blank",
        .parent = parent,
        .creator = internal.creator_is_secure_context,
    }) catch false;
}

/// The settings object's top-level site as Fetch "determine the network
/// partition key" takes it (steps 1-4), serialized and OWNED
/// (`instance.ctx.allocator`): the settings object's `top_level_site`, which
/// every request its global makes carries as its network partition key
/// (fetch request_client), a frame's navigation (its container's), and a
/// worker it starts (its owner's). Null when its top-level origin is not
/// known, or has no site (an origin with no host, file:).
///
/// 1. "Let topLevelOrigin be environment's top-level origin": HTML
///    "initialize the document object" gives a child its parent
///    environment's, so the top-level traversable's active window's origin
///    (`topLevelWindowForStorage` walks to it).
/// 4. "Let topLevelSite be the result of obtaining a site, given
///    topLevelOrigin": for a tuple origin, "scheme://registrable domain"
///    (`topLevelTupleSite`); for an opaque origin, HTML "obtain a site" step
///    1 returns the origin itself - unique to it - so the site is written
///    with its identity, the origin record's opaque nonce
///    (fetch.internal.request_client.writeOpaqueTopLevelSite). Before, an
///    opaque top-level origin had no site: a sandboxed or data: page's
///    requests carried no key, shared the null connection pool with every
///    other such page's and every client-less request's, and bypassed the
///    HTTP cache (GitHub #627, [ruling opq1-1]).
fn settingsTopLevelSite(instance: *runtime.Instance) error{OutOfMemory}!?[]u8 {
    if (try topLevelTupleSite(instance)) |site| return site;
    const top = topLevelWindowForStorage(instance) orelse return null;
    const top_internal = getInternal(top) orelse return null;
    if (!std.mem.eql(u8, effectiveOrigin(top, top_internal), "null")) return null;
    const record = (try @import("dom").global_settings.shareableOriginOf(top)) orelse return null;
    const nonce = (try record.opaqueNonce(top.ctx.browserScope())) orelse return null;
    const request_client = @import("fetch").internal.request_client;
    var buffer: [request_client.opaque_top_level_site_len]u8 = undefined;
    return try instance.ctx.allocator.dupe(u8, request_client.writeOpaqueTopLevelSite(&buffer, nonce));
}

/// Fetch "determine the network partition key" steps 1-4 for a TUPLE
/// top-level origin: its site ("obtain a site"), serialized and OWNED
/// (`instance.ctx.allocator`). Null when that origin is opaque or not a
/// tuple origin - the storage key writes an opaque top-level site as "null"
/// with its nonce beside it (`settingsStorageKey`), the network partition
/// key with its nonce inside it (`settingsTopLevelSite`).
fn topLevelTupleSite(instance: *runtime.Instance) error{OutOfMemory}!?[]u8 {
    var top = instance;
    var depth: usize = 0;
    while (true) : (depth += 1) {
        const internal = getInternal(top) orelse return null;
        const parent = parentWindowOf(internal) orelse break;
        // Bounded, as the secure-context walk is: a cycle is a bug, not a site.
        if (depth >= 64) return null;
        top = parent;
    }
    const top_internal = getInternal(top) orelse return null;
    const origin = effectiveOrigin(top, top_internal);
    if (origin.len == 0 or std.mem.eql(u8, origin, "null")) return null;
    return @import("html").agent_clusters.siteOf(instance.ctx.allocator, origin) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        // An origin with no host (file:) has no site to key by.
        else => null,
    };
}

/// Storage "obtain a storage key for non-storage purposes" for this window's
/// environment settings object, serialized (storage.StorageKey.serialize):
/// its origin; its top-level origin - the top-level traversable's active
/// window's, as `topLevelTupleSite` walks to it - obtained as a site,
/// "null" when opaque; and HTML's "has cross-site ancestor"
/// (`hasCrossSiteAncestor`). The browsers' key, not the Storage Standard's
/// origin-only text (golden rule 2: storage.StorageKey says why). A popup is
/// a top-level traversable: its own origin's site, no cross-site ancestor -
/// so an about:blank popup a third-party frame opens is not that frame's
/// partition (localstorage-about-blank-3P-iframe-opens-3P-window). An
/// about:blank or srcdoc document has its creator's origin, and so its
/// container's site.
///
/// Computed once per environment (its top-level origin and ancestors are
/// fixed while its document lives) and kept on the window until its
/// document changes: BORROWED. Null when the window has no state.
fn settingsStorageKey(instance: *runtime.Instance) error{OutOfMemory}!?[]const u8 {
    const internal = getInternal(instance) orelse return null;
    if (internal.storage_key) |key| return key;
    const allocator = internal.allocator;
    const origin = effectiveOrigin(instance, internal);
    // The top-level origin as a site; an opaque one, or one with no host, is
    // "null" (still ineligible for persistent storage).
    const site = (try topLevelTupleSite(instance)) orelse try instance.ctx.allocator.dupe(u8, "null");
    defer instance.ctx.allocator.free(site);
    var key = storage.StorageKey.initBorrowed(if (origin.len == 0) "null" else origin, site, try hasCrossSiteAncestor(instance));
    if (try @import("dom").global_settings.shareableOriginOf(instance)) |record|
        key.origin_nonce = try record.opaqueNonce(instance.ctx.browserScope());
    if (std.mem.eql(u8, site, "null")) {
        if (topLevelWindowForStorage(instance)) |top| {
            if (try @import("dom").global_settings.shareableOriginOf(top)) |record|
                key.top_level_nonce = try record.opaqueNonce(top.ctx.browserScope());
        }
    }
    internal.storage_key = try key.serialize(allocator);
    return internal.storage_key;
}

fn topLevelWindowForStorage(instance: *runtime.Instance) ?*runtime.Instance {
    var window = instance;
    for (0..64) |_| {
        const internal = getInternal(window) orelse return null;
        window = parentWindowOf(internal) orelse return window;
    }
    return null;
}

/// HTML 8.1.3.2, a window's environment settings object's "has cross-site
/// ancestor" (whatwg/html PR 11133), with its recursion unrolled:
/// "1. If window's navigable's parent is null, then return false. 2-3. If
/// parentDocument's relevant settings object's has cross-site ancestor is
/// true, then return true. 4. If parentDocument's origin is not same site
/// with window's associated Document's origin, then return true. 5. Return
/// false." - true exactly when some window on the way up to the top-level
/// one is cross-site with its parent. Bounded, as the other parent walks.
fn hasCrossSiteAncestor(instance: *runtime.Instance) error{OutOfMemory}!bool {
    var window = instance;
    var depth: usize = 0;
    while (depth < 64) : (depth += 1) {
        const internal = getInternal(window) orelse return false;
        const parent = parentWindowOf(internal) orelse return false;
        const parent_internal = getInternal(parent) orelse return false;
        if (!try sameSiteWindows(parent, parent_internal, window, internal)) return true;
        window = parent;
    }
    // A cycle is a bug, not an ancestor chain: the answer that shares less.
    return true;
}

/// HTML "same site" for two windows' documents' origins: two opaque origins
/// only when they are one origin (one record - dom.origin_record), two tuple
/// origins when their sites are equal (HTML "obtain a site": scheme and
/// registrable domain), an opaque and a tuple origin never.
fn sameSiteWindows(a: *runtime.Instance, a_internal: *InternalState, b: *runtime.Instance, b_internal: *InternalState) error{OutOfMemory}!bool {
    const a_origin = effectiveOrigin(a, a_internal);
    const b_origin = effectiveOrigin(b, b_internal);
    const a_opaque = a_origin.len == 0 or std.mem.eql(u8, a_origin, "null");
    const b_opaque = b_origin.len == 0 or std.mem.eql(u8, b_origin, "null");
    if (a_opaque or b_opaque) {
        if (!(a_opaque and b_opaque)) return false;
        const a_record = @import("dom").global_settings.originRecordOf(a) orelse return false;
        return @import("dom").global_settings.originRecordOf(b) == a_record;
    }
    if (std.mem.eql(u8, a_origin, b_origin)) return true;
    const allocator = a.ctx.allocator;
    const site_of = @import("html").agent_clusters.siteOf;
    const a_site = site_of(allocator, a_origin) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return false,
    };
    defer allocator.free(a_site);
    const b_site = site_of(allocator, b_origin) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return false,
    };
    defer allocator.free(b_site);
    return std.ascii.eqlIgnoreCase(a_site, b_site);
}

/// Permissions 5.1 step 5: the top-level traversable's active document's
/// origin. Use the settings origin, including inherited about:blank origins.
fn settingsTopLevelOrigin(instance: *runtime.Instance) error{OutOfMemory}!?[]u8 {
    const internal = getInternal(instance) orelse return null;
    const top_bc = internal.browsing_context.getTop();
    const top: *runtime.Instance = @ptrCast(@alignCast(top_bc.getActiveWindow() orelse return null));
    const top_internal = getInternal(top) orelse return null;
    const origin = effectiveOrigin(top, top_internal);
    if (origin.len == 0 or std.mem.eql(u8, origin, "null")) return null;
    return try instance.ctx.allocator.dupe(u8, origin);
}

/// The active window of the parent of this window's navigable; null for a
/// top-level traversable.
fn parentWindowOf(internal: *InternalState) ?*runtime.Instance {
    const bc_ptr = @intFromPtr(internal.browsing_context);
    if (bc_ptr == 0 or bc_ptr < 0x1000) return null;
    const parent = internal.browsing_context.parent orelse return null;
    const active = parent.getActiveWindow() orelse return null;
    return @ptrCast(@alignCast(active));
}

/// HTML "set up a window environment settings object", the settings
/// object's cross-origin isolated capability: "true if both of the
/// following hold: realm's agent cluster's cross-origin-isolation mode is
/// "concrete", and window's associated Document is allowed to use the
/// "cross-origin-isolated" feature." The agent cluster's mode is its
/// browsing context group's (BrowsingContext.cross_origin_isolation_mode).
/// The feature check makes no violation report: reading the capability is
/// not an attempted use of a feature (Chromium's
/// LocalDOMWindow::CrossOriginIsolatedCapability checks the policy without
/// reporting).
fn settingsCrossOriginIsolated(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    if (internal.browsing_context.cross_origin_isolation_mode != .concrete) return false;
    const document = internal.document orelse return false;
    return @import("dom").policy_containers.allowedToUseWith(document, .cross_origin_isolated, .{ .report = false }) catch false;
}

/// This window's IDBFactory, made on first use. Its databases are the
/// Browser's (the IndexedDB server, a BrowserScope supplement), shared with
/// every same-origin frame, worker and tab of the Browser.
fn settingsIndexedDB(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (internal.indexeddb_factory) |factory_instance| return factory_instance;
    const factory_instance = try interfaces.IDBFactory.init(internal.allocator, instance.ctx);
    internal.indexeddb_factory = factory_instance;
    return factory_instance;
}

/// This window's CacheStorage, made on first use.
fn settingsCaches(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    if (internal.cache_storage) |caches| return caches.value;
    const caches = try interfaces.CacheStorage.init(internal.allocator, instance.ctx);
    internal.cache_storage = .{ .owner = instance, .value = caches };
    // Kept only once the edge is drawn (lane traceerr1): a child the
    // Window points at with no edge is freed by the first collection after
    // the binding wraps it.
    internal.cache_storage.?.edge.hold(instance, caches) catch |err| {
        internal.cache_storage = null;
        runtime.gc.releaseOwned(caches);
        return err;
    };
    return caches;
}

/// HR-Time: one Performance per global, reached through the settings hook -
/// made on first use and traced from the global. Its time origin is this
/// window's (`settingsTimeOrigin`), not the moment it is made.
fn settingsPerformance(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (internal.own_performance) |own| return own.value;
    const performance = try interfaces.Performance.init(internal.allocator, instance.ctx);
    internal.own_performance = .{ .owner = instance, .value = performance };
    // Kept only once the edge is drawn (lane traceerr1): a child the
    // Window points at with no edge is freed by the first collection after
    // the binding wraps it.
    internal.own_performance.?.edge.hold(instance, performance) catch |err| {
        internal.own_performance = null;
        runtime.gc.releaseOwned(performance);
        return err;
    };
    return performance;
}

/// The time origin of this window's settings object (monotonic ns).
fn settingsTimeOrigin(instance: *runtime.Instance) ?i64 {
    const internal = getInternal(instance) orelse return null;
    return internal.time_origin_ns;
}

/// WebCrypto §10: one Crypto per global, reached through the settings hook.
fn settingsCrypto(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (internal.crypto) |crypto| return crypto.value;
    const crypto = try interfaces.Crypto.init(internal.allocator, instance.ctx);
    internal.crypto = .{ .owner = instance, .value = crypto };
    // Kept only once the edge is drawn (lane traceerr1): a child the
    // Window points at with no edge is freed by the first collection after
    // the binding wraps it.
    internal.crypto.?.edge.hold(instance, crypto) catch |err| {
        internal.crypto = null;
        runtime.gc.releaseOwned(crypto);
        return err;
    };
    return crypto;
}

/// Trusted Types 4.1: one trusted type policy factory per global, reached
/// through the settings hook.
fn settingsTrustedTypes(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (internal.trusted_types) |factory| return factory.value;
    const factory = try interfaces.TrustedTypePolicyFactory.init(internal.allocator, instance.ctx);
    internal.trusted_types = .{ .owner = instance, .value = factory };
    // Kept only once the edge is drawn (lane traceerr1): a child the
    // Window points at with no edge is freed by the first collection after
    // the binding wraps it.
    internal.trusted_types.?.edge.hold(instance, factory) catch |err| {
        internal.trusted_types = null;
        runtime.gc.releaseOwned(factory);
        return err;
    };
    return factory;
}

/// Window's own teardown: the generated chain runs EventTarget's after it.
pub fn deinitOwn(instance: *runtime.Instance) void {
    // The host is freeing the Window: its wrapper must not free it again.
    // The realm's teardown frees the Window before the wrapper cache's, which
    // would otherwise run this deinit a second time.
    engine.platformObjectDestroyed(instance);

    // Clean up Window's own internal state
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        // Its document, as it was: what `forgetWindow` below compares.
        const associated_document = internal.document;

        // The window's Location and History ([SameObject]: one each for the
        // window's life) go WHOLE with it: their destructors, and their
        // storage back from whoever can reach them last (runtime.gc
        // .releaseOwned) - now, or after the realm teardown under way, when
        // no wrapper can; else their wrappers' ends, which return a completed
        // cleanup's storage (the realm's wrapper cache sweep severs a wrapper
        // whose instance goes). Only their destructors used to run here, and
        // the realm's end took the Location's wrapper out of its cache
        // unsevered first: each page kept its Location's slab slot and state
        // block until its Browser ended (lane pageretention1).
        if (internal.location) |loc| {
            runtime.gc.releaseOwned(loc);
            internal.location = null;
        }
        if (internal.history) |history_inst| {
            runtime.gc.releaseOwned(history_inst);
            internal.history = null;
        }

        // The window's document: HTML "destroy a document" for it, if its
        // navigable's end has not run it already - no longer salvageable, its
        // queued tasks removed (step 5), its parser detached, its browsing
        // context null (step 6), so its defaultView answers null and the
        // window no longer keeps its wrapper - then the window's counted
        // reference on it ends (refcount step 5i). The counts decide the rest
        // (refcount step 7b, lane rc7b): a tree nothing else holds is this
        // realm's garbage, freed in the realm's teardown under way
        // (context_manager.removeContextByKey drains it after this), and a
        // node another realm still holds - its script's wrapper, a holder of
        // its own - keeps its tree, whole, until that hold ends, as Blink
        // and WebKit keep a node past its frame's end. The window used to
        // free the tree whatever its counts (dom.node_creation.destroyRoot),
        // and every holder that could name another realm's node needed a
        // generation net for that.
        // The global tasks queued given this window (a task that names the
        // Window: its document is the window's associated Document when it
        // runs) go with the window, without running - "destroy a document"
        // step 5 for the tasks of its last document, which a navigation that
        // reused the window would have handed on.
        if (instance.ctx.getOptionalEventLoop()) |loop| loop.discardDocumentTasks(instance, runtime.SlabAllocator.generationOf(instance));
        if (internal.document) |doc| {
            const document_lifecycle = @import("dom").document_lifecycle;
            if (!document_lifecycle.isDestroyed(doc)) document_lifecycle.destroy(doc);
            @import("dom").document_browsing_context.clearWindow(doc);
        }
        internal.document_ref.release();
        if (internal.document) |doc| {
            // A Window of an ENGINE-LESS realm - a ContextData a test makes
            // with no agent, so no deferred teardown queue (dom.refcount_
            // teardown.queueOf) - has no counts that free anything: there it
            // frees its document's tree itself, as before step 7b. Never in
            // production: a Window is made only as its realm's global object
            // (engine.createWindowRealm's create_global_object: browser
            // Context.createWindow, HTMLIFrameElement's FrameWindow.create),
            // in a realm of an agent.
            if (instance.ctx.agent == null) @import("dom").node_creation.destroyRoot(doc);
            internal.document = null;
        }

        // No browsing context names this Window from here on - its own, or a
        // retired one that kept it (Navigables.forgetWindow) - before
        // `internal.deinit` can free a context the Window owns.
        if (internal.browsing_context.navigables) |navigables| {
            navigables.forgetWindow(@ptrCast(instance), if (associated_document) |d| @ptrCast(d) else null);
        }

        // Its realm lets its tab go (`carryTab`).
        dropTab(instance);
        // And its window agent's state (`carryWindowAgent`).
        dropWindowAgent(instance, internal);

        // The browsing context it shows and does not own: held until now
        // (BrowsingContext.window_holds), released below, once nothing of
        // the Window reads it any more.
        const held_context: ?*BrowsingContext = if (internal.owns_browsing_context) null else internal.browsing_context;
        const scope = instance.ctx.browserScope();

        internal.deinit();
        // Return the block itself, not just what it points to. `internal.deinit()`
        // releases what the state OWNS; the state struct was staying allocated for
        // the life of the process.
        runtime.arenaOf(instance).destroy(InternalState, internal);
        state.own._internal = null;

        // Its hold ends: the context is freed if its owner released it and
        // this was the last Window - else a closed popup's record may go now
        // that its last Window has (dom.auxiliary_navigables.windowEnded).
        if (held_context) |bc| {
            if (!bc.releaseFromWindow()) {
                if (scope) |s| @import("dom").auxiliary_navigables.windowEnded(s, @ptrCast(bc));
            }
        }
    }

    // NOTE: EventTarget.deinit() does NOT call runtime.Instance.deinit() - GC layer handles slab freeing
}

// ============================================================================
// Opener Management Helpers (for window.open() and navigation)
// ============================================================================

/// Set the opener Window for this window.
/// Called when creating an auxiliary browsing context via window.open().
/// Per HTML spec §7.1.5 (creating an auxiliary browsing context):
/// - The new browsing context's opener is set to the opener browsing context
/// - This creates a bidirectional relationship for window.opener access
pub fn setOpener(instance: *runtime.Instance, opener_window: *runtime.Instance) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Keep the opener: its WindowProxy, when it is another realm's - a
    // WindowProxy holder keeps the PROXY (the integrator's ruling of
    // 2026-10-25 on the three-browser probe, Firefox's behaviour; WebKit's
    // Frame keeps WeakPtr<Frame> m_opener, read through its WindowProxy) -
    // and the Window, for when there is no edge to read.
    forgetOpener(instance, internal);
    // The edge first (lane traceerr1): a failed one leaves no opener.
    if (opener_window.ctx != instance.ctx) try engine.traceValueChecked(instance, .{ .instance = opener_window }, opener_slot);
    internal.opener = runtime.window_holders.Link.of(opener_window);

    // Also update the browsing context's opener
    const opener_internal = getInternal(opener_window) orelse return error.InvalidStateError;
    internal.browsing_context.opener = opener_internal.browsing_context;
    // HTML window open step 16.2 SETS the opener browsing context, so an
    // earlier `opener = null` (which `disown` records) no longer hides it:
    // reopening a named frame after disowning restores its opener. Firefox
    // 161 and Safari 27 restore it; Chrome 157 keeps null
    // (crane/or2-named-opener.html subtest 2).
    internal.browsing_context.disowned = false;
}

/// Set the opener with noopener semantics.
/// Per HTML spec, when noopener is specified:
/// - The new browsing context is created with disowned=true
/// - window.opener returns null from the start
pub fn setOpenerNoopener(instance: *runtime.Instance) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Mark as disowned from creation
    internal.browsing_context.disowned = true;
    forgetOpener(instance, internal);
}

/// The member a Window keeps another realm's opener (its WindowProxy) in.
const opener_slot: engine.TracedSlot = .{ .name = "opener" };

/// Let go of the opener `setOpener` kept.
fn forgetOpener(instance: *runtime.Instance, internal: *InternalState) void {
    const link = internal.opener orelse return;
    internal.opener = null;
    if (link.realm != instance.ctx) engine.forgetTracedChild(instance, opener_slot);
}

/// Check if this window has an accessible opener.
/// Returns false if:
/// - No opener was ever set
/// - The opener relationship was disowned
pub fn hasOpener(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    return internal.opener != null and !internal.browsing_context.disowned;
}

/// Get the browsing context for this window (for internal use)
pub fn getBrowsingContext(instance: *runtime.Instance) ?*BrowsingContext {
    const internal = getInternal(instance) orelse return null;
    return internal.browsing_context;
}

/// Set the active window on a browsing context (for cross-module use)
/// This is used by context_manager when creating a Window for an existing
/// BrowsingContext from an iframe.
///
/// Parameters:
/// - bc_ptr: Opaque pointer to a BrowsingContext
/// - window_ptr: Opaque pointer to the Window instance to set as active
pub fn setActiveWindowOnBrowsingContext(bc_ptr: *anyopaque, window_ptr: *anyopaque) void {
    const bc: *BrowsingContext = @ptrCast(@alignCast(bc_ptr));
    bc.setActiveWindow(window_ptr);
}

/// Set the V8 global object that this Window IS bound to (for cross-realm support)
/// Called by context_manager.createWindowBoundToGlobal().
pub fn setBoundV8Global(instance: *runtime.Instance, global: *anyopaque) void {
    if (getInternal(instance)) |internal| {
        internal.bound_v8_global = global;
    }
}

/// Get the V8 global object that this Window IS bound to
/// Returns null if this Window was not created via createWindowBoundToGlobal().
pub fn getBoundV8Global(instance: *runtime.Instance) ?*anyopaque {
    const internal = getInternal(instance) orelse return null;
    return internal.bound_v8_global;
}

/// Replace this Window's browsing context with an existing one.
/// This is used when creating a Window for an iframe that already has a browsing context.
///
/// The iframe's browsing context was created when the iframe was inserted into the DOM
/// (IFrameIntegration.ensureBrowsingContext). When contentWindow is accessed,
/// a Window is created but it needs to use the iframe's EXISTING browsing context,
/// not create a new one.
///
/// This function:
/// 1. Deinitializes the auto-created browsing context
/// 2. Replaces it with the provided one
/// 3. Sets this Window as the active window on the provided context
///
/// Parameters:
/// - instance: The Window instance
/// - bc_ptr: Opaque pointer to the existing BrowsingContext
pub fn replaceBrowsingContext(instance: *runtime.Instance, bc_ptr: *anyopaque) void {
    const internal = getInternal(instance) orelse return;

    // Deinitialize the auto-created browsing context (created by Window.init)
    // Note: We must deinit it because it was allocated during init and we own it
    // - or let go of the one it held.
    if (internal.owns_browsing_context) {
        internal.browsing_context.deinit();
    } else {
        _ = internal.browsing_context.releaseFromWindow();
    }

    // Replace with the existing browsing context (owned by iframe integration)
    // and hold it until this Window's end: the context is freed only when its
    // owner released it and no Window holds it (BrowsingContext.window_holds).
    const existing_bc: *BrowsingContext = @ptrCast(@alignCast(bc_ptr));
    internal.browsing_context = existing_bc;
    existing_bc.holdForWindow();
    // Its realm is of the tab this browsing context is of, from now on.
    carryTab(instance, existing_bc);

    // Mark that we DON'T own this browsing context - iframe cleanup will free it
    // This prevents double-free when both Window.deinit and HTMLIFrameElement.deinit run
    internal.owns_browsing_context = false;

    // Set this Window as the active window on the browsing context
    log.debug("[replaceBrowsingContext] BC={*} Window={*} calling setActiveWindow", .{ existing_bc, instance });
    existing_bc.setActiveWindow(@ptrCast(instance));

    // The window's position and viewport size window.open() set up for the
    // browsing context: every Window it shows reports them.
    applyRequestedWindow(internal);
}

/// dom.window_globals: the Window stops owning the top-level browsing
/// context Window.init made, and hands it to the caller - the host page's
/// top-level traversable keeps it across every Window a navigation makes
/// (lane newwin1). Null when this Window owns none (a frame's, a popup's).
fn releaseBrowsingContext(instance: *runtime.Instance) ?*anyopaque {
    const internal = getInternal(instance) orelse return null;
    if (!internal.owns_browsing_context) return null;
    internal.owns_browsing_context = false;
    // Still read by this Window until its end: held, as any Window holds the
    // context it shows and does not own (BrowsingContext.window_holds).
    internal.browsing_context.holdForWindow();
    // Its realm is of the tab this top-level context is the record of.
    carryTab(instance, internal.browsing_context);
    return @ptrCast(internal.browsing_context);
}

/// The Window's realm carries the tab of `bc`, the browsing context the
/// Window shows from now on (runtime.ContextData.tab_scope; docs/instances.md
/// rule 2: "a realm will carry its Browser's scope and its Tab's scope") - a
/// counted reference, given back at the Window's end (`dropTab`). Called
/// where a Window's browsing context becomes final: a frame's and a popup's
/// as they replace the one Window.init made, a page's as its host takes it.
fn carryTab(instance: *runtime.Instance, bc: *BrowsingContext) void {
    const realm = instance.ctx;
    const tab = bc.tabScope() orelse return;
    if (realm.tab_scope) |held| {
        if (held == tab) return;
        held.release();
    }
    realm.tab_scope = tab.retain();
}

/// The Window ends: its realm is of no tab from here on - the engine keeps a
/// realm's record past its end (an inert one), which must name no tab that
/// may be freed.
fn dropTab(instance: *runtime.Instance) void {
    const realm = instance.ctx;
    const held = realm.tab_scope orelse return;
    realm.tab_scope = null;
    held.release();
}

/// CSSOM View "set up browsing context features", as a Window of the
/// browsing context reports it: the requested position (screenX/screenY)
/// and viewport size (innerWidth/innerHeight), each that was given.
fn applyRequestedWindow(internal: *InternalState) void {
    const requested = internal.browsing_context.requested_window;
    if (requested.x) |x| internal.screen_x = x;
    if (requested.y) |y| internal.screen_y = y;
    if (requested.width) |width| internal.inner_width = width;
    if (requested.height) |height| internal.inner_height = height;
}

/// Set the document associated with this Window.
/// This is called by browser context initialization after creating the Document.
/// The document must be set before frames[index] can work, as the indexed getter
/// needs to access the document to find iframe elements.
pub fn setDocument(instance: *runtime.Instance, document: *runtime.Instance) void {
    const internal = getInternal(instance) orelse return;
    // The document this one replaces - the initial about:blank, when a
    // navigation reuses its Window (HTML "create and initialize a Document
    // object" step 6) - is unloaded and, never salvageable, destroyed: HTML
    // "destroy a document" step 8 sets its browsing context to null. Its
    // defaultView answers null, the window's edge goes to its successor
    // (Document.setDefaultView), and nothing keeps it for the window: Blink
    // detaches the old document and the collector takes it once script lets
    // it go. (It used to be kept, with a pending-activity hold, until the
    // realm ended.)
    if (internal.document) |previous| if (previous != document) {
        @import("dom").document_browsing_context.clearWindow(previous);
        // The window's idle callbacks are the new document's from here
        // (endIdleCallbacks): ended with the replaced document - Crane unloads
        // it, running its cleanup steps, before the new one is set here - or,
        // were its cleanup still to come, ending with that cleanup nothing of
        // the new document's.
        if (!internal.idle.ended) internal.idle.replaced_pending_end = true;
        internal.idle.ended = false;
        // The resize steps' "since the last time these steps were run" is
        // per document: the new one starts with no run.
        internal.resize_seen = null;
    };
    internal.document = document;
    // The Window holds its document counted from here (refcount step 5i),
    // letting go of the one it replaces; the document's born reference is
    // the Window's now, if its creator still offered it.
    internal.document_ref.set(document);
    if (@import("dom").instance_bridge.getNodeBase(@ptrCast(document))) |base| @import("dom").refcount.takeOverCreatorReference(base);
    // A new document is a new environment: its storage key is computed anew.
    if (internal.storage_key) |key| internal.allocator.free(key);
    internal.storage_key = null;
    _ = @import("dom").custom_elements.ensureGlobalRegistry(document) catch {};
    // A Window's associated Document is its browsing context's active
    // document while the Window is that context's active window.
    if (internal.browsing_context.getActiveWindow() == @as(?*anyopaque, @ptrCast(instance))) {
        internal.browsing_context.setActiveDocument(@ptrCast(document), @ptrCast(instance));
    }
    // The engine's realms of this Window read `document` without its getter
    // (lane docfast1, GitHub #556: Blink's [CachedAccessor=kWindowDocument],
    // updated by LocalWindowProxy::UpdateDocumentProperty): each now reads
    // this one - the initial about:blank's replacement included.
    engine.windowDocumentChanged(instance) catch |err| {
        // Only memory: the engine tries again before the realm's next script.
        log.warn("the Window's realms read their new document from their next script on: {s}", .{@errorName(err)});
    };
}

/// Get the WindowProxy for this window
/// Per spec, window.window, window.self, and window.frames all return the WindowProxy.
fn getWindowProxy(instance: *runtime.Instance) typedefs.WindowProxy {
    // For now, WindowProxy is just the window instance pointer
    // In a full implementation, WindowProxy would be a separate object
    // that handles cross-origin access restrictions
    return @ptrCast(instance);
}

// ============================================================================
// Core Window Properties (§7.2.1)
// ============================================================================

/// Getter for window - Returns the WindowProxy object
/// Per spec: The window getter steps are to return this's relevant global object.
pub fn get_window(instance: *runtime.Instance) anyerror!typedefs.WindowProxy {
    return getWindowProxy(instance);
}

/// Getter for self - Same as window
/// Per spec: The self getter steps are to return this's relevant global object.
pub fn get_self(instance: *runtime.Instance) anyerror!typedefs.WindowProxy {
    return getWindowProxy(instance);
}

/// Getter for document
/// Per spec: Returns the Document associated with this window.
///
/// Security: Per HTML spec §7.2.3.1, accessing document cross-origin throws SecurityError.
/// This applies to sandboxed iframes without allow-same-origin which have opaque origins.
pub fn get_document(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // [cross_origin_objects]: the engine runs HTML 7.2.1's checks itself -
    // a cross-origin `w.document` fails its access check, and WebIDL's
    // "perform a security check" refuses the getter a cross-origin `this` -
    // so the getter's steps are only "return this's associated Document".
    if (comptime engine.capabilities.cross_origin_objects != .unsupported) {
        return internal.document orelse error.NotImplemented;
    }

    // The declared fallback, for an engine that runs no cross-origin checks.
    // Cross-origin security check per HTML spec §7.2.3.1
    // "document" is NOT a cross-origin accessible property of Window.
    // If the accessor (current context) is cross-origin with this Window,
    // we must throw SecurityError.
    //
    // This check is essential for sandbox security: sandboxed iframes without
    // allow-same-origin have opaque origins ("null") that never match the parent's
    // origin, so `parent.document` must throw SecurityError.
    //
    // The accessor is the window whose script reads `document`: the
    // incumbent realm's (the realm of the script that made the call - the
    // getter itself runs in this window's realm, so the current realm is not
    // it), or with no script on the stack the current realm's. Neither - an
    // internal call - is allowed below.
    const accessor_window: ?*runtime.Instance = windowOfRealm(engine.incumbentRealm() orelse engine.currentRealm());

    // Safety check: if accessing own document (same Window), always allow.
    // This handles initialization cases where the entered context might not
    // be fully set up, but the access is clearly same-origin (self-access).
    if (accessor_window) |aw| {
        if (aw == instance) return internal.document orelse error.NotImplemented;
        // IsPlatformObjectSameOrigin: the accessor's origin and this window's
        // must be same origin-domain - which document.domain can make two
        // different origins.
        if (!sameOriginDomain(aw, instance)) return error.SecurityError;
    } else if (std.mem.eql(u8, effectiveOrigin(instance, internal), "null")) {
        // No accessor window at all - an internal call - reaches a window
        // with an opaque origin only from itself.
        return error.SecurityError;
    }

    return internal.document orelse error.NotImplemented;
}

/// HTML "same origin-domain" for two windows' origins - their documents'.
/// A document whose origin is its creator's - about:blank, about:srcdoc, a
/// javascript: URL's result - holds its creator's origin record, so one
/// record on both sides is one origin (step 1, or 2 with identical
/// domains), and a domain set through either document is both documents'.
/// Spec: https://html.spec.whatwg.org/multipage/browsers.html#same-origin-domain
fn sameOriginDomain(a: *runtime.Instance, b: *runtime.Instance) bool {
    const a_internal = getInternal(a) orelse return false;
    const b_internal = getInternal(b) orelse return false;
    return @import("dom").origin_record.sameOriginDomain(
        .{ .serialized = effectiveOrigin(a, a_internal), .record = settingsOriginRecord(a) },
        .{ .serialized = effectiveOrigin(b, b_internal), .record = settingsOriginRecord(b) },
    );
}

/// Getter for name - The window's target name
/// Per spec: Returns the navigable's target name, or "" without a navigable.
/// Note: Returns owned DOMString - interface layer will free after V8 conversion.
pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // HTML name getter steps 1-2: a Window without a navigable has no name.
    const navigable = navigableOf(instance, internal) orelse return runtime.DOMString.initInterned("");
    return try runtime.DOMString.initDupe(instance.ctx.allocator, navigable.target_name);
}

/// Getter for location
/// Per spec: Returns the Location object for this window.
pub fn get_location(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (internal.location) |location| return location;
    // HTML 7.2.1: every Window has a Location object. One the host did not
    // make with the Window is made now, in the Window's realm - its relevant
    // global is this Window (Location.init reads it from the realm record).
    const location = try interfaces.Location.init(internal.allocator, instance.ctx);
    // Kept by an edge from this Window's global object, as DOMWindow::Trace
    // visits location_ - and only once the edge is drawn (lane traceerr1):
    // a Location the Window points at with no edge would be freed by the
    // first collection after the binding wraps it.
    engine.traceChildChecked(instance, location, location_slot) catch |err| {
        runtime.gc.releaseOwned(location);
        return err;
    };
    internal.location = location;
    return location;
}

/// The Window's members its global object keeps by an edge
/// (engine.TracedSlot: a key, never a property script can see).
const location_slot: engine.TracedSlot = .{ .name = "location" };
const history_slot: engine.TracedSlot = .{ .name = "history" };

/// Getter for history
/// Per spec: Returns the History object for this window.
/// Lazily creates the History instance on first access.
pub fn get_history(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Return cached instance if already created
    if (internal.history) |history| {
        return history;
    }

    // Lazily create the History instance: this window's, and of the
    // window's navigable - whose traversable holds the session history it
    // reads (construction arguments).
    const history = try interfaces.History.initWith(internal.allocator, instance.ctx, .{
        .window = instance,
        .browsing_context = internal.browsing_context,
    });
    // Kept by an edge from this Window's global object, as
    // LocalDOMWindow::Trace visits history_ - and only once the edge is
    // drawn (lane traceerr1). The edge hangs on THIS Window's global object
    // even after a navigation handed its WindowProxy on to a new Window
    // (protocol_realms.tracedEdgeHolderOfWindow: the realm's own retained
    // store), so an old Window's History made late never replaces the new
    // Window's edge.
    engine.traceChildChecked(instance, history, history_slot) catch |err| {
        runtime.gc.releaseOwned(history);
        return err;
    };

    // Cache for future access
    internal.history = history;
    return history;
}

/// Getter for navigation
/// Per spec: Returns the Navigation object for this window.
///
/// "Each Window has an associated navigation API, which is a Navigation
/// object. Upon creation of the Window object, its navigation API must be set
/// to a new Navigation object created in the Window object's relevant
/// realm." Made on first use here - nothing can observe the difference -
/// and kept by the Window (an edge from its global object), as Blink traces
/// navigation_ from LocalDOMWindow.
pub fn get_navigation(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (internal.navigation) |navigation| return navigation;
    const navigation = try interfaces.Navigation.init(internal.allocator, instance.ctx);
    // Kept only once the edge is drawn (lane traceerr1): a failed edge
    // leaves no Navigation the Window points at, and the next read makes one.
    engine.traceChildChecked(instance, navigation, .{ .name = "navigation" }) catch |err| {
        runtime.gc.releaseOwned(navigation);
        return err;
    };
    internal.navigation = navigation;
    return navigation;
}

/// Getter for customElements
/// Per spec: Returns the CustomElementRegistry for this window.
/// HTML 4.13.4: return the associated Document's global registry.
pub fn get_customElements(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return @import("dom").custom_elements.ensureGlobalRegistry(internal.document orelse return error.InvalidStateError);
}

// ============================================================================
// BarProp Properties (§7.2.2)
// ============================================================================

/// HTML §7.2.2.2: "The locationbar attribute must return the location bar
/// BarProp object" - and each of menubar, personalbar, scrollbars,
/// statusbar and toolbar its own BarProp object - made on first read.
fn barProp(instance: *runtime.Instance, comptime field: []const u8) !*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (@field(internal, field)) |bar| return bar;
    const bar = try interfaces.BarProp.init(instance.ctx.allocator, instance.ctx);
    // Kept only once the edge is drawn (lane traceerr1): a first read whose
    // wrap ran out of memory kept the BarProp with no edge, and the next
    // read handed it to script for a collection to free under the Window.
    engine.traceChildChecked(instance, bar, .{ .name = field }) catch |err| {
        runtime.gc.releaseOwned(bar);
        return err;
    };
    @field(internal, field) = bar;
    return bar;
}

pub fn get_locationbar(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return barProp(instance, "locationbar");
}

pub fn get_menubar(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return barProp(instance, "menubar");
}

pub fn get_personalbar(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return barProp(instance, "personalbar");
}

pub fn get_scrollbars(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return barProp(instance, "scrollbars");
}

pub fn get_statusbar(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return barProp(instance, "statusbar");
}

pub fn get_toolbar(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return barProp(instance, "toolbar");
}

/// Getter for status - The status bar text
/// Note: Returns owned DOMString - interface layer will free after V8 conversion.
pub fn get_status(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return try runtime.DOMString.initDupe(instance.ctx.allocator, internal.status);
}

// ============================================================================
// Window State Properties
// ============================================================================

/// Getter for closed
/// Per spec: Returns true if the browsing context has been discarded.
pub fn get_closed(instance: *runtime.Instance) anyerror!bool {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // "Return true if this's navigable is null or its is closing is true;
    // otherwise false."
    const navigable = navigableOf(instance, internal) orelse return true;
    return internal.closed or navigable.is_closing;
}

/// HTML "a Window's navigable": "the navigable whose active document is the
/// Window's associated Document's, or null if there is no such navigable."
/// Null for a Window a navigation replaced - its browsing context's active
/// window is its successor - and for one whose navigable was destroyed: its
/// container removed (BrowsingContext.discard) or an ancestor's, which closes
/// every descendant, or a top-level traversable definitely closed. HTML
/// "destroy a document" sets the document state's document to null, so the
/// navigable has no active document left that is this Window's. Blink's
/// DOMWindow::parent()/top() answer null for a detached frame (no GetFrame()).
/// A browsing context that has no active window yet (a Window being made) is
/// this Window's.
///
/// When a removed frame's Window loses its navigable - so parent, top,
/// opener, length and closed with it (lane nav2 batch 10's design):
/// "destroy a document" steps 6-7 for its associated Document, after that
/// document's pagehide and unload. Crane's dom.navigables.destroyChildNavigable
/// unloads the whole subtree (children first), then destroys it (children
/// first), then discards the browsing context (BrowsingContext.discard: it
/// leaves its parent and close() cascades to every descendant), with no
/// script between the destroy and the discard. Blink's order: LocalFrame::
/// DetachImpl dispatches unload, detaches the child frames, then
/// DomWindow()->FrameDestroyed() (DisconnectFromFrame: GetFrame() null), all
/// inside the removal. So the test is the browsing context's, never the
/// Window's own Document - a Window kept for the document replacing its
/// initial about:blank holds that destroyed document while the new one is
/// made, and a service worker client made then reads parent and opener for
/// its frame type - nor the container's - a removed frame's unload handlers
/// run with the container already disconnected and post to window.parent
/// (fetch/api/cors/cors-keepalive.any.js). Batch 9 tried both and lost those
/// readers; the Crane tests nav2b10-sw-frame-type-reused-window,
/// nav2b10-removed-frame-unload-sees-parent and
/// nav2b10-removed-frame-detached-at-once pin all three.
fn navigableOf(instance: *runtime.Instance, internal: *InternalState) ?*BrowsingContext {
    const bc_ptr = @intFromPtr(internal.browsing_context);
    if (bc_ptr == 0 or bc_ptr < 0x1000) return null;
    const bc = internal.browsing_context;
    if (bc.orphaned or bc.is_closed) return null;
    if (bc.getActiveWindow()) |active| {
        if (active != @as(*anyopaque, @ptrCast(instance))) return null;
    }
    return bc;
}

/// Getter for frames - Same as window
/// Per spec: The frames getter steps are to return this's relevant global object.
pub fn get_frames(instance: *runtime.Instance) anyerror!typedefs.WindowProxy {
    return getWindowProxy(instance);
}

/// HTML "document-tree child navigables", steps 1–5, supplies membership,
/// excluding shadow trees. A replaced or destroyed Window has none of its
/// successor's list. Window indices retain navigable insertion order.
fn documentTreeChildNavigables(instance: *runtime.Instance, internal: *InternalState, allocator: std.mem.Allocator) std.ArrayListUnmanaged(@import("dom").navigables.ChildNavigable) {
    const navigable = navigableOf(instance, internal) orelse return .empty;
    const document = internal.document orelse blk: {
        const raw = navigable.getActiveDocument() orelse return .empty;
        break :blk @as(*runtime.Instance, @ptrCast(@alignCast(raw)));
    };
    // Membership and order: dom.navigables (the engine adapter's indexed
    // interceptor walks the same list).
    return @import("dom").navigables.documentTreeChildNavigables(navigable, document, allocator);
}

/// Getter for length - Number of document-tree child navigables.
pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // "Return this's associated Document's document-tree child navigables's
    // size." A Window with no navigable has a destroyed document, whose child
    // navigables were destroyed with it - the context's list is its
    // successor's.
    var children = documentTreeChildNavigables(instance, internal, internal.allocator);
    defer children.deinit(internal.allocator);
    return @intCast(children.items.len);
}

/// Indexed getter for frames[index] access
/// Per HTML spec §7.4.3.1 (WindowProxy [[GetOwnProperty]]):
/// - frames[0] should return first child iframe's contentWindow
/// - Returns null if index >= children.length
///
/// This enables `window.frames[0]`, `window[0]`, etc. to access child browsing contexts.
/// The getter is anonymous (specs/supplementary/WindowIndexedGetter.idl): no
/// `window.item()` method exists, as in every browser.
/// Spec: https://html.spec.whatwg.org/#windowproxy-getownproperty
pub fn call_getter__1(instance: *runtime.Instance, index: u32) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;
    // The document-tree child navigables are some of the navigable's
    // children: an index past their number names none, answered without
    // walking the document for the list (every `window[i]` past the frames;
    // lane blk3's focused cost window, 2026-11-18).
    const navigable = navigableOf(instance, internal) orelse return null;
    if (index >= navigable.children.items.len) return null;
    // The document-tree child navigables of this's associated Document: none
    // once it has no navigable (see get_length).
    var children = documentTreeChildNavigables(instance, internal, internal.allocator);
    defer children.deinit(internal.allocator);

    // Out of bounds check
    if (index >= children.items.len) {
        return null;
    }

    // Get the child browsing context's Window
    const child_ctx = children.items[index].browsing_context;
    const child_window = child_ctx.getActiveWindow() orelse return null;
    // window[i] reaches the child's Window: a host announces its context now.
    child_ctx.touchedByScript();

    // Cast the InstancePtr (anyopaque) to runtime.Instance
    return @ptrCast(@alignCast(child_window));
}

/// Getter for top - The topmost browsing context
/// Per spec: Returns the WindowProxy of the top-level traversable.
pub fn get_top(instance: *runtime.Instance) anyerror!?typedefs.WindowProxy {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // "1. If this's navigable is null, then return null."
    const navigable = navigableOf(instance, internal) orelse return null;
    // "2. Return this's navigable's top-level traversable's active
    // WindowProxy."
    const top = navigable.getTop();
    if (top == navigable) return getWindowProxy(instance);
    const top_window = top.getActiveWindow() orelse return null;
    return @ptrCast(@alignCast(top_window));
}

/// Getter for opener
/// Per spec: Returns the WindowProxy of the opener browsing context.
pub fn get_opener(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // "1. Let current be this's browsing context. 2. If current is null, then
    // return null." A destroyed document's browsing context is null ("destroy
    // a document" step 8): a Window with no navigable has none.
    if (navigableOf(instance, internal) == null) return runtime.JSValue.jsNull;

    // If disowned, return null
    if (internal.browsing_context.disowned) {
        return runtime.JSValue.jsNull;
    }

    // HTML: the opener is the browsing context's opener browsing context's
    // WindowProxy - so its ACTIVE window, which a navigation of the opener
    // replaces; the Window that called open() may be gone from it. "3. If
    // current's opener browsing context is null, then return null": an
    // opener whose browsing context was freed is gone, whatever Window open()
    // kept (Blink's OpenedFrameTracker clears the opener when the opener
    // frame detaches).
    const opener_bc = internal.browsing_context.opener orelse return runtime.JSValue.jsNull;
    {
        // An opener whose traversable was closed - its browsing context
        // discarded - is no opener: null, as in Blink (Frame::Detach disposes
        // the OpenedFrameTracker, which clears every openee's opener) and
        // Gecko (BrowsingContext::GetOpener answers null for a discarded
        // context). The popup lives on, a top-level traversable of its own.
        if (opener_bc.is_closed) return runtime.JSValue.jsNull;
        if (opener_bc.getActiveWindow()) |active| {
            return runtime.JSValue.fromInstanceAnyopaque(active);
        }
    }

    // Return opener if set - opener is a stored Window instance pointer
    // Use fromInstanceAnyopaque for legacy anyopaque instance pointers
    if (internal.opener) |link| {
        if (link.realm != instance.ctx) {
            if (engine.tracedValue(instance, opener_slot)) |held| return held.take();
        }
        if (link.get()) |opener| return .{ .instance = opener };
    }

    // Return null for no opener
    return runtime.JSValue.jsNull;
}

/// Getter for parent
/// Per spec: Returns the WindowProxy of the parent browsing context.
pub fn get_parent(instance: *runtime.Instance) anyerror!?typedefs.WindowProxy {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // "1. Let navigable be this's navigable. 2. If navigable is null, then
    // return null."
    const navigable = navigableOf(instance, internal) orelse return null;
    // "3. If navigable's parent is not null, then set navigable to
    // navigable's parent. 4. Return navigable's active WindowProxy."
    const parent = navigable.parent orelse return getWindowProxy(instance);
    const parent_window = parent.getActiveWindow() orelse return null;
    return @ptrCast(@alignCast(parent_window));
}

/// Getter for frameElement
/// Per spec: Returns the Element in which this window is nested, if any.
pub fn get_frameElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;

    // Steps 1-4: "Let current be this's node navigable. If current is null,
    // then return null. Let container be current's container. If container is
    // null, then return null."
    const container = containerOf(instance) orelse return null;

    // Step 5: "If container's node document's origin is not same
    // origin-domain with the current settings object's origin, then return
    // null." The current settings object is this getter's, the window's own.
    const container_document = (interfaces.Node.get_ownerDocument(container) catch null) orelse return null;
    const container_window = (interfaces.Document.get_defaultView(container_document) catch null) orelse return null;
    if (!sameOriginDomain(container_window, instance)) return null;

    // Step 6: "Return container."
    return container;
}

/// The container of `window`'s navigable (navigable_container's
/// implementation): the element its browsing context records, or null.
///
/// HTML's "this's node navigable" (frameElement step 1) is the navigable
/// whose active document is this Window's associated Document: none for a
/// Window its navigable navigated away from (`navigableOf`), whose old realm
/// still reaches it contextually (lane v8up b3e: the receiver rule gives an
/// old realm's contextual reads its OWN Window, design 2.3). Its frameElement
/// is null then. Probe tmp/probes/v8up-oldwin3/ (2026-11-11): Safari 27 null;
/// Firefox 159 throws (NS_ERROR_XPC_SECURITY_MANAGER_VETO); Chrome 157 reads
/// the NEW Window there and answers the iframe - all three differ, so the
/// spec's steps decide (golden rule 2; the integrator's ruling, 2026-11-11).
/// The browsing context alone answered the iframe for the old Window too.
fn containerOf(window: *runtime.Instance) ?*runtime.Instance {
    const internal = getInternal(window) orelse return null;
    const navigable = navigableOf(window, internal) orelse return null;
    const container = navigable.container orelse return null;
    return @ptrCast(@alignCast(container));
}

/// Getter for navigator
/// Per spec: Returns the Navigator object for this window.
///
/// [SameObject]: the page's Window is given its Navigator by the browser
/// context; a frame's or popup's Window - and the Window a navigation left
/// behind, which script in its realm still reaches - makes its own on first
/// use, in its own realm. The Window keeps that one by an edge from its
/// global object (engine.traceChild), as Blink traces navigator_ from
/// LocalDOMWindow: unkept, its weak wrapper would let a collection free the
/// Navigator under this pointer.
pub fn get_navigator(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (internal.navigator) |navigator| return navigator;
    const navigator = try interfaces.Navigator.init(internal.allocator, instance.ctx);
    // Kept only once the edge is drawn (lane traceerr1).
    engine.traceChildChecked(instance, navigator, .{ .name = "navigator" }) catch |err| {
        runtime.gc.releaseOwned(navigator);
        return err;
    };
    internal.navigator = navigator;
    return navigator;
}

/// Getter for clientInformation - Same as navigator
/// Per spec: Returns the Navigator object (legacy alias).
pub fn get_clientInformation(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return get_navigator(instance);
}

/// HTML 7.1.2 originAgentCluster: "return the surrounding agent's agent
/// cluster's is origin-keyed". The surrounding agent is this window's
/// whenever script can reach this getter: a window it reaches is same
/// origin-domain with it, and so in its agent cluster.
///
/// The cluster is origin-keyed when "obtain a similar-origin window agent"
/// keyed it by the document's origin: the origin is opaque, the group is
/// cross-origin isolated, or the group's historical agent cluster key map
/// says so - as the navigation that created a document of this origin in
/// this window's browsing context group recorded it (dom.agent_cluster_keys).
pub fn get_originAgentCluster(instance: *runtime.Instance) anyerror!bool {
    const internal = getInternal(instance) orelse return false;
    return @import("dom").agent_cluster_keys.isOriginKeyed(
        runtime.BrowserScope.ofInstance(instance),
        internal.browsing_context.virtual_group_id,
        effectiveOrigin(instance, internal),
        // Step 3 keys by origin in a cross-origin isolated GROUP ("logical"
        // or "concrete"), whatever the capability says.
        internal.browsing_context.groupIsCrossOriginIsolated(),
    );
}

/// Getter for viewport
pub fn get_viewport(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for cookieStore
/// Cookie Store spec: Returns the CookieStore object for this window.
/// https://cookiestore.spec.whatwg.org/#dom-window-cookiestore
///
/// The cookieStore attribute is only available in secure contexts (HTTPS, localhost).
pub fn get_cookieStore(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // A new object each call: the generated [SameObject] cache is the one
    // copy, made per miss (codegen same_object_children.zig). A second copy
    // here, never freed, kept an object whose first wrap failed until the
    // Browser ended (lane keptchild1, queue 116).
    // Create the CookieStore WebIDL instance. In a non-secure context the
    // attribute is not exposed at all ([SecureContext]); until that exposure
    // lands, its getter answers - throwing here broke every page that reads
    // each property of `window` (webidl/ecmascript-binding/
    // attributes-accessors-unique-function-objects.html) - and the store's
    // operations reject.
    const cookie_store_instance = interfaces.CookieStore.initWith(
        internal.allocator,
        instance.ctx,
        .{ .is_secure_context = secureContext(instance, 0) },
    ) catch {
        return error.OutOfMemory;
    };
    return cookie_store_instance;
}

/// Getter for credentialless
pub fn get_credentialless(instance: *runtime.Instance) anyerror!bool {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for speechSynthesis
pub fn get_speechSynthesis(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for fence
pub fn get_fence(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = instance;
    return null;
}

/// Getter for documentPictureInPicture
pub fn get_documentPictureInPicture(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for event
/// Spec: https://html.spec.whatwg.org/multipage/nav-history-apis.html#dom-window-event
/// "return this's current event" - the event whose listener is running in this
/// Window's realm (set by EventTarget's inner invoke), else undefined.
pub fn get_event(instance: *runtime.Instance) anyerror!typedefs.EventOrUndefined {
    const internal = getInternal(instance) orelse return .undefined;
    const event = internal.current_event orelse return .undefined;
    return .{ .event = event };
}

/// dom.window_globals.swapCurrentEvent: set this Window's current event to
/// `event` and return the previous one. A Window torn down keeps none.
fn swapCurrentEvent(instance: *runtime.Instance, event: ?*runtime.Instance) ?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;
    const previous = internal.current_event;
    internal.current_event = event;
    return previous;
}

/// dom.window_globals.location: the Location this Window has made, or null
/// - none made yet, or torn down. Makes none (get_location does).
fn locationOf(instance: *runtime.Instance) ?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;
    return internal.location;
}

/// Getter for orientation
pub fn get_orientation(instance: *runtime.Instance) anyerror!i16 {
    _ = instance;
    return error.NotImplemented;
}

/// HTML 16.3.3: return an External object. The generated [SameObject] getter
/// owns the cache and traces its child, including reads made from native code.
pub fn get_external(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.External.init(instance.ctx.allocator, instance.ctx);
}

/// Getter for screen
/// Per CSSOM View spec: Returns the Screen object for this window.
pub fn get_screen(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // A new object each call: the generated [SameObject] cache is the one
    // copy, made per miss (codegen same_object_children.zig). A second copy
    // here, never freed, kept an object whose first wrap failed until the
    // Browser ended (lane keptchild1, queue 116).
    return try interfaces.Screen.init(internal.allocator, instance.ctx);
}

/// Getter for visualViewport - CSSOM View 4: "If the associated document is
/// fully active, the visualViewport attribute must return the VisualViewport
/// object associated with the Window object's associated document.
/// Otherwise, it must return null."
///
/// Golden rule 2 [ruling survey1-7]: all three browsers return the
/// VisualViewport whether or not the document is fully active - a removed
/// iframe's window answers the same object it answered before, and one that
/// never read it before answers one too (Chrome 157, Firefox 161, Safari
/// 27.0, probed 2026-12-10). The null step came with the WICG draft (2018,
/// WICG/visual-viewport#56) and no browser takes it, so no newer spec is
/// involved. The object's members read 0 for an inactive document instead
/// (VisualViewport.zig). It is made in this Window's realm and kept by the
/// generated [SameObject] cache, as Screen is.
pub fn get_visualViewport(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return try interfaces.VisualViewport.init(internal.allocator, instance.ctx);
}

// ============================================================================
// CSSOM View Properties (CSSOM View Module)
// ============================================================================

/// Getter for innerWidth
/// Per spec: Returns the viewport width in CSS pixels.
pub fn get_innerWidth(instance: *runtime.Instance) anyerror!i32 {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (topLevelViewport(internal)) |viewport| return viewport.width;
    return internal.inner_width;
}

/// HTML "update the rendering" step 8, CSSOM View "run the resize steps" for
/// `document`: "If doc's viewport has had its width or height changed (e.g.
/// as a result of the user resizing the browser window ...) since the last
/// time these steps were run, fire an event named resize at the Window object
/// associated with doc." The viewport is innerWidth x innerHeight: a
/// top-level traversable's window as the platform (window_rect_changed) or a
/// host's override reports it (src/browser/viewport.zig, which asks for the
/// frame). The first run for a document records its size, firing nothing.
fn resizeStep(document: *runtime.Instance, frame: @import("dom").update_the_rendering.Frame) void {
    _ = frame;
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return;
    const internal = getInternal(window) orelse return;
    const size: [2]i32 = .{ get_innerWidth(window) catch return, get_innerHeight(window) catch return };
    const seen = internal.resize_seen;
    internal.resize_seen = size;
    const last = seen orelse return;
    if (last[0] == size[0] and last[1] == size[1]) return;
    // "Fire an event named resize": an Event, not bubbling, not cancelable.
    @import("dom").navigables.fireSimpleEvent(window, "resize");
}

/// The viewport of a top-level traversable's Window, as the host's override
/// or the platform's window reports it (BrowsingContext.traversableViewport);
/// null for a child navigable's Window - its viewport is its container's box
/// - and while neither is known.
fn topLevelViewport(internal: *InternalState) ?html_core.window.browsing_context.ViewportSize {
    if (internal.browsing_context.parent != null) return null;
    return internal.browsing_context.traversableViewport();
}

/// Getter for innerHeight
/// Per spec: Returns the viewport height in CSS pixels.
pub fn get_innerHeight(instance: *runtime.Instance) anyerror!i32 {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (topLevelViewport(internal)) |viewport| return viewport.height;
    return internal.inner_height;
}

/// Getter for scrollX
/// Per spec: Returns the X scroll offset.
pub fn get_scrollX(instance: *runtime.Instance) anyerror!f64 {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.scroll_x;
}

/// Getter for pageXOffset - Same as scrollX
/// Per spec: Legacy alias for scrollX.
pub fn get_pageXOffset(instance: *runtime.Instance) anyerror!f64 {
    return get_scrollX(instance);
}

/// Getter for scrollY
/// Per spec: Returns the Y scroll offset.
pub fn get_scrollY(instance: *runtime.Instance) anyerror!f64 {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.scroll_y;
}

/// Getter for pageYOffset - Same as scrollY
/// Per spec: Legacy alias for scrollY.
pub fn get_pageYOffset(instance: *runtime.Instance) anyerror!f64 {
    return get_scrollY(instance);
}

/// Getter for screenX
/// Per spec: Returns the X position of the window on the screen.
pub fn get_screenX(instance: *runtime.Instance) anyerror!i32 {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // The window's (its tab's window rect: the platform's, a host's - CDP
    // Browser.setWindowBounds -, or moveTo's), else this Window's own.
    if (tabWindowRect(internal)) |rect| return rect.x;
    return internal.screen_x;
}

/// The rect of the window this Window's tab is shown in, once one is known
/// (html BrowsingContext.window_rect); null for a Window with no browsing
/// context or a tab with no rect yet.
fn tabWindowRect(internal: *InternalState) ?html_core.window.browsing_context.WindowRect {
    if (internal.closed) return null;
    return internal.browsing_context.windowRect();
}

/// moveTo/moveBy/resizeTo/resizeBy: the tab's window takes `rect` when it
/// has one (BrowsingContext.requestWindowRect), its resize steps at the next
/// rendering opportunity; else this Window's own fields do.
fn moveOrResize(instance: *runtime.Instance, internal: *InternalState, rect: html_core.window.browsing_context.WindowRect) void {
    _ = instance;
    if (internal.browsing_context.requestWindowRect(rect)) {
        // A headless window's size is its viewport: the resize steps run at
        // the next rendering opportunity.
        const document = internal.document orelse return;
        @import("dom").update_the_rendering.requestFrame(document);
        return;
    }
    internal.screen_x = rect.x;
    internal.screen_y = rect.y;
    internal.outer_width = rect.width;
    internal.outer_height = rect.height;
}

/// The window's rect as this Window reports it now.
fn currentWindowRect(internal: *InternalState) html_core.window.browsing_context.WindowRect {
    return tabWindowRect(internal) orelse .{ .x = internal.screen_x, .y = internal.screen_y, .width = internal.outer_width, .height = internal.outer_height };
}

/// Getter for screenLeft - Same as screenX
/// Per spec: Legacy alias for screenX.
pub fn get_screenLeft(instance: *runtime.Instance) anyerror!i32 {
    return get_screenX(instance);
}

/// Getter for screenY
/// Per spec: Returns the Y position of the window on the screen.
pub fn get_screenY(instance: *runtime.Instance) anyerror!i32 {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (tabWindowRect(internal)) |rect| return rect.y;
    return internal.screen_y;
}

/// Getter for screenTop - Same as screenY
/// Per spec: Legacy alias for screenY.
pub fn get_screenTop(instance: *runtime.Instance) anyerror!i32 {
    return get_screenY(instance);
}

/// Getter for outerWidth
/// Per spec: Returns the width of the window including chrome.
pub fn get_outerWidth(instance: *runtime.Instance) anyerror!i32 {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (tabWindowRect(internal)) |rect| return rect.width;
    return internal.outer_width;
}

/// Getter for outerHeight
/// Per spec: Returns the height of the window including chrome.
pub fn get_outerHeight(instance: *runtime.Instance) anyerror!i32 {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (tabWindowRect(internal)) |rect| return rect.height;
    return internal.outer_height;
}

/// Getter for devicePixelRatio
/// Per spec: Returns the ratio of CSS pixels to physical pixels.
pub fn get_devicePixelRatio(instance: *runtime.Instance) anyerror!f64 {
    // CSSOM View: the output device's pixel ratio - the tab's screen, an
    // emulated device's scale first (html.screen_info; CDP
    // Emulation.setDeviceMetricsOverride's deviceScaleFactor).
    if (getInternal(instance) == null) return error.InvalidStateError;
    return @import("html").screen_info.ofWindow(instance).device_pixel_ratio;
}

/// Getter for launchQueue
pub fn get_launchQueue(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for portalHost
pub fn get_portalHost(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = instance;
    return null;
}

/// Getter for sessionStorage
/// HTML Standard § 12.2.2
/// Returns the Storage object for this browsing context's session storage area.
fn sessionStorageOf(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Return cached instance if available
    if (internal.session_storage) |storage_instance| {
        return storage_instance;
    }

    // Storage "obtain a session storage bottle map": the session storage
    // shed is the top-level traversable's, and in it the storage key - the
    // origin, the top-level site and the has-cross-site-ancestor bit
    // (`settingsStorageKey`) - picks the shelf. So every same-origin,
    // same-partition document of one tab shares it: a frame and its parent,
    // and the Windows a frame's navigations make one after another; the
    // origin framed under another top-level site does not. A popup's
    // traversable starts with a copy of its opener's shed
    // (`newTopLevelTraversable`).
    // "Obtain a session storage bottle map" step 1: "obtain a storage key"
    // with the environment - failure, a SecurityError, for an opaque origin;
    // a file: document's key is the browsers' (dom.global_settings
    // storageKeyOf).
    const key = (try @import("dom").global_settings.storageKeyOf(instance)) orelse return error.SecurityError;

    // The traversable's shed is its tab's (Storage 4.3: "A traversable
    // navigable holds a storage shed"; runtime.TabScope), which the
    // Window's realm carries: a realm of no tab - no Browser made it, or its
    // tab closed - has none: "the user agent is configured to not allow"
    // storage.
    const shed = @import("dom").browser_state.sessionStorageShedOf(instance.ctx) orelse return error.SecurityError;

    // Create the backend storage for this origin and browsing context
    const backend = internal.allocator.create(WebStorage) catch return error.OutOfMemory;
    errdefer internal.allocator.destroy(backend);

    backend.* = getSessionStorageBackend(internal.allocator, shed, key) catch |err| {
        // Note: errdefer above handles cleanup, just return the error
        return switch (err) {
            web_storage.StorageError.SecurityError => error.SecurityError,
            web_storage.StorageError.OutOfMemory => error.OutOfMemory,
            else => error.InvalidStateError,
        };
    };

    // Create the WebIDL Storage instance wrapping the backend, which the
    // Window owns, not the Storage instance.
    const storage_instance = interfaces.Storage.initWith(internal.allocator, instance.ctx, .{
        .storage = backend,
        .owns_storage = false,
    }) catch {
        // The errdefer above destroys the block; freed here too, it was
        // freed twice.
        backend.deinit();
        return error.OutOfMemory;
    };

    // Kept only once the edge is drawn (lane traceerr1): the Storage goes,
    // and its backend with it (the errdefer above frees the block).
    engine.traceChildChecked(instance, storage_instance, .{ .name = "sessionStorage" }) catch |err| {
        runtime.gc.releaseOwned(storage_instance);
        backend.deinit();
        return err;
    };

    // Cache both
    internal.session_storage_backend = backend;
    internal.session_storage = storage_instance;

    return storage_instance;
}

/// Getter for localStorage
/// HTML Standard § 12.2.3
/// Returns the Storage object for this origin's local storage area.
fn localStorageOf(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Return cached instance if available
    if (internal.local_storage) |storage_instance| {
        return storage_instance;
    }

    // HTML 12.2.3 step 2's local storage bottle map, in the user agent's
    // storage shed - the Browser's this Window's realm belongs to (its
    // scope's supplement), never another Browser's. A realm no Browser made
    // has none: "the user agent is configured to not allow" storage.
    const user_agent_storage = @import("dom").browser_state.userAgentStorageOf(instance.ctx) orelse return error.SecurityError;
    // Its shelf is the storage key's (`settingsStorageKey`): one origin
    // framed under two top-level sites has two areas, as in every browser.
    // "Obtain a local storage bottle map" step 1: "obtain a storage key" with
    // the environment - failure, a SecurityError, for an opaque origin; a
    // file: document's key is the browsers' (dom.global_settings
    // storageKeyOf).
    const key = (try @import("dom").global_settings.storageKeyOf(instance)) orelse return error.SecurityError;

    // Create the backend storage for this storage key
    const backend = internal.allocator.create(WebStorage) catch return error.OutOfMemory;
    errdefer internal.allocator.destroy(backend);

    // A Browser of a Profile reads its own cached copy of the shared area,
    // its writes made to the shared area first (GH #413, lane conc1 #413-5;
    // Chrome's renderer CachedStorageArea).
    const made = if (user_agent_storage.shared) cached: {
        const areas = @import("dom").browser_state.cachedAreasOf(instance.ctx) orelse return error.SecurityError;
        break :cached web_storage.web_storage.getLocalStorageCached(internal.allocator, user_agent_storage, areas, key);
    } else getLocalStorageBackend(internal.allocator, user_agent_storage, key);
    backend.* = made catch |err| {
        // The errdefer above destroys the block. Destroyed here as well, every
        // read in an opaque origin (SecurityError: a sandboxed frame without
        // allow-same-origin) freed it twice.
        return switch (err) {
            web_storage.StorageError.SecurityError => error.SecurityError,
            web_storage.StorageError.OutOfMemory => error.OutOfMemory,
            else => error.InvalidStateError,
        };
    };

    // Create the WebIDL Storage instance wrapping the backend, which the
    // Window owns, not the Storage instance.
    const storage_instance = interfaces.Storage.initWith(internal.allocator, instance.ctx, .{
        .storage = backend,
        .owns_storage = false,
    }) catch {
        // The errdefer above destroys the block.
        backend.deinit();
        return error.OutOfMemory;
    };

    // Kept only once the edge is drawn (lane traceerr1): the Storage goes,
    // and its backend with it (the errdefer above frees the block).
    engine.traceChildChecked(instance, storage_instance, .{ .name = "localStorage" }) catch |err| {
        runtime.gc.releaseOwned(storage_instance);
        backend.deinit();
        return err;
    };

    // Cache both
    internal.local_storage_backend = backend;
    internal.local_storage = storage_instance;

    return storage_instance;
}

/// Setter for name - Set the window's target name
/// Per HTML spec: Sets the browsing context name.
/// This is used for targeting links (e.g., target="myframe") and window.open().
pub fn set_name(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // HTML name setter step 1: a Window without a navigable ignores writes.
    const navigable = navigableOf(instance, internal) orelse return;
    const str_slice = value.asSlice();
    try navigable.setTargetName(str_slice);
}

/// Setter for status - Set the status bar text
/// Per HTML Standard, this is deprecated but must be implemented for spec compliance.
/// Note: In modern browsers, this has no visible effect (the status bar is hidden),
/// but the value must still be stored and retrievable via the getter.
pub fn set_status(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Free existing status if allocated
    if (internal.status.len > 0) {
        internal.allocator.free(internal.status);
    }

    // Store the new status value
    // Duplicate the string since DOMString may be temporary
    const str_slice = value.asSlice();
    internal.status = try internal.allocator.dupe(u8, str_slice);
}

/// HTML opener setter: null disowns the browsing context's opener; a
/// non-null value replaces this accessor with an own data property.
pub fn set_opener(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Step 1 applies only when this's browsing context is non-null.
    if (value.isNull()) {
        if (navigableOf(instance, internal) == null) return;
        internal.browsing_context.disown();
        forgetOpener(instance, internal);
        return;
    }

    // Step 2: DefinePropertyOrThrow. The engine owns the data property's
    // value; the native opener relationship stays unchanged. WebKit's
    // JSDOMWindowCustom::setOpener likewise uses createDataProperty here.
    try engine.defineOwnProperty(instance.ctx, .{ .instance = instance }, "opener", value, .{
        .writable = true,
        .enumerable = true,
        .configurable = true,
    });
}

// ============================================================================
// Window Operations
// ============================================================================

/// Operation: print
/// Per spec §8.8.4: Triggers the printing dialog.
pub fn call_print(instance: *runtime.Instance) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Check if window is closed
    if (internal.closed) {
        return; // No-op if window is closed
    }

    // HTML 8.9.2 print() steps: 1. the associated Document; 2. not fully
    // active: return; 3. its unload counter is above zero: return; 4. ready
    // for post-load tasks: the printing steps (html.simple_dialogs); 5.
    // otherwise its "print when loaded" flag, which "the end" step 12 reads.
    const document = internal.document orelse return;
    if (!@import("dom").document_activity.fullyActive(document, runtime.SlabAllocator.generationOf(document))) return;
    if (@import("dom").document_lifecycle.isUnloading(document)) return;
    if (@import("dom").document_lifecycle.isReadyForPostLoadTasks(document)) return @import("html").simple_dialogs.printingSteps(document);
    @import("dom").document_lifecycle.setPrintWhenLoaded(document);
}

/// Operation: confirm
/// Per spec §8.8.2: Shows a confirmation dialog.
pub fn call_confirm(instance: *runtime.Instance, message: webidl.Opt(runtime.DOMString)) anyerror!bool {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Check if window is closed
    if (internal.closed) {
        return false; // Return false if window is closed
    }

    // HTML 8.9.1 confirm(message) steps 1-10 (html.simple_dialogs): the
    // message defaults to the empty string (the IDL's default).
    const msg = if (message.wasPassed()) message.getValue().asSlice() else "";
    return @import("html").simple_dialogs.confirm(instance, msg);
}

/// Operation: postMessage
/// Spec: HTML "window post message steps"
/// https://html.spec.whatwg.org/multipage/web-messaging.html#window-post-message-steps
///
/// The message is serialized NOW (step 7) and delivered by a TASK (step 8),
/// and both halves are observable. A synchronous dispatch fires before a
/// listener added later in the same script exists - and the usual way a page
/// talks to its iframe is `appendChild(iframe)` then
/// `addEventListener("message", ...)`, while Crane loads the iframe inside
/// `appendChild`, so the child posts before its parent has listened. And a
/// message that is not a copy lets the poster change what the receiver reads.
pub fn call_postMessage(instance: *runtime.Instance, message: runtime.JSValue, targetOrigin: runtime.USVString, transfer: webidl.Opt([]const runtime.JSValue)) anyerror!void {
    if (getInternal(instance) == null) return error.InvalidStateError;
    // "2. Let options be «[ "targetOrigin" → targetOrigin, "transfer" →
    // transfer ]»": the sequence<object> the binding converted after
    // targetOrigin, in argument order (GitHub #505).
    return windowPostMessageSteps(instance, message, targetOrigin, if (transfer.wasPassed()) transfer.getValue() else &.{});
}

/// The current realm of the window post message steps, as a conforming
/// binding would make it: `current` (the postMessage function's realm), or,
/// when the caller - `incumbent`, whose window is `source` - is not same
/// origin-domain with that realm's window, the caller's realm: its
/// cross-origin function wrapper's (see windowPostMessageSteps).
fn serializationRealm(current: ?runtime.Context, incumbent: runtime.Context, source: ?*runtime.Instance) runtime.Context {
    const realm = current orelse return incumbent;
    const window = windowOfRealm(realm) orelse return realm;
    const caller = source orelse return realm;
    if (caller == window or sameOriginDomain(caller, window)) return realm;
    return incumbent;
}

/// HTML "window post message steps" given targetWindow `instance`,
/// `message`, and options' targetOrigin and transfer.
fn windowPostMessageSteps(instance: *runtime.Instance, message: runtime.JSValue, targetOrigin: []const u8, transfer: []const runtime.JSValue) anyerror!void {
    if (getInternal(instance) == null) return error.InvalidStateError;
    const allocator = instance.ctx.allocator;

    // Step 2: the incumbent settings object. Its global - the posting window,
    // not the target - supplies the event's origin and source (steps 8.2 and
    // 8.3): the iframe's, for `parent.postMessage(...)`.
    const incumbent = engine.incumbentRealm() orelse engine.currentRealm() orelse return error.InvalidStateError;
    const source_window = windowOfRealm(incumbent);
    const source_origin: []const u8 = if (source_window) |sw|
        if (getInternal(sw)) |sw_internal| effectiveOrigin(sw, sw_internal) else "null"
    else
        "null";

    // Step 8.2 carries the actual origin, including an opaque origin's
    // identity. Keep it before StructuredSerialize can run script; the
    // posted task owns this reference until delivery, drop or teardown.
    // The record stays on this Browser's window-agent thread.
    const origin_record = if (source_window) |sw| settingsOriginRecord(sw) else null;
    if (origin_record) |record| {
        try record.resolve(source_origin);
        _ = record.retain();
    }
    errdefer if (origin_record) |record| record.release();

    // Steps 3-5.
    const target_origin = try TargetOrigin.resolve(allocator, instance, targetOrigin, source_window, source_origin);
    errdefer target_origin.deinit(allocator);

    // The transfer-list path still uses the serialization. Copy it before
    // serialization can run a getter that navigates the sending Window.
    const origin = try allocator.dupe(u8, source_origin);
    errdefer allocator.free(origin);

    // Steps 6-7: StructuredSerializeWithTransfer(message, transfer). Rethrow
    // any exceptions - which the serializer has already thrown, as the
    // spec's DataCloneError or as whatever script threw mid-walk. A transfer
    // list runs its platform objects' transfer steps (the one shared step,
    // dom.transferables: a MessagePort ships its end, a stream pipes into a
    // cross-realm transform) and detaches its ArrayBuffers, as a port's and a
    // worker's postMessage do (html.worker_host.serializePortMessage).
    //
    // The realm they run in is the current realm: the realm of the postMessage
    // function object - this window's for a script of its own origin-domain.
    // A script of another origin-domain reaches postMessage through HTML's
    // cross-origin property access, whose function is created in the
    // ACCESSOR's current realm (7.2.3.4 CrossOriginGetOwnPropertyHelper, its
    // cross-origin function wrapper); the binding hands that caller this
    // window's own function, so that call serializes in the incumbent realm,
    // the caller's, as the wrapper would. It is the realm a DataCloneError is
    // made in, and a WebAssembly.Module's [[AgentCluster]] (WebAssembly Web API
    // section 3) - the posting window's cluster, never the target's.
    const serialize_realm = serializationRealm(engine.currentRealm(), incumbent, source_window);
    // StructuredSerializeWithTransfer step 5.4.3's DetachArrayBuffer throws a
    // TypeError for an ArrayBuffer whose [[ArrayBufferDetachKey]] is not
    // undefined - a WebAssembly.Memory's. Checked before the engine's
    // serializer, which detaches without asking (V8 aborts: "Only detachable
    // ArrayBuffers can be detached").
    for (transfer) |item| {
        if (engine.borrowArrayBufferBytes(serialize_realm, item) == null) continue;
        if (!engine.canTransferArrayBuffer(serialize_realm, item)) return error.TypeError;
    }
    var serialized: SerializedMessage = if (transfer.len > 0)
        .{ .with_transfer = try @import("html").worker_host.serializePortMessage(serialize_realm, message, transfer, allocator) }
    else
        try SerializedMessage.serialize(serialize_realm, allocator, message);
    errdefer serialized.deinit(allocator);

    const posted = try allocator.create(PostedMessage);
    posted.* = .{
        .allocator = allocator,
        .target = instance,
        .target_generation = runtime.SlabAllocator.generationOf(instance),
        .target_origin = target_origin,
        .origin = origin,
        .origin_record = origin_record,
        .source = source_window,
        .source_generation = if (source_window) |sw| runtime.SlabAllocator.generationOf(sw) else 0,
        .message = serialized,
    };

    // Step 8: queue a global task on the posted message task source given
    // targetWindow - a task whose document is targetWindow's associated
    // Document ("queue a global task"): if that document is not fully active
    // when the task would run - its frame removed - the message is never
    // delivered. The task names the window, so the document asked about is
    // the one the window shows then (runtime.EventLoopTask.document).
    const loop = instance.ctx.getOptionalEventLoop() orelse {
        // No loop to queue on (a context built for tests): the message is
        // still owed, so deliver it now rather than lose it.
        runPostedMessage(posted);
        return;
    };
    loop.queueTask(.{
        .callback = &runPostedMessage,
        .context = posted,
        .drop = &dropPostedMessage,
        .document = instance,
        .document_generation = runtime.SlabAllocator.generationOf(instance),
        .source = .posted_message,
    });
}

/// Operation: postMessage(message, options)
/// Spec: HTML "The postMessage(message, options) method steps are to run the
/// window post message steps providing this, message, and options" -
/// WindowPostMessageOptions' targetOrigin defaults to "/".
///
/// This overload was never bound until codegen kept overloads, so
/// `postMessage(m, {targetOrigin: "*"})` converted the dictionary to the
/// string "[object Object]" and threw SyntaxError.
pub fn call_postMessage__1(instance: *runtime.Instance, message: runtime.JSValue, options: webidl.Opt(dictionaries.WindowPostMessageOptions)) anyerror!void {
    const target_origin: []const u8 = if (options.was_passed)
        options.value.targetOrigin orelse "/"
    else
        "/";
    const transfer: []const runtime.JSValue = if (options.was_passed) (options.value.base.transfer orelse &.{}) else &.{};
    return windowPostMessageSteps(instance, message, target_origin, transfer);
}

/// What `targetOrigin` names: steps 3-5 of the window post message steps.
const TargetOrigin = union(enum) {
    /// "*": any origin.
    any,
    /// An origin's ASCII serialization. Owned.
    origin: []const u8,

    fn resolve(
        allocator: Allocator,
        target_window: *runtime.Instance,
        target_origin: []const u8,
        incumbent_window: ?*runtime.Instance,
        incumbent_origin: []const u8,
    ) !TargetOrigin {
        if (std.mem.eql(u8, target_origin, "*")) return .any;

        // Step 4: "/" is the incumbent's own origin. An opaque origin
        // serializes as "null" and is same origin only with itself, which a
        // serialization cannot say - except in the case that needs no
        // comparison at all, a window posting to itself.
        if (std.mem.eql(u8, target_origin, "/")) {
            if (std.mem.eql(u8, incumbent_origin, "null") and incumbent_window == target_window) return .any;
            return .{ .origin = try allocator.dupe(u8, incumbent_origin) };
        }

        // Step 5: parse it as a URL and keep only its origin. Failure is a
        // SyntaxError - thrown, where a mismatch below is silent.
        const url = (interfaces.URL.call_static_parse(target_window, target_origin, webidl.Opt(runtime.USVString).notPassed()) catch
            return error.SyntaxError) orelse return error.SyntaxError;
        defer runtime.Instance.deinit(url);
        // The getter clones into the URL's context allocator; this frees it.
        const serialized = try interfaces.URL.get_origin(url);
        defer url.ctx.allocator.free(serialized);
        return .{ .origin = try allocator.dupe(u8, serialized) };
    }

    fn deinit(self: TargetOrigin, allocator: Allocator) void {
        switch (self) {
            .any => {},
            .origin => |o| allocator.free(o),
        }
    }

    /// Step 8.1: does the target document's origin match?
    fn admits(self: TargetOrigin, document_origin: []const u8) bool {
        return switch (self) {
            .any => true,
            // "null" is an opaque origin, same origin with nothing a
            // serialization can name.
            .origin => |o| !std.mem.eql(u8, o, "null") and std.mem.eql(u8, o, document_origin),
        };
    }
};

/// StructuredSerializeWithTransfer's result (step 7), held until the task
/// deserializes it in the target realm (step 8.4).
const SerializedMessage = union(enum) {
    undefined,
    null,
    boolean: bool,
    number: f64,
    /// Owned.
    string: []const u8,
    /// The engine's serialization of an object, OWNED (the allocator).
    serialized: engine.SerializedWithTransfer,
    /// A message posted with a transfer list: the serialization, the
    /// transferred ArrayBuffers' contents and the shipped ports' ends - a
    /// port message's shape (dom.port_channels). OWNED.
    with_transfer: *@import("dom").port_channels.PortMessage,

    /// Step 7, in `realm`. Primitives and strings arrive already converted;
    /// an object goes through the engine's serializer, which throws the
    /// DataCloneError itself.
    fn serialize(realm: runtime.Context, allocator: Allocator, value: runtime.JSValue) !SerializedMessage {
        return switch (value) {
            .undefined => .undefined,
            .null => .null,
            .boolean => |b| .{ .boolean = b },
            .number => |n| .{ .number = n },
            .string => |s| .{ .string = try allocator.dupe(u8, s.data) },
            // No transfer list (a message with one is serialized by
            // html.worker_host.serializePortMessage).
            .handle, .instance => .{ .serialized = try engine.structuredSerializeWithTransfer(realm, value, &.{}, noTransferables, null, allocator) },
        };
    }

    /// Step 8.4, into `realm`. The value is OWNED - a string, or the
    /// engine's - and fireMessageEvent releases it after construction.
    fn deserialize(self: *SerializedMessage, realm: runtime.Context) !runtime.JSValue {
        switch (self.*) {
            .undefined => return runtime.JSValue.jsUndefined,
            .null => return runtime.JSValue.jsNull,
            .boolean => |b| return runtime.JSValue.fromBoolean(b),
            .number => |n| return runtime.JSValue.fromNumber(n),
            .string => |s| {
                self.* = .undefined; // moved into the value
                return .{ .string = .{ .data = s, .owned = true } };
            },
            .serialized => |serialized| {
                // No transfer list (`.with_transfer` has one): no platform
                // object was transferred.
                const value = try engine.structuredDeserializeWithOptions(realm, serialized.serialized, .{ .array_buffers = serialized.array_buffers, .shared_memory = serialized.shared_memory, .attachments = serialized.attachments });
                return value.take();
            },
            // Delivered by `deliverWithTransfer`, which receives its ports.
            .with_transfer => return error.DataCloneError,
        }
    }

    fn deinit(self: *SerializedMessage, allocator: Allocator) void {
        switch (self.*) {
            .string => |s| allocator.free(s),
            .serialized => |*serialized| serialized.deinit(allocator),
            // Its ends no port took are discarded with it.
            .with_transfer => |message| message.destroy(),
            else => {},
        }
        self.* = .undefined;
    }

    /// Release a deserialized value after an event has kept its own copy,
    /// or when construction failed.
    fn release(allocator: Allocator, value: runtime.JSValue) void {
        switch (value) {
            .string => |s| if (s.owned) allocator.free(s.data),
            .handle => (engine.Owned{ .value = value }).release(),
            else => {},
        }
    }
};

/// A message posted with no transfer list transfers nothing.
fn noTransferables(_: ?*anyopaque, _: *runtime.Instance) runtime.TransferableState {
    return .not_transferable;
}

/// A posted message waiting for its task: everything step 8 closes over.
///
/// Both windows are held as (address, slab generation), never as bare
/// pointers: nothing keeps either alive while the task is queued, and the slab
/// REUSES a freed Instance's address.
const PostedMessage = struct {
    allocator: Allocator,
    target: *runtime.Instance,
    target_generation: u64,
    target_origin: TargetOrigin,
    /// Step 8.2: the serialization of the incumbent's origin. Owned.
    origin: []const u8,
    /// Step 8.2's actual origin; one reference owned by this queued task.
    origin_record: ?*@import("dom").origin_record.OriginRecord,
    /// Step 8.3: the incumbent's window.
    source: ?*runtime.Instance,
    source_generation: u64,
    message: SerializedMessage,

    fn destroy(self: *PostedMessage) void {
        self.target_origin.deinit(self.allocator);
        self.allocator.free(self.origin);
        if (self.origin_record) |record| record.release();
        self.message.deinit(self.allocator);
        self.allocator.destroy(self);
    }
};

/// `Task.drop`: the page ended with the message still queued.
fn dropPostedMessage(context: ?*anyopaque) void {
    const posted: *PostedMessage = @ptrCast(@alignCast(context orelse return));
    posted.destroy();
}

/// Step 8's task.
fn runPostedMessage(context: ?*anyopaque) void {
    const posted: *PostedMessage = @ptrCast(@alignCast(context orelse return));
    defer posted.destroy();

    // The window was collected and its slot reissued: nobody is left to hear it.
    const target = posted.target;
    if (runtime.SlabAllocator.generationOf(target) != posted.target_generation) return;
    const internal = getInternal(target) orelse return;

    // Step 8.1.
    if (!posted.target_origin.admits(effectiveOrigin(target, internal))) return;

    // The task runs in the TARGET's realm, the realm step 8.4 deserializes
    // into. An error means that realm is gone.
    engine.runTaskInRealm(target.ctx, deliverPostedMessage, posted) catch |err| {
        log.debug("posted message not delivered: {}", .{err});
    };
}

/// Steps 8.3-8.7, in the target's realm.
fn deliverPostedMessage(data: ?*anyopaque) void {
    const posted: *PostedMessage = @ptrCast(@alignCast(data.?));
    const target = posted.target;

    // Step 8.3.
    const source: ?*runtime.Instance = if (posted.source) |sw|
        (if (runtime.SlabAllocator.generationOf(sw) == posted.source_generation) sw else null)
    else
        null;

    // Steps 8.4-8.7 for a message with a transfer list.
    switch (posted.message) {
        .with_transfer => |message| return deliverWithTransfer(target, message, posted.origin, source),
        else => {},
    }

    // Steps 8.4-8.5. A value that will not deserialize is a messageerror.
    const message = posted.message.deserialize(target.ctx) catch {
        fireMessageEvent(target, "messageerror", runtime.JSValue.jsUndefined, posted.origin, posted.origin_record, source);
        return;
    };

    // Step 8.7.
    fireMessageEvent(target, "message", message, posted.origin, posted.origin_record, source);
}

/// Steps 8.4-8.7 for `message`, posted with a transfer list, in `target`'s
/// realm: its transferred objects received into the realm (their
/// transfer-receiving steps, the one shared step: dom.transferables) - its
/// MessagePorts newPorts, in transfer-list order - and the message
/// deserialized with them and its transferred ArrayBuffers; `message` fired,
/// or `messageerror` when it does not deserialize. The message keeps nothing
/// it handed over; it is freed with the posted message.
fn deliverWithTransfer(target: *runtime.Instance, message: *@import("dom").port_channels.PortMessage, origin: []const u8, source: ?*runtime.Instance) void {
    const dom = @import("dom");
    const allocator = target.ctx.allocator;
    // Step 8.4: StructuredDeserializeWithTransfer in the target's realm, the
    // received objects its memory for the transferred ones the value refers
    // to (step 3.5); an exception is a messageerror, with origin and source -
    // a transfer-receiving step's failure too (step 3.4.4 throws), as the
    // value's references are by place in the transfer list.
    const holders = message.takeHolders();
    defer message.allocator.free(holders);
    var received = dom.transferables.receiveAll(target.ctx, holders, allocator) catch {
        fireTransferEvent(target, "messageerror", runtime.JSValue.jsUndefined, origin, source, &.{});
        return;
    };
    defer received.deinit();
    const data = engine.structuredDeserializeWithOptions(target.ctx, message.serialized, .{ .array_buffers = message.array_buffers, .transferred = received.values, .shared_memory = message.shared_memory, .attachments = message.attachments }) catch {
        fireTransferEvent(target, "messageerror", runtime.JSValue.jsUndefined, origin, source, &.{});
        return;
    };
    defer data.release();
    // Steps 8.5-8.7: messageClone, newPorts, and the message event.
    fireTransferEvent(target, "message", data.value, origin, source, received.ports);
}

/// Fire `event_type` at `target` as a trusted MessageEvent with origin,
/// source and ports. `data` is borrowed: the event keeps its own.
fn fireTransferEvent(target: *runtime.Instance, event_type: []const u8, data: runtime.JSValue, origin: []const u8, source: ?*runtime.Instance, ports: []const *runtime.Instance) void {
    const init_dict = dictionaries.MessageEventInit{
        .base = .{},
        .data = data,
        .origin = origin,
        .source = if (source) |sw| typedefs.MessageEventSource{ .window_proxy = @ptrCast(sw) } else null,
        .ports = ports,
    };
    const event = interfaces.MessageEvent.call_constructor(
        target.ctx,
        runtime.DOMString.initInterned(event_type),
        webidl.Opt(dictionaries.MessageEventInit).passed(init_dict),
    ) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    // Fired by the user agent: trusted (DOM 2.10).
    _ = @import("dom").fire_event.dispatchTrusted(target, event) catch {};
    event.releaseIfUnwrapped(generation);
}

/// Steps 8.4 and 8.7: fire a UA MessageEvent with the sender's actual origin.
/// Takes `data`; the event retains its own value and origin reference.
fn fireMessageEvent(target: *runtime.Instance, event_type: []const u8, data: runtime.JSValue, origin: []const u8, origin_record: ?*@import("dom").origin_record.OriginRecord, source: ?*runtime.Instance) void {
    defer SerializedMessage.release(target.ctx.allocator, data);
    const event = interfaces.MessageEvent.initWith(target.ctx.allocator, target.ctx, .{
        .message_type = runtime.DOMString.initInterned(event_type),
        .message_init = dictionaries.MessageEventInit{
            .base = .{},
            .data = data,
            // The record supplies its serialization. Keep a string only
            // when the sending Window had no associated origin record.
            .origin = if (origin_record != null) "" else origin,
            .source = if (source) |sw| typedefs.MessageEventSource{ .window_proxy = @ptrCast(sw) } else null,
        },
        .message_origin_record = origin_record,
    }) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);

    _ = @import("dom").fire_event.dispatchTrusted(target, event) catch {};

    // Who owns the event now. A GC during the dispatch may already have
    // collected it, once the last listener let go of the wrapper - then its
    // slot has moved on. A listener that kept it left a wrapper in the cache,
    // and V8 frees it when that dies. Only an event nothing ever wrapped is
    // still ours. Freeing it regardless is what this code used to do, and
    // `await new Promise(r => addEventListener("message", r))` then read the
    // event after it was gone.
    if (runtime.SlabAllocator.generationOf(event) != generation) return;
    if (engine.hasWrapper(event)) return;
    runtime.Instance.deinit(event);
}

/// Operation: showDirectoryPicker
pub fn call_showDirectoryPicker(instance: *runtime.Instance, options: webidl.Opt(dictionaries.DirectoryPickerOptions)) anyerror!runtime.JSValue {
    // File System Access 3.5, steps 1-4: everything before the prompt (a
    // throw rejects the promise). The prompt has no UI here: NotImplemented.
    // 1. Let environment be this's relevant settings object.
    const given: dictionaries.DirectoryPickerOptions = if (options.was_passed) options.value else .{};
    // 2. Let starting directory be the result of determining the directory
    //    the picker will start in given options["id"], options["startIn"]
    //    and environment - its argument checks (validateStartingDirectoryId).
    if (given.id) |id| try validateStartingDirectoryId(id.asSlice());
    // 3. Let global be environment's global object.
    // 4. Verify that environment is allowed to show a file picker.
    try verifyAllowedToShowFilePicker(instance);
    return error.NotImplemented;
}

/// Operation: matchMedia(query) - CSSOM View 4: "1. Let parsed media query
/// list be the result of parsing query. 2. Return a new MediaQueryList
/// object, with this's associated Document as the document, with parsed
/// media query list as its associated media query list." (The list parses
/// the query as it is made.)
///
/// Spec: https://drafts.csswg.org/cssom-view/#dom-window-matchmedia
pub fn call_matchMedia(instance: *runtime.Instance, query: typedefs.CSSOMString) anyerror!*runtime.Instance {
    const document = try interfaces.Window.get_document(instance);
    return interfaces.MediaQueryList.initWith(instance.ctx.allocator, instance.ctx, .{ .media_document = document, .media_query = query.asSlice() });
}

/// Operation: scroll(options)
/// CSSOM View: "1. If invoked with one argument: ... Normalize non-finite
/// values for left and top dictionary members of options, if present. Let x
/// be the value of the left dictionary member of options, if present, or the
/// viewport's current scroll position on the x axis otherwise. Let y be [the
/// same for top]" - then scroll the viewport to (x, y) and return a promise
/// that settles when the scroll completes.
///
/// Stated: layout is the host's, so no scrolling area bounds the position
/// here beyond its origin, and every scroll is instant: the promise resolves
/// with a non-interrupted ScrollResult (dom.scroll_promises).
pub fn call_scroll(instance: *runtime.Instance, options: webidl.Opt(dictionaries.ScrollToOptions)) anyerror!runtime.JSValue {
    const opts: dictionaries.ScrollToOptions = if (options.wasPassed()) options.getValue() else .{ .base = .{} };
    return scrollViewportTo(instance, opts.left, opts.top);
}

/// Operation: scroll(x, y)
/// CSSOM View: "2. If invoked with two arguments: ... Let x and y be the
/// arguments, respectively. Normalize non-finite values for x and y. Let the
/// left dictionary member of options have the value x. Let the top
/// dictionary member of options have the value y."
pub fn call_scroll__1(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
    return scrollViewportTo(instance, x, y);
}

/// Operation: scrollTo(options) - "When the scrollTo() method is invoked,
/// the user agent must act as if the scroll() method was invoked with the
/// same arguments."
pub fn call_scrollTo(instance: *runtime.Instance, options: webidl.Opt(dictionaries.ScrollToOptions)) anyerror!runtime.JSValue {
    return call_scroll(instance, options);
}

/// Operation: scrollTo(x, y) - as scroll(x, y).
pub fn call_scrollTo__1(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
    return call_scroll__1(instance, x, y);
}

/// CSSOM View "normalize non-finite values": NaN and the infinities become
/// 0.
fn normalizeNonFinite(value: f64) f64 {
    return if (std.math.isFinite(value)) value else 0;
}

/// scroll()'s steps from x and y (null: the current position on that axis):
/// the viewport's scroll position becomes (x, y), and the result is a
/// promise resolved in the current realm.
fn scrollViewportTo(instance: *runtime.Instance, left: ?f64, top: ?f64) !runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // A window whose navigable has gone has no viewport: "If there is no
    // viewport, return a resolved Promise and abort the remaining steps."
    if (!internal.closed) {
        const old_x = internal.scroll_x;
        const old_y = internal.scroll_y;
        if (left) |x| internal.scroll_x = @max(0, normalizeNonFinite(x));
        if (top) |y| internal.scroll_y = @max(0, normalizeNonFinite(y));
        if (internal.scroll_x != old_x or internal.scroll_y != old_y) {
            if (internal.document) |doc| @import("dom").scroll_events.queueViewportScroll(doc);
        }
    }
    // CSSOM View 3.1 "perform a scroll" steps 3-7: the promise this call
    // returns, resolved with a non-interrupted ScrollResult in a DOM
    // manipulation task - every path, a window with no viewport left too
    // (dom.scroll_promises, [ruling codegen1-5]).
    return @import("dom").scroll_promises.settled(instance);
}

/// dom.window_globals.perform_scroll: CSSOM View "perform a scroll" of this
/// window's viewport to (`x`, `y`) - instant, unbounded beyond the origin,
/// as scroll() sets it (scrollViewportTo); a window with no viewport left
/// (closed) keeps its position.
fn performViewportScroll(window: *runtime.Instance, x: f64, y: f64) void {
    const internal = getInternal(window) orelse return;
    if (internal.closed) return;
    const old_x = internal.scroll_x;
    const old_y = internal.scroll_y;
    internal.scroll_x = @max(0, normalizeNonFinite(x));
    internal.scroll_y = @max(0, normalizeNonFinite(y));
    if (internal.scroll_x != old_x or internal.scroll_y != old_y) {
        if (internal.document) |doc| @import("dom").scroll_events.queueViewportScroll(doc);
    }
}

/// Operation: resizeTo
/// Per CSSOM View: Resizes the window to the specified dimensions.
pub fn call_resizeTo(instance: *runtime.Instance, width: i32, height: i32) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Check if window is closed
    if (internal.closed) {
        return;
    }

    // Update outer dimensions: the tab's window when it has a rect.
    var rect = currentWindowRect(internal);
    rect.width = width;
    rect.height = height;
    moveOrResize(instance, internal, rect);
}

/// Operation: showSaveFilePicker(options) - File System Access 3.4 (specs/w3c/
/// file-system-access.md), steps 1-5: everything before the prompt. A throw
/// rejects the promise (a promise-returning operation). The prompt itself
/// (step 7) needs a UI the headless engine does not have: NotImplemented.
pub fn call_showSaveFilePicker(instance: *runtime.Instance, options: webidl.Opt(dictionaries.SaveFilePickerOptions)) anyerror!runtime.JSValue {
    const given: dictionaries.SaveFilePickerOptions = if (options.was_passed) options.value else .{ .base = .{} };
    try filePickerArgumentSteps(instance, given.base);
    return error.NotImplemented;
}

/// showOpenFilePicker() and showSaveFilePicker() steps 1-5 (File System
/// Access 3.3 and 3.4, the same steps): what Chromium's global_file_system_
/// access.cc checks before it asks the browser for a picker - ConvertAccepts
/// with VerifyIsValidExtension (2), VerifyIsValidId (3),
/// VerifyIsAllowedToShowFilePicker (5). Only Chrome ships these pickers.
fn filePickerArgumentSteps(instance: *runtime.Instance, options: dictionaries.FilePickerOptions) anyerror!void {
    // 1. Let environment be this's relevant settings object.
    // 2. Let accepts options be the result of processing accept types given
    //    options.
    try processAcceptTypes(instance.ctx, options);
    // 3. Let starting directory be the result of determining the directory
    //    the picker will start in given options["id"], options["startIn"]
    //    and environment. Its first two steps are the argument checks; the
    //    rest chooses a path for the prompt, which there is none of.
    if (options.id) |id| try validateStartingDirectoryId(id.asSlice());
    // 4. Let global be environment's global object.
    // 5. Verify that environment is allowed to show a file picker.
    try verifyAllowedToShowFilePicker(instance);
}

/// File System Access 3.2.1 "process accept types" given options - the
/// validation it performs (the accepts options list itself is only the
/// prompt's): every type string a MIME type without parameters, every suffix
/// valid. Chromium: ConvertAccepts.
fn processAcceptTypes(realm: runtime.Context, options: dictionaries.FilePickerOptions) anyerror!void {
    const allocator = realm.allocator;
    // 1. Let accepts options be an empty list of tuples.
    var accepts_options: usize = 0;
    // 2. For each type of options["types"]:
    for (options.types orelse &.{}) |picker_type| {
        //  1. For each typeString -> suffixes of type["accept"]:
        for (picker_type.accept orelse &.{}) |entry| {
            //  1. Let parsedType be the result of parse a MIME type with
            //     typeString.
            //  2. If parsedType is failure, then throw a TypeError.
            //  3. If parsedType's parameters are not empty, then throw a
            //     TypeError.
            try requireMimeTypeWithoutParameters(allocator, entry.key);
            //  4. If suffixes is a string: validate a suffix given suffixes.
            //  5. Otherwise, for each suffix of suffixes: validate a suffix
            //     given suffix. (suffixes is `(USVString or
            //     sequence<USVString>)`, converted by the binding, WebIDL
            //     3.2.25: an Object with @@iterator is the sequence.)
            switch (entry.value) {
                .usvstring => |suffix| try validateSuffix(suffix),
                .usvstring_sequence => |suffixes| for (suffixes) |suffix| try validateSuffix(suffix),
            }
        }
        //  2-5. The filter, the description, and append (description,
        //       filter) to accepts options.
        accepts_options += 1;
    }
    // 3. If either accepts options is empty, or
    //    options["excludeAcceptAllOption"] is false: append the "all files"
    //    option.
    // 4. If accepts options is empty, then throw a TypeError.
    // Deviation, stated (golden rule 2): as written, step 3 appends "all
    // files" to an empty list whatever excludeAcceptAllOption says, so step
    // 4 can never throw. Chrome - the only browser that ships the pickers -
    // throws a TypeError when the list is empty and excludeAcceptAllOption
    // is true ("Need at least one accepted type": global_file_system_access.cc,
    // showOpenFilePicker / showSaveFilePicker after ConvertAccepts), and so
    // does WPT file-system-access/showPicker-errors.https.window.js ("File
    // picker requires at least one accepted type"). So "all files" is
    // appended only when excludeAcceptAllOption is false.
    const exclude_accept_all = options.excludeAcceptAllOption orelse false;
    if (accepts_options == 0 and exclude_accept_all) return error.TypeError;
    if (!exclude_accept_all) accepts_options += 1;
}

/// "Parse a MIME type" (MIME Sniffing 4.4) of `type_string` - failure, or
/// parameters, is a TypeError (process accept types 2.1.1-2.1.3).
fn requireMimeTypeWithoutParameters(allocator: std.mem.Allocator, type_string: []const u8) anyerror!void {
    const mime_type = @import("mimesniff").mime_type;
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    const code_units = std.unicode.utf8ToUtf16LeAlloc(arena.allocator(), type_string) catch return error.TypeError;
    var parsed = (try mime_type.parseMimeTypeFromString(allocator, arena.allocator(), code_units)) orelse return error.TypeError;
    defer parsed.deinit();
    if (!parsed.parameters.isEmpty()) return error.TypeError;
}

/// File System Access "validate a suffix" (3.2.1). Chromium:
/// VerifyIsValidExtension, IsValidSuffixCodePoint.
fn validateSuffix(suffix: []const u8) anyerror!void {
    // 1. If suffix does not start with ".", then throw a TypeError.
    if (!std.mem.startsWith(u8, suffix, ".")) return error.TypeError;
    // 2. If suffix contains any code points that are not valid suffix code
    //    points - ASCII alphanumeric, U+002B (+), U+002E (.) - then throw a
    //    TypeError. (A non-ASCII code point's UTF-8 bytes are none of them.)
    for (suffix) |byte| {
        if (!(std.ascii.isAlphanumeric(byte) or byte == '+' or byte == '.')) return error.TypeError;
    }
    // 3. If suffix ends with ".", then throw a TypeError.
    if (std.mem.endsWith(u8, suffix, ".")) return error.TypeError;
    // 4. If suffix's length is more than 16, then throw a TypeError. (All
    //    ASCII by step 2: a byte is a code point.)
    if (suffix.len > 16) return error.TypeError;
}

/// "Determine the directory the picker will start in" steps 1-2 (File
/// System Access 3.2.2, wicg.github.io/file-system-access - the algorithm the
/// fetched markdown lost): an id that is not a valid path id (ASCII
/// alphanumeric, "_", "-"), or longer than 32, is a TypeError. Chromium:
/// VerifyIsValidId, IsValidIdCodePoint.
fn validateStartingDirectoryId(id: []const u8) anyerror!void {
    // 1. If id given, and is not a valid path id, then throw a TypeError.
    for (id) |byte| {
        if (!(std.ascii.isAlphanumeric(byte) or byte == '_' or byte == '-')) return error.TypeError;
    }
    // 2. If id's length is more than 32, then throw a TypeError.
    if (id.len > 32) return error.TypeError;
}

/// File System Access 3.2 "is allowed to show a file picker". Chromium:
/// VerifyIsAllowedToShowFilePicker.
fn verifyAllowedToShowFilePicker(instance: *runtime.Instance) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const origin = effectiveOrigin(instance, internal);
    // 1. If environment's origin is an opaque origin, return a promise
    //    rejected with a "SecurityError" DOMException.
    if (origin.len == 0 or std.mem.eql(u8, origin, "null")) return error.SecurityError;
    // 2. If environment's origin is not same origin with environment's
    //    top-level origin, return a promise rejected with a "SecurityError".
    const top_level = (try settingsTopLevelOrigin(instance)) orelse return error.SecurityError;
    defer instance.ctx.allocator.free(top_level);
    if (!std.mem.eql(u8, top_level, origin)) return error.SecurityError;
    // 3. Let global be environment's global object.
    // 4. If global does not have transient activation, then throw a
    //    "SecurityError" DOMException.
    if (!@import("html").user_activation.hasTransientActivation(instance)) return error.SecurityError;
}

/// Operation: blur
/// Per spec: Removes focus from the window.
pub fn call_blur(instance: *runtime.Instance) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Check if window is closed
    if (internal.closed) {
        return; // No-op if window is closed
    }

    // TODO: Implement actual blur behavior
    // This would notify the platform to remove focus from the window
}

/// Operation: showOpenFilePicker(options) - File System Access 3.3, steps
/// 1-5 (filePickerArgumentSteps); the prompt (step 7) has no UI here:
/// NotImplemented.
pub fn call_showOpenFilePicker(instance: *runtime.Instance, options: webidl.Opt(dictionaries.OpenFilePickerOptions)) anyerror!runtime.JSValue {
    const given: dictionaries.OpenFilePickerOptions = if (options.was_passed) options.value else .{ .base = .{} };
    try filePickerArgumentSteps(instance, given.base);
    return error.NotImplemented;
}

/// Operation: scrollBy(options)
/// CSSOM View: "2. Normalize non-finite values for the left and top
/// dictionary members of options. 3. Add the value of scrollX to the left
/// dictionary member. 4. Add the value of scrollY to the top dictionary
/// member. 5. Act as if the scroll() method was invoked with options as the
/// only argument, and return the resulting promise." An absent member is 0
/// by then: the WebIDL default of neither is given, and adding the current
/// position to it scrolls nowhere on that axis.
pub fn call_scrollBy(instance: *runtime.Instance, options: webidl.Opt(dictionaries.ScrollToOptions)) anyerror!runtime.JSValue {
    const opts: dictionaries.ScrollToOptions = if (options.wasPassed()) options.getValue() else .{ .base = .{} };
    return scrollViewportBy(instance, opts.left orelse 0, opts.top orelse 0);
}

/// Operation: scrollBy(x, y)
/// CSSOM View: "1. If invoked with two arguments: ... Let x and y be the
/// arguments, respectively. Normalize non-finite values for x and y. Let the
/// left dictionary member of options have the value x. Let the top
/// dictionary member of options have the value y." Then as scrollBy(options).
pub fn call_scrollBy__1(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
    return scrollViewportBy(instance, x, y);
}

fn scrollViewportBy(instance: *runtime.Instance, dx: f64, dy: f64) !runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return scrollViewportTo(instance, internal.scroll_x + normalizeNonFinite(dx), internal.scroll_y + normalizeNonFinite(dy));
}

/// Operation: releaseEvents
/// Per spec: Legacy no-op method for backwards compatibility.
pub fn call_releaseEvents(instance: *runtime.Instance) anyerror!void {
    _ = instance;
    // No-op per spec
}

/// Operation: alert
/// Per spec §8.8.1: Shows an alert dialog.
/// Note: The IDL has an overload with message parameter; this is the no-argument version.
pub fn call_alert(instance: *runtime.Instance) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (internal.closed) return;
    // alert(): step 2's message is the empty string; the steps are
    // html.simple_dialogs' (cannot show, normalize, WebDriver BiDi user
    // prompt opened, the pause, user prompt closed).
    @import("html").simple_dialogs.alert(instance, "");
}

/// Operation: alert(message) - HTML 8.9.1, the overload with an argument
/// (`alert(undefined)` is "undefined", `alert()` the empty string).
pub fn call_alert__1(instance: *runtime.Instance, message: runtime.DOMString) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (internal.closed) return;
    @import("html").simple_dialogs.alert(instance, message.asSlice());
}

/// Operation: focus
/// Per spec: Focuses the window.
/// HTML 6.6.7 "The Window focus() method steps". The focusing steps fire
/// 'focus' at the navigable's active document's Window (the focus update
/// steps), which clients-matchall-order.https.html waits for; Blink
/// LocalDOMWindow::focus, Gecko nsGlobalWindowOuter::FocusOuter and WebKit
/// LocalDOMWindow::focus all focus the frame for script.
pub fn call_focus(instance: *runtime.Instance) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // 1. "Let current be this's navigable." 2. "If current is null, then
    // return."
    const current = navigableOf(instance, internal) orelse return;
    const document: *runtime.Instance = internal.document orelse blk: {
        const raw = current.getActiveDocument() orelse return;
        break :blk @ptrCast(@alignCast(raw));
    };
    const focus = @import("html").focus;
    // 3. "If the allow focus steps given current's active document return
    // false, then return."
    if (!focus.allowFocusSteps(document)) return;
    // 4. "Run the focusing steps with current": a navigable's focus target
    // is its active document (the focusing steps' step 2).
    focus.focusingSteps(document, null, .other);
    // 5. A top-level traversable's notification to the user: Crane draws
    // nothing.
}

/// Operation: requestIdleCallback
/// Spec: https://w3c.github.io/requestidlecallback/#the-requestidlecallback-method
pub fn call_requestIdleCallback(instance: *runtime.Instance, callback: callbacks.IdleRequestCallback, options: webidl.Opt(dictionaries.IdleRequestOptions)) anyerror!u32 {
    // The callback is BORROWED for the call: kept before anything can fail.
    const function = callback.keep();
    // 1. "Let window be this Window object."
    const internal = getInternal(instance) orelse {
        function.release();
        return error.InvalidStateError;
    };
    const idle = &internal.idle;
    // 2-3. "Increment the window's idle callback identifier by one." "Let
    // handle be the current value of window's idle callback identifier."
    idle.identifier +%= 1;
    const handle = idle.identifier;

    // A window whose document is gone has no idle periods (its tasks are
    // not runnable) and no timers: the callback can never run, so it is let
    // go now rather than kept for the window's life.
    if (idle.ended) {
        function.release();
        return handle;
    }

    // 4. "Push callback to the end of window's list of idle request
    // callbacks, associated with handle."
    idle.requests.append(internal.allocator, .{ .handle = handle, .callback = function }) catch |err| {
        function.release();
        return err;
    };
    idle.askForIdlePeriod(instance.ctx);

    // 5-6. "Return handle and then continue running this algorithm
    // asynchronously": "If the timeout property is present in options and
    // has a positive value", wait for it (a timer), then queue "invoke idle
    // callback timeout" (IdleTimeout.fired). Without a timer - a context
    // built for tests - there is no timeout.
    const timeout_ms: u32 = if (options.was_passed) (options.value.timeout orelse 0) else 0;
    if (timeout_ms > 0) {
        if (instance.ctx.getOptionalTimer()) |timer| {
            const entry = &idle.requests.items[idle.requests.items.len - 1];
            entry.timeout = IdleTimeout.arm(internal.allocator, instance, timer, handle, timeout_ms);
        }
    }
    return handle;
}

/// One idle callback in a window's lists.
const IdleCallbackEntry = struct {
    /// The handle requestIdleCallback returned.
    handle: u32,
    /// OWNED: released once it has run, been cancelled, or its window's
    /// document has gone.
    callback: engine.CallbackFunction,
    /// Its timeout, while the timer is armed or its task queued.
    timeout: ?*IdleTimeout = null,

    /// Let the callback go and cancel its timeout. The entry is out of its
    /// list already.
    fn end(self: IdleCallbackEntry) void {
        if (self.timeout) |timeout| timeout.cancel();
        self.callback.release();
    }
};

/// A Window's requestIdleCallback state ("Window interface extensions").
const IdleCallbacks = struct {
    /// "A list of idle request callbacks", in posting order.
    requests: std.ArrayListUnmanaged(IdleCallbackEntry) = .empty,
    /// "A list of runnable idle callbacks", in posting order.
    runnable: std.ArrayListUnmanaged(IdleCallbackEntry) = .empty,
    /// "An idle callback identifier, which is a number which MUST initially
    /// be zero."
    identifier: u32 = 0,
    /// The window has asked its event loop for an idle period that has not
    /// started yet.
    period_requested: bool = false,
    /// The window's document was unloaded or destroyed: its tasks are not
    /// runnable again (Crane keeps no bfcache), so nothing more is kept -
    /// until a new document becomes the window's (setDocument), which a
    /// window reused for a navigable's first document is.
    ended: bool = false,
    /// setDocument replaced a document whose unloading document cleanup has
    /// not run yet: the next end step (endIdleCallbacks) is that document's,
    /// and must not end the new one's callbacks.
    replaced_pending_end: bool = false,

    /// Ask the event loop for an idle period, once until it starts.
    fn askForIdlePeriod(self: *IdleCallbacks, realm: runtime.Context) void {
        if (self.period_requested or self.ended) return;
        self.period_requested = true;
        idle_periods.requestIdlePeriod(realm, &startIdlePeriod);
    }

    /// The entry with `handle` in either list, removed from it.
    fn remove(self: *IdleCallbacks, handle: u32) ?IdleCallbackEntry {
        for (self.requests.items, 0..) |entry, i| {
            if (entry.handle == handle) return self.requests.orderedRemove(i);
        }
        for (self.runnable.items, 0..) |entry, i| {
            if (entry.handle == handle) return self.runnable.orderedRemove(i);
        }
        return null;
    }

    /// Every callback in both lists let go, their timeouts cancelled.
    fn end(self: *IdleCallbacks, allocator: Allocator) void {
        // Taken first: a callback's release runs no script, but nothing here
        // may iterate a list it could be changing.
        var requests = self.requests;
        var runnable = self.runnable;
        self.requests = .empty;
        self.runnable = .empty;
        for (requests.items) |entry| entry.end();
        for (runnable.items) |entry| entry.end();
        requests.deinit(allocator);
        runnable.deinit(allocator);
    }

    /// The Window's own end: callbacks released, the lists freed. A timeout
    /// left here is not cancelled (see InternalState.deinit).
    fn releaseCallbacks(self: *IdleCallbacks, allocator: Allocator) void {
        for (self.requests.items) |entry| entry.callback.release();
        for (self.runnable.items) |entry| entry.callback.release();
        self.requests.deinit(allocator);
        self.runnable.deinit(allocator);
        self.requests = .empty;
        self.runnable = .empty;
    }
};

/// The window of `realm`, and its idle callback state, while the realm can
/// still run script.
fn idleCallbacksOf(realm: runtime.Context) ?struct { window: *runtime.Instance, internal: *InternalState } {
    if (!realm.hasEngine()) return null;
    const window = windowOfRealm(realm) orelse return null;
    const internal = getInternal(window) orelse return null;
    return .{ .window = window, .internal = internal };
}

/// "Start an idle period" (steps 2-6), as the window's event loop runs it
/// for each window that asked (dom.idle_periods).
fn startIdlePeriod(realm: runtime.Context, period: idle_periods.Period) void {
    const found = idleCallbacksOf(realm) orelse return;
    const internal = found.internal;
    const idle = &internal.idle;
    idle.period_requested = false;
    if (idle.ended) return;
    // Step 1, "Optionally, if the user agent determines the idle period
    // should be delayed, return": the event loop decided that already.
    // Steps 2-5: "Append all entries from pending_list into run_list
    // preserving order", then "Clear pending_list".
    idle.runnable.appendSlice(internal.allocator, idle.requests.items) catch {
        // Kept where they are, for the next idle period.
        idle.askForIdlePeriod(realm);
        return;
    };
    idle.requests.clearRetainingCapacity();
    // Step 6: "Queue a task on the queue associated with the idle-task task
    // source, which performs the steps defined in the invoke idle callbacks
    // algorithm with window and getDeadline as parameters."
    if (idle.runnable.items.len > 0) InvokeIdleCallbacks.queue(internal.allocator, realm, period);
}

/// The task "invoke idle callbacks algorithm" runs in, on the idle-task task
/// source: the window's realm and its idle period (getDeadline).
const InvokeIdleCallbacks = struct {
    allocator: Allocator,
    realm: runtime.Context,
    period: idle_periods.Period,

    fn queue(allocator: Allocator, realm: runtime.Context, period: idle_periods.Period) void {
        const task = allocator.create(InvokeIdleCallbacks) catch {
            if (idleCallbacksOf(realm)) |found| found.internal.idle.askForIdlePeriod(realm);
            return;
        };
        task.* = .{ .allocator = allocator, .realm = realm, .period = period };
        task.queueSelf();
    }

    fn queueSelf(self: *InvokeIdleCallbacks) void {
        // "Queue a global task on the idle-task task source given window":
        // the task names the window (runtime.global_tasks), whose associated
        // Document when it runs is the task's document (HTML 8.1.7.1), whose
        // frame its time is (Long Animation Frames "record task start time";
        // lane loaf1). No loop (a context built for tests): no idle periods
        // either.
        runtime.global_tasks.queueRealmGlobalTask(self.realm, .idle_task, &run, self, &drop) catch self.allocator.destroy(self);
    }

    fn drop(context: ?*anyopaque) void {
        const self: *InvokeIdleCallbacks = @ptrCast(@alignCast(context orelse return));
        self.allocator.destroy(self);
    }

    /// Spec: https://w3c.github.io/requestidlecallback/#invoke-idle-callbacks-algorithm
    fn run(context: ?*anyopaque) void {
        const self: *InvokeIdleCallbacks = @ptrCast(@alignCast(context orelse return));
        const realm = self.realm;
        const found = idleCallbacksOf(realm) orelse return drop(self);
        const idle = &found.internal.idle;
        if (idle.ended) return drop(self);

        // Step 1, "If the user-agent believes it should end the idle period
        // early due to newly scheduled high-priority work, return": the
        // deadline below already ends it at the next timer.
        // 2. "Let now be the current time."
        const now: i64 = @intCast(found.internal.browser_clock.monotonicNow().ns);
        // 3. "If now is less than the result of calling getDeadline and the
        // window's list of runnable idle callbacks is not empty:"
        if (now < idle_periods.deadline(realm, self.period) and idle.runnable.items.len > 0) {
            // 3.1. "Pop the top callback from window's list of runnable idle
            // callbacks." Run in an idle period, its timeout no longer races.
            const entry = idle.runnable.orderedRemove(0);
            if (entry.timeout) |timeout| timeout.cancel();
            // 3.2-3.3. "Let deadlineArg be a new IdleDeadline whose get
            // deadline time algorithm is getDeadline." "Invoke callback with
            // « deadlineArg » and "report"."
            invokeIdleCallback(realm, entry.callback, .{ .period = self.period });
            entry.callback.release();
            // 3.4. "If window's list of runnable idle callbacks is not
            // empty, queue a task which performs the steps in the invoke
            // idle callbacks algorithm with getDeadline and window as
            // parameters and return from this algorithm." The callback may
            // have ended the window (a frame removing itself).
            const after = idleCallbacksOf(realm) orelse return drop(self);
            if (!after.internal.idle.ended and after.internal.idle.runnable.items.len > 0) return self.queueSelf();
            return drop(self);
        }
        // The idle period is over with runnable callbacks left: they run in
        // the next one.
        if (idle.runnable.items.len > 0) idle.askForIdlePeriod(realm);
        drop(self);
    }
};

/// A callback's timeout: "Wait for timeout milliseconds", then "Queue a task
/// on the queue associated with the idle-task task source, which performs
/// the invoke idle callback timeout algorithm, passing handle and window".
///
/// Owned by its timer while armed; by the task once the timer has fired; and
/// freed by whichever ends it, on every path:
/// - `cancel`, when the timer is cleared before it fires (its callback ran in
///   an idle period, was cancelled, or its window ended);
/// - the task, which finds its callback gone or runs it (`run`), or its
///   event loop's end, which drops a task that never runs (`drop`);
/// - the timer manager's end with the timer still armed - its event loop is
///   gone, the timer never fires and no task is queued: `dropArmed`, which
///   the manager runs for a timer armed with the owned form. With the plain
///   form nobody freed it: `cancel` frees only after a successful clear, and
///   an ended manager clears nothing (lane tl1,
///   tests/html/tl1_idle_timeout_owner_test.zig;
///   docs/lessons/architecture-a-task-queued-on-a-loop-that-never-runs-again-leaks-its-data.md).
const IdleTimeout = struct {
    allocator: Allocator,
    realm: runtime.Context,
    /// The window whose lists name this timeout, as (address, generation):
    /// read by `dropArmed`, which may run when the window has gone.
    window: *runtime.Instance,
    window_generation: u64,
    handle: u32,
    timer: runtime.TimerInterface,
    /// The armed timer; 0 once it has fired.
    id: runtime.TimerId = 0,

    fn arm(allocator: Allocator, window: *runtime.Instance, timer: runtime.TimerInterface, handle: u32, timeout_ms: u32) ?*IdleTimeout {
        const self = allocator.create(IdleTimeout) catch return null;
        self.* = .{
            .allocator = allocator,
            .realm = window.ctx,
            .window = window,
            .window_generation = runtime.SlabAllocator.generationOf(window),
            .handle = handle,
            .timer = timer,
        };
        // Owned by the timer; 0 also when the timer cannot promise the drop,
        // and then the callback has no timeout, as with no timer at all.
        self.id = timer.setTimeoutOwned(timeout_ms, &fired, self, &dropArmed);
        if (self.id == 0) {
            allocator.destroy(self);
            return null;
        }
        return self;
    }

    /// The timer manager ended with the timer armed: the timeout never
    /// comes. A window still there forgets it first - its later end must not
    /// `cancel` a record already freed, nor clear a timer whose manager is
    /// gone. Frees memory and nothing else, as every drop does.
    fn dropArmed(data: ?*anyopaque) void {
        const self: *IdleTimeout = @ptrCast(@alignCast(data orelse return));
        defer self.allocator.destroy(self);
        if (runtime.SlabAllocator.generationOf(self.window) != self.window_generation) return;
        const internal = getInternal(self.window) orelse return;
        for (internal.idle.requests.items) |*entry| {
            if (entry.timeout == self) entry.timeout = null;
        }
        for (internal.idle.runnable.items) |*entry| {
            if (entry.timeout == self) entry.timeout = null;
        }
    }

    /// Its callback ran in an idle period, was cancelled, or its window
    /// ended: "the idle and timeout callbacks are raced and cancel each
    /// other". A timer that has already fired leaves this to its task.
    fn cancel(self: *IdleTimeout) void {
        if (self.id != 0 and self.timer.clearTimeout(self.id)) self.allocator.destroy(self);
    }

    /// The timer fired (the event loop's timers, no realm entered): queue
    /// the task.
    fn fired(data: ?*anyopaque) void {
        const self: *IdleTimeout = @ptrCast(@alignCast(data orelse return));
        self.id = 0;
        if (!self.realm.hasEngine()) return self.allocator.destroy(self);
        // A global task given the window, as InvokeIdleCallbacks' task.
        runtime.global_tasks.queueRealmGlobalTask(self.realm, .idle_task, &run, self, &drop) catch self.allocator.destroy(self);
    }

    fn drop(context: ?*anyopaque) void {
        const self: *IdleTimeout = @ptrCast(@alignCast(context orelse return));
        self.allocator.destroy(self);
    }

    /// Spec: https://w3c.github.io/requestidlecallback/#invoke-idle-callback-timeout-algorithm
    fn run(context: ?*anyopaque) void {
        const self: *IdleTimeout = @ptrCast(@alignCast(context orelse return));
        defer self.allocator.destroy(self);
        const found = idleCallbacksOf(self.realm) orelse return;
        // 1. "Let callback be the result of finding the entry in window's
        // list of idle request callbacks or the list of runnable idle
        // callbacks that is associated with the value given by the handle".
        // 2.1. "Remove callback from both lists."
        const entry = found.internal.idle.remove(self.handle) orelse return;
        // 2.2-2.3. "Let now be the current time." "Let deadlineArg be a new
        // IdleDeadline. Set the get deadline time algorithm associated with
        // deadlineArg to an algorithm returning now and set the timeout
        // associated with deadlineArg to true."
        const now: i64 = @intCast(found.internal.browser_clock.monotonicNow().ns);
        // 2.4. "Invoke callback with « deadlineArg » and "report"."
        invokeIdleCallback(self.realm, entry.callback, .{ .timed_out = now });
        entry.callback.release();
    }
};

/// WebIDL "invoke" an IdleRequestCallback with a new IdleDeadline in
/// `realm`, reporting what it throws. `callback` stays the caller's.
fn invokeIdleCallback(realm: runtime.Context, callback: engine.CallbackFunction, deadline: idle_periods.Deadline) void {
    // Timed for a host's handler violation (Blink's ScriptedIdleTaskController
    // probe::UserCallback "requestIdleCallback", recurring) - one load while
    // none listens.
    const monitor = @import("dom").performance_monitor.active(realm);
    const started: ?i64 = if (monitor) |m| m.willCallback(true) else null;
    defer if (monitor) |m| if (m.didCallback(true, started)) |duration| m.reportHandler(realm, "requestIdleCallback", true, duration);
    const deadline_arg = idle_periods.createDeadline(realm, deadline) catch |err| {
        log.debug("an idle callback was not invoked: {}", .{err});
        return;
    };
    // Wrapped, the IdleDeadline is its wrapper's; never wrapped, it is still
    // ours to free.
    const generation = runtime.SlabAllocator.generationOf(deadline_arg);
    defer runtime.Instance.releaseIfUnwrapped(deadline_arg, generation);
    const returned = callbacks.call.IdleRequestCallback.invoke(realm, &callback, .undefined, .{ .deadline = deadline_arg }, .{
        .report = .{ .report = reportIdleCallbackException, .host = realm },
    }, realm.allocator) catch |err| {
        log.debug("an idle callback was not invoked: {}", .{err});
        return;
    };
    switch (returned) {
        .normal => |held| held.release(realm.allocator),
        .throw => |thrown| thrown.release(),
    }
}

/// HTML "report an exception" for the global of the realm the engine names -
/// the callback's associated realm - or else the idle callback's window's
/// (`host`).
fn reportIdleCallbackException(host: ?*anyopaque, info: *const engine.ErrorInfo) void {
    const window_realm: runtime.Context = @ptrCast(@alignCast(host orelse return));
    const realm = info.realm orelse window_realm;
    const record = realm.getRealm() orelse return;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return));
    const extracted: runtime.ErrorInfo = .{
        .message = info.message,
        .filename = info.filename,
        .lineno = info.lineno,
        .colno = info.colno,
        .error_value = if (info.error_value == .undefined) null else info.error_value,
    };
    _ = @import("html").report_exception.reportErrorInfo(global, &extracted, .{});
}

/// Window's unloading document cleanup step (dom.unloading_cleanup): the
/// document of `environment`'s window was unloaded or destroyed, so its
/// idle callbacks never run - their tasks are not runnable, and Crane keeps
/// no bfcache to make them so again. They are let go and their timeouts
/// cancelled now, while the event loop that holds the timers lives.
///
/// The step is keyed on the realm, which a window reused for a navigable's
/// first document shares with the initial about:blank one (HTML "create and
/// initialize a Document object" step 6). It ends the state of the document
/// that unloaded, never its successor's: Crane runs it before setDocument
/// gives the window its new document (the frame's commit unloads and destroys
/// the old document first, Blink's FrameLoader::DetachDocument order), and
/// setDocument then lets the window ask for idle periods again; were it to
/// run after, setDocument has marked it as the replaced document's, and it
/// ends nothing of the new one's.
fn endIdleCallbacks(environment: runtime.Context) void {
    const found = idleCallbacksOf(environment) orelse return;
    const idle = &found.internal.idle;
    if (idle.replaced_pending_end) {
        idle.replaced_pending_end = false;
        return;
    }
    idle.ended = true;
    idle.end(found.internal.allocator);
}

/// Operation: close
/// HTML §7.2.2.1, the close() method steps.
pub fn call_close(instance: *runtime.Instance) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // "1. Let thisTraversable be this's navigable. 2. If thisTraversable is
    // not a top-level traversable, then return."
    const bc = internal.browsing_context;
    if (bc.parent != null or bc.is_closed) return;
    // "3. If thisTraversable's is closing is true, then return."
    if (bc.is_closing or internal.closed) return;
    // Steps 4-6. Not modelled, stated: step 6's second condition - the
    // incumbent global's browsing context familiar with browsingContext.
    if (!bc.isScriptClosable()) return;
    // Step 5: "Let sourceSnapshotParams be the result of snapshotting source
    // snapshot params given thisTraversable's active document." Step 6's
    // third condition: "the incumbent global object's navigable is allowed
    // by sandboxing to navigate thisTraversable, given sourceSnapshotParams".
    if (windowOfRealm(engine.incumbentRealm())) |incumbent| {
        if (getInternal(incumbent)) |incumbent_internal| {
            if (internal.document) |document| {
                const flags = @import("dom").document_scripts.activeSandboxingFlags(document);
                if (!html_core.navigation.sandbox_navigation.allowedBySandboxingToNavigate(incumbent_internal.browsing_context, bc, .{
                    .sandboxing_flags = flags,
                    .has_transient_activation = @import("html").user_activation.hasTransientActivation(instance),
                })) return;
            }
        }
    }
    // Step 6.1: "Set thisTraversable's is closing to true."
    bc.is_closing = true;
    internal.closed = true;
    // Step 6.2: "Queue a task on the DOM manipulation task source to
    // definitely close thisTraversable."
    queueDefinitelyClose(instance);
}

/// A queued "definitely close": the window whose traversable it closes, held
/// as (address, generation).
const CloseTask = struct {
    window: *runtime.Instance,
    generation: u64,
    allocator: std.mem.Allocator,

    fn run(data: ?*anyopaque) void {
        const task: *CloseTask = @ptrCast(@alignCast(data orelse return));
        defer task.allocator.destroy(task);
        if (runtime.SlabAllocator.generationOf(task.window) != task.generation) return;
        engine.runTaskInRealm(task.window.ctx, steps, task.window) catch {};
    }

    /// The task never ran: its event loop ended with it queued (or, with no
    /// loop, its realm's timers ended with it armed) - the popup, or the
    /// whole Browser, went first.
    fn drop(data: ?*anyopaque) void {
        const task: *CloseTask = @ptrCast(@alignCast(data orelse return));
        task.allocator.destroy(task);
    }

    fn steps(data: ?*anyopaque) void {
        const window: *runtime.Instance = @ptrCast(@alignCast(data orelse return));
        // "Definitely close" is the navigable machinery's, HTMLIFrameElement's,
        // installed when the first iframe element is made: make one if no
        // page has yet. Nothing sees it.
        const auxiliary_navigables = @import("dom").auxiliary_navigables;
        // window.close(): "close" prompts to unload (HTML 7.2.2.1 step 6.2).
        _ = auxiliary_navigables.definitelyClose(window, .prompt);
    }
};

/// Step 6.2's task, queued on the window's event loop - in order with every
/// other task: a zero-delay setTimeout called before window.close() has its
/// task queued at its call (Context.zig queueAtCall), so it runs first, as
/// in Chromium (DOMTimer's immediate task is posted before Page::CloseSoon
/// posts its DoDeferredClose task) and Gecko (TimeoutExecutor's immediate
/// runnable is dispatched before nsGlobalWindowOuter::FinalClose dispatches
/// its nsCloseEvent, PostCloseEvent). It was
/// a zero-delay native timer, run from the loop's poll ahead of every queued
/// task: the page unloaded before a timer task queued earlier ran
/// (html/browsers/browsing-the-web/unloading-documents/
/// prompt-and-unload-script-closeable.html: testharness.js's load-time
/// setTimeout(0), which marks the harness loaded, lost to the close).
/// "Queue a task" names no document: the task is runnable whatever the
/// window's document becomes.
fn queueDefinitelyClose(window: *runtime.Instance) void {
    const task = window.ctx.allocator.create(CloseTask) catch return;
    task.* = .{ .window = window, .generation = runtime.SlabAllocator.generationOf(window), .allocator = window.ctx.allocator };
    if (window.ctx.getOptionalEventLoop()) |loop| {
        // The loop's end drops it (CloseTask.drop) if it never runs.
        loop.queueTask(.{ .callback = CloseTask.run, .context = task, .drop = CloseTask.drop, .source = .dom_manipulation });
        return;
    }
    // A realm with no event loop (an engine test's): its timer, as before.
    const timer = window.ctx.getOptionalTimer() orelse return task.allocator.destroy(task);
    // Owned by the timer: a task its realm's end drops is freed then. With a
    // plain timer, a popup closed just before its Browser ended leaked this
    // task - lane httpcache1's one intermittent allocation (lane leaks6;
    // docs/lessons/architecture-a-task-queued-on-a-loop-that-never-runs-again-leaks-its-data.md).
    if (timer.setTimeoutOwned(0, CloseTask.run, task, CloseTask.drop) != 0) return;
    // Not armed - the timer cannot promise the drop, or it failed: nothing
    // holds the task, and the close is not queued. It was armed on the plain
    // form here, which is the leak above again for such a timer (lane tl1:
    // no heap data on a plain timer).
    task.allocator.destroy(task);
}

/// Operation: getDigitalGoodsService
pub fn call_getDigitalGoodsService(instance: *runtime.Instance, serviceProvider: runtime.DOMString) anyerror!runtime.JSValue {
    _ = instance;
    _ = serviceProvider;
    return error.NotImplemented;
}

/// Operation: moveBy
/// Per CSSOM View: Moves the window by the specified delta.
pub fn call_moveBy(instance: *runtime.Instance, x: i32, y: i32) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Check if window is closed
    if (internal.closed) {
        return;
    }

    // Apply delta to screen position: the tab's window when it has a rect.
    var rect = currentWindowRect(internal);
    rect.x +%= x;
    rect.y +%= y;
    moveOrResize(instance, internal, rect);
}

/// Operation: getSelection
/// Selection API: "The method must invoke and return the result of
/// getSelection() on this's associated Document."
pub fn call_getSelection(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const document = try interfaces.Window.get_document(instance);
    return interfaces.Document.call_getSelection(document);
}

/// Operation: find (no spec; all three browsers ship it - specs/supplementary/
/// window-find.idl). Blink's LocalDOMWindow::find, in html.find_in_page:
/// searchInFrames and showDialog are ignored, as Blink and WebKit ignore them.
pub fn call_find(
    instance: *runtime.Instance,
    string: webidl.Opt(runtime.DOMString),
    caseSensitive: webidl.Opt(bool),
    backwards: webidl.Opt(bool),
    wrap: webidl.Opt(bool),
    wholeWord: webidl.Opt(bool),
    searchInFrames: webidl.Opt(bool),
    showDialog: webidl.Opt(bool),
) anyerror!bool {
    _ = searchInFrames;
    _ = showDialog;
    if ((getInternal(instance) orelse return error.InvalidStateError).closed) return false;
    const text: []const u8 = if (string.wasPassed()) string.getValue().asSlice() else "";
    return @import("html").find_in_page.find(instance, text, .{
        .case_sensitive = caseSensitive.getOrDefault(false),
        .backwards = backwards.getOrDefault(false),
        .wrap = wrap.getOrDefault(false),
        .whole_word = wholeWord.getOrDefault(false),
    });
}

/// Operation: stop
/// Per spec: Cancels the document loading.
pub fn call_stop(instance: *runtime.Instance) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Check if window is closed
    if (internal.closed) {
        return; // No-op if window is closed
    }

    // Step 1: "If this's navigable is null, then return."
    if (navigableOf(instance, internal) == null) return;
    // Step 2: "Stop loading this's navigable": a frame's or popup's ongoing
    // navigation is set to null (dom.content_navigables) - its fetch ends,
    // and nothing commits - which informs the navigation API about aborting
    // navigation. The top-level page has no navigation of Crane's to end:
    // its navigation API is informed directly (an intercepted navigation's
    // navigate event is aborted either way). The same owner hook performs
    // step 3, aborting the document and its descendants.
    if (get_document(instance)) |document| {
        @import("dom").content_navigables.stopLoading(document);
        // The abort ends the document's load if its load event has not run:
        // "complete" now, no load, and its container no longer waits on it -
        // Blink's StopAllLoaders -> Document::CancelParsing (the deviation
        // and its evidence: Document's lifecycleStopLoad).
        @import("dom").document_lifecycle.stopLoad(document);
    } else |_| {}
    @import("dom").navigation_api.informAboutAbortingNavigation(instance);
}

/// Operation: resizeBy
/// Per CSSOM View: Resizes the window by the specified delta.
pub fn call_resizeBy(instance: *runtime.Instance, x: i32, y: i32) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Check if window is closed
    if (internal.closed) {
        return;
    }

    // Apply delta to outer dimensions: the tab's window when it has a rect.
    var rect = currentWindowRect(internal);
    rect.width +%= x;
    rect.height +%= y;
    moveOrResize(instance, internal, rect);
}

/// Operation: open
/// Spec: HTML "window open steps"
/// https://html.spec.whatwg.org/multipage/nav-history-apis.html#window-open-steps
///
/// `_self`, `_parent` and `_top` navigate the navigable they name (step 16.1)
/// through dom.navigables, which for the top-level page runs what this engine
/// can of "navigate" - a fragment navigation and the navigate event.
pub fn call_open(this: *runtime.Instance, url: webidl.Opt(runtime.USVString), target: webidl.Opt(runtime.DOMString), features: webidl.Opt(runtime.DOMString)) anyerror!?typedefs.WindowProxy {
    if ((getInternal(this) orelse return error.InvalidStateError).closed) return null;
    // Step 1: "If the event loop's termination nesting level is nonzero,
    // return null" - no popups from beforeunload, pagehide or unload. The
    // event loop is this Window's agent's: the level is on its host.
    if (html_core.navigation.termination_nesting.active(@import("dom").agent_hosts.of(this.ctx))) return null;

    // The entry global supplies the source Document, URL/referrer, and
    // creator for a new popup. Existing-target selection starts from this
    // Window, matching browsers (see the named lookup below).
    const instance = entryWindow() orelse this;
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const allocator = internal.allocator;

    // Step 2: "Let sourceDocument be the entry global object's associated
    // Document".
    const source_document = try get_document(instance);
    // Its transient activation now, before step 13's choosing a navigable
    // consumes it: the new popup's navigation request carries it as its
    // user-activation (Sec-Fetch-User), as Chrome's and Firefox's do.
    const source_activated = @import("html").user_activation.hasTransientActivation(instance);

    // Steps 3-4: "Set urlRecord to the result of encoding-parsing a URL given
    // url, relative to sourceDocument"; failure throws a "SyntaxError".
    // sourceDocument's base URL and character encoding (HTML "encoding-parsing
    // a URL" steps 1-2): a windows-1252 entry document encodes U+00E5 in the
    // query as %E5. Chrome 157, Firefox 160 and Safari 27.2 all pass
    // query-encoding/windows-1252.html?include=window-open (wpt.fyi
    // 2358bd4835).
    const url_str: []const u8 = if (url.wasPassed()) url.getValue() else "";
    const url_record: ?[]const u8 = if (url_str.len == 0) null else (try @import("dom").encoding_parse.encodingParseAndSerializeWithAllocator(allocator, source_document, url_str)) orelse return error.SyntaxError;
    defer if (url_record) |u| allocator.free(u);

    // Step 5: "If target is the empty string, then set target to "_blank"."
    const given_target: []const u8 = if (target.wasPassed()) target.getValue().asSlice() else "";
    const target_str: []const u8 = if (given_target.len == 0) "_blank" else given_target;

    // Steps 6-12: tokenize the features; noreferrer implies noopener.
    // "Get noopener for window open" step 1: a blob URL whose creator is not
    // same site with sourceDocument's top-level origin forces noopener
    // (dom.blob_partition.forcesNoopener).
    const window_features = WindowFeatures.parse(if (features.wasPassed()) features.getValue().asSlice() else "");
    const blob_noopener = if (url_record) |u| @import("dom").blob_partition.forcesNoopener(instance, u) else false;
    const noopener = blob_noopener or window_features.noopener or window_features.noreferrer;
    // Steps 11-12: "Let referrerPolicy be the empty string. If noreferrer is
    // true, then set noopener to true and set referrerPolicy to
    // "no-referrer"."
    const referrer_policy: @FieldType(html_core.window.iframe_integration.NavigateRequest, "referrer_policy") = if (window_features.noreferrer) .no_referrer else .empty;

    // Step 13: the rules for choosing a navigable. The keywords name this
    // one (see the deviation above).
    if (std.ascii.eqlIgnoreCase(target_str, "_self") or
        std.ascii.eqlIgnoreCase(target_str, "_parent") or
        std.ascii.eqlIgnoreCase(target_str, "_top"))
    {
        // Step 16.1: "If urlRecord is not null, then navigate targetNavigable
        // to urlRecord using sourceDocument". The navigable containers
        // install the navigation; a page with none makes one to install it.
        if (url_record) |u| {
            const navigables = @import("dom").navigables;
            // The rules start from this's navigable; sourceDocument navigates.
            const this_document = interfaces.Window.get_document(this) catch source_document;
            navigables.navigateByTarget(source_document, .{ .target = target_str, .url = u, .noopener = noopener, .current_document = this_document });
        }
        // Steps 18-19: these special targets return their WindowProxy even
        // with noopener. Chrome/Firefox pass all three targets; Safari also
        // passes _parent and _top (window-open-noopener.html).
        if (std.ascii.eqlIgnoreCase(target_str, "_parent")) return (interfaces.Window.get_parent(this) catch null) orelse getWindowProxy(this);
        if (std.ascii.eqlIgnoreCase(target_str, "_top")) return (interfaces.Window.get_top(this) catch null) orelse getWindowProxy(this);
        return getWindowProxy(this);
    }

    // A name an open popup carries is that popup - any popup of the pages
    // related to this one: the root of the opener chain and every popup
    // opened from it, however deep. A popup's own script calling
    // `opener.open(url, name)` has the popup as the entry global, and the
    // name is one its opener gave.
    // "The rules for choosing a navigable" step 7: "find a navigable by
    // target name" whatever noopener is - noopener decides only what a NEW
    // top-level traversable is (step 8.7). A window that was opened with
    // noopener is in a browsing context group of its own, which step 7's
    // search of this page's group never reaches (`namedPopup`).
    if (!std.ascii.eqlIgnoreCase(target_str, "_blank")) {
        // A frame of the source's page carrying the name, first - "find a
        // navigable by target name" looks through every navigable the
        // source is familiar with, and its page's frames are.
        const navigables = @import("dom").navigables;
        const this_document = interfaces.Window.get_document(this) catch source_document;
        if (navigables.findByName(this_document, target_str)) |frame_window| {
            // Step 16.1: navigate it, then (step 18) return its WindowProxy -
            // or null with noopener.
            if (url_record) |u| navigables.navigateByTarget(source_document, .{ .target = target_str, .url = u, .current_document = this_document, .noopener = noopener });
            // Step 16.2: "If noopener is false, then set targetNavigable's
            // active browsing context's opener browsing context to
            // sourceDocument's browsing context." Chrome, Firefox and Safari
            // pass windows/embedded-opener.html (wpt.fyi 94f58d592d): the
            // frame's window.opener is the window that opened it by name.
            // Only for a frame another browsing context opened: a popup found
            // by name keeps the opener it has.
            //
            // Deviation, stated (golden rule 2, all three browsers aligned;
            // [ruling nav5-2b]): the opener is the RECEIVER's browsing
            // context - the Window whose open() was called - not the entry
            // global's (sourceDocument). Top's script calling
            // caller.contentWindow.open('', name) makes the named frame's
            // opener `caller` in Chrome 157, Firefox 161 and Safari 27
            // (crane/or2-named-opener.html subtest 3; probe
            // tmp/nav5/probe/pages/or2-diag.html). The engines' code, read for
            // the algorithm (none copied):
            // - Blink LocalDOMWindow::open: `if (!result.new_window)
            //   result.frame->SetOpener(GetFrame())`, GetFrame() the
            //   receiver's frame (third_party/blink/renderer/core/frame/
            //   local_dom_window.cc, chromium d7d22281a2);
            // - WebKit LocalDOMWindow::open passes `*frame` (this->frame())
            //   to createWindow as openerFrame, whose named-frame branch
            //   calls `frame->updateOpener(openerFrame)` unless noopener
            //   (Source/WebCore/page/LocalDOMWindow.cpp, Source/WebCore/
            //   loader/FrameLoader.cpp createWindow, WebKit 90fd9a71d9);
            // - Gecko nsWindowWatcher::OpenWindowInternal: an existing target
            //   gets `targetBC->SetOpener(parentBC)`, parentBC the receiver
            //   outer window's browsing context (toolkit/components/
            //   windowwatcher/nsWindowWatcher.cpp, firefox bf2ea7000c).
            // A new popup's opener (below) is not this path.
            if (!noopener and frame_window != this) setOpener(frame_window, this) catch {};
            return if (noopener) null else frame_window;
        }
        // Deviation from HTML window-open step 13, which starts selection
        // from sourceDocument's entry global: all three engines use the
        // receiver. Blink LocalDOMWindow::open selects on GetFrame()->Tree();
        // WebKit LocalDOMWindow::open passes this->frame() to createWindow;
        // Gecko OpenWindow2 looks up names relative to its receiver parent.
        // https://github.com/chromium/chromium/blob/main/third_party/blink/renderer/core/frame/local_dom_window.cc
        // https://github.com/WebKit/WebKit/blob/main/Source/WebCore/page/LocalDOMWindow.cpp
        // https://github.com/mozilla-firefox/firefox/blob/main/toolkit/components/windowwatcher/nsWindowWatcher.cpp
        // Steps 4 and 7 must share the receiver: skipping the entry top here
        // can exclude a popup whose callback has called into its opener.
        if (popupByName(this, target_str)) |found| {
            // Step 16.1: "If urlRecord is not null, then navigate targetNavigable
            // to urlRecord using sourceDocument, with referrerPolicy and
            // exceptionsEnabled set to true."
            if (url_record) |u| {
                if (found.integration) |integration| {
                    integration.navigate(u, .{ .source_document = @ptrCast(source_document), .referrer_policy = referrer_policy });
                } else {
                    const host_document = interfaces.Window.get_document(found.window) catch return null;
                    // A host has no integration. _self takes its existing
                    // page-navigation branch without another name search.
                    navigables.navigateByTarget(source_document, .{ .target = "_self", .url = u, .current_document = host_document, .noopener = noopener });
                }
            }
            return if (noopener) null else found.window;
        }
    }

    // "The rules for choosing a navigable" step 3: "Let sandboxingFlagSet be
    // currentNavigable's active document's active sandboxing flag set" -
    // this's navigable's, which the rules are given (step 13) whatever the
    // entry global. Step 8: with its sandboxed auxiliary navigation browsing
    // context flag set no new top-level traversable is made, and (step 14)
    // "if targetNavigable is null, then return null".
    // Step 8.4's opener policy check (below) decides the new window's name
    // and noopener, which a host is told first.
    const coop_noopener = crossOriginUnderSameOriginOpenerPolicy(this);
    // A host hears that a new window is asked for (CDP's Page.windowOpen,
    // html_core.navigation.window_open) before the sandbox's check and
    // before the window exists: Blink's probe::WindowOpen in
    // CreateNewWindow (core/page/create_window.cc) runs there, after the
    // target name found no frame. Its user gesture is the activation before
    // step 13 consumes it.
    notifyWindowOpen(this, url_record orelse "", if (coop_noopener) "_blank" else target_str, window_features.geometry, window_features.popup and !(noopener or coop_noopener), noopener or coop_noopener, source_activated);
    const current_flags = sandboxingFlagsOfWindow(this);
    if (current_flags.auxiliary_navigation) return null;

    // Step 15: a new top-level traversable, auxiliary unless noopener.
    // Step 15.1: "Set targetNavigable's active browsing context's is popup
    // to the result of checking if a popup window is requested". Deviation,
    // stated, matching Chrome and Safari (window-open-popup-behavior passes
    // 51/51 in both; Firefox follows the text): a window opened with noopener
    // or noreferrer is never a popup, whatever its features.
    // "The rules for choosing a navigable" step 8.4: "If currentDocument's
    // opener policy's value is "same-origin" or "same-origin-plus-COEP", and
    // currentDocument's origin is not same origin with currentDocument's
    // relevant settings object's top-level origin": noopener is true, the
    // name "_blank", windowType "new with no opener" - "nested documents
    // that are cross-origin with their top-level browsing context's active
    // document always set noopener to true" (currentDocument: this's
    // navigable's active document).
    const new_noopener = noopener or coop_noopener;
    const new_target = if (coop_noopener) "_blank" else target_str;
    const is_popup = window_features.popup and !new_noopener;
    // Its first navigation goes to urlRecord (step 15.3: about:blank when
    // null), which the host hears with the traversable made (GitHub #535).
    const created = try newTopLevelTraversable(instance, new_target, new_noopener, is_popup, this, url_record orelse "about:blank") orelse return null;
    const integration = created.integration;
    // Step 15.2: "Set up browsing context features for targetNavigable's
    // active browsing context given tokenizedFeatures" - the window's
    // position and viewport size, which each of its Windows reports
    // (replaceBrowsingContext gives a later one the same).
    if (getInternal(created.window)) |created_internal| {
        created_internal.browsing_context.requested_window = window_features.geometry;
        applyRequestedWindow(created_internal);
    }

    // Steps 15.3-15.5: navigate it, unless the URL is about:blank - the
    // initial document it already has. "Navigate" fetches in parallel and
    // commits in a later task, so open() returns the window before its page
    // loads, as it must for `w.onload = f` to hear the load.
    // Step 15.3: a null urlRecord is about:blank. With step 15.4 that settles
    // the window's initial about:blank - its first navigation, as each
    // browser's own about:blank load here is (Chrome's synchronous commit,
    // Firefox's and WebKit's synchronous initial load): a later navigation
    // of it to about:blank is not a first one and commits from a task
    // (IFrameIntegration.first_navigation_pending, [ruling blank1-1]).
    if (url_record == null or html_core.navigation.navigate_steps.matchesAboutBlank(url_record.?)) integration.settleInitialAboutBlank();
    if (url_record) |u| {
        if (html_core.navigation.navigate_steps.matchesAboutBlank(u)) {
            // Step 15.4: "If urlRecord matches about:blank, then perform the
            // URL and history update steps given targetNavigable's active
            // document and urlRecord" - about:blank#frag or ?query becomes the
            // initial about:blank's URL, a replace, with no navigation.
            if (!std.mem.eql(u8, u, "about:blank")) {
                if (!@import("dom").history_traversal.isInstalled()) _ = get_history(created.window) catch {};
                @import("dom").history_traversal.urlAndHistoryUpdate(created.window, u, null, .replace);
            }
        } else integration.navigate(u, .{ .source_document = @ptrCast(source_document), .referrer_policy = referrer_policy, .has_transient_activation = source_activated });
    }

    // Steps 17-18: "If noopener is true or windowType is "new with no
    // opener", then return null. Return targetNavigable's active WindowProxy."
    return if (new_noopener) null else created.window;
}

/// The rules for choosing a navigable step 8.4's condition for `window`'s
/// associated Document (currentDocument): its opener policy's value is
/// "same-origin" or "same-origin-plus-COEP", and its origin is not same
/// origin with its relevant settings object's top-level origin.
fn crossOriginUnderSameOriginOpenerPolicy(window: *runtime.Instance) bool {
    const container = settingsPolicyContainer(window) orelse return false;
    switch (container.openerPolicy().value) {
        .same_origin, .same_origin_plus_coep => {},
        .unsafe_none, .same_origin_allow_popups, .noopener_allow_popups => return false,
    }
    const internal = getInternal(window) orelse return false;
    const own = effectiveOrigin(window, internal);
    const top = (settingsTopLevelOrigin(window) catch return false) orelse return true;
    defer window.ctx.allocator.free(top);
    // An opaque origin is same origin with nothing but itself, and no
    // serialization tells two apart: "null" is never same origin here.
    if (std.mem.eql(u8, own, "null")) return true;
    return !std.mem.eql(u8, own, top);
}

const NamedPopup = struct {
    /// Null for a host page, whose Window identifies the target.
    integration: ?*html_core.IFrameIntegration,
    window: *runtime.Instance,
};

/// "Find a navigable by target name" steps 5-7: search the other top-level
/// contexts in this page's group, including their frames. Blink's
/// FrameTree::FindFrameForNavigationInternal likewise visits related pages.
fn popupByName(window: *runtime.Instance, name: []const u8) ?NamedPopup {
    const internal = getInternal(window) orelse return null;
    const current = internal.browsing_context;
    const top = current.getTop();
    const navigables = current.navigables orelse return null;
    // Step 7 permits a consistent order: use the Browser's live-list order.
    // This synchronous traversal runs no script and retains no list entry.
    // Group membership survives disowning an opener; an opener-chain walk
    // cannot enumerate the group.
    for (navigables.contexts()) |candidate| {
        if (candidate == top or candidate.parent != null or candidate.orphaned or
            candidate.is_closed or candidate.is_closing) continue;
        if (candidate.virtual_group_id != top.virtual_group_id) continue;
        const page: *runtime.Instance = @ptrCast(@alignCast(candidate.getActiveWindow() orelse continue));
        if (namedPopup(page, name, current)) |found| return found;
    }
    return null;
}

/// "The rules for choosing a navigable" step 8 for `window`'s navigable (the
/// currentNavigable): "creating a new top-level traversable" - given
/// `window`'s browsing context as the opener, or given null with noopener -
/// its target name `target` unless that is "_blank", showing its initial
/// about:blank document. The popup is its Browser's (dom.auxiliary_navigables
/// .Popups), never `window`'s: nothing about the opener's lifetime ends it.
/// The machinery is HTMLIFrameElement's (dom.auxiliary_navigables).
/// `first_url` is where its first navigation goes, for the navigation
/// observer (dom.auxiliary_navigables.create). Null when none can be made.
fn newTopLevelTraversable(window: *runtime.Instance, target: []const u8, noopener: bool, is_popup: bool, current_window: *runtime.Instance, first_url: []const u8) error{OutOfMemory}!?struct { integration: *html_core.IFrameIntegration, window: *runtime.Instance } {
    const internal = getInternal(window) orelse return null;
    const allocator = internal.allocator;
    const auxiliary_navigables = @import("dom").auxiliary_navigables;
    // Step 3's sandboxingFlagSet: the current navigable's active document's.
    // Step 9: "If sandboxingFlagSet's sandbox propagates to auxiliary
    // browsing contexts flag is set, then all the flags that are set in
    // sandboxingFlagSet must be set in chosen's active browsing context's
    // popup sandboxing flag set."
    const current_flags = sandboxingFlagsOfWindow(current_window);
    const popup_flags = @import("dom").sandboxing.popupSandboxingFlags(current_flags);
    // Choosing a navigable, step 8.1: consume only when creating a new
    // traversable. `window` is the entry global for open(), or the element's
    // document's Window for links/forms; `current_window` is open()'s this.
    // HTML PR 10547 deliberately chose the entry global. The multi-global
    // failures in Chromium 379674022 and Gecko 1931035 are spec lag, not a
    // contrary browser policy: https://github.com/whatwg/html/pull/10547.
    @import("html").user_activation.consume(window);
    // The popup's initial about:blank takes its creator's origin - the
    // opener's active DOCUMENT's ("create a new browsing context and
    // document" step 5.1), which the machinery reads from the document's
    // origin record, not from this Window. A noopener popup's has no
    // creator (step 8.7: "given null"): a new policy container - but its
    // opener's origin still (HTMLIFrameElement.createAuxiliaryNavigable says
    // why).
    const created = auxiliary_navigables.create(allocator, @ptrCast(internal.browsing_context), is_popup, popup_flags, noopener, first_url) orelse return null;
    const integration: *html_core.IFrameIntegration = @ptrCast(@alignCast(created.integration));
    const scope = window.ctx.browserScope() orelse {
        integration.deinit();
        allocator.destroy(integration);
        return null;
    };
    auxiliary_navigables.keep(scope, integration) catch {
        integration.deinit();
        allocator.destroy(integration);
        return error.OutOfMemory;
    };
    // HTML "create a new top-level traversable", step 10: only an opener
    // supplies a session-storage snapshot. An iframe opener uses its TOP's
    // whole shed; a named target reused by window.open never reaches here.
    // The owner list holds the integration before storage is published, so
    // an append failure cannot leave an unreachable tab's copied shelves.
    if (!noopener) if (integration.browsing_context) |created_bc| {
        // The traversables' sheds are their tabs' (Storage 4.3: each
        // traversable navigable holds its own): the opener's tab's, when it
        // has one, copied into the new tab's.
        const browser_state = @import("dom").browser_state;
        if (internal.browsing_context.tabScope()) |opener_tab| if (opener_tab.get(.session_storage, web_storage.TraversableStorageShed)) |source| {
            if (created_bc.tabScope()) |new_tab| if (new_tab != opener_tab) {
                if (browser_state.sessionStorageShedIn(new_tab)) |copy| {
                    web_storage.web_storage.cloneSessionStorage(source, copy) catch {};
                }
            };
        };
    };
    // Steps 8.5-8.6: a named target names the new navigable.
    if (!std.ascii.eqlIgnoreCase(target, "_blank")) {
        if (integration.browsing_context) |bc| bc.setTargetName(target) catch {};
    }
    // Its initial about:blank document takes this window's secure context
    // (WebKit Document::initSecurityContext: the owner is the parent, else
    // the opener); taken now, so the answer does not follow this window's
    // later navigations.
    if (getInternal(created.window)) |created_internal| created_internal.creator_is_secure_context = secureContext(window, 0);
    // Steps 8.7-8.8: its opener is this window, unless noopener - which makes
    // it a new top-level traversable "given null" opener, in a browsing
    // context group of its own (made so by the machinery, before its initial
    // about:blank document's realm).
    if (noopener) {
        setOpenerNoopener(created.window) catch {};
        if (integration.browsing_context) |bc| {
            // Deviation, stated (golden rule 2): step 8.8.2's one permitted
            // sandboxed navigator is set in the opener branch only, so a
            // sandboxed document's noopener popup could not be navigated by
            // the window open steps' own navigation; Chrome 157, Firefox 160
            // and Safari 27.2 all load it (html/cross-origin-opener-policy/
            // coop-sandbox.https.html and coop-coep-sandbox.https.html,
            // "allow-popups allow-scripts allow-popups-to-escape-sandbox":
            // a sandboxed srcdoc frame under COOP same-origin opens with
            // noopener by step 8.4, and its popup loads).
            if (current_flags.navigation) bc.one_permitted_sandboxed_navigator = internal.browsing_context;
        }
    } else {
        setOpener(created.window, window) catch {};
        // Step 8.8.2: "If sandboxingFlagSet's sandboxed navigation browsing
        // context flag is set, then set chosen's active browsing context's
        // one permitted sandboxed navigator to currentNavigable's active
        // browsing context" - the context it was created given, its opener:
        // "which allows the browsing context that created them to actually
        // navigate them". Crane's opener is `window`'s (the entry global's,
        // as call_open states), which then navigates it; Blink's
        // LocalFrame::CanNavigate lets a sandboxed frame navigate a popup
        // whose opener it is (popup-from-initial-empty-sandboxed-document:
        // `iframe_name.open(url)` from the sandboxed frame).
        if (current_flags.navigation) {
            if (integration.browsing_context) |bc| bc.one_permitted_sandboxed_navigator = internal.browsing_context;
        }
    }
    return .{ .integration = integration, .window = created.window };
}

/// Tell the opener's Browser that a page asks for a new window
/// (html_core.navigation.window_open; CDP's Page.windowOpen): `opener`'s
/// tab and navigable, the URL (empty: none), the name the window gets, and
/// the features Blink's InspectorPageAgent lists.
fn notifyWindowOpen(opener: *runtime.Instance, url: []const u8, name: []const u8, geometry: html_core.window.browsing_context.WindowGeometry, is_popup: bool, noopener: bool, user_gesture: bool) void {
    const bc = @import("dom").browser_state.browsingContextOf(opener) orelse return;
    const window_open = html_core.navigation.window_open;
    if (bc.navigables == null or bc.navigables.?.window_open == null) return;
    var features: window_open.FeatureList = .{};
    features.fill(geometry, is_popup, noopener);
    window_open.opened(bc.navigables, &.{
        .tab = bc.getTop().id,
        .navigable = bc.id,
        .url = url,
        .name = name,
        .features = features.slice(),
        .user_gesture = user_gesture,
    });
}

/// `window`'s associated Document's active sandboxing flag set: what "the
/// rules for choosing a navigable" read as sandboxingFlagSet for the
/// navigable whose active window `window` is. Empty with no document.
fn sandboxingFlagsOfWindow(window: *runtime.Instance) @import("dom").sandboxing.SandboxingFlagSet {
    const internal = getInternal(window) orelse return .empty;
    const document = internal.document orelse return .empty;
    return @import("dom").document_scripts.activeSandboxingFlags(document);
}

/// dom.auxiliary_navigables: the rest of "the rules for choosing a navigable"
/// for a hyperlink or a form whose target names no frame of its page - an
/// open popup of that name in the page's group (step 7), else a new
/// top-level traversable (step 8).
fn chooseTopLevelTraversable(current_window: *runtime.Instance, target: []const u8, noopener: bool, url: []const u8) ?@import("dom").auxiliary_navigables.Chosen {
    if (!std.ascii.eqlIgnoreCase(target, "_blank")) {
        if (popupByName(current_window, target)) |found| return .{
            .integration = if (found.integration) |integration| @ptrCast(integration) else null,
            .window = found.window,
        };
    }
    // Step 8: no new top-level traversable for a document whose active
    // sandboxing flag set has the sandboxed auxiliary navigation browsing
    // context flag set.
    // Step 8.4: a nested document cross-origin with its top-level origin
    // under "same-origin" opens with noopener, named "_blank".
    const coop_noopener = crossOriginUnderSameOriginOpenerPolicy(current_window);
    // A host hears the new window asked for, before the sandbox's check
    // (Blink's probe::WindowOpen, as in open() above). A link or form names
    // no features; its user gesture is the window's transient activation.
    notifyWindowOpen(current_window, url, if (coop_noopener) "_blank" else target, .{}, false, noopener or coop_noopener, @import("html").user_activation.hasTransientActivation(current_window));
    if (sandboxingFlagsOfWindow(current_window).auxiliary_navigation) return null;
    const created = (newTopLevelTraversable(current_window, if (coop_noopener) "_blank" else target, noopener or coop_noopener, false, current_window, url) catch null) orelse return null;
    return .{ .integration = @ptrCast(created.integration), .window = created.window };
}

/// Step 7.3: the named navigable among a related page's inclusive
/// descendants, provided the calling context is familiar with it.
fn namedPopup(window: *runtime.Instance, name: []const u8, current: *html_core.BrowsingContext) ?NamedPopup {
    const internal = getInternal(window) orelse return null;
    const document = internal.document orelse return null;
    const navigables = @import("dom").navigables;
    const allocator = runtime.allocatorOf(document);
    var documents = navigables.inclusiveDescendantDocuments(document, allocator);
    defer documents.deinit(allocator);
    const group = current.getTop().virtual_group_id;
    for (documents.items) |entry| {
        const bc = entry.browsing_context orelse internal.browsing_context;
        if (bc.orphaned or bc.is_closed or bc.is_closing) continue;
        if (bc.virtual_group_id != group) continue;
        if (!std.mem.eql(u8, bc.target_name, name)) continue;
        if (!familiarNamedContext(current, bc)) continue;
        const integration = navigables.integrationOf(@ptrCast(bc));
        const target: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse continue));
        return .{ .integration = integration, .window = target };
    }
    return null;
}

/// HTML "familiar with", for the active documents of two live contexts.
/// Group membership alone is insufficient: a foreign page's child is not
/// familiar just because its top-level page was opened by this one.
/// Blink's LocalFrame::CanNavigate/CanAccessAncestor likewise compare the
/// target/ancestor origins and the auxiliary opener when resolving names.
fn familiarNamedContext(current: *html_core.BrowsingContext, other: *html_core.BrowsingContext) bool {
    const navigables = current.navigables orelse return false;
    const contexts = navigables.contexts();
    const a = liveNamedContext(contexts, current) orelse return false;
    const a_origin = namedContextOrigin(a) orelse return false;
    const a_top: ?*html_core.BrowsingContext = blk: {
        var ancestor = a;
        for (0..contexts.len) |_| {
            const parent = ancestor.parent orelse break :blk ancestor;
            ancestor = liveNamedContext(contexts, parent) orelse break :blk null;
        }
        break :blk null;
    };
    var b = liveNamedContext(contexts, other) orelse return false;

    // Steps 1, 2 and 4 are alternatives to step 3's recursive result, so
    // check them before tail-following B's auxiliary opener. A valid chain
    // has at most contexts.len entries; that bound also terminates cycles
    // without truncating a longer valid chain at an arbitrary fixed depth.
    for (0..contexts.len) |_| {
        // 1. A's and B's active documents have the same origin.
        if (namedContextOrigin(b)) |b_origin| {
            if (@import("dom").origin_record.sameOrigin(a_origin, b_origin)) return true;
        }
        // 2. B is A's top-level browsing context.
        if (a_top == b) return true;
        // 4. An ancestor of B has the same origin as A's active document.
        var ancestor = liveNamedContext(contexts, b.parent);
        for (0..contexts.len) |_| {
            const parent = ancestor orelse break;
            if (namedContextOrigin(parent)) |origin| {
                if (@import("dom").origin_record.sameOrigin(a_origin, origin)) return true;
            }
            ancestor = liveNamedContext(contexts, parent.parent);
        }
        // 3. B is auxiliary and A is familiar with B's opener.
        if (b.parent != null or b.disowned) return false;
        b = liveNamedContext(contexts, b.opener) orelse return false;
    }
    return false;
}

/// Borrow a context from the Browser's live list before following a stored
/// parent/opener edge. The lookup runs no script and retains no pointer.
fn liveNamedContext(contexts: []const *html_core.BrowsingContext, wanted: ?*html_core.BrowsingContext) ?*html_core.BrowsingContext {
    const pointer = wanted orelse return null;
    for (contexts) |context| {
        if (context != pointer) continue;
        if (context.orphaned or context.is_closed or context.is_closing) return null;
        return context;
    }
    return null;
}

fn namedContextOrigin(context: *html_core.BrowsingContext) ?@import("dom").origin_record.Origin {
    if (context.getActiveDocument() == null) return null;
    const window: *runtime.Instance = @ptrCast(@alignCast(context.getActiveWindow() orelse return null));
    const internal = getInternal(window) orelse return null;
    const record = settingsOriginRecord(window);
    // Familiarity compares active DOCUMENT origins. An initial about:blank
    // child shares its creator's resolved record even when the Window's
    // creation-origin string is stale after a cross-origin navigation.
    return .{
        .serialized = if (record) |origin| origin.serialized orelse effectiveOrigin(window, internal) else effectiveOrigin(window, internal),
        .record = record,
    };
}

/// The entry global object, when it is a window: the global of the entry
/// realm (engine.entryRealm).
fn entryWindow() ?*runtime.Instance {
    return windowOfRealm(engine.entryRealm());
}

/// `realm`'s global object, when it is a Window.
fn windowOfRealm(realm: ?runtime.Context) ?*runtime.Instance {
    const record = (realm orelse return null).getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    if (global.stateAs(State) == null) return null;
    return global;
}

/// HTML "tokenize the features argument" (window.open()), and the three
/// features open() reads from the result.
/// Spec: https://html.spec.whatwg.org/multipage/nav-history-apis.html#concept-window-open-features-tokenize
const WindowFeatures = struct {
    noopener: bool = false,
    noreferrer: bool = false,
    popup: bool = false,
    /// CSSOM View's supported open() feature names - left, top, width and
    /// height - as "set up browsing context features" reads them.
    geometry: html_core.window.browsing_context.WindowGeometry = .{},

    const max_features = 32;

    fn parse(features: []const u8) WindowFeatures {
        var names: [max_features][]const u8 = undefined;
        var values: [max_features][]const u8 = undefined;
        var name_bufs: [max_features][32]u8 = undefined;
        var value_bufs: [max_features][32]u8 = undefined;
        var count: usize = 0;

        // Steps 2-3.
        var position: usize = 0;
        while (position < features.len) {
            // 3.3: skip leading separators.
            while (position < features.len and isSeparator(features[position])) position += 1;
            // 3.4: the name, ASCII lowercase; 3.5: normalized.
            const name_start = position;
            while (position < features.len and !isSeparator(features[position])) position += 1;
            const raw_name = features[name_start..position];
            // 3.6: up to the `=`, stopping at a `,` or a non-separator.
            while (position < features.len and features[position] != '=') {
                if (features[position] == ',' or !isSeparator(features[position])) break;
                position += 1;
            }
            // 3.7: the value.
            var raw_value: []const u8 = "";
            if (position < features.len and isSeparator(features[position])) {
                while (position < features.len and isSeparator(features[position])) {
                    if (features[position] == ',') break;
                    position += 1;
                }
                const value_start = position;
                while (position < features.len and !isSeparator(features[position])) position += 1;
                raw_value = features[value_start..position];
            }
            // 3.8: a named feature is recorded, the last value winning.
            if (raw_name.len == 0) continue;
            var name_tmp: [32]u8 = undefined;
            var value_tmp: [32]u8 = undefined;
            const name = normalizeName(lower(raw_name, &name_tmp));
            var slot: usize = count;
            for (names[0..count], 0..) |existing, i| {
                if (std.mem.eql(u8, existing, name)) slot = i;
            }
            if (slot == max_features) continue;
            names[slot] = store(name, &name_bufs[slot]);
            values[slot] = store(lower(raw_value, &value_tmp), &value_bufs[slot]);
            if (slot == count) count += 1;
        }

        const map = Map{ .names = names[0..count], .values = values[0..count] };
        return .{
            .noopener = if (map.get("noopener")) |v| parseBoolean(v) else false,
            .noreferrer = if (map.get("noreferrer")) |v| parseBoolean(v) else false,
            .popup = isPopupRequested(map),
            .geometry = geometryOf(map),
        };
    }

    const Map = struct {
        names: []const []const u8,
        values: []const []const u8,

        fn get(self: Map, name: []const u8) ?[]const u8 {
            for (self.names, self.values) |n, v| {
                if (std.mem.eql(u8, n, name)) return v;
            }
            return null;
        }

        /// "Check if a window feature is set".
        fn isSet(self: Map, name: []const u8, default: bool) bool {
            return if (self.get(name)) |v| parseBoolean(v) else default;
        }
    };

    /// A feature separator: Infra ASCII whitespace, `=` or `,`. VT is not
    /// ASCII whitespace (unlike std.ascii.isWhitespace).
    fn isSeparator(c: u8) bool {
        return @import("infra").code_point.isAsciiWhitespaceCodePoint(c) or c == '=' or c == ',';
    }

    /// ASCII lowercase into `buf`; a longer token than any feature name is
    /// kept as it is, and matches nothing.
    fn lower(token: []const u8, buf: *[32]u8) []const u8 {
        if (token.len > buf.len) return token;
        return std.ascii.lowerString(buf[0..token.len], token);
    }

    /// `token` kept in `buf` when it fits; a longer one is a slice of the
    /// features string itself, which outlives the parse.
    fn store(token: []const u8, buf: *[32]u8) []const u8 {
        if (token.len > buf.len) return token;
        @memcpy(buf[0..token.len], token);
        return buf[0..token.len];
    }

    /// "Normalizing the feature name": the legacy size and position names.
    fn normalizeName(name: []const u8) []const u8 {
        if (std.mem.eql(u8, name, "screenx")) return "left";
        if (std.mem.eql(u8, name, "screeny")) return "top";
        if (std.mem.eql(u8, name, "innerwidth")) return "width";
        if (std.mem.eql(u8, name, "innerheight")) return "height";
        return name;
    }

    /// "Parse a boolean feature": empty, "yes" or "true" is true; otherwise
    /// the value as an integer, nonzero being true.
    fn parseBoolean(value: []const u8) bool {
        if (value.len == 0 or std.mem.eql(u8, value, "yes") or std.mem.eql(u8, value, "true")) return true;
        return parseInteger(value) != 0;
    }

    /// The rules for parsing integers, 0 on an error.
    fn parseInteger(value: []const u8) i64 {
        var i: usize = 0;
        // Integer parsing step 4 skips Infra ASCII whitespace, not VT.
        while (i < value.len and @import("infra").code_point.isAsciiWhitespaceCodePoint(value[i])) i += 1;
        var sign: i64 = 1;
        if (i < value.len and (value[i] == '-' or value[i] == '+')) {
            if (value[i] == '-') sign = -1;
            i += 1;
        }
        var n: i64 = 0;
        var digits: usize = 0;
        while (i < value.len and std.ascii.isDigit(value[i])) : (i += 1) {
            n = n *| 10 +| @as(i64, value[i] - '0');
            digits += 1;
        }
        return if (digits == 0) 0 else sign * n;
    }

    /// The smallest viewport a window.open() size feature gives: the
    /// "optionally, clamp" of CSSOM View steps 7.3.1 and 8.3.1, as Blink
    /// and Gecko clamp a popup to 100 x 100 CSS pixels.
    const min_window_size: i32 = 100;

    /// CSSOM View "set up browsing context features" steps 5-8: each of
    /// left, top, width and height that is given, through the rules for
    /// parsing integers (an error is 0). A width or height of 0 sizes
    /// nothing. The optional clamps: a position stays on the screen area -
    /// not left of or above its origin - and a size is at least
    /// `min_window_size` (open-features-negative-*.html: a negative or tiny
    /// value gives the same window as width=1).
    fn geometryOf(map: Map) html_core.window.browsing_context.WindowGeometry {
        var geometry: html_core.window.browsing_context.WindowGeometry = .{};
        if (map.get("left")) |v| geometry.x = @max(0, clampI32(parseInteger(v)));
        if (map.get("top")) |v| geometry.y = @max(0, clampI32(parseInteger(v)));
        if (map.get("width")) |v| {
            const width = clampI32(parseInteger(v));
            if (width != 0) geometry.width = @max(min_window_size, width);
        }
        if (map.get("height")) |v| {
            const height = clampI32(parseInteger(v));
            if (height != 0) geometry.height = @max(min_window_size, height);
        }
        return geometry;
    }

    fn clampI32(value: i64) i32 {
        return @intCast(std.math.clamp(value, std.math.minInt(i32), std.math.maxInt(i32)));
    }

    /// "Check if a popup window is requested".
    fn isPopupRequested(map: Map) bool {
        if (map.names.len == 0) return false;
        if (map.get("popup")) |v| return parseBoolean(v);
        const location = map.isSet("location", false);
        const toolbar = map.isSet("toolbar", false);
        if (!location and !toolbar) return true;
        if (!map.isSet("menubar", false)) return true;
        if (!map.isSet("resizable", true)) return true;
        if (!map.isSet("scrollbars", false)) return true;
        if (!map.isSet("status", false)) return true;
        return false;
    }
};

/// Operation: moveTo
/// Per CSSOM View: Moves the window to the specified position.
pub fn call_moveTo(instance: *runtime.Instance, x: i32, y: i32) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Check if window is closed
    if (internal.closed) {
        return;
    }

    // Update screen position: the tab's window when it has a rect.
    var rect = currentWindowRect(internal);
    rect.x = x;
    rect.y = y;
    moveOrResize(instance, internal, rect);
}

/// Operation: prompt
/// Per spec §8.8.3: Shows a prompt dialog.
pub fn call_prompt(instance: *runtime.Instance, message: webidl.Opt(runtime.DOMString), default: webidl.Opt(runtime.DOMString)) anyerror!?runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Check if window is closed
    if (internal.closed) {
        return null; // Return null if window is closed
    }

    // HTML 8.9.1 prompt(message, default) steps 1-11 (html.simple_dialogs):
    // both default to the empty string (the IDL's defaults).
    const msg = if (message.wasPassed()) message.getValue().asSlice() else "";
    const default_value = if (default.wasPassed()) default.getValue().asSlice() else "";
    const result = @import("html").simple_dialogs.prompt(instance, msg, default_value) orelse return null;
    return runtime.DOMString.initOwned(result);
}

/// Operation: getComputedStyle (CSSOM 7.2)
/// https://drafts.csswg.org/cssom-1/#dom-window-getcomputedstyle
///
/// Steps 1-3 here; steps 4-5 - which declarations, and their resolved
/// values - are the returned object's, which reads them live on every
/// access (CSSStyleDeclaration's `computed` kind, through dom.style).
pub fn call_getComputedStyle(instance: *runtime.Instance, elt: *runtime.Instance, pseudoElt: webidl.Opt(?typedefs.CSSOMString)) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // 2. "Let obj be elt."
    var target: @import("dom").style.ComputedFor = .{ .element = elt };
    var name_buffer: [256]u8 = undefined;
    // 3. "If pseudoElt is provided, is not the empty string, and starts with
    // a colon": parse it as a <pseudo-element-selector>; failure, ::slotted()
    // or ::part() makes obj null; otherwise obj is that pseudo-element.
    if (pseudoElt.wasPassed()) if (pseudoElt.getValue()) |given| {
        const text = given.asSlice();
        if (text.len > 0 and text[0] == ':') {
            if (pseudoElementName(internal.allocator, text, &name_buffer)) |name| {
                target.pseudo = name;
            } else target.no_object = true;
        }
    };
    // 6. "Return a live CSSStyleProperties object" - computed and readonly,
    // its owner node obj.
    return interfaces.CSSStyleProperties.initWith(internal.allocator, instance.ctx, .{ .computed_for = target });
}

/// The pseudo-element `text` names when it parses as a
/// <pseudo-element-selector> - lowercase, no colons, into `buffer` - or
/// null (and for ::slotted() and ::part(), which getComputedStyle does not
/// take). CSS 2's single-colon forms count (CSSOM 7.2 step 3's note). A
/// named pseudo-element - ::highlight(), the named view transition ones -
/// is that pseudo-element for its name, kept in parentheses as written
/// (case-sensitive): the style engine's target
/// (dom.selector_matching.pseudoTargetMatches). A named view transition
/// pseudo-element whose argument is `*` names no pseudo-element: CSSOM's
/// step 3.3 takes "the given pseudo-element of elt", and `*` gives none, so
/// obj is null - Chrome 157, Firefox 160 and Safari 27.2 all return an empty
/// declaration block for "::view-transition-group(*)" and its three siblings
/// (css/cssom/getComputedStyle-pseudo-with-argument.html, wpt.fyi
/// 2358bd4835). Blink refuses it the same way
/// (third_party/blink/renderer/core/css/parser/css_selector_parser.cc,
/// CSSSelectorParser::ParsePseudoElement: a view transition pseudo whose
/// ident list is the universal selector atom is kPseudoIdInvalid).
fn pseudoElementName(allocator: std.mem.Allocator, text: []const u8, buffer: []u8) ?[]const u8 {
    const selector = @import("selector");
    var list = selector.parse(allocator, text) catch return null;
    defer list.deinit();
    if (list.selectors.len != 1) return null;
    const complex = &list.selectors[0];
    if (complex.combinators.len != 0) return null;
    var pseudo: ?*const selector.PseudoElementSelector = null;
    for (complex.compound.simple_selectors) |*simple| switch (simple.*) {
        .PseudoElement => |*p| pseudo = p,
        // Only the implicit universal selector may stand beside it.
        .Universal => {},
        else => return null,
    };
    const found = (pseudo orelse return null).name;
    if (std.ascii.eqlIgnoreCase(found, "slotted") or std.ascii.eqlIgnoreCase(found, "part")) return null;
    if (found.len > buffer.len) return null;
    const lower = std.ascii.lowerString(buffer[0..found.len], found);
    const view_transition = pseudo.?.isNamedViewTransition();
    const named = view_transition or std.mem.eql(u8, found, "highlight");
    if (!named) return lower;
    // `*` (a null name_argument) gives no pseudo-element.
    if (view_transition and pseudo.?.name_argument == null) return null;
    const argument = pseudo.?.name_argument orelse "";
    const total = found.len + argument.len + 2;
    if (total > buffer.len) return null;
    buffer[found.len] = '(';
    @memcpy(buffer[found.len + 1 ..][0..argument.len], argument);
    buffer[total - 1] = ')';
    return buffer[0..total];
}

/// Fetch §5.6, fetchLater() method steps.
pub fn call_fetchLater(instance: *runtime.Instance, input: typedefs.RequestInfo, init_data: webidl.Opt(dictionaries.DeferredRequestInit)) anyerror!*runtime.Instance {
    const dom = @import("dom");
    const fetch = @import("fetch");
    const deferred = dom.deferred_fetches;
    const allocator = instance.ctx.allocator;
    // 1. The initial Request constructor, including all RequestInit checks.
    const request_object = try interfaces.Request.call_constructor(instance.ctx, input, if (init_data.wasPassed())
        webidl.Opt(dictionaries.RequestInit).passed(init_data.getValue().base)
    else
        webidl.Opt(dictionaries.RequestInit).notPassed());
    const request_generation = runtime.SlabAllocator.generationOf(request_object);
    defer request_object.releaseIfUnwrapped(request_generation);
    // 2. Throw the signal's actual reason, including a non-DOMException value.
    const signal = try interfaces.Request.get_signal(request_object);
    try interfaces.AbortSignal.call_throwIfAborted(signal);
    // 3. Borrow the request while request_object is alive.
    const request: *fetch.internal.InternalRequest = @ptrCast(@alignCast(dom.fetch_objects.requestOf(request_object) orelse return error.InvalidStateError));
    // 4-6. Conversion already rejected nonfinite DOMHighResTimeStamp values.
    const activate_after = if (init_data.wasPassed()) init_data.getValue().activateAfter else null;
    if (activate_after) |delay| if (delay < 0) return error.RangeError;
    // 7. Only a fully active associated document may queue a deferred fetch.
    const document = try interfaces.Window.get_document(instance);
    if (!dom.document_activity.fullyActive(document, runtime.SlabAllocator.generationOf(document))) return error.TypeError;
    // 8-9. A potentially trustworthy HTTP(S) URL, including loopback HTTP.
    const url = request.getUrl();
    if (!std.mem.startsWith(u8, url, "http:") and !std.mem.startsWith(u8, url, "https:")) return error.TypeError;
    if (!try fetch.mixed_content.isAPrioriAuthenticated(allocator, url)) return error.TypeError;
    // 10. A non-null body whose length is null cannot be deferred.
    if (request.body) |body| switch (body) {
        .body => |value| if (value.length == null) return error.TypeError,
        .bytes => {},
    };
    // 11. The owner traverses the control document's quota group. Policy
    // answers come from its actual document policy, never an all-allowed default.
    // Stated deviation (golden rule 2, no newer spec; integrator ruling
    // 2026-10-29): HTML "allowed to use" calls Permissions Policy §9.10 with
    // report = true, but Chrome - the only browser shipping fetchLater;
    // Firefox and Safari ship neither it nor policy reporting - queues no
    // violation report here. Chromium 33aa7cdb fetch_later_util.cc:35-43 and
    // :108-115 call ec->IsFeatureEnabled(feature), whose ReportOptions
    // defaults to kDoNotReport (execution_context.h:357-361), and
    // fetch_manager.cc reports nothing. So neither check reports.
    const control = deferred.controlDocumentOf(document);
    const origin = try fetch.internal.origins.serializedOriginOf(allocator, url);
    defer allocator.free(origin);
    const quota = deferred.availableQuota(document, origin, .{
        .deferred_fetch = try dom.policy_containers.allowedToUseWith(control, .deferred_fetch, .{ .report = false }),
        .deferred_fetch_minimal = try dom.policy_containers.allowedToUseWith(control, .deferred_fetch_minimal, .{ .report = false }),
    });
    // 12. Request's serialization before population: about:client is 12
    // bytes. Chromium FetchLaterUtil::CalculateRequestSize at 33aa7cdb;
    // liaison Q15, 2026-10-27. Queueing populates the request later.
    const referrer = try interfaces.Request.get_referrer(request_object);
    defer if (referrer.len != 0) allocator.free(referrer);
    const requested = try fetch.deferred_fetch.totalRequestLength(request, referrer);
    // 13. Preserve the requested and quota fields on the thrown exception.
    if (quota < requested) {
        const exception = try interfaces.QuotaExceededError.call_constructor(instance.ctx, .notPassed(), .passed(.{
            .quota = @floatFromInt(quota),
            .requested = @floatFromInt(requested),
        }));
        const generation = runtime.SlabAllocator.generationOf(exception);
        defer exception.releaseIfUnwrapped(generation);
        try engine.throwValue(instance.ctx, .{ .instance = exception });
        return error.ExceptionPending;
    }
    // 14-16. queue TAKES this clone on every path. It populates it, owns
    // the deferred record and timer, and pins the signal while pending.
    const cloned = try request.clone();
    const activated = try deferred.queue(instance, cloned, .{
        .total_request_length = requested,
        .activate_after_ms = activate_after,
        .signal = signal,
    });
    // 17. The result takes its cell hold only on successful construction.
    errdefer activated.release();
    return interfaces.FetchLaterResult.initWith(allocator, instance.ctx, .{ .deferred_activation = activated });
}

/// Operation: cancelIdleCallback
/// Spec: https://w3c.github.io/requestidlecallback/#the-cancelidlecallback-method
pub fn call_cancelIdleCallback(instance: *runtime.Instance, handle: u32) anyerror!void {
    // 1. "Let window be this Window object."
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // 2-3. "Find the entry in either the window's list of idle request
    // callbacks or list of runnable idle callbacks that is associated with
    // the value handle." "If there is such an entry, remove it from both".
    const entry = internal.idle.remove(handle) orelse return;
    entry.end();
}

/// Operation: captureEvents
/// Per spec: Legacy no-op method for backwards compatibility.
pub fn call_captureEvents(instance: *runtime.Instance) anyerror!void {
    _ = instance;
    // No-op per spec
}

/// Operation: queryLocalFonts
pub fn call_queryLocalFonts(instance: *runtime.Instance, options: webidl.Opt(dictionaries.QueryOptions)) anyerror!runtime.JSValue {
    _ = instance;
    _ = options;
    return error.NotImplemented;
}

/// Operation: navigate
pub fn call_navigate(instance: *runtime.Instance, dir: enums.SpatialNavigationDirection) anyerror!void {
    _ = instance;
    _ = dir;
    return error.NotImplemented;
}

/// Operation: getScreenDetails
pub fn call_getScreenDetails(instance: *runtime.Instance) anyerror!runtime.JSValue {
    _ = instance;
    return error.NotImplemented;
}

// ============================================================================
// Named Property Access Support (for WindowProperties object)
// ============================================================================

// A document's ID and named-property maps (domindex1): its elements' IDs,
// name attributes and types, kept by insertion, removal and attribute change.
const tree_ordered_map = @import("dom").tree_ordered_map;

/// HTML 7.2.2.3 "the document-tree child navigable target name property
/// set", asked for one name (domindex1): the window of the FIRST child
/// navigable whose target name is `name` (step 3, firstNamedChildren) when
/// that navigable's active document is same origin with `window`'s (step
/// 5.2), else null - "so that a cross-origin frame's name is not exposed":
/// a later same-origin child of the same name does not bring the name back
/// (html/browsers/the-window-object/named-access-on-the-window-object/
/// cross-origin-named-access.sub.html). A child with no active window
/// exposes nothing.
fn childNavigableNamed(window: *runtime.Instance, internal: *InternalState, name: []const u8) ?*runtime.Instance {
    if (name.len == 0) return null;
    // A document-tree child navigable is one of the navigable's children, and
    // only one whose target name is `name` can answer: when none of them has
    // it - every global name a window does not have, as each lookup that
    // walks past Window.prototype asks - there is nothing to find, without
    // walking the document for its containers to build the list (lane blk3's
    // focused cost window, 2026-11-18).
    const navigable = navigableOf(window, internal) orelse return null;
    for (navigable.children.items) |child| {
        if (std.mem.eql(u8, child.target_name, name)) break;
    } else return null;
    var children = documentTreeChildNavigables(window, internal, internal.allocator);
    defer children.deinit(internal.allocator);
    const found = childNavigableNamedIn(window, internal, children.items, name);
    // A named frame reaches the child's Window: a host announces its context.
    if (found) |child| if (@import("dom").browser_state.browsingContextOf(child)) |bc| bc.touchedByScript();
    return found;
}

/// The first same-named child decides visibility, even when its origin
/// prevents exposure. Reuse one document-tree list during enumeration.
///
/// HTML's "document-tree child navigable target name property set" step 5
/// keeps only the children whose active document is same origin with the
/// window. Golden rule 2, the browsers: Chrome 157 (Blink
/// WindowProperties::AnonymousNamedGetter: the window can access the child,
/// OR the name is the child's owner's BrowsingContextContainerName - its
/// container element's name attribute) and Firefox 160
/// (WindowNamedPropertiesHandler's ShouldExposeChildWindow: the embedder
/// element's name attribute is the name asked for) also expose a
/// cross-origin child whose CONTAINER is named so; Safari 27.2 exposes even
/// more (FrameTree::scopedChildBySpecifiedName). HTML said the same until the
/// 2022 navigables rewrite ("... whose browsing context name does not match
/// the name of its container's name content attribute value", review draft
/// 2022-01); whatwg/html#12663 (open, 2026-07) asks to put it back, and
/// chromium 465806322 (pending) works toward step 5 as written.
/// html/browsers/windows/nested-browsing-contexts/frameElement.sub.html
/// (C/F/S 4/4) reads frames["iframe_2"] of a cross-origin child named by its
/// iframe; cross-origin-named-access.sub.html's first subtest, which tests
/// step 5 as written, fails in all three.
fn childNavigableNamedIn(window: *runtime.Instance, internal: *InternalState, children: []const @import("dom").navigables.ChildNavigable, name: []const u8) ?*runtime.Instance {
    if (name.len == 0) return null;
    for (children) |entry| {
        const child = entry.browsing_context;
        if (!std.mem.eql(u8, child.target_name, name)) continue;
        const raw = child.getActiveWindow() orelse return null;
        const child_window: *runtime.Instance = @ptrCast(@alignCast(raw));
        const child_internal = getInternal(child_window) orelse return null;
        // The records decide only between opaque origins: for a tuple origin
        // a record shared from an initial about:blank is not yet exact for
        // the document that replaced it (effectiveOrigin), and two windows
        // sharing one would read as one origin across a cross-origin
        // navigation.
        const parent_origin = effectiveOrigin(window, internal);
        const child_origin = effectiveOrigin(child_window, child_internal);
        const both_opaque = std.mem.eql(u8, parent_origin, "null") and std.mem.eql(u8, child_origin, "null");
        const same_origin = @import("dom").origin_record.sameOrigin(
            .{ .serialized = parent_origin, .record = if (both_opaque) settingsOriginRecord(window) else null },
            .{ .serialized = child_origin, .record = if (both_opaque) settingsOriginRecord(child_window) else null },
        );
        if (same_origin) return child_window;
        return if (containerNamed(entry.container, name)) child_window else null;
    }
    return null;
}

/// Whether the navigable container `container`'s name content attribute is
/// `name` (case-sensitive, as both browsers compare it).
fn containerNamed(container: *runtime.Instance, name: []const u8) bool {
    var value = (interfaces.Element.call_getAttribute(container, runtime.DOMString.initInterned("name")) catch return false) orelse return false;
    defer value.deinit(container.ctx.allocator);
    return std.mem.eql(u8, value.asSlice(), name);
}

/// HTML 7.2.2.3 "Named access on the Window object": Window's named getter,
/// `getter object (DOMString name)` - "to determine the value of a named
/// property name in a Window window". Bound through Meta.special_operations;
/// for a [Global] interface only its named properties object asks it
/// (WebIDL 3.7.4: the engine's WindowProperties object, through the
/// generated interface), and the binding installs no named handler on the
/// Window itself. WebIDL asks the getter only for a supported property name
/// (`isSupportedPropertyName`); for any other name it answers undefined -
/// no named property is undefined - so the named properties object asks once
/// rather than twice.
pub fn call_getter(instance: *runtime.Instance, name: runtime.DOMString) anyerror!runtime.JSValue {
    return (try namedPropertyValue(instance, name.asSlice())) orelse runtime.JSValue.jsUndefined;
}

/// Whether `name` is one of this Window's supported property names (WebIDL
/// 3.9.7 step 1 asked for one name, HTML 7.2.2.3): a document-tree child
/// navigable's target name, or a named object's name or ID. Answered without
/// building the list (`getSupportedPropertyNames`).
pub fn isSupportedPropertyName(instance: *runtime.Instance, name: runtime.DOMString) anyerror!bool {
    return hasNamedProperty(instance, name.asSlice());
}

/// The value of the named property `name` (`call_getter`), or null when
/// `name` is no supported property name.
/// Named properties on Window include:
/// - Named elements (elements with id or name attributes)
/// - Child browsing context names (iframe names)
///
/// Per HTML spec §7.4 "Named access on the Window object"
fn namedPropertyValue(instance: *runtime.Instance, name: []const u8) anyerror!?runtime.JSValue {
    const internal = getInternal(instance) orelse return null;

    // Steps 1-2: a document-tree child navigable named so - its WindowProxy.
    if (childNavigableNamed(instance, internal, name)) |child_window| return runtime.JSValue.fromInstance(child_window);

    // Check document for named elements (elements with matching id or name attributes)
    // The document might be stored in internal.document, OR we might need to get it from the
    // browsing context's active document
    const document: ?*runtime.Instance = internal.document orelse blk: {
        const active_doc_ptr = internal.browsing_context.getActiveDocument() orelse break :blk null;
        break :blk @ptrCast(@alignCast(active_doc_ptr));
    };

    // domindex1: HTML 7.2.2.3 steps 3-4 for the rest of the named objects -
    // embed, form, img and object elements by name, every element by ID -
    // from the document's maps (dom.tree_ordered_map), not a walk: one
    // element is that element; several are "an HTMLCollection rooted at
    // window's associated Document, whose filter matches only named objects
    // of window with the name name", the same one while its wrapper lives
    // (Blink Document::WindowNamedItems' cached collection).
    if (document) |doc| {
        const objects = tree_ordered_map.named(doc, .window, name);
        if (objects.count == 0) return null;
        if (objects.count == 1) return runtime.JSValue.fromInstance(objects.first.?);
        return .{ .instance = try tree_ordered_map.namedCollection(doc, .window, name) };
    }

    return null;
}

/// Check if a named property exists (`isSupportedPropertyName`).
fn hasNamedProperty(instance: *runtime.Instance, name: []const u8) bool {
    const internal = getInternal(instance) orelse return false;

    // The child navigables' target names this window exposes.
    if (childNavigableNamed(instance, internal, name) != null) return true;

    // Check document for named elements
    // Use internal.document if available, otherwise get from browsing context
    const document: ?*runtime.Instance = internal.document orelse blk: {
        const active_doc_ptr = internal.browsing_context.getActiveDocument() orelse break :blk null;
        break :blk @ptrCast(@alignCast(active_doc_ptr));
    };
    // domindex1: one lookup in the document's maps, not a walk.
    if (document) |doc| {
        if (tree_ordered_map.isNamed(doc, .window, name)) return true;
    }

    return false;
}

/// Get all supported property names.
/// This is called by window_properties.zig for the WindowProperties enumerator.
/// Returns the list of all named properties that can be accessed on the window.
pub fn getSupportedPropertyNames(instance: *runtime.Instance, allocator: std.mem.Allocator) anyerror![]runtime.DOMString {
    const internal = getInternal(instance) orelse return &[_]runtime.DOMString{};

    var names: std.ArrayList(runtime.DOMString) = .empty;
    errdefer {
        for (names.items) |*n| n.deinit(allocator);
        names.deinit(allocator);
    }

    // The document-tree child navigable target name property set: each name
    // once, and only while its first navigable is same origin (domindex1).
    var children = documentTreeChildNavigables(instance, internal, allocator);
    defer children.deinit(allocator);
    for (children.items) |entry| {
        const child = entry.browsing_context;
        if (childNavigableNamedIn(instance, internal, children.items, child.target_name) == null) continue;
        const listed = for (names.items) |existing| {
            if (std.mem.eql(u8, existing.asSlice(), child.target_name)) break true;
        } else false;
        if (listed) continue;
        const name = try runtime.DOMString.initDupe(allocator, child.target_name);
        names.append(allocator, name) catch |err| {
            var dropped = name;
            dropped.deinit(allocator);
            return err;
        };
    }

    // Add named elements from document
    // Use internal.document if available, otherwise get from browsing context
    const document: ?*runtime.Instance = internal.document orelse blk: {
        const active_doc_ptr = internal.browsing_context.getActiveDocument() orelse break :blk null;
        break :blk @ptrCast(@alignCast(active_doc_ptr));
    };
    // domindex1: the element-contributed names in tree order, ID before
    // name, from the walk the document's maps' rule makes (HTML 7.2.2.3's
    // list "ignoring later duplicates").
    if (document) |doc| {
        const from_elements = try tree_ordered_map.supportedNames(doc, .window, allocator);
        defer allocator.free(from_elements);
        // Each name is moved into `names` or freed here, the rest on a failure.
        var taken: usize = 0;
        errdefer for (from_elements[taken..]) |*name| name.deinit(allocator);
        try names.ensureUnusedCapacity(allocator, from_elements.len);
        for (from_elements) |*name| {
            taken += 1;
            const duplicate = for (names.items) |existing| {
                if (std.mem.eql(u8, existing.asSlice(), name.asSlice())) break true;
            } else false;
            if (duplicate) name.deinit(allocator) else names.appendAssumeCapacity(name.*);
        }
    }

    return names.toOwnedSlice(allocator);
}

/// Getter for crashReport
pub fn get_crashReport(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: requestResize
pub fn call_requestResize(instance: *runtime.Instance) anyerror!void {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: setResizable
pub fn call_setResizable(instance: *runtime.Instance, resizable: bool) anyerror!runtime.JSValue {
    _ = instance;
    _ = resizable;
    return error.NotImplemented;
}

/// Operation: maximize
pub fn call_maximize(instance: *runtime.Instance) anyerror!runtime.JSValue {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: restore
pub fn call_restore(instance: *runtime.Instance) anyerror!runtime.JSValue {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: minimize
pub fn call_minimize(instance: *runtime.Instance) anyerror!runtime.JSValue {
    _ = instance;
    return error.NotImplemented;
}
