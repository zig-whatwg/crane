# Workflow: Replay a mechanical rule before you count on it to save time

**Date**: 2026-12-09
**Lesson**: Before you replace a judgment call with a mechanical rule in order to save time, replay the rule over the recent history of the calls it replaces: it may enforce what the judgment was quietly relaxing, and then it costs time instead.

**Why**: Lanes chose their WPT A/B list by hand, under a written rule (brief-template.md, "WHICH A/B"): a FULL worklist when the batch changes engine-wide behaviour (the engine adapter, the event loop, object lifetime, codegen output, the platform kit), a targeted list (directories plus the 1-in-4 sample) otherwise. The user's decision of 2026-12-09 ("go 1+2") made the choice mechanical: a committed path -> WPT-directory map, first match wins, enforced by merge_gate. Part of the hope was shorter A/Bs.

**What Happened**: Lane abfast1 replayed the 62 lane A/Bs since 2026-12-01 over the draft map: for each A/B, its base..tip paths through the map, and its list priced by summed wall time from one full production run.
- The brief's literal WIDE set (all of src/dom, src/webidl, src/browser, src/html, the build files) made 57 of 62 FULL. Only 26 had run FULL.
- The narrower set main ruled ([ruling abfast1-3]: a named DOM core, src/dom by file, impls and generated interfaces by name) still made 54 FULL.
- Most of the 28 lanes that had run targeted touched files the written rule already sent to FULL: src/runtime (heap1, exposure1/2), the event loop (alloc2, netthread1), codegen output (exposure1/2), the curl kit's build (sig1, dns1). The map does not over-reach: it enforces the rule the lanes had been bending.
- Taken alone it adds A/B time: about 58 full-side equivalents across the 62 A/Bs, against about 39 run. The time came back from sharing main's side between lanes (part 1), not from the map.
- A side's time is throughput-bound, not straggler-bound: snap1's full base summed 8,333 s of wall time over 16 runners, 8.7 min, against 9 min seen. So a list costs its summed wall time. The 1-in-4 sample alone is 21% of a full side; css plus the sample is 25%.

**Fix**:
1. Write the rule as data, and replay it over the decisions it replaces before relying on it. Report the before and after counts with the cases that moved.
2. Classify what moved: an over-reaching rule (fix the rule), or a judgment that was too lax (keep the rule, and find the time elsewhere).
3. Measure what a unit of work costs before choosing a lever. Here a list's cost is its summed wall time; a file count says little.

**Takeaway**: **A mechanical rule saves time only where the judgment it replaces was strict: replay it over the recent decisions first, and if it mostly enforces what was being bent, take the time from somewhere else.**
