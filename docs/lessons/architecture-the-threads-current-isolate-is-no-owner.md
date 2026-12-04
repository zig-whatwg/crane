# Architecture: The thread's current isolate is no owner - take a callback's memory from the object it runs for

**Date**: 2026-12-03
**Lesson**: An allocator chosen by asking "which isolate is current on this thread" is not an owner's allocator, even when it happens to give the right answer everywhere. Take the memory from the object the callback runs for: in the V8 adapter, `runtime.allocatorOf(O)`, the object's Browser, found from its address.

**Why**: `protocol_agents.currentAllocator()` returned `allocatorOf(v8_Isolate_GetCurrent())`, or libc's allocator when no isolate was entered. In a real process its three callers, the named-property interceptors' scratch for a long key (interface.zig: PropertyName.read and NameState), always got O's agent. An interceptor runs only while its own isolate is executing: createAgent enters the isolate for the agent's life, and realm_entry.enter nests a realm's. So nothing was ever observed to go wrong. But nothing tied the answer to O either. An agent made with no allocator of its own (AgentOptions.allocator defaults to c_allocator) sent the blocks to libc, and the free asked the thread again rather than reusing the allocator it had allocated with.

**What Happened**: GH #29 (lane heap1) asked for "a test with no isolate entered". No such test can drive an interceptor, because V8 runs one only inside its isolate. The other owner on hand, the callback's agent (`allocatorOf(info.getIsolate())`), answers exactly what the current isolate answers, so a red test cannot tell it apart from the defect. The owner a test CAN separate from the thread is the object's Browser. tests/v8/heap1_named_property_allocator_test.zig gives the test agent's allocator and its scope's allocator (the TestAgent's `.allocator` and `.realm_allocator`) two different counting allocators. A 777-byte `dataset` key's blocks (778 bytes at alignment 1 for PropertyName, 1554 bytes at alignment 2 for NameState) then landed in the agent's allocator at main, and in the scope's allocator after the fix.

**Fix**:
1. NameState.of takes O, which all four of its callers already hold. PropertyName.read takes `info` and resolves O only in its cold branch (receiverInstance), so the hot path is unchanged.
2. Both allocate from `runtime.allocatorOf(O)` and free through it, asking O again rather than the thread.
3. `currentAllocator()` had no caller left, so it was deleted (not turned into an assertion): the compiler now refuses a new caller, and a test pins `!@hasDecl(protocol_agents, "currentAllocator")`.

**Takeaway**: **"Whatever is current on this thread" is an answer about the thread, not about the memory's owner: take the allocator from the object the work is for. To red-test such a change, give the two candidate owners different counting allocators. A test that only removes the thread's isolate usually cannot reach the code at all.**
