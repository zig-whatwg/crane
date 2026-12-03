# Debugging: A fix behind the branch you expected changes nothing - log every exit of the path first

**Date**: 2026-12-03
**Lesson**: When a fix for the failure you expected leaves the failure exactly as it was, the code never reached your fix. Before writing the next one, log every exit of the path - each early return, with the state it tests - and take a stack at the events that matter.

**Why**: A function with several early returns can leave at any of them, and from outside each exit looks the same: here, the object leaks. A theory reconstructed from one reading names the exit you expect. A fix written to that theory goes behind it and never runs.

**What Happened**: Lane docfree1's fix 1 makes a garbage Document wait for its detached trees, and the last tree's free queues it again (`refcount_teardown.queueWaitingDocument`). Six tests/v8 tests then left one Document alive (`runtime.standalone_objects: (absent) -> 1`). The escalation's theory was that the tree went in the agent's final collections, after the queue closed, so the requeue's push was refused. 7736c32ba freed the Document inline on a refused push, and the counts did not move. A trace then logged every exit of `queueWaitingDocument` with the queue's state, plus a stack at the Document's wait and at the last tree's free:
- Both events ran in `protocol_agents.endAgent`'s drain AFTER `forgetAgent` (protocol_agents.zig:998). Nothing ran in the final collections.
- The requeue's queue lookup answered null, one branch before the refused push. `deferredTeardownOf` does not answer a host's queue once its agent's end has begun, and that branch cleared the flag and returned.
- The test agents ended without Browser.deinit's order (releaseNodeWrappers, the last drain, then destroyAgent). The adapter's own fallback drain ran after the agent was forgotten, where every cascade was lost: a requeued Document, or a shadow tree that its host's free left garbage. The 11-09 lesson about closing a test's agent (testing-close-a-test-agent-in-the-browsers-end-order.md) was the same class.

**Fix**:
1. One log line per exit of the path, each with the state that exit tests (flag, instance, cleanup started, queue found or not, closed). Add a stack at the two events: the wait and the free that should end it. The launcher keeps only the end of a failing test's output, so for the whole trace run the test executable directly. Run without `--listen`, it runs every test of the file with its output intact.
2. endAgent drains the queue right after releaseNodeWrappers, before forgetAgent, which is Browser.deinit's order (ruling docfree1-2). A cascade of that drain is queued again and freed by the same drain.
3. The exits that can no longer be reached log an error ("refcount: ...", which fails a unit test) instead of dropping the Document silently. The inline free went: it ran inside another node's release.
4. A red test pins the order: tests/v8/deferred_teardown_test.zig, "a Document whose slice waited for a detached tree of it is freed by its agent's end, when its host did not drain first".

**Takeaway**: **A fix that changes nothing was never reached: log every exit of the path, not just the one you expect, before writing the next fix - and make an exit that should be unreachable loud, not silent.**
