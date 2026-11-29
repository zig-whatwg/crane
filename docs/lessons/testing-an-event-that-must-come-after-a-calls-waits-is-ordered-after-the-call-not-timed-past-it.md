# Testing: An event that must come after a call's waits is ordered after the call, not timed past it

**Date**: 2026-11-29
**Lesson**: When a test needs something to happen after a call has finished waiting (here, an alert the tool must not answer), a timer set inside the call bets that the call's waits are shorter than the timer. Order the event after the call returns instead, through a path the call does not watch.

**Why**: chrome-devtools-mcp's WaitForHelper (src/devtools/mcp/wait.zig) waits after every action: up to 100 ms for a navigation to start, then until the DOM has been quiet for 100 ms. A dialog that opens inside those waits is answered by the tool's dialogAction. The waits are wall time: a page timer and the MCP side's 100 ms both stretch when the host does not run the threads.

**What Happened**: tests/devtools/mcp1_script_test.zig "a dialog left open ..." ran `setTimeout(() => alert('later'), 400)` inside evaluate_script and expected list_pages to show the open dialog afterwards. It failed once in a load-8.6 gate on chat.local (queue 47). Starved on chat2 (the test at background QoS beside N background-QoS spinners), main's binary failed 0/15 at 8 spinners, 1/15 at 24 and 10/10 at 48. Every failure showed "## Pages" without "# Open dialog": the alert came inside evaluate_script's waits and was accepted there. The fix: evaluate_script only defines `window.later`, and the harness's evaluateBetweenCalls then runs `setTimeout(later)` over the MCP server's own CDP session, outside any tool, so no wait watches the dialog.

**Fix**:
1. List every wait the call makes after its action (here wait.zig's two) and ask whether the test's event could land inside one on a slow host.
2. Make the event follow the call's return: a second step the test issues after the call, on a path the call does not watch.
3. Prove it starved, red with the old test and green with the new.

**Takeaway**: **A delay chosen to outlast a call's waits is a bet on the host; order the event after the call returns, and the test holds at any speed.**
