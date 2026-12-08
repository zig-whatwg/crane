# Spec Compliance: Chrome decides interception reach when a loader factory is made

**Date**: 2026-12-08
**Lesson**: Which DevTools Fetch session pauses a request in Chrome is fixed when that request's URLLoaderFactory is MADE, not when the request runs. So copy that clock, factory by factory: when a navigation starts, when a document commits, and when a session on the page enables or disables Fetch.

**Why**: devtools_instrumentation.cc WillCreateURLLoaderFactoryParams::Run asks the target's FetchHandlers and then every browser-level agent host's, and an interceptor proxies only the factories made while it is enabled. render_frame_devtools_agent_host.cc UpdateResourceLoaderFactories remakes a page's factories (every frame, and its dedicated workers) whenever a FetchHandler on that page enables or disables.

**What Happened**: GH #87 F3c2d (lane cdp3 3b). Probes on Chrome for Testing 157 (tmp/probes/cdp3/probe10.mjs, probe11.mjs) showed behaviour that no "is the session enabled" flag explains:
- a page loaded before the browser session's Fetch.enable is not held, even after a disable and a re-enable;
- an iframe that commits in that old page afterwards IS held;
- the old page becomes held once its own session runs Fetch.enable with patterns that match nothing, or Fetch.disable, or once a session that had Fetch enabled detaches;
- Network.enable, or an attach and detach without Fetch, changes nothing;
- the page's dedicated worker started before the enable becomes held at the same moment as the page.

**Fix**: A clock that the browser session's Fetch.enable advances. Each document notes it at commit, and each request notes it as it starts: a navigation reads it then, a subresource takes its document's. A page session's Fetch.enable or disable (or its end with Fetch enabled) notes it again for every frame of its tab and that tab's dedicated workers. A browser entry reaches a request when its serial is below the request's clock. Workers already followed this rule (F3c2c: relays note the clock at open).

**Takeaway**: **Before modelling a DevTools domain's reach as "enabled or not", probe the order of enable and factory creation (old page, new frame, re-enable, the page's own enable); Chrome's answers follow loader-factory lifetimes, which a per-document clock reproduces exactly.**
