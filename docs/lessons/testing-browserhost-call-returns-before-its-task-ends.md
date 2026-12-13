# Testing: BrowserHost.call returns before its task ends

**Date**: 2026-12-13
**Lesson**: `BrowserHost.call` wakes its caller as soon as the command returns. The task's end-of-task steps run afterwards: its microtask checkpoint, the heap purge, and the localStorage checkpoint. A test that acts on another Browser right after a call must first run one more command on the first Browser (`settle`).

**Why**: `CalledCommand.runTask` runs the command and then calls `done.set()` from inside the posted task. The loop runs `checkpointAfterTask` (`endOfTask`) only after `runTask` returns (`EventLoop.runPostedWith`). So the test thread is already running while the Browser's thread is still ending the task. Tasks on one Browser's thread run one after another. When a second command's `call` returns, the first task's end has therefore finished, and anything that end posted to other Browsers' sinks is queued ahead of every later command.

**What Happened**: GH #413, #413-5b, lane conc1. localStorage writes now reach the Profile's shared area at the end of the writer's task (Firefox's stable state). After that change, these tests failed:
- tests/html/conc1_profile_storage_test.zig: "one Browser sets, the other reads", and the two-writer race;
- tests/html/conc1_profile_storage_cache_test.zig: "another Browser's clear empties a copy", and "getItem completes while another thread holds the lock".

They had assumed that a write was everywhere once `call` returned. In the lock test, the test thread took the shared lock while the writer's end-of-task checkpoint still needed it. The writer's thread blocked, so the next command never ran.

**Fix**: Each test file's `truthy` now runs `settle(host)` after the command: a no-op `Job` through the same `call`. Every helper built on it then returns only after the host's task has fully ended. Cross-Browser orderings hold again, because the writer's notices sit in the readers' sinks before their next command.

**Takeaway**: **A `call`ed command's return is not its task's end. Before another thread depends on what the end does (microtasks, checkpoints, notices to other Browsers), run one more command on the same Browser.**
