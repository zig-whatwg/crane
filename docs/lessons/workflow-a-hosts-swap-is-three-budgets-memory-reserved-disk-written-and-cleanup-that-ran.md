# Workflow: A build host's swap is three budgets - memory reserved, bytes written, and a cleanup that actually ran

**Date**: 2026-12-14
**Lesson**: When a shared build host swaps and its tests stall, measure memory, disk and cleanup separately. Memory admission counts what each compile process holds, by its mode. The disk queue comes from bytes written, not only from swap. And a cleanup is checked by how often it ran, not by how often it was armed.

**Why**: Three different budgets broke on the pool at once, and each looked like the others.
- Memory: the zig shim admitted builds by slots and by a ReleaseSafe-runner rule.
- Disk throughput: a slow NVMe was kept saturated by cache writes.
- Disk space: caches grew without bound, and the wipe meant to bound them never started on two hosts.
A fix to one cannot be shown on a host where the other two still hold the symptom.

**What Happened**: GH #440, lane pool440, 12-13/14. #433 and #437 failed on server2 under swap, with a disk at 100% and 486-819 ms waits.
1. Memory. Samplers took every process tree and every zig root compile over 1 GB, every 10 s, on all five hosts. My own build steps ran under a 2 s recorder, in a user scope that gave anon peaks and bytes written.
   - Measured roots: Linux Debug 2.4-5.1 GB; Debug with -Dsanitize-thread (an LLVM build) 9.4-13.4; ReleaseSafe wpt_runner 13.1-13.6; release console 14.1-15.0. macOS: Debug 6.6-9.6; wpt_runner 15.5; release console 17.4.
   - The shim's HEAVY ADMISSION counted four step names, and never a release console. While my `repl-exe -Dwpt-runner-release` compiled at 14.5 GB, ~/crane-heavy-gb held no entry for it.
   - TSan roots were sized as 3 GB Debug roots.
   - -j came from MemAvailable at a build's start. An idle server2 gave a test build -j14: 15 roots at once, 22.4 GB.
   - sar's worst intervals held up to 9 heavy roots at once: 7 release consoles beside 2 verify jobs at 12:40 PM on 12-13.
2. Disk throughput (GH #445). server2's NVMe (Lexar NQ7A1, the same model as server1) ran 80-97% busy at 250-450 ms await for hours, at only 30-40 MB/s of writes, with and without swap.
   - server2 wrote 10 TB in 5 days of uptime (/proc/diskstats).
   - One `zig build test` writes 26.9 GB; a cold gate's cache is 30 GB.
   - Direct reclaim also ran with 70-108 GB still available: 90,000-1.2 million pages per build step, and compact_stall at 550,170 since boot. That is high-order allocations under page-cache fragmentation, with the Normal zone's watermarks only 177/288 MB apart. Admission cannot fix it; vm.watermark_scale_factor can (tmp/remote/server-memory-sysctl-root.sh, the user's to run).
3. Disk space. Caches held 1,217 GB on server1, of which 862 GB had not been built there for 3-14 days; server2 held 1,121 GB and chat3 698 GB.
   - The wipe was armed at each job's end through tmux. chat3 has no tmux, and chat2's tmux is off the helper's PATH. They armed it 120 and 664 times and ran it 0 times (`grep -c` of the log's two kinds of line). chat3 reached 93%.
   - chat.local's wipe keyed on free disk, where the user's own ~470 GB counts. It wiped 6-18 warm caches a day, each a cold macOS build (verify 82 vs 61 min warm).

**Fix**:
1. Memory: a host ledger in the zig shim (`~/crane-mem/<pid>`). Each build reserves its heavy roots x HEAVY_GB plus j x ROOT_GB, with the TSan size under -Dsanitize-thread. Its j shrinks to what fits beside the other reservations and the memory in use now. It waits, oldest first, only when not one root fits. Sizes are measured per OS, and pool/jobs.log's per-job peaks re-derive them.
2. Space: `crane-cache-trim.sh`, run by the keeper every hour, never inside a timed window:
   - stale after 3 days without a build on that host;
   - a host budget, least recently used first, sparing a cache used in the last 6 h unless free disk is under 15% ([ruling pool440-2]);
   - a per-mirror cap applied between lanes;
   - nothing in use, with the trim's own callers excluded from the check: an `ssh` shell's command line names the path.
3. Throughput: its own issue (#445), because the levers are bytes written per build and the kernel's writeback and watermark settings.

**Takeaway**: **Size admission by what each process holds in its mode (release and TSan roots are 13-17 GB, Debug 2-9), read the disk's await against its write rate before you blame swap, and check a cleanup by its runs, not its arms: two hosts had armed theirs 784 times and run it never.**
