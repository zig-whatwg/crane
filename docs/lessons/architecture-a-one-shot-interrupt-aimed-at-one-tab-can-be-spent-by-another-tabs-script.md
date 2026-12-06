# Architecture: A one-shot interrupt aimed at one tab can be spent by another tab's script

**Date**: 2026-12-04
**Lesson**: Every tab of a Browser shares one thread and one engine agent. So an engine interrupt asked for "tab T's running script" runs at the next interrupt check of whatever script runs next, which may belong to another tab. Back each request with something that acts where T's queued work starts. Never let it keep aborting later scripts.

**Why**: engine.requestInterrupt (V8's Isolate::RequestInterrupt) runs its callback once, at the next interrupt check of the agent's running script, and knows nothing about tabs. BrowserHost.ScriptAbort reads the entry realm's tab inside the callback and aborts only when the tab matches. A request the interrupt finds in another tab's script has to be dropped there: re-arming it would interrupt that tab at every stack check, and an abort that waits for T's next script ends a script that is not the hung one.

**What Happened**: Lane cdpworker1 (GH #130) went red to green on the first seven hung-tab tests, then the stress test hung.
- A while(true) Runtime.evaluate on tab A was queued just before Target.closeTarget(A). The close's interrupt fired first in a script of a tab that was being created (entry realm: the new tab), so the request was dropped.
- The queued evaluate then started and looped for good, and the CloseTabTask waited behind it.
- The first fix, aborting at once on Page.navigate, failed the other way. With the tab busy but not hung, the interrupt reached the new document's own host script and killed it (fw2_navigate_holds_commands_test).

**Fix**:
1. Keep the interrupt one-shot and decide inside it, by the entry realm's tab. A request that finds another tab's script is dropped, and so is any left when the thread next runs between tasks (the settle task).
2. Back closeTarget with the close itself: the tab's page sessions are marked `closing`, and their queued messages are dropped where they would run (browser_side.MessageTask). This is also Chrome's outcome: a closed tab's detached session never runs its commands.
3. Ask Page.navigate's abort only once the tab's script has held the thread past a bound (Server.navigate_hang_ms, 1 s). A marker goes ahead of the navigate; if the marker has not run by then, the thread is held.

**Takeaway**: **On a thread several tabs share, an interrupt is a request for "the script running now", not for a tab: pair it with a check where that tab's queued work starts, and never let it carry over to the tab's next script.**
