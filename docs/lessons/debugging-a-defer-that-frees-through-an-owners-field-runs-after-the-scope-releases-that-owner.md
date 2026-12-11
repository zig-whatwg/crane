# Debugging: A defer that frees through an owner's field runs after the scope releases that owner

**Date**: 2026-12-11
**Lesson**: `defer owner.allocator.free(x)` reads `owner` when the scope exits, not when the line is written. If any path in that scope releases or destroys `owner` first, the free reads a field of freed memory. Zig then calls a vtable from zeroed or poisoned bytes.

**Why**: `Upload.pump` (src/fetch/internal/service_worker_fetch.zig) took a request body's bytes with `defer self.pipe.allocator.free(bytes)`. If the relay refused the bytes, it called `self.finish()`, and `BodyPipe.release` destroys the pipe. The relay refuses when the service worker's thread cancels it between pump's `isCancelled()` and its `write()`, or when the append fails. The deferred free then read `allocator` out of the destroyed pipe. In production the freed block is zeroed, so the call faulted at 0x18 (the vtable's `free` slot). In the bug-finding run the block is poisoned, so it raised a general protection fault. Both traces stopped at `Allocator.rawFree` under `AgentFetches.pump`, with `Upload.pump` inlined away.

**What Happened**: GH #330 surfaced in lane leak325's FULL A/B. crane/blk6-sw-request-body-stream.https.html crashed once at the tip, and the base (main) crashed the same way in one of its three reruns, so this was main's crash and not the lane's. Under load, supervised runs reproduced it about 1 in 80 in production and 3 in 80 in bug-finding. A runner with Debug modules never hit it, because its timing hides the cross-thread race. The first red tried was "the last chunk and the end in one turn", and it passed: that defer is scoped to its `if` block, so only the refusal path frees after `finish()`. A deterministic red came from making the relay's allocator fail the append, which takes the refusal path every time.

**Fix**:
1. Give the bytes back right after `write()`, while the branch still stands (the relay keeps its own copy), and only then let a refusal call `finish()`.
2. Audit for the same shape: list every `defer`/`errdefer X.allocator.free/destroy`, and check whether the rest of its block releases, destroys or deinits X or X's root, including a later `defer X.release()`, since defers run last-in first-out. A heuristic scan (rest of the block, release/destroy/deinit/finish calls on the owner's prefixes) flagged 15 of 910 sites in src/. It also found the original site when run on the pre-fix file, which is the positive control. None of the other 14 was the same shape.
3. When the scan cannot see the release (a callback, another thread), capture the allocator in a local before the call that might end the owner.

**Takeaway**: **Free what you took before you release the thing that owns its allocator. A `defer` through an owner's field is only safe if nothing in its block, or in a later defer, can end that owner. And a cross-thread race that a Debug build hides can still be made deterministic by forcing the refusal path it takes.**
