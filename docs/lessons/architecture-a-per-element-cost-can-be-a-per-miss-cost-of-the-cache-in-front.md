# Architecture: A per-element cost can be a per-miss cost of the cache in front of it

**Date**: 2026-12-13
**Lesson**: Before sizing a cache for work "every element repeats", count how many elements actually reach that work: the cache already in front of it may answer most of them, and then the new cache's key space, hit rate and bound come from the misses alone.

**Why**: A profile shows where the time goes, not how many calls brought it there. The research for GitHub #426 read "resolveCustom is 62.6% of the walk" and "one rule gives each of 3,984 elements 180 custom properties" as 3,984 resolutions of 180 properties per walk. The matched-properties cache answered about 84% of those elements before the cascade ran.

**What Happened**: Lane cprop1's census console (env-gated, never timed) counted the saved nytimes.com walk: 644 resolutions per walk reached `cascade()`, each with 184 custom declarations (~200 us each). The store cache's keys were counted over those 644 only: 69 distinct (parent records, custom blocks) keys, 4 entries already answering 84% of the admissible lookups, 256 entries no better than 64. Style-attribute custom blocks keyed by content: 53 per walk, 46 distinct, 7 hits - so they stayed out of the cache. Two numbers from the census console were misleading on the way: a sheet-toggle walk read 310 -> 268 ms on a shared Linux build host with per-record census work in the path, where the clean macOS timing run (no census) read 153 -> 55 ms, the same gain as the root `--x` walk (lesson debugging-a-census-probe-in-the-measured-path-inflates-what-it-measures).

**Fix**:
1. Count the calls that reach the expensive step (here: cascades with custom candidates on the matched-properties miss path), per walk, before designing the key.
2. Simulate the candidate key as an LRU stack over those calls (stack distance gives hit rates at every size in one pass) and size the cache from it.
3. Count the kinds you might exclude (own blocks, typed registrations, non-var functions) with their own distinct-key and hit counts; exclude a kind whose entries would not serve.
4. Quote timings only from a run with the census off, on a quiet host.

**Takeaway**: **Measure how many calls reach the work before you size a cache for it: the cache in front decides the key space, and a hit rate counted per element instead of per miss is the wrong denominator.**
