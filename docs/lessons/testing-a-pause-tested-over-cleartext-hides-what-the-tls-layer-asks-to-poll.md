# Testing: A pause tested over cleartext hides what the TLS layer asks to poll

**Date**: 2026-12-19
**Lesson**: Backpressure that was tested only over plain HTTP said nothing about HTTPS. libcurl's TLS filter kept a paused transfer's socket in the poll set, so the network thread spun at a whole core. That was the case for every real page and for none of the tests.

**Why**: Whether a paused socket is polled is decided by the whole filter chain, not by the transfer alone. libcurl 8.18.0 asked the connection's filters for a paused transfer's sockets anyway (lib/cfilters.c `Curl_conn_adjust_pollset`). Its TLS filter adds POLLIN whenever its last read wanted more (lib/vtls/vtls.c `Curl_ssl_adjust_pollset`, `io_need`). A cleartext connection has no such filter, so the bound test in netthread1_thread_test.zig, which runs over plain HTTP, could not show the problem.

**What Happened**: GitHub #203 reported that reddit.com's network thread spun at 50-67% of a core about 50 s into a load. A scratch probe held one streamed body at the bound with its agent taking nothing:
- Over plain HTTP the thread turned 0 times a second.
- Over HTTPS it turned 770,000-994,000 times a second at 100 ticks/s.

To tell what woke it, the probe asked curl directly before each wait. `curl_multi_waitfds` returned the wait set: 0 fds for plain HTTP, 1 for HTTPS. `curl_multi_timeout` returned curl's own timeout, 237-240 s in both cases. A ready socket was therefore waking it, not a dirty transfer, a 0-ms timer or Crane's own wake-up. Upstream had already reported and fixed the bug (curl#21671, commit 5e4e62962c0f, curl 8.21.0).

Even over TLS, one of the four cases did not spin before the fix: HTTP/2 with the rest of the body already arriving. The loop needs the filter's last read to have wanted more, and a read that stops mid-stream need not leave it so. The test's server therefore holds the body at the bound until the thread has stopped.

**Fix**:
1. Crane's curl fork gained a backport of 5e4e62962c0f. Once a filter chain is connected, and before its shutdown starts, its filters may add sockets only when the transfer added some itself. curl master's shutdown clause is included: the shutdown list polls with an empty pollset.
2. tests/fetch/spin1_paused_tls_test.zig covers HTTPS over HTTP/1.1 and HTTP/2, each with a body held at the bound and with a reader that pauses. It counts the loop's own turns over a lower-bound sleep, and taking the body or unpausing must wake the thread.

**Takeaway**: **Test a pause, a stop or any idle state over the transport real pages use (TLS, HTTP/2), not only cleartext. When a poll loop spins, ask the library what it is waiting on (its wait set and its own timeout) before blaming a timer or a wake-up.**
