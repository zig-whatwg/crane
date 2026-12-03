# Testing: Close a test's agent in the Browser's end order - releaseNodeWrappers, the last drain, then the agent

**Date**: 2026-11-09
**Status** (2026-12-03, lane docfree1, ruling docfree1-2): the adapter now keeps this order itself for a host that did not - `protocol_agents.endAgent` drains the queue right after `releaseNodeWrappers`, before `forgetAgent`, so what that drain's teardowns queue (a shadow tree its host's free left garbage, a Document waiting for its detached trees) is freed by the same drain instead of being lost once the host's queue stops answering (debugging-a-fix-behind-the-branch-you-expected-changes-nothing-log-every-exit.md). A test still closes in the Browser's order when it checks what the drain freed before the agent's end.
**Lesson**: `engine.destroyAgent` ends every node wrapper but does not drain the host's deferred teardown queue, so trees whose release cascades - a host's teardown leaving its shadow root a garbage root - are queued after the last drain and outlive the test.

**Why**: Browser.deinit ends its agent in a fixed order: `engine.releaseNodeWrappers(agent)`, then `deferred_teardown.drainAll()` (asserted empty), then the sweeps, then `engine.destroyAgent`. A test page that only destroys its realm and its agent skips the drain between, and a shadow tree whose host's tree is freed late (`shadow_hosts.hostDestroyed` -> `refcount.hostGone` -> lowered -> queued) is never freed; the Crane test runner's state digest reports it as `runtime.standalone_objects: (absent) -> N: the test left it changed`.

**What Happened**: tests/v8/wrapper_walk_test.zig's scenario loops failed the state check in every mode - with the walk, without it, with no edges - so the walk was not the cause. Counting the standalone slab before and after each scenario named the two shadow-root scenarios (2 and 3 objects left). Closing the page in the Browser's order freed them.

**Fix**: A test page's `close`: `destroyWindowRealm`, `engine.releaseNodeWrappers(agent)`, `queue.drainAll()`, `engine.destroyAgent(agent)`.

**Takeaway**: **A test that makes an agent ends it the way the Browser does; when a state-check leak appears in every mode of a test, count objects per case before suspecting the code under test.**
