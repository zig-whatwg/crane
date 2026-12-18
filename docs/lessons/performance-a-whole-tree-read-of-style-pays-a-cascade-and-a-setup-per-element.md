# Performance: A whole-tree read of computed style pays a cascade and a setup per element; profile a warm call to tell them apart

**Date**: 2026-12-18
**Lesson**: Code that walks a tree reading computed style (a dump, the accessibility tree, innerText) pays two per-element costs. The first is the cascade: in a document with no animations no style update runs, so the walk makes every first resolution itself. The second is each read's own setup: the active-sheet checks, the property registry and a lineage walk from the root, paid even when every style is cached. Profile a warm call, with every style cached, before deciding which one to cut.

**Why**: Crane resolves style lazily: `recalculate` returns at once in a document that declares no transition or animation. Each read goes through `resolvedStyleIn`, whose prologue checks the active sheets again (`ensureActive`: the media values, the environment, the top layer, focus-visible), looks up the property registry (a mutex and a string search in `BrowserScope.existing`) and the singleton states, and whose loop rebuilds and revalidates the element's flat-tree lineage from the root. None of that can change between two reads that run no script, yet a walk of N elements pays it N times. A profile of the cold walk shows only the cascade, which hides the setup behind it.

**What Happened**: Lane mdperf1 (GitHub #557). The Markdown dump of the perf suite's 113 KB documentation page (7,251 elements) cost about 304 M instructions; the HTML serializer cost 25 M. The work went in three steps.
- **The cold profile** (`perf record -e instructions:u --call-graph=fp --user-callchains` on the release crane; the pool's Linux hosts refuse a call graph without `--user-callchains` at perf_event_paranoid 2) put style resolution at 87% of the dump and selector matching at 141 M. Every read was resolved without the ancestor filter the update walk keeps.
- **The predicted fix, a reader that carries the filter, saved 5.8%.** This page's sheet has few descendant rules per element. Measuring before calling it the cause caught that before any gate ran.
- **A profile of warm MCP calls named the rest.** Setup was 40% of a call: ensureActive 20%, `BrowserScope.existing` 10% self, the lineage 10%.

**Fix**:
1. `dom.style.engine.TreeStyleReader`: one per sequence of reads with no DOM change between them. It holds the ancestor filter. It holds the read's inputs (`Prepared`), taken once and taken again only if the tree version, generation or slot version moved; Debug asserts that they never move. It holds the lineage it last walked, with the resolution's state after each entry, so a read starts below the nearest ancestor it read. An entry is reused only while it holds the style it held, and only if it is neither volatile nor a drop-down select.
2. Pin it with counters (debug builds): filter rejections, `active_checks` and `lineage_entries` per dump. Red at the old code: 0 rejections, 1,204 checks, 9,503 entries for 243 reads.
3. Measured (Linux, perf stat -r 7, base against tip): the cold CLI dump fell from 304 to 232 M and cold fit mode from 390 to 264 M. A warm get_page_markdown fell from 124.6 to 68.4 M, and warm fit from 210 to 99 M. Output stayed byte-identical on 18 page/mode pairs.

**Takeaway**: **A tree walk that reads computed style is a style recalc in disguise. Carry the ancestor filter, prepare the read's inputs once and walk each lineage from the last read ancestor (TreeStyleReader). Then profile a warm call: its cost is the per-read setup, which no cold profile shows.**
