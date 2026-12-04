# Testing: A fixture with no host delivers no mutation records - prove the fixture with a control first

**Date**: 2026-12-04
**Lesson**: A tests/v8 page made with `createAgent(.{ .hooks = &test_process.no_hooks })` and a bare Window realm runs script and collections, but no host queues the mutation observer microtask, so a MutationObserver's callback never runs there - a delivery assertion in such a fixture fails for every observer, kept or not.

**Why**: "Queue a mutation observer microtask" and "notify mutation observers" reach the page through its host (the event loop a Browser gives its realms). The engine-tier fixtures build a realm with no Browser, no timer and no host hooks: records are queued on the observer, and `performMicrotaskCheckpoint` runs the engine's own microtasks, but nothing ever calls the notify step. The same holds for anything a host's event loop drives - rendering-step observers, tasks, timers.

**What Happened**: Lane worlds2's first red for GitHub #112 asserted delivery in tests/v8 after scavenges: it failed, and so did the "full collection alone" case that had never broken on a real page. A control - an observer script still held, no collection at all - failed the same way, which showed the fixture, not the bug. The tests/v8 test was rewritten to ask the registration directly (the observer's slab generation as the node's registered observer list names it), and delivery moved to a tests/html page test on a real Browser (`refcount_holders_helpers.Page` and `runEventLoopBlocking`).

**Fix**:
1. Before a red that asserts a host-driven effect (records delivered, a callback run, an event fired from a task), add a CONTROL in the same fixture: the plain case with no bug trigger. If the control fails, the fixture cannot show the effect.
2. In an engine-tier fixture, assert the engine-level state instead (an instance's generation, a registration, a wrapper slot) and prove delivery in a Browser-level test.

**Takeaway**: **A red is only red against a control that passes in the same fixture: run the no-trigger case first, or a fixture's missing host reads as the bug.**
