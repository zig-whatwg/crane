# Spec Compliance: A testing API under a production-only WPT run is a launch option

**Date**: 2026-12-18
**Lesson**: When a spec says an API must not ship by default but WPT needs it, and WPT runs the release build exactly, make it a launch option of the Browser that the runner passes the way a user could, not a build option. Then expect every test and tool that leaned on the old always-on default to need the switch too.

**Why**: The TestUtils Standard section 3 says its interfaces "must not be enabled in the default shipping configuration", only in testing configurations "with special build flags, or when a specific non-default preference is set". A build flag would make the WPT build differ from the release, so Crane's rule that WPT runs the production configuration only leaves the preference. That is what Chrome does: Chromium's run_wpt_tests passes `--js-flags=--expose-gc` to the shipped binary (blinkpy/wpt_tests/product.py). Gecko does the same: its WPT profile sets `dom.testing.testutils.enabled`, which defaults to false in StaticPrefList.yaml. WebKit's GCController exists only in WebKitTestRunner, a separate test binary, which is not an option here.

**What Happened**: GitHub #601. build.zig declared `enable-test-utils`, but nothing under src/ read it, so every build installed `TestUtils` in every realm. Lane tu1 made it `BrowserConfig.enable_test_utils`: crane's `--enable-test-utils`, the C API's `enable_test_utils`, and a Profile's own copy for the workers it hosts. Codegen learns which constructs are testing APIs from the spec file they come from (src/webidl/codegen/testing_specs.zig → `Meta.testing_only`), because webref's IDL carries no such attribute. The binding installs them per realm. Turning the default off broke three kinds of callers that had relied on it without saying so:
- about 110 native tests that call `TestUtils.gc()`;
- perf_bench's memory pass and retained pages, which collect with it;
- console_parity, which compares the crane against the runner.

One caller does not name the API at all. tests/html/refcount_event_holds_test.zig opens a Browser of its own, wraps it in refcount_holders_helpers' Page, and collects through that helper's `collect()`, which runs `TestUtils.gc()`. A grep for the API's name misses it. Both native gates found it, as a ReferenceError in that one test. The full check lists every helper function that runs the API on a Page it did not make, then every file that wraps a Browser of its own in that helper.

perf_bench also has a trap of its own. Consoles frozen before the change (the cost base of the day, earlier rounds) refuse a switch they do not know, since crane is not in Chrome mode there. So perf_bench passes the switch only to a console whose `--help` lists it.

**Fix**:
1. Put the switch where the browser's own launch options live: the Browser's config, its C API struct, and its CLI. The WPT runner sets that same field, as it sets the CA bundle.
2. Decide exposure per realm at installation, reading the realm's Browser scope. Workers, frames, popups and isolated worlds then follow with no extra plumbing. A realm with no Browser answers false.
3. Find every caller of the API: tests, tools, and frozen binaries that a new tool version still launches. That includes callers that reach it through a helper, so grep for the helper functions that run it as well as for its name. Opt each one in explicitly; prefer the shared helpers, so most files do not change.
4. Feature-detect the switch in a tool that launches old binaries, rather than passing it blindly.

**Takeaway**: **A "testing configuration" in a production-only WPT run is a run-time launch option the runner passes like a user would; turning a long-default-on API off means finding every test, tool and frozen binary that relied on it.**
