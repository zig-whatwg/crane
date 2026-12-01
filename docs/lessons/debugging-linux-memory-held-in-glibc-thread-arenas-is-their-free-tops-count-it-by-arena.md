# Debugging: Linux memory held in glibc's thread arenas is their free tops - count it arena by arena before choosing a remedy

**Date**: 2026-12-01
**Lesson**: When a Linux footprint is mostly "glibc arena" mappings and swings launch to launch, read each arena's own state at the benchmark's marks - which threads allocate from it, its heaps' resident memory, its `system_mem` and its free top chunk - with an LD_PRELOAD interposer over the frozen console; then try `MALLOC_ARENA_MAX` on the same binary before changing any code.

**Why**: glibc gives each thread that first calls malloc an arena of its own (malloc/arena.c `arena_get2`, glibc 2.43) while the process has fewer than 8 per CPU. A thread arena's free top shrinks only when a free of its own finds it past the trim threshold, which glibc raises by itself as large blocks come and go, and `malloc_trim(0)` - Crane's idle release - never trims it (malloc.c `mtrim` runs `systrim` for the main arena only). V8's libplatform starts `NumberOfProcessors() - 1` workers, at most 16, and each one that allocates gets an arena. So a 32-CPU host holds up to 16 free tops that no idle release reaches, in amounts that depend on which worker ran which compile job.

**What Happened**: hardfix3's owner accounting on server1 (2026-11-30) showed glibc arenas at ~16 MB median against Crane's heap at 2.3 MB on the attributes page, with a ~10 MB swing between launches. That made every Linux memory pair noisy. Lane retain1 wrote a ~300-line interposer (`.retain1/arenas.c`, untracked):
- It forwards malloc, calloc, realloc, memalign, aligned_alloc and posix_memalign to `__libc_*`.
- It counts calls per thread and reads each block's arena from its chunk header: NON_MAIN_ARENA means heap_info at the 64 MiB boundary, then `ar_ptr`.
- A dumper thread answers a request file without allocating.
- The dump covers each 64 MiB-aligned heap from /proc/self/smaps, plus `malloc_state`'s `top`, `system_mem` and `attached_threads` at the glibc 2.43 layout. glibc 2.43 removed fastbins, so `top` is at offset 8, not 96.
- Each arena's system_mem is cross-checked against the sum of its heaps' sizes, then `malloc_info`'s XML follows.

At dom.class-list's settled mark, 8 launches:
- 19 thread arenas held 16.5 MB resident (12.3-19.1 MB).
- Their free tops summed to 20.8 MB of system memory.
- Every one was made by a "V8 DefaultWorke" thread. The main thread reached them only through its tcache.

With `MALLOC_ARENA_MAX=1` on the same binary, RssAnon was 9.7 MB (9.70-9.82) against 25.8 MB, and the main arena grew only 3.4 -> 3.8 MB. With `MALLOC_ARENA_MAX=2` it was 11.6 MB, with one arena's ~2.2 MB top left.

**Fix**:
1. Split RssAnon by owner from smaps: glibc arena (an unnamed mapping on a 64 MiB boundary), `[heap]`, Crane's heap (`[anon:crane...]`), V8 (`[anon:v8...]`).
2. If the arenas dominate, dump each arena at the marks with an interposer. Get the threads, resident memory, free top and system_mem. Check the struct layout against the host's glibc source before reading it.
3. Run the same frozen console under `MALLOC_ARENA_MAX=1` and `=2`.
4. The remedy that landed is `mallopt(M_ARENA_MAX, 2)` in the platform's part of the process start before any thread (`platform.initializeBeforeThreadCreation`, which every host's main and the test runner call first, before the engine's step; `src/platform/kit/posix/root.zig` `shareMallocArenas`).
   - Every thread then shares the main arena and one more, each behind its own tcache. That is glibc's form of Chrome's one PartitionAlloc root with per-thread caches, and of Firefox's shared mozjemalloc default arena.
   - Measure the cap's time beside its memory, N by N, before choosing it. Chromium's choice is one root for every thread, but its ThreadCache absorbs what glibc's tcache cannot (7 blocks per size class, up to 1032 bytes).
   - With one arena, workers.start-stop read 1.123 with the launches apart: a worker's isolate start waited on the main thread.
   - Two read 1.029 and kept most of the memory: page.attributes 23.9 -> 11.1 MB, against 9.2 MB with one arena. Four kept less.
   - Fixed trim/mmap thresholds were rejected earlier (architecture-a-low-glibc-trim-threshold-returns-the-heaps-top-and-maps-every-large-buffer-afresh.md).
5. Place the cap before the first thread, and prove the placement with the interposer's first-call order. A thread takes its arena at its first malloc, and V8's workers allocate as they start. The first placement was `initializePlatform`, which crane.Process.init calls after `engine.initializeBeforeThreadCreation` has started libplatform's workers. The interposer, recording each thread's first call and the `mallopt` call in one sequence, put 4-5 workers' first mallocs (sequence 2-6) before `mallopt` (6 or 7). That left 2-5 thread arenas holding 4-7 MB, which every later thread was spread over. The red test had passed because it spawned its threads after the cap.

**Takeaway**: **Linux memory that sits in glibc arenas is free tops that malloc_trim cannot return. Count it arena by arena with an interposer, prove it with `MALLOC_ARENA_MAX` on the same binary, choose the cap from its time as well as its memory, and set it before the process makes its first thread - the engine's workers allocate as they start, so "at the platform's start" is too late if the engine's start comes first.**
