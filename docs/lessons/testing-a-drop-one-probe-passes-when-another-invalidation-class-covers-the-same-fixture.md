# Testing: A drop-one probe passes when another invalidation class covers the same fixture

**Date**: 2026-12-05
**Lesson**: To prove each class of an invalidation is needed, a probe drops one class and the exactness proof must fail - but it passes whenever another class invalidates the same elements in the fixture; each class needs a part of the fixture that only it reaches.

**Why**: Invalidation classes overlap by design: a conservative one (every child of a parent whose children read their position) covers what a precise one (the next sibling of a `+` rule) would. A fixture that mixes them on the same parents can never tell the precise one is missing, so the proof certifies code it never exercises.

**What Happened**: Lane stylerecalc1 batch 3 (queue 211, child-list invalidation). The seeded proof (48 seeds, pull and push checks) had `+` and `~` rules on spans, list items and divs - and the same parents also had positional reads (`span:first-of-type`, `li { width: calc(sibling-index() * 1px) }`, `div:nth-child(2) i`), so the forward/backward branch invalidated every child of each of them. Dropping the positional, :empty and directionality branches each failed the proof; dropping the adjacency branch passed it (115/117). The source was right, but untested.

**Fix**: A container whose children only `+` and `~` rules relate (`b + u`, `u ~ b`, `u + u i`, `.x + b`, `b + u + b i`), kept out of every other mutation (no random insert puts a span or an li in it), with its own mutation branch (insert at every position, remove, toggle a class). The drop-adjacency probe then fails, and a fifth probe - a `+` run cut to one hop - fails on the `b + u + b i` chain.

**Takeaway**: **Give each invalidation class a fixture region no other class reaches, and run a drop-one probe per class: a probe that passes is a proof gap, not a redundant branch - until you show the other class covers it by design and say so.**
