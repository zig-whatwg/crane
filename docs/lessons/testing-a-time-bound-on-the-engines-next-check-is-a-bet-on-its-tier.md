# Testing: A time bound on the engine's next interrupt check is a bet on its tier; count the script's steps instead

**Date**: 2026-12-13
**Lesson**: How far away V8's next interrupt check is depends on the running function's tier and on how fast the loop runs. A test that pins "the termination lands at the NEXT check" with a lower bound in milliseconds fails whenever that check comes early. Count what the script did between the ask and the stop instead.

**Why**: In unoptimized code a loop checks for interrupts only when its interrupt budget runs out. The budget is counted in bytecode, so time is not what decides when the next check comes. Two things decide it.
- **The period's length in loop turns.** The trace below shows the length differing between runs. Why it differs comes from reading the source, not from a trace: TieringManager::InterruptBudgetFor (v8/src/execution/tiering-manager.cc) sizes each budget by the function's tiering state, as invocation_count_for_maglev(_osr), _turbofan or _osr times its bytecode length, or INT_MAX/2 while tiering is in progress.
- **The time per turn.** A loaded machine runs fewer turns per callback, so the shared function reaches a different tiering state by the time a test acts.

The property "a termination asked for inside an interrupt is delivered at a later check" holds either way. Only the clock reading moves.

**What Happened**: GH #441. The test tests/devtools/cdp429_abort_interpreted_loop_test.zig closes a tab whose 150-ms interval callbacks loop on `performance.now()`. It asserted that the close came at least 20 ms after the closeTarget answer. It failed once in a full Linux run, at 11 ms, and passed alone.
- **The trace.** A scratch probe logged the abort request, the interrupt's decision and the callback's end. It also counted every `performance.now()` call. Unloaded, 60 of 60 runs were 97-112 ms.
- **The repro.** Four launchers confined to four cores (`taskset -c 0-3`) failed every verify run, at 0 to 31 ms.
- **The counts were exact.** Measured in calls, the check that delivered the termination came 44,609 calls after the check that asked it in every passing run. In the failing runs it came 1,116 or 3,067 calls after. The fifth callback's checks sat at fixed call counts: after 2 calls, after 1,118, then every 44,609. At an earlier stage they sat after 2 and 3,069.
- **The cause.** A request that landed just before the check at 2 was stopped at the following check, a short period later. Every run stopped at the check after the one that asked. V8 was behaving exactly as #429 describes.
- **The same bet in the "stops at once" test.** The JavaScript-call loop (`while (now() - t < 150)`, with `now` a small JS function) failed 2 of about 210 runs under load: 141 and 144 ms instead of at most 50. V8's code log (`-Dv8-extra-flags=--log-code --log-deopt`, a scratch build; the log goes to a file, because a test child's stdout is the launcher's protocol) shows why. The fifth callback ran in Maglev OSR code with `now()` inlined: its code-source-info lists now's function at both call sites. No Turbofan OSR code replaced it, although one had within 4-11 ms in each earlier callback. The loop made 38,105 calls after the request and none ran the interrupt. An inlined call has no entry check; it checks only on the loop's budget.
- **An observation for the upper bound (GH #440's territory, not this lesson's fix).** Two native runs, in two different processes, stalled about 700 ms at the same instant: callback 2 began within 0.07 ms in both. Their closes came 805 ms after the answer and still passed `ms <= 1000`. A stall of the whole host reaches every wall-clock bound, upper ones included.
- **A trap in the brief's first guess.** "The budget was nearly spent when the request landed" explains why the interrupt came soon after the request. It does not shorten the time to the stop, which needs a short next period. Two checks are involved, and only the second one's distance matters.

**Fix**: The test now counts binding entries, in test builds only.
- runtime.gc.TeardownProbe on the agent's deferred teardown queue counts every call from script into a platform object (DeferredTeardown.enterAlgorithm).
- The V8 adapter notes the count where it asks the termination (abortInterruptedScript) and where that abort ends (its clean-up, the call-completed callback, the end of a checkpoint).
- The native-call tests assert at least one binding entry after the ask: zero would mean V8 delivered at the asking check. They keep the upper bound, the close by the task boundary.
- A test-build hook where each callback invocation begins (TeardownProbe.on_callback) holds a callback before it runs until the closeTarget answer. That makes the early case certain, and it failed the old 20-ms bound every run.
- A probe build that delivers the termination before the next binding entry fails the new assertion (batched 0/10, alone 0/5).
- The JavaScript-call loop calls `now` through a Proxy, which neither Maglev (maglev-graph-builder.cc ReduceCall) nor Turbofan (js-inlining-heuristic.cc CollectFunctions) inlines. Its test asserts at most 16 binding entries after the ask, where 0 or 2 were traced, against 1,116 calls for the shortest budget period.
- Every probe field and call sits behind `comptime builtin.is_test`. Outside tests TeardownProbe is a zero-size struct. The edits in gc_integration.zig keep every `@src()` site on its line, so a release build's loaded bytes do not change.

**Takeaway**: **When a test pins WHICH engine check delivers something, count the script's progress between the ask and the delivery (calls, binding entries), not milliseconds. Trace in counts: an exact count that is constant per tier names the mechanism, where times only scatter with load. And a test that relies on "every call checks" has to keep the call a call: an optimizing tier may inline it, so call through something it cannot inline (a Proxy).**
