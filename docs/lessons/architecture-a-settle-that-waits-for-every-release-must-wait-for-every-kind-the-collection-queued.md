# Architecture: A settle that waits for "every release" must wait for every kind of release the collection queued

**Date**: 2026-12-02
**Lesson**: dom.dying_trees settles a full collection's prediction - what no tree's queueing took goes back into the figure, each tree still alive counted as a misprediction - when the node wrappers' releases have all run. That was right only because the same drain ran the collection's other releases just before them: a dead holder's finalizer (a NodeList, an HTMLCollection of the tree's nodes) releases its reference to the tree. Once the finalizers ran in slices, the node releases could finish first, and the settle would have put back bytes of trees that were dying.

**Why**: The prediction's proof is "nothing the collector kept reaches this tree" (lesson architecture-a-collections-marks-prove-nothing-about-a-wrapper-a-young-collection-dropped.md). A dead holder still holds its counted reference until its finalizer runs, so the tree is queued only after BOTH the root wrapper's release and the holder's finalizer have run. The settle was hooked to one of the two (node_wrappers.zig `Registry.drain` -> external_memory.releasesDone) and got the other by an ordering accident: `runQueuedFinalizers` ran every record first, then the node wrappers' drain.

**What Happened**: Lane finpace1 sliced the record drain (500 us at a binding exit) and kept the node releases unsliced. Its red test made 50 detached trees, each held by its root's wrapper and a live HTMLCollection of its paragraphs. It dropped them all, ran one full collection of V8's own and then a slice of ONE record. On the pacing commit (6a8b6c0bf) the settle came with the node releases: "50 mispredicted, 419616 B put back" (wpt-results/lanes/finpace1/red/). Every tree was still held by a holder whose finalizer was queued, and every tree died as soon as that finalizer ran. With the gate (8abc0e8de), `releasesDone` first asks the adapter whether a record of the last full collection, or of an earlier one, still waits (v8_Isolate_PredictionSettleOpen). The drain that runs the last of them owes the node wrappers' drain again, and the settle runs there.

**Fix**:
1. Write down, beside a "when everything is released" hook, every kind of release it depends on - here node wrapper releases AND the finalizers of the same collection.
2. When one of them moves to another schedule, gate the hook on the other being done, by collection epoch (each queued record carries the collection that queued it), and re-owe the hook when it opens. A count of records would not do: newer collections keep queueing.
3. Prefer the conservative side while it waits. Here the bytes predicted dead stay out of the figure, which dom.dying_trees already accepts: the engine collects sooner, never later.

**Takeaway**: **An ordering inside one drain is a hidden contract. Before splitting a drain into slices, list what runs after each part and what that code assumes has already run.**
