# Architecture: A timeout counted in quiet slices never ends while events keep coming

**Date**: 2026-12-06
**Lesson**: A wait that adds 10 ms to its count only when a 10 ms receive comes back empty is no deadline. A message that arrives adds nothing to the count, so a peer that sends a steady stream of events (a page's console or network traffic) keeps the wait from ever ending. A timeout must be a deadline on the monotonic clock, checked after every message, and a "pump while messages come" helper must end at its own deadline too.

**Why**: The built-in MCP server's CDP client (src/devtools/mcp/client.zig) waited for an answer with `while (waited_ms < timeout_ms) { receive(10 ms) orelse { waited_ms += 10; continue; } ... }`. Session.waitUntil did the same around `pump(10 ms)`, and pump itself looped `while (receive(wait_ns))`, so it returned only after a gap of `wait_ns` with no message. A page that logs at every timer turn (every 4 ms or so) never leaves a 10 ms gap. navigate_page's wait for the load event, which never comes on such a page, then never ends. Neither does any later call on that MCP session, which is single-threaded.

**What Happened**: GH #120: nytimes answered "Navigation timeout of 60000 ms exceeded" after 135 s, and reddit and espn did not answer within 240 s. The release console at main 462dfd2c2 over Streamable HTTP (tmp/probes/cdp2/probe120.mjs, result-crane-http-1.txt) answered navigate_page on a page whose image never loads after 7055 ms for a 3000 ms timeout. On the same page logging every 1 ms timer turn, it gave no answer in 90 s, and every later call on the session (list_pages included) also went unanswered. The red test (tests/devtools/mcp_navigation_timeout_test.zig at 748dfd6fe) hung the same way: both event-stream cases ran into the launcher's per-test timeout, first run and alone, while the hung-script guards passed. chrome-devtools-mcp 1.13.0 answered both after 2T + about 100 ms (6110-6123 ms), by design: goto rejects at T, then WaitForHelper waits up to T again for the navigation it saw start.

**Fix**:
1. `client.Deadline` (an end on `platform.monotonicNow()`): `call` and `callOrAbort` receive in slices of at most 10 ms until it passes, whatever arrives.
2. `pump(wait)` dispatches what is there and what comes until `wait` has passed since the call, then returns even mid-stream. `pump(0)` still means "what is there now".
3. `waitUntil` waits on a Deadline. goto, reload and history share one deadline over the protocol call and the load, as Puppeteer's LifecycleWatcher does.
4. Red first: the same page in a test, an event stream plus a load that never completes. That shape is what made the old wait endless; a quiet page hides the bug.

**Takeaway**: **Count a timeout on the clock, never in "nothing happened" slices: test every wait against a peer that never stops talking.**
