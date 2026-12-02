# Testing: A mirror's tests/wpt does not choose the test a run gets - the host's one wpt serve does

**Date**: 2026-12-02
**Lesson**: Pointing a mirror's `tests/wpt` at a changed WPT tree (a cherry-picked upstream fix, a new pin) does not make `wpt_runner` run the changed test. The runner adopts whatever already answers :8000, and each pool host runs one `wpt serve`, on the live tree `~/crane-work/main/tests/wpt`.

**Why**: The ports are fixed (`tests/wpt_runner/wpt_server.zig`: 8000, 8443, 9000), and `WptServer.start` adopts any server that answers the port, whatever tree it serves. The page and its subresources come from that server. For an `.any.js` file, the server also generates the `.any.html` / `.worker.html` wrapper from its own copy of the file and its `// META:` lines. So a run whose local tree has the new test still executes the old one, and a "STABLE" result would measure nothing.

**What Happened**: Lane wptpick1 cherry-picked upstream wpt#65105 (`Date.now()` -> `token()` in html/semantics/scripting-1/the-script-element/module/dynamic-import/microtasks/basic.any.js) onto the fork. The brief asked for a verify on "a mirror whose tests/wpt points at your fork worktree". Reading `wpt_server.zig` showed that this would serve the shared tree's old test. lane-wptup1-handoff.md had found the same thing: "a sample on the new tree needs the host's one serve on the new tree = a closed window". With no window free, main moved the pin instead: it fast-forwarded the main checkout's tests/wpt, committed the gitlink and ran `crane-pool.sh sync-wpt`. The verify then ran on the live tree. Before running, each verify command checked what the serve returned: `curl -s http://127.0.0.1:8000/<file> | grep -cF "token()"` = 2 and `Date.now()` = 0. Result: STABLE over 20 runs in production and bug-finding, on macOS and Linux. On the old test, flakes5 had measured 5-7 of 20 failing.

**Fix**:

1. To run a changed upstream test before the pin moves, the host's serve must serve that tree: `crane-exclusive.sh restart-serve <tree>` in a closed window, then restart it back on the live tree. Otherwise, move the pin and `sync-wpt` first, then verify on the live tree.
2. Whichever you choose, the run's input check reads the SERVED file (`curl` on :8000), not the mirror's copy. chat.local's live tree follows main's jobs, not `sync-wpt`, so check there too.

**Takeaway**: **Verify a changed WPT test against what :8000 serves, not what the mirror's tests/wpt holds: the host's one wpt serve decides which test runs.**
