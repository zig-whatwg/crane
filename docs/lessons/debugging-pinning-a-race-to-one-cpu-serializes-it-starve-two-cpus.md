# Debugging: Pinning a race to one CPU serializes it - starve two CPUs to reproduce a race that needs parallel progress

**Date**: 2026-12-03
**Lesson**: Starving a test on ONE CPU beside busy loops reproduces a flake that needs the test's thread to be held back, but not a race that needs one thread to run ahead while another is held back: on one CPU they take turns and the slow one finishes first. Give the test two CPUs beside busy loops, so one thread can run while the other waits for its turn.

**Why**: GitHub #94's failure needed the MCP HTTP server's worker to sit between writing its final response and `retire()`, which gives its authenticated slot back, while the client read that response, opened a new connection, and the acceptor and a new worker promoted it - on another CPU. Pinned to one CPU, the client cannot run until the worker yields, and the worker yields by finishing.

**What Happened**: A scratch copy of mcp_http_test's 312 session cycles, counting 503s instead of failing, refused nothing quiet, nothing in 5 runs on one CPU beside 8 busy loops, nothing on 3 CPUs beside 12 or 4 CPUs beside 16 with six copies at once - and once in 5 runs on 2 CPUs beside 6 busy loops: the DELETE after a GET stream, "Too many connections", with the client holding exactly one connection (the stream) open. A tighter shape made it routine: at max_connections 1, 5,000 sequential Connection: close requests got 44-96 refusals per run on 2 CPUs beside 6 busy loops, and 0 of 20,000 quiet. The cause was the one the "slots" lesson names for the other bound: `promote()` counted connections whose responses the client had already read (testing-a-cap-that-counts-what-is-still-tearing-down-refuses-the-next-one-on-a-loaded-host.md). The fix gives a connection's slot back under the state lock just before it writes its final response.

**Fix**:
1. Write down what each side must be doing at the moment of failure; if one must progress while the other is held, starve two (or more) CPUs, not one: `taskset -c A,B` for the test and 3 busy loops per CPU.
2. Shrink the bound to make the race routine (here max_connections 1: every request needs the previous connection's slot back), and count refusals instead of failing at the first.
3. Seed-replay the gate's batch with `--launch-seed=<seed> --only-batch=<k>`: a build's launcher command carries `--launch-seed=digest`, which overrides `--seed`.

**Takeaway**: **One CPU makes threads take turns; a race needs them side by side - starve two CPUs, shrink the bound until the race is routine, and count it.**
