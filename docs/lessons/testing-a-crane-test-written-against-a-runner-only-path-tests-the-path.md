# Testing: A Crane test written against a runner-only path tests the path, not the browser

**Date**: 2026-12-10
**Lesson**: Nine Crane tests passed only because the old WPT runner defined test_driver's natives in every realm. Under wptrunner's path, the path every browser's WPT run takes, they failed exactly as they would in Chrome, Firefox or Safari.

**Why**: wptrunner sends test_driver's commands through one window, the test window, which its report marks (`__wptrunner_is_test_context`). Its message queue carries them to the runner:
- A frame or popup whose test_driver has no `set_test_context` throws "Tried to run in a non-testharness window without a call to set_test_context" (tools/wptrunner/wptrunner/testdriver-extra.js).
- A frame or popup that has one posts each command to that window, and only that window's own testdriver passes it on. A test window that loads no testdriver.js and testdriver-vendor.js passes nothing on, and the test times out.
- The command still runs in the frame or popup that sent it, because it carries that window's id as its context.

Crane's old runner answered testdriver-vendor.js itself and defined natives in every document (`html.embedder_scripts`), so any window's test_driver reached the runner directly. Crane tests written against it used that shortcut, and no upstream test does.

**What Happened**: Lane vendor1's batch B (GH #283) served the vendor file through wpt serve and made the runner a WebDriver client of the message queue. Its window ran in rounds, and each round's smoke stopped and restored the shared serve:
- Round 1: 5 Crane tests whose frames or popups called test_driver with no set_test_context.
- Round 2: 2 of the same 5, whose test windows loaded no testdriver, so their frames' commands went nowhere.
- Round 3's full A/B: 2 more, outside the smoke's list, whose test window loaded no testdriver.

Upstream files were unaffected: they already follow wptrunner's rules (cookies/resources/cookie-test.js `setTestContextUsingRootWindow`).

**Fix**: A Crane test drives a frame or popup the way upstream WPT does:
1. The frame or popup calls `test_driver.set_test_context(<the test window>)`, or `setTestContextUsingRootWindow()`, before any command.
2. The test window loads testdriver.js and testdriver-vendor.js, even when it calls no command itself.
3. The test does not count every message event: the test window also receives testdriver's own messages (filter by the data the test expects).

**Takeaway**: **Write Crane tests against the path browsers' runs take, not the runner's private one: a test that passes only because the runner gives every realm a shortcut tests the shortcut, and fails the day the shortcut goes.**

**Status (2026-12-11, lane min1)**: one upstream file at Crane's pin did rely on the shortcut, as a test bug: pageswap-push-navigation-hidden-document.html's popup was the test file itself, so it loaded testharnessreport.js and was its own test context (a third case beside the two above: its actions sit on a queue nothing reads). It timed out from generation 245 until upstream's fix 5f9b51009f was picked onto the fork (GH #404; lesson [testing-a-popup-that-loads-testharnessreport-is-a-test-window-of-its-own.md](testing-a-popup-that-loads-testharnessreport-is-a-test-window-of-its-own.md)).
