# Testing: Count a path on a route of its own - every page also asks for /favicon.ico

**Date**: 2026-12-16
**Lesson**: A test that asserts a page did NOT request some path must give that path a route of its own and count that route alone. A catch-all "unrouted" counter also counts the requests the browser makes by itself, such as the default `/favicon.ico`.

**Why**: HTML lets a user agent fetch `/favicon.ico` when a document names no icon (§4.6.8.9), and Crane does (src/html/icon_loading.zig). The fetch is asynchronous, after the document loads, so whether it has reached the server before a test checks its counts depends on timing.

**What Happened**: Lane md1's `--html-markdown-alternate` test linked an HTML alternate (`/fr`), which must never be fetched, and checked `site.count("/fr") == 0`. The test site (tests/cli/md1_site.zig) answered paths with no route with a 404 and returned ONE shared unrouted counter for any of them, so the check was really "no unrouted request at all". It passed on Linux. On macOS it failed once in a batched run: the gate's test run, and verify batched 9 of 10, alone 5 of 5. That happened whenever the page's favicon request landed before the check.

**Fix**: Give the path a route (`.{ .path = "/fr", .body = ... }`) so its count is its own (lane md1, 5906becbb). Never read a catch-all counter as one path's count.

**Takeaway**: **"The browser did not fetch X" needs X on a route of its own: a page's own requests (its favicon, a preload) land on any catch-all and turn the check into a race.**
