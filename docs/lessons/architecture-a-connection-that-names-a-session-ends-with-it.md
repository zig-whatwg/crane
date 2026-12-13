# Architecture: A connection that names a session ends with it - and a command that can end its own session answers first

**Date**: 2026-12-13
**Lesson**: Whatever keeps a pointer to a session (a connection's own session, a dispatcher holding the session it runs) must be told when that session is freed, in the step that frees it: end the holder there, or defer the free until the holder is done.

**Why**: The DevTools server frees a target's sessions when the target goes (removeTarget, then detach, then freeSession). Two holders were not told. A /devtools/page/<id> connection keeps `implicit_session`, the session its messages go to. It stayed open and kept the pointer, so the next message on it was dispatched on freed memory. The dispatcher (dispatch.invoke) also reads the session after its handler returns, to build the reply. A command that removes its own target inside the handler (Target.closeTarget of its own tab not made yet: cancelPendingTab -> removeTarget) freed the session under the dispatcher.

**What Happened**: Lane cdp417, reproducing GH #417 (the CDP server stops answering after about 60 page cycles), drove the release console with one WebSocket per page. A client that sent one command on a page socket 0-1000 ms after Target.closeTarget crashed the console 20 of 20 times: SIGSEGV on the `devtools` thread in dispatch.sendError(link=0x704d), under lldb on Linux (tmp/cdp417-runs/F1). A client that kept its page sockets open leaked a descriptor and two connection threads per closed target: 124 cycles reached 130 fds and 264 threads. The red test's first run then crashed in a second place, under the poisoning DebugAllocator: a General protection fault in dispatch.invoke's `session.link.retain()`, after a closeTarget sent on the page socket had freed the very session the command ran on. Neither crash was the #417 wedge (0 of 40 short consoles wedged), but a use-after-free on the devtools thread can block it instead of faulting, if a freed link's mutex reads as locked.

**Fix**:
1. Chrome's design, from DevToolsHttpHandler (content/browser/devtools/devtools_http_handler.cc, DevToolsAgentHostClientImpl::AgentHostClosed): when the target goes, its connection gets Inspector.detached {reason: "target_closed"}, forgets its session, and is closed (ServerWrapper::Close: the TCP end, no close frame). Server.endTargetConnection does this in removeTarget, before the detach that frees the session. Chrome 157 probes (tmp/probes/cdp417/probe1-3.mjs) pinned the order. "Render process gone." comes first only when the renderer process ends: a popup sharing its opener's process gets target_closed alone, and a disposed context's tab gets both.
2. `Server.running` is the session whose Target or Browser command is being dispatched. A detach of that session releases what it holds on its target at once (releaseSession, while the target stands). Its own memory, its link, its connection's end and its page and worker halves wait for finishRunning, after the answer, so the reply goes first, as Chrome sends it (result-chrome-1.txt B). The halves wait too because each one ends the shared link: PageSession.discard at once, an attached half's DetachTask on its own thread. The first green run lost both answers that way.
3. destroySession also clears any connection still naming the session: no path leaves the pointer behind.
4. Tests in tests/devtools/cdp417_page_socket_closed_test.zig:
   - a made tab's close;
   - a page socket's own closeTarget of a pending tab (the Browser thread is held busy, so the tab is not made yet);
   - a flat session's own closeTarget and detachFromTarget;
   - a disposed context's "Render process gone.";
   - 24 seeded late commands;
   - 120 kept sockets with the server's connection threads and descriptors flat.

**Takeaway**: **When freeing an object, list every place that still names it, including the frame that is running on it now. Each must be ended by the step that frees the object, or the free must wait until it is done. "Nothing will use it again" does not hold for a socket the peer controls, or for a dispatcher that answers after its handler returns.**
