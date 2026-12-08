# Testing: Give each owner its own leak-checking allocator to expose wrong-allocator frees

**Date**: 2026-12-08
**Lesson**: When two owners share memory across an API (a connection and its server, a caller and a store), a test that gives both the same allocator cannot see a block made by one and freed by the other; give each its own leak-checking allocator (the test runner's `@import("root").poisoning.DebugAllocator`, which the test-allocator lint requires over a bare `std.heap.DebugAllocator`), end the shorter-lived one, and read the survivor.

**Why**: A free with the wrong allocator is harmless while both allocators are one heap - which is every Crane Browser today: a realm's allocator and its Browser's supplements' are the same general allocator. The bug waits for the day the owners' lifetimes or heaps diverge (several Browsers sharing a Profile, GH #208) and then appears as a use-after-free far from its cause.

**What Happened**: Lane conc1 B1a (2026-12-08). The allocator survey for moving the shared web state into a Profile (tmp/plans/conc1-design.md, appendix B1) named two such frees. An IndexedDB connection (its realm's allocator) wrote its database's durable schema (the server's): definitions, RecordData, IndexData, renamed names, the rollback snapshot an abort swaps in - and deleteObjectStore freed a durable entry with the connection's allocator. URL.createObjectURL's binding freed the store-made URL with its realm's allocator. Every existing test passed one allocator to both sides. Four IndexedDB tests and one blob URL test, each giving the connection or caller a `DebugAllocator` of its own, failed at once: three "Invalid free" panics and a leak of the connection's allocator for IndexedDB, one "Invalid free" for the blob URL.

**Fix**: What enters shared state is made with the state's own allocator (`IDBDatabase.schemaAllocator()`: the durable database's for a connection), handle-side copies stay the caller's; an API that returns memory the caller frees takes the caller's allocator (`BlobURLStore.createObjectURLIn`). The red: end the short-lived owner's allocator (`expectEqual(.ok, renderer.deinit())`), then read the shared state from another owner.

**Takeaway**: **One heap on both sides of an ownership boundary hides every wrong free across it - a test needs two allocators, and the shorter-lived one ended first.**
