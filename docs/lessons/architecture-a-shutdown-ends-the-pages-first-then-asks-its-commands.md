# Architecture: A shutdown ends the pages first, then sends its stop commands

**Date**: 2026-12-15
**Lesson**: A stop command sent to a Browser's thread waits behind everything already queued there. One abort ends only the script running now. Under a page that saturates its thread, every stop command of a shutdown therefore waits for the page's whole backlog. A self-requeueing microtask chain is never aborted at all, because an abort waits for the checkpoint's end. Kill the agent first, at the engine (no script, callback, microtask or engine task of it runs again), and only then send the stop commands, which find the Browser ended and return at once.

**Why**: The daemon's SIGINT path stopped the MCP server, then the DevTools server, then detached the logger, then stopped the Browser. The DevTools server's uninstall of each session aborted one script per 20 ms round. The logger's detach was a plain `host.call` with no abort. The Browser's stop sent one abort, then a stop task queued behind the page's tasks and due timers. Under a busy page this took 16-42 s (GH #161). Chrome never waits for a page at shutdown. Headless Chrome's SIGINT handler destroys its browser contexts on the UI thread (headless_browser_main_parts_posix.cc). Each renderer process is then terminated (child_process_launcher.cc, ForceNormalProcessTerminationSync: process.Terminate(RESULT_CODE_NORMAL_EXIT), not counted as a crash).

**What Happened**: Lane idle2's red counted the page's callbacks that started after the daemon's shutdown began. A page of 400 busy timers, each logging as it started, kept starting them through the whole shutdown.

**Fix**:
1. `engine.killAgent` [agent_kill]: from any thread, set the agent's killed state first (the state the memory-limit kill sets, which every script entry and every withdrawal of a termination already reads), then call Isolate::TerminateExecution. No host hook is called, because the host asked.
2. `AgentHost.killed` is set by the host's kill and by the memory limit, and the loop and its pauses read it. Only the memory limit is a crash, so a shutdown is never announced as one.
3. `BrowserHost.endPages()`: the kill, then wake the pause and the loop. The Browser's thread leaves its loop and ends the Browser as after a crash. Every later command is BrowserGone.
4. The daemon's `stopServing` and the DevTools `Server.stop` / `Server.endPages` end every page before any stop command. `BrowserHost.stop()` keeps its order (post-then-stop is unchanged).

**Takeaway**: **At shutdown, kill the renderer before you ask it anything. A command queued to a busy thread is a wait on the page, and an abort ends only one script, so bound the shutdown by ending the agent at the engine first.**
