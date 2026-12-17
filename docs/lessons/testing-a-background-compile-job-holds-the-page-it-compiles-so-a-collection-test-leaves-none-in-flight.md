# Testing: A background compile job holds the page it compiles - a test of what a collection takes leaves none in flight

**Date**: 2026-12-16
**Status** (2026-12-17): the product now ends the compiles at a critical memory-pressure notice (GitHub #546, endConcurrentCompiles in the V8 adapter), so a navigation's collection takes the page even with a job in flight; the #542 threshold test no longer ends them itself. The mechanism described here still explains any collection that is not a critical notice.
**Lesson**: V8's concurrent TurboFan and Maglev jobs keep their function alive through persistent handles, and through the function its context, global and every object the page still holds. A collection that runs while such a job is still on a worker thread takes none of that page. A test that asserts "the page was collected" therefore depends on the scheduler unless it ends those jobs first.

**Why**: The page's own end aborts V8's concurrent compiles WITHOUT blocking: ContextDisposedNotification and the critical memory-pressure path's FreeCachesOnMemoryPressure both call AbortConcurrentOptimization(kDontBlock) (v8 14.6 checkout, src/api/api.cc:10618 and src/heap/heap.cc:1328). That drops queued and finished jobs but leaves a running job's handles alive until it ends and is disposed. A hot loop in the page's script, such as a test page that fills its heap, is exactly what V8 sends to a worker thread. On a loaded host that worker is starved, so the job is still running when the page is left. The only public API that waits for the jobs is Isolate::ClearCachesForTesting (api.cc:10666).

**What Happened**: GitHub #542. In tests/v8/page_realm_operations_test.zig, "this build's threshold - a page that leaves more than it behind is collected" failed once in a loaded macOS gate with "V8 still holds 23228 KB after the navigation's collection". Census of the steps (lane flk510): 210 starved runs per OS with no failure; incremental marking never in progress at the navigation, so it was not floating garbage from a marking cycle.
- Built with V8's own --concurrent-recompilation-delay=1500 (the job sleeps while it runs), main's test failed 5 of 5 on both OSes with 23232 KB held.
- In those runs a second forced collection still held 23232 KB. After 3 s, a tiny script (which installs the finished job) and a collection, 546 KB were held.
- The same flag with --no-concurrent-recompilation left 546 KB, and the test passed 5 of 5.
- Two other dead ends cost a build each and look like answers: a test binary staged from the cache after its compile failed (the newest tests-v8 was the previous build's), and logs marked DIRTY by a scratch directory left in the worktree.

**Fix**:
1. Let V8's own flags reproduce a race in the engine: a delay flag (--concurrent-recompilation-delay) turns "starved worker" into every run, and the flag that removes the mechanism (--no-concurrent-recompilation) is the control. Build them with -Dv8-extra-flags (a measurement build), and never stage a binary older than the build you meant: check the executable's mtime against a marker touched before the build.
2. Before the step whose result the test asserts, end the isolate's compile jobs: a test-only adapter hook (`v8_test_Isolate_FinishConcurrentCompiles`, Isolate::ClearCachesForTesting). The assertion stays the same.
3. Whether the product's navigation collection should itself wait for such jobs is a product decision (GitHub #546), not the test's.

**Takeaway**: **When a collection "takes nothing" only sometimes, look for what V8 itself holds before suspecting your own handles. An in-flight background compile keeps its whole page alive. Reproduce it with V8's delay flag, control it with the flag that turns the mechanism off, and in a test, end the jobs before the step you assert.**
