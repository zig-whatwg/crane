# Architecture: A detached realm's keep ends the way an attached realm's does

**Date**: 2026-12-06
**Lesson**: Once a realm is detached, a pending-activity keep that ends must still let its wrapper go. Keeps that would never end must be ended at the context's destruction. Porting Blink's rule ("a destroyed context's objects are never kept") is not an option in Crane, because Crane frees the instance with its wrapper.

**Why**: A detached realm has no strong handle into it. Its wrapper cache keeps each wrapper it would hold strongly through an edge from the realm's retained store on the global. From the realm-end split (62092f0fd) until now, that edge was "drawn once and never withdrawn" (wrapper_cache.zig syncEntry): the store was an append-only private array. Two kinds of keep therefore left objects alive for as long as script held the detached global:
- **Late:** the release came after the detach and only lowered the count. Examples: an AbortSignal timer that fired, a constructed sheet's replace() task queued behind the detach task, an IntersectionObserver whose target was collected, a streams reaction dropped when its promise was collected, a node whose element task was dropped.
- **Never:** no release was left once the document was destroyed. The work waited for a task the destroyed document never runs, for a rendering step, or for a script call. Examples: FileReader (Task.drop does not release), open RTCPeerConnection, ViewTransition (traced from its document), ResizeObserver (targets forgotten only at observe() or render).

Blink (active_script_wrappable_manager.cc ScriptWrappableIsActive: `if (asw.IsContextDestroyed()) return false;`) and WebKit (generated isReachableFromOpaqueRoots: `!isContextStopped() && hasPendingActivity()`) simply stop counting pending activity. In Blink only the wrapper goes, and Oilpan keeps the C++ object while anything references it. In Crane the wrapper's death tears the instance down. Ignoring keeps at detach would free about 60 kinds of object at a moment the collector chooses, with their work still in flight: an observer with live targets, a stalled stream reaction, a FileReader load. No type was written for that state, and it is the blocklist shape that src/AGENTS.md "Memory" warns against.

**What Happened**: Lane keepdrop1 found the class for Worker and SharedWorker (queue 231) and left it as queue 245. Lane keepaudit1 then did three things:
- Audited every keepPlatformObjectAlive user and the TaskHold, ReachableHold, Pin and streams_js.Hold users.
- Measured 46 gc_bench probes. Each cycle made an iframe, held its Window, started the operation in the frame and removed the frame. FileReader, RTCPeerConnection, ViewTransition, AbortSignal.timeout, CSSStyleSheet.replace after removal, a stalled ReadableStream, and ResizeObserver or IntersectionObserver on an unreachable target each left +1 live object per cycle.
- Repeated the probes in an attached realm as a control, which split the two kinds. AbortSignal, the stream and IntersectionObserver were 0 there, so their release does come, but late.

**Fix**:
1. **B2, in the engine adapter.** syncEntry's detached branch keeps such a wrapper in a private Set on the store (`crane:retained-keeps`, v8_Object_PrivateSetUpdate) while `shouldBeStrong` holds, and withdraws it when the reason ends. node_wrappers holdKept, detachRealm and release do the same for a detached realm's kept nodes. Edges that last for the realm's life (deferred edges, realm-tagged callbacks) keep the append-only array. The result is that a detached realm's object dies after its last keep, exactly as an attached one does, with no new lifetime state.
2. **A, per type, in an unloading cleanup step, as the browsers do at the context's destruction.** Each cites the engine function it mirrors:
   - RTCPeerConnection: WebRTC's own unloading cleanup step, closing the connection with disappear set to true; Blink ContextDestroyed -> CloseInternal.
   - FileReader: terminate the read and set state done; Blink ContextDestroyed -> Terminate, WebKit stop(). It reaches the realm's readers through a realm object list, because the step runs on a worker's thread too.
   - ViewTransition: mark done and clear the document's edges, settling nothing; Blink ContextDestroyed, WebKit stop(), Gecko Document::Destroy.
   - ResizeObserver: disconnect. Its targets are weak links.

**Takeaway**: **A hold that an engine edge keeps must be withdrawable when its reason ends, detached or not. A keep that has no release left after the document goes is ended at the context's destruction, the way the browsers' ContextDestroyed and stop() end it. Port a browser's lifetime rule only after checking what dies with the wrapper in each engine: in Crane the instance does.**
