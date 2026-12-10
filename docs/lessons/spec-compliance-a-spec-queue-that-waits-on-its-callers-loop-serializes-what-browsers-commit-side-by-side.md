# Spec Compliance: A spec queue that waits on its callers' event loop serializes what browsers commit side by side

**Date**: 2026-12-10
**Lesson**: When a real page is slow inside a spec-faithful structure, count the event-loop tasks each item of it waits for, multiply by the number of items, and compare that with what each browser serializes. HTML's session history traversal queue can be stricter than any engine.

**Why**: HTML runs "finalize a cross-document navigation" for every navigable of a traversable on that traversable's session history traversal queue, one at a time. Each "apply the history step" there waits for:
- its change job's task (steps 12 and 14);
- the unload in "deactivate";
- the nonchanging navigables' tasks (steps 18-19).

For a frame still on its initial about:blank, all of those are tasks on the CONTAINER's event loop, because the frame's active window is the about:blank's. So a page whose loop stays busy commits the frames it inserts several of its own tasks apart, one after another. That holds even with a truly parallel queue; Crane's queue, run from service tasks, needed 6 turns per frame. No engine orders frame commits this way:
- Chromium records each frame's commit when its renderer reports it (NavigationControllerImpl::RendererDidNavigate).
- Gecko records it when the frame's process does (CanonicalBrowsingContext::SessionHistoryCommit).
- WebKit implemented the spec's queue in October 2026 (bug 326453) and scoped it to traversals.

**What Happened**: GH #218 reported that nytimes.com never fired its load event and that 13 ad frames still showed their initial about:blank after their documents had arrived (HTTP 200). The issue read like a commit step that failed. A load_delay trace, plus one-line traces at each navigation step, showed that every commit succeeded, but late:
- response to commit task: median 0.8 s;
- finalize appended to its job: median 44.8 s, with the queue 44 items deep at 90 s;
- 27 of 46 frames uncommitted when the 90 s limit ended the run.

The page's thread was 100% in its own script, so each queue hop waited a turn of seconds. A Crane test with 12 cross-origin frames and a container busy in 50 ms tasks saw Crane load them at busy tasks 5, 11, 17, ... 71 (spread 66). Chrome 157, Firefox 161 and Safari 27 loaded them within one or two tasks (spread 0-1). Same-origin frames, which share the busy loop in every browser, behaved the same way. The integrator's first guess was that Crane's emulation of the parallel queue was the cause (lesson: a parallel queue run from loop tasks is late by a task per item). Counting the spec's own waits showed that the spec's way cut the turns per frame from 6 to about 2-3 and was still serial, so it became a golden-rule-2 call.

**Fix**: [ruling frame1-1], whatwg/html#13409. A child navigable's cross-document navigation commits from its own response's task, beside the queue (apply_history_step.commitsBesideQueue, the commit path a queue-less commit already took), while the traversable's queue holds nothing but other frames' finalizes. A traversal, a reload, an update, synchronous navigation steps, or a finalize of the same frame line keeps it on the queue as before.

**Takeaway**: **Before blaming an emulation, count the tasks the spec itself makes each item wait for and run the browsers side by side: a structure the spec serializes on the caller's event loop can be a model no engine ships, and then golden rule 2 decides.**
