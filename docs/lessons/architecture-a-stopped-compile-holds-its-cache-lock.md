# Architecture: A stopped zig compile still holds its cache lock - gate a root before it runs, or let a waiter release it

**Date**: 2026-12-14
**Lesson**: A Zig compile child takes its cache manifest's flock and holds it, exclusively on a miss, until the compile ends. A compile stopped with SIGSTOP therefore blocks every twin that needs the same artifact. The pool's per-root memory ledger only stops a root while no process waits on a lock it holds.

**Why**: lib/std/Build/Cache.zig says it in so many words: "a process holding a Manifest will block any other process attempting to acquire the lock ... a cache miss guarantees the manifest file to be locked in exclusive mode". A twin is any compile that needs the same artifact. It may be a sibling root of the same build (shared C objects in the build's cache), or any build on the host (compiler_rt and libc++ in the global cache after a flag or toolchain change). If the stopped root waits for memory that the blocked twin's reservation holds, neither can move.

**What Happened**: Lane sched1 wanted to gate each root compile as it starts: stop it until the ledger has room. The integrator made the change conditional on showing that a stopped root holds no lock. It does:
- Two `zig build-obj` of one C file shared a cache. A was stopped 1.5 s in, and B used 0.02 s of CPU in 12 s, until A was continued.
- On Linux, /proc/locks shows the pair: `FLOCK ADVISORY WRITE <A> fc:00:8519796` and `-> FLOCK ADVISORY READ <B> fc:00:8519796`.
- On macOS the waiter blocks inside open(O_EXLOCK): it has no fd yet, so lsof cannot show it.
- Stopping a root before its first lock was not possible either. The maker spawns compiles by the absolute path in `--zig=`, which is the zig CLI's own resolved executable, and ZIG_EXE does not change it, so there is no exec hook.

**Fix**:
- Linux: a root that does not fit runs on probation (512 MB) and is then stopped. Every 2 s poll reads /proc/locks, and a stopped root that holds a lock with a `->` waiter on the same device:inode is continued and admitted at once (`mem-force`).
- macOS: never a signal. The whole build waits at its start (holding nothing), and its tracker gives each heavy root's share back as that root ends.
- The live test on server1: A was stopped at 17:58:29Z, mem-force continued it at 17:58:30Z, and B was admitted once room came. The build exited 0.

**Takeaway**: **Before pausing a process to ration a resource, find every lock it holds and who can wait on it; if you cannot see the waiters, do not pause - admit before it starts or not at all.**
