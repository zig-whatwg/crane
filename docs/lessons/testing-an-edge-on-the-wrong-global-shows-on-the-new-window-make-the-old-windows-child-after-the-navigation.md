# Testing: An edge on the wrong global shows on the NEW Window - make the old Window's child after the navigation

**Date**: 2026-12-11
**Lesson**: To prove a Window's traced edges hang on its own global object and not on its WindowProxy, make one of the OLD Window's children only after a navigation handed the proxy on, then collect and check the NEW Window's child of the same slot: a misplaced edge replaces the new Window's edge, so the loss shows there, while the old Window's child survives either way.

**Why**: A private property set through a WindowProxy lands on whichever global the proxy reaches at that moment (V8 LookupIterator::GetStoreTarget). Before a navigation that is the Window's own global, so every edge drawn then is right whatever object it was drawn through. Only an edge drawn after the proxy moved on can be wrong, and only a child made lazily (History, on first use) is drawn that late. When it is wrong, it goes to the new global in the same slot (`history`): the old Window's History is then kept by the new global, which lives, and the NEW Window's History loses its only edge. A test that watches only the old Window passes on the bug.

**What Happened**: Lane vendor1c (GitHub #146, ruling vendor1c-3 (a)) moved a Window's Location and History from a strong, name-matched wrapper-cache hold (isWindowOwned) to edges from the Window's global object (engine.traceChildChecked, which resolves a Window owner to its realm's own retained store). tests/html/vendor1c_navigated_window_edges_test.zig keeps the old realm alive through `frames[0].Function`, navigates the frame from one srcdoc to another, makes the old Window's History natively (`interfaces.Window.get_history(old_window)`), collects three times beside a DOMParser control, then reads both Windows. Its negative control drew the History edge from the browsing context's active Window - where an edge set through the proxy would go: the result was "old location: kept, new location: kept, new history: collected". The old Window's own checks all passed in that control.

**Fix**:
1. In a lifetime test of a Window's edges, include a child the OLD Window makes after its proxy went on, and assert on the NEW Window's child of the same slot.
2. Keep the old realm alive from script by something of that realm (a function of it), never by the WindowProxy, which goes on to the new Window.
3. Prove the test with a scratch build that draws the late edge from the active Window: it must fail on the new Window's child.

**Takeaway**: **A misplaced late edge robs the new Window, not the old one: make the old Window's child after the navigation and check the new Window's child of the same slot.**
