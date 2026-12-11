# Architecture: A cache of style-derived layout must re-read what it read - the DOM tree version is not enough

**Date**: 2026-12-10
**Lesson**: A cache of anything derived from computed style (an inline formatting context's collapsed white space, a box type) is valid only while the DOM tree version AND every style fact it read are unchanged. Record the elements it consulted with the values it read, and compare them on reuse.

**Why**: The DOM tree version (dom.refcount.treeVersion, Blink's dom_tree_version_) moves on every insertion, removal, attribute and character data change. Computed style also changes with no DOM mutation: a rule inserted through the CSSOM, a dynamic state (:defined, :checked, a custom state) or an animation. Since lane stylerecalc1 b7, a state change no longer even moves the style engine's generation: it invalidates only the elements that read it. A per-document style counter is therefore no key, and a tree-version key alone serves stale layout. Blink has a layout tree to mark (NeedsCollectInlines on the LayoutBlockFlow that keeps the InlineNodeData); Crane draws nothing, so it has to ask again.

**What Happened**: Lane crt1 batch B (GH #61): Selection.modify laid out a block's whole inline formatting context on every call (visible_position.zig's Context lived one call). That cost 17.6 ms per call at 1,000 Text nodes, and crane/sl2-cost-* timed out. The cache keys on the document, its slab generation and its tree version, checked once per call. Each entry also records the facts the builder read of each element: box, display: contents, out of flow, rendered, white-space. A reuse reads them again (InlineRoot.facts). The guards test what a tree version cannot see, between two moves: a :defined change (customElements.define) and a white-space rule added with insertRule. A Text's data, a class change and nodes removed and inserted again are tested too.

**Fix**:
1. Key on what moves with the DOM (the tree version, the document's identity), checked once per use.
2. Record every element whose style the cached work read, with the values read. Re-read and compare them on reuse; the cost is the number of elements, not the number of Text nodes.
3. Never free an entry the current call is using: check the key once per call, and lay out in the call's own arena when every slot is in use by that call.
4. Follow a cached node pointer only while the tree version matches: no node is freed before a removal moves it.

**Takeaway**: **The DOM tree version says the tree is the same, not that its style is: a style-derived cache records the facts it read and reads them again before it trusts itself.**
