# Architecture: Keeping a table alive is not enough once the observer that cleans it is gone

**Date**: 2026-12-08
**Lesson**: When a fix makes a queued task keep its owner (and the owner's table) alive past teardown, check what kept the table's ENTRIES valid: if teardown removed the notifier that drops stale entries, the teardown must empty the table itself, or the task meets entries naming freed objects.

**Why**: The DevTools Fetch table holds paused fetches by job; a fetch that ends while held tells the table through the Browser's fetch observer (Observer.interception_dropped), and the table drops its entry. A BrowserSide's uninstall clears that observer, then let go only the holds with no decision in flight - those with one waited for their DecisionTask.

**What Happened**: GH #199's last path: DecisionTask and BodyTask, posted to the Browser's thread, did not retain the BrowserSide, and a pause of that thread (the CPU throttle's debt) runs the uninstall - a session message - ahead of them, so they read the freed side. Retaining the side (as crash12 did for the other tasks) fixed that read, but left a second one behind it: a task queued before the decision (the tab's close) could destroy the held fetch after the uninstall, nobody told the table (the observer was gone), and the decision task then decided a freed AsyncFetch.

**Fix**: The decision moved from the task to the hold (Paused.decided, owned by the hold), so whoever takes the hold on the fetch's thread can apply it; the uninstall now decides every hold while every held fetch still exists (a deciding one with its carried decision - Chrome's FetchHandler applies continue/fulfill/fail at once - the others continued, as DevToolsURLLoaderInterceptor's Detach), and a task that runs later finds an empty table. Table.clear, deinit and the fetch's drop free the carried decisions.

**Takeaway**: **Extending an owner's life past teardown extends every pointer its tables hold; list who kept those pointers valid before teardown, and make teardown leave nothing they would have cleaned.**
