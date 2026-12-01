# Spec Compliance: A closed issue's browser table is a snapshot

**Date**: 2026-11-30
**Lesson**: The browsers' behaviour quoted in a spec or WPT issue describes the builds of that day. Probe the current builds before you rest a golden-rule-2 decision on it.

**Why**: Engines change their loaders without anyone revisiting old issues. The spec text can stay put while the majority it was written against moves underneath it. An issue closed as "the spec says X, the browsers agree" then reads as settled, but it no longer is.

**What Happened**: w3c/navigation-timing#155 (2021) reported that Firefox gives an initial about:blank document a PerformanceNavigationTiming entry and Chrome and WebKit do not. It was closed in 2022 with "about:blank should not have a navigation timing entry", and the test asserting 0 entries (wpt#30295) never merged. Lane frames1's probe on 2026-11-30 found:
- Chrome 157 and 158 now make that entry too: Blink's DocumentLoader::CommitNavigation creates one at every commit, including the initial empty document's synchronous commit.
- Firefox 161 makes it.
- Safari 27.0.1 makes none.

Read from the issue alone, the case was "spec + Chrome + Safari, no entry". Measured, it was "Chrome + Firefox, entry", and the user's ruling (frames1-3) went with that majority.

**Fix**: For every golden-rule-2 case, run a probe on today's builds (tmp/probes/frames1/: Chrome and Firefox headless, Safari through `open -g -j` on chat2). Report each document kind's count beside its URL. Cite the engine source at a current revision, and treat an issue's table as history.

**Takeaway**: **Quote an issue for what the spec meant, never for what the browsers do: measure the browsers on the day of the decision.**
