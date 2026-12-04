# Architecture: An owner lookup's fallback is a path out of the heap - answer null and let the caller panic

**Date**: 2026-12-04
**Lesson**: A lookup that answers "the owner's allocator, or libc's when there is no owner" turns every caller into a silent path out of the hardened heap. Make the lookup answer null instead, have the one caller that must have an allocator panic and name the object, and then run everything that can reach it, build-time tools included.

**Why**: protocol_agents.allocatorOf(isolate) looked in the isolate's slot 0, then the agent's record, and then returned std.heap.c_allocator "for raw test isolates". AgentOptions.allocator also defaulted to c_allocator. Neither fallback was ever reached in a Browser, where every isolate is createAgent's and every caller passes its heap. So no test or WPT run showed a problem. But a fallback in an owner lookup decides nothing at the call site: whatever reaches it gets libc's malloc, with no zeroing, no quarantine and no per-Browser isolation, and nothing fails.

**What Happened**: Lane alloc2 (queue 169) listed 24 allocatorOf sites and 5 getOrInitAgentAllocator sites. Reading them statically found one real product reacher: the snapshot generator. Its SnapshotCreator isolate is not createAgent's, and it registers templates (template_registry.register -> isolate_templates.storageFor -> allocatorOf), so its template registry had been libc's all along. Four tests/v8 tests made bare isolates that reached the fallback the same way. A dead function (template_registry.clearForIsolate) looked up an allocator only to ignore it. worker_realm.createAgent() made bare isolates in src/. After the change, the whole tests/v8 suite (2,381 tests) ran with no panic, which confirmed that the static list was complete. The snapshot blob came out byte-identical, and a scratch test showed the panic naming the isolate.

**Fix**:
1. Split the lookup from the verdict. `agentAllocatorOf(isolate) ?Allocator` checks slot 0, then the record, and answers null otherwise. The slow path is `agentAllocatorOf(isolate) orelse noAgentAllocator(isolate)`, a noreturn panic naming the isolate in every build mode: there is no allocator to answer, and a release-only fallback would be the same libc path. The hot path (the slot-0 read) is unchanged.
2. Make the option required (`allocator: std.mem.Allocator`, no default), so a createAgent that names no allocator does not compile. A comptime test pins it: `@typeInfo(AgentOptions).@"struct".field_attrs[i].default_value_ptr == null`.
3. Give each isolate the adapter allocates for without an agent its allocator explicitly (isolate_allocator.initIsolateAllocator): the generator gets its process arena, and a test gets std.testing.allocator.
4. Since a panic ends the process and the test runner has no expected-panic support, pin the lookup's null in a test and show the panic once in a scratch run (the uaf1 precedent).

**Takeaway**: **"The owner's, else a default" is a decision made for every future caller. Answer null and let the caller that needs an owner fail loudly; then look for reachers outside the product's own tests - the build-time snapshot generator was the only real one.**
