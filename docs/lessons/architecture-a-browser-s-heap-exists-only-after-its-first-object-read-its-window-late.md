# Architecture: A Browser's heap exists only after its first object - read its window late

**Date**: 2026-12-16
**Lesson**: Per-Browser state made as the Browser starts (its platform state and what that owns) must not
capture anything of the Browser's heap: the heap is reserved lazily with the first object
(`BrowserScope.heapEngine`), so read `scope.heap` when it is used, never when the state is made.

**Why**: html.platform_state makes the Browser's platform state - and with GitHub #511 the layout
source the platform's renderer reads through - before anything allocates an Instance. `scope.heap`
is null then. A layout id packs a node's slot as an offset into the heap's window, and the source
resolves it against the window's base: a base taken at creation was 0.

**What Happened**: lane geo2's first harness run (the release console with `-Dhtml-layout`) crashed on
every page at the first `getClientRects`: SIGSEGV in `SlabAllocator.loadStamp` at 0x14042..., an
offset resolved against base 0. The unit tests had passed: each made its `Source` after its page had
nodes, when the heap existed. A test that makes the source first (real_nodes' scope, then nodes)
reproduced it at once (tests/dom/geo2_layout_ids_test.zig).

**Fix**: `dom.layout_source.Source` keeps the `*BrowserScope` and reads `scope.heap` in `resolveId`;
an id resolves to nothing while there is no heap (no node exists to name).

**Takeaway**: **Anything per Browser made at start that depends on the heap reads the heap when it
is used; and its test makes the object before the first node, as the Browser does.**
