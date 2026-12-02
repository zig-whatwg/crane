# Codegen: An override replaces every overload, in the replaced ones' place, whichever file merges first

**Date**: 2026-12-01
**Lesson**: member_overrides.zig let a supplementary declaration replace "the first operation of its name", and the merge order is by file name - so an overloaded operation was half-replaced, and a supplementary file sorting first left its members where it put them.

**Why**: Partials merge by (file name, position). cssom-view-scroll-result.idl sorts before cssom-view.idl, execcommand.idl and html-insertion-streaming.idl before html.idl. With the replacing file first, the replaced file's declarations were dropped but the replacing ones kept the supplementary file's position; with it second, each incoming overload replaced the FIRST existing one, so scroll(x, y) would have overwritten scroll(options) and left the old scroll(x, y) beside it.

**What Happened**: Lane codegen1 item 2 restated the 13 scroll declarations (Promise<ScrollResult>) in a supplementary file. A fixture in both merge orders (tests/codegen/codegen1_scroll_result_test.zig) failed the "replaced file merging first" order on overloads and the other order on member position; the regeneration with the fix also moved Document/XMLDocument's execCommand and Element/ShadowRoot's setHTMLUnsafe back to html.idl's position in Meta.methods - the old merge had broken member_overrides.zig's own "keeps its position" contract for years.

**Fix**: ir.mergeInterfacePartial counts each overridden name's incoming overloads: the replacing file's k-th takes the merged k-th's place; when the replaced file comes second, each of its overloads pulls the next replacing one into its own position and is dropped.

**Takeaway**: **A merge rule keyed on name must be tested in both merge orders and on overloaded members; a file-name sort decides which order you get.**
