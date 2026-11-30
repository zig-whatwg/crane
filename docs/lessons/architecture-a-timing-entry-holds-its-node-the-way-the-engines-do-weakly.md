# Architecture: A timing entry holds its node the way the engines do: weakly

**Date**: 2026-11-29
**Lesson**: Before a new object that exposes a node to script picks `node_holds.MemberHold` (a strong, counted hold), read how the three engines hold that member. A performance entry's node (`PerformanceEventTiming.target`) is a weak reference in all of them, and a strong hold makes the timeline keep removed nodes alive.

**Why**: AGENTS.md says an object that keeps a node for script holds it through `node_holds.zig` or a traced edge, never a bare pointer. It does not say strong. Blink holds `WeakMember<Node> target_` (performance_event_timing.h), Gecko holds `nsWeakPtr mTarget` (PerformanceEventTiming.h) and WebKit holds `WeakPtr m_target` (PerformanceEventTiming.h). The spec's getter returns null for a node that is gone (or not exposed). A buffered entry lives as long as the Performance's buffer (150 entries), so with a strong hold an entry pins each node it ever named, and every count of a node's references reads one more.

**What Happened**: Lane bindfix2 batch 2 first gave the entry a MemberHold. The Linux gate failed tests/dom refcount_event_holds_test, "dispatch holds the activation target across the activation steps": node count 5, expected 4. The pointerdown and pointerup entries of the test's click each counted its target. No Event Timing test noticed, because none of them counts references.

**Fix**: The entry keeps `?dom.refcount.WeakRef(NodeBase)` (src/webidl/impls/PerformanceEventTiming.zig), and the getter returns null for a node that went away. refcount_event_holds_test counts 4 again.

**Takeaway**: **"Held through node_holds" is not the same as "held strongly". For each member that names a node, copy the engines' choice of strength (all three make a timing entry's node weak), and let the refcount tests be the check.**
