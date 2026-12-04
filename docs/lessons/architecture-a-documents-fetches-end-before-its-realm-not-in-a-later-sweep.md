# Architecture: A document's fetches end before its realm does, not in a later sweep

**Date**: 2026-12-03
**Lesson**: Terminate a destroyed document's fetch group inside HTML's "abort a document" step, while the realm stands. A sweep that ends fetches only after the realm is gone hands every destroy-path callback a freed Window.

**Why**: Crane's per-owner cancelers (dom.document_fetches) end the fetches of the 16 owners that installed one. Other fetches stayed live in the agent's AgentFetches: a CSS background image (resource_loading, whose discard is a no-op) and an SVG `<use>` resource (svg_resources, which cancels only its clients). The agent's `sweep` ended a fetch only once `alive()` said its realm had ended. Browser.endHostPage ran `ctx.deinit()` first and swept second, so FetchJob.destroy told the network observer `loading_failed` after the Window was freed. The DevTools observer read `request.traversable_for_user_prompts.window` and faulted. HTML's order is the other way: "destroy a document" step 2 aborts it, and "abort a document" step 2 cancels every fetch in its context. Fetch §2.4 then terminates each record that is not done and not keepalive.

**What Happened**: A user's `crane --mcp` (nightly 2026-12-03, main 5441f7503) crashed with EXC_BAD_ACCESS at 0x118 on Target.closeTarget (GH #111). The red tests closed a tab with one kind of fetch in flight per test. The CSS background image and SVG `<use>` cases crashed at 0xdddd...def5 on the leak-checking poisoning allocator, with the user's stack. Every other kind passed, because an owner already ended it.

**Fix**:
1. `dom.document_fetches.abortAll`, after every owner's discard, calls `AgentFetches.terminateGroup(liveGlobalOf(realm))`. Each fetch whose request's client is that Window (`AsyncFetch.belongsTo`) ends now. A non-keepalive fetch is terminated with reporting off. A keepalive fetch whose response has not come is kept (`keep`). Either way its client hears `gone`. A race's network side is skipped: its raced fetch ends it.
2. abortAll is the one place every destroyed document passes through: tab close, iframe removal and navigation, 8 callers. One step covers all of them.
3. Defence: the DevTools observer keeps a request's tab, frame and loader at `will_send_request`, and every later hook reads them, never the Window. Blink's NetworkResourcesData keeps a request's loader the same way.
4. The tasks that ending a fetch can queue (a body's error, the parser's next read, undelayLoadEvent) belong to "destroy a document" step 5. Tests pin that none of them runs, after a tab closes and after an iframe is removed with its Window still referenced. Every `gone()` stays as it was (ruling cdpworker1-22).

**Takeaway**: **Finding "who ends what" by sweeping on `alive() == false` is wrong for a realm's end: by then the realm is freed. End a document's fetches in its abort step, before the realm goes, and let the sweep find nothing. Pin it with one test per fetch kind: per-owner cancelers leave holes that only a per-kind test shows.**
