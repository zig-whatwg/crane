# Architecture: A predicate asked during a construction must hold from that construction's first moment

**Date**: 2026-11-30
**Lesson**: The wrapper cache decided "is this a realm's Window" by comparing the vtable's name with "Window". The obvious realm-side answer, the realm state's window, is recorded only after the realm binds its global, but the cache asks the question while that binding is still being made.

**Why**: A type name is not an identity. Any object whose interface reads "Window" passed the check: such an object was kept forever after its wrapper died, and its traced edges were dropped. The realm is the source of truth, but each realm-side record comes into existence at a different moment:
- WindowRealmState.window is set after `realms.put`.
- The realm record's global object was set after the global's wrapper-cache entry was made.
- The cache's `set()` asks the question for that very entry.

A predicate backed by a record created later answers "no" during the construction it is meant to protect.

**What Happened**: Lane smallrt1 (queue 36) replaced the name compare with `protocol_realms.isRealmWindow`: the instance is the realm record's global object in a Window realm, two loads and no lookup. To make that answer true inside `set()`, bindWindowToGlobal now creates the realm record before the global's cache entry. rc10's `isOwnWindow` read WindowRealmState and would have said "no" there.

The red test, tests/v8/smallrt1_window_by_realm_test.zig, used an Event renamed "Window": its destructor ran 0 times instead of 1, and its traced edge was dropped.

**Fix**: Use one realm-answered predicate everywhere it is asked: wrapper_cache, tracedEdgeHolderOfWindow and protocol_worlds. Order the construction so that the record it reads exists before the first caller can ask.

**Takeaway**: **Before you replace a type check with an ownership check, list every caller and the moment each one runs, and make sure the owner's record exists by the earliest of those moments. Reorder the construction rather than keep two answers.**
