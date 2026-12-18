# Architecture: A listener that keeps a signal as state breaks every borrowed use of the signal

**Date**: 2026-12-17
**Lesson**: When a listener starts keeping a platform signal's level as state, every place Crane posts that signal for some other purpose leaves the listener stuck at that level.

**Why**: Until GitHub #590, every listener of the `memory_pressure` PlatformEvent acted once and forgot it: the collection, the heap's relief, the allocator's release, the worker collections, the Profile's caches. So posting the event was a safe way to ask for any of those effects. `Browser.releaseIfNoTabLeft` (GH #138) did exactly that through `Browser.notifyMemoryPressure(.critical)`, to give back the memory of a Browser whose last tab had closed. Nothing about that is memory pressure. The OS posts a level only when it changes, and a level stays until the next event. Once one listener keeps the level, a borrowed post sets a level that no event will ever lower.

**What Happened**: The back/forward cache was given the level as state ([ruling bfm1-1]): it keeps no page while critical and at most 3 at a warning, until the level changes. Chrome (stateful memory pressure), WebKit (`canCache` refuses while critical) and Firefox (eviction repeated while critical) all keep their cache down while the level lasts. The design review listed every poster of the event: the platform's observers, CDP's Memory.simulatePressureNotification, and `releaseIfNoTabLeft`. The last of these is not a level at all. Left as it was, a Browser whose last tab closed would have kept no back/forward cache page for every tab it opened after, for the rest of its life. Chrome DevTools MCP never disposes its isolated contexts, so this is a real pattern.

**Fix**: The level-free use got its own path. `PlatformEvents.releaseMemory` posts the critical tasks without the level, and `releaseIfNoTabLeft` calls it. A guard test pins this: tests/html/bfm1_memory_pressure_bfcache_test.zig, "the memory a Browser gives back when its last tab closes is no memory pressure: its next tab keeps pages".

**Takeaway**: **Before a listener keeps a signal's level as state, find every poster of that signal and give each use that is not the signal its own path. A borrowed signal is harmless only while every listener forgets it.**
