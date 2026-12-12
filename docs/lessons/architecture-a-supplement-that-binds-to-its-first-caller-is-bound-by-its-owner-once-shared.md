# Architecture: A supplement that binds to its first caller is bound by its owner once shared

**Date**: 2026-12-12
**Lesson**: When a per-Browser supplement that records "the scope of whoever reached me first" becomes a Profile's (`scope_owner = .profile`), that first-reach binding silently ties the shared object to one Browser. Have the owner bind it explicitly when it makes the object.

**Why**: `scope.of(T)` routes a profile-owned type to the Profile's scope, but nothing routes the fields that `T` fills in lazily. The service worker `Manager` set `self.scope` from the first realm that reached it (`Manager.of`), and it heard that same Browser's cookie listeners. Its job thread and every service worker thread then ran in that Browser's WorkerRegistry, heap and DevTools slot, and that Browser's end joined them, even with the Manager itself in the Profile.

**What Happened**: Lane conc1 B6a-2 (GH #208) moved the Manager to the Profile. A survey of the Manager's edges found the lazy binding (`if (manager.scope == null) manager.scope = scope`). It also found two allocations in the caller's memory:
- a registration job's FetchClient (`realm.browserScope().allocator`), which the job thread frees later;
- the Blob attachments of a page's message to a worker, carried by reference.
Making the type profile-owned alone would have kept all three.

The reds showed both use-after-frees. A test where A's Browser ends while A's registration job is installing segfaulted with the FetchClient reverted. A test where A sends the worker a Blob and ends before the worker reads it segfaulted with the attachment copy reverted (wpt-results/lanes/conc1/superseded/b6a2*/b6a2-bite-*.log).

**Fix** ([ruling conc1-51]):
1. `Manager.adoptScope(scope, listeners)`: Profile.create makes the jar, the Profile's own CookieChangeListeners on it, and the Manager, and binds the Manager's scope and cookie hook to the Profile before any Browser exists. A Browser with no Profile keeps the lazy first-reach binding, byte for byte.
2. Whatever the shared object frees, it allocates in its own memory: `FetchClient.create(manager.allocator, ...)`.
3. A message into the shared object is serialized in the object's memory, and its by-reference attachments are copied there (`worker_host.serializePortMessage`, as MessagePort does since B6a-1).

**Takeaway**: **Making a type profile-owned moves the object, not the fields it fills in from its first caller.** Grep the type for every field set on first use (`if (x == null) x = ...`) and every allocation made with a caller's allocator. Then bind the first kind explicitly where the owner makes the object, and move the second kind into the owner's memory.
