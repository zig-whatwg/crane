# Debugging: libcurl resends a reused connection's request itself - count its sends

**Date**: 2026-12-02
**Lesson**: A retry rule layered above libcurl must count libcurl's own resend. Otherwise the two layers together send a request one time more than the rule allows.

**Why**: libcurl resends a request when it reused a connection and received nothing on it. It does this inside one transfer, on a new connection (lib/transfer.c Curl_retry_request, up to CONN_MAX_RETRIES), and reports nothing about it. The transfer then ends with the resend's outcome. When the resend also fails, the caller sees a failure on a fresh connection and cannot tell it was already a retry.

**What Happened**: FetchJob resends a GET, HEAD or OPTIONS whose fresh connection closed with no response byte, once, as RFC 9110 9.2.2 allows. When a reused keep-alive connection closed empty, libcurl resent the request on a new connection. When that connection closed empty too, FetchJob resent it again: 3 attempts. Chromium makes 2, because its HandleIOError resends only on a proven (reused) connection.

**Fix**: libcurl calls CURLOPT_PREREQFUNCTION before each request it sends on a transfer. lib/multi.c state_do runs it again when a retry goes back through MSTATE_SETUP. curl_backend counts those calls (CallbackContext.requests_sent) on every transfer. The count travels with the transfer's end: StreamClient.ended for the event loop, LibcurlBackend.requests_sent for a blocking fetch. FetchJob.retryEmptyResponse resends nothing that was already sent twice. CURLINFO_NUM_CONNECTS cannot tell the cases apart: it reads 1 both for a fresh connection and for a reused connection that libcurl then resent. tests/fetch/net_nav1_empty_response_retry_test.zig pins the resend on both drivers.

**Takeaway**: **Before adding a retry above libcurl, list the retries libcurl already makes (Curl_retry_request, the HTTP/2 refused-stream and HTTP_1_1_REQUIRED restarts), and count its sends with the pre-request callback.**
