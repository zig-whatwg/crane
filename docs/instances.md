# Instances and tabs

Status: design (2026-10-01). Batch B0 built (2026-10-02): `zig build lint-global-state` and
`crane.Process` (src/browser/process.zig) with every src/dom hook written once at start-up.
B1 started (2026-10-04, workers lane 1B): `runtime.BrowserScope` (src/runtime/browser_scope.zig),
owned by each Browser and carried by every realm as `ContextData.browser_scope` (frames copy their
parent's, a worker realm its creator's), with its supplements - `html.WorkerRegistry`, the
Browser's live workers; the BroadcastChannel registry; `html.SharedWorkerManager`, HTML's shared
worker manager with each shared worker's owner set. B1's allocators and registries join it as
supplements. Workers 1B-ii (2026-10-05): every dedicated worker runs its agent, realm and event loop
on a thread of its own (src/html/worker_thread.zig); workers batch 2 (2026-10-05): every shared
worker does too, and every worker realm has its own event loop. B3 started (2026-10-11, lane inst3):
the storage shed and bucket file systems (`storage.UserAgentStorage`), the blob URL store and the
cookie jar with its CookieStore listeners (`dom.cookie_change_listeners`) are supplements of the
BrowserScope, reached from a realm through `dom.browser_state`; a request carries its client's
blob URL store; rejection tracking lives on each agent's host (`AgentHost.rejections`).
B1's allocator half (2026-10-11, lane inst4): the BrowserScope owns the slab and arena every platform
object of its Browser comes from (`Instance.init` allocates from the realm's scope; an object's Browser is
read from its address, `BrowserScope.ofInstance` / `runtime.arenaOf`), and every address-keyed side table
the DOM keeps (InstanceRegistry, EventTarget's lazy entries, internal_state, StaticRange's, the option and
textarea maps) is a `BrowserScope.Table` of it; a Browser's end sweeps only its own tables
(dom.teardown_sweeps). The node types read on every DOM call and enumerated only at their Browser's end
(Node, CharacterData, Text, Comment, DocumentFragment, DocumentType, ShadowRoot, Element, HTMLElement,
HTMLAnchorElement, HTMLAreaElement, HTMLTemplateElement, SVGScriptElement, HTMLSlotElement, chained
EventTargets) keep their state in their own generated State instead (`runtime.OwnState`, lane perf2
batch 2): a field of the object, no table, no lock; their Browser-end sweep walks the Browser's slab
(`SlabAllocator.forEachLive`), and dom.instance_bridge reads a node's NodeBase through Node's hook. Two whole Browsers run at once on two threads. `runtime.initializeRuntime` makes the
standalone scope for tests and runtime-only hosts.
Microtask queues (2026-12-10, lane mtq1, GH #162): every Window realm of a Browser runs in its one engine agent
(one V8 isolate), but each similar-origin window agent has its own microtask queue, as HTML gives each its own
event loop (Blink: one v8::MicrotaskQueue per WindowAgent). `WindowRealmOptions.agent_cluster` is the window
agent's key (html.agent_clusters.windowAgentKey: its group and site, or origin when origin-keyed; 0 for an opaque
origin or a frame that inherits, which takes its parent's or creator's queue); realms with one key share a queue,
and realms of different sites never do. A script's or callback's clean up runs its own window agent's queue; the
event loop's checkpoint runs the isolate's default queue, then each window agent's, then the host's
after-checkpoint steps once. The mutation observer and custom element reaction state that microtasks in a queue
clear live per window agent too (`AgentHost.WindowAgent`), and the host queues a realm's microtask in its window
agent's queue (`engine.queueAgentMicrotask`). Workers and worklets keep their agent's default queue: a worker is an
agent of its own on its own thread.
Allocator hardening (2026-11-23..26, batches A, B1, B2, C; tmp/plans/allocator-hardening-design.md):
each Browser reserves one contiguous 4-partition heap (`runtime.BrowserScope.Heap`,
`src/runtime/browser_heap.zig`, `src/runtime/heap/`), labeled per partition in OS VM maps
(`.node_cage`, `.objects`, `.bytes`, `.heap_metadata`; `MADV_NOHUGEPAGE` on Linux). The slab and
arena are views of it; an object's Browser is read from its address (`browser_heap.heapOf`).
- **`.node` (cage lower half):** node `State` blocks, segregated by size class, node kind, and
  per-Browser random bucket (`K = 2`), lock-free on the window agent's thread only.
- **`.satellite` (cage upper half, past a guard super page; batch B2):** node-linked satellites
  (rare data, node listener lists, attribute entry blocks, observer registrations, slot state,
  `ElementStyle`), lock-free on the window agent's thread, full-block zero/verify, quarantined.
- **`.objects`:** non-node `State` blocks, `Instance` slots (32 B), and pointer-bearing general
  allocations (`alignment >= @alignOf(usize)`), including every per-Browser / per-agent V8 adapter
  Zig record (wrapper caches, node-wrapper registries, realm & world records, module records;
  batch C). Served by per-agent lock-free caches (`Engine.attachAgent` / `detachAgent`) over a
  shared mutex, with zero-on-free (up to 1 KiB in production) and task-scoped quarantine.
- **`.bytes` (batch B1 & C):** page-controlled pointer-free bytes (`alignment < @alignOf(usize)`),
  including strings, typed-array buffers, and Brotli/zlib codec callbacks, with per-agent caches
  and a coalescing large-run pool (no quarantine, no production zeroing).
A Browser reserves its heap at start (`BrowserConfig.general_memory = .crane`, following the
platform's `GeneralMemoryPolicy`; embedders may opt into `.host`); unit tests and the standalone
scope reserve at first object. The window agent's event loop drives the task-scoped quarantine
(512 KiB production, 8 MiB bug-finding) and idle span decommit (1 s for node/state spans, 200 ms
for general and satellite spans). Observability (batch C): `--memory-map` in `repl` and `gc_bench`
(`src/browser/memory_map.zig`), 4-partition columns in `gc_bench`, `standalone_heap_*` counters in
the test runner, tooling `AllocObserver` / Darwin `malloc_logger` callouts (`-Dheap-alloc-log`, no
`malloc_zone_t`), and lint ratchets (`lint-direct-allocator`, `lint-pointer-align`,
`lint-page-allocator`).
B3's rest (2026-10-12, lane inst5): each Browser's browsing contexts are its own
(`html.window.Navigables`, a BrowserScope side table; every context carries its list, lookups go
through the realm - `dom.browser_state.navigablesOf` / `browsingContextOf` - and a Browser's end
frees only its own retired contexts). The network is split by its thread rule: per Browser,
`fetch.network.NetworkContext` (a BrowserScope supplement) holds the connection share (curl's
connection and DNS caches with locks of their own, src/platform/kit/curl/share.zig, and the
kit's options.zig applies the Browser's proxy, TLS and user agent to every handle), the TLS
options, the proxy, the user agent string and WebSocket's CONNECTING gate, and a request carries
its client's context as it carries the cookie jar; per agent, `fetch.algorithms.AgentFetches` on
`AgentHost.fetches` (the curl multi handle and the fetches in flight), pumped by that agent's own
event loop, since a multi handle is driven by one thread and every worker has its own (the design
put these on the Browser before workers had threads). curl's global init is crane.Process's.
BrowserConfig takes `user_agent`, `proxy` (explicit: system, direct, manual; a PAC file and
auto-detection are NotSupported) and `accept_insecure_certs`, read by navigator and WorkerNavigator,
fetch's `User-Agent`, the WebSocket handshake and report bodies.
B2's rest (2026-10-12, lane inst6): the V8 adapter's per-isolate state is each isolate's own, kept
where V8 keeps an embedder's per-isolate data (Blink's V8PerIsolateData): the template registry is
a second map of the isolate's template storage (data slot 1) - no process-wide table, lock or
generation counter, so one agent's end no longer rebuilds another's templates; the JSON modules
awaiting evaluation are in v8_wrapper.cpp's per-isolate record (slot 2), which also holds a
snapshot isolate's StartupData; the ObservableArray states are on the agent record beside the Intl
objects; a namespace operation (console, CSS, TestUtils) is handed the current realm, so console's
count map, timer table and group stack are each realm's; the isolate teardown steps are a constant
table; the ShadowRealm dispatcher is set once by initializeEngine; each isolate's ArrayBuffer
allocator is V8's to free (CreateParams::array_buffer_allocator_shared). The weak-callback and
realm-tag maps stay process-wide under their mutexes (`// process-wide:`): a release names only its
handle. Dead legacy paths with globals of their own (the CallbackManager, the pre-protocol module,
import.meta, dynamic import and promise-rejection callbacks, the C++ async iterator template)
are deleted.
Engine ownership (2026-11-02, lane engown1): the V8 adapter keeps no realm state per thread. The
context manager's realm map and retired list (`context_manager.Realms`), the end-in-progress stack of
Window realms, the live callback wrappers, the module records, the worker realm records and the live
wrapper caches are each agent's, on its `AgentRecord`, found from the isolate (`realmsOf`, `recordOf`;
Blink's V8PerIsolateData, WebKit's JSVMClientData). Every agent's end is the same - there is no host
agent - and it ends each of its live realms through the path a realm's own end takes, so an agent's
end frees only its own realms.
Agent, realm and tab state (2026-11-03, lane gstate3): the agent's mutation observer state, timer
nesting level and termination nesting level are AgentHost's (`dom.agent_hosts.of(realm)`), and its
open "prepare to run script" count is the V8 AgentRecord's; a realm's error-reporting mode, window
operations (a frame takes its parent's), map of active timers and lists of live MessagePorts,
WebSockets, fetch() calls, XHR fetches, classic-script fetches and style loads are its
`runtime.ContextData`'s (a script or style fetch is listed under its element's realm); a tab's input
modality and pending user edits are its top-level BrowsingContext's. No class A, R, T or X state is
left in lint-global-state's baseline.
Tabs' session storage (2026-11-19, lane inst2): each traversable's storage shed
(`storage.TraversableStorageSheds`) is the Browser's navigables', window-thread state, and ends with
its top-level BrowsingContext's record (`BrowsingContext.deinit`, after the last Window that showed it),
as its session history does - not with the Browser. The registries tabs share (BroadcastChannel,
shared workers, Web Locks, service worker registrations and clients, permissions, cookies, storage,
blob URLs) are each a BrowserScope supplement; tests/html/inst2_tabs_sharing_test.zig shows the
tabs of one Browser sharing them, and inst2_instances_registries_test.zig two Browsers sharing none.
The host API (2026-11-21, lane cdph; roadmap item "Host API"): a host opens tabs of its own
beside its Browser's first page (`Browser.createTab`: a top-level traversable in a new browsing
context group, its realms entered per call - as every Window realm is, the first page's too
(`engine.createWindowRealm`) - so tabs close in any order), closes them with HTML "close a top-level traversable" (pagehide and
unload; beforeunload only when prompting - `closeTab`), lists them (`listTabs`, `navigableTree`),
activates, navigates, reloads, traverses and evaluates in them (`evaluateInTab`: BiDi's
RemoteValue as JSON), holds a tab's first navigation until `releaseTab` (CDP's
waitForDebuggerOnStart), and hears tabs come and go (`host_events`: one listener list per
Browser, on its thread). `BrowserHost` runs a Browser on a thread of its own for its whole life
and takes commands from other threads through its loop's TaskSink (`post`, `call`); the
WebDriver server's sessions and CDP's browser contexts are BrowserHosts. The listeners hear
page-made tabs and frames too, every navigation milestone (life1's navigation observer), each
new document's start, the simple dialogs (`dialog_opening` with its `DialogAnswer`, which any
thread may call; `BrowserHost.answerUserPrompt`) and a page asking for a window
(`window_open`). The C ABI is `include/crane.h` (src/browser/capi.zig, emitted by
src/lib_exports.zig): the same events (`crane_event_t`, grown behind `struct_size`) and
`crane_tab_answer_dialog`.
Tab scope (2026-11-23, lane tab1; roadmap item "Tab state"): what a tab holds lives in its scope,
`runtime.TabScope` (src/runtime/tab_scope.zig), which every Window realm of the tab carries as it carries
its Browser's scope (`ContextData.tab_scope`; `TabScope.ofRealm` reads an isolated world's through its
main realm, a ShadowRealm's through its principal; a worker realm has none). The top-level browsing
context's record - the tab's record, ending after the last Window that showed it - makes it on first use
(`BrowsingContext.tabScope`) and closes it in its deinit; a frame's context takes its parent's tab at
initChild, so an orphaned frame still names its tab. The scope is counted (the record, each frame
context, each Window realm - set where a Window's browsing context becomes final, released at the
Window's end) and freed by its last holder, so a realm record the engine keeps past its end names no
freed scope. It holds the tab's id (the TabId the host and the platform use), its system visibility
(HTML 6.2) and system focus (HTML 6.6.2), and SLOTS for what a lower layer cannot name, ended in order
when the tab closes: the session history's traversal queue, the session history (the record keeps
borrowed aliases), the frame clock with its documents' animation frame bookkeeping (one frame timer per
tab on the Browser's loop, its display's refresh interval), and the session storage shed (Storage 4.3).
A tab's end touches only its own state: its Context's end no longer empties the loop's frames or the
agent's pending mutation observers (`mutation_observer_algorithms.resetPage`). Each window's timer ids
are its own, from 1 (HTML 8.6 step 2, all three browsers). System focus: every tab has it (headless
Chrome) unless the host narrows it (`BrowserConfig.focus = .active_tab`, crane.h `focus_mode`: then only
the active tab has it - `activateTab` and a foreground `createTab` move it, the active tab's end gives it
to the first open tab); a tab without it answers `hasFocus()` false, matches no `:focus`, and moves
the focus silently (Blink, WebKit and Gecko alike), and its pages hear a change as blur/focus at the
focused element and its Window; CDP's Emulation.setFocusEmulationEnabled makes a background tab answer as
focused. The C ABI takes `profile_dir` (CRANE_ERR_PROFILE_IN_USE for a second live Browser on it).
The full design, with the inventory of every
process-global and threadlocal variable in src/, was written by the instances lane; this note is
the part every lane needs to know before it adds state.

## The model

| Owner | What it is | What it owns |
|---|---|---|
| **Process** (`crane.Process`) | everything that is the same for every instance and never changes after start-up | the V8 platform and snapshot, curl's global init, immutable tables, every src/dom hook (installed once by `Process.init`, before any instance) |
| **Browser** | one Crane instance: one thread for its window agent (isolate) and event loop, plus one thread per worker - a WebDriver BiDi "user context" | the web's shared state a browser profile holds: the storage shed (localStorage, IndexedDB, Cache API, buckets), the cookie jar, the HTTP cache and network, the blob URL store, BroadcastChannel delivery, SharedWorker instances, Web Locks, service worker registrations and clients, permissions, the browsing context groups and the tabs; and its runtime allocators and engine registries |
| **Tab** | one top-level traversable - its top-level BrowsingContext's record, which ends after the last Window that showed it; its state is a `runtime.TabScope` every Window realm of it carries | session history, sessionStorage (its traversable storage shed, cloned into a popup that has an opener, ended with the record), the frame clock with its documents' animation frame bookkeeping, visibility and system focus, its frames |
| **Agent** (event loop) | the window agent, or a worker's - each worker agent on its own thread | the custom element reactions stack, mutation observer state, the timer nesting level, the execution context stack, the nesting of its script-queue drains (`AgentHost.script_drain`), the [[HostDefined]] records of its classic scripts (`AgentHost.classic_scripts`) |
| **Realm** | a Window, a WorkerGlobalScope, a ShadowRealm, a WorkletGlobalScope (in its owner Window's agent, html.worklet_host) | its map of active timers and their ids (each global counts its own from 1), module map, fetch group |

A tab the host creates starts a new browsing context group; a popup joins its opener's group,
unless it was opened with noopener. Two Browsers in one process share nothing mutable. In memory by
default; an optional profile directory persists the Browser's stores, one live Browser per
directory.

The profile directory (lane life1; the user's ruling D6, 2026-11-21: Puppeteer's `--user-data-dir`
fully supported) is `BrowserConfig.profile_dir`, which the console's `--user-data-dir` / `--profile`
set and the platform receives as `BrowserOptions.profile_dir`. The Browser holds `<dir>/LOCK` under
an exclusive advisory lock for its life (kit/posix `ProfileLock`: flock, released by the kernel if the
process dies, so a crash leaves no stale lock); a second live Browser on the directory fails to start
with `error.ProfileInUse`. Its stores open through the platform's storage engine (platform protocol
6.6) under the directory - SQLite on every platform with a profile directory (the user's ruling,
2026-11-21) - and kit/memory_store stays the engine of a Browser with none. What persists (lane prof1,
D6 steps 2-5): localStorage (Chromium's batched commits), persistent cookies, IndexedDB (which runs on
the store in both modes), the HTTP cache (a disk level under the memory cache) and Cache Storage;
each writes what is pending at the Browser's end (src/browser/profile_stores.zig). Session state stays
in memory either way, as in every browser across restarts: sessionStorage, session cookies, the tabs.

Those stores are written on the Browser's STORAGE SEQUENCE (lane prof2; `storage.StorageSequence`,
src/storage/sequence.zig), never on the thread that changed them - as Chromium writes DOM storage,
cookies, the disk cache and IndexedDB on sequences of their own. It is a thread the Browser owns (a
BrowserScope supplement started through the platform's `spawnThread` by profile_stores.attach), made
only for a Browser with a profile directory: one with none has no sequence and no thread, and
kit/memory_store is written inline as before. Jobs run one at a time in the order posted, each owning
copies of what it writes: localStorage's and the cookie store's batches, the HTTP cache's (in flight,
and readable, until written), IndexedDB's commits - a transaction's `complete` fires only once its
commit was written, a failed write aborts it - and database deletions (deleteDatabase succeeds once
the records are gone), and every Cache Storage operation, reads included, whose promise settles from
a task posted back to its realm (its pending call released at the realm's end, a worker's included). `profile_stores.flush` stops it at the Browser's end, after every store
handed over its last batch: the stop runs what is queued, then joins the thread, before the event
loop and the platform state end. Only three waits are ever made on it: a localStorage area's first read
(Chrome's renderer blocks on a synchronous GetAll), a service worker router's cache source (Handle
Fetch needs the answer at once), and an agent that ends with its IndexedDB commit in flight (it waits
for that commit, then finishes as the write says).

### Profiles and the renderer pool (GH #208, lane conc1)

A **Profile** (`browser.Profile`, `BrowserConfig.profile`; lane conc1 B1) is the web state several
Browsers share, as a Chrome BrowserContext is shared by its renderer processes: a supplement whose
type declares `pub const scope_owner = .profile` is its Profile's, reached through any of its
Browsers' scopes: the cookie jar (B1), and since B3 local storage, IndexedDB and Cache Storage -
their data in the Profile's own store platform (a platform state of its own, whose memory store holds
the databases and the caches; each Browser keeps its own for its clock, seed and platform events).
A shared local storage area is read and written under the storage's lock, what it hands script
copied, and its changes reach every other Browser's Windows as storage events, each Browser firing
them on its own window thread (HTML 12.2.1 broadcast; `dom.storage_events`); a Browser with no
Profile keeps today's unlocked maps. sessionStorage is a tab's and never shared. Since B4 the
BroadcastChannel registry, the Web Locks lock managers, the permission store and the CSP report rate
limiter are the Profile's too: a message, a held lock or a permission change reaches every Browser of
the Profile, each delivered to the receiving realm's own thread as before, and every entry a realm
made leaves its registry at the realm's global's end (so none outlives its Browser in a Profile's
registry). Since B5a a Blob's data that reaches another Browser is the Profile's, as Chrome keeps a
Blob's data in the browser context's BlobStorageContext, not in the renderer that made it: a Blob
carried by reference in a BroadcastChannel message (a file-backed or composite one) is copied into
the Profile's memory when posted (`dom.blob_bytes.attachmentsForProfile`), the blob URL store is the
Profile's and each entry keeps the Profile's copy of its blob's data (`file.BlobURLStore.shared`;
an entry still leaves at its page's end), and a file a page chooses has its token in the Profile's
store platform and its source in the Profile's memory (`html.file_selection`), so a Blob of it reads
in any Browser of the Profile after the one that chose it ended. Since B5b the network context is the
Profile's too, as Chrome's renderers share their BrowserContext's network::NetworkContext: one
connection pool, one HTTP cache and one configuration - the first Browser's; a later Browser that
asks for other network options is refused (`NetworkContext.configureShared`,
`error.ProfileNetworkDiffers`). Its trust store reads the Profile's store platform; a response's
Clear-Site-Data clears the Profile's HTTP cache and every one of its Browsers' service worker
registrations for the origin (`clear_site_data.ProfileBrowsers`); Security.setIgnoreCertificateErrors
switches the whole context's checks (an atomic override); and its DevTools fetch observers are one
per installing thread, so each Browser's DevTools still hears only its own fetches, and a Browser's end
clears its thread's. The rest of the profile column above moves batch by batch
(tmp/plans/conc1-design.md sections 9-12).
Since B5c-1 a Profile may have a profile directory (`Profile.Options.profile_dir`): the directory's
lock, its stores, their writer (the storage sequence) and the commit timers are the Profile's, made by
`Profile.create` before any Browser - the timers on the Profile's own thread (`browser/profile_thread.zig`),
as Chrome's browser process keeps a BrowserContext's stores apart from its renderers. A Browser of the
Profile names that directory or none (`error.ProfileDirectoryDiffers`) and writes nothing of it at its end;
the Profile's last release writes everything still pending, stops its thread and the sequence, then lets
the directory go. The Profile's thread also answers memory pressure (a Browser's platform event, the
Profile heap's hook): the Profile's HTTP cache gives memory back, to half its cap at the warning level and
a tenth at critical (`HttpCache.releaseMemory`, Chrome's MemBackendImpl::OnReleaseMemory). The CLI makes
the default context's Profile with `--user-data-dir` too.
Since B6a the Profile hosts its workers, as Chrome's browser process keeps a StoragePartition's
SharedWorkerServiceImpl and ServiceWorkerContextCore apart from its renderers. B6a-1: the shared worker
manager is the Profile's, with a `home` (`html.SharedWorkerManager.Home`: the Profile's scope, its
thread's loop and timers) - a page of each Browser connects to one worker of one URL and name, the
worker's memory, realm scope, WorkerRegistry and DevTools door are the Profile's, and it outlives the
Browser whose page made it while another Browser's page owns it; each SharedWorker hears its reports on
its own loop. A Profile Browser's message channels and their messages are the Profile heap's
(`dom.port_channels.allocatorFor`), a message's Blobs and transferred bitmaps copied there, so an end that
reaches a Profile's worker outlives its maker's Browser. B6a-2: the service worker manager is the
Profile's (`Manager.adoptScope` at `Profile.create`): one registration map, job queue and set of running
workers for every Browser of it, hearing the Profile's own cookie change listeners; a job's fetch client
and a page's message to a worker are the manager's memory. A Browser with no Profile keeps both managers
of its own, as before. The repl console, crane and MCP make the default Profile by one rule
(`browser_cli.defaultProfile`: a renderer limit above 1, the default).

Each Browser of a Profile has a **cache of the Profile's heap** (GH #413, `BrowserScope.profile_cache`):
attached by `Browser.init` on its thread after its window cache, detached by `Browser.deinit` after its
scope ended and before it lets the Profile go. What its thread makes and frees of the Profile's state
goes through it with no lock - the cookies document.cookie stores and reads (`CookieJar.lockFor`,
`RetrieveOptions.memory`), a shared localStorage area's values (`UserAgentStorage.lockFor`), its message
channels (`port_channels.allocatorFor`) - as Chrome's allocator serves each thread from a cache in front
of a shared partition (PartitionAlloc's ThreadCache). The memory passed is a value
(`dom.browser_state.profileMemoryOf`), never a thread-local, and set on a lock only while it is held. A
block one Browser's cache made may be kept and freed anywhere: a call through a cache on another thread,
or after it detached, takes the Profile engine's shared path (`heap.general` agentFree), and a detached
cache stays in the engine's metadata until the engine ends, so a stale value is never a dangling one.

A **renderer** is a Browser on a thread of its own, made with a Profile. A DevTools browser context
(lane conc1 B2) is one or more renderers sharing its id and its Profile (`src/devtools/targets.zig`
Context: the first renderer keeps the context's own state). `Target.createTarget` places its tab with
`browser.RendererPool.place`: an idle renderer of the context first, else a new renderer while the
context runs fewer than its limit, else the renderer with the fewest tabs (Firefox's MinTabSelect); a
popup with an opener stays in its opener's renderer, its browsing context group's. The limit is
Chrome's `--renderer-process-limit` (the CLI's switch; `devtools.Server.Options.renderer_limit`).
**Unless given, it is `RendererPool.defaultCap`** (lane conc1 B6b, [ruling conc1-52]): Chrome's own
figure (RenderProcessHost::GetMaxRendererProcessCount: physical MiB / 2 / 85, kept between 3 and 82) and
at most `max(4, logical processors)`, since what parallel renderers buy is bounded by cores and a Crane
renderer costs far less than Chrome's process. Every state a context's tabs share is the Profile's
since batch B6a (storage, the HTTP cache, blob URLs, BroadcastChannel, Web Locks, permissions, shared
and service workers), so the default pools. `--renderer-process-limit=1` keeps every tab of a context
on its first renderer, with no Profile, as before the pool. The default context pools when the
embedder made its Browser with a Profile (`browser_cli.defaultProfile`: the limit above 1, with the
profile directory when one is in use); a `Target.createBrowserContext` context that may pool - by
default, every one - gets a Profile of its own, as Chrome makes each such context its own profile. Later
renderers start with the context's configuration and proxy and end when the context is disposed or
the server stops (a renderer that ends with its last tab is batch B7, with #196).

## Rules for new state

1. **Do not add a `threadlocal` or a container-level `var`.** A threadlocal is per thread, which is
   neither per instance nor per tab: a value installed on one thread is null on the next, and a
   page's state on it is shared with every other page the thread runs (see
   lessons/architecture-a-threadlocal-is-per-thread-not-per-instance-or-tab.md). A process global
   is shared by every instance.
2. **Reach state through the realm you run in**: a platform object's relevant realm is `instance.ctx`;
   a realm carries its Browser's scope (`ContextData.browser_scope`) and its Tab's scope
   (`ContextData.tab_scope`, `runtime.TabScope.ofRealm`). Per-Browser and per-Tab state of a
   subsystem is a supplement of that scope (Blink's `Supplementable`; a tab's, a `TabScope` slot),
   made on first use and destroyed with the scope. A page's end takes only its own entries out of
   what its agent or event loop keeps for every tab (lesson
   architecture-a-pages-end-must-not-reset-what-its-tabs-share.md).
3. **A hook is process-wide and written once**, at process start - never installed lazily by the
   first owner, never per instance.
4. `zig build lint-global-state` (part of `zig build test`; tools/lint_global_state.zig) counts
   every process-global and threadlocal mutable variable in src/ - Zig through std.zig.Ast, C++
   by a scan of the code - per file and qualified name, against
   tools/global_state_baseline.txt, and only lets the count go down. A key the baseline lacks
   fails. `-- --update` records a paid-down tree; it records a NEW key only when its declaration
   has a `// process-wide: <why>` line directly above it (a variable that genuinely belongs to
   the process; the integrator reviews it). `-- --rename '<old key>' '<new key>'` records a
   rename in place: same file, kind, declaration (type and initialiser) and count.

## Hooks: how they are installed

A hook is a function table in a src/dom module (or src/html/script_element.zig) that the owning
impl fills so code that may not name the impl can reach a step. Since B0:

- The owning impl declares `pub fn installHooks() void` and makes every install there - never in
  `init`, never on first use, never by making a throwaway object of the owner's type.
- The generated interface (or mixin module) exposes it, and the generated root's
  `process_hooks.install()` calls each one. `crane.Process.init` calls that once, before any
  Browser exists; the browser layer's own hooks (Context.installHooks) follow.
- Every hook slot and registration list is a `Hook(T)` (src/process/hook.zig, the `process` leaf
  module; src/dom re-exports it as `dom.Hook`, and modules below dom write `@import("process").Hook`;
  lanes hookfreeze1 and hookfreeze2, 2026-11-03). A registration list is
  `Hook(hook.List(T, capacity))`, appended through `installing()` at start; an append past capacity
  panics. Readers use `get()`/`read()` (`read()` borrows), owners `install()`/`installField()`/
  `installing()`, and every write asks `process.start.writer` - only while the process starts, in
  every build mode; the process start and a test start never install at once (the install lock).
  Tests install through `process_hooks.startHooksForTest()` and swap a slot only with
  `overrideForTest`, a scoped guard; the Crane test runner's digest checks `outstandingOverrides()`
  is 0 after every test. What is not a hook is a reviewed `// process-wide:` variable saying why one
  per process holds with many Browsers and how writes are safe.
- A host starts the process itself (`var process = try crane.Process.init(.{}); defer
  process.deinit();`, as the WPT runner does); `Browser.init` still calls
  `Process.ensureStarted` for hosts that do not (removed in B6).
- Before that, first in its `main` and before it creates any thread, a host calls
  `engine.initializeBeforeThreadCreation()` (docs/engine-protocol.md, section 5): V8's thread
  isolation key on x86-64 Linux, which only threads created after it can read. A host that skips it
  runs V8 without thread isolation (never a fault); one that calls it late, after it made a thread
  that later runs V8, makes that thread fault. `crane.Process.init` cannot make it: `ensureStarted`
  runs it on whichever thread makes the first Browser.

## Decisions (the user, 2026-10-01)

- **Every worker has its own thread**, as in commercial browsers ("we want to have each worker have its own
  thread similar to commercial browsers"): each dedicated, shared and service worker runs its agent - isolate,
  event loop, timers - on a thread of its own, owned by the Browser. A busy loop or `Atomics.wait` in a worker
  never stalls a tab. Messages cross threads through the Browser's thread-safe task queues (postMessage,
  MessagePort, BroadcastChannel); a worker is terminated by aborting its running script and ending its thread.
  This replaces the design's interim "workers stay on the Browser's thread for 0.1".
- **Hooks are process-wide**, written once at process start (B0), later bound at comptime (B9).
- **C ABI**: `crane_browser_*` and `crane_tab_*` in a new `include/crane.h`; the unimplemented `whatwg_context_*`
  and header-less `whatwg_browser_*` go.
- **Every popup is a tab**, `noopener` included, as WebDriver BiDi reports them.
- **Background tabs are visible by default** (headless Chrome's behaviour); the host can mark a tab hidden.
- **System focus: the host decides, headless by default** (the user, 2026-11-19): every tab has it, as
  headless Chrome; a host that renders narrows it to its active tab (`BrowserConfig.focus =
  .active_tab`), and `activateTab` moves it.
- **Proxies**: explicit configurations only; PAC files and auto-detection are NotSupported in 0.1
  (the user, 2026-11-23: "put in 0.2" - tmp/plans/queue-0.2.md).
- **The WPT runner gives each test file a fresh tab** from B5, once a sweep shows no file's status changes.
- **One live Browser per profile directory**: a second is refused (ProfileInUse), as Chrome's profile lock does.
