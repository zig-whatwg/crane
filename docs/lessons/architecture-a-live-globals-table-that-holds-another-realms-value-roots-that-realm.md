# Architecture: A live global's table that holds another realm's value roots that realm

**Date**: 2026-11-30
**Lesson**: A host table that a LIVE global owns and that holds a value made in another realm keeps that other realm alive after it is detached. Releasing the table at its own global's discard does not help, because its own global is not the one going away.

**Why**: A strong handle to an object reaches the object's map, its constructor, and the native context the object was made in. Lane hleakoac1 fixed one shape of this: a global's table released only when that global was freed was a root for the global's own detached realm, so the table now goes when its global is discarded ([lesson](architecture-a-table-a-global-s-end-releases-is-a-root-for-a-detached-realm.md)). The other shape is a value from a DIFFERENT realm. A top-level page's rejection whose reason is an Error made in a frame is kept in the TOP global's table. Removing the frame discards the frame's global, but nothing discards the top's, so the frame's realm stays until the page ends.

**What Happened**: html/rejected_promises.zig held the global's "outstanding rejected promises weak set" strongly, promise and reason, bounded at 1,024. Lane rejprom1's probe (tmp/rejprom1/probe/probe.html, 2026-11-30) made a frame and reported, at the top global, `Promise.reject(frame.contentWindow.eval('new Error()'))`, then removed the frame. Chrome 157, Firefox 161 and Safari 27.0.1 each collected the frame's global; Crane did not. The red test (tests/html/rejprom1_outstanding_set_test.zig) read native contexts 2 -> 5 after three such frames, against 2 -> 2 for frames with no rejection.

**Fix**: Do what HTML says, "must not create strong references to any of its members". Each member became an engine.WeakHold of its promise and of the promise's reason, and is strong again only for the rejectionhandled task that takes it out (Blink's MakePromiseWeak / MakePromiseStrong, rejected_promises.cc). The cross-realm case then reads 2 -> 2.

**Takeaway**: **Before holding a page's values strongly in a host table, ask whose realm each value comes from: a strong hold from a live global's table roots every realm its values were made in. When the spec says the table is weak, make it weak. Release-at-discard only covers the table's own realm.**
