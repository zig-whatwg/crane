# Testing: A client's wait for a server it drives is a give-up limit, not a bet on the host's memory

**Date**: 2026-12-13
**Lesson**: When a test's client waits for an in-process server's answer, its bound is the time it gives up on a hung server, sized far past any stall the host can impose, never "how long an answer takes here". On a host short of memory the kernel stalls every thread that allocates, and a server whose path to an answer allocates on several threads stalls once per step.

**Why**: Crane's MCP HTTP server reaches a new connection's request through three steps that allocate: the acceptor's accept, the worker thread's spawn and that thread's first run. CPU starvation barely moves them. Memory pressure stalls each one: direct reclaim and swap-in under global pressure, or a memory cgroup's over-high penalty (up to 2 s per return to user space for a task that charged memory). The test's client bounded each read at 5 s (3 s for a stream's events). That was a bet that no such stall would ever add up to 5 s. The handling itself takes under a millisecond.

**What Happened**: GitHub #437. mcp_http_test's 300-cycle sessions test failed once with `error.ReadTimeout` in `sessionDelete`, in a Linux gate on server2. sar for that window: dm-0 100% busy at an 819 ms await (queue 802), 83 pages/s swapped in and 636 out, 85 major faults/s, direct reclaim 1,424 pages/s. Lane mcp437 built a scratch census: a ring of `{ns, tid, event}` on the client, acceptor and worker threads, dumped at the failing read together with each thread's `/proc/self/task/<tid>/{stat,wchan,schedstat}`, plus a slice for any request over 300 ms.
- CPU first. On 2 CPUs beside 6 busy loops, 1,664 DELETEs took 9.9 ms at most. With 12 copies at once over 32 CPUs, 14,976 took 1.9 ms at most. 0 failures in 83 runs.
- Memory next, in a cgroup of the lane's own (`systemd-run --user --scope -p MemoryHigh=20M -p MemorySwapMax=0`). The read failed in both runs. The DELETE's dump:

```
+4096338us  client   c_sent fd 10
+6144223us  acceptor a_accepted fd 11            (2.0 s)
+8192195us  acceptor a_spawned  b=2047926 us     (the spawn alone)
+9101548us  client   c_timeout                    (5 s after the send)
+10240358us worker   w_start                      (2.0 s; run-queue wait 0)
+10240594us worker   w_delete_locked b=0          (no lock wait)
+10240723us worker   w_write_done                 (0.37 ms after it started)
thread 900605 (the GET stream's worker): D, wchan=__mem_cgroup_handle_over_high
```

MemoryHigh at 30 MB showed no read over 5 s, but the test crawled: requests took 0.4-4.1 s, and it hit the launcher's 150 s limit. At 15 MB and 10 MB with no swap, it never got through its start in 150 s. With 100 MB of swap allowed at 15 MB and 10 MB, the throttle stopped biting and the process swapped instead: 479-3,130 major faults per run. On the idle NVMe the slowest request then took 71 ms and the test passed in 1-7 s. So a fault costs milliseconds on a quiet disk and seconds at the failing host's 819 ms await. Two traps on the way. The first rungs (100M down to 45M) changed nothing, because the test binary's page cache was charged to the build's cgroup, not the scope's: read `memory.peak` and `memory.events` (`high N`) to see that a limit bites. And a census run's own build fails the lints (direct allocator, platform calls in src/) while still building the test executable. Run that executable through the launcher by path.

A third trap hurt other lanes too. The base-against-tip load census ran 16 loops of this test at once on server2. Each run opens about 1,250 loopback connections in under a second, and each closed connection keeps its conntrack entry for 120 s. The loops filled the host's 262,144-entry conntrack table. From 11:03 to 11:15 PM ET on 12-13 the kernel logged "nf_conntrack: table full, dropping packet" (759 lines, rate-limited) and dropped every new connection on the host, every lane's included. In the census, base and tip failed alike with ConnectFailed after the 127 s SYN-retry limit, in clusters. Those results were discarded. The rerun used one loop, checked `/proc/sys/net/netfilter/nf_conntrack_count` before every run, and stopped above 60,000 ([ruling mcp437-2]).

**Fix**: A named limit, `server_give_up_ms` (60 s), with the trace and the host's numbers in its comment. It bounds every wait on the server's answer: readHttpResponse, openStream, waitForNoConnections, and the stream's end after DELETE. A hung server still fails by name, long before the launcher's 300 s per-test timeout. The deadlines a test asserts keep their own bounds: idle, keep-alive, request and auth timeouts, the roots wait. The red test holds the server's state lock (the acceptor admits under it) until 6 s after the DELETE was sent. At the old bound it fails every run, and the 200 must still be read. [ruling mcp437-1]. The systemic cause, gate hosts swapping, is GitHub #440: cap a pool host's concurrent jobs by memory, not only CPU. GH #433 (lane flk433) failed on server2 under the same condition, swap and a saturated disk, earlier that day.

**Takeaway**: **Size a test's wait on a server it drives as a give-up limit, far past any stall the host can impose, never as how long an answer usually takes. Before blaming a timeout on load, measure CPU and memory pressure apart: CPU starvation moved this server by milliseconds, while memory pressure stalled each allocating step for seconds. And a census of a connection-heavy test on a shared host runs one loop and watches nf_conntrack_count.**
