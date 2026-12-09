# Testing: Page.navigate answers at ready-to-commit - wait for the load before scripting the new document

**Date**: 2026-12-08
**Lesson**: CDP's Page.navigate answers when the navigation is ready to commit, not after the new document committed, so a test that evaluates script right after the answer can still run it in the OLD document. When the test is about the new document, wait for its Page.loadEventFired (or another event of the new document) first.

**Why**: Chrome's PageHandler sends Page.navigate's result from ReadyToCommitNavigation, and Crane does the same (domains/page.zig answers pending navigations at the `ready_to_commit` milestone). Between the answer and the commit, the old document is still the tab's active document. A host evaluation, or a Runtime.evaluate with no context id, can land in it.

**What Happened**: Lane cdp3, GH #87 F3c2d. Three browser-session Fetch tests navigated the page with Page.navigate and then started a fetch() with the host's evaluate. Whenever the evaluate won the race, the fetch belonged to the old document, which was loaded before the browser session's Fetch.enable and so is never held. The test then waited 60 s for a Fetch.requestPaused that never came. On Linux's gate under load this happened in 1 or 2 of 5 runs alone; on macOS it never showed.

**Fix**: Enable Page on the page session, drop any queued Page.loadEventFired, navigate, and await the next Page.loadEventFired before scripting the page (tests/devtools/cdp3_browser_fetch_pages_test.zig `navigateAndLoad`, `navigateHeld`).

**Takeaway**: **A CDP command's answer is not the state change it asked for: Page.navigate's answer means "about to commit", so wait for the new document's own event before touching it.**
