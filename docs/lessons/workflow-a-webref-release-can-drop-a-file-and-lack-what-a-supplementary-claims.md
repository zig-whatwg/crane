# Workflow: A webref release can drop a file, and lack what a supplementary file says it gained

**Date**: 2026-12-02
**Lesson**: Before an IDL snapshot update deletes or keeps a `specs/supplementary/` file, check its claim against the exact release taken, and check every file the release deletes against the next release.

**Why**: A supplementary file's header records which curated commit had its definitions when it was written. That commit can be newer than the release a later update pins. A webref release can also lose files for a crawl reason, such as a spec moving URLs, rather than because the spec removed anything. Taken at face value, both mistakes remove live members.

**What Happened**: Lane webref1 updated specs/idl from @webref/idl@3.84.0 to 3.86.0, the release the pinned WPT's interfaces/ matches by blob hash (345 of 346 files).
- The brief said html-insertion-streaming.idl restated definitions webref had since gained, so it would be deleted. Its header cited curated eefdec10 (2026-11-18). 3.86.0 has appendHTML ... replaceWithHTMLUnsafe but none of the 18 stream* methods. webref gained those in 3.87.0, and Crane implements them (domparsing/stream-*.html). Deleting the file would have unexposed them.
- 3.86.0 deletes device-memory.idl and longtasks.idl. Both specs moved from W3C URLs to WICG ones. 3.85.2 had the files and 3.87.0 has them again, differing only in the Source line. WPT's interfaces/ synced the gap, so their idlharness files 404.
- Emptying member_overrides.zig and member_removals.zig of the entries 3.86.0 made stale broke two codegen tests. Their fixtures relied on the live table's entries.

**Fix**:
1. For each supplementary file, grep the release being taken for its members, not the commit its header names. Keep what the release lacks, and update the header to name the release that has it: html-insertion-streaming.idl keeps only the stream* methods, "delete at 3.87.0 or later".
2. For each file the release deletes, look at the next release (`git ls-tree <tag> ed/idl/`) and the spec. If the spec still defines it, restore it as a supplementary copy marked for deletion at the next update (ruling webref1-1), and record it under WEBREF.md's residual differences.
3. Fixture tests take their own tables (CodegenConfig.member_overrides / .member_removals), so the live tables can go empty (ruling webref1-2).

**Takeaway**: **Verify every "webref has it now" and every "webref removed it" against the exact release and its successor before deleting IDL; a snapshot update must never unexpose a member whose spec still defines it.**
