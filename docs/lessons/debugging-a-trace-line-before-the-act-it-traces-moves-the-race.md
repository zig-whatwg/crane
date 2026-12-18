# Debugging: A trace line printed before the act it traces moves the race - log after the act

**Date**: 2026-12-18
**Lesson**: When a trace is meant to catch one side of a race, print its line after the act it reports, never before. A write to stderr before the act delays the act, and the other side of the race can finish in that time, so the trace never shows the event it was added to catch.

**Why**: A log line costs real time: the stderr lock, a write into the launcher's pipe, and on a starved host the scheduler can switch threads at that system call. If the line comes before a cross-thread request, the request reaches the other thread later than it would without the trace. In a race decided in microseconds, that changes which side wins.

**What Happened**: GH #605. In busynav1 'busy page 2', the IntersectionObserver warning "callback failed: OperationFailed" came from the test's teardown. `BrowserHost.stop` asks for an abort of whatever script runs (`abortAnyScript`). When the feed's callback is running at that moment, the interrupt ends it, `callRaw` gets no value back, and the observer logs the failure. When no script is running, a settle task clears the request instead.
- **Trace 1** logged the interrupt's decision but not the stop. Its starved runs showed the abort landing in a running callback in 5 of 14 failures.
- **Trace 2** added `log.warn("stop: abort whatever script runs")` before `self.abortAnyScript()`. In 28 failures on loaded or starved hosts the settle task cleared the request every time, and the warning never appeared. Two attempts on a quiet host to force the timing, with the callback spinning 300 ms and then 3 s, still settled every time. That pointed at the trace itself.
- **Trace 3** moved the same line after the abort request. The whole chain appeared in one of 16 runs, in order: the stop, "the interrupt aborts tab 2's script", "callRaw: the call returned no value (terminating)", and the warning.

**Fix**: Log the act after it happens, with what it did ("asked", "aborted"). Where the order between threads matters, record into a buffer and print at the end, or stamp both sides with a clock instead of printing in the middle of the race.

**Takeaway**: **A trace line before the act it reports delays that act: in a race, log after the act, or the trace hides what it was added to catch.**
