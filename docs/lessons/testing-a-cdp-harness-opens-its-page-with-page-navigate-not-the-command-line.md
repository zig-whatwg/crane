# Testing: A CDP harness opens its page with Page.navigate, never with a URL on the command line

**Date**: 2026-12-17
**Lesson**: A harness that drives a browser over CDP starts it with no URL. It attaches and enables Page and Runtime first, and only then opens the page with Page.navigate and waits for that navigation's load event.

**Why**: A URL on the command line starts loading as soon as the browser starts. That is before the harness has read the "DevTools listening on" line, connected, attached and enabled anything. So:
- the page's load event can fire before Page.enable, and a harness waiting for it waits forever;
- console messages from before Runtime.enable arrive only if the engine replays them (V8 does, but only for its own stored messages);
- a Runtime.evaluate sent before the commit runs in the outgoing about:blank. The navigation then destroys that context and the evaluation with it (lesson architecture-cdp-commands-wait-for-the-navigation-chrome-suspends-sessions.md).

Puppeteer and Playwright avoid all three the same way: launch, then `page.goto(url)`, which sends Page.navigate and waits for that page's load. Page.navigate is also a browser path in its own right: Sec-Fetch-User is ?1 for it, as it is for the address bar.

**What Happened**: GitHub #549 batch 3c moved tools/fw_matrix and tools/console_parity off the console, which had taken `repl <url>` and then read typed input after the load. The handoff's first sketch was `crane <url> --remote-debugging-port=0`, then attach and evaluate. That has no reliable signal that the evaluation reaches the test page rather than about:blank. tools/crane_cdp.zig instead does the following:
- starts `crane --remote-debugging-port=0 --mcp-port=off` with no URL;
- attaches to the first page, retrying Target.getTargets, because the crane prints its banner before it opens its first window;
- enables Page and Runtime and sets auto-attach for workers;
- sends Page.navigate, clears its load flag first, and records any Page.loadEventFired that arrives while it is still waiting for navigate's own answer.

**Fix**: For a new harness, use crane_cdp.Conversation, or follow its order: argv with no URL; the endpoint read from the banner line; attach; Page.enable and Runtime.enable; Page.navigate; then the load event, with a deadline. The evaluations come only after that.

**Takeaway**: **Never hand the browser the URL a CDP harness is going to read: start it on about:blank, enable what you listen to, then Page.navigate and wait for that navigation's load.**
