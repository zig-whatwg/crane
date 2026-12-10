# Testing: A Crane test goes stale when its premise moves - check the premise before the engine

**Date**: 2026-12-10
**Lesson**: Most of the Crane tests that blocked the 0.1 gate when crane/ first joined the worklist were not Crane bugs. Each pinned a premise that had since moved: the runner's old harness setup, a spec change, a later ruling, or a browser claim nobody had re-checked.

**Why**: A Crane test is written by the lane that changed Crane, against that lane's runner and that day's rulings. Nothing re-ran it until the generation that first counted tests/wpt/crane/ (generation 244). By then the runner fetched the harness over HTTP like a browser, the spec had dropped MessagePort close events and moved scroll methods to Promise<ScrollResult>, the user had restored 150 interface objects, and browsers had changed. The test still asserted the old world. A file saved as UTF-8 but declared windows-1252 had "passed" under a runner that decoded it differently.

**What Happened**: Lane crt1 (GH #311): 22 Crane test files blocked at main. 18 were test bugs:
- the old runner's setup: c6-harness-page-setup (explicit_timeout from the manifest), sf-upgrade-insecure-requests (an upgrade-insecure-requests meta before the harness upgraded testharness.js itself);
- a moved spec or ruling: wt-port-channel and wt-nested-messaging (close removed), window-scroll-methods (Promise<ScrollResult>), exposure1-interface-objects (the restore ruling), ci1 read-back (a later majority ruling), wc3 (an upstream test since fixed);
- the browsers do otherwise: cn-inline-handler-set-location (Chrome checks CSP at install, as the test's comment said it did not), bc2-name-subtree-first (the name attribute renames only in Gecko), and three navigation tests ([the load-event microtask replace](testing-a-frame-navigation-in-its-load-events-microtasks-is-a-replace.md));
- the test itself: a UTF-8 literal in a windows-1252 file, a worker with no COEP header under require-corp, a race against a module script, a wrong expected colour, a retention the spec never promised, and an `eval` that Trusted Types blocks.
Four were real Crane bugs: the sl2-cost files, GH #61.

**Fix**:
1. For each failing Crane test, read its failing line and ask what premise it rests on: the runner's setup, a spec text, a ruling, a browser claim, the file's own bytes.
2. Check that premise today: `git log` of the Crane code it pins (a later commit with a ruling or a spec citation), the IDL in specs/idl/, wpt.fyi's aligned stable run, and a headless probe of Chrome and Firefox (`--headless=new --dump-dom` / `--headless`, a static server, the page reporting through fetch).
3. Fix the test to the premise that holds now, cite it in the test's comment, and keep its subject.

**Takeaway**: **A Crane test that nobody re-ran is a claim about the world on the day it was written: check its premise - runner, spec, ruling, browsers, its own bytes - before calling its failure a Crane regression.**
