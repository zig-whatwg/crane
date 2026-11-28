# Debugging: a /proc file reports size 0, so readFileAlloc reads nothing

**Date**: 2026-11-28
**Lesson**: On Linux, every file under /proc stats as 0 bytes, whatever it holds. Zig 0.17's `Io.Dir.readFileAlloc` reads through a positional `File.Reader` into an allocating writer, whose `sendFile` path leans on that size, so for a /proc file it returns an empty slice. It returns no error. Read /proc with plain reads instead: `file.readPositionalAll(io, &buffer, 0)` into a fixed buffer, or `file.readerStreaming(io, &buffer)` followed by `allocRemaining`, or `std.c.open` + `read` as most of the tree does. Test the read on Linux against a live process, not only the parser on a sample string.

**Why**: The failure is silent and looks like "absent". Code that treats an empty read as "no such process" or "no such flag" carries on with the wrong answer. The parser's own tests pass, because they feed it strings.

**What Happened**: Twice. Lane linux1 found /proc/cpuinfo empty through readFileAlloc on server1 (tests/v8/platform_start_once_test.zig now reads it as a stream). Then lane rel2's CI job hook (`crane_release ci-hook`, tools/release/pool_slot.zig) walked /proc/<pid>/stat to find the job's Runner.Worker. Every read came back empty, and the first live job failed closed at "Set up runner": "ci-hook: no Runner.Worker among this process's ancestors" (run 46161194646, attempt 2, 1:43 PM ET 2026-11-28). The process name was tested first and ruled out: the runner's Listener is "Runner.Listener" in /proc. The parse tests had all passed. A Linux-only test that reads the test process's own stat and a known child's went red with the old reader and green with plain reads.

**Fix**: `pool_slot.procStat` opens /proc/<pid>/stat and reads it with `readPositionalAll` into a 4 KiB buffer (12562f5de).

**Takeaway**: **Never `readFileAlloc` a /proc file: it stats as 0 bytes, and the read comes back empty with no error. Use plain reads into a buffer (or a streaming reader), and test the read on Linux against a live process.**
