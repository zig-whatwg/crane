# Spec Compliance: A th computes text-align center, so computed style cannot tell an author's center from the default

**Date**: 2026-12-15
**Lesson**: Reading a table header's alignment from computed style, treat a `th`'s `center` as no choice: the user agent's `th { text-align: -internal-th-center }` computes to `center`, so only the `align` attribute (or left/right) says the author chose it.

**Why**: Crane's html.css, like Blink's, gives `th` the internal keyword `-internal-th-center`, whose computed value is `center` when the inherited alignment is the initial one. A reader of computed `text-align` sees `center` on every header cell of every table, author-styled or not.

**What Happened**: Lane md1's Markdown dump reads GFM column alignment "from align or the computed text-align of header cells" (#465). The first run wrote `| :---: | ---: |` for a table whose only author alignment was `align="right"` on the second header: the first column's `:---:` was the user agent's centering. The test expected `| --- | ---: |`.

**Fix**: In the cell's alignment: the `align` attribute first; else the computed value; and for a `th`, a computed `center` counts only when `align="center"` says so (src/html/document_dump/markdown.zig, `classify`'s cell). Author `text-align: left|right` on a `th` still counts.

**Takeaway**: **A computed value equal to the user agent's default for that element is no evidence of an author's choice: before reading intent from computed style, check what html.css gives the element.**
