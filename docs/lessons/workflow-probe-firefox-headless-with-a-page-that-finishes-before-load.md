# Workflow: Probe Firefox headless with a page that finishes before load

**Date**: 2026-11-28
**Lesson**: `firefox --headless --screenshot` is a quick Firefox probe on this Mac, but it shoots at the load event: write the probe page so every case has run and printed by then.

**Why**: Chrome headless has `--dump-dom` with `--virtual-time-budget`; Firefox headless has no DOM dump, only `--screenshot`, taken once the page has loaded. A testharness file whose promise_tests create their frames one after another is still running at load, and the screenshot shows "Running, 1 complete".

**What Happened**: Lane blk9 needed Firefox's designMode caret position for nine markups. The Crane test itself screenshotted half-run. A probe page that created all nine srcdoc iframes at parse time (the window's load waits for them) and wrote each result into a <pre> from the frame's onload showed all nine. A second trap: Chrome's renderer stops (dump-dom never returns) when script reads `.mode` of a user-agent shadow root (a <use> element's), which is no ShadowRootMode value there; a hang in a Chrome probe can be the probe, so split the test file and bisect.

**Fix**:
1. Serve the WPT tree locally (`python3 -m http.server` in tests/wpt) and put a throwaway probe page under crane/ (delete it after).
2. Make the page do all its work before load (frames created synchronously, results written synchronously or from their onload).
3. `firefox --headless --no-remote --profile <scratch> --window-size=W,H --screenshot out.png <url>`, then read the PNG.

**Takeaway**: **Firefox headless screenshots at load: a probe page must finish before load, and a hanging Chrome probe may be a renderer stop on what the page reads.**
