# Architecture: A pending-activity hold ends with its context, not with the tasks in flight

**Date**: 2026-12-05
**Lesson**: A keep that only a task's run releases outlives its document whenever the task is dropped or never comes; end it at the owner context's destruction, as the browsers do, and the task can then be dropped anywhere with nothing to release.

**Why**: HTML's "destroy a document" removes the document's tasks without running them (step 5). Crane's Worker released its pending-activity keep only from task runs: its worker's end, the last delivered message (`releaseWhenIdle`), the start failure's `error` task. A SharedWorker released its keep only from its start's outcome. When the frame went, those releases came late or never:
- A task that ran anyway could not deliver, because a detached realm refuses `runTaskInRealm`, so the Worker's outside queue never emptied.
- The start failure's task was dropped by the destruction itself.
- The worker's end, and a SharedWorker's start report, arrived after the frame's realm was detached.

A late release does not help either. On a detached realm, `wrapper_cache.syncEntry` keeps every strongly held wrapper from the global's retained store, and a later release (pending activity back to 0) does not let go. So any keep that ends after the detach leaves its object alive for as long as the detached global lives, for example while a parent holds the frame's `contentWindow`. The integrator queued the bug class beyond Worker and SharedWorker as item 245.

**What Happened**: GitHub #136 (queue 231) asked to convert MessagePort notifications and worker error reports to global tasks of the receiving Window. Lane queuetask1 had kept them document-less, because their runs released engine keeps and a drop, which may run on any thread, cannot call the engine. The brief proposed an owner-thread "dropped by the loop" callback. Before designing it, lane keepdrop1 read how the engines release such a hold:
- Blink's `ActiveScriptWrappableManager` (active_script_wrappable_manager.cc `ScriptWrappableIsActive`) ignores `HasPendingActivity()` once `IsContextDestroyed()`.
- Blink's `MessagePort::ContextDestroyed` closes the port, and `DedicatedWorker::ContextDestroyed` terminates (`asked_to_terminate_`). Blink's detached frame queues even drain their tasks, which then bail.
- WebKit's generated `isReachableFromOpaqueRoots` asks `!isContextStopped()` first, and `Worker::stop` terminates.

So no engine releases a hold by running or dropping the tasks in flight. A drop hook could not have fixed the Worker cases either: no task was in flight, or the release it made came after the detach. Reds (tests/html/kd1_cross_thread_drop_test.zig), each live 1 after gc at main with the frame's Window held:
- a removed frame's Worker whose message was in flight;
- one whose start-failure task was dropped with the frame;
- a SharedWorker whose start was reported while its frame went;
- a Worker whose error report reached a removed owner.

**Fix**:
1. Worker's unloading cleanup step (`endWorkersOf`) now ends each Worker object of the realm. It marks it terminated, empties and unbinds the outside port ("terminate a worker" step 4), and releases its keep. It finds them through the realm object list `.dedicated_workers`.
2. SharedWorker now owns its construction keep through a `kept` flag. Its start's outcome, the manager steps' end (`OwnerSteps.release_keep`) or a global teardown step (`.shared_workers`) ends it once, whichever comes first.
3. With the holds ending at destruction, port notifications (`port_channels.Owner.global`) and worker reports (`OwnerWorker.global`) name the receiving Window. They are kept while the page is cached and dropped once it is gone, and the drop frees only bytes. The hand-made `EnableWhenActive` re-queues are gone.

**Takeaway**: **When a keep's release lives in a task's run, every drop of that task is a leak, and so is every release that comes after the realm's detach. Release holds where the browsers do, at the owner context's destruction (Blink IsContextDestroyed, WebKit isContextStopped), before the detach; then a task needs no engine-touching drop path at all.**
