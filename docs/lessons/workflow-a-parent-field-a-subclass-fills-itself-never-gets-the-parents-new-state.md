# Workflow: A parent field a subclass fills itself never gets the parent's new state

**Date**: 2026-12-10
**Lesson**: When you add state to an interface's construction (MouseEvent's modifier state beyond its four attributes), find every descendant that builds the parent's part itself instead of through the parent's construction chain, and every sibling that keeps its own copy of the same rule - each one silently misses the new state.

**Why**: Crane's generated construction chain runs each level's `initOwn` in turn, but older impls fill their ancestor's generated fields directly (`state.base.own.ctrlKey = ...`). A step added to the ancestor's own construction never runs for them, and nothing fails to compile. A rule implemented once per interface (a getModifierState table in KeyboardEvent, MouseEvent and TouchEvent) drifts the same way.

**What Happened**: Lane survey1 (GH #308) implemented MouseEvent.getModifierState with the per-key browser majority. DragEvent went through MouseEvent's construction arguments and worked; PointerEvent and WheelEvent filled MouseEvent's fields in their own constructors, so `new PointerEvent(t, {modifierNumLock: true}).getModifierState('NumLock')` stayed false - found only because the Crane test covered the descendants. TouchEvent had a third table that still followed the old rule. The fix: one helper (`dom.modifier_state`) used by all three event types, and one more step on MouseEvent's existing construction hook (`dom.event_construction.setMouseModifierState`, beside `setMouseRelatedTarget`) that PointerEvent and WheelEvent call.

**Fix**:
1. `grep -rn "state.base.own" src/webidl/impls/` (and `.base.base`) for the ancestor's fields: every hit is a constructor that bypasses the ancestor's steps.
2. Grep for the member name across impls (`call_getModifierState`) to find the copies of the rule.
3. Put the rule in one src/dom helper; give the bypassing constructors a hook step the ancestor installs; test each descendant in the Crane test, not only the ancestor.

**Takeaway**: **New state on a parent interface reaches only the subclasses that construct through it: grep for the ones that fill the parent's fields themselves, and for sibling copies of the rule, before calling it done.**
