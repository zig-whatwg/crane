# Architecture: A check every resolution makes is pushed by the writer, not walked by the reader

**Date**: 2026-12-13
**Lesson**: A validity check that runs on every hot call must cost O(1): make every writer report its change to the one place the reader looks (a version it moves), and keep the walk over the watched objects only for those whose writes cannot reach that place - and as a Debug cross-check.

**Why**: The style engine's freshness check of its active sheets (`contentsCurrent`) compared every sheet's contents version with the one its build saw, and the custom-property registry lookup read every sheet's @property rules whenever the document registered none. Both ran on every element resolution, so a resolution cost O(sheets). On a page built from web components, where each of thousands of shadow trees carries its own `<style>`, that multiplies: rottentomatoes.com has 3,773 shadow roots, each with a sheet, and one rendering update spent about 5 s in these two walks (GH #436, 89% of the samples).

**What Happened**: The walks were correct and cheap on ordinary pages (a few document sheets), so nothing flagged them until a page with thousands of scopes. A counter test made it visible: one whole-document walk under 120 shadow trees' sheets ran 1,215 freshness walks and 607 @property scans. The writers already had one choke point, `SheetRecord.changed()`, and a lookup that finds the sheet's document (its outermost sheet's owner node's document, else its constructor document). Walk2 (#427) had just made that path move the engine's `sheets_version`, so a reader that compares one version sees every change that path reports.

**Fix**:
1. At build time, record whether every sheet the build looked at reports to this document (`Active.reported`: `sheetDocument(record) == document` for every sheet, scope sheet and watched sheet).
2. When it does, the unmoved `sheets_version` is the whole check, O(1). Otherwise compare every sheet as before: a sheet that reports elsewhere, such as a constructed sheet a template's shadow tree kept across documents, still has its version compared.
3. In Debug builds, still compare every sheet on the O(1) path (`invariant.assert(active.contentsCurrent(), @src())`). A missed report would leave a freed `Contents` readable, so every test run checks the invariant the fast path relies on.
4. Cache a negative answer per build (`Active.property_rules = false`). A build is made for one set of sheets, their contents and the media values, which is everything an @property registration depends on, so "none" stands until the next build.
5. Count the slow paths in Debug (`Rare.freshness_walks`, `Rare.property_rule_scans`) and pin them at 0 in a test across a whole-document walk under many scopes.
Result: whole-document walk on the saved rottentomatoes copy 1,219 -> 260 ms (wpt-results/lanes/load119/rt436-d68c4995f).

**Takeaway**: **Before a per-call check walks a list, ask who writes to the list's members: if every writer goes through one function, have it move a version the reader compares; keep the walk for members whose writes cannot reach that version, and run it as a Debug cross-check, never as the fast path.** Blink does the same: CSSStyleSheet::DidMutate marks its tree scope dirty (StyleEngine::SetNeedsActiveStyleUpdate), and the update reads that flag, never the sheets.
