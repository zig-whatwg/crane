# Codegen: A generated cache draws its child's edge first, and declares what the child is to its owner

**Date**: 2026-12-02
**Lesson**: A generated [SameObject] getter that names its child in a cache before drawing the edge that keeps it, and drops that edge's failure, keeps a child no wrapper reaches and nothing frees: 42 accessors of leak2's sweep leaked one object each, or a whole document when the child was a live collection holding its owner. Drawing the edge first is not enough on its own: a failed keep must give the child back, and only a declaration can say to whom.

**Why**: In Crane a non-node child is freed by its wrapper's end. The edge from the owner's wrapper wraps the child, and that wrap can run out of memory (ruling traceerr1-4). After a failure the child is unwrapped either way, but what it IS to its owner differs, and nothing at run time tells the two apart:
- the impl made it for this cache miss and keeps nothing (classList, childNodes, document.anchors): the getter is its only owner, and it must be freed;
- the impl keeps it itself (DOMQuad's points from construction, Element's NamedNodeMap, Document.plugins - which returns embeds' object): freeing it frees it under the impl.
A double cache - the impl keeping a copy beside the generated one (Document.implementation, form.elements, a select's options) - makes even "made per miss" untrue, so the copy has to go first.

**What Happened**: Lane keptchild1 (queue 116, GitHub #77). The sweep in tests/v8/leak2_fresh_result_wrap_failure_test.zig read every accessor of its fixtures with the realm cache's inserts failing. It pinned 42 kept children: class A, where the child outlives its owner (classList, dataset, part, attributeStyleMap, relList, DOMQuad p1-p4, Document.implementation and applets), and class B, where the whole tree stays (childNodes, children, document collections, labels). Class B's edge was a live collection's counted hold on its root, which only its own destructor releases.

**Fix**:
1. dom.same_object_cache.made / elementMade / nodeMade / madeCollection are fallible. They draw the edge FIRST; the generated getter names the child only after `try`, and the rare-data stores happen inside, after the keep.
2. The kind is DECLARED: src/webidl/codegen/same_object_children.zig lists the children made per miss, one line of evidence each, plus `collection` for those holding their owner.
   - The default is `impl_keeps` (an allowlist whose default is the safe answer, as [ruling leak2-5] has it for fresh results).
   - A reflected token list with no impl getter is made per miss by construction, so codegen emits that choice at comptime.
3. A double cache goes: Document.get_implementation keeps no copy, and the element collections an impl keeps weakly leave the generated State (`impl_kept_same_object`).
4. Live collections stay weak wherever they are cached (WebKit's model, GitHub #83): `keepCollection`, the destructor's `collectionFreed`, and `cached_<name>_generation` read through `liveChild`.
5. The sweep's known list is EMPTY, so any kept child that leaks again fails it.

**Takeaway**: **A cache must keep its child before it names it, and when the keep fails it must know whether the child is its own to free - declare that in codegen with a default of "not mine", and remove any second copy that would make "mine" a lie.**
