# Architecture: A curl handle ended during its name lookup waits for the resolver thread

**Date**: 2026-12-09
**Lesson**: Moving curl's name lookups to its threaded resolver takes them off the thread that drives the transfers, but not off the thread that ENDS a transfer: curl_easy_cleanup of a handle whose lookup still runs joins the resolver thread, unless the handle sets CURLOPT_QUICK_EXIT, which detaches it instead.

**Why**:
- curl's threaded resolver (lib/asyn-thrdd.c) runs getaddrinfo on a thread per lookup and wakes the multi handle through a pipe, so curl_multi_perform never waits for a lookup.
- A transfer that ends before its lookup does - a cancel, a connect timeout that fires during the lookup, the Browser's end - leaves the thread running. multi_done only marks it aborted (Curl_async_shutdown). The handle's cleanup then calls Curl_async_thrdd_destroy, which waits for the thread (asyn_thrdd_await, Curl_thread_join) unless `data->set.quick_exit`.
- getaddrinfo cannot be interrupted, so that wait lasts as long as the lookup: the system's DNS timeout, tens of seconds.
- With CURLOPT_QUICK_EXIT the cleanup detaches the thread and drops its reference; the thread frees its answer, its wakeup pipe and its context when getaddrinfo returns (addr_ctx_unlink, the last reference). curl reads the option nowhere else (8.18.0). Its docs speak of a program about to exit; for a long-running one the cost is a thread that outlives its handle by the lookup's remaining time, which is what Chrome does too (~HostResolverSystemTask: "Any outstanding resolve attempts cannot be cancelled").
- A second trap sat in front of this one: Zig's `Target.Os.Tag.isBSD()` counts every Darwin target, and the curl package built its threaded resolver only where `!isBSD()`, so macOS had no resolver thread at all.

**What Happened**: GH #231 (lane dns1, queue 347). On macOS curl resolved synchronously inside curl_multi_perform on the Browser's network thread: one slow lookup stalled every fetch, navigation and WebSocket, and with CURLOPT_NOSIGNAL on every handle (GH #228) the lookup had no timeout either. Turning the threaded resolver on was the expected fix. A source reading of asyn-thrdd.c before any code found the join in the cleanup path, and the red test showed it already live on Linux, which had the threaded resolver all along: a held lookup's transfer timed out at its 300 ms connect timeout ("Resolving timed out after 303 milliseconds"), and the network thread then waited for the lookup while ending the handle, so a transfer to another host did not move. A cancel during the lookup and the network context's end did the same. With the threaded resolver alone macOS would have joined Linux in that failure; with CURLOPT_QUICK_EXIT too, every case passed on both OSes (green at b9f161db3), the macOS lookup timed out at 302 ms instead of never, and `leaks --atExit` (macOS) and LeakSanitizer (Linux) found nothing after the abandoned lookups had answered.

**Fix**:
1. kit/curl curl_build.zig sets curl_config.h's USE_THREADS_POSIX for Darwin targets on libcurl's own copy of the header.
2. kit/curl options.zig `apply` sets CURLOPT_QUICK_EXIT on every handle, beside CURLOPT_NOSIGNAL.
3. tests/fetch/dns1_resolver_test.zig holds one host's lookup in a resolver stub and asserts, from what the stub recorded, that another transfer completes, that the held transfer times out, and that a cancel and the network's end do not wait - and that the abandoned lookup closes its descriptors once it answers.

**Takeaway**: **When work moves to a helper thread, find every path that ENDS it early - cancel, timeout, teardown - and check whether that path joins the helper: in curl a handle's cleanup joins its resolver thread unless CURLOPT_QUICK_EXIT lets it go.**
