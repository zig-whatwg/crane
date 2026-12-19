# The engine protocol

Crane's JavaScript engine is an adapter, and the protocol is the only way to
reach it. This is the reference for what the protocol is and how it is
extended. The rules that bind every change are in
[src/runtime/AGENTS.md](../src/runtime/AGENTS.md) ("The engine boundary"); how
to move existing code onto the protocol is in
[engine-protocol-recipes.md](engine-protocol-recipes.md); why it was designed
whole before anything migrated is in
[the lesson](lessons/architecture-design-the-protocol-before-migrating.md).

The contract itself is `src/runtime/engine_protocol.zig`: every signature
there, and the doc comment on it, is authoritative. This file summarises; it
never overrides the code.

## 1. Shape

```
src/runtime/engine_protocol.zig          module "engine" - THE PROTOCOL
    const impl = @import("engine_impl");  bound by build.zig from -Dengine=
    pub inline fn createResolvedPromise(realm: Context, value: JSValue) Error!Owned {
        return impl.createResolvedPromise(realm, value);
    }
    ... one forwarding function per operation; its signature is the contract

src/runtime/engines/v8/protocol.zig      the V8 adapter's root (re-exported by the
                                          v8 module as `protocol`); protocol_*.zig
                                          beside it implement the areas
src/runtime/engines/jsc/protocol.zig     JavaScriptCore - NotSupported until it
src/runtime/engines/quickjs/protocol.zig   has an engine; QuickJS the same
tests/runtime/protocol_test_adapter.zig  no engine at all: what the runtime-tier
                                          tests bind
```

- Consumers write `const engine = @import("engine");` and call
  `engine.op(...)`. Dispatch is static: no function pointers, no optional
  unwraps, no `ctx.getEngine()`.
- In a V8 build `engine_impl` is the v8 module itself, whose root re-exports
  the adapter's protocol root: the protocol functions live beside the adapter
  files they call. Other engines bind `src/runtime/engines/<engine>/protocol.zig`.
- **Every `pub inline fn` in engine_protocol.zig is an operation.** A comptime
  block checks that the bound adapter declares each one with exactly the
  protocol's parameter and return types - a missing or mis-typed operation is
  a compile error naming it. Helpers built over operations
  (`getPropertyBoolean`, `getPropertyPlatformObject`) are plain `pub fn`s.
- In a test build the facade compiles an engine-less adapter's functions
  whole, so a stub nothing calls still type-checks. An adapter with an engine
  behind it (`links_engine = true`: V8) is compiled whole by its own tests
  instead (tests/v8), so that engine-neutral code reaching the facade does not
  have to link the engine.
- runtime does not import the V8 module, and must not: Zig rejects one file in
  two modules anywhere in a compile's import graph, so the runtime-tier tests
  (which bind the test adapter) need a runtime without it.

## 2. Types and ownership

The types are the ownership rule. Nothing crosses the seam as an untyped
engine pointer or a flag saying who frees it.

| Type | Meaning |
|---|---|
| `Context` | A realm's identity (`runtime.Context`). BORROWED wherever it is a parameter; stable until the realm is torn down. A retired realm has no engine realm behind it. Work queued on the realm's own agent may keep a Context across turns: a torn-down realm's record stays valid and inert until its agent ends (the V8 adapter retires it, `context_manager` `retired`), and `hasEngine()` turns false at retirement - or earlier, when the collector takes a detached realm, whose end is then a queued task (until it runs the realm's Window and tree are still allocated, and its wrapped objects are kept for the realm's end to free). `engineGone()` (lane tl1) is true from that moment on and tells such a realm from a context made with no engine at all: `Instance.releaseIfUnwrapped` frees a never-wrapped object of a realm whose engine has gone, and leaves one of a context that never had an engine. Keeping one is not a root. Check `hasEngine()` before each step that enters the realm, and pass operations only a live one; a retired one may only be compared. Precedent: `src/webcrypto/tasks.zig`. |
| `Agent` | An ECMAScript agent: a V8 isolate, a JSC context group. Opaque. |
| `JSValue` | The IDL-level value (`runtime.JSValue`). As a parameter, always BORROWED for the call. As an impl's RESULT, the binding's: it releases it once set. Its handle carries no ownership flag - the holder's type says who releases it. |
| `Instance` | A platform object: the host's side of a wrapper. It lives no longer than its realm: at the realm's end its wrapper cache frees every Instance it alone wraps (a node still in a tree excepted) and severs the wrapper. A traceChild edge or an Owned value roots the wrapper, not the Instance. So a pointer to an Instance kept across turns is valid only while its realm `hasEngine()`. Keep that realm's Context beside it and check it before every dereference, never through the Instance's own `ctx`. (Blink keeps a reachable object alive past its context; Crane does not yet: feature-queue "cross-realm Instance lifetime".) |
| `Owned` | A value the caller owns. Exactly one of `release()` (give it back) or `take()` (hand it, and the duty to release it, to something documented to take ownership - the binding, for an impl's result). `borrow()` lends it, BORROWED, while it is held - to an operation, never as an impl's result: a kept value is returned as `(try retainValue(realm, kept.value)).take()`. |
| `Completion` | ECMAScript's Completion Record from an operation that runs script: `normal` or `throw`, OWNED either way. |
| `CallbackFunction`, `CallbackInterface` | WebIDL's callback values: the function or object (OWNED) and the callback context (the incumbent realm when the value was converted). The invoke operations take them BORROWED. |
| `BorrowedCallbackFunction`, `BorrowedCallbackInterface` | The same values as the binding hands them to an impl - an argument, a dictionary member, a union arm, a sequence element, an event handler's value: BORROWED for the call (the binding's own Global, which it releases when the call returns), so their type is not the owned one and storing one does not compile. `keep()` (`keepCallbackFunction`, `keepCallbackInterface`) gives the owned value, its callback context the incumbent realm then - the conversion's, since a borrowed value lives only for its call. Codegen's `callbacks/X.zig` is `runtime.BorrowedCallbackFunction`; a callback interface position is `runtime.BorrowedCallbackInterface` (lane bind1, 2026-11-23). |
| `PromiseCapability` | WebIDL "a new promise": OWNED until `releasePromiseCapability`; its promise is read through `capabilityPromise` (`promiseValue()`), BORROWED, from the state every copy shares - no copied view (lane leak2, ruling leak2-3). |
| `ErrorInfo` | HTML "extract error information": BORROWED for the call it is handed to. `parse_error` says the reported exception is the script's PARSE ERROR (HTML "create a classic script": the script's parse error and error to rethrow), not what its evaluation threw - set by the classic-script operations; "run a worker" onComplete step 1 reads it (a worker whose script does not parse fires a plain `error` at its Worker and runs nothing). |
| `Reporter` | HTML "report an exception", as the host supplies it to an operation that runs script. |
| `SourcePosition` | Where a script's text starts in the resource it came from - an inline script's text in its document: the 1-based line and column after the element's start tag, as the HTML parser counts them (Blink's and WebKit's TextPosition, which their ScriptSourceCode keeps). Positions the engine reports from the script - what it throws, `runningScriptLocation` inside it - count from there: every line is offset by `line - 1`, the first line's columns by `column - 1`. The default `{1, 1}` is a resource of its own. A classic script carries it in `ScriptSource.embedded`, a module in `parseModule`'s `start`, an event handler in `EventHandlerSource.lineno`/`colno`. |
| `ModuleRecord`, `IteratorRecord`, `ImportRequest` | Opaque, OWNED until their release or finish operation. |
| `NodeWrapperSlot` | The engine's inline per-node storage for the node's one wrapper per agent: NodeBase's `wrapper` field (the wrapper redesign's P1, tmp/redesign/wrapper-redesign-design.md 3.3). The host owns the bytes and asks only `slot.isEmpty()` ("is this node wrapped"), on a slot that starts `.empty`; the adapter owns what is in them and reaches them only through `runtime.lifetime.slotOf(target)` (installed by dom.refcount with `acquire`/`release`), never by naming the field. A non-empty slot is never copied or moved. Each adapter's layout, 8 bytes on all: V8 `extern struct { handle: ?*anyopaque }` (the wrapper cache entry's `Global<Object>*`, BORROWED, until P2); JavaScriptCore, QuickJS and the test adapter 8 opaque bytes, never written (they wrap no node). Blink's `ScriptWrappable::wrapper_`, WebKit's `ScriptWrappable::m_wrapper`. |
| `Tracer` | The engine's marker while it consults the host about node wrappers (the wrapper redesign's P5, tmp/redesign/wrapper-redesign-design.md 3.3 and 4.4): the adapter's type, which the host only passes back to `traceNodeWrapper` and `traceVisitOnce` from inside runtime.lifetime's `traceTree` hook or a holder's `VTable.trace_held_nodes` (P6), for that call's length; never stored. V8: the cppgc visitor of the collection's atomic pause and the agent's per-collection visited set (node_wrappers.zig); JavaScriptCore, QuickJS and the test adapter: an opaque type never made. WebKit's `JSC::AbstractSlotVisitor`. |

Slices an operation returns are allocated with the allocator the caller
passed, and are the caller's. Every operation that reads a value takes the
realm first.

**An instance's teardown never runs while the engine is collecting.** When the
collector takes a platform object's wrapper, the adapter makes the instance
unreachable through the binding at once - a later wrap makes a new wrapper -
and defers its teardown (the vtable `deinit` and everything it releases) to a
point where engine calls are allowed, so a deinit may release `Owned` values,
end holds and edges, and call any operation. An instance wrapped again in
between is not torn down: the new wrapper owns it. V8: the first pass of its
weak callbacks only unlinks the wrapper cache's entry, and the instance is
torn down in the second pass (`SetSecondPassCallback`; v8-weak-callback-info.h:
"No v8 other api calls may be called in the first callback"), as Blink's
ScriptWrappable did. JavaScriptCore's `JSObjectFinalizeCallback` and QuickJS's
class finalizer run inside their collectors, so those adapters queue the
teardown the same way once they wrap platform objects; today they wrap none.
`AsyncIteratorSteps.finalize` runs under the same rule.

**A wrapper owns one reference to a counted instance.** A type whose
VTable is counted (`VTable.counted`: every node, refcount design 2.1, decision
D3) has its wrapper hold one counted reference: the adapter acquires it when it
makes and caches the wrapper (`runtime.lifetime.wrapperAcquired`) and releases
it - on the agent's thread, never inside a collection - when the wrapper is
finalized, removed, replaced or its realm ends, or when the node's own teardown
begins under it (`wrapperReleased`). The adapter keeps what the acquire
answered (a node's NodeBase) beside the wrapper, so its second pass looks
nothing up, and decides nothing about what the reference means: dom.refcount
does. Since refcount step 7 the counts decide: the release is the whole
lifetime decision for a node - a tree it leaves with no hold is queued by
dom.refcount_teardown - and the adapter only lets the wrapper go. A node a
realm's forced teardown freed while its wrapper waited for its second pass is
forgotten (`wrapperForgotten`), never read. JavaScriptCore's
design (2.5): the class finalizer only queues the instance on a thread-safe
list the agent drains at its next safe point, and derefs there.

**Deferred teardown: a garbage tree is the host's to free, and never under a
DOM algorithm.** The host gives an agent a queue (`AgentOptions.deferred_teardown`,
a `runtime.gc.DeferredTeardown` its AgentHost owns). Since refcount step 7 the
DOM queues there every tree whose counts reached zero - a removal, a holder's
or a wrapper's release (dom.refcount_teardown) - and the host's event loop
frees it a slice at a time between tasks (`runSlice`: at most `slice_budget`
nodes, leaves first, through `dom.tree_teardown`), re-checking the counts
first, since script has run in between. The node's realm's end drains its own
items before its coordinated teardown; the agent's end finds the queue empty
and closes it. Nothing of the queue is freed while a DOM algorithm is on the
agent's stack (refcount design 9, risk 4), so an adapter COUNTS, on the
queue's `algorithm_depth`, every binding entry - script calling a platform
object's operation, attribute or constructor - and every native-to-script
callback invocation (`invokeCallbackFunction`, `constructCallbackFunction`,
`callUserObjectOperation`: a native dispatch, a custom element reaction or an
observer callback calling script). What the queue owes meanwhile - its memory
bound past `high_water` queued nodes, a full collection's drain - runs only
when the outermost binding exit brings the depth back to zero (it returns
into script, with nothing of the DOM below), or at an event loop slice; a
callback's return into its native caller never runs it.
`requestGarbageCollection` and a `.critical` `notifyMemoryPressure` finalize
what they found dead and drain the queue after collecting, at once when the
depth is zero; asked from script (TestUtils.gc(), itself a binding entry, or
a getter a binding's conversion ran) both wait for the outermost binding
exit, which runs every finalizer then (`Owed.whole`, not a slice) and drains
the queue: a frame below may hold an object the collection found dead
(GitHub #505). V8 counts in its binding trampolines (interface.zig) and
callback operations (protocol.zig) through `dom_algorithm.zig`;
JavaScriptCore, QuickJS and the test adapter take the field and count nothing
yet - each must count both kinds of entry when it binds platform objects. An
agent made WITHOUT a queue (`deferred_teardown` null: only a test's own) gets
the adapter's own, which `deferredTeardownOf` answers - never the host
pointer: since the wrapper redesign's P2 the V8 adapter frees no node from a
collection, so every agent needs a queue for what its counts leave garbage.
It drains at a requested collection, at each realm's end and at the agent's
end (no event loop slices it), and goes with the agent before its isolate is
disposed. JavaScriptCore, QuickJS and the test adapter answer null.

The same queue carries what the adapter owes for the wrappers its collector
found dead (`DeferredTeardown.Owed.finalizers`, `finalizer_steps`): an
engine whose collector may not run a finalizer itself (V8 15.7 runs its
second pass under DisallowJSObjectModification) only records the dead wrapper
and sets that bit - a store, no call into the host - and the finalizers run at
the agent's safe points: between tasks (the engine-task step, a requested
collection's return) and, inside a task, at the outermost binding exit,
before the trees it also owes. They never run beneath a running finalizer,
nor while the returning binding's exception is pending (they stay owed).
Script inside a callback never reaches that exit, so ONE thing runs at a
binding's return into a callback's own script (no other binding between the
two): the finalizer of an object a script-called constructor made since the
innermost callback invocation on the stack began - no DOM algorithm on the
stack can hold it. The queue keeps the agent's callback clock for that
(`DeferredTeardown.Callbacks`: `enterCallback` / `leaveCallback` around each
of the three callback operations, `freshStamp` for the constructor
trampoline); everything else - nodes, what an operation returned, older
objects, the trees, the relief, the drain, the report - waits for depth zero
(src/runtime/engines/v8/finalizer_safe_point.zig). Except what is CLEARED
(lane finpile1, GitHub #98, ruling finpile1-1): a finalizer a collection
queued before the agent last passed a depth-zero safe point (a binding exit
at depth zero, not beneath a running finalizer) runs where a fresh one does.
Every frame that was on the stack when the collection found its wrapper dead
and could hold its object has returned by that safe point, the frames still
there hold nothing it may not finalize, and every frame pushed since began
after the object was unreachable - so running it later is as safe as running
it there (the proof: v8_wrapper.cpp `IsolateData::cleared_epoch`). Pumps and
forced drains clear nothing: an event-loop spin can pump inside a DOM
algorithm. Without it, streams.enqueue-read's pull() callback judged ~570,000
dead streams of the previous workload "old" at its exits, and a later
collection's bound ran what the depth-zero slices had not, at once.

The finalizers run in SLICES, as Blink's mutator finalizes dead wrappables
(lane finpace1, GitHub #90; v8_wrapper.cpp "The finalizers' slices"). Until
then each safe point ran all of them: the first binding exit after a
scavenge ran 65,400 dead Blobs' finalizers in about 13 ms (lane stalls1).
Chrome's C++ heap sweeps after a full collection and runs destructors on the
mutator only in slices: at most 500 us when an allocation needs memory (V8
15.7.112.43 src/heap/cppgc-internal/object-allocator.cc:265) and at most
5 ms in a posted non-nestable task (sweeper.cc:1448, IncrementalSweepTask),
and it finishes what is left before the next full collection marks
(src/heap/heap.cc:1868-1874, :2243-2245). So:
- the outermost binding exit runs a slice of at most 500 us. After a slice
  that ran out of time, none runs until 0.25 ms of script has passed: 2/3 of
  the time at most while records wait (ruling finpile1-2: lane finpile1's
  window, wpt-results/lanes/finpile1/v1/ - at 0.5 ms streams.enqueue-read's
  pile was undrained when the next collection came and the bound finished
  160,000-242,000 records at once, 35-54 ms; at 0.25 ms with cleared records
  it drained in time in 3 launches of 3, peaks unchanged level for level. It
  replaced ruling finpace1-4's 0.5 ms, chosen over 1 ms because at 1 ms
  blob.slice's steady memory was 32% over main's). The queue
  lets 32 exits pass between two looks at the adapter's clock
  (`finalizer_skip`), and a collection that queues more (`Owed.batch`) ends
  the wait at once. The fresh finalizers inside a callback are sliced the
  same way;
- the engine-task step runs a slice of at most 5 ms after its platform
  tasks. The event loops keep turning while finalizers wait
  (`finalizersWaiting`), so an idle agent finalizes in back-to-back slices
  of at most 5 ms, with its timers serviced between them (ruling
  finpace1-2);
- a requested collection and memory pressure still run every finalizer
  before they return;
- THE BOUND: the first safe point after a collection queues runs, whatever
  the budget, every record an earlier collection queued. At most one
  collection's dead objects wait past the next collection, so a long loop
  that drops objects keeps its memory (300,000 Events: 168 MB, not 392);
- a full collection's prediction of the trees that die with its dead
  wrappers (dom.dying_trees) settles only once that collection's
  finalizers have run too: a dead holder's reference to a tree goes with
  its finalizer.

ONE HALF OF BLINK'S PATH CRANE DOES NOT TAKE (ruling finpace1-1, with this
evidence). In Chrome a scavenge creates no finalizer work at all:
`BlinkRootsHandler::ResetRoot` only clears the dying wrapper's slot
(Chromium 157.0.8103.51 third_party/blink/renderer/platform/heap/
thread_state.cc:38-56), and the C++ object lives until the next full
collection sweeps it. Crane queues a young-dropped wrapper's finalizer at the
scavenge and frees the instance at the next slice. The reasons:
- V8's scheduling already follows Blink's. V8 is told that a young-dropped
  instance's bytes stay until the next full collection (v8_wrapper.cpp "What
  the instances behind non-node wrappers hold", `instance_bytes_dead`; the
  user's ruling of 2026-11-15). Holding the memory as well would only add
  residency.
- Holding it costs every scavenge's dead native state until a full
  collection. In blob.slice each scavenge's 65,400 Blobs (about 30-36 MB)
  would wait about 21 ms longer (stalls1's collection timeline). Lane v8up
  b7 measured one extra young generation of dead Events at 113.5 MB of
  state against 66.8 MB.
- It removes no work from the mutator. Crane's finalizers do engine work and
  Zig teardown on the agent's thread, as cppgc's destructors run on the
  mutator, so the batch after a full collection would only be larger and
  would still need the same slices. Blink gains from waiting because its
  concurrent sweeper frees finalizer-less objects off the thread. Crane has
  no counterpart for Zig instances.

**External memory: the engine counts the host's DOM.** The engine collects
when its own heap grows, and a wrapper of a few dozen bytes keeps a native
tree alive, so a script that makes and drops trees allocates almost nothing the
engine sees and runs no collection (lane perf1: 650 dropped clones kept
548,150 nodes, 1.7 GB, beside 5 MB of V8 heap). The host gives its window
agent its DOM's figure (`AgentOptions.external_memory`, a
`runtime.gc.ExternalMemory` - the Browser's node storage, counted by
dom.instance_bridge as nodes register and unregister: slot, state block,
NodeBase), BORROWED for the agent's life: a mutable pointer, because the agent
claims it for its own thread at `createAgent` and releases it at its end (Debug
builds then panic on a change from any other thread), while what the engine
was told of it stays in the adapter's own per-isolate storage, never in the
host's struct. Where
`external_memory` is native the adapter tells its collector how the figure
moved, at its safe points - the outermost binding exit back into script and
each microtask checkpoint outside a DOM algorithm - once it moved
`ExternalMemory.report_step` (128 KB, V8's own re-check step), and the agent's
end takes back all it reported. The figure is what is counted LESS the trees
decided dead (`ExternalMemory.live` = `held()` - `dying`): a tree's bytes
leave it where the counts queue the tree for its sliced free
(dom.refcount_teardown.settle, `DeferredTeardown.Dying`), not when its slices
free them, and go back into it when the tree is held again - an engine sets
its next collection threshold from what it is told is alive, and a counter
that fell only at the free told it the dead were alive (lane dm1's design,
lane dm2's batch A: the trees whose count reaches zero outside a full
collection). Where `external_memory_at_collection` is native the trees a
FULL collection makes dead leave the figure inside that collection (lane
dm2's batch B): at the end of its marking the adapter hands the owner of
the counts the wrappers it found dead, their references still held
(runtime.lifetime's `dyingWith` hook, dom.dying_trees: a dead wrapper proves
nothing the collector kept reaches its tree, so the tree dies unless a
native reference its root shows holds it), the bytes of the trees that die
with them leave the figure into a pool (`ExternalMemory.predictDead`), and
the adapter takes them off its engine's count before the engine computes
its next threshold. Each such tree's queueing, at the release of the
wrappers' references, takes its bytes from the pool and not from the figure
again; what no queueing took once every reference is released was predicted
dead and lived, and goes back (`settlePredictions`; Debug builds count those
trees, `DeferredTeardown.Books.mispredicted`). The binding exit pays nothing
for the report: the host
owes the report on the claiming agent's queue (`DeferredTeardown.Owed.report`),
and the exit's one check of what the queue owes runs the adapter's
`report_steps`. V8: Isolate::AdjustAmountOfExternalAllocatedMemory
(external_memory.zig), as Blink's V8GCController::reportDOMMemoryUsageToV8 did
before its unified heap. A worker's agent is given none: workers have no nodes.
What the instances behind NON-node wrappers hold (an Event, a URLSearchParams,
a collection's own state) is not in the host's figure: the V8 adapter keeps
that sum itself, one per agent - workers included - and by the same rule
(lane dm3, batch C of lane dm1's design): each wrapper-cache record adds what
its instance holds when the cache takes the wrapper and keeps the amount; it
leaves the figure where a collection finds the wrapper dead, never at the
instance's free. What V8 is told is that figure plus what died since the last
full collection: a wrapper a YOUNG collection dropped stays in V8's count
until the next full collection's end of marking, where one decrease, before
V8 computes its limits, takes away that collection's dead and everything
that died since the one before (the user's ruling of 2026-11-15: as the
object behind a dropped wrapper stays on Blink's heap until a full
collection) (v8_wrapper.cpp, "What the instances behind non-node wrappers
hold"; wrapper_cache.zig `noteWrapped`, `takeHeld`).

**A native walk holds teardowns.** A teardown can run inside any engine call
that allocates: V8 runs every pending second pass in the prologue of the next
collection, and Crane tears a collected instance down there (4.12, "Where
those points are"). Native code that walks objects nothing keeps alive across
such calls - the mutation algorithms' walks of a document's live ranges and
NodeIterators - takes `holdTeardowns(realm)` and `release()`s it when the walk
ends. Inside the hold, collections still run and still unlink what they
collect; only the instances' teardowns wait, and the release that ends the
outermost hold runs them, one at a time, before it returns - a point where
engine calls are allowed. Holds nest. Script must not run inside one: in
Debug builds the adapter's script-running operations (the scripts, modules,
callbacks, realm steps and microtask checkpoints it runs) panic while their
agent holds - Blink's ScriptForbiddenScope, checked at its script entry
points. V8's DisallowJavascriptExecutionScope does not fit: it also refuses
the builtins V8's own API invokes (v8::Set::Add, which a new wrapper's tree
edges use), and a walk legitimately wraps a node. The walks also go through a cursor their
removals move (`dom.live_range_list`), so an entry that leaves for another
reason - a range moving to another document - never breaks one.

**Node tracing: a wrapped node keeps its tree and its node document.** The
browsers' rule (design 3.2): a node's wrapper is kept while any wrapper of its
host-including tree is, while a node of its node document's tree keeps it
(refcount decision D6), while a node of its tree is kept (pending activity), and
while a holder whose wrapper is kept holds a node of it. Blink's `Node::Trace`
visits `parent_or_shadow_host_node_`, the siblings, the children and
`tree_scope_` (core/dom/node.cc); WebKit's `JSNodeOwner::isReachableFromOpaqueRoots`
asks for the tree's root. On V8 the engine computes it while it marks
(`wrapper_tracing` native since the wrapper redesign's P7): the walk
(dom.wrapper_tracing, runtime.lifetime's `traceTree`) runs in cppgc's atomic
pause from each reached node anchor, holder anchor and keep, and names every
wrapper it keeps with `traceNodeWrapper`. Nothing is written on a node's
wrapper: a wrap makes exactly one wrapper (no ancestor is wrapped with it), and
a wrapper script never changed stays an unmodified API object V8 may drop in a
scavenge (design 4.11). Until P7 the adapter kept the rule with JS edges - a
node's wrapper held its parent's (a root's, its node document's) in one private
slot and a parent's wrapper a Set of its wrapped children's; a wrap wrapped
every unwrapped ancestor first so the edges reached the root - redrawn by the
host's `joinOpaqueRoot` / `leaveOpaqueRoot` and the Node impl on adopt. Those
calls are now made only for an `.emulated` engine (public-API JavaScriptCore,
design 5.2), so they compile out on V8.

**A realm's end finalizes what no wrapper owns.** The host data behind a
promise reaction that has not run (`PromiseReactionSteps.dropped`) and behind
an asynchronous iterator still alive (`AsyncIteratorSteps.finalize`) is freed
when the reaction or iterator ends: settled, collected, or - whichever comes
first - its realm's end, before the realm's objects are torn down. After that
a reaction function or an iterator method script still reaches (from another
realm's promise, from another realm's variable) does nothing, or rejects with
a TypeError; it never reaches the freed data. V8: the reaction functions'
[[data]] is a one-slot holder array whose External points at the adapter's
record, which keeps a WEAK handle of the holder (strong would keep the realm
alive) armed with a second-pass finalizer, and sits on its realm's list
(realm_finalizers.zig, on the realm's WrapperCache); the realm's end
(context_manager.removeContextByKey) clears each holder's slot, disposes the
handle - cancelling a second pass still to come - and runs `dropped`. An
iterator's record is the same over its state array. JavaScriptCore: the
reaction functions are JSObjectMake objects of a JSClass with
`callAsFunction` and a private record, attached with
`JSObjectCallAsFunction(promise.then, ...)`; a per-realm list is drained at
`destroyWindowRealm` / `destroyWorkerRealm`, `JSObjectSetPrivate(fn, NULL)`
disarming each function, and the class's `finalize` - which runs inside the
collector - only queues the record for `dropped` at the next point where
engine calls are allowed. QuickJS: `JS_NewCFunctionData` functions and a
class finalizer, the same way. Both answer `reactToPromise` with
`NotSupported` today: no step and no `dropped` ever runs, and the data stays
the caller's.

**A realm's end frees the nodes no wrapper reached** - [wrap_tracking] only.
An adapter that declares the capability marks every instance it binds an
engine object to (`instance_lifecycle.markWrapped`), so the host can prove
an unmarked node unreachable from script in any realm. The realm's end then
(1) frees the realm's orphan roots (`runtime.orphan_roots.drain`, subtrees
`dom.mutation.remove` left with no mark) before its objects are torn down, and
(2) returns the slab slots of unmarked nodes its tree tore down after its last
teardown phase (`CleanupCoordinator.releaseDeferredStorage`). V8 does both in
`context_manager.removeContextByKey`. An adapter that declares
`.unsupported` calls neither: `provablyUnwrapped` is false, nothing is
recorded or handed over, and those nodes stay with their Browser as before.
The mark is the present, not only the history: the adapter clears it
(`instance_lifecycle.markWrapperGone`) when it finalizes the LAST engine
object bound to an instance the host keeps - its wrapper collected while the
node's tree or the window's document held it, no other realm's wrapper, not a
realm's global - and the next bind sets it again. A removed frame's realm,
which the collector takes whole, then returns its document's slots at its end
like any other (V8: `wrapper_cache.finalizeEntry`; lane pageretention1).

**An agent's operations run on its own thread, with its engine current for
the agent's life.** `createAgent` makes the agent its thread's: from then until
`destroyAgent`, every operation on that thread finds the agent's engine current
- in or out of a call into any realm, whether or not a realm is entered for its
life - and every one of the agent's operations runs on that thread. A Browser
makes and ends its agent on its own thread (Browser.init and deinit, on the
BrowserHost thread for a host), each worker its own on the worker's
(worker_host initOnThread, worker_thread's end), the console its own on its
main thread. A realm's own entries nest inside, and `destroyAgent` ends the
agent's after every realm ended. V8 meets it by entering the isolate in
`createAgent` and exiting it in `destroyAgent` (protocol_agents.zig
`AgentRecord.entered_for_life`), as a renderer's main thread keeps its isolate
entered for the thread's life and each worker thread its own; the
JavaScriptCore adapter meets it its own way. Before (lane tpg, 2026-11-22),
the Browser's first page - its realm entered for its life - was what kept the
isolate current, and once a host closed it, a tab's navigation, end or any
operation that asked for the current isolate failed or crashed (a null
isolate's HandleScope). An agent made while another engine instance is
current on the thread - a test's second agent - is not its thread's, and is
entered per call.

### Errors

`Error = { OperationFailed, ExceptionReported, OutOfMemory, TypeError, ExceptionPending, DataCloneError, NotSupported, MutedScriptError, ScriptAborted }`

- `TypeError` - the spec throws a TypeError and nothing is thrown yet: the
  caller (a binding, from its error) throws it.
- `ExceptionPending` - script threw, or the engine threw on the spec's behalf;
  it is pending in the engine. Return without throwing another.
- `ExceptionReported` - script threw, the exception was reported through the
  operation's Reporter, and nothing is pending.
- `DataCloneError` - HTML serialization's DataCloneError, not yet thrown.
- `NotSupported` - this engine does not provide the operation.
- `OperationFailed` - the engine failed (no context, out of handles).
- `MutedScriptError` - a script run with rethrow errors and muted errors
  threw; the engine cleared the exception, nothing is pending, and the host
  throws a "NetworkError" DOMException (HTML "run a classic script" 8.2).
- `ScriptAborted` - the host aborted the script the operation ran (HTML
  8.1.4.5 "abort a running script": `abortRunningScript`,
  `abortInterruptedScript`, `killAgent`, the memory limit), or the agent is
  killed and runs none. Nothing is thrown, reported or pending to catch:
  return without throwing anything, and treat it as the abort the host
  asked for, never as a failure (no warning). An error of its own because
  the engine withdraws the abort as the aborted call ends, before a caller
  could ask - Gecko's CallSetup marks such a call
  NS_ERROR_UNCATCHABLE_EXCEPTION, apart from a thrown one. The callback
  invocations, the classic-script operations and `evaluateModule` answer
  it; the V8 binding throws nothing over it, nor over any error while the
  isolate is terminating, as Blink's V8ThrowException::ThrowException and
  WebKit's VM::throwException never throw over a termination (GitHub #612).

## 3. Realms

- `currentRealm()` - ECMAScript's current realm: while a binding runs, the
  realm of the function called. Null when no script runs; never "whatever
  context happens to be entered". An operation's results are made there.
- `entryRealm()` / `incumbentRealm()` - HTML's entry and incumbent settings
  objects' realms; the adapter keeps them as "prepare to run script" and
  "prepare to run a callback" push them.
- `functionRealm(value)` - GetFunctionRealm [exact_function_realm].
- **Relevant realm:** a platform object (`.instance`) converts to its wrapper
  in its relevant realm, `instance.ctx`, whichever realm the operation
  entered. A platform object has one wrapper, made in the realm it was
  created in.
- **Frames:** `createWindowRealm` with `parent` set makes a navigable's realm
  under its parent's - an iframe's, or a popup's under its opener's. It
  does not share engine-level access with its parent: every access from
  another realm to its WindowProxy or a Location asks
  `WindowRealmOptions.is_platform_object_same_origin` (HTML
  IsPlatformObjectSameOrigin), never a cached answer
  [cross_origin_objects]. `WindowRealmOptions.report_window_access` (HTML
  "check if an access between two browsing contexts should be reported", as
  Chromium's DOMWindow::ReportCoopAccess runs it) is told each use of a
  CrossOriginProperties(Window) member, the indexed or named getter or the
  opener setter from another realm, with the incumbent realm as the
  accessor, once the realm's Browser has started its access monitoring
  (`BrowserScope.window_access_monitored`; before that a use costs one load,
  as Chromium's empty CoopAccessMonitor list does); the host only queues
  reports [window_access_reporting]. It ends before its parent does if it
  has not already. Every Window realm - a frame's, a popup's, a host tab's
  and the host's page - is entered only for the calls that run in it, and
  while it is made: no realm is the agent's entered realm for its life
  (lane bfh1, [ruling bfh1-2]; until then the Browser's first page was, and
  `WindowRealmOptions.entered_for_life = false` let a host tab be entered
  per call, lane cdph). So outside script no realm is entered, and an
  agent's top-level realms - tabs, and a page the back/forward cache keeps
  beside the page that replaced it - end in any order, which an engine that
  exits entered contexts only in reverse order (V8) needs. A realm whose WindowProxy went on
  to a later one (`window_proxy_of`) is severed from its Window at its end:
  a function of it that script still holds finds no Window, not a freed one.
  That realm - a frame's, or a parentless top-level page's - is detached by
  `destroyWindowRealm(.global_detached)` and ends once collected or with the
  realm that took its proxy. `WindowRealmOptions.auxiliary` marks a popup's
  realm: a top-level realm with no parent edge - `parent` names its creator,
  read during creation for its window operations, and it is made and left as
  a frame's is. A realm's end never ends an auxiliary realm: a popup's realm
  ends only when its own navigable is destroyed or its Browser ends.
- **Browser:** `WindowRealmOptions.browser_scope` is the realm's Browser
  (runtime.BrowserScope); the engine records it as the realm's
  `ContextData.browser_scope` before `create_global_object`, so the Window
  and every other platform object of the realm come from that Browser's
  slab and arena. A frame passes its parent's. A worker realm's host sets it
  in `WorkerRealmOptions.on_realm`, which also runs before the global is made.
- **Secure contexts:** `WindowRealmOptions.secure_context` and
  `WorkerRealmOptions.secure_context` (default true) carry HTML 8.1.3.5's
  answer for the realm's settings object, which the host decides
  (`html.secure_context`: a Window's from the document the realm is made for
  and its parent; a worker's from its owner and its own URL). The realm
  records it (`ContextData.secure_context`). A realm made with false exposes
  no [SecureContext] construct (WebIDL 3.3.13): no interface object of a
  [SecureContext] interface, and no [SecureContext] attribute or operation -
  its own, its partial interface's or its interface mixin's
  (`Meta.secure_context_members`) - on any interface object, prototype or
  [Global] object of the realm. The answer is the realm's creation answer: a
  Window realm reused across in-page loads keeps it. The JavaScriptCore and
  QuickJS adapters must hide the same constructs once linked.
- **Testing APIs (GitHub #601):** a namespace codegen marks `testing_only`
  (`Meta.testing_only`: the TestUtils Standard's TestUtils, listed in
  src/webidl/codegen/testing_specs.zig) is installed in a realm only when
  `ContextData.exposesTestUtils()` says so - its Browser scope's switch
  (`BrowserScope.test_utils`, from `BrowserConfig.enable_test_utils`; a
  Profile-hosted worker's, its Profile's), read as the realm's namespaces
  are installed, before its script runs. A realm with no Browser scope
  exposes none. The V8 adapter checks it in `namespace.zig`
  (`namespaceIsExposed`); the JavaScriptCore and QuickJS adapters must do the
  same once linked (tests/v8/tu1_test_utils_exposure_test.zig).
- **Shared memory exposure:** `WindowRealmOptions`, `WorkerRealmOptions` and
  `WorkletRealmOptions` each require `agent_cluster_cross_origin_isolated`
  (no default: every caller decides): whether the agent cluster of the agent
  the realm is made in has a cross-origin isolation mode other than "none" -
  a Window's from its browsing context group, a dedicated worker's or a
  worklet's from its owner's cluster (`html.agent_clusters.
  crossOriginIsolationMode`), a shared worker's from its script's embedder
  policy (HTML "run a worker" onComplete steps 5-7, shipped by Safari 27.2),
  and a service worker's from its script's embedder policy (Chrome and Safari
  isolate one with COOP and COEP). With
  false the engine performs HTML "create a new realm" step 5 once the global
  object exists: `! global.[[Delete]]("SharedArrayBuffer")`, which succeeds.
  The V8 adapter does it in `shared_array_buffer_exposure.zig`; the
  JavaScriptCore and QuickJS adapters must do the same once linked.
- **Isolated worlds** (section 4.2a of the contract; CDP part 1,
  tmp/plans/cdp-part1-design.md 3.5): several JavaScript worlds over one
  DOM - Blink's DOMWrapperWorld model. A WORLD REALM is a realm per (Window
  realm, world id): its own global object, WindowProxy, intrinsics,
  interface objects and prototypes, whose global's platform object is the
  MAIN realm's Window (world 0 is the main world: every realm
  createWindowRealm makes). Its settings, Browser, event loop and task sink
  are its main realm's (V8: `principal_realm`). The relevant-realm rule
  becomes (object, world): `instance.ctx` is always a main-world realm - an
  object made by code of a world is the page's - and a conversion wraps it in
  the world realm of `instance.ctx` for the world of the realm converting it
  (the current realm inside a binding, the operation's entered realm, a
  callback's realm for its arguments), made on first need. In the main world
  nothing changes: V8 asks no world until the Browser made one
  (BrowserScope.isolated_worlds_active). A node has one wrapper per world:
  the main world's in its own slot, a world's in the world realm's cache,
  holding a counted reference on the node; the walk keeps every world's
  wrapper of a node it names. A world realm ends before its main realm and
  when its main realm is detached; a WindowProxy is kept per (navigable,
  world) across a navigation. A world made with `universal_access` passes
  the cross-origin checks; any other world's script is its page's origin.
  HTML element constructors are an illegal constructor in a non-main world
  (custom elements are the main world's, as in Blink). A reachable world
  wrapper of a node keeps its tree as a reached main-world one does (V8: a
  holder anchor whose trace walks from the node). A world's timers are its
  Window's - one map of ids - and run in the world (the host is handed the
  world realm and keeps the map on `mainRealmOf`). V8 holds a world's node
  wrapper by a traced reference whatever the binding writes on it, so the
  walk keeps it with its tree. Values cross worlds as Blink's
  WorldSafeV8Reference has them cross: a JSValue an impl returns (an
  attribute's, an operation's) or a callback's argument that is an object
  of another world reaches script as the target world's - a platform object
  as its wrapper there, a promise as the world's own promise for it (one per
  promise and realm, settled with the value across worlds: Blink's
  ScriptPromiseProperty), a FrozenArray attribute's array as one frozen
  array per world realm, element by element (the binding knows the type
  from codegen's `Meta.frozen_array_attributes`), anything else
  structured-cloned, or null when it cannot be - and so does each `any` or
  `object` member of a dictionary, sequence or record the binding converts;
  the check runs only for a Browser (a member's: an agent) that made a
  world. Event handler attributes are per world (Blink's
  GetAttributeRegisteredEventListener): a world's `onclick` neither reads
  nor replaces the page's, a content attribute's handler is the main
  world's, and a world realm's handlers stay its world's after it ends
  (`runtime.ContextData.world`, set on a world realm and never cleared). A world's
  uncaught error and unhandled rejection fire `error` and
  `unhandledrejection` at its own world's listeners only, and the page's at
  the page's (ErrorInfo.realm names the realm that threw; Blink's
  CanBeDispatchedInWorld). An animation frame is its document's, cancelled
  from any world. A world may carry a Content Security Policy of its own
  (`WorldRealmOptions.content_security_policy`, Blink's IsolatedWorldCSP):
  its eval, Function and string timers are checked against it instead of
  the page's, unreported; a world with none is governed by the page's.
  JavaScriptCore, QuickJS and the test adapter: no worlds
  (`createWorldRealm` is NotSupported).
- **Threads:** an agent is used only on the thread that made it - every
  operation that takes the agent, or a realm or value of it, runs there. The
  one exception is `abortRunningScript`, which may be called from any thread
  for as long as the agent lives (the host serialises it against the agent's
  end with a lock of its own: html/worker_link.zig's `agent_lock`).
  `destroyAgent` runs on the agent's thread. Each worker makes its agent on a
  thread of its own with no other agent entered there, so that agent is its
  thread's host agent (`AgentRecord.host_agent`), and its end takes the
  thread's engine state down with it. A worker realm records its own event
  loop (`WorkerRealmOptions.event_loop`, required: every worker - dedicated
  and shared - runs its own loop on its own thread, so no worker realm is
  without one) as a window realm does; the engine stores it and never runs
  it.

## 4. Capabilities

`engine.capabilities` is a comptime-known struct of tri-state `Support`
values: `.native` (the engine does it), `.emulated` (the adapter builds it on
the engine's public API; its deviations are listed at the adapter's
constant), or `.unsupported` (the host takes the declared fallback). The
operation is the same in all three, so hosts branch only on `.unsupported`:

```zig
if (engine.capabilities.promise_rejection_tracking != .unsupported) {
    handled = engine.promiseIsHandled(realm, promise);
}
```

A gated operation names its capability once, in its body; calling it outside
such a branch is a compile error that says so. On an engine without the
capability the branch compiles out.

| Capability | V8 | JavaScriptCore (public C API) | The host's fallback |
|---|---|---|---|
| `module_scripts` | native | unsupported - no module loader (FB24953657) | `<script type=module>` fires `error`; `import()` rejects with a TypeError |
| `promise_rejection_tracking` | native | unsupported - no tracker hook (FB24953666) | no `unhandledrejection` / `rejectionhandled` events |
| `reuse_window_proxy` | native | unsupported - no WindowProxy distinct from the global (FB24953676) | a navigation that makes a new Window gives `contentWindow` a new identity |
| `microtask_checkpoint_control` | native | unsupported - drains when its outermost call returns | checkpoints happen at API-call exit; report-before-checkpoint ordering is not guaranteed |
| `exact_function_realm` | native | unsupported - GetFunctionRealm is SPI | a callback's realm is the one recorded when it was converted |
| `restores_snapshots` | native | unsupported | every realm is created afresh (the no-snapshot startup path, which must keep working) |
| `can_block_control` | native | unsupported | [[CanBlock]] is the engine's default |
| `heap_statistics`, `heap_snapshots`, `diagnostic_counters` | native | unsupported | the diagnostics tier reports nothing |
| `script_abort` | native (TerminateExecution) | unsupported - no public way to end a running script (JSContextGroupSetExecutionTimeLimit is SPI) | a script that never returns holds its agent's thread; the host's bound is outside the process (the WPT runner's stall watchdog) |
| `script_interrupt` | native (Isolate::RequestInterrupt; abortInterruptedScript ended by CallCompleted / MicrotasksCompleted callbacks) | unsupported - the C API has no way into a running script | what a host on another thread asks of a running script (CDP's closeTarget, Page.navigate and Runtime.terminateExecution on a tab whose script never returns, GH #130) waits for the script to return |
| `agent_kill` | native (`killAgent`: memory_limit.zig's killed state set from any thread, then Isolate::TerminateExecution - the end of an agent at its memory limit, without HostHooks.scriptExceededMemoryLimit; GH #161) | unsupported - no public way to end a running script, nor to refuse the agent's later ones | the host aborts the running script where it can (`abortRunningScript`) and stops its loop at the next task boundary; a script that never returns holds the agent's thread |
| `window_agent_microtask_queues` | native (one v8::MicrotaskQueue per similar-origin window agent - WindowRealmOptions.agent_cluster, a frame or popup made with 0 taking its parent's or creator's - every context of the agent's Window realms, their isolated worlds and ShadowRealms made with it (Blink: WindowAgent's queue, LocalWindowProxy::CreateContext); the queue is cppgc-managed in V8 15.7 and held by a Persistent until the agent's last realm ended and a checkpoint found it done; performMicrotaskCheckpoint runs the default queue then each window agent's, a script's or callback's clean up only its realm's; the adapter's suppression scopes count themselves so that the host checkpoints none while one is open; lane mtq1, GH #162, tests/v8/mtq1_window_agent_queues_test.zig, tests/html/mtq1_window_agent_state_test.zig) | unsupported - the adapter queues and checkpoints nothing itself (`microtask_checkpoint_control` unsupported, `queueMicrotask` NotSupported): the engine drains its own queue as its outermost call returns | every realm of an engine agent shares one queue: a checkpoint a termination ends discards every window agent's jobs, and a realm's clean up runs them all; the key is ignored |
| `code_generation_checks` | native (ModifyCodeGenerationFromStringsCallback, AllowWasmCodeGenerationCallback) | unsupported - no hook before eval, the Function constructor or WebAssembly compilation compiles | the HostHooks below are never called: eval, Function and WebAssembly compile unchecked - CSP's 'unsafe-eval' / 'wasm-unsafe-eval' and Trusted Types' eval sink go unenforced (security-relevant) |
| `html_constructor` | native (the construct callback's FunctionCallbackInfo::NewTarget; V8 makes the receiver first - Chrome's order) | unsupported - a JSObjectCallAsConstructorCallback is handed no NewTarget, so `super()` from a custom element class cannot reach the host | `HostHooks.htmlConstructor` is never called: HTMLElement and the other [HTMLConstructor] interfaces construct as their own constructors do, so custom element construction - `new MyElement()`, createElement of a defined name, an upgrade - is unavailable on iOS until JavaScriptCore's C API offers NewTarget |
| `cross_origin_objects` | emulated (Location uses a Proxy with HTML internal methods and explicit borrowed-receiver checks; Window keeps native access checks and the global proxy, with public-API limits on prototype/extensibility/enumeration) | unsupported - no access-check API and no WindowProxy apart from the global; JSClassDefinition callbacks could emulate it except for [[GetPrototypeOf]] | the engine runs no cross-origin check: Window's `document` getter keeps the host's own check, and every other property of another realm's WindowProxy or Location is reached as a same-origin one would be (security-relevant) |
| `window_access_reporting` | native (the binding of each CrossOriginProperties(Window) member, the indexed and named getters and the opener setter call the realm's `report_window_access` with the incumbent realm: protocol_realms.reportWindowAccess) | unsupported - without cross_origin_objects no binding tells another realm's use of a Window's members apart | no access is reported: Cross-Origin-Opener-Policy-Report-Only makes no access reports and no "coop-access-violation" report reaches a ReportingObserver |
| `webassembly_streaming` | native (Isolate::SetWasmStreamingCallback: V8 defines compileStreaming and instantiateStreaming and hands each fulfilled source to the host) | unsupported - no streaming hook in the public C API (WebKit's compileStreaming is JSGlobalObject's private GlobalObjectMethodTable) | `WebAssembly.compileStreaming` and `instantiateStreaming` are absent |
| `wrap_tracking` | native (`instance_lifecycle.markWrapped` wherever the adapter writes an instance into an object: `wrapInstanceAsV8Object` before its cache step, `setInstance`/`setInstanceWithTypeInfo` for constructors and custom element construction and upgrade, the Window and worker global bindings; `markWrapperGone` when `finalizeEntry` drops the last wrapper of an instance the host keeps) | unsupported - the adapter does not mark yet | a missing mark proves nothing (`provablyUnwrapped` is false): a realm's end keeps the slab slot of every node its tree tore down, and a subtree removed while unwrapped stays until its Browser ends (`runtime.orphan_roots` records nothing) |
| `host_clock` | native (`AgentOptions.clock` goes into the isolate's record before it initializes; CranePlatform's CurrentClockTimeMillis, CurrentClockTimeMilliseconds and CurrentClockTimeMillisecondsHighResolution - what Date reads, 13.1 JSDate::CurrentTimeValue - answer the clock of the isolate current on the asking thread, else the backend platform's; V8's own MonotonicallyIncreasingTime stays the backend's) | unsupported - the public C API has no clock hook (Date reads WTF's wall clock) | Date reads the engine's clock: a Browser with a virtual clock has virtual timers and HR-Time but a real Date |
| `seeded_random` | native (`AgentOptions.random_seed` goes into the isolate's record before it initializes; the V8::SetEntropySource callback, installed once by v8_Platform_Start, answers that seed for every random number generator V8 makes while the isolate is current - its own, which seeds each context's Math.random (math-random.cc) - and false otherwise, so an unseeded isolate gets V8's own entropy exactly as before; never the process-wide --random-seed, which gives every isolate one sequence) | unsupported - JSGlobalObject's weak random is seeded by the private, process-wide forceWeakRandomSeed option; emulation is possible by replacing Math.random per global with JSObjectMakeFunctionWithCallback | Math.random keeps the engine's entropy: a seeded Browser replays its timers but not Math.random |
| `repl_mode` | native (a session of the agent's one inspector - V8Inspector::create on the agent's isolate, made on the first need (a REPL-mode evaluation, or a host's [inspector_protocol]), deleted at the agent's end after its last checkpoint; one console V8 session per context group, a realm a host registered evaluated in the host's group - dispatching Runtime.evaluate with `replMode: true`, as Chrome DevTools' console and Deno's REPL do; V8 13.1's REPL scripts, v8::debug::EvaluateGlobal's repl flag, are public only through the inspector) | unsupported - no REPL mode in the public C API (QuickJS: JS_EVAL_FLAG_ASYNC, not wired) | a caller evaluates each input as a classic script of its own (`evaluateClassicScript`) - no top-level await, a re-declaration is a SyntaxError, every input is a whole script |
| `external_memory` | native (`AgentOptions.external_memory`: the figure's change goes to Isolate::AdjustAmountOfExternalAllocatedMemory at the outermost binding exit and each microtask checkpoint outside a DOM algorithm, in 128 KB steps, through the agent's v8::ExternalMemoryAccounter, and the agent's end takes back what it reported; V8 15.7 counts the figure toward its global allocation limit, starts incremental marking when that is reached and collects when it is overshot by a large margin - Heap::UpdateExternalMemory) | unsupported - JSReportExtraMemoryCost is not public API (QuickJS counts only its own allocations) | the option is ignored: the engine collects on its own heap's growth alone, so a dropped wrapper's native tree waits for a collection that growth brings |
| `external_memory_at_collection` | native (at the end of a full collection's marking - the node anchors' weak processing, node_wrappers.zig `markedCallback` - the adapter offers runtime.lifetime's `dyingWith` hook the node wrappers THIS collection's marking found dead, never one an earlier young collection dropped, and tells V8 the figure as it then stands with one ExternalMemoryAccounter::Decrease, which starts no collection: before Heap::RecomputeLimits, so the next limit is set from survivors - external_memory.zig `endOfMarking`; when its drain has released every recorded reference it settles what was predicted, `releasesDone`) | unsupported (JavaScriptCore would be EMULATED with its internal API: a full collection zeroes the extra-memory sum and SlotVisitor::reportExtraMemoryVisited adds what each visited wrapper keeps - not in the public C API) | the engine hears of a death at the agent's next safe point, when the dead wrapper's reference is released and the counts queue its tree - after the collection that found it dead computed its next threshold with the tree in the figure |
| `wrapper_tracing` | native (the wrapper redesign: the walk, dom.wrapper_tracing reached from NodeAnchor::Trace and the keeps in the collection's atomic pause, and from P6 the holders' traces, reached from each holder wrapper's HolderAnchor; P7 deleted node tracing's JS edges - wrapper_cache.zig drawTreeEdges and the upward closure - so `joinOpaqueRoot` / `leaveOpaqueRoot` / `keepOpaqueRoot` for a node compile out) | unsupported - no node is wrapped (QuickJS's gc_mark would call the hook; public-API JavaScriptCore would emulate with opaque-root edges, design section 5) | only a wrapper script reaches is kept: an expando on a node script reaches only through its tree can be lost |
| `inspector_protocol` | native with -Dcdp (V8's own v8_inspector: one per agent - shared with the console's REPL - a V8InspectorSession per host session, contexts registered by the host with Runtime.ExecutionContextDescription's name, origin and auxData; console calls reach it through V8's own console object, which each realm keeps under a private key on its global object; protocol_inspector.zig); unsupported with -Dcdp=false (the session machinery compiles out; the REPL's use stays) | unsupported - the public C API has no inspector (an adapter would bridge to WebKit's Web Inspector protocol inside itself) | no JavaScript domains of CDP: Runtime, Debugger, Profiler and HeapProfiler are not answered - Playwright and Puppeteer cannot drive the engine |
| `memory_limit` | native (`AgentOptions.memory_limit`: the isolate's ResourceConstraints old-generation ceiling, as Node gives a Worker's resourceLimits.maxOldGenerationSizeMb; every agent createAgent makes has a V8 NearHeapLimitCallback whose data is the agent's own record: at its first call the agent is killed - Isolate::TerminateExecution, `HostHooks.scriptExceededMemoryLimit` told, and from then on every script entry asks the termination again before V8 runs a statement, and the agent's end drops its microtask queues unrun - and the limit is raised 16 MiB so the collection that found it can finish, at most 4 times, as Node's Worker::NearHeapLimit raises its kExtraHeapAllowance; memory_limit.zig, GH #418. Every agent's ceiling is a grant from the process's budget for V8's one 4 GiB pointer-compression cage - 3,824 MiB: the cage less its 16 MiB read-only reservation and 256 MiB of headroom - taken at its start (a share of what the budget has free - half for the process's first agent, which pages as before, an eighth after - at most V8's own 1400 MiB old-generation ceiling and at least a 6 MiB floor; its young generation at one growth step past its current semispace), asked for again in the callback before any kill (doubling, or its share of what is free, up to the limit), re-charged for the young generation after every collection, lowered after full collections while an ask or an admission has gone short (other agents nudged with V8's moderate memory-pressure notice; an admission waits up to 2 s for them), and given back at its end: an agent the budget cannot start fails `createAgent` with OutOfMemory, and one it cannot grow is the asker, killed as at its own limit - never the process; cage_budget.zig, GH #422) | unsupported - the public C API sets no heap limit and reports none (QuickJS: JS_SetMemoryLimit, not wired) | the option is ignored and the hook is never called: an agent that exhausts the engine's heap ends as the engine ends it |

Flip a JavaScriptCore capability when an iOS release makes the API public.
Structured serialization has no JSC API and is not a capability: the JSC
adapter will use Crane's own walker (src/html/structured_clone).

## 5. Operations

`engine_protocol.zig` groups them; each group names the spec it follows.

| Area | Operations |
|---|---|
| Engine and agents | `initializeBeforeThreadCreation` (a host's first step, in its `main` on the main thread before it - or a test runner - creates any thread: per-process engine state that only threads created after it inherit. V8 makes its platform there, and with it the memory protection key of its thread isolation on x86-64 Linux with PKU, which a thread that already existed cannot read - its first read of V8's JSDispatchTable faults. A process that never calls it runs V8 without thread isolation, which never faults (Node's platform gives V8 no thread-isolated allocator either); Chromium makes the same call first in content main, gin::GetThreadIsolationData().InitializeBeforeThreadCreation(). Called by the crane, wpt_runner, gc_bench and snapshot-generator mains and the Crane test runner; JSC, QuickJS and the test adapter have nothing to do), `initializeEngine`, `deinitializeEngine`, `engineVersion` (the engine's own version string, static, any thread: V8's v8::V8::GetVersion - what CDP's Browser.getVersion jsVersion and /json/version's V8-Version report, as Chrome reports V8_VERSION_STRING; NotSupported on JavaScriptCore, whose C API names none, on QuickJS until its adapter links a library, and on the test adapter; lane cdpt2, tests/v8/cdpt2_engine_version_test.zig), `createAgent` (with the host's `HostHooks` and, optionally, its `deferred_teardown` queue, its `clock` [host_clock] - an `AgentClock`, the wall clock Date reads, for a Browser whose clock is not the process's - and its `random_seed` [seeded_random] - Math.random's per-agent seed, for a Browser that replays a run, and its `external_memory` [external_memory] - the native memory its objects keep alive, which the engine counts toward its collections, and its `memory_limit` [memory_limit] - the ceiling of its script's heap, past which the agent is killed and `HostHooks.scriptExceededMemoryLimit` told (HTML 8.1.4.5), never the process), `destroyAgent`, `releaseNodeWrappers` (the agent runs no more script: every node wrapper's counted reference is let go and its node's slot emptied, so the host's last drain of the agent's deferred teardown queue frees the trees only wrappers held - Browser.deinit calls it after the last realm's end and before that drain; idempotent, and `destroyAgent` does it for a host that did not; the wrapper redesign's P2, a node's wrapper being its agent's and no longer its realm's; JSC, QuickJS and the test adapter keep no node wrapper and do nothing), `hasRunningScript`, `hasPendingEngineWork`, `runEngineTasks`, `nextEngineTaskDelay` (nanoseconds until queued work, zero when due, null when empty; foreign posts wake the optional retained `AgentOptions.engine_task_sink`; the host recomputes its wait bound and only the agent thread runs tasks; teardown closes posting before releasing the sink), `notifyMemoryPressure` (a page let go: `.critical`; a hint: `.moderate`), `agentRestoredFromSnapshot` (whether the agent was restored from the engine's snapshot, so its Window realms can be: a restore the adapter refused or that failed answers false, and the host makes its realms afresh - V8 keeps one read-only heap per process, so an agent asked for the snapshot while isolates made without it live is made without it), `agentHost` (the AgentOptions.host pointer the agent was made with, handed back; null once destroyed - BORROWED for the agent's life, passed to every hook, and of its creator's type only: nothing but the code that made the agent reads it), `hostStateOf` (the AgentOptions.host_state the agent was made with, handed back the same way: the embedder's state for the agent, a `HostState` - html's AgentHost for every agent a Browser or worker host makes, set together with `host` to the same AgentHost by dom.agent_hosts.agentOptions - BORROWED for the agent's life; null for an agent made without one, such as a test's with a struct of its own as `host`. What the DOM and html read when they reach an agent from a realm or a node, so they never cast `agentHost`; lane tpc, tests/v8/tpc_foreign_agent_host_test.zig; JSC, QuickJS and the test adapter make no agent and answer null), `deferredTeardownOf` (the AgentOptions.deferred_teardown queue it was made with, handed back the same way - or, made without one, the adapter's own for it: where the DOM queues a tree whose counts reached zero), `requestGarbageCollection` (testing only), `abortRunningScript` [script_abort] (HTML 8.1.4.5 "abort a running script", from any thread: a resource limit's abort "without an exception") and `resumeScripts` [script_abort] (the agent may run script again), and `requestInterrupt` [script_interrupt] (any thread: run a callback on the agent's thread at its running script's next interrupt check, or when script next runs; the callback may read `entryRealm`, call `interruptedInMicrotask` and `abortInterruptedScript` and request another interrupt, and nothing else - Blink's InspectorTaskRunner reaches a busy main thread with v8::Isolate::RequestInterrupt the same way; a request pending when the agent is destroyed is never run; BrowserHost.ScriptAbort, GH #130), `interruptedInMicrotask` [script_interrupt] (inside an interrupt: the interrupted script is a microtask - a checkpoint of one of the agent's queues runs, whose abort discards the rest of that queue: its window agent's jobs [window_agent_microtask_queues], every realm's without it; V8's MicrotaskQueue::IsRunningMicrotasks of each), `killAgent` [agent_kill] (any thread: end the agent for good, as a browser ends a content process at shutdown without waiting for its script - Gecko's first step, its hang-monitor thread's JS_RequestInterruptCallback whose callback cancels content script (ContentParent::SignalImpendingShutdownToContentJS, HangMonitorChild::InterruptCallback); Blink terminates the renderer process (ChildProcessLauncher, ForceNormalProcessTerminationSync) and WebKit's WebContent process exits from its connection's queue (WebProcess.cpp callExit), which a thread-per-Browser host cannot do without skipping its teardown - the running script and a microtask checkpoint with it aborted, and no script, callback, microtask or engine task of the agent run again, resumeScripts included; the end at a memory limit without its hook; BrowserHost.endPages, GH #161; tests/v8/idle2_kill_agent_test.zig), and `abortInterruptedScript` [script_interrupt] (inside an interrupt: abort the interrupted script and nothing after it - the abort is withdrawn when the outermost call it interrupted returns, or the checkpoint it interrupted ends, so one that lands at a script's last interrupt check never ends the next script; the host microtasks a checkpoint it ends discarded are queued again in order; V8's inspector ends Runtime.terminateExecution the same way, src/inspector/v8-debugger.cc; tests/v8/script_interrupt_test.zig) |
| Realms | `createWindowRealm`, `destroyWindowRealm` (how, as `WindowRealmEnd`: `.global_detached` - its page is gone or a navigation replaced its Window, Blink kGlobalObjectIsDetached (a frame realm a navigation replaced is detached and ends once collected or with its page); `.navigable_destroyed` - HTML "destroy a child navigable", Blink kFrameIsDetached: the global stays attached, severed from the Window), `createWorkerRealm` (HTML "run a worker" step 5: `WorkerRealmOptions.global` picks the global object, a DedicatedWorkerGlobalScope, for a shared worker a SharedWorkerGlobalScope, or - Service Workers "Setup ServiceWorkerGlobalScope" step 8.1, `.service` - a ServiceWorkerGlobalScope), `destroyWorkerRealm`, `createWorkletRealm` (HTML 11.3.1.2 "create a worklet global scope" step 3: a realm in the agent of `WorkletRealmOptions.owner` - the worklet's outside settings, its owner Window's, on its thread, as Blink's main-thread worklets run - whose global object is the `WorkletRealmOptions.global` type: a PaintWorkletGlobalScope, LayoutWorkletGlobalScope, AnimationWorkletGlobalScope or AudioWorkletGlobalScope, with no `self`), `destroyWorkletRealm` ("terminate a worklet global scope" step 5: the realm ends, its agent and owner go on; JavaScriptCore, QuickJS and the test adapter answer `error.NotSupported`), `currentRealm`, `entryRealm`, `incumbentRealm`, `functionRealm`, `installWindowOperations` (`WindowOperations`: the host's steps behind the Window's natively bound timers and animation frames; setTimeout's TimerHandler arrives converted - a Function, a TrustedScript the host recognizes through `isTrustedScript`, or a ToString-ed string - and `initializeTimer` may fail: `error.TypeError` is thrown, `error.ExceptionPending` left in flight, as HTML timer initialization step 1.4's Trusted Types check needs), `defineBuiltinFunction`, `globalBuiltinFunction` (ECMAScript CreateBuiltinFunction for a function the realm's global object is associated with - Streams' byte length and count queuing strategy size functions: made once per realm and key and kept by the global object, an edge not a root; not a constructor, no `prototype`; OWNED hold; JavaScriptCore, QuickJS: NotSupported) |
| Inspector protocol (4.2b) [inspector_protocol] | The user's ruling D3 (2026-11-21): CDP's JavaScript domains through the engine's own inspector, engine-neutral at this edge (CDP JSON in and out; Crane types for sessions and contexts). `installInspectorClient(agent, client)` (runIfWaitingForDebugger; the pause message-loop hooks - none: the engine resumes at once, holding a pause is CDP part 2; `valueSubtype` / `descriptionForValueSubtype`, optional: the host's RemoteObject subtype - "node", "array", "error", "blob", "trustedtype" - and description of a platform object, by its instance, as Blink's ThreadDebuggerCommonImpl answers V8's inspector; CDP clients make element handles only for subtype "node"), `inspectorConnect(agent, group, channel)` / `inspectorDisconnect` (a session in the host's group - CDP's tab - its responses and events to the channel as UTF-8 JSON, on the agent's thread), `inspectorSessionState(session, allocator)` / `inspectorConnectWithState(agent, group, channel, state)` (a session's domains' state - V8InspectorSession::state() - taken up again by a session in another agent, its enabled domains restored: Runtime tells executionContextsCleared and makes the group's contexts known, bindings and breakpoints set again - a CDP session on a crashed tab's new renderer, GH #420, as Chrome's DevToolsSession hands its renderer the session state cookie), `inspectorDispatch(session, message)` (every method `inspectorCanDispatch` accepts: Runtime, Debugger, Profiler, HeapProfiler - remote objects, object groups, callFunctionOn, getProperties, addBinding and bindingCalled, precise coverage, script sources, collectGarbage), `inspectorContextCreated(context)` / `inspectorContextDestroyed(realm)` / `inspectorResetGroup(agent, group)` (registration is the HOST's, at its commit - never the adapter's at a realm's making, which precedes executionContextsCleared; a registered realm is forgotten at its end), `inspectorContextId(realm)`, `inspectorRealmOfContextId(agent, id)`, `inspectorWrap(session, realm, value, group, allocator)` (a RemoteObject of the session: V8 without its generated protocol types answers it as the command line API's `$0` of the session's inspected object), `inspectorUnwrap(session, object_id)`, `inspectorConsoleMessage(realm, method, args)` (the Console Standard's Logger step: V8 calls its own console method - kept per realm - so its console delegate stores and reports Runtime.consoleAPICalled as Chrome's), `inspectorExceptionThrown(realm, exception, details)` / `inspectorExceptionRevoked` (HTML "report an exception" step 7 and unhandled rejections; `details.stack`, optional: a stack `inspectorCaptureStack(realm)` captured where it happened - an unhandled rejection's reject call, as Blink's PromiseRejectHandler captures its SourceLocation - its trace, URL, line, column and script; `inspectorReleaseStack` frees it), `inspectorStackTrace(agent, max, allocator)` (CDP's Runtime.StackTrace JSON). V8: protocol_inspector.zig; JavaScriptCore, QuickJS and the test adapter: unsupported |
| Isolated worlds (4.2a) | `createWorldRealm(main, options)` (the world realm of `main`'s Window for `options.world`, made from the snapshot like any Window realm - around the world's WindowProxy a navigation kept, if any - or the one made already; options - a name, universal access, a Content Security Policy - are recorded per world by its first realm; OWNED by `main`), `worldRealmFor(main, world)`, `worldOf(realm)` (0 for every realm that is no world realm), `mainRealmOf(realm)`, `worldInfoOf(realm)` (world, name and policy BORROWED until the realm ends, universal access, main realm), `worldRealmsOf(main, out)` (in the order made; world realms end only with `main` through `destroyWindowRealm` / `detachWindowRealm`, matching Blink's `WindowProxyManager::ClearForNavigation` / `ClearForClose` — no standalone host-only teardown), `installWorldObserver(agent, observer, host)` (the host told of each world realm made - lazily too, when code of a world reached another Window realm - and before each ends: CDP's executionContextCreated/Destroyed). V8: protocol_worlds.zig; JavaScriptCore, QuickJS and the test adapter: NotSupported, `worldOf` 0, no realm listed |
| Running script (HTML 8.1.4) | (Every classic-script operation takes a `ScriptSource`: `.utf8` text that is its own resource, a `.string` value - a timer's string handler, every code unit kept - or `.embedded` text that starts at a `SourcePosition` in its document - an inline script, whose errors and violations report the document's lines; V8: ScriptOrigin's resource line and column offsets. `compileEventHandler` compiles the body named by `EventHandlerSource.url` at its `lineno`/`colno`, with no [[ScriptOrModule]], so what a handler throws names the document while an import() in it names no referrer.) `runClassicScript`, `runClassicScriptWithOptions` (classic-script host record and muted-errors flag, copied into the script so later calls into its functions suppress HostPromiseRejectionTracker too; the convenience operation defaults false; V8 host-defined options carry the flag without a new Global or registry; `evaluation_starting`, the host's steps for "run a classic script" step 3 - Long Animation Frames "record classic script execution start time" - called once between creating the script and evaluating it, parsed or not, as Blink's V8ScriptRunner::RunCompiledScript fires probe::ExecuteScript after compilation; JSC/QuickJS NotSupported), `runClassicScriptRethrowingErrors` ("run a classic script" with rethrow errors true, importScripts()'s: the original exception left pending as thrown - its location kept, so an uncaught one is reported in the imported script; V8: TryCatch::ReThrow, as Blink's V8ScriptRunner - or, with muted errors, cleared as `MutedScriptError` for the host's NetworkError. JavaScriptCore and QuickJS: NotSupported, as runClassicScript; their error objects carry their location, so their own rethrow is the route), `evaluateClassicScript`, `evaluateClassicScriptToString`, `compileEventHandler`, `prepareToRunScript` / `cleanUpAfterRunningScript`, `runInRealm`, `runTaskInRealm`, `performMicrotaskCheckpoint` (the event loop's own points: every queue of the agent - its own, then [window_agent_microtask_queues] each window agent's, Blink's task-end order) and `queueMicrotask` (the queue of the realm current when it is queued, else the agent's own; no dropped end, so host data that must be freed goes through `queueRealmMicrotask`) and `queueAgentMicrotask` (HTML "queue a microtask" on `realm`'s agent - its window agent's queue, whichever realm is current - for steps that are the agent's: a mutation observer's notify, a custom element backup queue's processing, a timer's nesting reset; no dropped end, and the realm's end does not drop them; NotSupported in JavaScriptCore, QuickJS and the test adapter; lane mtq1, [ruling mtq1-3]), `evaluateReplScript` [repl_mode] (console input in REPL mode - Chrome DevTools' `replMode`: top-level await, a `let` or `class` declared again - in a realm's global scope; it completes asynchronously, so its outcome reaches `PromiseReactionSteps` as a promise reaction's does - `fulfilled` with the completion value, never adopted when it is a promise, `rejected` with what it threw or the rejection it awaited, `dropped` when the realm or the agent ends first; returns `.incomplete`, running no step, for input that ends before its syntax does, which is engine-neutral as an answer and per adapter as a detection - V8: the SyntaxError's own message, "Unexpected end of input" or "Unterminated template literal"; nothing of the console goes on the realm's global; JavaScriptCore, QuickJS and the test adapter: NotSupported), `extractErrorInformation`, `runningScriptLocation` (CSP 2.4.1 step 2: the agent's running script's URL - its `//# sourceURL=` for eval and Function code - and 1-based line and column, as a `ScriptLocation` whose URL the caller owns; null when no script runs. V8: StackTrace::CurrentStackTrace's top frame. JavaScriptCore and QuickJS: always null - violations carry no source location there; JSContextCreateBacktrace, public, is the JavaScriptCore route to a URL and line), `functionDefinitionLocation` (Long Animation Frames "apply source location": where a function was defined, followed through bound functions to the target as Blink's CaptureScriptSourceLocation does - the script's resource name, its muted errors flag, and when not muted the function's own name, its 0-based source position and 1-based line and column, as a `FunctionDefinitionLocation` whose strings the caller owns; null for a non-function, an inline value, or one defined in no script. V8: Function::GetBoundFunction, GetScriptOrigin, GetName, GetScriptStartPosition and GetScriptLocation. JavaScriptCore, QuickJS and the test adapter: always null) |
| Modules [module_scripts] | `parseModule` (with the module's `start`: an inline module script's `SourcePosition`, `.{}` for a fetched one), `parseJSONModule`, `createDefaultExportSyntheticModule` (ECMA-262 CreateDefaultExportSyntheticModule, for HTML "create a CSS module script"), `moduleRequests`, `linkModule`, `evaluateModule`, `finishDynamicImport`, `discardDynamicImport` (ends an import whose document was destroyed WITHOUT settling its promise: HTML "destroy a document" discards its fetch's tasks, so FinishLoadingImportedModule never runs - Blink's ScriptPromiseResolver detached at ContextDestroyed; V8: the request's context and resolver Globals are let go, no context entered), `releaseModuleRecord` |
| Callbacks (WebIDL) | `invokeCallbackFunction` (return type any), `invokeCallbackFunctionWithReturnType` (WebIDL invoke step 13: any or nullable DOMString, converted before relevant-realm and stored-incumbent cleanup; conversion throws keep their original throw site and follow exception behavior; JSC/QuickJS NotSupported), `constructCallbackFunction` (WebIDL "construct a callback function", for custom element constructors: IsConstructor false is a throw completion of a new TypeError; otherwise Construct(F, args) in F's realm with the callback context as the incumbent, the object or the throw handed back as a Completion - there is no exception behavior. A constructed platform object comes back as its wrapper. An *Instance result does not root a wrapper. An impl that holds an element's wrapper only through an Owned - a custom element constructed here, say - keeps that Owned (or another hold of its own) until the caller has the value; between the impl's return and the binding wrapping the result, [CEReactions] end() can run script and so GC. `keepPlatformObjectAlive` is counted per owner (pending activity), so a second, independent keep is safe. JavaScriptCore - JSObjectCallAsConstructor - and QuickJS - JS_CallConstructor - NotSupported until linked, as is the test adapter), `callUserObjectOperation`, `isCallable`, `isConstructor`, Each invocation takes the callback type's identifier - the raw ones and `invokeCallbackFunctionToPromise` as a parameter, the typed ones as `ReturnOptions.identifier` - and, for a callback it runs, calls HostHooks `recordTimingInfoForUserCallback` (Long Animation Frames 4.1) with the callback's associated realm, the identifier and the function about to run (a callback interface's X, once resolved: the integrator's ruling R2, Blink's CallbackInvokeHelper). `keepCallbackFunction` / `keepCallbackInterface` (a borrowed callback value kept as a CallbackFunction / CallbackInterface of the caller's own, its context the incumbent realm now; at most once and only during the call: V8 moves the binding's Global into the kept one - no new handle - and realm-tags it, so the borrowed value then refers to nothing; JavaScriptCore, QuickJS and the test adapter keep an undefined value). All three invocations refuse a callback whose associated realm's global is a Window whose associated Document is not fully active - a realm destroyWindowRealm detached: a navigation replaced its document, or its navigable was destroyed: OperationFailed, with nothing called, thrown or reported (DOM inner invoke step 8 for a listener; Blink IsCallbackFunctionRunnable and Gecko CallbackObject::CallSetup refuse every such callback). JavaScriptCore and QuickJS must refuse the same callbacks once linked. A call the host's abort ended - the call, a user object's Get of its operation, the return value's conversion - or one a killed agent refuses is `ScriptAborted`, never OperationFailed, with nothing thrown or reported (GitHub #612; V8: the catching call's TryCatch cannot continue). JavaScriptCore and QuickJS cannot abort yet ([script_abort] and [agent_kill] unsupported) and so never answer it; linked, JavaScriptCore knows the termination its own execution time limit callback asked, and QuickJS reads JS_IsUncatchableError on what its interrupt handler threw |
| ECMAScript values | `getProperty`, `setProperty`, `defineOwnProperty`, `hasProperty`, `hasOwnProperty` (ECMAScript HasOwnProperty; a Proxy trap's throw surfaces as ExceptionPending), `enumerableOwnPropertyKeys` (ECMAScript EnumerableOwnProperties(O, key): own enumerable String keys in [[OwnPropertyKeys]] order, OWNED by the caller's allocator; no property is Got and no Symbol key is asked [[GetOwnProperty]]; a Proxy trap's throw surfaces as ExceptionPending; Web Animations' keyframe-like objects; NotSupported in JavaScriptCore, QuickJS and the test adapter), `typeOf`, `thisTimeValue` (a Date's [[DateValue]] or null; never runs script), `isArrayExoticObject` (not IsArray: a Proxy of an array is not one), `objectKind` (WebDriver BiDi "serialize as a remote value" step 6: the first of IsArray - through proxies, a revoked one being `proxy` (w3c/webdriver-bidi#1238) - [[RegExpMatcher]], [[DateValue]], [[MapData]], [[SetData]], [[WeakMapData]], [[WeakSetData]], [[GeneratorState]]/[[AsyncGeneratorState]], [[ErrorData]] (a DOMException's too, whatwg/webidl#1421), Proxy (one script made: V8's legacy platform object proxies are platform objects, `other`), IsPromise, [[TypedArrayName]], [[ArrayBufferData]] (shared too), else `other`; never runs script; V8: one crossing, `v8_Value_ObjectKind`, over Value::Is*; `other` in JavaScriptCore, QuickJS and the test adapter), `collectionEntries` (a Map's [[MapData]] as key, value, ... or a Set's [[SetData]] as a new Array, OWNED - CreateMapIterator / CreateSetIterator read without the page's iterator methods; V8 Map::AsArray / Set::AsArray; TypeError for anything else; NotSupported in JavaScriptCore, QuickJS and the test adapter), `createDate` (TimeClip),  `sameValue`, `toBoolean`, `retainValue`, `releaseValue`, `throwValue`, `completionOf`, `withPendingExceptionSetAside(agent, steps, data)` (for HTML [CEReactions]: the bracket's end runs the popped queue's reactions as `steps` with the exception the member left pending set aside, and the same value is pending again after - agent-scoped, so no realm and no exception value crosses the seam; steps must leave nothing pending, and what they do leave is cleared. V8 sets aside what the innermost binding catch scope holds - the binding dispatches every member a generated interface lists in `ce_reactions` in one, as Blink's CEReactionsScope holds a v8::TryCatch - and makes it pending again inside that scope; one pending outside a scope, a [CEReactions] member reached from Zig, is NotSupported and the steps do not run: it stays pending, and end moves the queue's elements to the backup element queue instead; ExceptionPending while terminating. JavaScriptCore and QuickJS: no engine linked, nothing is pending, the steps run - linked, JSC stashes and restores its adapter's pending slot and QuickJS uses JS_GetException / JS_Throw; the test adapter runs the steps), `parseJsonToValue`, `parseJsonInNewGlobal` (ECMAScript JSON.parse "in the context of a new global object", WebCrypto "parse a JWK": a new global's intrinsics, so the caller's prototypes do not show through; a SyntaxError is the caller's; NotSupported in QuickJS and the test adapter), `serializeJsonToBytes`, `matchesPatternAttribute(realm, pattern, value)` (HTML 4.10.5.3.6, an input's pattern attribute: RegExpCreate(pattern, "v") - a throw is InvalidPattern, no constraint - then RegExpCreate("^(?:" + pattern + ")$", "v") and RegExpBuiltinExec(value) != null; built-in intrinsics only, nothing the page can reach retained, no script, callable from native code with no microtask checkpoint. V8 matches in a utility context of the agent's own, made on first use, with a bounded cache of compiled patterns (64 entries, shared with regExpCreateCheck), both released when the agent ends (Blink's ScriptRegexp context and HTMLInputElement's cached ScriptRegexp): its RegExp::Exec is RegExpExec, which looks `exec` up on the object, so in the page's realm a replaced RegExp.prototype.exec would run, and the page's legacy RegExp statics would see the value. NotSupported in JavaScriptCore, QuickJS and the test adapter), `regExpCreateCheck(realm, pattern, ignore_case)` (ECMAScript RegExpCreate(pattern, "v", or "vi" when ignore_case), for its completion: a throw is InvalidPattern, and the object is not returned - URLPattern's "compile a component" step 6, a TypeError there. WTF-8 pattern; built-in intrinsics only, nothing the page can reach made or retained, no script, no microtask checkpoint, nothing pending; only the realm's agent is used, so a realm retired since (a detached frame's) still answers. V8 compiles in matchesPatternAttribute's per-agent utility context, with Blink's ScriptRegexp backtrack limit (1,000,000), and keeps the regexp in the same bounded cache (64 entries, keyed by pattern and flags), released when the agent ends; a terminating agent is NotSupported. NotSupported in JavaScriptCore (no engine linked yet: JSObjectMakeRegExp in a context of the adapter's own when it is), QuickJS and the test adapter), `regExpBuiltinExecCaptures(realm, pattern, ignore_case, input, allocator)` (ECMAScript RegExpBuiltinExec(R, input) for R = RegExpCreate(pattern, "v" or "vi") with lastIndex 0 - not anchored unless the pattern anchors itself: null for no match, else the result's elements 0..n OWNED (`allocator`, the slice and each string), null for an undefined group, distinct from ""; WTF-8 in and out; InvalidPattern when RegExpCreate throws. URLPattern's "match" steps 14-21 and "protocol component matches a special scheme". The same intrinsics-only, no-script, agent-only rules as regExpCreateCheck: V8 matches in the utility context, whose own %RegExp.prototype.exec% RegExp::Exec finds, so a page's replaced exec, lastIndex or Symbol.match is never reached and the page's legacy RegExp statics do not see the input. A match past the backtrack limit is no match, not an error, as Blink's URLPattern answers it; so is a terminating agent's. NotSupported where regExpCreateCheck is), `parseTextAsScript(agent, source_text)` (ECMAScript ParseText(sourceText, Script) for its answer: true for a Parse Node, false for a list of errors, early errors included - Fetch's opaque-response-safelist check, step 15, "determine if response is JavaScript and not JSON" (whatwg/fetch#1755, GH #569, [ruling orb1-1]). UTF-8 (WTF-8) text; nothing evaluated, nothing the page can reach made or retained (the SyntaxError neither), no script, no microtask checkpoint, nothing pending; only the agent is used - no realm of it need exist - so the agent's event loop calls it from its network step. V8 compiles it with ScriptCompiler::CompileUnboundScript in the regexp operations' per-agent utility context, under a TryCatch, and lets the script go (Gecko parses ORB's bodies with no realm of the page's too: JSValidatorChild::ShouldAllowJS); a terminating agent is NotSupported. NotSupported in JavaScriptCore (no engine linked yet: JSCheckScriptSyntax in a context of the adapter's own when it is), QuickJS (JS_Eval with JS_EVAL_FLAG_COMPILE_ONLY when implemented) and the test adapter; fetch then allows the response, its stated fallback), `scriptStreamBegin(agent)`, `scriptStreamPush(stream, utf8)`, `scriptStreamEnd(stream)`, `scriptStreamState(stream)`, `scriptStreamFinish(agent, stream, source_text)`, `scriptStreamRelease(agent, stream)` (the same ParseText on a text that arrives in pieces - step 15 over a body still arriving, [rulings orb1-17, orb1-18]; the whole-body parse never answers a body that never ends, web-platform-tests/wpt#66863. `ScriptStream` is OWNED from begin to release; state is `parsing`, `rejected` (the parser stopped before the text's end: a list of errors the whole text has too - final) or `ended` (finish answers, given exactly the text pushed). Every operation on the agent's thread; none blocks. V8 runs ScriptCompiler::StartStreaming's task on a platform thread of the adapter's own, its GetMoreData waiting on the stream's queue inside V8's parked region (Parser::ParseOnBackground), as Blink's ScriptStreamer runs it; finish is ScriptCompiler::Compile of the streamed source in the utility context. At most four parses in the process (a fifth begin is Busy); a release while the parse runs ends its input at once and the agent joins and frees it on its turn (runEngineTasks); the agent's end ends and waits for every parse first - 200 slices of 5 ms at most, a full collection between slices because a background V8 thread asking for a collection waits for the isolate's thread - and a stream its owner holds past that is a rejected shell its release frees. NotSupported in JavaScriptCore, QuickJS and the test adapter: fetch parses the whole body at its end) |
| WebIDL: ES to IDL | `convertToDOMString`, `convertToUSVString`, `convertToUnrestrictedDouble`, `convertToPlatformObject`, `convertToSequence*`, `convertToRecordOfStrings`, `getCopyOfBufferSourceBytes` (BufferSource, not [AllowShared]: a SharedArrayBuffer is null, a view over one a TypeError), `getCopyOfAllowSharedBufferSourceBytes` (AllowSharedBufferSource: an ArrayBuffer, a SharedArrayBuffer or a view over either), `borrowBufferSourceBytes` (the same bytes read in place, BORROWED until script next runs or the buffer is detached - a non-shared buffer only, null for a SharedArrayBuffer or a view over one; for an algorithm whose copy no script could observe, as Blink's DOMArrayPiece; TextDecoder.decode), `iterate`, `getIterator`, `iteratorNext`, `iteratorReturn`, `iteratorResult`, `releaseIteratorRecord`, `keepIteratorRecordTraced` / `traceIteratorRecord` (lane leak2: an owner - ReadableStream.from's controller - keeps [[Iterator]] and [[NextMethod]] traced, never as roots; an operation on a record a collection emptied fails OperationFailed; JSC, QuickJS and the test adapter answer NotSupported) |
| WebIDL: IDL to ES | `createSequenceOfValues`, `createSequenceOfPlatformObjects`, `createDictionaryObject`, `createObservableArray` (its element type, and the owner's set/delete-an-indexed-value and changed hooks), `observableArrayItems`, `replaceObservableArrayItems`, `createFrozenArray`, `createAsyncIterator` |
| Exceptions | `createSimpleException`, `createDOMException` |
| Promises | `createPromise`, `resolvePromise`, `rejectPromise`, `releasePromiseCapability`, `createResolvedPromise`, `createRejectedPromise`, `promiseResolve` (ECMAScript PromiseResolve(%Promise%, x) in the realm: x itself when IsPromise(x) and its "constructor" is the realm's %Promise%, so reactions to it take no extra ticks, else a new promise resolved with x; `.throw` when that Get throws; for a promise script returned that the browsers keep as it is - the navigation API's intercept() handlers; JSC, QuickJS and the test adapter answer NotSupported), `reactToPromise` (`fulfilled` and `rejected` run as HTML's HostEnqueuePromiseJob runs a job - between "prepare to run script" and "clean up after running script" with the reaction's realm, so nothing they call checkpoints on its own; for each call that succeeded, exactly ONE of the steps' `fulfilled`, `rejected` and `dropped` runs, once: `dropped` when the reaction ends without a step - the promise settled the way no step is given for, or the engine dropped it pending: its realm ended (before the realm's objects are torn down), the collector took the promise with it, or the agent ended; it frees the host's data, never runs script and never runs inside a collection; on an ended realm the call fails and the data stays the caller's), `queueRealmMicrotask` (HTML "queue a microtask" whose steps belong to a realm, with the same exactly-once terminal contract: `fulfilled` at the agent's next checkpoint, FIFO with every other microtask, or `dropped` - at the realm's end (before its objects are torn down; an agent's realms end before it), or after the collector takes a job whose queue was discarded (a terminated checkpoint), on the agent's thread and never inside a collection. No checkpoint runs inside the call: V8 suppresses automatic checkpoints around creating the fulfilled promise and registering its reaction. New code that hands the engine host data with a microtask uses this, not `queueMicrotask`: `queueMicrotask` has NO dropped end, and its data leaks when its microtask never runs. JSC and QuickJS currently answer NotSupported), `markPromiseAsHandled`, `promiseIsHandled` [promise_rejection_tracking]; `capabilityPromise` (the capability's promise, BORROWED, null once the collector took it), `keepPromiseCapabilityTraced` / `tracePromiseCapability` / `keepPromiseCapabilityStrong` (lane leak2, ruling leak2-2: an owner keeps a pending capability as a traced member - Blink's ScriptPromiseResolverBase::Trace of resolver_ - its trace_held_nodes hook tracing it, never a root; one that leaves the owner's traced set before it settles is made strong first, since a hold no trace stamped is emptied by the next full collection even while script holds the promise; OOM or NotSupported leaves it strong; JSC, QuickJS and the test adapter answer NotSupported) |
| Buffers | `createArrayBuffer`, `allocateArrayBuffer`, `createArrayBufferView`, `describeArrayBufferView`, `writeIntoArrayBufferView`, `borrowArrayBufferBytes`, `isDetachedBuffer`, `canTransferArrayBuffer`, `transferArrayBuffer`, `getViewedArrayBuffer` |
| HTML Location objects [cross_origin_objects] | `createLocationObject(realm, ordinary_target)` borrows the ordinary platform target and returns the owned identity with HTML's exotic internal methods. V8 emulates those methods using a Proxy installed before wrapper-cache insertion; trap functions use the caller's current realm and recheck origin each time. Native target access checks still handle ordinary property operations. Same-origin default members remain non-configurable, matching C/F/S. WindowProxy still uses V8's native global proxy, whose public API cannot emulate every HTML internal method; this capability is therefore `.emulated`, not complete native support. Unsupported adapters return NotSupported. |
| Structured serialization | `structuredSerializeForStorage`, `structuredSerializeForStorageWithAttachments`, `structuredDeserialize`, `structuredSerializeWithTransfer`, `structuredDeserializeWithTransfer` (given the transferred platform objects as their transfer-receiving steps made them, in transfer-list order, BORROWED: a transfer-list object the value refers to is serialized as a reference to its data holder - StructuredSerializeWithTransfer step 2.4's `memory` - and deserialized as its counterpart, step 3.5; a reference past the list is a DataCloneError; a transferred resizable ArrayBuffer keeps its maxByteLength). A platform object whose PRIMARY interface is [Serializable] and has steps (its generated interface's `serializable_steps`, by identifier) is written as the identifier, the engine-neutral `SerializationRecord` its serialization steps fill (forStorage true only for ...ForStorage) and its sub-serializations - serialized with the same memory as the rest of the value - and read back as a new instance in the target realm set up by its deserialization steps (`DeserializationRecord`); any other platform object throws DataCloneError. Platform records are bytes that cross agents, threads and IndexedDB, with one exception: a serialization that carries a `SerializedAttachments` sidecar (`SerializedWithTransfer.attachments`, `SerializedForStorage.attachments`: OWNED, one reference, null when nothing was attached) lets a step put an engine-neutral handle there and write only its index - a file-backed Blob or File its retained `file.BlobData`, so cloning it reads no file - and such a record deserializes only with that sidecar (`StructuredDeserializeOptions.attachments`, BORROWED; a step that keeps a handle retains it; a missing one is a DataCloneError). The sidecar is atomically refcounted Zig, no isolate state: it moves with a message to another thread and is released there. `structuredSerializeForStorageWithAttachments` is StructuredSerializeForStorage (forStorage true: SharedArrayBuffer and WebAssembly.Module throw DataCloneError at once) with that sidecar, for IndexedDB's synchronous "clone a value" (IDB 5.11 step 3), whose record storage (IDB 6.1 step 4, dom/indexeddb.zig) reads the handles' bytes, and for every serialized value that stays in the process - session history and navigation API state (a `joint_history.SerializedState.attached`, whose entry and every copy hold a reference: an entry keeps its Files after its document is gone, ruling blobsync1-1), Notification data (ruling blobsync1-2), User Timing's detail and the V8 adapter's clone across worlds (lane blobsync1; the browsers keep a file-backed Blob as a handle in each); the plain `structuredSerializeForStorage` has no sidecar, so a file-backed Blob's bytes are read into its record and a failed read is the steps' DataCloneError (lane blobsrc2, ruling blobsrc2-1) - the form for a record that holds its own bytes, IndexedDB's record storage. SharedArrayBuffer and growable shared buffers use an optional owned `SharedMemory` sidecar in `SerializedWithTransfer`, with thread-safe `retainSharedMemory` / `releaseSharedMemory`; it holds backing stores independently of either isolate, never V8 Globals. `structuredDeserializeWithOptions` borrows it with transferred buffers/objects and returns an owned value. `HostHooks.crossOriginIsolatedCapability` must allow both serialization and reception, and the agent-cluster keys must match; absent isolation, a mismatched cluster and storage serialization throw DataCloneError. MessagePort, Window, workers, streams and BroadcastChannel move or retain that ownership through delivery and drop. Byte-only deserialization cannot recover shared memory. A WebAssembly.Module (WebAssembly Web API section 3) is its wire bytes and its realm's agent cluster (`HostHooks.agentClusterOf`); forStorage throws DataCloneError, and the deserialization checks the cluster, runs HostEnsureCanCompileWasmBytes and compiles the bytes in the target realm. V8: the ValueSerializer/ValueDeserializer delegates' WriteHostObject/ReadHostObject (serializable_objects.zig), a transferred platform object as record format 2 (its index), and GetWasmModuleTransferId/GetWasmModuleFromId with the bytes - and the transferred buffers' shapes - in an envelope of the adapter's in front of V8's payload (V8's NativeModuleCache shares the compiled code; compile options are not carried); JavaScriptCore's walker would call the same steps |
| WebAssembly Web API 2 [webassembly_streaming] | `appendWebAssemblyResponseBytes`, `finishWebAssemblyResponse` (with the response's URL, the module's: a wasm frame in a stack names it), `abortWebAssemblyResponse` (with a reason, the call's promise rejects with it; with none it is never settled) - the host's side of a `WebAssemblyResponseCompilation` its hook was handed, ended exactly once by finish or abort; one the host has not ended is ended unsettled by the engine when the realm it was handed in ends, and its record freed when the agent ends. V8: protocol_webassembly.zig over WasmStreaming (OnBytesReceived, SetUrl, Finish, Abort), the design of Blink's v8_wasm_response_extensions.cc; JavaScriptCore, QuickJS and the test adapter: unsupported |
| Platform objects (engine concerns) | `hasWrapper` (a wrapper in ANY world - the relevant realm's or an isolated world's: "has script seen it" asks every world, so a caller that frees an instance it finds unwrapped never frees one only a world's wrapper reaches; a caller that needs the relevant realm's own wrapper makes it with `retainValue`; JavaScriptCore and QuickJS have no worlds and answer for the relevant realm - main's ruling 2026-11-23, lane rc8), `deferTeardowns` / `resumeTeardowns` (through the `holdTeardowns` helper's `TeardownHold.release`: a collected instance's teardown waits until the outermost hold ends, while collections still run; COUNTED, never across script - Debug builds panic in the adapter's script-running operations inside one, Blink's ScriptForbiddenScope - and never while the collector runs; JavaScriptCore, QuickJS and the test adapter tear nothing down from a collection and do nothing), `keepPlatformObjectAlive` / `releasePlatformObject` (pending activity - Blink's HasPendingActivity: a root while it lasts; COUNTED - each keep ended by its own release, WebKit's `m_pendingActivityInstanceCount` - so independent owners never end each other's keep, and a release with no keep left changes nothing and is reported in Debug), `platformObjectDestroyed`, `traceChild` / `forgetTracedChild` (an owner keeps a child as `TracedSlot`, a member name: the child's wrapper lives exactly as long as the owner's - Blink's `Trace` of a `Member<>`; V8 draws it as a private property on the owner's wrapper, a Window's on its global object; an edge, never a root, so a pair that keep each other still go together. It never makes the OWNER's wrapper: an owner script has not seen holds the child strongly until its wrapper is made - the edge is drawn on it then - and ends that hold with `forgetTracedChild` in its teardown if it is freed unwrapped. An owner an isolated world wrapped is no such owner: its relevant realm's wrapper is made for the edge, and every world's wrapper of the object keeps that wrapper and is kept by it - a node's through the walk, any other's by two private links drawn at the wrap and cut at the world realm's end - so a world's expandos and the object's edges live as long as the object, as Blink's DOMDataStore keeps every world's wrapper (lane worlds2, GitHub #108, #109). It DOES make the child's wrapper, and from then on the collector frees the child with that wrapper unless something else owns it natively - a node's tree, a live template's contents (`dom.template_contents.ownedByLiveTemplate`): never trace to a child only native code holds, such as a template from its content, which made the template collectable and let a constructor's receiver replace its wrapper (PR-M1). A constructed instance that its construction already wrapped keeps that wrapper as the construction's result - the adapter never replaces a live wrapper - so the edges drawn on it stay), `traceValue` / `tracedValue` (the same edge for a JavaScript VALUE an owner keeps for script - a CustomEvent's detail, a FileReader's result, a NavigateEvent's info: Blink's `TraceWrapperV8Reference`; any value, a primitive too, in `traceChild`'s slot namespace, read back as an `Owned` the caller releases - null when there is none - and ended with `forgetTracedChild`. JavaScriptCore would use a private-symbol property on the owner's object; the JSC, QuickJS and test adapters keep nothing and read null), `TracedHold` / `TracedValueHold` / `keepCallbackInterfaceTraced` / `keepCallbackFunctionTraced` / `keepValueTraced` / `keepValueTracedFor` / `noteUnwrappedTracedOwner` / `forgetUnwrappedTracedOwner` / `traceHeld` / `traceWrapperOf` (refcount step 8 + lane rc9, decision D7, the trace-time design of 2026-11-23: an owner's hold of a JavaScript value or callback it keeps for script - an EventTarget's listeners' callbacks and event handlers' functions, an observer's callback, an event's data/ports/source/state/promise/reason, a NodeIterator/TreeWalker filter, an ImageData's data, a WindowClient's ancestorOrigins, an XSLTProcessor's parameters, a CustomElementRegistry's definitions' constructor and lifecycle callbacks - TRACED at collection time from its owner, never a root: the owner type's VTable.trace_held_nodes hook calls `traceHeld` for each from the owner's holder anchor (any world's wrapper of it) or, for a node, from the walk where it visits the node, and `traceWrapperOf` keeps a platform object the owner holds (a node's registered MutationObservers); for an owner with no wrapper yet - a Zig-made event before dispatch, a constructor before its wrapper is cached, a deserialized object - `noteUnwrappedTracedOwner` registers it on its realm's WrapperCache so `NodeWrapperRegistry::Trace` invokes its `VTable.trace_held_nodes` hook across full collections until first wrap (in any world), when the registration ends and the wrapper's anchor takes over (`forgetUnwrappedTracedOwner` ends it on unwrapped teardown); a registration that cannot be recorded (out of memory) is `error.OutOfMemory` from `noteUnwrappedTracedOwner`, and `keepValueTracedFor` then releases the hold it made and fails - a hold nothing traces would read empty after the next full collection (lane rc10; it was swallowed); inline primitives in `TracedValueHold` allocate no engine handle; the collector takes a value nothing traced and the hold then reads empty. Made from a binding's borrowed callback value (`keepTraced`), released exactly once on the agent's thread; `value` is BORROWED, for reading. Adding or removing a listener makes no engine call but the hold's own. Blink: TraceWrapperV8Reference traced from the EventTarget (EventTarget::Trace -> EventListenerMap); WebKit: JSEventListener's `JSC::Weak` marked from the target's wrapper. V8: a default (not droppable) TracedReference<Value> in a 16-byte cell of the agent's HOLD SLAB, whose address is the hold's handle - a root in a scavenge, no root in a full collection. V8 15.7 reports a traced reference's death in a full collection to nobody (TracedHandles::ResetDeadNodes frees the unmarked node and leaves the reference naming it; EmbedderRootsHandler is asked only in scavenges; v8-traced-handle.h: "The embedder needs to ensure that the handle is not accessed once the V8 object has been reclaimed"), so the adapter records it, as the wrapper cache does for wrappers: `traceHeld` traces the reference and stamps the cell with the collection's number, in one function and only inside that collection's atomic pause (a Debug build fails loudly elsewhere), and the slab's weak processing in the same pause writes every unstamped reference empty, raw (the sweep is registered by a cppgc object of the slab's own, `HoldSweeper`, which the isolate's record roots from the first hold on - not by the node anchors' registry, which exists only once a node is wrapped: an isolate with holds and no wrapped node must sweep too) - a hold that reads non-empty was traced in the last full collection or made since, and the release of one the collector took frees nothing of V8's. TEARDOWN ORDER: the slab is the agent's; at the agent's end, while the isolate lives (v8_Isolate_Dispose, before Isolate::Dispose), every cell's reference is reset and the slab is cut from the isolate; a hold its owner releases after that reads empty and only gives its cell back, with no engine call, and the slab's memory outlives its last cell (freed at the agent's end when no cell is in use, else by the last release). A node that keeps traced values keeps its wrapper through young-generation collections - `keepWrapperInYoungCollections(instance)` (widened from the node-only `keepNodeWrapperInYoungCollections` by lane worlds2, GitHub #112), called once per node by dom.wrapper_tracing.noteNodeHoldsValues: the walk visits held subtrees only, so a node whose unmodified wrapper a scavenge dropped would not be reached and the next full collection would take its listeners while script can still reach the node through its tree. V8: the node's slot becomes a default TracedReference instead of a droppable one (a root in a scavenge, no root in a full collection), decided where the node is marked if it has a wrapper and where the wrapper is made if not (the adapter's wrap asks runtime.lifetime's `keeps_values` hook, dom.refcount.wrapperKeepsValues) - nothing is written on the wrapper and an unwrapped node costs nothing (the first build's private-property mark waited in a strong handle for every unwrapped node: 32 bytes of V8's handles per node removed under a subtree MutationObserver). EVERY world's wrapper of the node is kept so: an isolated world's wrapper of a node is a droppable reference in that world's wrapper cache record and may be the node's only hold (a node only a world wrapped), so the mark re-makes each world's record's reference too and a world's later wrap asks the same hook (the first build's property mark was on the main world's wrapper only). The same operation keeps any other platform object's wrapper that only the walk of a FULL collection reaches: a MutationObserver a node's registered observer list holds (engine.traceWrapperOf), whose unmodified wrapper - a droppable traced reference in its cache record - a scavenge dropped, freeing the observer its wrapper owned while the node still listed it; MutationObserver keeps it while a node lists it - `keepWrapperInYoungCollections(observer, true)` at a registration, `false` once its node list and transient node set are both empty (disconnect(), a node it observed going away, the notify step taking its transient registrations off) - and every record of its wrapper, in its own realm's cache and each world's, is made a default TracedReference, or droppable again (a weak-handle record V8 never drops in a scavenge needs nothing); a keep that outlived disconnect() held every dropped observer through every scavenge until a full collection (perf_bench observers.mutation-construct, 4.3 times its base's peak memory). A node's keep is never ended (its callers pass true only). The other adapters drop no wrapper in a young collection: nothing. JavaScriptCore and QuickJS trace no values and fall back to a strong hold, kept until released, as before refcount step 8) |
| Edges and keeps that can fail (lane traceerr1; rulings traceerr1-1, -2, -3) | `traceChildChecked`, `traceValueChecked`, `keepPlatformObjectAliveChecked` return `Error!void`: `error.OutOfMemory` when Crane's OWN bookkeeping could not take the edge or the keep - the child's wrapper cache record and its map entry, the strong hold an owner script has not seen keeps its child in, the table of keeps taken before a wrapper (or a node's keep table). On error nothing changed: no edge drawn or waiting, the slot keeps what it kept, an unwrapped child is still unwrapped and unmarked, no keep was taken - the owner frees what it made (runtime.gc.releaseOwned), releases nothing, and fails its step. OOM POLICY (ruling traceerr1-2): Crane's own bookkeeping fails as an error, because Crane runs isolated Browsers in one process and its out-of-memory sweeps (tests/html/*_oom_test.zig) fail every Browser allocation in turn; V8's and cppgc's heaps (the wrapper object, its anchor, every handle) end the process on exhaustion, as in the browsers (V8 heap.cc FatalProcessOutOfMemory, cppgc object-allocator.cc `oom_handler_`; Blink's DOMDataStore::SetWrapper and WebKit's cacheWrapper have no failure path). The void `traceChild`, `traceValue` and `keepPlatformObjectAlive` are helpers over the checked operations that drop the failure: DEBT, every call site left classified leak-shape in tools/traced_edges_baseline.txt (`zig build lint-traced-edges`, part of `zig build test`; a use-after-free-shape site - a child wrapped or reachable with no edge - is never recorded there); when none is left the helpers go and the checked operations take their names (ruling traceerr1-3). |
| Weak holds (engine concerns; lane rejprom1, rulings rejprom1-1 and rejprom1-2) | `WeakHold` / `keepValueWeak` / `weakHoldValue` / `weakHoldIs` / `weakHoldIsEmpty` / `releaseWeakHold` (an owner's hold of a value that NEVER keeps it alive - HTML's "outstanding rejected promises weak set", which "must not create strong references to any of its members" (8.1.4.7): the collector takes the value when nothing else reaches it and the hold reads empty from then on; nothing runs when it does, the owner reads emptiness when it needs it. A value the collector never takes - undefined, null, a boolean, a number - is kept by value; a platform object is held as its wrapper in its relevant realm; a host `.string` is a TypeError. `weakHoldValue` gives a STRONG `Owned` (null once collected), `weakHoldIs` is SameValue made without a strong handle. OWNED: released exactly once, on the agent's thread while the agent lives, never inside a collection. Blink: RejectedPromises::Message's promise and exception made weak (MakePromiseWeak, rejected_promises.cc); WebKit: JSC::Weak in a JSC::WeakGCMap (RejectedPromiseTracker.h). V8: a heap cell holding a v8::Global made weak with NO callback - a phantom handle, which V8 resets in the collection that finds its value dead, so no Crane code runs in its first pass - counted on its agent's record (`v8_Debug_LiveWeakHolds`), never with the live-handle counters. JavaScriptCore: a JSManagedValue with no owner (the public Objective-C API: weak, nil once collected). The JavaScriptCore, QuickJS and test adapters answer NotSupported: html.rejected_promises, their one user, runs only with `promise_rejection_tracking`), `identityHash` (an object's identity hash, the same for its whole life, moved by a collection or not, for a host table keyed by identity - one probe, confirmed with `sameValue` or `weakHoldIs`; a value that is not an object is a TypeError. V8: Object::GetIdentityHash; JavaScriptCore and QuickJS would read their non-moving cell's address; those adapters and the test adapter answer NotSupported today. Its user: the outstanding rejected promises weak set, keyed by promise as WebKit's map and Gecko's promise-ID table are, with no bound - the user's ruling rejprom1-2, Firefox's and Safari's, not Chrome's 1,000 per agent) |
| Opaque roots (refcount design 2.2) | `joinOpaqueRoot(member, parent)` (`member`, a wrapped node just inserted under `parent` as a subtree's root, now shares its opaque root with `parent`'s tree - WebKit's JSNodeOwner::isReachableFromOpaqueRoots, the root node as the opaque root: any reachable wrapper of the tree keeps every wrapper of it), `leaveOpaqueRoot(member, old_parent)` (`member` left `old_parent`'s tree and is its own opaque root), `keepOpaqueRoot(owner, member, slot)` (a holder's wrapper keeps a node's opaque root, for wrapper identity only - WebKit's `ChildListRecord::visitNodesInGCThread` -> `addWebCoreOpaqueRoot`; ended by `forgetTracedChild`; a member that is not a node is kept as `traceChild` keeps it, on every engine). The host calls them for nodes only while `wrapper_tracing` is `.emulated` (dom.mutation, dom.node_holds `MemberHold`), and makes no wrapper for them. V8 traces natively since the wrapper redesign's P7: its join and leave do nothing, and its keep empties the slot for a node (the holder's own trace, `VTable.trace_held_nodes`, keeps it). JavaScriptCore is designed to keep the edges in a per-realm WeakMap of edge records (decision D5) - no node is wrapped there yet, so it, QuickJS and the test adapter do nothing |
| Wrapper tracing (the wrapper redesign's P5, design 3.2-3.3 and 4.4) | `traceNodeWrapper(tracer, slot)` (inside runtime.lifetime's `traceTree` hook only: the engine keeps the slot's wrapper as reachable as the one it is marking - V8: the visitor traces the slot's TracedReference, Blink's ScriptWrappable::Trace of `wrapper_`; WebKit: `visitor.append`; no allocation, no other operation), `traceVisitOnce(tracer, key)` (true the first time a tree's root is offered in this collection's marking - the walk's dedupe; WebKit's `addOpaqueRoot` / `containsOpaqueRoot`; true on engines with no wrapper tracing). The walk itself is the host's (dom.wrapper_tracing, installed by dom.refcount as runtime.lifetime's `traceTree` beside `acquire`/`release`/`slotOf`/`targetOfSlot`): a node keeps every wrapper of its host-including tree and of its node document's tree, visiting held subtrees only (`subtree_holds`), read-only and allocation-free. HOLDERS (P6, design 3.2 (d) and 4.4): a type whose instances hold nodes for script declares `traceHeldNodes(instance, tracer)` on an InternalState, which buildVTable puts in `VTable.trace_held_nodes` (runtime.lifetime.heldNodesOf, by reflection on the generated State); the adapter calls it while it marks the holder's wrapper - V8: a `HolderAnchor` (tag 258) behind the wrapper's CppHeap pointer, traced in the atomic pause under the node anchors' rule - and the walk calls it for a node that holds nodes where it visits one (`NodeBase.traces_held`: a Document's parsers, top layer and autofocus candidates, a dialog's saved focus). It names each held node to the walk (`dom.wrapper_tracing.traceHeld`) and makes no wrapper - Blink's holders' `Trace` of their `Member<Node>`s; WebKit's `visitNodesInGCThread`. JavaScriptCore, QuickJS and the test adapter: empty |
| Diagnostics (tools only) | `heapStatistics`, `writeHeapSnapshot`, `diagnosticCounters` (V8's include `full_gc_count`, `full_gc_pause_max_us` and `full_gc_pause_p95_us`: the current agent's full collections, the longest pause and the 95th percentile of the last 1,024 - a pause being V8's GC prologue to its epilogue for a mark-compact, which brackets the atomic pause; the wrapper redesign's baseline, P0) |

### Host hooks

The host's side of the ECMAScript host hooks is a `HostHooks` value, installed
per agent by `createAgent` and nowhere else: `loadImportedModule`
(HostLoadImportedModule for `import()`, finished with `finishDynamicImport`,
or ended unsettled with `discardDynamicImport` when its document is destroyed;
an `import()` whose attributes name a key other than "type" never reaches
it - HTML's HostGetSupportedImportAttributes is « "type" », so the engine
rejects it with a TypeError, as Blink's HostImportModuleDynamically does,
and a static import's is parseModule's SyntaxError),
`importMetaUrl` (HostGetImportMetaProperties steps 1-3, import.meta.url),
`importMetaResolve` (its steps 4-6: the engine makes the builtin
`import.meta.resolve` beside `url`, does its ToString, and asks the host to
resolve a module specifier given the module's realm and base URL - null is
the TypeError), `promiseRejectionTracker` (HostPromiseRejectionTracker, with
the rejection reason) and `afterMicrotaskCheckpoint` (HTML "notify about
rejected promises"), and [code_generation_checks] `ensureCanCompileStrings`
(HostEnsureCanCompileStrings: eval and the Function constructors, told the
`StringCompilation` - compilation type, codeString, whether every argument
is code-like - and answering allowed or blocked, blocked being the EvalError
the engine throws), `getCodeForEval` (HostGetCodeForEval: a TrustedScript
argument's code) and `ensureCanCompileWasmBytes`
(HostEnsureCanCompileWasmBytes: false is a WebAssembly.CompileError), and
[html_constructor] `htmlConstructor` (HTML 3.2.3 "HTML element constructors"
for an [HTMLConstructor] interface, its generated `Meta.html_constructor`: the
engine does step 1; the host's `resolve` steps 2-8, given the current realm,
NewTarget BORROWED and the active function's interface, answering an opaque
`HTMLConstructorResolution` (its registry and definition); the host's `finish`
step 9 or steps 12, 13 and 15, answering `HTMLConstructed` - `.created`, a new
element OWNED and handed to the engine to wrap with NewTarget's prototype, or
`.upgrading`, the construction stack's element BORROWED, whose wrapper - the one
it has or a new one - gets that prototype and is the construction's result; no
hook installed, the interface constructs as its own constructor does. THE
ADAPTER owns the receiver and steps 10-11, Get(NewTarget, "prototype"), and
when it does them is its documented choice (the user, 2026-11-21: "I want to
make this the responsibility of the js engine protocol"): between `resolve` and
`finish` in the spec's order, or before `resolve`. V8 follows Chrome's order -
V8 reads the prototype when it makes an API function's receiver, before the
callback - so custom-elements/HTMLElement-constructor-customized-builtins.html
is Chrome's 0/2), and `agentClusterOf` (the realm's ECMAScript agent
cluster as HTML allocates them, an opaque nonzero key: a WebAssembly.Module
records its realm's when it is serialized, and a deserialization in another
cluster throws DataCloneError, a messageerror for a message; not installed,
nothing is checked - `html/agent_clusters.zig`, on the window agent and every
worker agent), and `recordTimingInfoForUserCallback` and `recordTimingInfoForPromiseResolver` (Long Animation Frames 4.1: "record timing info for user callback", called by every callback invocation before the call, and "record timing info for promise resolver", prepended to WebIDL "resolve a promise" / "reject a promise" - `resolvePromise` and `rejectPromise` - with the promise's relevant realm and `PromiseResolverKind`; both run no script; not installed, nothing is called), and [webassembly_streaming] `compilePotentialWebAssemblyResponse`
(WebAssembly Web API 2 "compile a potential WebAssembly response" steps
2.1-2.8, given the current realm of a compileStreaming or instantiateStreaming
call, what its source fulfilled with BORROWED, and a
`WebAssemblyResponseCompilation` OWNED until the host finishes or aborts it;
the engine does step 1, the reaction to the source and the compilation -
`html/webassembly_streaming.zig`, on the window agent and every worker agent;
not installed, the engine defines neither function), and [memory_limit]
`scriptExceededMemoryLimit` (HTML 8.1.4.5 "Killing scripts": the agent's
script reached its memory limit - its own, or what the process's budget for
the engine's one heap reservation could grant it (GH #422) - and the engine
aborted it for good - every
later script, callback and microtask of the agent is aborted before its first
statement; called once, on the agent's thread from inside the collection
that found the limit, so it only records and posts: no script, no realm, no
protocol operation, no engine-heap allocation, no wait. The window agent's
crashes its Browser - every document of the agent, as a renderer process's
crash takes its tabs; a worker's kills the worker, HTML "kill a worker";
not installed, the agent is killed all the same; GH #418). Every
eval and Function call in a realm of an agent with `ensureCanCompileStrings`
costs one host call: V8 asks only contexts that disallow code generation
from strings, so every realm of such an agent disallows it, whether or not
a policy exists yet (Blink instead disallows it when a policy without
'unsafe-eval' arrives). The Window host's hooks are
`html/rejected_promises.zig`'s `hooks`, `html/script_execution.zig`'s
`module_hooks` and `html/code_generation.zig`'s `hooks`; a worker's are
`html/worker_host.zig`'s `worker_hooks` (not yet the code generation ones). A hook whose capability the engine
lacks is never called. Every hook defaults to null; an adapter that does not
wire `importMetaResolve` (JavaScriptCore and QuickJS today, which have no
module hooks) leaves import.meta without `resolve`.

## 6. Adding an operation

An engine need that no operation meets becomes a new operation. Request it
from the integrator, who owns engine_protocol.zig. It lands in one change:

1. **The declaration**, in the facade's area, named after the spec concept it
   is (an ECMAScript abstract operation, a WebIDL or HTML algorithm) or, for
   an engine concern with no spec, after the concern. Its doc comment says
   who owns what it takes and returns, and when it fails. Realm first if it
   reads a value. Never a V8-shaped pass-through: it must be implementable on
   the JavaScriptCore C API, which is the test for a V8-shaped operation.
   Gated on a capability when an engine cannot provide it.
2. **The V8 implementation**, in the adapter (`protocol.zig` or the
   `protocol_*.zig` of its area), following the spec's steps with numbered
   comments. New V8 FFI goes in the protocol region blocks at the end of
   `v8_wrapper.cpp` and `ffi.zig`.
3. **The other adapters**: JavaScriptCore, QuickJS and the test adapter
   (`NotSupported`, or an answer by the IDL arm where no engine is needed).
4. **A tests/v8 test** of the V8 implementation, with values made the way the
   binding makes them; a leak check (live global-handle bytes flat over 32
   rounds) when it makes handles. A runtime-tier test (tests/runtime) when the
   engine-less adapters answer something.
5. **This file** updated (the operation table, and the capabilities if one
   was added).

## 7. Declared deviations (V8)

- `setProperty` is V8's sloppy Set: a [[Set]] that returns false does not
  throw the spec's TypeError.
- No ByteString string conversion yet (Headers).
- An asynchronous iterator object gets a per-object prototype with no class
  string (a shared per-interface one needs the interface's identity).
- V8's code generation callback names no compilationType: the adapter reads
  CreateDynamicFunction's source shape - `(function anonymous(`,
  `(async function anonymous(`, `(function* anonymous(` or
  `(async function* anonymous(` ... `\n})` - as a constructor's, its outer
  parentheses stripped to ECMA-262's sourceString, and anything else as
  eval's. An eval of a string of exactly that shape is reported as a
  constructor's.
- `arguments_are_code_like` is V8's is_code_like: true only for objects whose
  template is SetCodeLike, which TrustedScript's is not yet - so a Function
  constructor given TrustedScripts is checked as one given strings (eval of
  a TrustedScript is exact, through `getCodeForEval`). V8 also says
  is_code_like for a Function constructor given no arguments at all.

## 7a. Declared differences between adapters

- `ErrorInfo.parse_error` - V8: set when the classic script failed to compile
  (protocol_scripts.zig, the compile-failed path of runClassicScript and
  evaluateClassicScript*). JSC/QuickJS: always false - a worker whose
  top-level script fails to parse is reported as a runtime error would be
  ("run a worker" onComplete step 1 not distinguished). The route there:
  JavaScriptCore's `JSCheckScriptSyntax` on the error path; QuickJS a
  compile-only `JS_Eval` (`JS_EVAL_FLAG_COMPILE_ONLY`) before running. The
  runtime tier's test adapter reports every non-empty script as its parse
  error (it parses nothing), so host code can be driven through the path.

- `SourcePosition` - V8: ScriptOrigin's resource_line_offset and
  resource_column_offset, for classic scripts, modules and event handlers.
  JavaScriptCore (once linked): JSEvaluateScript's startingLineNumber - a
  line and no column, so an inline script's first-line columns are the
  script's own. QuickJS: JS_Eval takes no offset; the position is ignored and
  the script still runs, reporting lines from its own first line (quickjs-ng's
  JSEvalOptions.line_num is the route to a line). The test adapter reports
  its parse error at an embedded script's start.

## 7b. The build side: an adapter's build options are declared by the adapter

The protocol has a build side as well as a run-time one. What is one engine's
alone is not an option of the protocol, and it is not declared by the root
build.zig either (the user, 2026-11-12: "I don't want any of the v8 code in
build.zig, the valid flags should be in the js engine protocol"): the adapter
declares its own `-D` options, its sources and link inputs and its Zig
module, in a build file beside its code,
`src/runtime/engines/<engine>/engine_build.zig`, with a fixed interface:

```zig
pub const Options = struct { ... };                       // what the command line gave
pub fn declareOptions(b: *std.Build, target: std.Build.ResolvedTarget) Options   // the adapter's b.option calls
pub fn apply(options: Options, adapter_options: *std.Build.Step.Options) void   // the adapter's compile-time values
pub fn isDefaultFor(target: std.Target) bool               // the engine of a build for `target` when -Dengine does not say
pub const Resolved = struct { ... };                      // what this build links
pub fn resolve(b: *std.Build, target: std.Build.ResolvedTarget, options: Options) Resolution(Resolved)
pub fn link(b: *std.Build, module: *std.Build.Module, resolved: *const Resolved, request: LinkRequest) void
pub fn cxxLibrary(b: *std.Build, resolved: *const Resolved) ?CxxLibrary   // the C++ standard library the product holds
pub fn addStartupData(b: *std.Build, options: Options, request: StartupRequest) ?*std.Build.Step   // what a program starts from, built into it
pub const facts: Facts = .{ ... };                        // what the neutral build asks about the adapter
```

`cxxLibrary` answers which C++ standard library a product that links the
engine holds - `CxxLibrary { flags, include_dirs, link_objects,
system_libraries }` - so that any OTHER C++ the product compiles is compiled
against it and links it, and the binary holds one C++ library and one C++
runtime (two clash at link time over operator new and delete, the `__cxa_*`
functions and the exception type info, as a thread-sanitized build's two did
over `__cxa_guard_*` on Linux). Its first user is the platform kit's network
TLS library, BoringSSL (kit/curl, queue 276), which is C++ throughout; the
root build.zig hands the answer, unnamed, to the kit's build
(`kit_build.LibrariesRequest.cxx`). Per engine:

- **V8:** Chromium's libc++ (`std::__Cr`), which the V8 archive is built
  against and brings: libcxx/flags.txt's `-D` defines and `-nostdinc++`, its
  three include directories, and `libc++_chromium.a` (static) or Chromium's
  shared libc++ (dynamic) - exactly what v8_wrapper.cpp compiles and links
  with, and what Chromium compiles BoringSSL against in Chrome
  (build/config/c++/BUILD.gn, `use_custom_libcxx`). Zig's own libc++ is never
  linked.
- **JavaScriptCore (iOS, and macOS should a build choose it):** the SDK's
  libc++ - JavaScriptCore is the system's and links the SDK's `libc++.tbd`, so
  other C++ compiles against the SDK's own headers (`usr/include/c++/v1` under
  the sysroot) and links the system library `c++`. The adapter's answer is a
  TODO until iOS builds resume (the user, 2026-11-10: iOS waits for the
  JavaScriptCore adapter); it resolves to unavailable today and is never asked.
- **QuickJS:** none of its own (QuickJS is C).

An engine that cannot be built is not asked (`Engine.cxxLibrary` answers
null): whatever links it fails with the adapter's reason anyway.

`link` puts the engine into one artifact's own root module: the adapter's
sources with their flags and include paths, then the engine's archives, their
C++ runtime and system libraries. The request is in the build's words -
`LinkRequest { link, thread_sanitized, handle_accounting }`: a compile-only
check that links nothing, an artifact with ThreadSanitizer-instrumented
modules, the one binary that counts live handles - and what each means for
an engine is its adapter's business (the V8 adapter compiles its wrapper
apart, uninstrumented, for a thread-sanitized artifact). `facts` names the
adapter's Zig module - `module_root`, `module_name`, and `imports`, the
modules it imports in the order they are added, which is part of every
compile that takes the module - with `engineless` (the facade is compiled
against the adapter with nothing linked), `build_tests` (the std-only files
of its build side that hold tests: the V8 adapter's `build/archives.zig` and
`build/snapshot_generator_mode.zig` and `build/product_startup.zig`), `words` (what `lint-build` looks for in
neutral files), `tests` (the adapter's own test directory - `dir`, the `-Dspec`
value that selects it, what its test root `imports` by name and in order, its
row of launcher settings, and `late_start`, the tests that run again with the
engine started late: tests/v8's are the V8 adapter's), `startup` (the import
name under which those tests reach this build's startup data) and
`debug_scope` (the scope `-Ddebug-scope` names for the adapter's own debug
output). `addStartupData` makes the startup data - what every program that
runs the engine starts from, made by this build: for V8, Crane's heap
snapshot, with its generator and the steps `snapshot-generator` and
`snapshot` - and builds it into every product (GitHub #211): the request's
`products` (`ProductStartup`, made by `engine.startupProducts(b)` before the
products' graphs, whose browser modules import its module as
`startup_data`) takes the file the adapter's generator wrote for the build's
target (`embed`: an anonymous import its engine-neutral root,
`src/runtime/engine_startup_data.zig`, embeds aligned), or why the products
carry none (`none`: a target of another OS, whose generator the build machine
cannot run; an engine with no startup data, which `startupProducts` says
itself) - exactly one of the two, or the products do not compile. A copied or
moved binary starts with it, as V8's d8 and Node start from their embedded
blobs (mksnapshot's `DefaultSnapshotBlob`, Node's
`SnapshotBuilder::GetEmbeddedSnapshotData`). It returns the `snapshot` step's
install (a file a host may pass as an explicit override), which no product
waits for. `engine.startupTestOptions(b)` makes, before the tests are wired,
the options module through which the adapter's tests get their copy, by path
- and, as `startup_data`, the test graph's browser module, whose Browsers
restore it when given no snapshot path; an engine with no startup data
answers null. The request's `inputs` list is where the adapter names every
file of it a program reads when it starts (for V8 the tests' copy and the
products' one): the root build makes each an input of every Run step that runs an
executable the engine was linked into (`declareStartupInputs`, held by
`check-startup-inputs`), so a step whose executable did not change runs again
when the startup data did, instead of replaying a result made with another
(GitHub #105).

The protocol's own build file, `src/runtime/engine_build_protocol.zig`, keeps
the list of adapters (`adapters`: every adapter's build file, by `-Dengine`
name - v8, jsc, quickjs) and holds each one to that interface with exactly
its types at compile time, as engine_protocol.zig holds an adapter's
operations. `-Dengine` is declared there, an enum whose values are the
list's own names, and so is the one function the root build.zig calls:
`choose(b, target)`, which asks only the CHOSEN adapter - it declares that
adapter's options, asks it what the build links (`resolve`), and returns the
build's `Engine`, a handle with no adapter type in it. `engine.adapterOptions(b)`
puts the adapter's compile-time values in an options module of the adapter's
own, which the engine adapter's module alone imports as
`@import("adapter_options")` - not in the `build_options` every module
shares. `engine.link(b, module, request)` links the engine into an artifact,
or - for an engine that cannot be built - makes whatever takes the module
fail with the adapter's reason; it records the module, and
`engine.isLinkedInto(module)` answers from that record, never from a look at
what the adapter put where (under `-Dsanitize-thread` the V8 adapter's source
is on a library beside the executable, and a predicate that inspected the
executable's own sources told 9 of 10 engine-running test executables they
had no engine: `zig build check-suite-facts`, part of the whole test run,
compares that fact across configurations). `engine.facts` is the chosen
adapter's: the root build creates one adapter module from it and adds its
imports with one loop. So:

- a build of another engine does not have the option at all: nothing declared
  it, and `zig build` refuses a `-D` nothing declared ("invalid option") -
  `zig build test` runs that as a check, one configure per other adapter
  (`engine.addOptionOwnershipChecks`);
- no line of the root build.zig names an adapter's option, and adding an
  option to an adapter touches only that adapter's directory;
- no line of the root build.zig says how an engine is linked or what its
  adapter's module imports: an artifact asks `engine.link`, and a new import
  of the adapter's module is a word in its build file's `facts.imports`;
- every adapter has a build file and a row: a directory under
  `src/runtime/engines/` the list lacks fails the configure;
- an adapter that cannot be built - for this target, with these options, or
  because it links no engine yet (jsc, quickjs) - answers `unavailable` with
  its reason instead of stopping the configure: the build still configures,
  and each step that needs the engine fails with that reason.

The V8 adapter's build file declares:

| Option | What it does |
|---|---|
| `-Dv8-build=<static\|official>` | Which build of the V8 to link. `official` has none for 15.7: `resolve` answers `unavailable`. |
| `-Dv8=<version>` | Which V8 to link: 15.7 (15.7.112.43 with ICU, jsengines/v8/15.7.112.43-icu, the default). 13.1 is refused: `unavailable`. |
| `-Djitless` | V8 without its JIT compilers: required on iOS (its default there), a large slowdown elsewhere. |
| `-Dv8-compilation-cache` | A measurement switch: start V8 WITH its compilation cache (default off). |
| `-Dv8-extra-flags="<flags>"` | A measurement route: V8 flags appended to the set V8 starts with. |
| `-Dv8-young-generation-mb=<n>` | The most memory each isolate's young generation takes at rest - the window agent's and every worker's. Below. |
| `-Dv8-navigation-collection-mb=<n>` | After a main frame's navigation, collect the page that was left when V8's heap holds at least `n` MB. Below. |
| `-Dv8-wrapper-trace-check` | A diagnosis build: the node wrapper walk's oracle (src/runtime/engines/v8/node_wrappers.zig `checkWalk`). In every major collection's weak processing it walks, unpruned, the trees every kept node wrapper and every keep holds and logs a `wrapper-trace-check` error for a wrapper in such a tree that the collection dropped, for a kept wrapper whose node the walk did not reach, and for a walked tree whose wrapper was dropped; `engine.diagnosticCounters`' `wrapper_trace_check_failures` counts them. Off by default: a walk of every live tree per collection. |
| `-Dv8-memory-pool-timeout-s=<n>` | How many seconds V8's page pool keeps a page a collection freed before the operating system gets it back; 0 is no pool. Not given: V8's own, as Chrome ships. Below. |
| `-Dsnapshot-generator-optimize=<mode>` | The snapshot generator's optimize mode, for a diagnosis. Not given: Debug, whatever `-Doptimize` says - the blob is a function of the source, not of the optimizer (src/runtime/engines/v8/build/snapshot_generator_mode.zig). |

(Since the build migration's batch E2, `-Dv8` takes 15.7 alone: 13.1, which
the adapter no longer compiles against, is not a value of the option any
more, so `zig build` itself refuses `-Dv8=13.1` as it refuses any value an
option does not list; nothing answers `unavailable` for it.)

Every value an engine's code reads at compile time is in its adapter's own
`adapter_options` - for V8 the young generation, the navigation collection,
the wrapper walk's oracle, the page pool, and since the build migration's
batch E5 `-Djitless`, `-Dv8-compilation-cache` and `-Dv8-extra-flags`
(snapshot_loader.zig reads them there). The shared `build_options` carries no
engine value - its three engine facts (`engine_name`, `has_snapshot_support`,
`has_isolate_per_thread`) had no reader and are gone; code asks `engine.name`
and `engine.capabilities` - and only the module that reads it imports it.
What an adapter's build reads from the machine at configure time is a tracked
input of the configure, not a reason to re-run every configure: the V8
adapter's `resolve` reads the archive's `libcxx/flags.txt` and
`system-libs.txt` with `b.dependOnFileContents`, and poisons the
configuration cache only when a file cannot be read.

Since the build migration's engine half (tmp/plans/build-protocol-design.md,
batches E1 to E5) the root build.zig names no engine - not in code, not in a
comment, not in an embedded script (`zig build lint-build` holds it at zero):
the V8 link lines and the archive table (`engines/v8/build/archives.zig`),
the adapter's module wiring, the snapshot and its generator, and tests/v8's
rows and tables are behind this interface; the setup step's V8 13.1 section
and the stale engines help text were deleted (`zig build --help` lists
`-Dengine`'s values). The platform half (batches P1 to P4) did the same for
operating systems and platform libraries - its build side is
docs/platform-protocol.md 10.0 - and since P4 `lint-build` is a plain rule
with no baseline.

**The young generation's size is a V8 build option:
`-Dv8-young-generation-mb=<n>`.** A generational collector allocates new
objects in a young generation (V8's new space) and collects it often. A larger
one means fewer young collections - faster for allocation-heavy script - and
more memory held between them: by V8, and by every native object a dead
wrapper keeps until the collection that finds it. Which is right depends on
where a build ships - a desktop product, a phone, a server running many
Browsers - so the build says, and every isolate of that build gets it: the
window agent's and every worker's, with nothing for a host to configure.

THE UNIT is megabytes of the WHOLE young generation at rest - not a semispace.
V8 and Chrome quote the figure per semispace, and V8's young generation is
three semispace-sized parts (two semispaces and its new large object space:
15.7.112.43 src/heap/heap.cc:406-415), so:

| `-Dv8-young-generation-mb` | V8 semispace | what it is |
|---|---|---|
| `24` | 8 MB | V8 13.1's ceiling (its flag scavenger_max_new_space_capacity_mb); Chrome on an Android phone below its high-end threshold (heap.cc:4844-4860) |
| `48` | 16 MB | |
| `96` | 32 MB | V8 15.7's own ceiling, given as a number |
| `0` | V8's own | no constraint: V8 sizes it - 32 MB semispaces in 15.7, which Chrome 157 ships on desktop (gin/isolate_holder.cc ConfigureDefaults) |
| not given | 8 MB | THE DEFAULT, `default_mb` in src/runtime/engines/v8/young_generation.zig: ONE constant, 24 (the user, 2026-11-12: what Crane shipped on V8 13.1) |

A value that is not three times a power of two rounds DOWN, never up, so the
value is a promise: V8 gets the largest power-of-two semispace three of which
fit (20 gives 4 MB semispaces, 12 MB in all; 47 gives 8 MB semispaces), never
less than 1 MB semispaces (3 MB in all: what every V8 semispace starts at). A
value above 96 gives semispaces larger than V8's own - nothing Chrome ships
and nothing Crane has measured. "At rest": V8 lets the young generation take
pages above its ceiling while a full collection is marking, so as not to end
that collection early, and gives them back when it ends (heap.cc:5552-5580);
the ceiling is what it returns to.

Every build that does not say keeps 8 MB semispaces: the WPT runners, the
published perf consoles, the tests. A host that builds for desktop passes
`-Dv8-young-generation-mb=0` (V8's own sizing, as Chrome on desktop) on its
build line - the option goes on every artifact's alike (`crane-release`,
`wpt-runner`, `crane`): it is the adapter's, not one binary's.

What the choice costs and buys, measured on the perf suite (lane v8up b7,
201a4f7c62b, release consoles on chat.local, 7 timed runs of the 48 workloads,
each build against main 253917157d7 on V8 13.1; geometric means):

| build | time | CPU | instructions | memory at the end mark | peak |
|---|---|---|---|---|---|
| the default: 24 MB young generation, 8 MB semispaces | 0.8985 | 0.8877 | 0.9070 | 1.0337 | 1.0226 |
| `-Dv8-young-generation-mb=0`: V8's own, 32 MB semispaces | 0.8865 | 0.8602 | 0.8920 | 1.1782 | 1.1531 |

The larger young generation is 1.3% faster over the suite and holds 14% more
memory. Its speed is on the pages that allocate fast and drop at once (time
against main, default | V8's own): streams.pipe-through-decoder 0.899 | 0.732,
streams.blob-stream 0.902 | 0.777, streams.transform-chain 0.910 | 0.820,
timers.queue-microtask 0.917 | 0.837. Its memory is on the same pages and on
fetch (end memory against main): fetch.loopback-stream 1.455 | 2.669,
fetch.loopback-json 1.296 | 2.451, fetch.response-text 1.038 | 1.843,
timers.message-channel 1.031 | 1.739, timers.queue-microtask 1.041 | 1.756,
the streams rows 1.04 | 1.22 to 1.26. (The V8-own build also sends no
navigation collection: the load rows read 0.71 to 0.83 of main at the default
and 1.16 to 1.39 with V8's own.)

How it is applied: the adapter sets the isolate's ResourceConstraints
(`set_max_young_generation_size_in_bytes`, include/v8-isolate.h) on its
CreateParams before the isolate initializes, at both isolate-creation sites
(v8_wrapper.cpp `applyHeapConstraints`) - the embedder API gin configures the
same ceiling through (gin/isolate_holder.cc:186-190). Never a V8 flag string.
tests/v8/young_generation_limit_test.zig pins the ceiling at 8 MB and 2 MB
semispaces, the rounding, V8's own sizing, and that an agent made through the
protocol has its build's.

**The collection after a main frame's navigation is a V8 build option:
`-Dv8-navigation-collection-mb=<n>`.** When a page navigates, V8 is told that
the old page's context was disposed, as Blink tells it
(`ContextDisposedNotification`, sent by the old realm's end), and V8 15.7 does
not collect for that: with its preconfigured old generation - Chrome's default
- the notice resets no limit and only arms the memory reducer, 30 s away. Pages
left one after another in one tab stay until V8's own 64 MB limit. Blink has
one more step there for a device short of memory: when the page being left
used much memory and the main frame will be reused, one critical
memory-pressure notice at that disposal, "so that the memory usage of the two
pages would not overlap" (v8_gc_for_context_dispose.cc:69-87, set by
OomInterventionImpl, oom_intervention_impl.cc:164-166; Chromium 157.0.8103.50).
The option is that step:

- WHEN: a top-level realm ended because a navigation gave its navigable a new
  Window. Never a frame's realm, never a page, tab or Browser that closed
  (nothing is reused), never a page the back/forward cache keeps (its realm
  does not end).
- IF: V8's heap then holds at least `n` MB - the objects in its heap, live or
  not yet collected, plus its ArrayBuffer backing stores (v8::HeapStatistics
  `used_heap_size + external_memory`; the DOM memory Crane reports to V8 is
  not in that figure). A page heavy in DOM and light in script reaches it
  late: V8's own limit - 64 MB of heap plus the reported DOM memory - is the
  backstop for those.
- WHAT: one critical memory-pressure notice, from the agent's next
  engine-task step - the event loop's own turn, not inside the realm's end,
  where Crane's finalizers and teardowns may not run. Once per navigation; a
  critical notice the host sends meanwhile pays it.

| `-Dv8-navigation-collection-mb` | what it is |
|---|---|
| `0` | never: only the disposal notice, as Chrome on desktop |
| `n` | when V8's heap holds at least `n` MB |
| not given | THE DEFAULT (`default_mb` in src/runtime/engines/v8/navigation_collection.zig): 16 when the build's young generation is limited - the default build, configured for little memory - and never when it is V8's own (`-Dv8-young-generation-mb=0`, a desktop build) |

Measured on the perf suite's four pages that navigate (the 8 MB-semispace
default, chat.local, 7 alternating runs; end memory in MB, time per
navigation against no collection):

| threshold | load.news | load.docs | load.app | memory.page-growth | time |
|---|---|---|---|---|---|
| never | 55.6 | 103.2 | 79.4 | 64.4 | |
| 32 MB | 55.6 | 105.2 | 79.5 | 64.3 | never reached |
| 16 MB (the default) | 33.8 | 61.5 | 46.9 | 41.0 | +0.3% to +2.2% |
| every navigation | 23.6 | 39.3 | 28.3 | 24.6 | +7.6% to +20.6% |
| main on V8 13.1 | 48.8 | 74.9 | 56.0 | 69.5 | |

At 16 MB one notice is sent in about ten pages, 2.4 to 7 ms each.
tests/v8/page_realm_operations_test.zig pins when it is owed, when it is
sent, that it is sent once, and what never owes it.

Why neither is an option of the protocol (the user, 2026-11-12): no other
engine Crane runs on could honour it. JavaScriptCore's public API has no heap
sizing - JSBase.h offers `JSGarbageCollect` and nothing else about the heap,
JSContextRef.h and JSVirtualMachine.h nothing; its eden size is the private
JSC::Options - and QuickJS's collector has no generations.

**V8's page pool is a V8 build option: `-Dv8-memory-pool-timeout-s=<n>`.**
When a collection frees a page of V8's heap, V8 15.7 keeps it in a pool the
whole process shares - every isolate, the window agent's and each worker's -
and gives it back to the operating system 8 to 16 seconds later (`MemoryPool`,
15.7.112.43 src/heap/memory-pool.h:69-73, memory-pool.cc:491-528; a
memory-pressure notice empties it at once). The next page any isolate needs
then comes without a system call or first-touch faults, and a worker can start
on the pages another gave up. Until the pool lets go, a process's footprint is
V8's heap plus what the pool holds: read half a second after a burst of work,
it is higher than on V8 13.1 (which pooled semispace pages only, until the
next full collection) though the heap is not.

| `-Dv8-memory-pool-timeout-s` | V8 is started with | what it is |
|---|---|---|
| not given | nothing | THE DEFAULT (`default_timeout_s` in src/runtime/engines/v8/memory_pool.zig, ONE constant: null): V8's own - the pool, 8 s. What Chrome ships (the user, 2026-11-13: "Option, Chrome default") |
| `0` | `--no-memory-pool` | no pool: a freed page goes back at once. For a host of many short-lived pages, where 8 to 16 seconds is a page's whole life |
| `n` (1 and up) | `--memory-pool-timeout=n` | the pool, a page kept `n` to `2n` seconds |

A default build passes V8 no flag for it, so nothing it measures moves because
the option exists; tests/v8/v8up_memory_pool_option_test.zig holds that, and
each value to exactly its one flag. It is a flag because V8 has no other way:
the pool's configuration is read from V8's flags when the process's isolate
group is made (src/init/isolate-group.cc:211-218). Chrome sets neither flag
(its one switch for the pool, kV8MemoryPoolReleaseOnMallocFailures, is off:
Chromium 157.0.8103.50 gin/gin_features.cc:93-94).

**Which value for which host** (lane v8up b8, 2026-11-13; every figure is
against V8's own pool, the default):

| value | macOS (Apple silicon) | Linux (x86-64) |
|---|---|---|
| `0`, no pool | free: no workload over 3% on time or instructions; 9% of steady memory back | NOT free: json.stringify +12% and timers.queue-microtask +5.5% in time; 10% of resident memory back |
| `1`, one second | free; 4% of steady memory back | free: no workload over 3%; 5% of resident memory back |

So a host that wants the memory back sooner takes `1` anywhere, and `0` where
it has measured its own workloads. Starting and stopping workers - what V8
built the pool for - does not pay with the pool off on either system (below).

Measured on macOS, the perf suite (chat.local, one console with the
flags as arms, 48 workloads, 7 alternating runs; geometric means against V8's
own; memory at the suite's steady mark, 0.5 s after each workload):

| pool | time | instructions | steady memory | peak | rows over 1.03 of V8 13.1 |
|---|---|---|---|---|---|
| V8's own (8 s) | 1 | 1 | 1 | 1 | 25 of 48 |
| 1 s | 0.9981 | 0.9976 | 0.9586 | 0.9646 | 21 |
| off (`0`) | 0.9996 | 1.0007 | 0.9118 | 0.9359 | 16 |

Off, the rows that free the most just before the mark give it back
(fetch.loopback-stream 102.7 -> 69.5 MB, the streams page's later rows 381-386
-> 200-210 MB, timers.queue-microtask 77.8 -> 50.4 MB), and one row moved over
3% on time or instructions: fetch.loopback-json, +0.8% instructions. At 1 s
only workloads longer than the pool's heartbeat moved. Ten seconds after the
work the three read the same: V8 returns the memory by itself.

What V8 built the pool for is isolates started and stopped (V8's own figure:
JetStream bomb-workers +3% on an M1, +4.5% on a Pixel 6). The suite's three
`workers.*` workloads (tests/perf/workloads/workers.html, in the published
suite from round 9) measure that; timed on chat.local, 7 alternating runs,
against V8's own pool:

| pool | time | CPU | instructions | steady memory | peak |
|---|---|---|---|---|---|
| 1 s | 0.994 | 1.000 | 1.0000 | 1.003 | 0.988 |
| off (`0`) | 0.986 | 0.988 | 1.0008 | 0.991 | 0.920 |

No workload over 3%: with the pool off an idle worker's start costs 0.1% more
instructions (about 44,000 for one worker), and four workers at once end 35 MB
lower (97 -> 62 MB).

Measured on Linux (server1, x86-64, a quiet host, the per-mark driver: no
instruction counts there, memory is the resident set; 26 workloads on seven
pages, 7 alternating runs):

| pool | time | CPU | resident memory | peak |
|---|---|---|---|---|
| 1 s | 0.986 | 0.999 | 0.954 | 0.976 |
| off (`0`) | 0.991 | 1.034 | 0.903 | 0.929 |

Off, two workloads cost more than 3% in time there: json.stringify 4.25 ->
4.75 ms (+12%, the seven runs of each side apart) and timers.queue-microtask
227 -> 240 ms (+5.5%); the three worker workloads read 0.999, 0.986 and 0.953.
At 1 s no workload is over 3%.
Not a protocol option for the reason the two above are not: it is one
engine's allocator, set for the process when the engine starts.

## 8. Transitional pieces

- **The runtime Engine table** (`runtime.EngineInterface`, reached through
  `ctx.getEngine()`) is gone. The types it shared with the protocol are
  src/runtime/engine_types.zig's, and the runtime module imports the protocol
  itself (build.zig binds `engine` into runtime; a test tier gets a runtime of
  its own, bound to its adapter). Nothing of it is left: the last piece,
  `runtime.CallbackOperations`, went when callback interface arguments became
  borrowed for the call.
- **`takeCallbackFunction` / `takeCallbackInterface`** are gone (lane bind1,
  2026-11-23): codegen types every callback value as the protocol's
  `BorrowedCallbackFunction` / `BorrowedCallbackInterface`, and an impl keeps
  one with `keep()`. They untagged a fake function pointer that carried the
  binding's Global in its bits, and an opaque `*runtime.CallbackWrapper` the
  V8 adapter allocated, registered and cloned for every callback interface
  argument (every addEventListener and removeEventListener). The values stay
  BORROWED for the call, as they were: the binding frees each with the rest
  of its value, so an impl that never keeps its callback keeps nothing (until
  lane leaks7, 2026-10-25, the take adopted the binding's Global, so every
  stub that dropped its callback - `new ResizeObserver(fn)` - kept it).
- **Ownership flags** are gone: `runtime.JSValue`'s handle arm is only the
  engine's pointer (it carried `needs_disposal` and a `.local` / `.global`
  tag). The binding releases every value an impl returns; the generated
  [SameObject] cache is not emitted for a `runtime.JSValue` getter, whose
  impl keeps its value and returns a hold of it.
