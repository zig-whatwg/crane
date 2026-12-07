# Architecture: A capped wait costs every idle thread, and hides the wake-ups the loop would lose without it

**Date**: 2026-12-07
**Lesson**: An event loop whose every wait is capped at a millisecond never sleeps: each idle instance pays for its turns forever, and the cap silently covers for wake-ups the loop would otherwise lose. Remove such a cap only together with a wait that cannot miss a wake: read the sink's wake word before the turn looks at anything, and wait on that value.

**Why**: The window loop's step-4 wait was bounded by `native_timer.max_block_ms` (1 ms), first because the fetches in flight signalled nothing. Once fetches woke the sink (queue 86) the cap stayed, and every turn of an idle loop also ran the heap's decommit pass. Nothing measured idle cost, because every test and benchmark measures a Browser that works.
`TaskSink.waitForWork` reads the wake word itself, at the call. A bare `notify()` - the fetch scheduler's network news, V8's foreground runner - carries no inbox item for the turn's look to find, so one landing after the look and before the call bumps the word before `seen` is read, and the wait sleeps through it. Under a 1 ms cap that costs a millisecond; without the cap it costs everything up to the next deadline.

**What Happened**: GH #138. An MCP session opened seven sites in isolated contexts and closed them. The process kept eight `crane-browser` threads (one Browser per context: chrome-devtools-mcp never disposes its contexts) and used 9.6% CPU doing nothing. Lane tabclose1 measured the release console with `sample`: a tab-less Browser's thread was awake in 51 of 647 samples, 35 of them in `decommitAged`/`drainMagazines`, about 2.5% of a core per Browser and growing by one Browser per new context name. Chrome idles at 0.3%: its renderer pump sleeps until its next delayed task (MessagePumpDefault::Run), and a context with no tab has no renderer at all. The worker loop already waited that way (html/worker_event_loop.zig `waitBound`). Removing the cap made the lost-wake race real; the integrator required a red for it first ([ruling tabclose1-3]): an `EventLoop.before_wait` seam calls `notify()` between the look and the wait, on the loop's own thread, so the order is deterministic.

**Fix**:
1. Step 3's wait counts every wake-up the loop has: timers and frames, idle periods, `engine.nextEngineTaskDelay`, and step 6's own due times (the idle stretch 200 ms old, the release gate's hold-off, the heap's next aging span: `idleStepsWaitMs`).
2. The millisecond cap applies only while something the turn moves can be ready without a word to the sink: fetches in flight, the engine's background work (`waitCapMs`, the worker loop's busy slice).
3. The decommit pass runs when it is due, not on every idle turn; a pass that leaves nothing aging ends the stretch's passes until the loop works again.
4. `TaskSink.wakeWord()` at the start of the turn, `waitForWorkSince(seen, ...)` at step 4: a notify anywhere in the turn ends the wait (Chromium's WaitableEvent stays signalled until consumed).

**Takeaway**: **Measure what an idle instance costs, with a thread sampler, not only what a busy one does: a "just in case" poll is paid by every idle thread for its whole life. Before you remove one, find what it was covering for: a bare notify is only safe against a wait on the word read before the look.**
