//! [finalizer_safe_point]: the binding exit back into script is the agent's
//! safe point for the finalizers of its collected wrappers inside a task.
//!
//! No Zig finalizer runs inside V8's collector - 15.7 runs its weak
//! callbacks, both passes, under DisallowJSObjectModification, and a
//! finalizer is an instance's teardown, which may write a JS object - so the
//! collection's first pass only queues the record on its agent
//! (v8_wrapper.cpp `queueFinalizer`, "Why the first pass queues"), and the
//! agent runs it at a safe point (`runQueuedFinalizers`). The pump and a
//! forced collection's return are safe points between tasks. ONE long script
//! reaches neither, so the finalizers of everything the script dropped
//! waited, queued, each keeping its native state, for the task's end
//! (300,000 dropped Events in one loop: 392 MB instead of 168 MB, lane v8up
//! b6).
//!
//! The safe point such a script does reach is a binding's return into it
//! with no DOM algorithm below - the exit that already runs what the agent's
//! deferred teardown queue owes (dom_algorithm.zig leaveToScript ->
//! runtime.gc.DeferredTeardown.leaveAlgorithmToScript). So:
//!
//! - the first pass, as it queues a record, sets ONE BIT of the queue's
//!   owed word (DeferredTeardown.Owed.finalizers), through a pointer this
//!   file gives the isolate's record (v8_Isolate_SetFinalizersOwed). A
//!   store: the pass calls nothing of Zig's for it;
//! - the queue's finalizer steps (`step`, installed here beside the report
//!   steps external_memory.zig installs) run the queued finalizers at the
//!   exit that finds the bit, before the frees and the report it also owes -
//!   a SLICE of them (lane finpace1, v8_wrapper.cpp "The finalizers'
//!   slices"): at most 500 us, then none until 0.25 ms has passed, the queue
//!   letting exits pass meanwhile (DeferredTeardown.finalizer_skip) unless a
//!   collection queued more (the bit `Owed.batch`, which the first pass also
//!   sets); the first safe point after a collection runs every record an
//!   earlier collection queued (the bound).
//!
//! A binding exit with nothing owed is unchanged: its one check of what the
//! queue owes - the same compare as before - covers this bit too.
//!
//! The browsers' precedent: Blink releases a dead wrappable's native state
//! inside the running script too. A wrappable is a cppgc object (Chromium
//! 157.0.8103.51 third_party/blink/renderer/platform/bindings/
//! script_wrappable.h:53, `class ScriptWrappable : public
//! v8::Object::Wrappable`; V8 include/v8-object.h:587, `class Wrappable :
//! public cppgc::GarbageCollected<Wrappable>`), its destructor is its
//! finalizer ("finalization is done at an arbitrary time after the object
//! becomes unreachable", platform/heap/BlinkGCAPIReference.md:70), and cppgc
//! sweeps lazily on the mutator's allocations: "Lazily sweep pages of this
//! heap. This is not exhaustive to limit jank on allocation." (V8
//! 15.7.112.43 src/heap/cppgc-internal/object-allocator.cc:251-296,
//! ObjectAllocator::TryRefillLinearAllocationBuffer ->
//! Sweeper::SweepForAllocationIfRunning, 500 us a time, :264-265), where the
//! sweep finalizes each dead object as it meets it (sweeper.cc:273-283
//! InlinedFinalizationBuilder::AddFinalizer -> HeapObjectHeader::Finalize,
//! heap-object-header.cc:27-39 -> the destructor). Crane's finalizers do
//! engine work a cppgc destructor may not, so they run where that is
//! allowed - the binding's return, not the allocation - and in slices of
//! the same 500 us (lane finpace1): the drain of a whole collection's dead
//! there was the stall lane stalls1 measured (65,400 Blobs, about 13 ms).
//!
//! INSIDE A CALLBACK. Script a native algorithm calls - a timer callback,
//! an event listener, an observer - runs with that algorithm on the stack
//! for the whole callback (protocol.zig counts the invocation), so none of
//! its bindings returns at depth zero, and most of a page's script runs
//! there: the same loop inside a listener ended at 388 MB and stayed at
//! 373 MB after two forced collections. On main (V8 13.1) the second pass
//! ran those finalizers inside the callback, at any depth. What may run at
//! a binding's return into a callback's script is decided by construction,
//! not by type:
//!
//!   FRESH = the object was made at or after the beginning of the
//!   innermost callback invocation still on the stack: by a script-called
//!   WebIDL constructor (`new X()`: the constructor trampoline created the
//!   instance and first wrapped it, in that one binding call, and stamped
//!   it), or by anything else - a factory method (createRange), the DOM's
//!   own algorithms (the Ranges and InputEvents editing makes) - as its
//!   slab generation proves: at or above the generation the realm's slab
//!   would issue next when the invocation began (lane mem1, follow-up A;
//!   DeferredTeardown.freshSerialOf, asked by wrapper_cache.freshStampOf).
//!
//! Every DOM algorithm on the stack - the invocation's own, and all below -
//! has been suspended in its call into script since before a fresh object
//! existed, and has not run since: none of them holds a pointer to it. (A
//! pointer some binding has since stored in a longer-lived structure is the
//! question it already is at depth zero.) The agent's callback clock
//! (DeferredTeardown.Callbacks) ticks at every callback invocation; the
//! trampoline stamps the wrapper cache entry with it
//! (WrapperCache.setConstructed), every other entry earns the innermost
//! invocation's tick from its generation (or the outermost's, to wait for
//! it), and `runFresh` compares stamps with the innermost invocation's
//! tick. The default is the safe answer - not fresh (nor CLEARED, below),
//! wait for depth zero: a
//! node (its wrapper's end only lets its reference go; its tree is the
//! queue's), an object made before the innermost callback began or outside
//! any, one whose generation is unknown or another slab's, the other kinds
//! of finalizer (observable arrays, asynchronous iterators, promise
//! reactions), and everything once the 32-bit clock has stopped. And no exit under a binding runs anything:
//! script a conversion ran - an init dictionary's getter, a toString - has
//! that binding on the stack below it, which may have begun after the
//! object was made.
//!
//!   CLEARED = a collection at or before the agent's last depth-zero safe
//!   point queued the record (lane finpile1, GitHub #98; v8_wrapper.cpp
//!   `IsolateData::cleared_epoch`, where the proof is). Every frame that
//!   was on the stack when the collection found the wrapper dead and could
//!   hold its object has returned by that safe point, the frames still
//!   there hold nothing a depth-zero exit may not finalize, and every frame
//!   pushed since began after the object was unreachable. So a cleared
//!   record runs at a callback's binding exit like a fresh one, whatever
//!   made its object and whatever its kind. A safe point beneath a running
//!   finalizer clears nothing. Without this, streams.enqueue-read judged
//!   570,000 dead streams "old" inside its pull() callback - half of the
//!   in-script budget - and a later collection's bound ran the 316,000-
//!   368,000 still waiting in one 74-87 ms pause (wpt-results/lanes/
//!   finpile1/c1/).
//!
//! A constructor that itself runs script: its arguments are converted, and
//! any callback it invokes returns, before the stamp is read - when the
//! trampoline binds the receiver - so a callback that began while it ran
//! has ended, and the stamp is at or past the beginning of every callback
//! still on the stack. A subclass's constructor is script around its
//! super() call, which is the trampoline; `this` is in use until it returns.
//! HTML element constructors make nodes.
//!
//! Re-entrancy (v8_wrapper.cpp `runQueuedFinalizersInTask`,
//! `v8_Isolate_RunFreshFinalizers`):
//! - at a non-zero DOM-algorithm depth only what is fresh, and only at a
//!   return into the innermost callback's own script; everything else runs
//!   only from DeferredTeardown.runOwed, which only the outermost binding
//!   exit reaches. A callback's return into its native caller runs nothing;
//! - never beneath a finalizer: one that runs script, whose binding returns
//!   into it at depth zero, finds the drain on the stack and runs nothing;
//!   that drain takes what was queued meanwhile when the finalizer returns
//!   (cppgc: "Bail out for recursive sweeping calls. This can happen when
//!   finalizers allocate new memory.", sweeper.cc:1197-1211);
//! - never while the returning binding's exception is pending: the bit stays
//!   owed, and the next exit that returns normally runs them.
//!
//! A REQUESTED COLLECTION INSIDE A DOM ALGORITHM (GitHub #505, [rulings
//! seq1-3, seq1-4]). engine.requestGarbageCollection - TestUtils.gc(), itself
//! a binding entry - and a critical memory-pressure notice promise that what
//! they found dead is finalized when they return, and at depth zero they
//! still run every finalizer before returning (v8_wrapper.cpp
//! `runQueuedFinalizers`). Asked from script a binding's conversion ran - an
//! init dictionary's getter, a sequence element's toString - that drain tore
//! down objects the binding below had already converted and was about to
//! hand its impl. Inside a DOM algorithm they now collect and owe instead
//! (DeferredTeardown.oweRequestedCollection): the outermost binding exit,
//! before script resumes, runs EVERY finalizer that waits (`allStep`, the
//! queue's `run_all`: no slice, no pacing) under the two rules above, then
//! frees the queued trees. The browsers never finalize under a binding
//! either: Gecko's TestUtils.gc() dispatches its collection to a runnable,
//! off every binding's stack (dom/base/TestUtils.cpp:28-31, firefox
//! 887ab0a342); V8's gc extension, Chrome's test gc(), collects at once but
//! scans the stack conservatively (src/extensions/gc-extension.cc InvokeGC,
//! kMayContainHeapPointers, v8 be8263d2b3 :191-200), and WebKit's
//! GarbageCollectionController::garbageCollectNow collects synchronously
//! under JSC's conservative stack scan (collectNow(Sync, Full),
//! GarbageCollectionController.cpp:91, WebKit 4e7a0cf76a) - what a frame
//! below holds survives. A requested collection here is precise for the
//! C++ heap, so the binding keeps its converted objects itself (the call
//! roots, dom_algorithm.keepForCall) and their finalizers wait for the
//! outermost exit: the same task, and still before script can see anything
//! the collection found dead.

const runtime = @import("runtime");
const ffi = @import("ffi.zig");
const wrapper_cache = @import("wrapper_cache.zig");
const node_wrappers = @import("node_wrappers.zig");

const DeferredTeardown = runtime.gc.DeferredTeardown;

/// createAgent, on the agent's thread: `queue` - the agent's, the host's or
/// its own - is told when a collection of `isolate` queues finalizers, and
/// runs them at its next binding exit into script. Null (an agent with no
/// queue): its finalizers run at the pump and at forced collections only.
pub fn install(isolate: *ffi.Isolate, queue: ?*DeferredTeardown) void {
    const q = queue orelse return;
    q.finalizer_steps = .{ .run = step, .run_fresh = freshStep, .run_all = allStep, .data = isolate };
    ffi.v8_Isolate_SetFinalizersOwed(isolate, q.owedWord(), DeferredTeardown.Owed.finalizers_mask, DeferredTeardown.Owed.fresh_mask, DeferredTeardown.Owed.batch_mask);
}

/// The agent's end, its isolate entered, before `queue` can go (a host's is
/// BORROWED until here; the agent's own is freed after its last
/// collections): no collection stores into it from here on, and it owes no
/// finalizers - the agent's last forced collections run what is left.
pub fn uninstall(isolate: *ffi.Isolate, queue: ?*DeferredTeardown) void {
    ffi.v8_Isolate_SetFinalizersOwed(isolate, null, 0, 0, 0);
    const q = queue orelse return;
    q.finalizer_steps = null;
    q.owed.finalizers = false;
    q.owed.fresh = false;
    q.owed.batch = false;
    q.owed.whole = false;
    q.finalizer_skip = 0;
}

/// The queue's finalizer steps: a binding returned into script at depth zero
/// and finalizers are owed. A slice (v8_wrapper.cpp "The finalizers'
/// slices").
fn step(data: ?*anyopaque) DeferredTeardown.FinalizerSteps.Ran {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(data orelse return .{ .done = true }));
    var skip: u32 = 0;
    const done = ffi.v8_Isolate_RunQueuedFinalizerSlice(isolate, &skip);
    return .{ .done = done, .skip = skip };
}

/// The queue's whole drain (`Owed.whole`): a binding returned into script at
/// depth zero and a collection asked for inside the DOM algorithm it ends
/// owes every finalizer it found dead (DeferredTeardown.
/// oweRequestedCollection). All of them, under the rules of `step`.
fn allStep(data: ?*anyopaque) bool {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(data orelse return true));
    return ffi.v8_Isolate_RunEveryQueuedFinalizer(isolate);
}

/// The queue's fresh steps: a binding returned into the script of the
/// innermost callback invocation, which began at `innermost` on the agent's
/// callback clock; the outermost on the stack began at `outermost`. The
/// fresh and the cleared finalizers first (v8_wrapper.cpp
/// `IsolateData::cleared_epoch`), then - where the engine's rules let them run
/// (no finalizer on the stack, no exception pending: the finalizers' run
/// answered done) - the fresh releases a collection recorded for node
/// wrappers it found dead (node_wrappers.Registry.releaseFresh, lane mem1).
fn freshStep(data: ?*anyopaque, queue: *const DeferredTeardown, innermost: u32, outermost: u32) DeferredTeardown.FinalizerSteps.Fresh {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(data orelse return .{ .done = true, .waiting = 0 }));
    var waiting: u32 = 0;
    var skip: u32 = 0;
    const done = ffi.v8_Isolate_RunFreshFinalizers(isolate, innermost, outermost, freshStampOf, &waiting, &skip);
    if (!done) return .{ .done = false, .waiting = waiting, .skip = skip };
    const registry = node_wrappers.registryOf(isolate) orelse return .{ .done = true, .waiting = waiting, .skip = skip };
    const nodes = registry.releaseFresh(queue, innermost, outermost);
    return .{ .done = nodes.done, .waiting = @max(waiting, nodes.waiting), .skip = skip };
}

/// What `v8_Isolate_RunFreshFinalizers` asks of each finalizer it looks at:
/// only a wrapper cache entry carries a stamp.
fn freshStampOf(finalize: ffi.WeakCallbackFn, data: ?*anyopaque) callconv(.c) u32 {
    return wrapper_cache.freshStampOf(finalize, data);
}
