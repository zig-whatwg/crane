# Workflow: A build's disk writes are counted per step, per process and per file - and a test waits on fsync, not on reads

**Date**: 2026-12-14
**Lesson**: To find what a build writes, take three independent counts of one step and reconcile them before reading any row: the whole tree's rusage block-outs, each process's `/proc/<pid>/io` write_bytes less its reaped children's, and the files the step left, by path. To find what a slow disk does to tests, probe a 4 KiB write plus fsync, not a read.

**Why**: A parent's `/proc/<pid>/io` includes every child it has reaped (`wait_task_zombie` adds them), so a per-process table summed as is counts most bytes twice. Sampling misses each process's writes after its last sample, so only a reconciled total says how much the table saw. And a disk queue full of build writeback hurts the processes that write and sync, while reads go to the device ahead of it: on server2, reads took 0.2 ms while fsyncs took seconds.

**What Happened**: GH #445: server2's NVMe ran 80-97% busy for hours, and time-bounded tests failed (#433, #437). Lane disk445 measured each gate step on server2 with a scratch script (measure.sh, iosample.py and fsync_probe.py in the lane's tmp/disk445/remote/, not committed). It took rusage `%O` from `/usr/bin/time`, sampled `/proc/<pid>/io` every 0.25 s and attributed each process its value less its children's, and listed every file under the mirror's cache, the global cache, the work tree and /tmp modified after a marker. The three counts agreed within 1%.
- A warm `zig build test` after a one-line src/ change wrote 23.6 GB. 73% of it was 18 test executables that each link the whole engine, at 1.0-1.45 GB apiece: 0.77 GB of content, of which 0.45 GB is DWARF, with about 25% dead space left by Zig's ELF linker.
- The <dir>-alone link checks, linked and never run, wrote 2.9 GB.
- A cold build compiled v8_wrapper.cpp 26 times, from byte-identical command lines (see the architecture lesson on a root module's C source).
- At the same time, a probe that wrote 4 KiB and fsynced it waited p50 1.0 s, p95 2.5 s and max 6.6 s. An uncached 4 KiB read took p50 0.22 ms. The device's ceiling under this mix is about 45 MB/s, at queue depth 100-400.
- The first analysis read iostat's column 11 (%wrqm) as w_await (it is column 12), and reported waits under 100 ms. A column read by position needs its header checked.

**Fix**:
1. Run each step under `/usr/bin/time -f "%O ..."` for the independent total. When the step fails, time's first line is "Command exited with non-zero status N", so read the figures from the last line.
2. Attribute writes per process as value minus children. Print the coverage against the rusage total, and read no row while it is off.
3. List the files left by path and kind (test executables, link checks, objects, caches), with apparent and allocated sizes. Then compare each compile's written bytes with its output's allocated size to get the write amplification.
4. For the disk's effect, run a probe that writes 4 KiB and fsyncs it, and reads 4 KiB uncached (posix_fadvise DONTNEED), every second. Run it beside `iostat -x 10`, and read w_await from the column the header names.

**Takeaway**: **Reconcile three counts of a step's writes before reading any table, and measure what a test feels on a loaded disk as a write plus fsync: the reads are fine, the syncs wait.**
