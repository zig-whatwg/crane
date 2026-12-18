# Spec Compliance: A cached document's navigable shows another document - a step that reaches it through "node navigable" reads the wrong one

**Date**: 2026-12-18
**Lesson**: When a spec step reaches a document's state through its node navigable ("the navigable's active document", "the navigable's active session history entry"), check what the step does for a document that is not fully active. For a page in the back/forward cache, the navigable shows another document, and the step reads or writes that document's state.

**Why**: Most of HTML's navigation algorithms were written for the document a navigable shows. Back/forward cache eviction is the one place where the user agent acts on a document its navigable no longer shows ("destroy a document and its descendants" step 1, for a document that is not fully active). Any wording there that goes through the navigable lands on the page now shown.

**What Happened**: GitHub #592. A page the cache kept and then evicted reported no not restored reasons after a traversal back. HTML's eviction step does run "build not restored reasons for a top-level traversable and its descendants", but given the document's node navigable. That build starts from the navigable's ACTIVE document, and its last step writes the navigable's ACTIVE entry's document state. Read literally, it rebuilds the shown page's reasons and leaves the evicted entry with the empty tree its unload made. That is exactly the bug Crane had. Chrome, measured in 159 and read in render_frame_host_impl.cc EvictFromBackForwardCacheWithFlattenedAndTreeReasons, writes the evicted entry's own tree. Filed as whatwg/html#13471.

**Fix**: The cache's step that decides an eviction records the reason on the evicted page's own document state (KeptPage.document_state; JointHistory.addNotRestoredReason). It adds the reason to the tree the page's unload built, because a kept page's frame tree can no longer be walked: its iframes' navigables are parked off the navigable. The deviation is stated in the code and in docs/deviations.md.

**Takeaway**: **For a document in the back/forward cache, "its node navigable's active anything" is another document's: key the step on the document or its own document state, never on the navigable.**
