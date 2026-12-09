# Architecture: An HTTP/2 fingerprint needs every layer that writes a frame, and nghttp2 no longer writes priority

**Date**: 2026-12-07
**Lesson**: To make Crane's HTTP/2 connection look like Chrome's, first list every layer that writes a frame - the HTTP/2 library, the HTTP client above it, and any session Crane runs itself - and check each one can write what Chrome sends. nghttp2 1.70 cannot: every `nghttp2_submit_*` call ignores its `pri_spec`, so libcurl's `CURLOPT_STREAM_WEIGHT` silently sends nothing.

**Why**: Queue 248-H2 ([ruling net2-13]), matching Chrome 157's HTTP/2 opening. Measured with a frame echo (wpt-results/lanes/net2/probes/fingerprint-248):
- Chrome sends `1:65536;2:0;4:6291456;6:262144|15663105|0|m,a,s,p`, and its HEADERS frames carry `PRIORITY` (flags 0x25).
- Crane sent `3:100;4:65536;2:0|1048510465|0|m,s,a,p`, with no priority.
- Each request's priority is Blink's model: a load priority by resource type, then fetchpriority and render-blocking, mapped to urgency 0-4. Then net/spdy/http2_priority_dependencies.cc makes it an exclusive chain, and `priority` (RFC 9218) is the last field. h2prio.py captured it per request kind.

**What Happened**: The plan's first draft put everything in the curl fork. Reading nghttp2 1.70 (`lib/nghttp2_submit.c`) showed `(void)pri_spec;` in `nghttp2_submit_request`, `nghttp2_submit_request2` and `nghttp2_submit_headers`, and a no-op `nghttp2_submit_priority`. The RFC 7540 tree was removed, and the sending of the fields went with it. The frame packer still writes the PRIORITY flag; nothing passed it a spec. Mutating the frame in `on_before_frame_send` does not work either, because nghttp2 packs HEADERS before that callback runs.

The user approved a fork, zig-whatwg/nghttp2 (`crane/1.70.0`). Its patch adds `nghttp2_option_set_send_rfc7540_priorities()`, which is send-only: no tree, weight clamped, a self-dependency rejected. It comes with an upstream-style munit test, and all 195 of nghttp2's tests pass.

The curl fork (`crane/8.18.0`, options 330-334) supplies the rest:
- the SETTINGS ids, values and order;
- the connection window;
- the pseudo-header order;
- the urgency chain and the `priority` field;
- HTTP/1.1's Connection in its list place.

Crane's own WebSocket session (src/platform/kit/curl/websocket_h2.zig) writes its own preface, so it got the same SETTINGS, the same window and Chrome's extended CONNECT order. Two curl traps came along:
- curl grows each stream's window to 10 MiB with a WINDOW_UPDATE on the response headers, so the advertised window has to stay the window.
- curl re-sends SETTINGS whenever its rate-limit window differs from the advertised one.

**Fix**: Patch each layer at its own seam. The library gets an option, the client gets options, and Crane's own session follows the same constants (kit/curl options.zig `chrome_http2_settings_list`, which is the one source for both). Then test on the wire: a test server that parses the client's raw frames before its own HTTP/2 session reads them (tests/fetch/net2_h2_server.zig).

**Then the full A/B found a second layer's assumption** (2026-12-08). Once Crane advertised Chrome's SETTINGS_HEADER_TABLE_SIZE of 65536, six cross-origin cases of `resource-timing/interim-response-times.h2.html` failed with COMPRESSION_ERROR:
- wptserve applies the client's size to its encoder and sends a fresh connection's interim HEADERS, which open with a table size update, ahead of its SETTINGS ACK.
- nghttp2 raised its decoder's limit only at that ACK.
- Chrome sets the decoder's limit to the advertised size when the session starts (SpdySession::InitializeInternal).

The fork's second commit raises the limit when the SETTINGS frame is sent. A new test server mode, `table_update_before_ack`, reproduces wptserve's order.

Copying a browser's advertised values is half the work: **each value also carries the browser's tolerance for how peers act on it**, and the library under you may not share that tolerance.

**Takeaway**: **A wire fingerprint is written by several layers. Read each layer's send path - not its API docs, which still list the deprecated parameter - before deciding where a fix goes, and prove it with a server that reads raw frames.**
