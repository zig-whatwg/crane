# Testing: An end-to-end order claim is a task count, read in the producer's own stream

**Date**: 2026-12-14
**Lesson**: When a test claims an order ("answered within one task, loaded within one queue"), make the page log each task's start into the same first-in-first-out stream as the events the claim names. Then assert the number of tasks between two of those events. Wall time belongs only in the give-up.

**Why**: Every thread a test crosses can be descheduled: the devtools thread, the network thread, the test's own. On a loaded host, each stall stretches wall time without changing the order the Browser's thread made. A wall-clock bound sized as "one queue, two tasks and a second of margin" fails as soon as a helper thread loses a second, even though nothing was out of order. The user's rule ([ruling tests-1]): tests check counts, not time.

**What Happened**: GH #453. tests/devtools busynav1 'busy page 5' bounded Page.navigate away from a page of 500 ms tasks at 4 s. It failed once on a macOS host at load 25 on 18 cores: answered after 2,367 ms, loaded after 4,817 ms.
- A census build put a ring of notes on the devtools, Browser and network threads. It traced 848 runs: quiet, at load 45 on 14 cores, with background-QoS starvation on the E cores, and on 1 and 2 Linux CPUs.
- The Browser's order held in every run. The command ran 0 or 1 task after it arrived. The response ran 0 or 1 task after the command, and was pumped at the next boundary. The commit waited exactly one queue (one task per chain). No old-page task ran after the commit.
- No run even came close to the bound: the maximum was a 1,592 ms answer and a 3,614 ms load. So the failure was helper-thread time, which an order claim does not measure.

**Fix**:
1. The busy page logs each task's start (`console.log("busynav1-task", chain)`).
2. A DevTools session with Page, Runtime and Network enabled reads those logs among the navigation's own events, on one link, first in first out: frameStartedNavigating, the Page.navigate answer or the document's responseReceived, frameNavigated, loadEventFired (tests/devtools/busynav1_stream.zig).
3. The console's version prints the page's messages and a host_events listener's milestone marks into one output, both on the Browser's thread (tests/repl/busynav1_console_open_test.zig).
4. Each claim is a count between two events:
   - The command leg and the response leg each run at most 5 tasks. The claim is 1. The margin covers late helper threads.
   - The commit leg runs at most `chains` tasks. That is exact: each chain has at most one task queued when the commit's task is queued.
   - No task runs after the commit.
5. The test starts its navigation when it reads chain 0's log, not after a sleep. The step being tested then lands at the start of a round of the page's queue. A sabotage that makes a step wait for the queue counts the round's other 11 tasks, so each red fails deterministically.
6. A Runtime.evaluate on the page's session fences the stream. Its answer comes after everything the Browser sent that session before it ran. A test that ends on a back/forward-cache restore, with no load event, still knows it has read everything.
7. Every claim got a red, one sabotage per order, each failing its own count (wpt-results/lanes/flk453/evidence/red-*.log):
   - the command posted FIFO: command leg 11;
   - the response's news pumped only after the drain: response leg 11;
   - the commit queued twice: commit leg 24;
   - the commit run between tasks: busy page 7's commit leg 0;
   - the hang watch off: the hung pages give up;
   - the hang watch stopping any tab's script: hung page 4.
   The pages of short tasks make only a liveness claim. Their red starves the between-task lane: work runs only when nothing is queued and no fetch is in flight. That held the mixed page for good. The infinite scroll needed "and no frame armed" too, because it idles between its frames.

**Takeaway**: **Read an order claim in the order the producer made it: log each task's start into the same FIFO stream as the events the claim names, place the test's action by an event, and assert counts. A thread outside the producer's can only add margin, never change the order, and wall time is only the give-up.**
