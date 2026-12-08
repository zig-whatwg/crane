# Architecture: A default is one record, not the first of many flagged

**Date**: 2026-12-08
**Lesson**: When a lookup answers "the default" as the first flagged entry of a list, flag exactly one entry per key; with several flagged, the answer depends on the list's order, and an unordered removal (swap-remove) lets unrelated entries reorder it.

**Why**: The engine protocol's `InspectorContext.is_default` means "the group's default context: Runtime.evaluate with no contextId runs there", and the V8 adapter's ensureDefaultContextInGroup answered the first `is_default` realm of the group in the inspector's agent-wide list. The host (src/devtools/contexts.zig) set it on every frame's main world, because CDP's auxData `isDefault` is true for each of them. Those are two different "defaults": auxData's is per frame (Blink's MainThreadDebugger::ContextCreated), the group's is one realm (MainThreadDebugger::ensureDefaultContextInGroup: the local root frame's main world).

**What Happened**: GH #213. With 5 tabs loading at once in one Browser, 10 of 60 page loads had a Runtime.evaluate without a contextId answered from an iframe (ad frames, reCAPTCHA, about:blank). The list holds every tab's realms and is edited with `swapRemove`, so when another tab's realm went (its top-level commit resets its group; its close ends its realms) the list's last entry - a loading frame of some tab - moved into the freed slot, ahead of its own tab's top realm. A later removal moved it back, so the reads flickered. A single tab never showed it, so single-tab tests never could.

**Fix**: The host marks only the tab's top-level main world as the group's default (`is_default = is_default and bc.getTop() == bc`), and auxData keeps its per-frame isDefault. The red (tests/devtools/cdp3_default_context_test.zig) uses a second tab whose navigation or close removes the list's first entry, which makes the reorder deterministic.

**Takeaway**: **A flag that a lookup treats as unique must be set on exactly one record per key; and a red for an order-dependent lookup needs the removal that reorders the list, which may belong to a different tab, session or owner than the one under test.**
