# Spec Compliance: A paused request's resourceType is the interceptor's, not the Network type

**Date**: 2026-12-08
**Lesson**: Fetch.requestPaused's resourceType and a Fetch pattern's resourceType come from Chrome's loader types, not from Network.requestWillBeSent's type. A fetch(), an XHR and an EventSource are all blink kXhr: each pauses as "XHR", and a pattern of "XHR", "Fetch" or "EventSource" matches all three. A client that needs "fetch" vs "xhr" reads the Network event's type, as Puppeteer does.

**Why**: content/browser/devtools/protocol/network_handler.cc maps a pattern's protocol type to blink types ("Map several fetch-like CDP resource types to the underlying kXhr", crbug.com/40256663). The interceptor reports the request's blink type back as a protocol type. Chrome for Testing 157 shows it (tmp/probes/cdp3/probe12.mjs): under any of the three patterns, all three requests pause "XHR", while their requestWillBeSent types stay Fetch, XHR and EventSource.

**What Happened**: GH #87 3b (lane cdp3). Crane paused a page's fetch() as "Fetch", its Network type. Changing that to "XHR" ([ruling cdp3-5]) broke two things:
- A {resourceType:"Fetch"} pattern stopped matching fetch(), because patterns were compared type for type.
- Crane's own MCP server lost the "network mocks: by resource type" case (mcp_diff 105/121): it chose a mock by requestPaused's resourceType, while chrome-devtools-mcp's Puppeteer pairs requestPaused with requestWillBeSent and takes that event's type.

**Fix**: fetch_interception.interceptedAs maps Fetch and EventSource to XHR, for the paused type and for both sides of the pattern match. The MCP's handleRequestPaused reads the page's Network record by networkId and falls back to the paused type.

**Takeaway**: **When you change a protocol field to match Chrome, find every consumer that used it as a stand-in for a different field (here, the Network type) and the matching rules built on it, and probe the matching (patterns) as well as the report.**
