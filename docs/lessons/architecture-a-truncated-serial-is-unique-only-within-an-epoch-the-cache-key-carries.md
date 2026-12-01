# Architecture: A truncated serial is unique only within an epoch the cache key carries

**Date**: 2026-12-01
**Lesson**: Storing a u64 counter's value as a u32 to save bytes turns "this serial is the one I saw" into "these low 32 bits match", which a counter that has moved 2^32 since satisfies too: bound each comparison to an epoch shorter than 2^32 steps, and put the epoch in the key that decides whether the cached record is valid at all.

**Why**: Equality on a truncated serial is a cache-validity check. It answers right only while the two values compared come from a span of the counter narrower than the truncated type. Nothing in the comparison knows the span; the counter's wrap is silent, and the wrong answer is a stale cached value served as fresh, with no crash to report it.

**What Happened**: Lane stylevol1 split a cached style's two u64 serials into four u32s (`element_style.Cached`: the same 16 bytes, ElementStyle pinned at 272 B) taken from a realm-wide u64 counter with `@truncate`. A child reuses its cached style while its parent's serial equals the one it was resolved under. The audit (report D) flagged the truncation. Lane smalls3 reproduced it: an animated parent whose next serial lands 2^32 after its previous one makes its child keep the old inherited color (`tests/html/smalls3_style_serial_epoch_test.zig`, red on main: rgb(255, 0, 0) where rgb(0, 0, 255) is due). Widening the fields back to u64 would have grown every element's style block by 16 bytes; moving the counter into the StyleEngine was ruled out by that struct's own size pin in Document's state.

**Fix**:
1. Keep the counter where it was (the realm's animation Registry) and give it an epoch: `effect_stack.beginStyleRead`, run as each read takes its cache key, starts a new epoch once the counter has moved 2^31 serials.
2. Fold the epoch into the generation every style the read caches is keyed on (`dom.style` `readGeneration`, at every key builder): a style cached in an earlier epoch is never valid in a later one, so its serials are never compared there.
3. Argue the bound: a read begun inside an epoch takes far fewer than 2^31 serials, so one epoch hands out a span under 2^32 and its u32 forms are unique within it.
4. Take serials from the same counter whose epoch the key carries (the document's realm, not the element's).

**Takeaway**: **A truncated counter is a cache key's weak half: compare its values only inside an epoch narrower than the truncation, and make the epoch part of the key that says whether the record counts at all.**
