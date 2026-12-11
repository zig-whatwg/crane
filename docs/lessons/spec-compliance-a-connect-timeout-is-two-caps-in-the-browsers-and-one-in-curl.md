# Spec Compliance: A connect timeout is two caps in the browsers and one in curl

**Date**: 2026-12-11
**Lesson**: Chrome and Firefox cap the TCP connect and the TLS handshake separately. The TCP connect is left to the operating system: Chrome stops it at 4 minutes and Firefox at 90 s, and macOS gives up at 75 s first. The handshake gets 30 s of its own. curl's CURLOPT_CONNECTTIMEOUT puts DNS, TCP and TLS under one number. curl also reports no phase until the whole connect is done, so a per-phase cap has to be timed from the TLS library's own per-connection callback.

**Why**: Chrome's TransportConnectJob::ConnectionTimeout is 4 minutes, because "the per-connect timeout threshold varies greatly between systems (anywhere from 20 seconds to 190 seconds)". SSLConnectJob::DoSSLConnect then resets its timer to kSSLHandshakeTimeout, 30 s. Firefox has network.http.connection-timeout 90 s ("if the OS does not give up first") and network.http.tls-handshake-timeout 30 s. Crane passed curl 30 s for the whole connect. curl has nothing to tell a caller while it connects:
- CURLINFO_CONNECT_TIME and CURLINFO_APPCONNECT_TIME are recorded only once the whole filter chain is connected (lib/cfilters.c conn_report_connect_stats).
- During an https connect the HTTPS-CONNECT filter has no next filter yet, so CURLINFO_TLS_SSL_PTR finds no SSL.

**What Happened**: GitHub #119's finish line asked that a tracking pixel to an unreachable host wait out the same timeout as Chrome. A two-origin reduction (a frame's pixel to 10.255.255.1, which drops SYNs) measured the parent's load event: Crane 30.3 s; Chrome 158, Firefox 161 and Safari 27 75.4-75.6 s, the macOS kernel's timeout (curl to the address: 75.0 s). A listener that completes TCP and never reads the ClientHello: Chrome and Firefox 30.6 s, Safari no end in 126 s, Crane 30.3 s, its one cap covering both phases. The first plan read the handshake's start from getinfo in the progress callback. Reading curl 8.18's filters showed that getinfo answers nothing until the connect ends. The working signal is Crane's curl fork's CURLOPT_SSL_FUNCTION, which runs after the TCP connect and before the ClientHello. It counts the handshake through CURLOPT_PRIVATE. The progress callback, which curl runs for every handle on each curl_multi_perform, connecting ones included, times it from the platform's monotonic clock. The network thread wakes at the exact deadline, because curl's own next timer is the 4-minute connect cap.

Two traps on the way:
- A loopback listener whose accept queue is full drops SYNs only on Linux. On macOS listen(0) set no limit (300 connects were accepted), and past listen(1) the next connect was reset at once. The SYN-drop fixture runs on Linux only.
- Following the browsers can make a page slower. techcrunch.com's load already waited for ad-sync frames that Crane starts before its load fires and Chrome starts after. Their pixels to an unreachable ad host now wait 75 s instead of 30 s. The cause to fix is why Crane's load window is still open at that point (a main-thread stall), not the cap.

**Fix**:
1. Measure the timeout per phase in all three browsers before choosing a value. An address that drops SYNs tests the TCP connect; a listener that never accepts tests the TLS handshake.
2. Give the connect Chrome's 4-minute cap and let the OS decide (`fetch.network.backend.connect_cap_ms`). Give the handshake its own 30 s (`tls_handshake_cap_ms`), timed from kit/curl's `Handshakes` count.
3. Pin a build without the curl fork, which has no SSL callback and therefore no TLS cap, in a test.

**Takeaway**: **"The connect timeout" is two caps in the browsers, the OS's TCP timeout and a 30 s TLS handshake, and one in curl. When an HTTP library hides a phase until it ends, time that phase from the TLS library's own callback, and wake the loop at that deadline yourself.**
