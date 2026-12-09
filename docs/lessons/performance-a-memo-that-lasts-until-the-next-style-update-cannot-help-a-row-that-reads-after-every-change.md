# Performance: A memo that lasts until the next style update cannot help a row that reads after every change

**Date**: 2026-12-07
**Lesson**: Before you design a cache for an over-bar cost row, find out how long its entries live in that row's own loop, and `sample` the row on both consoles. A memo that is cleared at every style update saves nothing in a loop that forces a style read after every change.

**Why**: The fix that lowers instructions can still miss the bar. The extra time was in work that every iteration repeats, and the memo was designed to skip repeats that the loop never makes.

**What Happened**: Lane stylerecalc1, batch 5 (queue 233), added descendant invalidation sets. A class in an ancestor position (`.card.active .title`) now walks the toggled element's descendants for the subjects its rules name, instead of invalidating the whole subtree. The cost pair at b8c4079c5 put style.computed-read-toggle at time 1.300 and instructions 1.086. That loop is `classList.toggle('active')` on one card, then `getComputedStyle(otherCard).display`.

The design took the cost to be repeated walks of the same root between updates. Blink applies its pending invalidation sets once, at the next update. Ruling stylerecalc1-10 approved a per-set memo of walked roots instead, cleared at each style update and at each child-list change (a74ec12b4). Instructions fell to 0.958, but time stayed at 1.100 (2.750 vs 2.500 ms a sample).

One short window on chat3 settled it. Both frozen consoles ran the same loop from a scratch page (`repl file://...`), with `sample <pid> 7` attached. Main ran at 1662.5 ns/op and the tip at 2040.8 ns/op, and the whole difference was in the toggle:
- the descendant walk took 246 ns/op;
- collectSets took 100 ns/op.

In this document, every forced read runs the marked update, so the memo was cleared before each toggle. The walk itself was expensive: for every element it built and hashed a tag key and an attribute-name key, then a key for each class token. collectSets also tokenized the class lists a second time and rehashed each name after relationOf had looked it up.

**Fix** (5985b645b):
- Each set records which kinds of key it holds. The walk's Probe reads only those kinds of each element, taking the class and id from the element's own reads, and compares a lone interned key instead of hashing it. These are Blink's InvalidationSet::InvalidatesElement checks and the single-string Backing (core/css/invalidation/invalidation_set.{h,cc}).
- changeOf keys each changed name once, for its relation and for its set, and looks up the set only when the relation has `ancestor`.
- A pin test (193f4a7b5) covers id, attribute-name, local-name and two-kind sets. Drop-one probes (kinds-class, kinds-id, kinds-attribute, single, hashed) show that each new branch has a test that fails without it.
- A second sample at 5985b645b (tip 1829.8 vs base 1647.0 ns/op) left about 150 ns/op in the walk, ~40% of it in std.mem.tokenizeAny, which tests each byte against the delimiter list one by one. ad8bf2e50 splits class lists with one switch per byte (Tokens) and compares the lone key by kind, length and bytes without building one. A pin test for tab, newline, form feed and carriage return lists (6fc238fe9) and a `tokens` probe guard it. The third sample read 1778.8 vs 1680.2 ns/op.
- The cost pair at ad8bf2e50 (chat3, alone, against main 1dc6e4d86) is within the bar: style.computed-read-toggle time 0.952, instructions 1.007. The new ancestor-toggle rows read 0.207-0.225 and same-class-3000 0.115.

Later in the batch, the memo itself was re-keyed on the event loop's style serial: its first condition, a flag only the rendering update clears, stayed set in documents without animations (debugging-a-flag-only-the-rendering-update-clears-stays-set-in-a-document-without-animations.md).

**Takeaway**: **Ask what clears a cache in the bar's own loop before you build it. A forced read is a style update, so per-update memos reset every iteration. Sample the row first, which takes one short window, and cut the work that every iteration pays.**
