//! Host-side state owned by one agent, freed after the agent is destroyed.
const std = @import("std");
const invariant = @import("invariant");
const dom = @import("dom");

pub const AgentHost = struct {
    indexeddb_cleanup: dom.indexeddb.CleanupList,
    event_sources: @import("eventsource").Registry(*anyopaque, *anyopaque),
    media_elements: @import("media/root.zig").Registry(*anyopaque, *anyopaque),
    custom_elements: dom.custom_elements.AgentState,
    embedded_contents: @import("eventsource").Registry(*anyopaque, *anyopaque),
    /// The agent's queue of native objects whose last owner went away - the
    /// nodes whose wrappers the collector took (engine.AgentOptions.
    /// deferred_teardown) - freed a slice at a time by the agent's event
    /// loop, and fully at the ends of their realms and of the agent.
    deferred_teardown: dom.tree_teardown.DeferredTeardown,
    /// The zombie audit's books (refcount step 6, dom.refcount_audit): what
    /// the agent's trees the counts called garbage were read after their
    /// teardown slice. Empty unless CRANE_REFCOUNT_AUDIT is on; its end
    /// prints the totals.
    refcount_audit: dom.refcount_audit.Audit,
    /// The rejected-promise bookkeeping of every global of the agent's
    /// realms (html.rejected_promises; each entry its `*Tracked`, OWNED by
    /// it): the agent's handles, read and released only on the agent's
    /// thread, and released before the agent ends
    /// (`rejected_promises.releaseAgent`) - so empty here at `deinit`.
    rejections: std.ArrayListUnmanaged(*anyopaque) = .empty,
    /// The agent cluster a dedicated worker's agent is in - its owner's
    /// (HTML "obtain a worker/worklet agent" step 3) - as the worker host
    /// records it when it obtains the agent (html.agent_clusters.ofRealm on
    /// the owner's thread); 0 when none is known. Read by
    /// html.agent_clusters.agentClusterOf.
    agent_cluster: u64 = 0,
    /// Whether that agent cluster - a dedicated worker's (its owner's), or a
    /// shared or service worker's own - has a cross-origin isolation mode
    /// other than "none", as the worker host records it when it obtains the
    /// agent (html.agent_clusters.crossOriginIsolationMode on the owner's
    /// thread). Read for the realm of a dedicated worker this worker owns.
    agent_cluster_cross_origin_isolated: bool = false,
    /// The agent's fetches on its event loop - its network scheduler and
    /// every fetch in flight (fetch.algorithms.AgentFetches): pumped by the
    /// agent's loop, on its thread only; reached from a realm through its
    /// agent (dom.agent_fetches). Its realms' ends swept what they left.
    fetches: @import("fetch").algorithms.AgentFetches,
    /// The script-queue drains nested on the agent's stack
    /// (html.script_execution: the "as soon as possible" queues and the
    /// scripts that run when parsing finishes). Read and written only on the
    /// agent's thread, inside a drain.
    script_drain: ScriptDrain = .{},
    /// The [[HostDefined]] records of the classic scripts the agent's
    /// documents ran (html.script_execution): the set an import()'s
    /// referrer is looked up in before it is read. Linked and unlinked only
    /// on the agent's thread.
    classic_scripts: ClassicScripts = .{},
    /// The agent's module scripts (html.module_script `ModuleScript`, each
    /// owned by its document's or worker's module map): the set a module
    /// record's [[HostDefined]] - import.meta, an import()'s referrer - is
    /// looked up in before it is read. Linked and unlinked only on the
    /// agent's thread. It was one process-wide list under a mutex.
    module_scripts: ScriptRecords = .{},
    /// The agent's forms whose past names map has entries
    /// (dom.form_past_names): told of every change that can give one of
    /// their elements another form owner. Read and written only on the
    /// agent's thread.
    form_past_names: dom.form_past_names.Registry,
    /// DOM 4.3: the agent's mutation observer microtask queued flag, its
    /// pending mutation observers and its signal slots
    /// (dom.mutation_observer_algorithms, found from a realm with `agentOf`).
    /// Read and written on the agent's thread only; a page's end takes its
    /// own tab's out (`resetPage`). It was one per thread.
    mutation_observers: dom.mutation_observer_algorithms.MutationObserverAgent,
    /// HTML timer initialization steps, step 3: the nesting level of the task
    /// the agent's event loop is running, when it is a timer's (its "timer
    /// nesting level"; steps 8.3-8.5 run the timer's task at it), and 0
    /// otherwise. The window's timers (browser Context.zig) and a worker's
    /// (html.worker_host) set it around a timer's callback. It was one per
    /// thread. Read and written on the agent's thread only.
    timer_nesting_level: u32 = 0,
    /// HTML: the agent's event loop's "termination nesting level", raised
    /// while beforeunload, pagehide, visibilitychange or unload handlers run
    /// ("unload" steps 7 and 14, the steps to fire beforeunload 3 and 5),
    /// read by the window open steps (html.navigation.termination_nesting).
    /// It was one per thread. Read and written on the agent's thread only.
    termination_nesting_level: u32 = 0,
    /// Long Animation Frames: the agent's roots whose current frame timing
    /// info has a pending script - what "record timing info for microtask
    /// checkpoint" (HTML "perform a microtask checkpoint" step 8) finishes
    /// (dom.script_timing). Links only: nothing to free. Read and written on
    /// the agent's thread only.
    script_timing: dom.script_timing.AgentScripts = .{},
    /// [window_agent_microtask_queues] The state HTML gives each similar-
    /// origin window agent that the engine agent's realms are in (lane mtq1,
    /// GH #162): by the window agent's key (runtime.ContextData.agent_cluster;
    /// the engine makes each one's realms with that agent's own microtask
    /// queue). The fields above with the same names - `mutation_observers`,
    /// `custom_elements` - are the state of realms with key 0: a worker
    /// agent's, a Window realm made with no window agent. Read and written on
    /// the agent's thread only.
    window_agents: std.AutoHashMapUnmanaged(u64, *WindowAgent) = .empty,
    /// Its window agents come and go with the sites a long crawl visits.
    window_agents_guard: @import("infra").tombstones.TombstoneGuard = .{},
    /// HTML 8.1.4.5 "Killing scripts": the agent's script reached its memory
    /// limit and the engine killed the agent (engine.HostHooks.
    /// scriptExceededMemoryLimit, whose implementations - the Browser's and
    /// the worker host's - call `noteMemoryLimitExceeded`; GH #418). Set once, on the agent's thread, from inside the engine's
    /// collection; read by the agent's loops - the Browser's (it crashes:
    /// every document of the agent goes) and a worker's (it is killed) -
    /// after each task and checkpoint and before every wait. An atomic, so
    /// the Browser's host may read it from its own thread.
    memory_limit_exceeded: std.atomic.Value(bool) = .init(false),
    /// The agent is killed for good, whoever killed it: its script reached
    /// its memory limit (`memory_limit_exceeded`, set with it), or its host
    /// ended it (engine.killAgent, a Browser's host at shutdown, as a browser
    /// terminates a renderer - BrowserHost.endPages; GH #161). What the
    /// agent's loop and pauses read to run and wait for nothing more; only
    /// the memory limit is a crash (Browser.crashed). Set on the agent's
    /// thread by the memory hook, or by the host on any thread before it
    /// asks the engine's kill.
    killed: std.atomic.Value(bool) = .init(false),
    allocator: std.mem.Allocator,

    /// What engine.HostHooks.scriptExceededMemoryLimit records for every
    /// agent a Browser or worker host makes (their hooks' `host` is the
    /// AgentHost: dom.agent_hosts.agentOptions): the flag, and nothing else -
    /// the hook is called from inside the engine's collection, where no
    /// script, realm, protocol operation or wait is allowed. The agent's own
    /// loop acts on it when the killed script has unwound back to it, on
    /// this same thread.
    pub fn noteMemoryLimitExceeded(self: *AgentHost) void {
        self.memory_limit_exceeded.store(true, .release);
        self.killed.store(true, .release);
    }

    /// Whether the agent's script reached its memory limit and the agent is
    /// killed (`memory_limit_exceeded`).
    pub fn memoryLimitExceeded(self: *const AgentHost) bool {
        return self.memory_limit_exceeded.load(.acquire);
    }

    pub fn init(allocator: std.mem.Allocator) AgentHost {
        return .{
            .allocator = allocator,
            .fetches = @import("fetch").algorithms.AgentFetches.init(allocator),
            .indexeddb_cleanup = dom.indexeddb.CleanupList.init(allocator),
            .event_sources = @import("eventsource").Registry(*anyopaque, *anyopaque).init(allocator),
            .media_elements = @import("media/root.zig").Registry(*anyopaque, *anyopaque).init(allocator),
            .custom_elements = dom.custom_elements.AgentState.init(allocator),
            .embedded_contents = @import("eventsource").Registry(*anyopaque, *anyopaque).init(allocator),
            .deferred_teardown = dom.tree_teardown.DeferredTeardown.init(allocator),
            .refcount_audit = dom.refcount_audit.Audit.init(allocator),
            .form_past_names = dom.form_past_names.Registry.init(allocator),
            .mutation_observers = dom.mutation_observer_algorithms.MutationObserverAgent.init(allocator),
        };
    }
    /// After the agent's end, which emptied and closed the queue.
    pub fn deinit(self: *AgentHost) void {
        // Released while the agent lived: its promises were its handles.
        invariant.assert(self.rejections.items.len == 0, @src());
        self.classic_scripts.deinit();
        self.module_scripts.deinit();
        self.form_past_names.deinit();
        // After the agent and its DOM: what is still listed is not touched.
        self.mutation_observers.deinitAfterAgent();
        // Each window agent's the same way.
        var window_agents = self.window_agents.valueIterator();
        while (window_agents.next()) |window_agent| window_agent.*.destroyAfterAgent(self.allocator);
        self.window_agents.deinit(self.allocator);
        self.deferred_teardown.deinit();
        self.refcount_audit.deinit();
        self.indexeddb_cleanup.deinit();
        self.event_sources.deinit();
        self.media_elements.deinit();
        self.custom_elements.deinit();
        self.embedded_contents.deinit();
        // After the agent's end: the scheduler's multi handle closes, which
        // touches no engine.
        self.fetches.deinit();
    }

    /// The state of the window agent whose key is `key`, made on first use:
    /// null for key 0 - the realms with no window agent, whose state is this
    /// host's own fields - and when no memory is left (the caller then uses
    /// this host's own, as every realm did before).
    pub fn windowAgent(self: *AgentHost, key: u64) ?*WindowAgent {
        if (key == 0) return null;
        if (self.window_agents.get(key)) |existing| return existing;
        self.window_agents_guard.beforeInsert(&self.window_agents);
        const entry = self.window_agents.getOrPut(self.allocator, key) catch return null;
        const made = self.allocator.create(WindowAgent) catch {
            self.window_agents.removeByPtr(entry.key_ptr);
            self.window_agents_guard.noteRemoval(&self.window_agents);
            return null;
        };
        made.* = WindowAgent.init(self.allocator, key);
        entry.value_ptr.* = made;
        return made;
    }

    /// The state of the window agent whose key is `key` if it has one now,
    /// made by nothing: what a teardown that only takes something out asks.
    pub fn existingWindowAgent(self: *const AgentHost, key: u64) ?*WindowAgent {
        if (key == 0) return null;
        return self.window_agents.get(key);
    }

    /// The state of the window agent a realm is in: `held`, the one its
    /// Window holds (runtime.ContextData.window_agent_state, one load), else
    /// by the realm's key (`key`, its own or its principal realm's), made on
    /// first use; null for key 0 or out of memory.
    pub fn windowAgentOfRealm(self: *AgentHost, held: ?*anyopaque, key: u64) ?*WindowAgent {
        if (held) |state| return @ptrCast(@alignCast(state));
        return self.windowAgent(key);
    }

    /// The mutation observer state of the window agent whose key is `key`
    /// (DOM 4.3: each similar-origin window agent's), made on first use.
    pub fn mutationObserversOf(self: *AgentHost, key: u64) *dom.mutation_observer_algorithms.MutationObserverAgent {
        const window_agent = self.windowAgent(key) orelse return &self.mutation_observers;
        return &window_agent.mutation_observers;
    }

    /// `mutationObserversOf`, made by nothing; null when the window agent has
    /// no state now.
    pub fn existingMutationObserversOf(self: *AgentHost, key: u64) ?*dom.mutation_observer_algorithms.MutationObserverAgent {
        if (key == 0) return &self.mutation_observers;
        const window_agent = self.existingWindowAgent(key) orelse return null;
        return &window_agent.mutation_observers;
    }

    /// The custom element reactions state of the window agent whose key is
    /// `key` (HTML: each similar-origin window agent's custom element
    /// reactions stack and backup element queue), made on first use.
    pub fn customElementsOf(self: *AgentHost, key: u64) *dom.custom_elements.AgentState {
        const window_agent = self.windowAgent(key) orelse return &self.custom_elements;
        return &window_agent.custom_elements;
    }

    /// `customElementsOf`, made by nothing; null when the window agent has
    /// no state now.
    pub fn existingCustomElementsOf(self: *AgentHost, key: u64) ?*dom.custom_elements.AgentState {
        if (key == 0) return &self.custom_elements;
        const window_agent = self.existingWindowAgent(key) orelse return null;
        return &window_agent.custom_elements;
    }

    /// Every mutation observer state of the agent: its own and each window
    /// agent's - for a page's end, which takes its own tab's entries out of
    /// each (dom.mutation_observer_algorithms.resetPage).
    pub fn forEachMutationObservers(self: *AgentHost, context: anytype, comptime visit: fn (@TypeOf(context), *dom.mutation_observer_algorithms.MutationObserverAgent) void) void {
        visit(context, &self.mutation_observers);
        var window_agents = self.window_agents.valueIterator();
        while (window_agents.next()) |window_agent| visit(context, &window_agent.*.mutation_observers);
    }

    /// A Window of the window agent whose key is `key` was made: it holds
    /// the agent's state until its end (`releaseWindow`). The state, or null
    /// when there is none to hold (key 0, out of memory).
    pub fn retainWindow(self: *AgentHost, key: u64) ?*WindowAgent {
        const window_agent = self.windowAgent(key) orelse return null;
        window_agent.windows += 1;
        return window_agent;
    }

    /// A Window of the window agent whose key is `key` ended. A window
    /// agent no Window holds goes once its state is idle - nothing queued,
    /// pending or counted in it, and no microtask borrowing it - now or at a
    /// later Window's end (`releaseIdleWindowAgents`); the engine agent's
    /// end takes what is left.
    pub fn releaseWindow(self: *AgentHost, key: u64) void {
        if (self.existingWindowAgent(key)) |window_agent| window_agent.windows -|= 1;
        self.releaseIdleWindowAgents();
    }

    fn releaseIdleWindowAgents(self: *AgentHost) void {
        var it = self.window_agents.iterator();
        while (it.next()) |entry| {
            const window_agent = entry.value_ptr.*;
            if (window_agent.windows != 0 or !window_agent.isIdle()) continue;
            self.window_agents.removeByPtr(entry.key_ptr);
            self.window_agents_guard.noteRemoval(&self.window_agents);
            window_agent.destroy(self.allocator);
            // The iterator is not valid after a removal: start again.
            it = self.window_agents.iterator();
        }
    }

    /// Browser.deinit, before the engine agent is destroyed: every custom
    /// element state's queued handles go, its own and each window agent's
    /// (dom.custom_elements.AgentState.releasePending).
    pub fn releasePendingCustomElements(self: *AgentHost) void {
        self.custom_elements.releasePending();
        var window_agents = self.window_agents.valueIterator();
        while (window_agents.next()) |window_agent| window_agent.*.custom_elements.releasePending();
    }
};

/// [window_agent_microtask_queues] The state HTML gives a similar-origin
/// window agent, as the host keeps it for one of the engine agent's window
/// agents (AgentHost.window_agents; lane mtq1, GH #162): DOM 4.3's mutation
/// observer microtask queued flag, pending mutation observers and signal
/// slots (Blink: MutationObserverAgentData, a Supplement<Agent>), and HTML's
/// custom element reactions stack and backup element queue with its
/// processing flag (Blink: CustomElementReactionStack, a Supplement<Agent>).
/// With the queues split, one window agent's notify microtask queued and then
/// discarded with its aborted checkpoint must not keep another window agent's
/// observers from being notified (tests/html/mtq1_window_agent_state_test.zig).
///
/// Held by every Window of the window agent (`windows`, Window.zig's init and
/// end), and freed once none does and it is idle (`isIdle`): a notify or
/// backup microtask borrows it, and a definition keeps a pointer to its
/// counts, until then.
pub const WindowAgent = struct {
    key: u64,
    /// The Windows of the window agent alive.
    windows: u32 = 0,
    mutation_observers: dom.mutation_observer_algorithms.MutationObserverAgent,
    custom_elements: dom.custom_elements.AgentState,

    fn init(allocator: std.mem.Allocator, key: u64) WindowAgent {
        return .{
            .key = key,
            .mutation_observers = dom.mutation_observer_algorithms.MutationObserverAgent.init(allocator),
            .custom_elements = dom.custom_elements.AgentState.init(allocator),
        };
    }

    fn isIdle(self: *const WindowAgent) bool {
        return self.mutation_observers.isIdle() and self.custom_elements.isIdle();
    }

    /// Idle: nothing of it is held - its states end whole.
    fn destroy(self: *WindowAgent, allocator: std.mem.Allocator) void {
        self.mutation_observers.deinit();
        self.custom_elements.deinit();
        allocator.destroy(self);
    }

    /// At the host's end, after the engine agent's: as the host's own fields
    /// end (`AgentHost.deinit`).
    fn destroyAfterAgent(self: *WindowAgent, allocator: std.mem.Allocator) void {
        self.mutation_observers.deinitAfterAgent();
        self.custom_elements.deinit();
        allocator.destroy(self);
    }
};

/// One agent's nested script-queue drains (html.script_execution
/// `DrainScope`). A drain runs scripts on its agent's thread, and a script it
/// runs can insert another script and ask for a drain of its own - which
/// nests on the same agent's stack, whatever document it is for. So the
/// state is the agent's: V8 keeps "is running microtasks" and the microtasks
/// scope depth on each MicrotaskQueue (src/execution/microtask-queue.h,
/// `is_running_microtasks_`, `microtasks_depth_`), the queue Blink's
/// per-agent EventLoop owns (platform/scheduler/public/event_loop.h). It was
/// one pair of process-wide variables, and two Browsers' drains on two
/// threads interleaved on them (docs/instances.md).
pub const ScriptDrain = struct {
    /// The document the innermost drain walks - an identity, compared and
    /// never read through: a script the drain runs can end it.
    document: ?*const anyopaque = null,
    /// How many drains are nested on the agent's stack.
    depth: usize = 0,
};

/// The [[HostDefined]] records of one agent's scripts: its classic scripts
/// (html.script_execution `ClassicScriptRecord`) or its module scripts
/// (html.module_script `ModuleScript`), each embedding a `Link`. A document's
/// (or worker's) module map owns each record and frees it; this only links
/// them, so that a [[HostDefined]] the engine hands back - import.meta, an
/// import()'s referrer - is read only while its record exists.
///
/// The agent's, because only the agent's own realms run its scripts'
/// functions, so only they can hand one of its records back: a script's
/// functions run on its agent's thread, which is the only thread that links,
/// unlinks or walks the list. Blink keeps the same information - a copy of
/// the referencing script's base URL and fetch options, ReferrerScriptInfo
/// (bindings/core/v8/referrer_script_info.h) - in the script's V8
/// host-defined options, on the agent's own heap. It was one process-wide
/// list, linked and unlinked from every Browser's thread with no lock, and
/// two Browsers running classic scripts at once dropped each other's records
/// from it (tests/html/instances_classic_scripts_test.zig).
pub const ScriptRecords = struct {
    records: std.DoublyLinkedList = .{},

    /// What a record embeds to be in a list.
    pub const Link = struct {
        node: std.DoublyLinkedList.Node = .{},
        /// The list the record is in; null when it is in none - not linked
        /// yet, unlinked, or outlived by its agent's host.
        list: ?*ScriptRecords = null,

        /// The next record in its list, for a walk from `first`.
        pub fn next(self: *const Link) ?*Link {
            const node = self.node.next orelse return null;
            return @fieldParentPtr("node", node);
        }
    };

    pub fn add(self: *ScriptRecords, link: *Link) void {
        invariant.assert(link.list == null, @src());
        self.records.prepend(&link.node);
        link.list = self;
    }

    /// Take `link` out of its list, if it is in one.
    pub fn remove(link: *Link) void {
        const list = link.list orelse return;
        list.records.remove(&link.node);
        link.list = null;
    }

    /// The most recently added record, or null.
    pub fn first(self: *const ScriptRecords) ?*Link {
        const node = self.records.first orelse return null;
        return @fieldParentPtr("node", node);
    }

    /// At the end of the agent's host: every record still linked - its
    /// document not yet freed - forgets the list, so freeing it later
    /// unlinks it from nothing.
    fn deinit(self: *ScriptRecords) void {
        while (self.records.popFirst()) |node| {
            const link: *Link = @fieldParentPtr("node", node);
            link.list = null;
        }
    }
};

/// The agent's classic script records (`AgentHost.classic_scripts`).
pub const ClassicScripts = ScriptRecords;

test "a classic script record is in its agent's list from add until remove, and the host's end orphans the rest" {
    var list: ClassicScripts = .{};
    var a: ClassicScripts.Link = .{};
    var b: ClassicScripts.Link = .{};
    list.add(&a);
    list.add(&b);
    try std.testing.expectEqual(&b, list.first().?);
    try std.testing.expectEqual(&a, b.next().?);
    try std.testing.expect(a.next() == null);

    ClassicScripts.remove(&b);
    try std.testing.expect(b.list == null);
    try std.testing.expectEqual(&a, list.first().?);
    // Removing a link that is in no list does nothing.
    ClassicScripts.remove(&b);

    list.deinit();
    try std.testing.expect(a.list == null);
    try std.testing.expect(list.first() == null);
    // A record freed after its host's end unlinks from nothing.
    ClassicScripts.remove(&a);
}
