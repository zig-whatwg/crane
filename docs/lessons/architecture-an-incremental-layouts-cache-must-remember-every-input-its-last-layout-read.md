# Architecture: An incremental layout's cache must remember every input its last layout read, not only what it is offered now

**Date**: 2026-12-17
**Lesson**: A box answers from its layout cache only when nothing its last layout read has changed: what it is offered now (width, height), what it read beside it then (floats in its formatting context, its parent's style), and what it was itself (its style, its children). Each input the cache key leaves out is a stale box the first time it changes.

**Why**: Lane geo6 (GitHub #547) made html_layout incremental: a box keeps what it was laid out in (`box_tree.Cache`) and, offered the same with nothing below it changed, answers what it answered (`block.cacheHit`, after Blink LayoutNG's cached LayoutResult). The key was written from the offer - `Available`'s width, height and quirk height - and a check that no float is in the context *now*. Three inputs were missing, and each one was found by the Debug verifier (`verify.zig`, a whole-document layout compared box by box after every incremental one) inside a fuzz of random reported mutations, never by a hand-written test:
1. A box laid out beside a float that is no longer one (the float became a block): its context is empty now, so the check passed and it kept lines shortened by a float that is gone (fix: `Flags.beside_floats`, the floats it met *then*).
2. A relayout that escalated to a formatting context's root (a float moved) re-laid the root out, and every clean box between the root and the change answered from its cache - so the change was never reached (fix: mark the whole chain from the change to the root `needs_layout`, Blink's MarkContainerChainForLayout).
3. An element moved to another place under the same parent kept its box (the level is generated again reusing element boxes) with the style of its old place (`:first-child`): the move reports the parent's children, not the element's style (fix: the style invalidation's insertion mark reports the element too).

Three more came from the fuzz's second generator (percentages, min/max, line-height, vertical-align, clear, margin-trim, size containment, pseudo-elements, quirks mode), each an input read by a box other than the one that changed:
4. An inline-block restyled in place (its vertical-align) gave the same size, so the climb stopped at it, and the line it sits on - which reads its vertical-align, font and overflow - stayed (fix: an atomic inline's restyle lays out its lines too).
5. A box that became `overflow: hidden` beside a float kept the full width: the climb lays a box out in what it was offered last, but a formatting-context root's width is the band beside the floats, which its parent computes (fix: any box in a context with floats climbs to the context's root).
6. A positioned box kept its static position from the pass before, so the next pass placed it in its first round, ahead of the positioned box it was now inside, whose layout then moved the boxes it is placed from (fix: a positioned box is placed only after every positioned box it is in, the order a whole layout has).
A seventh was no cache input but a threshold: the fragment list is compacted once 1,024 of its slots are garbage, and compaction moved only the boxes with fragments, so a box with none kept a start past the new end and the next overflow read sliced out of bounds. The Zig fuzz's thirty steps never reached 1,024; the script fuzz's 150 did, on one seed in several runs (fix: a box with no fragments points nowhere; the fuzz lowers the threshold, `Tree.compact_at`, so it compacts every round).
The generator itself had an eighth: it inserted children before a `::before` and after an `::after`, a tree Crane never lists - a fuzz must generate only inputs the real source can produce, or its differences are its own.

**What Happened**: stylerecalc1's forced-read fuzz (tests/html/stylerecalc1_forced_read_test.zig, "seeds 1-48"), written for the style engine, mutates and reads geometry; with the verifier on it panicked in seven of its seed groups within its first run. Each panic message carried the path and both trees' levels at the difference, which named the cause.

**Fix**:
1. Write the verifier first: a whole-document layout of the same input after every incremental one, in every Debug build (tests and the bug-finding WPT run), comparing structure, styles, absolute geometry, fragments, overflow and the tree's own bookkeeping (live boxes, node map, styles kept).
2. Make the difference message name the place: the path from the root and the level's children in both trees, by element name.
3. Fuzz with random reported mutations (kit/html_layout incremental_test.zig) and keep every seed that once differed as a replayed test.
4. For each cache field, list what the computation that filled it read; the cache key or a flag must cover each.
5. Give every size threshold (compaction, a report limit) a knob the fuzz lowers, so a short run crosses it.

**Takeaway**: **A layout cache keyed on what is offered now misses what was beside it then: list every input the cached layout read, and let a whole-layout verifier and a fuzz find the ones you missed.**
