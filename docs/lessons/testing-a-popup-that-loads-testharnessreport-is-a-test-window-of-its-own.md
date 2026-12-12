# Testing: A popup that loads testharnessreport.js is a test window of its own, and nothing reads its testdriver queue

**Date**: 2026-12-11
**Lesson**: Under wptrunner, a popup page that loads testharnessreport.js marks itself as the test context and queues its own test_driver actions. The executor reads only the test window's queue, so those actions never run and their promises never settle.

**Why**: wptrunner's testharnessreport.js sets `window.__wptrunner_is_test_context = true` in every document that loads it (tools/wptrunner/wptrunner/testharnessreport.js, line 5). testdriver-extra.js `create_action` then pushes each action onto that window's own `__wptrunner_message_queue`. Only a window that is not a test context posts its actions to `set_test_context`'s window. The executor runs the resume script through Execute Async Script in the test window alone (executors/executorwebdriver.py, `WebDriverTestDriverProtocolPart.run` -> `get_next_message`), so a queue in any other window is never read. Crane's runner follows wptrunner (tests/wpt_runner/testdriver_client.zig), and so behaves the same way.

**What Happened**: Generation 245 lost html/browsers/browsing-the-web/history-traversal/pageswap/pageswap-push-navigation-hidden-document.html (1/1 -> TIMEOUT in both runs, both builds; GH #404).

- At Crane's WPT pin the file's popup was the test file itself (`window.open("?popup")`), so it loaded testharnessreport.js and awaited `test_driver.minimize_window()` on its own queue.
- Generation 244 passed only because the old runner defined test_driver natives in every realm. That runner-only path was removed in 336e3cede (vendor1).
- The first hypothesis was that the WebDriver remote end minimized the session's top-level window rather than the popup. It was a source reading, not a trace.
- A probe of the same shape recorded the facts instead: `popup is_test_context=true`, `after call: popup queue length=1 popup callback=null opener queue length=0`, and two seconds later `promise pending, visibilityState=visible, popup queue length=1`. The command never reached the remote end.
- Upstream had already fixed the file, six days after Crane's pin: web-platform-tests 5f9b51009f (Mozilla bug 2091146): "The popups of these tests were the test files themselves, so they loaded testharnessreport.js and acted as the main test window. Their testdriver actions were then never run, and the windows were never minimized."
- Chrome, Firefox and Safari had all timed out on the old file and pass the new one.

**Fix**:

1. main cherry-picked 5f9b51009f onto the fork (1f0543658; gitlink 30081105b). Its popup is a separate page that loads testdriver alone and calls `test_driver.set_test_context(window.opener)`.
2. crane/td-minimize-window-popup.html pins that shape through Crane's remote end. Minimize Window acts on the popup, the opener stays visible, and Set Window Rect restores the popup.
3. Generation 245's disposition records the loss under ruling min1-1.

**Takeaway**: **When a testdriver file regresses after a runner change, trace which queue its action lands on before suspecting the command: a window that loads testharnessreport.js is its own test context, and nothing reads its queue. Then read the file's upstream history: a fix after the pin explains a loss that matches the browsers' old result.**
