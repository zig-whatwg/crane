# Workflow: Probe a failing Crane test in three browsers before fixing Crane

**Date**: 2026-12-11
**Lesson**: A Crane test's expectation is a claim about what browsers do; run the exact file in Chrome, Firefox and Safari, through a wpt serve, before treating its failure as a Crane bug.

**Why**: Crane's own tests (tests/wpt/crane/) are written by lanes from the spec text and from what they believed the browsers do, and nothing checks them against a browser before they land. A test that asserts something no browser does fails in Crane forever and blocks the 0.1 gate, and "fixing" Crane to pass it moves Crane away from the browsers.

**What Happened**: Lane nav5 (GH #247, #248) took eight navigation and browsing-context Crane tests that still failed. A three-browser run of each file found six test bugs and one stale ruling:
- a frame navigated in its load event's microtasks is a replace in every browser (the lesson testing-a-frame-navigation-in-its-load-events-microtasks-is-a-replace.md);
- a child's `postMessage` reports are tasks of their own, and the iframe element's load event may come before them: Chrome had delivered two reports, Safari one, Firefox one or two, Crane one;
- `frame.contentWindow instanceof Window` is false in every browser (another realm's Window);
- an iframe `name` set after insertion names no navigable (spec-compliance-an-iframe-name-only-initializes-the-target.md), so a named-access test that set it late tested nothing;
- `getSelection()` of a removed frame's document is null in every browser and in the Selection API;
- a test asserted the Chrome + Safari majority for ancestorOrigins masking although a ruling follows the newer spec Firefox ships.
Only one file (or2-named-opener) was a Crane bug, in two mechanisms, and the probe there also showed that all three browsers take a named frame's opener from the receiver, not the spec's entry document.

**Fix**:
1. Serve the WPT tree yourself, on ports no pool or local serve uses: a copy of tests/wpt/config.json with every port moved (e.g. +20000) and an `aliases` entry `{"url-path": "/resources/testharnessreport.js", "local-dir": "<dir>"}` whose testharnessreport.js posts `add_completion_callback`'s results to a small collector on 127.0.0.1. Run `python3 wpt.py serve --config <copy>` in the main checkout's tests/wpt. The real serve gives `pipe=trickle`, `.sub` substitution and the web-platform.test hosts a static server does not.
2. A second alias (`"/<lane>probe/"` -> a scratch directory) serves staged copies of the test with a `resources` symlink to crane/resources, so a fix is checked in the browsers before it touches the shared tree.
3. Chrome and Firefox headless with throwaway profiles, Safari with `open -g -j` and its tabs closed by AppleScript matching only the probe's port (probe-browsers-in-background).
4. For one unclear assertion, a diag page that reports each read as its own subtest name (`test(() => assert_equals(value, "<see>"), label + " = " + value)`) shows every browser's value at once; the same page in tests/wpt/crane/ shows Crane's. Delete diag files from the checkout and the hosts' shared trees after.
5. Stop the serve by the pids of its listeners too: its root forks one process per port, and killing the root alone leaves them holding the ports.

**Takeaway**: **When a Crane test fails, the first run is the file in Chrome, Firefox and Safari: if they fail it too, the test is the bug.**
