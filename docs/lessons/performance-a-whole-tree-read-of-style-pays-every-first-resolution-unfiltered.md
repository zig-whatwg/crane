# Performance: A whole-tree read of computed style pays every element's first resolution, unfiltered

**Date**: 2026-12-17
**Lesson**: In a document with no animations Crane runs no style update, so code that walks the tree reading computed style (a dump, the accessibility tree, innerText) makes each element's first resolution itself, and `computedStyle` resolves without the ancestor filter the update walk keeps. Profile the walk before blaming its own code, and read through `dom.style.engine.TreeStyleReader`.

**Why**: `recalculate` returns at once in a document that declares no transition or animation (engine.zig), because resolution is lazy: each read resolves what it needs. A read resolves its element through `resolvedStyleIn(element, null, walk)`, and only the update walk passes a `walk`, the ancestor filter (Blink's, WebKit's and Stylo's selector filters along their traversal). Without it, every candidate rule with a descendant or child combinator whose rightmost compound matches is matched by walking the element's ancestors. A walk over N elements therefore pays N unfiltered cascades. That cost is invisible on a test page and most of the work on a real one.

**What Happened**: Lane mdperf1 (GitHub #557). The Markdown dump of the perf suite's 113 KB documentation page cost about 300 M instructions against the HTML serializer's 25 M. The likely cause, "the walk reads style for every element", was true but did not name the work. A frame-pointer profile (`perf record -e instructions:u --call-graph=fp --user-callchains` on the release crane; on the pool's Linux hosts, perf_event_paranoid 2 refuses a call graph without `--user-callchains`) split the dump's 297 M:
- style resolution 259 M;
- selector matching alone 141 M;
- the Markdown walk itself 38 M.

The page's 7,251 elements (5,760 highlighter spans) each paid a first resolution with no filter.

**Fix**:
1. `dom.style.engine.TreeStyleReader`: one `ancestor_filter.Walk` per sequence of reads with no DOM change between them, and `computedStyle(element)` through `resolvedStyleIn` with it. Resolution is unchanged. The Walk re-syncs to any element, and a shadow tree's element is matched unfiltered, so a flat-tree walk reads correctly in any order.
2. One reader per dump: the Markdown walk, fit mode's scoring walk, the link dump's hidden checks.
3. Pin it with a counter: a rule `.zz .item` over 200 items must be rejected at least 199 times by the filter during the dump (the debug counter `ancestor_filter_rejections`). It read 0 before the fix.

**Takeaway**: **A tree walk that reads computed style in Crane is a style recalc in disguise: in a document without animations it makes every first resolution itself, so it must carry the ancestor filter (TreeStyleReader), and its cost is the cascade's, not the walk's.**
