# Architecture: Moving a step to another thread turns a cancel later in the same task into a race

**Date**: 2026-12-02
**Lesson**: When work that used to finish inside a call moves to another thread, every caller that cancelled it later in the same task used to cancel something already done, and now races it.

**Why**: Before the Browser's network thread (90fa43b2c, 2026-12-01), `NetworkScheduler.start` ran `kick`, which put a new request on the wire before returning. The back/forward cache's store step (`FetchCall.storeInCache`, unload step 18) runs in the same task as the pagehide listeners and cancelled every fetch the page had in flight. So a request a pagehide listener started had always been sent before the cancel came: the server always got it, and only the response was dropped. On the network thread the same request leaves when that thread gets to it, while the cancel is posted microseconds later. Whether the server ever sees it is now a race.

**What Happened**: html/browsers/browsing-the-web/back-forward-cache/pagehide-event-handler-microtasks.window.js passed 1/1 in every generation sweep before 2026-12-01, then timed out in 2-4 of 20 runs. Its page's pagehide listener sends the remote context's result with fetch() from a microtask, and its retry is a timer of the cached page, which never runs. The netthread1 lane had green gates and A/Bs, because the flip is rare and the file is OK either way; three later lanes' A/Bs each needed a ruling for it. Lane flakes5 measured it two ways:
- A diagnostic runner logged, at the moment the cancel reached the network thread, how many request bytes curl had sent. The request was on the wire in all 55 PASS runs, and unsent in all 5 TIMEOUT runs: 60/60.
- Alternating the two builds x50: 90fa43b2c^ timed out 0/50, 90fa43b2c 2/50.
Which way the request should go was itself a browser split: Chrome and Firefox send it, Safari cancels it before it leaves. The integrator's ruling flakes5-1 took the majority and the spec, which aborts only a destroyed document's fetches. Its XHR half then showed a second assumption of the same kind. The request's delivery task named no Window, because before the change no request survived the store. Left in flight, the XHR's response was lost while the page was cached.

**Fix**:
1. Decide which outcome is right for the step's whole range of timing, not only the order the old code happened to give. Here: the store step no longer cancels a request the page's pagehide or unload listeners started (`dom.document_internals.isRunningUnload`). Its fetch task names the Window, so it waits with the page.
2. Pin the decision with a test that forces the ordering the old code never produced. tests/html/nav4_inflight_fetch_bfcache_test.zig cancels deterministically in the unit fixture, where the request never leaves first.
3. When moving work off-thread, grep for the callers that undo it (cancel, terminate, abort, the store and cleanup steps), and for the tasks that carry its result. Ask of each whether it assumed the work was already done, or that no result would ever arrive.

**Takeaway**: **A step that moves to another thread no longer finishes inside its call: audit every cancel that follows it in the same task, and every task that delivers its result, for a race the old order hid.**
