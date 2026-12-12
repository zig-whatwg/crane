# Testing: A wait helper that returns at its first look leaves the events it would have drained

**Date**: 2026-12-11
**Lesson**: When a test helper loops "check the condition; if not met, drain and handle the queued events; round trip", the events that arrived before the check that ends the loop are never drained. On a fast host the first check usually fails, so a later loop drains them. When it passes, they stay queued, and the next "read the next event" takes a stale one. Drain at the return too, for every event the met condition proves is settled.

**Why**: Messages on one CDP connection arrive in production order (devtools/outbound.zig: one FIFO per connection). Any event pushed before the answer that shows the condition met is already in the client's queue when the check returns. If the helper returns there without draining, what the loop exists to consume is left for whoever reads the queue next.

**What Happened**: GH #398: tests/devtools/f3c2c_browser_fetch_interception_test.zig "F3c2c 15" read `/shared.js?r3b`'s Fetch.requestPaused where it expected `/data.json?race-15`.
- `drainConnected` continued the queued requestPaused only on rounds where its "every worker connected" check failed.
- The product was never at fault. A hold is put, and its requestPaused sent, under the lock a Fetch.disable removes the session's entry under (worker_fetch_observer `hold`), so every let-go hold's event comes before the disable's answer. The new F3c2c 17 pins that.
- The order that loses: the page session's Runtime.evaluate can be answered before the browser session's Fetch.disable, since nothing orders two sessions. A logging copy printed the queue at every check. In every failing run, the round's requestPaused and the disable's answer arrived together, after the first check and before the one that counted every worker. Each requestPaused came before the disable's answer, as the session's own order requires.
- Starving the whole test process never reproduced it at main: 0/400 runs on two CPUs beside 6 busy loops, and 0/200 on one CPU beside 12. The failure needs the client thread held back while the Browser's threads run, and starving every thread of the process alike does not give that order (testing-background-qos-reproduces-a-budget-flake.md).
- Holding the client thread back 30 ms at the two race points did reproduce it: before the round's Fetch.disable, and before the next round's first check. The old helper failed 50/50 with the issue's own signature, "wanted /data.json?race-15, got /shared.js?r3b". The fixed helper passed 50/50. Forcing the whole schedule (every script held before the disable, every worker connected before the first check) failed the old helper in every run (6/6) and passed the fixed one 6/6.
- The fixed F3c2c 15 and the new F3c2c 17 then passed 200/200 each, starved on two CPUs.

**Fix**: When the condition is met, drop (or handle) every queued event the condition proves settled - here `client.dropQueued("Fetch.requestPaused")`, since a connected worker's script hold is over - and pin the ordering that makes that sound in a test of its own.

**Takeaway**: **A drain-until helper must drain on the way out too: what arrived before the check that ended the loop is still queued.**
