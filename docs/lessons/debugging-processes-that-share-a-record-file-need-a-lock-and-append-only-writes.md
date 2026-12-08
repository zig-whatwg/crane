# Debugging: Processes that share a record file need a lock and append-only writes

**Date**: 2026-12-08
**Lesson**: When several processes write the same record files, as crash reporters and crashing processes do, each must hold a lock while it reads and decides, and must write its own record as one O_APPEND line. A whole-file rewrite by one process loses or repeats another's records.

**Why**: Every crash started its own reporter process. Each reporter read crashes.pending and crashes.sent, sent every key that was pending but not yet sent, and then rewrote crashes.sent in full from its own reading. Three crashes in one second on 2026-12-06 started three reporters at once. Each read the same unsent keys, each sent all of them, and each rewrote the record. The result was 8 events in Sentry for 4 crash-log entries. The crashing processes had the same problem with crashes.log: each wrote its entry's header, then spent milliseconds symbolizing, then wrote the trace. Three crashes landed as three headers in a row followed by three traces.

**What Happened**: Lane infra2 (queue 270, GitHub #179) turned both into tests that fail on the old code:
- two reporters run as separate processes against a capture server that holds each answer for 1 s, with 3 pending keys: the old code sent 6 POSTs;
- eight fixtures crash at once into one log: the old code left one entry inside another.
The fix took two locks.
- **The reporter** takes an flock on crashes.lock, waiting at most 30 s. It is not in a fatal path, and flock conflicts between two opens even within one process. Under that lock it re-reads pending and sent, and records each send or missing entry at once as one O_APPEND line. A reporter that dies partway therefore leaves the rest pending and records nothing twice.
- **The crash handler** takes an fcntl write lock on crashes.log with F_SETLK, retried every 50 ms with nanosleep, for at most 5 s. If that fails it appends without the lock: an interleaved entry is better than none. It never uses F_SETLKW, which would wait forever on a process stopped while holding the lock. Both calls are async-signal-safe. A third test pins the bound: while the test holds the log's lock, the crash waits about 5 s and still writes its entry.

**Fix**:
1. Read, decide and write under one lock. Re-read the shared state after taking the lock, never before.
2. Write each record with one `write(2)` to an O_APPEND descriptor, and never rewrite the shared file whole.
3. In a fatal path, a lock is only a try: bounded retries, then proceed without it.

**Takeaway**: **Shared record files take a lock around read-decide-write and append-only lines. A crash path's lock is a bounded try, never a wait.**
