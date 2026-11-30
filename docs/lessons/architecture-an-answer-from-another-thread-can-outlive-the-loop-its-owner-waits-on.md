# Architecture: An answer from another thread can outlive the loop its owner waits on

**Date**: 2026-11-29
**Lesson**: Moving a read onto a platform thread is a teardown change, not only a threading change. The answer comes back as a TaskSink post, and once the realm's loop has closed, the post's `drop` runs on the posting thread. The owner waiting on that answer may hold engine resources (a PromiseCapability, a wrapper Pin, a stream's Deferred) that only the loop's thread can release.

**Why**: Crane's asynchronous owners end through loop tasks. loaf1's Blob ReadTask, FileReader's read operation and a stream's pull end either when their task runs or when the loop drops it, and both happen on the loop's thread, before the agent ends. A cross-thread answer has no such path: `TaskSink.post` on a closed sink drops the task on the poster's thread. There, the only safe actions are freeing bytes and releasing atomic references.

**What Happened**: Lane blobsrc2 gave kit/posix/user_files a reader thread, so that FileAPI reads ran "in parallel" with the event loop. While wiring the consumers, it found that a page or worker that ends mid-read gets its answer after the loop has closed. That answer reached owners holding engine handles on the reader thread. No sweep or registry tears such reads down at a realm's end (geolocation's requests sit in a BrowserScope registry, looked up by id; nothing of the kind existed for blob reads). The lane backed the thread out and read a chunk per task on the loop. That uses the same lifetime as loaf1's ReadTask: the owner's reference, the queued task's reference, and a drop on the loop's thread. Main queued the off-thread design as row 72 (ruling blobsrc2-8).

**Fix**: Before an operation's answer moves off the loop's thread, decide who releases the waiting owner's engine resources when the loop ends first. Two patterns work. (a) A per-scope registry of in-flight requests, which the scope's teardown sweeps cancel on the loop's thread, with the answer carrying only an id (geolocation's shape). (b) Keep the I/O on the loop's thread in bounded pieces, one per task (dom.blob_bytes.ChunkedRead).

**Takeaway**: **A reply from another thread needs a teardown path that runs on the loop's thread: design where in-flight requests are cancelled at a realm's end before you move the work off the loop.**
