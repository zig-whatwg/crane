# Architecture: An invalidation built from a cached view of the sheets must check the view is current

**Date**: 2026-12-05
**Lesson**: A mutation hook that reads the style engine's cached view of the sheets (the active sheets, built at the last read) runs between reads, when that view can be stale - a sheet edited since, its old contents freed - so it must apply the same freshness test the next read applies before it touches anything the view points at.

**Why**: Crane's StyleEngine keeps `active` - each active sheet's record and a pointer to the contents it compiled - and rebuilds it lazily, in ensureActive, at the next style read, when a sheet's `contents_version` or the engine's `sheets_version` moved. A <style>'s text edit or a CSSOM insertRule/deleteRule replaces the sheet's contents and frees the old ones right away. Everything that runs at a read sees a fresh view; a hook that runs at a mutation does not.

**What Happened**: Lane stylerecalc1. Batch 1's attribute invalidation asked StyleEngine.invalidationFeatures for the selectors' names; when none were cached it built them from `active.sheets`. Batch 3's child-list hook made the same call from a <style> text change, and tests/html/instances_style_sheets_test.zig crashed ("switch on corrupt value" in Features.addCompound) on both OSes. The exposure was on main since batch 1: a page that edits a <style> and then changes a class before its next read read freed selectors (stylehot1's red: "Segmentation fault at address 0xdddddddddddddddd", the test allocator's poison). It shipped alone as the hotfix stylehot1 (main 463dd206a).

**Fix**: invalidationFeatures returns null - the change is the whole document's, as before the invalidation existed - unless `active.sheets_version == sheets_version and active.contentsCurrent()`, ensureActive's own test. Nothing is lost: a stale view means the next read rebuilds the sheets and moves the generation, which re-resolves every style anyway.

**Takeaway**: **Lazily rebuilt caches are only safe to read where the rebuild runs; a hook that runs elsewhere (a mutation, a callback) must run the rebuild's own staleness test first and fall back to the safe answer - never read through a pointer the lazy rebuild would have replaced.**
