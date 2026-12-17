# Testing: A test's allocator given to Browser.init is shared by the Browser's threads - fail or count on the agent's thread alone

**Date**: 2026-12-16
**Lesson**: Whatever allocator a test gives `Browser.init` becomes memory the Browser's other threads allocate from too: its network thread does, by contract, from the first settle on. A test allocator that keeps unlocked state - std.testing.FailingAllocator, a plain counter, a fail-once flag - must serve the agent's thread alone, or count with atomics.

**Why**: The Browser's general memory is the given allocator with `.general_memory = .host`. Without it, it still is wherever the platform or the heap's rung has no Crane pools, which includes a ThreadSanitizer build. The network thread allocates from it, for the default favicon fetch among others (icon_loading.DefaultFaviconTask -> AsyncFetch.start). FailingAllocator keeps its counts, its index and its failure flag with no lock. Its users (oom_round) arm, read and disarm those fields with no lock either. So the race is real. Beyond the race, a round's i-th allocation could be the network thread's, so which allocation a round failed depended on timing.

**What Happened**: GitHub #524, lane flk510, after lane idle2 fixed bindfix2 alone (4511c53bf). On main bf6451e25, under -Dsanitize-thread on Linux, three rounds of the 14 suspect tests made two crash with "data race" in FailingAllocator.alloc against thread 'crane-network': leaks6_mutation_observer_notify_oom (rounds 1 and 3) and v8up_abandoned_navigation (two tests). The other tests did not race in those rounds, because whether the network thread allocates while a round runs depends on the page. The fix routes by thread. tests/html/agent_thread_failures.zig has AgentThreadFailures, a FailingAllocator on the agent's thread with its thread-safe parent everywhere else, and AgentThreadOnly, for a test's own allocator. Eleven tests use it; a counting allocator became atomic. Two traps along the way:
- A converter that rewrote `(&failing,` missed `oom_round.run(browser, &failing)`: a compile error in a whole gate round.
- fm1's sweep made a FontFaceSet with `failing.allocator()`. An EventTarget must be made with its Browser's allocator (EventTarget.noteScope panics otherwise), and that is now the router. On the agent's thread the router is the FailingAllocator anyway, so making the object with the router keeps the failure injection.

**Fix**:
1. Give the Browser a router: `var memory: AgentThreadFailures = .init(parent, .{}); const failing = &memory.failing;` then `Browser.init(memory.allocator(), ...)`, and arm `failing` as before. The parent must be thread-safe (c_allocator, a DebugAllocator, testing.allocator).
2. For a test's own allocator with unlocked fields, wrap it in AgentThreadOnly; for a pure counter, use atomics, adding before subtracting on a resize.
3. Anything the test makes for the Browser takes `memory.allocator()`, never the inner allocator: platform objects check that they were made with their Browser's allocator.
4. Prove it with ThreadSanitizer over several rounds (`zig build test -Dsanitize-thread -Dtest-filter=...`, repeated). One round can miss a race that depends on the page.

**Takeaway**: **The allocator a test gives a Browser is shared by every thread the Browser starts: route a failing or recording allocator to the agent's thread, count atomically, and make the Browser's objects with the allocator the Browser was given.**
