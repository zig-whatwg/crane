# Spec Compliance: A document opened during its own load event never loads again; one opened later does

**Date**: 2026-12-03
**Lesson**: Whether document.close() fires load at the window depends on WHEN document.open() ran. If it ran while the document's load event was being dispatched, no load fires. That covers the window's load listeners, the container's load listeners, the first pageshow listeners, and the microtasks any of them queue. If it ran in a later task, the document loads again: load fires at the window and then at the iframe. A probe that names a moment ("already loaded") without testing both moments reports half of this.

**Why**: HTML has no such rule. "The end" step 11 fires load whenever a parser stops, and its only guard is the "mute iframe load" flag. That flag mutes the iframe element's event, not the window's, and once set it stays set. All three engines instead carry a per-document "load event in progress" state, and open() reads it:
- Blink: Document::ImplicitOpen resets load_event_progress_ to kLoadEventNotRun unless it is kLoadEventInProgress, a state that spans DispatchLoadAndPageshowEvents (window load, the owner's load, pageshow).
- Gecko: Document::Open sets mSkipLoadEventAfterClose = mLoadEventFiring.
- WebKit: Document::implicitClose skips the load while m_processingLoadEvent.

whatwg/html#4292 ("mute iframe load doesn't accurately capture what UAs do") has been open since 2019.

**What Happened**: Lane queuetask1's probe ran open/write/close in a microtask of an iframe's load listener. That is inside the frame's load event, and every browser fired no load. Its native test ran the same steps from a later task, where all three browsers DO fire load. Chrome and Safari fire it synchronously inside close(), even for a frame removed right after; Firefox fires it after close() and drops it with a removed frame. Lane docclose1's probe (Chrome 157/158, Firefox 161, Safari 27.0.1, pages p166 to p166d) mapped every moment. In a later task, Chrome alone also fires a second pageshow. Crane fired load in every case. When open() ran inside the frame window's own load listener, Crane also fired a second iframe load and an early pageshow, nested inside close(). And because Crane kept HTML's mute flag set, it muted the iframe load of a later reopen, which all three browsers fire.

**Fix**: Lane docclose1 keeps the document's `in_load_event` set from the window's load through the container's load event steps and pageshow (Blink's and WebKit's span; Gecko's ends before pageshow). Every open now assigns two flags. `load_aborted` is set to whether that span is in progress, and completeLoading's existing branch for it makes the document "complete" and fires nothing else. `mute_iframe_load` is set to "iframe load in progress", so the mute does not outlive the open. No new field was needed. crane/docclose1-open-during-load-event.html pins it, eleven cases, red 7 of 8 at main (the first eight).

**Takeaway**: **When a probe asks whether an event fires "after X", run X at each moment the engines distinguish: inside the event being dispatched, in a microtask of it, and in a later task. One of them alone answers a different question.**
