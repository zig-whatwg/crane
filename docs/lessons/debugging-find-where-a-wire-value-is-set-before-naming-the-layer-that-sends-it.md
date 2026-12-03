# Debugging: Find where a wire value is set before naming the layer that sends it

**Date**: 2026-12-02
**Lesson**: Before fixing a wrong header on the wire, find every place its value is set: the layer an issue blames may not be the one that sends it. Then run the red test green on a rebuilt runner before the gates.

**Why**: A request header can come from several layers: the page-facing impl that builds the body, Fetch's header steps, and the HTTP client. A layer's own option can look like the cause when an earlier layer already set the value. Only the wire test, run after the fix, tells them apart.

**What Happened**: GH #23 (c) said "a stream upload still carries curl's own Content-Length". Lane smalls5 had curl suppress its own Content-Length for a stream body ("Content-Length:" in the request's header list). It then fixed a second suspect: Body.settlePipe gave a piped stream body a length. Neither moved the wire test. The Crane test crane/smalls5-stream-upload-length.h2.any.js still read "7" in two targeted A/Bs, about 4 hours of gates.

The value came from fetch() itself. For a request sent straight to the network, fetch() reads a ReadableStream body whole (fetch_body.ReadAll). WindowOrWorkerGlobalScope's uploadRead then built the body with `Body.fromSource(source, bytes.len)`, a length where "extract a body" gives a ReadableStream's body null. HTTP-network-or-cache fetch step 8.5 read it and appended Content-Length. The pipe path, the one the first fix covered, is taken only for a request a service worker handles.

The lane had run the wire test red before the fixes, but never green after them. The A/B was the first green run.

**Fix**:
1. grep for every assignment of the value: `.length = `, `fromSource(`, `Content-Length`, the client's own option.
2. Fix each place the spec says gives no value: fetch()'s uploadRead and FetchJob.resumeRequestBody both keep a stream body's length null, and curl is told to add none.
3. Run the wire red green on a runner built at the fix (one `crane-pool.sh wpt` of the one file) before queuing gates.

**Takeaway**: **Trace a wrong wire value to every place it is set, not to the layer the issue names. A red WPT test is not fixed until it has run green on the rebuilt runner, and that run comes before the A/B.**
