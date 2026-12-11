# Architecture: Steps the spec runs in parallel are not tasks; queued behind the page, each one costs a whole queue

**Date**: 2026-12-10
**Lesson**: A step HTML runs "in parallel" that Crane runs as a FIFO task on the page's thread waits behind every task the page has queued. A navigation has several such steps in a row, so on a page whose tasks each run long, navigating away took about three and a half queue lengths. Chrome takes one task to commit, and a cross-site navigation in Chrome does not wait at all.

**Why**: Crane runs the browser and the renderer on one thread, the Browser's. The browsers run a navigation's request, its response and the session history's bookkeeping in the browser (or parent) process. Only the commit reaches the page's thread, and Chrome sends even that as an urgent message the renderer runs ahead of the page's queued tasks (RenderFrameHostImpl::MakeUrgentMessageScopeIfNeeded; should_prioritize_ipc_tasks). Crane had queued every one of those steps with the page's FIFO: the host's command, the network's news (pumped once per turn, after the whole drain), runCommit, the traversal queue's service task and the commit's own task.

**What Happened**: GH #220 (reddit.com could not be navigated away from). Floods of short tasks did not reproduce it: setTimeout(0) chains, postMessage loops, fetch loops, more fetches than the host's connections and an infinite scroll all navigated away in 3-121 ms. Only tasks that each ran long did, because the cost is per queue length, not per task. With 4 chains of 500 ms tasks, navigating away took 6.4 s by the address bar, 6.5 s by Page.navigate and 8 s by the console's `.open`, against Chrome's 2.25 s (one queue) same-site and 9 ms cross-site. A CDP event timeline placed each wait.

**Fix**: lane busynav1, [rulings busynav1-1, -3]. The window event loop runs a `between_tasks` lane at every task boundary, ahead of the page's queued tasks. It holds three kinds of work:
- steps queued as `TaskSource.in_parallel` (the navigate algorithm's after its synchronous part, runCommit, the traversal queue's service);
- urgent posts (`TaskSink.postUrgent`: the browser's navigation commands - BrowserHost.navigate/reload/traverse, Page.navigate/reload/navigateToHistoryEntry, the console's `.open`);
- a pump of the network when a navigation's exchange has news.

The page's tasks keep their order among themselves. The one wait left behind them is the commit's unload and activation, a global task as the spec and Gecko have it. A script that never yields is stopped after 1 s on every browser-UI path (GH #130's tab-scoped abort).

**Takeaway**: **"In parallel" means "not a task of the page's event loop". On a thread the page shares, run such steps between tasks, never queued behind the page. Every step queued as a task costs a whole queue. Reproduce queue-bound bugs with tasks that run long, not with floods of short ones.**
