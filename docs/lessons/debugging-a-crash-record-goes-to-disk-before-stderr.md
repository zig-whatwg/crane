# Debugging: A crash record goes to disk before stderr, because stderr may belong to someone who keeps nothing

**Date**: 2026-12-04
**Lesson**: A crash handler that reports only on stderr loses the report whenever stderr belongs to another program (an MCP client's pipe, a supervisor, a closed descriptor). The durable record must be written first, to a file the process chose at startup, with calls a signal handler may make.

**Why**: Under `crane --mcp` over stdio the MCP client owns the process's stderr. The client may discard it, may have exited (a write then raises SIGPIPE), or may restart the server at once. The OS crash report holds a stack but never stderr, so the version, commit and cause were nowhere. A handler that writes stderr first can die in that write (SIGPIPE) or block on a full pipe before it reaches any file.

**What Happened**: The user hit a crash under `crane --mcp`. The client's log had no stderr lines, it started a new server a second later, and the only trace was the OS crash report (GitHub #113). Lane cli1 added a per-channel crash log (macOS ~/Library/Logs/Crane[ Nightly]/crashes.log, Linux $XDG_STATE_HOME/crane[-nightly]/crashes.log). The handler appends the entry before the banner. Tests run a real crashing fixture with descriptor 2 closed, and with a stderr pipe whose reader exited first; both leave the entry.

**Fix**:
1. At startup (not in the handler): resolve the path through the platform (defaultLogDirectory), make the directory, store the path in a static NUL-terminated buffer, and trim the file when it is over its cap.
2. In the handler: open(O_APPEND|O_CREAT|O_NOFOLLOW|O_CLOEXEC, 0600). Write the header line in a write of its own, so a fault while symbolizing still leaves it. Then stream the trace through a std.Io.Writer whose drain is write(2), with a small buffer on the signal stack and no allocation or lock. Close the file, and only then write the stderr banner, which names the file.
3. The time is UTC, from clock_gettime: localtime_r reads zone files, which a signal handler may not.
4. Test the record with the stream gone: a fixture mode that closes fd 2, and a pipe whose reader is closed before the crash is triggered (the fixture waits on stdin, so the order is fixed).

**Takeaway**: **Write the crash record that must survive first, to a file chosen at startup, and test it with stderr closed and with a dead pipe. stderr is a courtesy to whoever is watching, not the record.**
