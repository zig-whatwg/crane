# Spec Compliance: A workaround for an unmodelled step outlives the step

**Date**: 2026-11-30
**Lesson**: A helper that special-cases what another API "does not model" must be re-checked when that API starts modelling it. Otherwise the workaround keeps overriding the now-correct answer.

**Why**: The workaround and the feature that retires it land in different commits, often on the same day. The commit that teaches the API the missing step does not know that a caller elsewhere still routes around it. Nothing fails at first, because the workaround's answer matches the new one wherever the old one was right. The divergence shows only in the cases the workaround never handled.

**What Happened**: On 2026-09-26, 2bd44ab5b made `script_execution.documentBaseUrlAlloc` take an inline script's base URL from `Node.baseURI`. It excepted every `about:` base URL, falling back to the realm's recorded document URL, because "about:blank and about:srcdoc take their creator's base URL, which baseURI does not model". The same day, 8f9eb9371 taught `Node.baseURI` the about base URL (`document_lifecycle.aboutFallbackBaseUrl`). The exception stayed.
- With an http creator, `Node.baseURI` already answers the creator's URL before the exception is reached, so frames looked right.
- A frame whose creator's base URL is itself about:blank (rc10's test page) gave its inline module import.meta.url "" where the spec says "about:blank".
- A srcdoc frame under such a creator gave "about:srcdoc".
- Lane smallrt1 saw the "" and queued it (queue 101). Lane frames1's probe of seven about:blank and srcdoc cases had Chrome, Firefox and Safari agreeing with the spec on import.meta.url.

**Fix**: `documentBaseUrlAlloc` returns the document base URL whatever its scheme (5bc05ae62), and `tests/html/frames1_about_blank_module_base_test.zig` pins the about:blank creator case.

**Takeaway**: **When a comment says "X does not model Y", grep for it the day X learns Y: a workaround is a second implementation of the step, and the stale one wins wherever it runs first.**
