# Testing: A differential case that cannot take its flag hides every difference behind it

**Date**: 2026-11-28
**Lesson**: A differential case that fails because one side refuses a flag says nothing about the behaviour the flag turns on; once the flag works, rerun the case and judge every call again before calling the remaining differences "the flag's".

**Why**: When a server refuses a command-line flag, the case never reaches the tools the flag enables. Every call then differs for one reason, and the report files the whole case as "pending the flag". The real differences of the feature behind the flag are still unknown, and nothing in the report shows that they are.

**What Happened**: Lane mcp3's final differential (11-28 3:12 AM ET) read 38/48 equal, with five cases differing "only because of rel2's pending flag parsing": the third-party tools case and four `flags:` cases. Lane mcpflags1 wired the flags into the one command line (tools/browser_cli.zig) and reran them against chrome-devtools-mcp 1.13.0. Three `flags:` cases became equal. The other two showed differences no one had seen: navigate_page did not print the page's third-party developer tools (McpResponse's `setListThirdPartyDeveloperTools` section); `execute_3p_developer_tool`'s parse error was not V8's JSON.parse text; and the navigation request carried a different Accept and no Sec-Fetch-User, because Crane's browser-UI navigation leaves the request's user-activation false. One was fixed in the lane. The others became a ruling and two queue items.

**Fix**:
1. When a flag or an input check blocks a case, file the case as "not run", never as "differs for the flag".
2. Once the blocker lands, run the case alone (`mcp_diff run --only <prefix>`) and read every differing call.
3. Each difference is then fixed, ruled expected by the integrator with evidence, or queued as a known gap with its item number in the expected list.

**Takeaway**: **A case that never reached the feature has not tested it: "pending the flag" is "not run", and the first real run is the differential's first verdict on that feature.**
