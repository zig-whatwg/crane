# Testing: A deadline on a test clock is read before the event the test waits for, and a moved clock is seen only when the waiter wakes

**Date**: 2026-12-14
**Lesson**: When a test moves an injected clock past a product's deadline, the product must read that deadline's start before it does what the test waits for, and the waiter must wake from a real event after the move - or the move lands before the deadline exists, or the waiter sleeps through it.

**Why**: A test that controls the clock orders its move by an event it observes (a request on the wire, a response read). If the product reads the clock for the deadline AFTER that event - the MCP roots wait read it after writing the roots/list request; the HTTP keep-alive deadline is set after the response is written; a session's last use is stamped after its 202 - the test can move the clock first, and the deadline starts from the moved time on a clock that never moves again: a hang. And a thread blocked in a real-time wait (a futex, a queue's timed take) computed from the clock does not see the move until it wakes; on a clock that stands still, that wait is the whole timeout in real time.

**What Happened**: Lane count1 ([ruling count1-6] (1)) put Crane's MCP server's deadlines on an injected TickClock (src/devtools/mcp/tick_clock.zig; Chromium's base::TickClock, as net/base/backoff_entry.h and net/http/http_server_properties.h take one). Tracing each test's order against the product before any run showed both traps: the roots wait's deadline was read after its request was sent, and the waiter, blocked on the roots signal or the stdio queue for the full timeout, would not see a moved clock.

**Fix**:
1. Read the deadline's start before the event that tells the test the wait began (the roots wait now reads the clock before sending roots/list, in both transports).
2. Where the product stamps after the event the test can see (keep-alive, request, auth, session idle), the test moves the clock past the timeout before EACH look, until the effect comes: a move made before the stamp is followed by another. Only the give-up limit is real time.
3. Wake a waiter blocked in real time with a real event after the move: a client's late answer to an older request wakes the roots wait (HTTP: the roots signal; stdio: the queue), which reads the clock again.
4. Make a retry pace a COUNT of real waits, not a loop on the clock (the input locator's 10 pumps), so a clock that stands still cannot spin it.
5. Set the deadline far past the give-up limit (ten minutes): a product that still read the host's clock then fails by giving up, deterministically, instead of passing by luck.

**Takeaway**: **On a clock only the test moves, the product reads the deadline's start before the event the test orders its move by, the test re-moves the clock until the effect comes, and a waiter needs a real wake to see the move.**
