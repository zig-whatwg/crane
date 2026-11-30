# Spec Compliance: A browser's WPT result can come from its test profile, not its shipping behaviour

**Date**: 2026-11-30
**Lesson**: Firefox's wpt.fyi runs never request a page's default /favicon.ico, because its WPT profile turns that off. So a behaviour Crane copied from a browser's normal session can fail tests the same browser passes on wpt.fyi.

**Why**: wptrunner starts Firefox with the prefs of the profiles that Firefox's `testing/profiles/profiles.json` lists for "web-platform-tests": base, common, unittest-required, unittest-features and web-platform. It reads them in tools/wptrunner/wptrunner/browsers/firefox.py, and tools/wpt/browser.py `install_prefs` fetches them from mozilla-firefox/firefox. `common/user.js` sets `user_pref("browser.chrome.guess_favicon", false)`, and `LinkHandlerChild.addRootIcon()` (browser/actors/LinkHandlerChild.sys.mjs) adds the default icon only when that pref is true. Chrome's run differs in other ways: its default favicon's CSP check is silent (Blink Document::DefaultFaviconAllowedByCSP, kSuppressReporting), and its resource timing entry came about 52 ms after load in lane icon2's probe. Crane's WPT run is its production configuration (AGENTS.md) and has no such profile.

**What Happened**: Lane icon2 followed the browsers' normal sessions, measured by a probe:
- [ruling icon2-2]: a resource timing entry for the default favicon (all three browsers make one);
- [ruling icon2-3]: a CSP report when the default favicon is blocked (Firefox, Safari and the spec);
- [ruling icon2-8]: the default favicon at the first idle point after load.
Its FULL A/B then lost three CSP files 10/10: object-src x2 counted a report they did not expect, and report-multiple-violations-01 counted 3, not 2. It made six more files timing-dependent: sizes-redirect, cors-preflight, font-timestamps, droppedentriescount and the trusted_types eval subtests, each counting the favicon's entry or event when it landed early. On wpt.fyi at the same WPT revision, Chrome, Firefox and Safari pass every one of them.

**Fix**:
- The user ruled option B. [ruling icon2-12]: the default favicon makes no resource timing entry (the spec: its request has no initiator type). [ruling icon2-13]: its CSP check is silent (Chrome's).
- Explicit icons keep the entry and the report.
- The evidence table (the profile line, Gecko's reader of it, and the aligned wpt.fyi results) is in lane icon2's handoff and its messages to main.

**Takeaway**: **Before following a browser's normal-session behaviour for something every page gets - a default fetch, an implicit request, a timer - read how that browser is configured for WPT: Firefox's testing/profiles, the flags in wptrunner's browsers/*.py. A browser that passes a test may pass only because its runner turns the behaviour off.**
