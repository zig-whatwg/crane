# Architecture: An undefined field in a struct literal writes its pages in a safe build

**Date**: 2026-12-13
**Lesson**: A safe build (Debug, ReleaseSafe) fills every `= undefined` with 0xAA when it is assigned. So `engine.* = .{ ..., .buckets = undefined }` writes every byte of the buckets, and every page under them becomes resident. That defeats committing memory lazily. To leave large state untouched until it is used, assign the struct's fields one by one and never assign the large array.

**Why**: Committing anonymous memory (mprotect read-write) costs nothing until a page is written; on Linux even a read maps only the shared zero page. Zig's safety fill makes `undefined` a write. When a struct literal assigns the whole struct, the fill covers every field it names as `undefined`. The release console is ReleaseSafe, so production builds pay this too.

**What Happened**: GH #413, #413-4, lane conc1. A Profile's heap engine state is the bucket arrays of all four partitions: 2,612 buckets of 96 B, 252 KB. A Profile uses only 166 of those buckets. The first prototype skipped `bucketShape` for the unused ones, yet `[anon:crane-heap]` stayed +288 KB, page for page as before. The cause was `Engine.init`'s `engine.* = .{ ..., .node_buckets = undefined, ... }`: the literal had already written 0xAA over all of it. Writing the fields one by one brought the Profile heap's metadata to +100 KB, and to +64 KB once the State buckets were skipped too. The same pattern costs one page in every heap: `Quarantine.inline_entries = undefined`, 4 KB.

**Fix**:
- Write the fields one at a time, so the large arrays stay unwritten.
- Leave the pages wholly inside those arrays uncommitted (PROT_NONE), so a stray read faults instead of taking zeroed memory for live state.
- Have every pass over the arrays skip the unwritten groups behind a flag that is read on cold paths only (`writtenBuckets`).

**Takeaway**: **In a safe build `undefined` is a write. A struct literal that names a big array as `undefined` makes all of it resident, so assign field by field where untouched pages are the point.**
