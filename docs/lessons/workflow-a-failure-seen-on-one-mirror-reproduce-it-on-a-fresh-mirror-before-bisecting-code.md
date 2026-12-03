# Workflow: A failure seen on one mirror - reproduce it on a fresh mirror before bisecting code

**Date**: 2026-12-03
**Status** (2026-12-03, 5:58 PM ET): the w4-m cause is now known. Test harnesses load zig-out/bin/whatwg_snapshot.bin from the mirror, and a V8 startup snapshot built from ANOTHER tree (exposure1's) was accepted without a check (GitHub #105). The rule since then: every test job builds `wpt-runner` earlier in the same job, at the same tree, before any test step, filtered runs included. The advice below stands, because a fresh mirror has no stale zig-out.
**Lesson**: When every failing run of a test shares one pool mirror, run the same tree and the same command on a fresh mirror, on the failing host and on another one, before blaming the newest merge.

**Why**: A mirror is more than the copied tree. crane-remote copies the source with `rsync --checksum --delete`, but it leaves the mirror's zig cache (`~/crane-caches/<mirror>`), its `tmp/` (the launcher's `tmp/test-launch/*.jsonl` timings) and `zig-out/` in place. A warm slot passes from lane to lane, so a mirror carries whatever the previous lane's builds and runs left there. "Fails on tree X" and "fails on tree X in mirror M" are different claims. A bisect over commits cannot tell them apart.

**What Happened**: After smil2 batch B merged (1ef6761dc), cdpd1_dom_editing_test ("an edit is seen by the page's mutation observers") failed on chat3. It failed in mirror w4-m, a warm slot smil2 had used and exposure1 used next, both on exposure1's tip and on main itself ("first run: fail ... alone: fail fail"). Gates of other trees, one of them on chat3, passed. The bisect blamed smil2 B, and lane svgtyped1, which held smil2's file by then, was asked to fix it. smil2 B's code turned out never to run on that page: an HTML page has no SVG element, so collectMatched's `svg_eligible` is false and DocumentState never exists. Runs of 1ef6761dc then passed everywhere it was tried: on chat.local, on chat3 in a fresh mirror, with the test file built alone and with the failing run's exact `-Dspec=devtools -Dtest-filter=` command (12/12 each). An observer-lifetime theory (a GC collecting an unnamed MutationObserver) was refuted by four diagnostic variants that passed on every tree. Only w4-m ever failed.

**Fix**: When a regression shows up after a merge:
1. List where each failing and each passing run happened: host, mirror, command (`crane-remote: host ... mirror ...` in each log).
2. If the failures share a mirror, run the failing tree with the same command in a NEW mirror name, pinned to the failing host (`crane-pool.sh pin <mirror> <host>`), and once on another host.
3. Bisect code only once a clean mirror reproduces the failure. Otherwise the cause is the mirror's state: clear its cache or retire the mirror name, and keep the evidence outside the merge gate's evidence directory.
4. Delete the extra mirrors and unpin them when done.

**Takeaway**: **A failure only one mirror shows is that mirror's until a clean mirror shows it too: reproduce on a fresh mirror on the same host before you bisect commits.**
