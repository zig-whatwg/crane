# Spec Compliance: A CDP command's deprecated top-level flag is read by the handler, not the schema

**Date**: 2026-12-01
**Lesson**: When a CDP command keeps a deprecated parameter beside the parameters that replaced it, read the browser's handler to learn how the two combine. Do not infer it from the schema's description, and do not infer it from the older command the parameter came from.

**Why**: The protocol JSON describes each parameter alone. `Network.emulateNetworkConditionsByRule`'s `offline` reads "True to emulate internet disconnection. Deprecated, use the offline property in matchedNetworkConditions", the same words as the old `Network.emulateNetworkConditions`. Crane's handler took it as the old command's meaning: every request offline. Chrome 157's handler (content/browser/devtools/protocol/network_handler.cc `NetworkHandler::EmulateNetworkConditionsByRule`) uses the flag as the value of EVERY rule's own `offline` when it is given. Otherwise it reaches only the service-worker/background-sync state. It never takes an unmatched request offline. The same handler refuses a pattern that is not a URLPattern: "Pattern \"<p>\" failed to parse as a URLPattern.". Crane matched rule patterns with a `*` glob.

**What Happened**: Lane mcp4 traced chrome-devtools-mcp v1.13.0's `--blockedUrlPattern` to Puppeteer's TargetManager `#maybeSetupNetworkConditions`. With a blocklist, Puppeteer sends `{offline: true, matchedNetworkConditions: [{urlPattern: <p>, offline: true, ...}]}`. In Crane that would have taken every request offline, not just the blocked ones. Neither the schema nor Crane's own tests (which never sent a top-level flag with rules) showed this. The MCP flags were moved out of the lane until the CDP fixes land (queue 112, [ruling mcp4-2]).

**Fix**:
1. For each CDP command an MCP tool or a client depends on, open the browser's handler at the pinned revision and note how every parameter is used, deprecated ones first.
2. Write a test that sends what the real client sends: here, Puppeteer's exact params with a blocklist, then a request that matches no rule.
3. Record the handler's file and function at the code.

**Takeaway**: **A deprecated parameter's description is the old command's; what it does now is in the handler. Read the handler and test the real client's exact params before calling a CDP command implemented.**
