# Testing: A CDP test reads its own request's Network events, never the first

**Date**: 2026-11-30
**Lesson**: A page can make requests the test did not ask for, such as the default /favicon.ico after load. A test that waits for "the next `Network.loadingFinished`" after its fetch can therefore read another request's event. Pick the event by its request with `Client.waitNetworkEventFor` / `requestIdFor` (tests/devtools/cdp_client.zig).

**Why**: An HTTP(S) document fetches /favicon.ico when it declares no icon. Under the user's ruling icon2-8 that fetch starts at the first idle point after load, as Chrome's FaviconHandler starts after load. Its events go to every session with Network enabled, interleaved with the page's own requests. `Client.waitEvent(method)` returns the first event of that method, whichever request it belongs to.

**What Happened**: Lane icon2 moved the default favicon to the first idle point. Four tests in tests/devtools then failed or flaked:
- cdpt2's "gap 2" kept-body test failed 49 of 50 runs on macOS. On Linux it gave 3 FAIL and 3 FLAKY in 50 (x50-before-*.log).
- The "evicted" sibling test flaked on chat2.
- net_nav1's continueRequest test flaked twice in 50.
- G16 and net_nav1's Item 1 take the first event the same way. They showed no failure in 50 runs, but they have the same race.

Each test read the favicon's `loadingFinished` or `requestWillBeSentExtraInfo`, then asked for the wrong request's body or headers.

**Fix**:
- `waitNetworkEventFor(method, .{ .request_id = id })` or `.{ .url_suffix = "/data.json" }` returns that request's event. It leaves every other message queued, as `waitEvent` does.
- `requestIdFor("/data.json", &buffer)` names the request from its `requestWillBeSent`.
- For a paused request, match on `Fetch.requestPaused`'s `params.networkId`.
- tests/devtools/icon2_cdp_client_network_event_test.zig pins the selection over the pipe transport, with the favicon's events first.

**Takeaway**: **In a CDP test on an HTTP page, name the request before you wait for its events. "The next Network event" is whichever request the page made, and pages make requests on their own.**
