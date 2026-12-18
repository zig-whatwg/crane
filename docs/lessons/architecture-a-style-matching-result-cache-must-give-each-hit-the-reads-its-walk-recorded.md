# Architecture: A style-matching result cache must give each hit the reads its walk recorded

**Date**: 2026-12-18
**Lesson**: A cached matching result stands in for a walk, and the walk also recorded what the resolved style depends on. Store those reads with the result and give them to every match that takes it, or each hit leaves out a dependency.

**Why**: Crane records part of a style's validity per resolution. The StateReads of one resolution say which document singletons its matching read: focus, hover, active and target. Element_style.Cached.deps keeps them, and validFor re-resolves a style only when a singleton it read has moved. The browsers keep the same knowledge as flags on the elements their walk visits. Crane keeps it on the resolved style. A cache that shares one walk among many resolutions therefore has to carry those reads along with the result.

**What Happened**: Lane has1 (GitHub #622) kept `.section:has(.flag)`'s result for one style update, so the section's 250 titles share one walk of its subtree. The first title's walk recorded any_hover for `.section:has(.btn:hover) .title`; the other 249 took the cached result and recorded nothing.
- A drop-one probe removed the replay (`Value.giveTo`) on a hit. Two tests then failed: every title under `.section:has(input:focus)` must follow focus, and every title under `.section:has(.btn:hover)` must follow hover (tests/html/has1_cache_test.zig; wpt-results/lanes/has1/runs/probe-noreplay.log). Only the first title changed color when focus or hover moved.
- With the replay in place, both tests pass. The structure flags a walk sets on the elements it visits (element_style.ElementStyle.Structure) are never cleared, so a hit needs none of them again. The anchor's own flags are recorded before the lookup, as Blink, WebKit and Stylo set theirs.

**Fix**:
1. The cache's value is the result plus the walk's reads (HasCache.Value). A miss walks with a fresh StateReads, keeps it with the result, and ORs it into the resolution's reads.
2. A hit ORs the stored reads into the resolution's reads.
3. Debug builds walk again at every hit and fail if the result OR the reads differ (checkCachedHas).
4. Pin it with a test whose state can only reach the later elements through the cached result (focus, hover), and run the drop-one probe once.

**Takeaway**: **A result cache in style matching replaces a walk AND the dependencies that walk recorded: store the reads with the result, give them to every hit, and prove it with a drop-one probe on a state only the cache carries.**
