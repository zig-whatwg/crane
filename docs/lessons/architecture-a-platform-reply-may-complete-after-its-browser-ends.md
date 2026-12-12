# Architecture: A platform Reply may complete after its Browser ends - its context must not live in the Browser

**Date**: 2026-12-11
**Lesson**: The platform protocol lets a Reply complete at any time, from any thread, after the Browser's end included. A caller that does not wait for its answer must not put the Reply's context in the Browser's heap or point it at Browser-owned state.

**Why**: Shipped platforms answer inside the call (headless drops a dialog, memory_clipboard answers at once). That hid the contract for months. Every context worked because no answer ever came late. An embedder's native dialog, position source or clipboard does answer late. Two things then fail. The context itself was allocated from the Browser's heap, which is released at the Browser's end. And it pointed at a scope supplement (PendingPrompt, the geolocation Registry) that is freed with the scope. A late completion read, wrote and freed both.

**What Happened**: GH #396 started from an audit of a `defer` in simple_dialogs (lane crash330). A testing-platform hook that holds a dialog's Reply and hands it to the test showed the problem. The test answers the prompt as a host does, ends the Browser, then completes the Reply. That was a segfault in ReplyToken.deliver. Auditing every Reply-taking platform call found four callers that do not wait (dialogs, geolocation, the async clipboard's read, a copy's write), all with the same shape and all crashing under the same test. Callers that wait for the answer (execCommand's paste read, the file pickers, printing) were safe.

**Fix**: src/html/platform_reply_link.zig, which reproduces Chromium's CloseDialogCallbackWrapper and WebContents weak pointer:
1. The Reply's context is a `Link`, allocated from the Browser's HOST allocator. The protocol now requires that allocator to outlive every outstanding Reply.
2. The link holds its owner weakly. The owner keeps an `Outstanding` list and detaches every link at its end. A later completion only frees the link.
3. The link runs once and has two references, the Reply's and the owner's. Lock order is always the link's lock, then the list's. `findMap` reads the list without taking a link's lock.
4. When a host answers a dialog the platform still shows, Crane calls `cancelRequest` for it.
A test for each caller completes the Reply after the Browser's end, both delivered and dropped.

**Takeaway**: **A platform Reply is a promise the platform may keep after the Browser is gone. If the caller does not wait for it, give it a host-allocated, run-once link to the Browser that the Browser can cut. Test it by completing the Reply after the end, because platforms that answer inside the call hide it.**
