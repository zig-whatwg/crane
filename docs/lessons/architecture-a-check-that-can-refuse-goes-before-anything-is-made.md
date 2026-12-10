# Architecture: A check that can refuse goes before anything is made

**Date**: 2026-12-10
**Lesson**: When a new condition can make Browser.init (or any long init) fail, check it before the first resource is made, not at the place where the old code happened to set the value up.

**Why**: Browser.init's happy path gives what it makes to `deinit`, which takes it apart in a careful order. Its error paths are a separate, thinner chain of `errdefer`s, and most of them have only ever run on out-of-memory. One example: `initBrowserWithAgent` destroys the EventLoop's memory on error but never calls `deinit` on it. A refusal placed late in init runs that thin chain for real, and whatever the chain misses leaks.

**What Happened**: In lane conc1 B5b, a Browser whose network options differ from its Profile's must be refused (error.ProfileNetworkDiffers). The first version refused it inside `configureShared`, at the spot where `configure` used to run. By then the Browser's agent and event loop already existed. The test gave the refused Browser its own leak-checking allocator, and that allocator reported a 192 B block still alive in the heap ("1 State block(s) ... alive at the Browser's end").

**Fix**: `configureShared` runs at the very start of Browser.init, on the Profile's own network context, before the Browser's scope, agent or loop exists. Nothing of the refused Browser is made, so nothing can leak. The later step skips configuration for a Profile.

**Takeaway**: **Put every check that can refuse at the top of an init, and test a refusal with its own leak-checking allocator.** A late `try` runs error paths that have only ever met out-of-memory. Those paths are a finding of their own and deserve their own issue, not a place to hide a refusal.
