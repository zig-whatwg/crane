# Architecture: A world realm wraps nothing for its world before it is registered

**Date**: 2026-12-18
**Lesson**: In a world realm's setup (protocol_worlds.makeWorldRealm and the bindWindowToGlobal it calls), nothing may convert a platform object for that world until the world realm is in its world's lists: the conversion asks wrapperRealm for the world's realm, finds none, and makes the realm again.

**Why**: `conversions.instanceToV8InWorld(isolate, instance, world)` reaches the world realm through `wrapperRealm`, which makes a world realm on first need (Blink's WindowProxy::InitializeIfNeeded). makeWorldRealm registers the new realm (`worlds.realms`, `by_main`) only after `bindWindowToGlobal` returns. So a wrap for the world inside the bind starts a second makeWorldRealm, whose bind wraps again, until the stack runs out.

**What Happened**: Lane docfast1's first run, testing a hypothesis about its out-of-memory failure, added a bind-time `refreshCachedDocument` to bindWindowToGlobal and committed it as wip without a full-suite run. That function wraps the Window's document in the realm's world. Every isolated world's first realm then crashed: the CDP, MCP, Playwright and Puppeteer replays' utility worlds, and the isolated_worlds, cb8, cdpw and stateser1 cases, 81 tests in all. The stack repeated makeWorldRealm -> bindWindowToGlobal -> refreshCachedDocument -> instanceToV8InWorld -> wrapperRealm -> makeWorldRealm. The second run found it in its first full `zig build test`.

**Fix**: the bind-time refresh runs for the main world only (`protocol_worlds.worldOfContext(context) == engine.main_world`; makeWorldRealm sets the context entry's world before it binds). A world realm's document is pointed by makeWorldRealm after it registers the realm, as before.

**Takeaway**: **Code in a realm's setup that wraps for the realm's world must run after the realm is registered. And a speculative fix to a shared path gets a full-suite run before it is committed, even as wip, because the next run inherits it.**
