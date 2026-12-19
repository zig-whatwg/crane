# Architecture: State a message is judged by changes in the message's own channel

**Date**: 2026-12-18
**Lesson**: When a thread decides how to treat a message by reading state that another event changes, that change has to reach the decision through the message's own channel. If it does not, a thread that gets to the message late reads the state after the change, not as it was when the message arrived. The same holds for the end of a session: end its outgoing link on the thread that answers the detach, before the detach's event is queued.

**Why**: A page session's commands are posted from the devtools thread into the Browser thread's session channel. The page session decides whether to hold a command when the Browser thread runs it, by reading the tab's record of navigations in flight. A navigation ended that record directly, inside its commit or abort on the Browser thread. The Browser thread takes a navigation's response at the next task boundary, ahead of every queued and posted task (event_loop `runBetweenTasks`, GH #220). So a starved thread could take the response and end the navigation before it reached commands posted during the navigation:
- a command that arrived mid-navigation then ran unheld, in the new document;
- a detach posted after it ran later still, and found nothing to drop.

In Chrome the arrival, the hold (pending_messages_), DidFinishNavigation and the detach all happen on the UI thread, in one order. In Crane's two-thread split, the session channel is the only order the devtools thread and the Browser thread share.

A second order had the same shape. The page half's answers went out on its own link until its DetachTask ran on the Browser thread. A command posted just before a detach could therefore answer after the client had received Target.detachedFromTarget.

**What Happened**: GH #613. fw2 'held commands are dropped when it detaches' failed 9 of 200 runs at the Linux load floor ('ran' = "yes"). A scratch trace of the hold, release, detach and milestones, dumped only by failing runs, showed one chain in every failure:
- the evaluate was posted at 18.3 ms, and the DetachTask at 18.4 ms;
- the navigation was ready to commit at 24.1 ms and committed at 26.2 ms;
- the evaluate ran at 30.4 ms with no navigation recorded, so it was not held;
- the detach ran at 36.9 ms.
The detached session's answer reached the client after detachedFromTarget.

A first deterministic red that blocked the Browser thread passed on the old code. A second trace showed why: for a document, the commit comes a turn after the response, so the queued commands ran first. A 204's end (`aborted`) comes at the boundary that takes the response, and that red failed every run.

**Fix**: In src/devtools/held_commands.zig and domains/page.zig, the record marks a navigation ended (`markEnded`) and posts `NavigationEnd` through `host_bridge.postSessionMessage`. That message takes the navigation out of the record and schedules the releases. Until it runs, the tab holds, so a command and a detach that came before the end are treated in their order.

In src/devtools/server.zig `detach`, the page half's link ends before the event is queued. In outbound.zig, `SessionLink.end` sets the flag under the Outbound mutex, where `send` reads it as it queues, so an answer is queued before the event or dropped. A stress test races the two.

Tests are in tests/devtools/fw2_navigate_holds_commands_test.zig. A Browser-thread blocker (BrowserHost.post) returns once the navigation's response is waiting (`hasNavigationNews`).

**Takeaway**: **A decision made when a message runs reads the state as the receiving thread last changed it. Put the change into the message's own channel. When a peer is told a session is gone, end the session's output on that same thread first, under the lock its sender queues with.**
