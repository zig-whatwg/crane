# Workflow: A browser probe posts each case and takes its cases from the query

**Date**: 2026-12-04
**Lesson**: Write a three-browser probe page so that it POSTs its results after every case and reads the cases to run from its URL query (`?cases=a,b`). A browser that stalls partway through then still hands back the cases it finished, and the remaining cases can be run in a page load of their own.

**Why**: The browser launched in the background for a probe (`open -g -j -a Safari` on chat2) cannot be watched. A page that collects every case and posts once at the end returns nothing when any one case never finishes. Nothing tells you which case stopped, or why.

**What Happened**: Lane small8's probe p182 ran ten sequential cases, each awaiting short setTimeout sleeps. Chrome and Firefox (headless, local) posted all ten within a second. Safari 27.0.1 on chat2 posted nothing. The page did not throw: window.onerror never fired, and a try/catch around each case caught nothing. Posting after each case showed that Safari finished the first five cases, about one second's worth, and then stopped at whichever case came sixth, whatever that case was. Moving the stalled case to the front made it pass. Run as a second page load with `?cases=fragment,nested,removed,after` (and `?cases=frame`), the remaining cases finished in Safari too. The cause is not known; throttling of timers in a hidden page is a hypothesis that was never tested. An earlier Safari process had also stopped answering AppleEvents ("AppleEvent timed out", -1712). Killing that exact pid and letting `open` start a fresh Safari got pages loading again.

**Fix**:
1. In the page: `window.onerror` posts the error, a `start` POST goes out at once, and each case's record is POSTed as it ends (`/<probe>part<N>`).
2. Take the case list from the query, so any subset runs as a page load of its own.
3. Keep each Safari page load short (a few cases). A stalled Safari process is killed by its exact pid, never by pattern.

**Takeaway**: **A probe you cannot watch must report as it goes and let a URL choose its cases: one stalled case should cost a rerun of that case, never the whole browser's column.**
