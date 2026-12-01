# Testing: wptrunner finds a test_driver element by its path when the command runs

**Date**: 2026-11-30
**Lesson**: Every browser's wpt.fyi run goes through wptrunner. Its client turns an element passed to test_driver into a CSS selector path when the test calls it, and finds the element by that path only when the command runs. So an unawaited command lands on whatever element is at the path by then: a file can pass in Chrome only because of that leak.

**Why**: `tools/wptrunner/wptrunner/testdriver-extra.js` (`get_context`, `get_selector_array`) sends a path such as `:root > *|body:nth-child(2) > *|button:nth-child(4)`. The executor resolves it with WebDriver's Find Elements just before the action (`executors/actions.py` ClickAction, SendKeysAction, ActionSequenceAction.get_element). An engine whose runner holds the element itself answers "stale element reference" where the browsers click the replacement.

**What Happened**: `long-animation-frame/loaf-first-ui-event.html` blocked in Crane (harness ERROR "stale element reference" plus subtest 3 TIMEOUT), while Chrome 158 passed 5/5.
- loaf1 had looked for the cause in Blink's AnimationFrameTimingMonitor and in Element Click. Neither was it.
- A chromedriver log of the unmodified file showed the order:
  1. Subtest 2 never awaits its entry promise, so it passes 1 ms after subtest 1.
  2. Its cleanup removes its button while its pointer actions are still queued.
  3. Subtest 3 appends its own button at the same child index.
  4. wptrunner then runs subtest 2's actions on subtest 3's button. That stray click is the long first click subtest 3 needs, and its own click is the second.
- Two traces confirmed it:
  - A trace copy that added `await` to subtest 2 by mistake failed subtest 3 in Chrome exactly as Crane does.
  - A console-only copy showed the stray click (`first=null`) during subtest 2's PerformActions.
- The first trace copy also changed the outcome by itself: anything that awaits or delays differently changes which element the leaked command finds.

**Fix**:
1. Crane's vendor file now does what testdriver-extra.js does: it computes `get_context` and `get_selector_array`, copied with WPT's BSD-3 notice.
2. tests/wpt_runner/test_driver.zig finds the element when the command starts, as a WebDriver client does: exactly one match, and Marionette's walk for a shadow-root chain (`Command.findElement`, `findOrigins`).
3. Test: tests/wpt/crane/loaf2-testdriver-element-at-execution.html. Its 5 cases each passed 3/3 in Chrome 158 under wptrunner before Crane ran them.
4. Upstream: the missing await is drafted as a WPT issue (tmp/plans/loaf2-upstream-issue.md).
5. To trace a browser's run without changing it, add only `console.log` lines and read them from chromedriver's verbose log (`--webdriver-arg=--verbose --webdriver-arg=--log-path=...`). Count its Input.dispatchMouseEvent commands and acknowledgement times.

**Takeaway**: **When a browser passes a test_driver file that Crane fails on a stale or missing element, check whether the browser's pass is wptrunner re-finding the element by its selector path at run time. Trace the browser with console lines and the driver's log: a heavier trace changes what the leaked command finds.**
