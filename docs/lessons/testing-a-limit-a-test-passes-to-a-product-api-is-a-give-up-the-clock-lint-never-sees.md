# Testing: A limit a test passes to a product API is a give-up the clock lint never sees - give it a type at the test seam

**Date**: 2026-12-19
**Lesson**: A limit a test hands to a product call (`BrowserHost.evaluate(..., 5_000)`, `NavigateOptions.timeout_ms`) is a wall-clock give-up that no clock lint can see, because the test reads no clock: give it a type at the test seam, so the floor is checked when the test compiles, and lint that every such limit goes through it.

**Why**: The give-up floor (tests/support/give_up.zig, 30 s) was enforced on what a test reads: `Deadline.start` refuses a shorter limit at compile time, and lint-test-clocks counts every other read of the host clock. But a limit passed to the product is applied by the product, on the host's clock, inside src/. The test holds only an integer. About 40 files passed 1-20 s limits to BrowserHost calls. Those were give-ups a starved host reaches, and nothing flagged them (GH #625). A count of the page's own progress with a wall-clock window had the same blind spot: one unit of work outlasted the window while the Browser's thread was working (GH #631).

**What Happened**: The census for #616 showed busy-page host calls answered after 37 s and 54 s at background QoS. The same run's progress wait failed with "the page stopped at 22 of 40", although the Browser's thread was runnable the whole time. The audit for #625 found 160 BrowserHost calls with limits in test code, of which 4 were product timeouts the tests assert. The product API cannot tell the two apart: the same `evaluate` is called with real product timeouts by src/crane.zig, capi.zig and the WebDriver session, which compile into the same test binaries, and Zig gives a callee no way to know its caller.

**Fix**:
1. `give_up.hostCall(comptime ms)`: a host call's give-up, a compile error under `floor_ms`. `give_up.assertedTimeout(ms, "what the test asserts")`: a product timeout the test asserts, any length, with a reason that can be grepped.
2. lint-test-clocks kind `host-limit` (std.zig.Ast): `evaluate`'s fifth argument, a navigation's options literal `.timeout_ms`, and any `NavigateOptions` value's `.timeout_ms` in test code must be one of those two calls, written as the argument itself and never through a variable. Baseline 0.
3. A wait on the product's own progress reads the watched thread, the same way a host call's give-up does (`BrowserHost.TestWorkWatch`). It judges the probe's own window as neither work nor quiet, because the probe's CPU time is not the page's.

**Takeaway**: **A rule about the clock that only looks for clock reads misses every limit the product applies for the test: find the integers a test passes to the product's waits, and type them where the test meets the product.**
