# Debugging: A crash handler starts a process without libc's fork(), because fork() takes the locks the crash may hold

**Date**: 2026-12-04
**Lesson**: To start a process from a crash handler, never call libc's fork(). It runs the atfork handlers, and malloc's prepare handler takes every allocator lock, which the crashing thread or another thread may hold. On Linux use the raw fork system call and only system calls until execve. On macOS use posix_spawn with attributes and file actions made at start-up, which is one system call. Test both with a crash that holds the locks.

**Why**: POSIX lists fork() as async-signal-safe, but glibc's and libSystem's fork() call the pthread_atfork handlers. Their malloc implementations lock every arena or zone there, so a crash while some thread is inside malloc deadlocks in the handler, and the process never dies. Opt-in crash reports (GitHub #129) start a reporter process at the crash. The whole point is a fresh process image, because the crashed one may hold the allocator's or curl's locks.

**What Happened**: #129 named fork() + dup2() + execve(). Lane cli3 used the following:
- **Linux:** std.os.linux.fork(), the raw syscall (Breakpad's Linux handler uses a raw clone for the same reason, exception_handler.cc GenerateDump). The child then makes only syscalls: setsid, rt_sigprocmask, open("/dev/null") and dup2 onto 0, 1 and 2, close_range(3, ~0) (or a close loop below the RLIMIT_NOFILE read at start-up), execve, and exit_group.
- **macOS:** posix_spawn. It is not on POSIX's safe list, but xnu's libsyscall/wrappers/spawn/posix_spawn.c `posix_spawn` builds its descriptor on the stack and calls `__posix_spawn` directly: no malloc, no lock, no atfork handler. The allocations (posix_spawnattr_init, posix_spawn_file_actions_init) were made at start-up, with POSIX_SPAWN_SETSID, POSIX_SPAWN_CLOEXEC_DEFAULT, an empty signal mask, and /dev/null on 0, 1 and 2.
- **Both:** the reporter gets no descriptor of the crashed process. An MCP client's pipes see EOF when the crashed process dies, never later.

**Fix**:
1. Prepare everything at start-up: the executable path, argv, an allowlisted envp (never the whole environment), and on macOS the spawn attributes.
2. In the handler, write the record first, then start the process, then the stderr banner.
3. Tests (tests/cli/cli3_crash_report_test.zig, with report_fixture.zig) cover three cases:
   - A crash with a pthread_atfork prepare handler that never returns. libc's fork() would hang there.
   - On macOS, a crash with the default malloc zone force-locked, as fork() locks it. Anything in the crash path that allocates would hang.
   - A crash whose test run must end while the server still holds its answer, which proves the crashed process neither waits for the reporter nor leaves it a pipe.

**Takeaway**: **In a crash handler, "fork()" means libc's atfork handlers and malloc's locks. Use the raw fork syscall (Linux) or a posix_spawn prepared at start-up (macOS), and test with the locks held.**
