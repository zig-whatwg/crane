# Architecture: A counted hold back on an owner that keeps you natively is a cycle

**Date**: 2026-12-10
**Lesson**: Before giving a child a counted hold on its owner (node_holds.MemberHold, the live-collection root hold), check how the owner keeps the child. If the owner keeps it natively for life (a KeptChild in its state), the pair is a native cycle that no collection breaks; only an owner whose keep is weak (the generated [SameObject] cache's `keepCollection`, WebKit's shape) can be held back.

**Why**: Crane's live collections hold their root with a counted reference (WebKit's `Ref<ContainerNode> m_ownerNode`), and that is safe because the root's own cache of them is weak: a collection lives while its wrapper does, and its destructor releases the root. `document.all` was different. Document.get_all kept its HTMLAllCollection in the Document's state for the Document's whole life (`all_collection_kept`). Giving that collection the same counted hold as an HTMLCollection made the Document wait on the collection and the collection wait on the Document.

**What Happened**: Lane survey1 (GH #308) gave HTMLAllCollection a root so `document.all.length` could count elements, copying HTMLCollection's `MemberHold` root. Every functional test passed. The full native gate's tests/v8/leak2_fresh_result_wrap_failure_test then failed: its sweep reads every accessor of a set of constructible objects with their wraps failing, drops the object, collects, and counts platform objects owned by nothing - `new Document().all` left one. The fix kept the root as a `live_collections.Link` (instance and slab generation): the ownership the collection had before it had a root. Moving the keep to the generated cache instead (so the counted hold is safe) is a codegen same-object change, filed separately with a pin test, since no test could show the difference yet.

**Fix**:
1. Read the owner's getter: does it keep the child itself (`made`/`handOut` on a KeptChild, `.impl_keeps` in the generated getter), or does the generated cache keep it weakly (`madeCollection`, `.per_miss`, a `cached_<name>_generation`)?
2. Only in the second case take a counted hold back; otherwise name the owner by a generation-checked link.
3. Run the leak2 sweep (it is in `zig build test`) before calling an ownership change done: functional tests cannot see an object owned by nothing.

**Takeaway**: **A child may hold its owner only when the owner's hold on it is weak; a native keep both ways is a leak the sweep finds and no functional test does.**
