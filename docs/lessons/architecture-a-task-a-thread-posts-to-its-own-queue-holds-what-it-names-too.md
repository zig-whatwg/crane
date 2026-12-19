# Architecture: A task a thread posts to its own queue holds what it names too

**Date**: 2026-12-19
**Lesson**: A task posted to a queue that other threads also post to must hold every record it names, even when the posting thread owns the record and runs the queue: a teardown another thread queued earlier runs first, and the record can end before the task runs.

**Why**: The DevTools record of a Browser (BrowserSide) is reference counted (GH #199): every task posted to the Browser's thread that names it holds it. The rule was written as "every task the DevTools thread posts". GH #613 added a task the Browser's OWN thread posts to the session channel: a navigation's end (domains/page.zig NavigationEnd). It named the record and did not hold it, because "the Browser's thread posts it and runs it". The session channel is shared. The server's stop queues the record's uninstall in it from the DevTools thread, then lets go of the record once the uninstall has run, and the embedder's Browser runs on. A navigation that ends between the uninstall's post and its run queues its end behind the uninstall. The end then runs, or is dropped when the Browser ends, after the record is freed. It read the freed record's allocator to free itself.

**What Happened**: GH #634. tests-devtools crashed once, on Linux, in mcp4_network_rules_test, inside the allocator's free called from NavigationEnd.run (`defer task.side.allocator.destroy(task)`). The test's last Page.navigate failed (an offline rule), its fixture then stopped the server and the Browser. Lane nav634 made the order deterministic, with the poisoning DebugAllocator:
1. Hold the Browser's thread with a task.
2. Start the server's stop on another thread, and wait until the uninstall is in the session queue (the queue's length, read under its lock).
3. Queue a session message behind the uninstall that waits until the stop has returned, so the record is freed when it returns.
4. Release a gated 204 response, and let the held task return once the response waits at the network's door. The boundary after it ends the navigation ahead of every posted task, so the end is queued last.
The fix takes a reference at the post and releases it after the run or the drop, freeing the task first.

**Fix**:
1. State an ownership rule by the queue, never by who posts: "every task queued on X that names R holds R".
2. When a thread posts to a queue it runs itself, ask what other threads can queue ahead of the task, and what each of those can end.
3. In run and drop, read the fields, free the task, then release the record (lesson: a defer that frees through an owner's field).
4. To make the order deterministic: hold the consumer, wait for the teardown in the queue, put a gate message behind it that waits for the free, then cause the post.

**Takeaway**: **"I post it and I run it" does not make a record safe to name: anything another thread queued ahead of the task runs first. Hold what the task names, whoever posts it.**
