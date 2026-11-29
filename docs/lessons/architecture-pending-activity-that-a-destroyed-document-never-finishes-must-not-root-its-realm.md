# Architecture: Pending activity that a destroyed document never finishes must not root its realm

**Date**: 2026-11-28
**Lesson**: A hold that keeps an object "until the work ends" is a root for good when the work belongs to a document that is destroyed mid-way. "Abort a document" cancels the fetch and discards its queued tasks, so a body read, a pull or a callback chain may never settle. Such a hold must be one the realm's detach turns into an edge: the wrapper cache's counted pending-activity keep (engine.keepPlatformObjectAlive), or a realm-tagged capability. It must never be a strong engine handle of its own (engine.retainValue).

**Why**: A detached realm is collected only when no handle into it is a root ([lesson](architecture-a-detached-realm-is-collected-only-when-no-handle-into-it-is-a-root.md)). A strong handle taken "for pending activity" is a root until its owner releases it. Its owner releases it when the work ends, and the work of a destroyed document need never end: nothing settles it, and so nothing releases it. Blink makes the same rule explicit: pending activity stops counting once its execution context is destroyed. BodyStreamBuffer::ContextDestroyed cancels its consumer and clears its keep_alive_, and the body consumers check IsContextDestroyed before they settle.

**What Happened**: The bug-finding run's handle gate kept the html/cross-origin-opener-policy/iframe-popup-* family on its baseline, leaking intermittently (+1 object global, +25..39 wrapper cache entries). Lane hleakoac1, batch 2, ran each file alone plus a trailer, 32 times, and took a heap snapshot at the trailer only (a probe patch: CRANE_HEAP_SNAPSHOT_AT). 7 runs leaked, and each leaked realm had exactly three (Global handles) roots:
- a Response whose body stream was locked by a reader;
- a pending promise awaited by an async function;
- a pending promise with Crane's native then-handlers.
The source was the dispatcher executor's `await (await fetch(u)).text()` loop, caught by the test's close() or frame.remove() between the response's handover and its body's end. The cancelled fetch's stream news is acted on in a task of the destroyed document, which never runs, so the read never settled. Three holds then rooted the realm:
- fetch_body.FullRead kept the Response by a same_object.Pin (engine.retainValue);
- its js.Deferred kept the text() promise by a handle of its own;
- fetch_body.PipeStream's pull Deferred kept its promise the same way.
The red tests read "popup records 1 -> 7, native contexts 2 -> 8" (tests/html/hleakoac1_closed_popup_window_test.zig, with text() of a Response whose stream never closes). The network-path Crane test is crane/hleakoac1-closed-popup-pending-body-gc.html, which closes a popup while its body trickles in: there a WeakRef to the closed popup was never cleared.

**Fix**:
- same_object.Pin takes the counted pending-activity keep, making the wrapper first when there is none. While the realm is attached, the wrapper cache keeps the wrapper strongly, exactly as the handle did. Once the realm is detached, WrapperCache.detach and syncEntry keep it from the realm's own global, an edge.
- Its release is generation-guarded, and skipped once the wrapper is gone. The collector may take a detached realm's kept wrappers before a refused task (a FileReader's) ends the work.
- js.Deferred.handOver releases a Deferred's own promise hold once the promise has been handed out. While pending, the realm-tagged capability holds it.
- Every Pin user gets the change. Four native tests pin that pending activity still keeps its object through collections while attached: a body read, a FileReader read, an XMLHttpRequest, and a fetch() signal.
- The other untraced js.Deferred uses in src/dom/streams_*.zig can root a detached realm the same way when their work stalls at a destroy; they are queued with the integrator.

**Takeaway**: **"Held until the work ends" is "held forever" for work a destroyed document never finishes. Make every pending-activity hold one the detach turns into an edge (the wrapper cache's keep, a realm-tagged capability), never a strong handle of its own, and expect its release to come after its wrapper is gone.**
