# Debugging: The OS's own crash report says what the process was running, and who started it

**Date**: 2026-12-06
**Lesson**: Before reproducing a crash from its panic stack alone, read the operating system's own report of it - on macOS the `.ips` file in `~/Library/Logs/DiagnosticReports/` - for every thread's stack (with inline frames), the process's launch time and its parent: it says which mode the program ran in and how long it lived, which the crash reporter's own record does not.

**Why**: Crane's crash log and its Sentry event hold the panicking thread's frames and the build. They do not hold the command line, the other threads, the parent process, or the time since launch. A guess about how the process was started then steers every repro: which entry point (console, `--mcp`, daemon), which pages, which load. The kernel's report records all of that for every crash, with no change to Crane.

**What Happened**: Queue 269. The 2026-12-06 nightly panicked four times on the user's Mac in "queue a long animation frame entry" step 1. Three crashes had near-consecutive pids and came within a second of `claude mcp list`, so the first run assumed `crane-nightly --mcp` started by Claude Code. It tried seven MCP flows on a scratch diagnostic build, found nothing, and escalated. The escalated run read the four `.ips` reports. Every main thread was in `crane.serveDaemon` blocked in `read` on the daemon's wake pipe, so the process was the plain daemon, not `--mcp`. Every parent was `zsh` (an agent's Bash tool, under ghostty), every launch was 3.9 s before the crash, and the browser thread's frames ran `rendering.updateTheRendering` -> `markPaintTiming`. The launch times pointed to the session transcript (`~/.claude/projects/<project>/<session>.jsonl`). There an agent had run `crane-nightly https://vercel.com/ --isolated --remote-debugging-port=off --mcp-port=off`, seven sites in parallel and then vercel.com three times. Its logs showed the page's uncaught exception just before each panic. From there one native red test reproduced the nightly's stack (tests/html/loafcrash_report_in_rendering_test.zig).

**Fix**:
1. `ls ~/Library/Logs/DiagnosticReports/ | grep <binary>`; each `.ips` is two JSON documents (a header line, then the body).
2. From the body read `procLaunch`, `captureTime`, `parentProc`/`parentPid`, `responsibleProc`, and every thread's `frames` (`symbol`, `sourceFile`, `sourceLine`; inline frames share an `imageOffset`). The main thread's frames name the program's mode.
3. Match the launch time against shell history and agent session transcripts for the exact command, then rerun that command, not a guess at it.

**Takeaway**: **A crash's own record says what failed; the OS's report says what was running - read the `.ips` (launch time, parent, every thread) before choosing what to reproduce.**
