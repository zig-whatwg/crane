# Debugging: Decode what a failing assertion received before theorising a delay

**Date**: 2026-12-11
**Lesson**: A failure message carries the value the test read, in testharness's own format. Decode it exactly before building a timing theory: there `[object "[object Object]"]` is an array of one object, and that one pair of brackets said the server had returned a reports list where a cookie dictionary belonged.

**Why**: testharness's `format_value` prints an array as `[` + each element formatted + `]`, and any other object as `object "<String(value)>"`. So `got (object) [object "[object Object]"]` is a one-element array, while `got (object) object "[object Object]"` would be a plain object. A server helper's code paths each produce one shape. When the shape that arrived belongs to another path, it names that path. Timing theories ("the report came late", "the load stalled") explain absence, not a value of the wrong type.

**What Happened**: GH #322: content-security-policy/reporting/report-cross-origin-no-cookies.sub.html failed once at the start of a loaded sweep. "Violation report status OK." got `[]` after the 20 s poll, and "Test report cookies." got `[object "[object Object]"]` where "None" was expected. It read as a late report that also carried cookies. Measured at main, both theories died: a request-logging copy of the real reporting/resources/report.py over 400 runs under load saw the report POST reach the server at most 119 ms after the poll began, against a 20 s budget, and never with a Cookie header. The array was a reports list. report.py derives the cookie entry's key as `re.sub(b'^....', b'cccc', key)`, so a random report ID that already starts with "cccc" (1 in 65,536) makes it the report's own key. retrieve_cookies and retrieve_report then poll one stash entry, and when the cookie poll takes it first both subtests fail with exactly those messages. A scratch copy with the report ID fixed to "cccc..." and the report poll sent 1 s late failed 5/5 in each runner with the sweep's two messages verbatim. A control ID passed 5/5. By the code alone (not run), an ID that starts with "dddd" breaks the count key the same way. Filed upstream as web-platform-tests/wpt#66498.

**Fix**:
1. Copy the failing message verbatim and decode its value with testharness's format_value: brackets mean an array, `object "..."` a plain object, `(undefined) undefined` nothing at all.
2. Read the server helper (`.py`) for which of its paths produces that shape, and which keys or inputs would send the request there.
3. Confirm with a forcing copy in tests/wpt/crane/ that pins the input (here a fixed report ID) and the order, with a control that differs only in that input.
4. Measure the theory you are ruling out, with its margin: the logging copy's p99 and max against the budget.

**Takeaway**: **Decode the exact value a failing assertion printed before theorising a delay: a value of the wrong shape names the code path that produced it, and a missing value alone never would.**
