# Architecture: Report a callback's exception after its invocation is over, or its error listeners run as nested script

**Date**: 2026-12-06
**Lesson**: WebIDL reports a callback's exception (invoke step 14.6.2, call a user object's operation 15.4.2) after the invocation's clean up (14.1-14.2). A host that decides "is the JavaScript execution context stack empty?" from a depth counter it raises around the invocation must report outside that counter's scope. Otherwise the "error" event's listeners count as nested script, perform no microtask checkpoint, and everything that ends at a checkpoint is left open.

**Why**: HTML "clean up after running script" step 3 performs a microtask checkpoint only when the stack is empty. In the spec, the "error" listeners run after the throwing callback's realm execution context is popped, so each listener's own clean up performs the checkpoint. Crane's V8 adapter reads emptiness from the agent's DOM-algorithm depth (protocol_callbacks.outermostCallbackCall: depth <= 1). protocol.zig raises that depth around the whole invocation (dom_algorithm.enterCallback). The report ran inside it, so every error listener saw depth 2. Long Animation Frames ends a script entry point only at a checkpoint ("record timing info for microtask checkpoint"), so the listener's entry kept "script" on its frame's style and layout stack.

**What Happened**: Queue 269. https://vercel.com/ throws from a callback in the rendering update (a canvas call Crane does not implement) and listens for "error". A ResizeObserver callback that throws (update the rendering step 16) left the error listener's "script" on the stack, and nothing checkpoints between step 16 and steps 20-21. A frame of 50 ms then panicked in "queue a long animation frame entry" step 1, on the 2026-12-06 nightly 4 runs of 4. Step 11's checkpoint hid the same leak from steps 6-10, and the post-rAF checkpoint hid it from step 14. The web-visible symptom was there on every path too: the error listener's microtask ran after the NEXT callback (first,error,second,microtask), where WebIDL and Chrome 157 give first,error,microtask,second.

**Fix**:
1. The invocation keeps what it threw, with its error information taken while its context is entered (protocol_callbacks.DeferredReport).
2. protocol.zig's four reporting wrappers run the report in a `defer` declared before `enterCallback`. Defers run last first, so it runs after `leaveCallback`, once the invocation and its depth are over.
3. Red tests pin the order on each path (invoke a callback function, call a user object's operation, an event handler), plus one that crashes at main with the nightly's stack.

**Takeaway**: **Where a host stands in for "the stack is empty" with a counter, every step the spec places after clean up - the report of an exception included - must run after the counter comes back down; test it by the microtask order around a reported exception, which every path shows.**
