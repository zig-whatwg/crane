# Testing: A shipped path that only a harness reaches has never been tested

**Date**: 2026-12-09
**Lesson**: The first test that drove src/webdriver over HTTP found a leak on every Navigate To. The HTTP layer had shipped for months with no test of its own.

**Why**: The WPT runner played the WebDriver remote end itself (tests/wpt_runner/test_driver.zig). Nothing ran Crane's own remote end, so its request parsing never ran under a leak-checking allocator.
- `NavigateRequest.parse` returned the parsed value and dropped the `std.json.Parsed` arena that owned the URL.
- `Timeouts.parse` and `ExecuteScriptRequest.parse` had the same shape.

**What Happened**: Lane vendor1 moved test_driver's commands into src/webdriver's remote end, which the runner now drives as an in-process WebDriver client (GH #283). The lane added tests/webdriver/wd3_http_session_test.zig, which sends a real session's commands through `commands.handleCommand`. Its first run failed on a SafeAllocator leak at `protocol.zig parseFromSlice`, reached through `handleNavigate`.

**Fix**:
1. `NavigateRequest.parse` returns the `Parsed`, and the handler frees it.
2. `Timeouts.parse` frees its own arena; its fields are numbers, so nothing points into it.
3. `ExecuteScriptRequest` was deleted: Execute Script now goes to the remote end, which reads its arguments.

**Takeaway**: **When the only caller of a shipped path is a test harness's private copy of it, the shipped path has no tests. Give it one through its own entry point before moving the harness onto it.**
