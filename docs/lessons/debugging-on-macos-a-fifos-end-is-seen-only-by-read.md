# Debugging: On macOS a FIFO's end is seen only by read(2), never by poll, select or kqueue

**Date**: 2026-12-04
**Lesson**: On Darwin, poll, select and kqueue report a FIFO (a named pipe) readable only while it holds bytes. When its last writer closes they report nothing, not even after a wait, but a read returns 0. A reader that waits for readiness before it reads never sees the end of a FIFO.

**Why**: Darwin's read filter for a FIFO counts the bytes waiting and raises no EOF. poll and select are built on the same filter. A pipe and a socket raise EOF; only the FIFO does not. Go's runtime keeps FIFOs off its kqueue poller on Darwin for exactly this reason (golang/go#24164; src/os/file_unix.go `newFile`).

**What Happened**: `crane --mcp < fifo` never exited after the client closed its end of the FIFO, while the same session over a pipe did (queue 187). The MCP stdin thread waits on stdin and a wake pipe in `devtools_transport.waitReadableOrWoken` (poll) before it reads. Lane cli2 measured the cause with a C probe on Darwin 27.2:
- FIFO: poll reported POLLIN for the line, then timed out again and again, with no POLLHUP. select found nothing readable, and kqueue raised no EV_EOF. A non-blocking read returned 0.
- Pipe: poll reported POLLIN|POLLHUP and kqueue raised EV_EOF.
Linux's poll reports POLLHUP for a FIFO whose writers have gone.

**Fix**:
1. Tell a FIFO from a pipe. Both report S_IFIFO, but only a FIFO has a path: `fcntl(F_GETPATH)` fails with EBADF on an anonymous pipe.
2. Wait on a Darwin FIFO with a timeout (10 ms doubling to 250 ms). Bytes and the wake end the wait as before.
3. When an interval passes quietly, make one read that cannot block. Set O_NONBLOCK for that read only and restore the flags after it, because the flags belong to the open file description, which another process may share. A result of 0 means the end; EAGAIN means a writer is still there.
4. A plain blocking read (Go's choice) also sees the end, but nothing can wake it. Crane's stop path needs the wake to end a read on a client that keeps its end open.
5. Test with a real `mkfifo`, and give the test a watchdog that fires the wake, so the red run fails instead of hanging (tests/platform/cli2_fifo_eof_test.zig).

**Takeaway**: **On macOS, readiness APIs never report a FIFO's writers going: anything that waits on a FIFO must also read to learn its end. Test descriptor behaviour on a real FIFO, not only a pipe: the two differ.**
