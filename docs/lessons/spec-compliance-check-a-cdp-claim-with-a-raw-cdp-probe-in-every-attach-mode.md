# Spec Compliance: Check a CDP claim with a raw CDP probe in every attach mode

**Date**: 2026-11-28
**Lesson**: Before building machinery to match "what Chrome does" over CDP, drive headless Chrome with a 60-line Node WebSocket client and log the requests server-side. Repeat the run with the page session alone, with Target.setAutoAttach, and with the overrides also sent to each attached session, as Puppeteer does.

**Why**: A CDP behaviour depends on which session set the state and which target a request belongs to. A reading of Chromium's code (devtools_instrumentation.cc OnWorkerMainScriptRequestWillBeSent) shows that a frame's worker gets the frame's overrides. It does not show what happens one level down.

**What Happened**: Lane net-nav1 built a mutex-guarded, cross-thread store of every tab's DevTools overrides (TabOverrideStore), so that a nested worker's main-script request would carry the ancestor tab's CURRENT User-Agent, Accept-Language and extra headers, "matching Blink". Lane netnav2's probe (tmp/netnav2/probe/cdp_probe.mjs, cdp_nested.mjs; Chrome 157.0.8103.51 headless) ran in all three attach modes and showed the opposite:

| Request | User-Agent | Accept-Language | Extra header |
|---|---|---|---|
| the Window's worker script | the tab's override | the tab's override | the tab's |
| the nested worker's script | Chrome's DEFAULT | the default | none |
| both workers' own fetch() | the copy made at creation | the default | none |

Both workers' navigator.languages stayed at the default too. The same probe confirmed that Chrome computes Content-Length from the body it actually sends: a Fetch.continueRequest postData override of 11 bytes went out with Content-Length 11. net-nav1 had kept the page's 3.

**Fix**: The store and its publish calls were removed. A nested worker's script request carries no override, and a worker's own requests carry only the user agent copy. The tests pin the probe's table, and the probe scripts are cited at the code.

**Takeaway**: **A CDP "Chrome does X" claim is checked by driving Chrome over raw CDP in each attach mode and logging what the server receives; a reading of instrumentation hooks is not evidence for the levels it does not name.**
