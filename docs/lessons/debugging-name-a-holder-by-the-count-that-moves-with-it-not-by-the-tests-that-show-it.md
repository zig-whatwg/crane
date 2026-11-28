# Debugging: Name a holder by the count that moves with it, not by the tests that show it

**Date**: 2026-11-28
**Lesson**: 38 handle-gate holders were baselined as "pages the back/forward cache keeps" because they were back/forward cache tests. A probe that printed each candidate holder's own count at every settle stage showed the cache empty at every reading. The leaked object globals moved one for one with closed popups' records instead.

**Why**: A leak reading gives a number, not an owner. The test directory names the feature the test exercises, which is the first guess at what holds the leaked objects. A test of feature X also opens windows, workers and fetches of its own: the bfcache tests open their pages in `window.open(..., 'noopener')` popups through RemoteContextHelper. The guess also came with a mechanism ("the settle's about:blank navigation can leave the test page cached") that the code contradicts. Browser.navigate evicts every kept page before it unloads the page, and the host's page is never kept.

**What Happened**: Lane gate2's FULL bug-finding runs left 73 settled holders. It grouped 39 of them by directory (back-forward-cache/, not-restored-reasons/, navigation-api *after-bfcache*, web-locks/bfcache/), gave them owner hleak-bfcache1, and briefed lane hsettle1 to flush the bfcache before the reading.

Before any flush was written, hsettle1 built a probe: a bug-finding runner whose settle printed, at its start, after closing the file's windows, after its navigation, at the reading and 4 s later:
- the BackForwardCache entries;
- dom.auxiliary_navigables.count (the Popups records: "open ones, and closed ones a Window still shows");
- traversables, service worker registrations, WorkerRegistry links, live_agents;
- live_object_globals, context globals, wrappers and node wrappers.

Over 83 files on server1:
- the cache held 0 pages at all 127 readings (1 to 5 at the settle's start, evicted by closeOldWindows);
- in every one of the 38 files the object-global delta equalled the Popups-record delta, with only the host's page open;
- the records piled up within a runner process (30 in one) and fell only at a Browser restart.

The holder is a closed popup's Window and realm, which is hleak-oac1's mechanism. The integrator folded the 38 into hleak-oac1 and raised its priority: a long-running host that opens popups leaks one Window per popup. A bfcache flush would have been code with nothing to flush.

**Fix**:
1. Before naming a holder, list every object that could hold the leaked kind (here: kept pages, closed popups, workers, registrations) and find a per-Browser count for each.
2. Probe: print every count at every stage of the reading (start, after each step of the settle, at the reading, and later than any timer involved). Run it over the suspect files and a sample of unsuspected ones.
3. Name the holder whose count moves one for one with the leak. Rule out the ones that read 0.
4. Keep the probe out of the commit. Keep one count on the gate's own line (the settle now prints `bfcache pages N` on every leak and unsettled line), so a later path that keeps a page shows up.

**Takeaway**: **A test directory names what a test exercises, not what holds its leak: probe every candidate holder's count at every settle stage, and name the one that moves one for one with the leak before writing its fix.**

**Status (2026-11-28, later that day)**: by main 2d0ec08eb those closed-popup holders read 0 / 0 on both sides in a base-against-tip measurement (likely rc10's realm-retention fix), and 37 of the 38 left the baseline with 6 others. The same lane's later lesson in the counting: compare a holder base against tip in the same order and at the same load (whole-worklist sweeps, sides alternating) - a file's delta depends on its neighbours and the host's load, so a tip-only rerun or a reordered list proves nothing.
