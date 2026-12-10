# Testing: A resource timing entry exists only after the body ends - read the body before the entry

**Date**: 2026-12-09
**Lesson**: `await fetch(url)` resolves when the headers arrive, and the resource timing entry is added at the response's end of body. A test that reads `performance.getEntriesByName(url)` right after `fetch()` races the body in every engine. It must read the body first (`await (await fetch(url)).text()`) or wait for the entry with a buffered PerformanceObserver.

**Why**: Fetch "fetch response handover" step 4 sets the report timing steps in processResponseEndOfBody, which the body's identity transform runs from its flush. The task that marks resource timing is queued there, before the readable side closes, and so before "fully read body" queues the task that resolves `text()`. After `await response.text()` the entry is in the buffer. After `await fetch(url)` alone, nothing orders the two.

**What Happened**: crane/rt2-metric-outlives-entry.https.html did `await fetch(url)` and read the entry at once. It passed 8 of 20 runs on main (GH #299), and every failure was its first `assert_not_equals(entry, undefined)`. Its sibling crane/rt2-server-timing-gc.https.html already read the body first and was stable. A background probe with fresh profiles ran 100 fetches each way. Right after `await fetch(url)`, the entry was missing 100/100 in headless Chrome 157 and Firefox 161, and 82/100 in Safari 27. Right after `await (await fetch(url)).text()`, it was present 100/100 in all three, and the fixed file passed in each.

**Fix**: `await (await fetch(url)).text();` before `performance.getEntriesByName(url)[0]`, with a comment naming the spec step. Where the body cannot be read, or an engine may add the entry later than the spec orders it, wait with `new PerformanceObserver(...).observe({type: "resource", buffered: true})` (upstream resource-timing/resources/observe-entry.js).

**Takeaway**: **Read the body before you read its resource timing entry: `fetch()` resolves at the headers, and the entry exists only from the end of body.**
