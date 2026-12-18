# Testing: A targeted A/B runs every Crane test of the area the change reaches, not only the ones its name prefix matches

**Date**: 2026-12-17
**Lesson**: A lane's `--crane-tests` list must hold every Crane test of every area its diff reaches. For a change to fetch or the HTTP cache, that means all of `net-fetch-*`, `preload-*` and `prefetch-*`, not only the tests that share the lane's or the feature's prefix. A Crane test outside the list is not run, so the A/B cannot see that it broke.

**Why**: tests/wpt/crane/ files enter an A/B only through `--crane-tests`. A lane usually lists its own new tests and the ones whose names match its feature (`hc1-*` for the HTTP cache lane), but the area's older tests carry other prefixes. A cache change reaches every fetch: `net-fetch-async.html`, written by the network lanes to test fetch()'s parallelism, fetches one URL twice at once, which is exactly what an in-flight cache wait changes.

**What Happened**: hc1 (#570, main 99bbefd08) made a request for a key whose response is on its way wait for that response's headers. Its targeted A/B ran the `hc1-*` Crane tests, and all passed. `net-fetch-async.html` subtest 3 ("two fetches are in flight at once", < 1900 ms over two 1 s fetches of `/common/slow.py`) then failed 4 of 4 on main. A later lane found it, not hc1's A/B, and #583 called it a regression. A three-browser probe (lane hc2, 2026-12-17) then showed the test was the claim to question. Chrome 159 took 2016 ms and Firefox 161 took 2056 ms for the same pair, because both hold the second request behind the first one's headers. Only Safari 27.3 overlapped them, in 1006 ms. The diagnosis in #583 ("waits for the write to END") was also wrong: slow.py sleeps before its headers, so "until the headers" is the whole second. Both facts would have been on the table at hc1's merge if its A/B had run the test.

**Fix**:
1. Before queueing an A/B, list the Crane tests of each area the diff reaches by what they exercise, not by name. For the area's prefixes, use `ls tests/wpt/crane | grep -E '^(net-fetch|preload|prefetch|hc[0-9])'` for fetch and the cache. For the mechanism, grep the tests for it, e.g. `grep -l "fetch(" tests/wpt/crane/*.html | xargs grep -l "Promise.all"`. Put all of them in `--crane-tests`.
2. When an older Crane test fails after a change, probe it in Chrome, Firefox and Safari before deciding which side is wrong. For a timing or ordering claim, use a probe page whose server logs when each request arrives.
3. Read the test's server resource before you read the cache. A delay before the headers and a delay in the body are different cases for every browser's cache lock.

**Takeaway**: **A targeted A/B's Crane list holds every Crane test of the areas the change reaches (net-fetch-* for any fetch or cache change), found by what the tests exercise, not by the lane's name prefix.**
