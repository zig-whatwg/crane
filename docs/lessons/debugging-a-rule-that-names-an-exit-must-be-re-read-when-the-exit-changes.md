# Debugging: A rule that names an exit must be re-read when that exit changes

**Date**: 2026-12-12
**Lesson**: When a mechanism that rules relied on changes, re-read every rule, doc and lint that names it. "The arena's end frees it" stayed in three places after the arena became a per-block heap, and it kept allowing a leak in twelve element types.

**Why**: `dom/orphan_states.zig`, lint-refcount's rule 3, and the impls' own comments all said the same thing about a node state that owns nothing beyond its block: take it from `runtime.arenaOf(instance)`, and an orphan's block "goes with the arena". That was true while the arena freed its blocks wholesale at a Browser's end. The per-block heap changed that. The reservation is still released, but the leak report counts every block still alive. So the allowance became a leak, while the rule, the lint and the comments kept saying it was fine. Nothing failed until GH #317 made the standalone scope's report fail tests.

**What Happened**: Lane drain1 (GH #409) emptied the scope-leak list down to 2 tests, nm2_one_rare_block and vars2_registered_engine. Their leaks were an orphaned `<embed>` and a removed `<style>`: element-level state that the final sweep never reached. An audit of every element impl that takes an arenaOf state and installs no sweep found twelve (#411): details, selectedcontent, meter, progress, table, tr, tbody, canvas, style, SVG style, frame and embed. object's registry sweep left its record behind too. Some also left what they own: a labels list or a table collection made by a native read, a 2D context with its 180 KB bitmap, a sheet record, an embedded-content record. A red per type, each test leaving an orphan to the final sweep, failed all 13.

**Fix**:
1. Each state moved into its interface's State, by value (`runtime.OwnState`, `embedded_in_state = true`). The State block, which the final sweep returns, takes it back, and creating one sets a bit instead of making an allocation.
2. Each state that owns something got an instance-free `T.deinit`, run by a type sweep (`OwnState.deinitAllAndClear`, a walk of the Browser's live slots, with no registry). These release a native-read child (`LabelsCache.orphaned`, `tables.Collection.orphaned`), send the canvas's context whole, release the sheet record, release the frame's navigable, and end the embed and object record (`embedded_content.orphaned`).
3. Lint-refcount got `state-arena-no-sweep`: an arena state block in a node impl that installs no sweep. Its baseline is 0. The rule text, orphan_states' doc and the older lesson's Status line now say the arena's end is no exit.

**Takeaway**: **A rule that names an exit ("the arena frees it") is only as true as that exit. When you change the mechanism, grep for every rule, lint and comment that leans on it, and turn the allowance into a check before it hides a class of leaks.**
