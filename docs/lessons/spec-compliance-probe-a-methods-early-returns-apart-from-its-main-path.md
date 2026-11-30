# Spec Compliance: Probe a method's early returns apart from its main path

**Date**: 2026-11-30
**Lesson**: Chrome, Firefox and Safari agree that every Cache API call settles its promise in a later task, but they split on the calls that return early without touching a cache: a non-GET Request to matchAll/keys/delete, to match/caches.match, and addAll([]).

**Why**: The spec's main path runs in parallel and settles from a task, while its early returns say "return a promise resolved with". Browsers implement the early returns as fast paths in the renderer, and each engine draws the line in a different place:
- Blink's Cache::MatchImpl resolves a non-GET match() in the call. Its Cache::AddAllImpl returns `ToResolvedUndefinedPromise` for an empty list.
- WebKit's DOMCache::doMatch hands even a non-GET request to a callback that queues a DOMManipulation task.
- Gecko sends most of them over IPC, but resolves addAll([]) at once ("If there is no work to do, then resolve immediately").

So the browser majority depends on which early return you ask about, and a probe that covers only the main path reports a consensus that does not hold for these calls.

**What Happened**: Lane smallrt1 made Crane's in-memory Cache API settle from a task, as all three browsers do for the main path. The first probe page covered only the main members. A second pass added the early returns, and they split three ways:
- matchAll/keys/delete with a non-GET Request: Chrome and Safari settle in the call.
- match/caches.match with a non-GET Request: Firefox and Safari settle in a later task.
- addAll([]): Chrome and Firefox settle in the call.

Had the lane moved the whole method to a task, it would have silently decided three browser splits, which main sends to the user (ruling smallrt1-2).

**Fix**: Each early return got its own switch in src/service_worker/cache/api.zig (`early_answers`). Until the user ruled, the switches held Crane's old behaviour, and a work kind that reads no list (`.nothing`) kept either answer a one-line change. The user ruled for the browser majority on every split (smallrt1-2). A native test pins each row (tests/browser/smallrt1_cache_settle_test.zig).

**Takeaway**: **When you probe when a promise settles, list the method's early returns (wrong method, empty input, no such name) as cases of their own: browsers implement them as fast paths and split on them even when the main path is unanimous.**
