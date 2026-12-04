# Architecture: A hook only one thread may call is read only on that thread

**Date**: 2026-12-04
**Lesson**: When an observer is installed on one thread but the code that looks it up runs on every thread, other threads must not read it at all. Dropping their calls inside the hook is too late: by then the thread holds the observer's context and may outlive it.

**Why**: The Browser's fetch observer (NetworkContext.observer) was set and cleared by DevTools' BrowserSide on the Browser thread. `fetch.network.observer.of(request)` handed it to every fetch, including a worker's fetch on the worker's thread. Its hooks dropped any call off the Browser thread (fetch_observer.sideOf, decision D10). But to decide that, sideOf read `side.host` from the BrowserSide, which is the hook's context, and another thread creates and frees that object. So the guard itself was the unsafe read: the field read raced the write, and a worker holding the context across a server stop would read freed memory.

**What Happened**: GH #114. Linux test-verify -Dsanitize-thread failed once in 13 runs on #111's closetab test ("data race in network.observer.of"). A dedicated red then started and stopped DevTools servers 20 times while four workers fetched in a loop (tests/devtools/observer_publication_test.zig). It failed on its first run under TSan. The report: a read by the worker thread in fetch_observer.sideOf <- fetch_interception.interceptRequest <- AsyncFetch.holdRequest <- a worker's fetch(), against the main thread's write in BrowserSide.create.

**Fix**:
1. NetworkContext keeps `observer_thread`, an atomic id that is 0 when nothing is installed. `setObserver` writes the observer and then publishes the id (release). `clearObserver` withdraws the id first.
2. `observerHere` answers the observer only to the thread whose id is published. Every other thread reads the atomic and gets null, never touching the field or its context. With nothing installed it is one atomic load.
3. Audit every reader: each hook call asks again, and no caller keeps the observer across a turn. A same-thread fetch that outlives the uninstall then finds none. Chromium's rule is the same: DevTools network state is reached only on its own sequence, through a WeakPtr dereferenced only there.

**Takeaway**: **If a hook may only run on one thread, make the lookup answer null everywhere else, keyed on an atomically published owner id. Never hand out the hook and let it reject the thread itself: the rejection already reads the context. Red it with install/uninstall cycles under TSan while other threads hammer the lookup.**
