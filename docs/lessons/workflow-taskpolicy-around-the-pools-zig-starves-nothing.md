# Workflow: `taskpolicy -c background` around the pool's `zig build` starves nothing - start the launcher yourself

**Date**: 2026-12-18
**Lesson**: On a pool Mac, a starvation run must start the test launcher (or the test binary) under `taskpolicy -c background` itself. Wrapped around `zig build test-verify`, the policy is undone: the pool's zig shim (tmp/remote/zig-shim.sh) ends in `exec /usr/sbin/taskpolicy -c utility zig ...`, so zig, its launcher and every test child run at utility QoS again.

**Why**: The starve lesson (testing-starve-a-test-of-cpu-to-reproduce-a-flake-that-needs-a-stalled-host.md) works by confining the test to the efficiency cores at background QoS. A child can be put back to utility by a later `taskpolicy -c`, and the shim does that for every build, as it should for builds. Nothing in the log says the starvation was lifted: the spinners still run and the load average still climbs.

**What Happened**: GH #605. Lane flk605 reproduced busynav1 'busy page 2' failing in every round (0 of 6 passing) by running the launcher directly: `taskpolicy -c background <test_launcher> <tests-devtools> --verify=<name> --verify-alone=6` beside 8 background-QoS spinners. For a clean-tree red at main, the lane then ran `taskpolicy -c background zig build test-verify -Dverify-files=...` beside the same spinners. The same test passed 10 of 10 batched and 5 of 5 alone. The log showed `[zig-shim] -Dcpu=apple_m1 added` and no failure at all.

**Fix**: Build with an ordinary `zig build` step. Then read the launcher's and the binary's paths from that build's output. In its `failed command:` line for the suite they are fields 6 and 7. Run them under `taskpolicy -c background` with the launcher's own `--verify=<name> --verify-batched=0 --verify-alone=N --timeout=300`, which prints `VERIFY PASS` or `VERIFY FAIL <name>`. On Linux the shim uses `nice -n 10`, which `taskset` does not undo, but the same direct run keeps the two OSes alike.

**Takeaway**: **Starve the process that runs the tests, not the build tool that starts it: the pool's zig shim resets QoS to utility, so a wrapper around `zig build` starves only the spinners.**
