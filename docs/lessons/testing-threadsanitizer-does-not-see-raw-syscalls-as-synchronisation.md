# Testing: ThreadSanitizer does not see raw syscalls as synchronisation - pair a pipe handoff with an atomic

**Date**: 2026-12-10
**Lesson**: Two threads ordered only by `std.os.linux.write` and `read` on a pipe are ordered for the kernel and the CPU, but ThreadSanitizer sees no happens-before edge between them and reports the handed-over fields as a data race; publish them with a release store before the write and an acquire load after the read.

**Why**: TSan builds its happens-before graph from the operations it instruments: atomics, and the libc calls it intercepts (pthread, futex wrappers, `read`/`write` through libc). Zig's `std.os.linux` makes the system call itself, so the pipe's ordering is invisible to it. The memory really is ordered (a syscall is a full barrier, and the reader cannot return before the writer's byte), so the report is about TSan's model, not a real bug - but `test-verify -Dsanitize-thread` fails all the same, and a real race in the same shape would be hidden if such reports were waved through.

**What Happened**: Lane linperf1 took over lane icount1's Linux instruction counting (tools/perf_bench/perf_event_linux.zig). `spawn` starts a launcher thread that opens inherited perf_event counters on itself, spawns the engine, writes its result into a `Job` on the caller's stack and then one byte into a pipe; `spawn` waits for the byte and reads the result. The plain verify run passed 71 of 71; the ThreadSanitizer run failed 2 of 71 with "data race ... perf_event_linux.zig:212 in spawn", the write at :250 by the launcher thread. Every launch the window makes goes through this path, so the report would recur in every TSan run of the tool.

**Fix**:
1. Keep the pipe (the caller sleeps in read(2), and so does the launcher afterwards, retiring nothing between the launch's marks).
2. Add `done: std.atomic.Value(bool)` to the handed-over struct: the launcher stores `true` with `.release` after its last write and before the byte; the caller, after the byte, loads it with `.acquire` (a spin that ends at once).
3. Re-run `zig build test-verify -Dverify-files=<the file> -Dsanitize-thread`: 71 of 71.

**Takeaway**: **A handoff ordered only by raw syscalls is invisible to ThreadSanitizer: add a release/acquire atomic beside it, so the sanitizer sees the order the kernel already gives.**
