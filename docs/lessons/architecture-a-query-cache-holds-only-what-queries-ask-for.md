# Architecture: A query cache holds only what queries ask for

**Date**: 2026-12-17
**Lesson**: An index that a query builds over the whole document (every class token, every attribute name, every value) costs memory in proportion to the document even when queries ask about a handful of keys. Build each key's list on demand, keep it exact-size, and store values as one sorted array instead of a list per value.

**Why**: The memory pass judges what Crane holds, and a document-wide index is held for as long as the tree does not change, often for the page's whole life. Per-key lists made with `ArrayList.append` keep their growth room, and Zig's ArrayList allocates 16 slots for its first u32 (a cache line), so a list per distinct value costs 64 bytes or more even for a value only one element has.

**What Happened**: Lane qperf1's first design B (GitHub #553) built one index per document at its second query at a tree version: an array of every element, a postings list per class token and per attribute name, and a 16-slot list per distinct attribute value. The Linux instruction pair was well within the bar. The Mac memory pass then failed 53 figures:
- query-kinds-large grew 31.5 -> 33.5 MB, about 39 bytes per element of a 53,000-element page.
- query-mixes-large grew 66.3 -> 74.9 MB, where unique aria-label, data-id, href and for values each got their own list.
- The getElementById, getElementsByName and closest pages did not move, which placed the cost on the index (the only thing that persists on the selector pages).

The rework ([ruling qperf1-13]):
- Each class token's or attribute name's candidate list is made on that requirement's second ask at a version, as exact-size node pointers in tree order, with the compound's other wanted requirements in the same walk.
- A name's values are one (value, position) array sorted by value, made on the first exact-value query of that name.
- The index is emptied in place, not freed, when the version moves.

Speed stayed equal on every query row, the first ask after a mutation costs 1.001 of base, and making a list costs less than the walk it replaces (two queries after a mutation: 0.78).

**Fix**: For any per-document cache that queries fill:
1. Key it by what the query asked (a token, a name), never by everything the walk saw.
2. Make each entry only on a repeat ask at the same version, so a mutate-then-query loop never pays for one.
3. Copy the result to an exact-size slice (`allocator.dupe`), not `toOwnedSlice`, which may keep the block's growth room when it shrinks in place.
4. Put many small groups (values) in one sorted array of pairs, not a hash map of lists.

**Takeaway**: **A cache whose size follows the document instead of the queries will fail the memory pass on large pages. Make entries per asked key, exact-size, and group small entries into one sorted array.**
