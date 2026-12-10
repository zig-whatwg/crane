# Debugging: A crash found on a test clock has siblings on the real clock

**Date**: 2026-12-09
**Lesson**: An overflow first seen on the testing platform's virtual clock is one of a family of conversions of the same value; read every place that value is narrowed, because the next one may sit on the path every page takes.

**Why**: The timer manager keeps a timer's deadline in i128 nanoseconds, because AbortSignal.timeout() takes `[EnforceRange] unsigned long long` milliseconds - up to 2^53 - 1, about 9.0e21 ns, past i64's 9.2e18. Each consumer that narrows the deadline (or its whole milliseconds times ns_per_ms) to i64 is its own overflow.

**What Happened**: GitHub #175 named one site: event_loop.nextWakeUpNs's `@intCast` of the deadline, reached only when a virtual clock's idle loop fast-forwards (the real clock returns earlier). Reading the siblings found nextTimerDueNs multiplying whole milliseconds by ns_per_ms in i64 - reached when an idle period starts, on the REAL clock: `AbortSignal.timeout(Number.MAX_SAFE_INTEGER); requestIdleCallback(f)` was a page-triggerable ReleaseSafe panic. And the virtual clock itself, once moved near i64's end, overflowed its wall clock (start date + monotonic) at the next Date.now(). Saturating only the named site would have moved the clock to the end of time, where the timer is still not due: a spin, then the wall overflow.

**Fix**: Both narrowings saturate (Chromium's TimeTicks + TimeDelta does); the virtual clock moves at most 2^62 ns and never where its wall time leaves i64, refusing a wake-up past that (the loop waits, as a real clock's loop waits for a timer centuries away). Tests: a timer past i64, one inside i64 but past the clock's range, the real-clock idle callback - each panicked at main - and a far timer inside the range that still fires (tests/html/leak1_far_timer_test.zig).

**Takeaway**: **Fix the value, not the site: list every place a wide value is narrowed, and test the one on the production path first - a test-only crash is often the visible end of a page-triggerable one.**
