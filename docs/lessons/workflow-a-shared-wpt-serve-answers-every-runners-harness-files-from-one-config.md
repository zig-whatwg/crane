# Workflow: A shared wpt serve answers every runner's harness files from one config

**Date**: 2026-12-10
**Lesson**: Each pool host runs one `wpt serve`, and every runner on it adopts that serve. So a branch's changed testharnessreport.js or testdriver-vendor.js reaches its pages only through a serve whose aliases point at that branch's files.

**Why**: The runner adopts whatever already listens on the WPT ports (tests/wpt_runner/wpt_server.zig `start`, rules 1 and 4). It writes its own alias config only when it spawns the serve itself. A host's serve is started from that host's tree config (`crane-exclusive.sh restart-serve`, and the window queue's fresh serve for ab and sweep windows), and that config aliases /resources/testharnessreport.js to main's mirror. The runner's check, `requireRunnerReport`, looks for the report's marker line, which every runner's report carries, so a branch's runner accepts main's report without a word.

**What Happened**: Batch A of lane vendor1 (GH #283) set `window.__wptrunner_is_test_context` in the runner's report, as wptrunner's own report does. Its two smoke runs on a pool host adopted the host's serve, so every page got main's report, which does not set it. The runs passed (183 upstream files unchanged, 96 Crane tests passing) and proved nothing about the changed report. The lane noticed while planning batch B, whose vendor file can only be served through an alias. A has no way to serve its own report on a shared host, so A went back to main's report text, and the mark moved to batch B. B's A/B window sets the host's alias for the window alone and restores it, with the integrator's ruling.

**Fix**:
1. A branch that changes a file wpt serve answers through an alias (tests/wpt_runner/resources/) is not tested by any run on a shared host until that host's config points at the branch's copy.
2. To test such a file, set the alias inside a timed window that owns the host: edit `<tree>/config.json` (`cat ~/wpt-serve.tree` names the tree), run `crane-exclusive.sh restart-serve`, check with `curl` that the serve answers the branch's file, and restore and restart the serve before the window ends. Record both changes in held-files.md.
3. Otherwise keep the served file unchanged, and move the change to the batch that owns such a window.

**Takeaway**: **A served harness file comes from the host's serve config, not from the runner under test: check what the serve actually answers before you count a run as a test of the change.**
