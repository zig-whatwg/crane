# Testing: A concurrency probe over two connections must handshake, not rely on send order

**Date**: 2026-12-08
**Lesson**: To show without a clock that two tabs run at once - one spins until it sees what the other does - the probe must not depend on which command arrives first. Two client connections give no order between their messages (each has its own reader thread posting to the server's inbox), so "send the spin, then send the set" can run the set first. Make the spinner announce itself (set a marker before spinning) and the other side act only once it sees the marker: then on one thread whichever runs second waits behind the first, and on two threads they meet, in either arrival order.

**Why**: A probe that passes when the order happens to be right is a flake (flakes are bugs), and here it fails both ways: at main (one renderer) the set ran before the spin started, so the spin saw the cookie at once and the test read "they ran together" - a red that sometimes passed, and a pin that sometimes failed.

**What Happened**: Lane conc1 B2 (2026-12-08), tests/devtools/conc1_pool_test.zig. The red at main read "PASS 1 FAIL 5 FLAKY 2": the two FLAKY tests (the no-Profile pin and the createBrowserContext red) each saw `together` answer true on ONE renderer in one of three runs. The spin went out on the spinner connection and the cookie set on the command connection; the devtools thread took the set first.

**Fix**: `together(x, y)`: x sets `s_<key>` and then spins for `k_<key>`; y spins until it sees `s_<key>` and only then sets `k_<key>` (both capped). One renderer: x then y, or y (times out unset) then x (times out) - false either way. Two renderers: true either way.

**Takeaway**: **Two connections, no order: a probe of "at the same time" needs a handshake inside the pages, never the order the commands were sent in.**
