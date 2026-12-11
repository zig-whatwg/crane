# Testing: A stand-in realm is a real ContextData, never a cast

**Date**: 2026-12-10
**Lesson**: A unit test that hands an algorithm a "realm" made by casting its own small struct to `runtime.Context` passes only while nothing the algorithm reaches reads a ContextData field: the first read goes past the struct's end, and what it finds there changes with ContextData's layout.

**Why**: `runtime.Context` is `*ContextData`, a large struct whose field offsets move whenever a lane adds a field. A cast makes no copy and no check: a read of `realm.agent` or `realm.principal_realm` from a 40-byte test struct is undefined behaviour - it read null by luck in src/dom/document_fetches.zig's abort test until lane mtq1 added `agent_cluster` and `window_agent_state` to ContextData, and then it segfaulted in `dom.agent_hosts.of` on Linux only ("Segmentation fault at address 0x102c9").

**What Happened**: Lane mtq1 (GH #162). The Linux gate's src-dom suite crashed in "document abort prepares every owner before callbacks and destruction stays silent"; the macOS run of the same tree had not reached it. The test used its state struct as the realm so its owners' `discard(realm)` steps could cast it back; `abortAll(realm)` then asked the realm's agent for its fetches.

**Fix**: The test's state embeds a real `runtime.ContextData` (`ContextData.init(std.testing.allocator, .{})`, as src/dom/indexeddb.zig's tests make theirs), the realm is its address, and the steps reach the state with `@fieldParentPtr` ([ruling mtq1-4]). A grep for other test structs cast to `runtime.Context` found none; src/dom/script_timing.zig's stand-ins are ContextData-sized storage that nothing reads.

**Takeaway**: **Give an algorithm under test a real ContextData (or ContextData-sized storage it provably never reads); never cast a test's own struct to a realm.**
