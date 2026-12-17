# Architecture: A limit stated on a premise outlives it - recheck the limit when the premise changes

**Date**: 2026-12-17
**Lesson**: A scope limit written down with its reason ("X never happens, so Y is never needed") turns into a silent bug the day X starts happening, and nothing points back to it.

**Why**: The limit sits in the code as an early `return false`. It records no reason anywhere a user can see, and no test fails, because the case it skips was impossible when it was written. When later work makes the case possible, that work has no reason to read the old limit.

**What Happened**: Back/forward cache phase B (lane bfcache-b, 2026-10-18) kept only popups' pages. It stated why the host's own page was left out: "The host's own page is never unloaded by a navigation (Browser.navigate replaces its Context), so it is never kept" (tmp/plans/bfcache-design.md). In HTMLIFrameElement.mayKeepInBfcache this became `if (integration.host_realms != null) return false;`. Later lanes gave the host's page in-place navigation: the host traversable record, `Context.navigate`, `Browser.createTab` tabs and `crane_tab_navigate`. From then on a host tab's page was unloaded by navigations all the time. It was never kept, and it reported no not restored reason. The C API suite found it two months later (GitHub #534). Lane bfh1 measured it by logging every exit of mayKeepInBfcache. For the host tab's /a page the only exit taken was `host_realms`. Every other condition held: opener false, alone in its group true, cache enabled true, response keepable true (wpt-results/lanes/bfh1/probe/diag-exits3-direct.log).

**Fix**: Remove the limit by giving the host tab the popup's path, which is what #534 asks. Until then, give every exit that skips the cache a not restored reason, so a skip is never silent.

**Takeaway**: **When you state a limit, put its premise where the next change will meet it: a test that pins the premise, or a reason reported at the skip. A bare early return that says "this cannot happen" is invisible to whoever makes it happen.**
