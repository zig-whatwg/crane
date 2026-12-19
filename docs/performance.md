# Performance: the benchmark suite, the journal and /performance/

Crane's performance is measured the way its users run it - pages in a headless browser - and
always beside the browsers: Chrome, Firefox, Safari, Lightpanda and Ladybird run the same pages,
launched the same way, on the same host. Every round of perf work (feature-queue, "deep performance
analysis") is measured with this suite before and after, and published at
<https://crane-casa.github.io/crane/performance/>. Memory is half of performance: every row
carries its memory beside its time.

| Part | Where |
|---|---|
| The workload pages and their harness | `tests/perf/` (`harness.js`, `suite.json`, `workloads/`, `load/`, `memory/`) |
| The runner, the journal reader, the report generator | `tools/perf_bench/` (`zig build perf-bench`) |
| The results | journals (`journal.jsonl`), kept out of git like `wpt-results/`; the page under gh-pages `performance/` |

## The rules

These are the user's (2026-11-02 and 2026-11-04) and the runner enforces what it can:

- **Since 2026-12-10 the published series is measured on Linux** (the user's "yes" at 8:26 PM ET to lane icount1's
  proposal; lane linperf1): every day on linux-1, in a closed timed window, read in instructions first ("The Linux
  series", "The daily Linux report, Safari's week, and the browsers on the servers"); Safari, which runs on macOS
  only, weekly on macos-1.local in a section of its own; rounds 0-14 stay the archived macOS wall-time series. The rule
  below held for those rounds.
- **Comparisons run only on macos-1.local**, in a closed timed window, with pinned engine versions
  recorded in every row, the engines in alternating order, the same pages for every engine.
  Never on the Mac. A run anywhere else is a dry run: its numbers are not results.
  **A lane's cost pair may also run on macos-2.local** (the user, 2026-12-02: "allow"; lane
  chat3cal1): lane cost windows run on macos-1.local or macos-2.local (`perf_bench window`'s
  `timing_hosts`), each pair's two consoles from one build environment - built on the host that
  times it, or a byte copy of a sibling's build with the same toolchain ("Built once per machine
  type"); the published
  rounds and every browser comparison stay on macos-1.local. macos-2's A/A (two files of one console,
  wpt-results/lanes/chat3cal1/evidence/aa2-d186db350/) read mean |tip/base - 1| time .0081,
  memory-pass steady .0018 and peak .0010, against macos-1.local's own A/A (lane tools3,
  control-f598cee2b) .0113, .0043 and .0029, and two real pairs measured on both hosts (lanes
  smalls3 and retain1) gave macos-1.local's verdict, every real row reproduced. A host joins the
  list only with an A/A of its own.
- **Crane is timed in its release build**: its own binary, the browser that ships (`crane <url>`,
  GitHub #549), built with `zig build crane-release` - every part ReleaseSafe (Crane's modules,
  the C libraries, the root), the C code at ReleaseSafe's `.trap` sanitizer, libc's malloc, V8
  linked statically (the production graph, `tests/wpt_runner/build_mode.zig`; `crane.modes` beside
  the binary names them). Never the correctness runner, whose Crane modules are Debug. Every
  headline compares this build (journal engine `crane`). Until #549's batch 3b the suite timed
  the console (`repl <url>`, `zig build repl-exe -Dwpt-runner-release`), one source over the same
  graph: a change of instrument the published series marks ("The change of program").
- **Crane ReleaseFast is a column beside it, never the headline** (the user, 2026-11-05): the
  same release build with only the optimize mode changed, built with `-Dwpt-runner-release-fast`
  - Crane's modules, the C libraries and the root ReleaseFast, no C sanitizer
  (`releaseRunner(.fast)`), the same allocator, V8 and snapshot - timed in the same runs,
  alternating like any other engine (journal engine `crane_fast`). The two options name two
  builds, and the build refuses both at once.
- **Crane is built for one fixed CPU, `-Dcpu=apple_m1`** (the user, 2026-11-06), never its
  build host's: every Crane build a published round times - ReleaseSafe, ReleaseFast, a base -
  is compiled with `-Dcpu=apple_m1`, the CPU every Apple Silicon Mac runs, as the browsers ship
  one build for all of them. See "The CPU target" below.
- **Crane is timed with its default young generation, 8 MB semispaces** (the user, 2026-11-12):
  V8's young generation is a build option, `-Dv8-young-generation-mb=<n>` - megabytes of the
  WHOLE young generation of each isolate, three semispaces' worth (docs/engine-protocol.md, 7b,
  has the unit table). A published round's Crane builds pass nothing, which is the default, 24 =
  8 MB semispaces: less memory held between collections, slower on allocation-heavy pages than
  V8's own 32 MB semispaces (`-Dv8-young-generation-mb=0`, a desktop host's choice - and what
  Chrome runs on desktop, so the trade is visible in Crane's rows beside Chrome's). A console
  built with the option is a measurement of that option, never the `crane` row; its pin's
  `build=` line names the value.
- **Browsers launch headless, in the background, never taking focus.** Safari has no headless
  mode: it runs through `safaridriver` in macos-1.local's console session, one session at a time.
  Lightpanda runs through its CDP server. Ladybird runs through the official Alpha release's
  bundled `WebDriver --headless` (performance matrix only: no Ladybird WPT column, and Ladybird
  is never part of golden rule 2's majority).
- **Memory is half of perf**: each row has the engine's footprint when its workload ended and its
  peak during it; the memory rows measure one page, page after page, and instance after instance.

## What each workload measures

Each workload is a fixed number of operations (`ops`) timed in the page with
`performance.now()`, `iterations` times (default 10), after a warm-up of untimed runs: at least
`warmup` of them (default 3) AND for at least `warmup_ms` in all (`--warmup-ms`, default 200 ms;
the harness keeps running them until both are met, and the end mark says how many ran and for
how long). The journal keeps every sample; the report compares the median sample divided by `ops`
(time per operation). The operations are the same in every engine. Where a gc_bench row runs the
same statement, the workload says so: that is its browser equivalent.

**Why the warm-up has a floor in time** (GitHub #76; lane netthread1's probe, 2026-12-02,
`wpt-results/lanes/netthread1-q115/probe/analysis.txt`; [ruling netthread1-10]). Each timed
workload follows the settle time after the one before it (500 ms idle), and after an idle time
the CPU's clock is still rising when the next workload begins. On macos-1.local the probe read the
console's cycles on the P cores every millisecond (RUSAGE_INFO_V6): `fetch.loopback-stream`'s
warm-up began at about 1.5 GHz and the clock climbed about 0.4 GHz per 10 ms, so the row's 3
short warm-up runs and its 10 samples, about 55 ms in all, were timed on the rise. Alone, right
after the page's load (the clock already up), it read 3.15 ms per sample at 3.90 GHz; after 500
ms of idle with nothing run before it, 4.28 ms at 2.74 GHz; after fetch.html's earlier rows,
4.05 ms at 2.79 GHz - with the same instructions, 97-99% of the CPU time on P cores in all
three (not E-core placement), and no change from a forced collection before the row (4.12 ms)
or from `MallocLargeCache=0` (4.00 ms). With a warm-up of at least 150 ms it read 3.21 ms at
3.88 GHz, its standalone figure, and 300 ms gave the same; the rows that already ran long
enough (a data: URL's text, Response.text, the JSON body) did not move. A count of warm-up runs
alone is a floor only for runs that are long; a floor in time is what other harnesses keep for
the same reason: criterion's `warm_up_time`, JMH's timed warm-up iterations and Google
Benchmark's `min_warmup_time`. A row whose page did not warm up for the floor the run asked
for - fewer runs, less time, or no warm-up reported (a harness from before the floor) - is not
a sample of the method: the collector writes it as an error naming the row, the floor and what
the page ran, and `perf_bench validate` refuses an `ok` row whose warm-up is under its floor.

**The floor is the default pass's only** ([ruling netthread1-13]). The memory and pressure passes
of a lane's cost pair (`--collected`, `--pressure`) ask for `warmup_ms=0`, the runs alone
(runner.zig `warmupMsOfPass`), because a longer warm-up changes what a memory figure measures:
it leaves the garbage of the extra runs on the heap when the samples begin. Lane netthread1's
method run (`wpt-results/lanes/netthread1-q115/method/`: one release console, the whole suite,
`--warmup-ms=200` against `0`, 7 launches each, macos-1.local 2026-12-02) read the default pass's
steady figures from 0.35x (`dom.get-elements-by-class`) to 1.87x
(`observers.intersection-construct`), geometric mean 0.952. The 3% memory bar reads the memory
pass, so a cost pair's memory verdicts keep their method.

**What changes from the round the floor lands in** ([ruling netthread1-15], [ruling
netthread1-16]; the report marks the round, `warmupChanges`, and no earlier round is re-run or
backfilled):
- time: 15 rows read faster - ten with the clock they now run at (`dom.get-elements-by-class`
  0.44x at 4.15 GHz where it read 2.17, `dom.insert-adjacent-html` 0.55x, `timers.promise-chain`
  0.67x, the loopback Brotli, gzip and stream bodies 0.69x, 0.76x and 0.85x, `dom.text-content`
  0.80x, `json.stringify` 0.94x, `style.computed-read-form` 0.95x, `blob.text-memory` 0.96x) and
  five at the same clock, warmer (the intersection and resize observers' constructors 0.81x and
  0.82x, `blob.slice` 0.92x with 0.93x the instructions, the Event constructor 0.92x, the mutation
  observer's constructor 0.97x). No row reads slower beyond 3% (the most, 1.025x, is within the
  launches' spread);
- instructions: a row that leaves garbage retires more between its marks, though its time does
  not move: V8's background collector now runs during the samples on the warm-up's garbage, and the
  count is the whole process's, while the timed figure is the main thread's wall time.
  `dom.clone-node`: 1.556x the instructions at 1.022x the time; its footprint at the begin mark 41.6
  MB with the old warm-up and 111.8 MB with the floor; CPU 1.532x the old, the process busy on 1.32
  cores during the samples where it was on 1.01. Seven more rows read 1.05-1.19x
  (`fetch.loopback-stream`, `style.adopted-array-construct`, `dom.create-element`,
  `dom.insert-adjacent-html`, `overhead.empty`, `parser.document-write`,
  `observers.intersection-construct`). Under three short runs that work fell after the end mark;
- memory: the round's figures are the default pass's, so its steady and peak figures read as the
  method run's did (above). Every engine in a round runs the same harness, so the engines of a
  round still compare with one another; a cost pair's memory verdicts are unchanged.

**Why the published round keeps one pass** ([ruling netthread1-16], option c1). Keeping the
published memory history continuous across the floor would take a second pass in every round,
at `--warmup-ms=0`, whose steady and peak figures the report reads while time and instructions
come from the default pass (option c2): a round of twice the launches, and a report that reads
two passes. That was not taken: the step is named once, at its round, and cross-engine
comparisons within a round are unaffected. If the published memory history later needs to be
continuous, c2 is the way to add it. (Warming up to the floor and then idling for the settle time
before the begin mark would keep one pass, but it leaves the clock where it started: the floor
has to end right before the samples.)

| Workload | What it does | gc_bench row |
|---|---|---|
| `overhead.empty` | nothing: the harness's own cost per sample, the floor under every row | |
| `dom.create-element` | `document.createElement('div')`, discarded | create-element |
| `dom.getter-loop` | `el.id` (an attribute getter), over 16 elements in turn so no JIT hoists a getter it knows is pure | getter-loop |
| `dom.setter-loop` | `el.id = ...` (an attribute setter) | setter-loop |
| `dom.method-loop` | `el.hasAttribute('x')` (an operation), over 16 elements in turn | method-loop |
| `dom.event-ctor` | `new Event('x')` (a constructor) | ctor-loop |
| `dom.event-ctor-dict` | `new Event('x', {bubbles, cancelable})` (a dictionary argument) | dict-loop |
| `dom.set-get-attribute` | `setAttribute` then `getAttribute` | |
| `dom.class-list` | `classList.toggle` | |
| `dom.document-read` | `document` alone: a Window attribute of the global object (GitHub #556; workloads/document-reads.html) | |
| `dom.document-body` | `d.body` with `d = document` hoisted: a Document attribute read through Document's named-property handling (GitHub #559) | |
| `dom.document-get-element-by-id` | `document.getElementById(id)`, 16 ids in turn: the global read, the method's lookup and the call (GitHub #551) | |
| `dom.document-get-element-by-id-hoisted` | the same with `d = document` hoisted | |
| `dom.window-location` | `window.location`: a Window attribute through the WindowProxy | |
| `dom.self-read` | `self` | |
| `dom.document-named-item` | `d.namedform` and `d.namedimage` in turn: a Document named property (a form, an img) | |
| `dom.document-named-miss` | `d.notNamedA` and `d.notNamedB` in turn: a name the document and its prototype chain lack | |
| `dom.document-named-shadow` | `d.cookie` beside `<form name="cookie">`: a named property that shadows a Document attribute ([LegacyOverrideBuiltIns]) | |
| `dom.build-tree` | a 1,000-node tree built with createElement/appendChild/createTextNode, attached and removed | |
| `dom.insert-remove` | `removeChild` + `insertBefore` in a 100-item list | |
| `dom.text-content` | reading a subtree's `textContent` and replacing a child's | |
| `dom.clone-node` | `cloneNode(true)` of a 1,000-node tree | |
| `dom.query-selector` | `querySelector('#n-i .leaf')` in a 3,000-element document | |
| `dom.query-selector-all` | `querySelectorAll` of a four-step selector | |
| `dom.matches` | `Element.matches` of a descendant/child selector | |
| `dom.get-elements-by-class` | a live `getElementsByClassName` collection, read | |
| `query.get-element-by-id-hit-small` | `getElementById` of an id the document has, 1,700 or 100 in turn, on a document of about 3,000 elements | |
| `query.get-element-by-id-miss-small` | `getElementById` of an id it has not, on a document of about 3,000 elements | |
| `query.get-element-by-id-renamed-small` | an element's id changed, looked up under the new id (hit) and the old (miss), then changed back: the lookup table's update, on a document of about 3,000 elements | |
| `query.get-elements-by-tag-live-small` | a live `getElementsByTagName('li')` collection held and read (length and an item) after each op appended or removed a list item: a collection reads after a mutation, on a document of about 3,000 elements | |
| `query.get-elements-by-name-small` | `getElementsByName` of one of five names, read (length and an item), on a document of about 3,000 elements | |
| `query.get-elements-by-name-mutated-small` | one input's `name` changed, then `getElementsByName` of the new name, then changed back, on a document of about 3,000 elements | |
| `query.closest-hit-small` | `closest('article.card')` from 256 leaves 6 to 8 wrappers deep (8 to 15 steps up), on a document of about 3,000 elements | |
| `query.closest-miss-small` | `closest` of a class nothing has, from the same leaves: the walk to the root, on a document of about 3,000 elements | |
| `query.qsa-attr-presence-small` | `querySelectorAll` of `[data-x]`, on a document of about 3,000 elements | |
| `query.qsa-attr-equals-small` | `querySelectorAll` of `[data-x="y"]`, on a document of about 3,000 elements | |
| `query.qsa-attr-prefix-small` | `querySelectorAll` of `a[href^="/p/1"]`, on a document of about 3,000 elements | |
| `query.qsa-attr-substring-small` | `querySelectorAll` of `a[href*="/p/12"]`, on a document of about 3,000 elements | |
| `query.qsa-attr-case-insensitive-small` | `querySelectorAll` of `[data-x="Y" i]`, on a document of about 3,000 elements | |
| `query.qsa-nth-child-of-small` | `querySelectorAll` of `li:nth-child(2n+1 of .hot)`, on a document of about 3,000 elements | |
| `query.qsa-nth-of-type-small` | `querySelectorAll` of `li:nth-of-type(2n)`, on a document of about 3,000 elements | |
| `query.qsa-first-child-small` | `querySelectorAll` of `li:first-child`, on a document of about 3,000 elements | |
| `query.qsa-only-child-small` | `querySelectorAll` of `em:only-child`, on a document of about 3,000 elements | |
| `query.qsa-is-small` | `querySelectorAll` of `.card :is(h3, .tag, a.link)`, on a document of about 3,000 elements | |
| `query.qsa-where-small` | `querySelectorAll` of `:where(.card-head, .card-foot) > a`, on a document of about 3,000 elements | |
| `query.qsa-not-list-small` | `querySelectorAll` of `li:not(.hot, .last, [data-x="Y"])`, on a document of about 3,000 elements | |
| `query.qsa-has-small` | `querySelectorAll` of `article:has(li.hot > .leaf)`, on a document of about 3,000 elements | |
| `query.qsa-sibling-general-small` | `querySelectorAll` of `.title ~ .link`, on a document of about 3,000 elements | |
| `query.qsa-sibling-adjacent-small` | `querySelectorAll` of `.title + .tag`, on a document of about 3,000 elements | |
| `query.qsa-long-compound-small` | `querySelectorAll` of a long compound, `article.card.featured.k3[data-rank="3"][role="article"][data-testid^="card-"]:not(.pinned):not(.hidden)`, on a document of about 3,000 elements | |
| `query.qs-attr-small` | `querySelector` in turn of two selectors that match and two that do not (the misses scan the document): attribute selectors (presence, equals, `^=`, `i`), on a document of about 3,000 elements | |
| `query.matches-attr-small` | `matches` of 256 elements spread over the document against four selectors in turn: attribute selectors (presence, equals, `^=`, `i`), on a document of about 3,000 elements | |
| `query.qs-structural-small` | `querySelector` in turn of two selectors that match and two that do not (the misses scan the document): structural pseudo-classes (`:nth-child(... of .hot)`, `:first-child`, `:only-child`), on a document of about 3,000 elements | |
| `query.matches-structural-small` | `matches` of 256 elements spread over the document against four selectors in turn: structural pseudo-classes (`:nth-child(... of .hot)`, `:first-child`, `:only-child`), on a document of about 3,000 elements | |
| `query.qs-logical-small` | `querySelector` in turn of two selectors that match and two that do not (the misses scan the document): `:is()`, `:where()` and `:not()` with lists, on a document of about 3,000 elements | |
| `query.matches-logical-small` | `matches` of 256 elements spread over the document against four selectors in turn: `:is()`, `:where()` and `:not()` with lists, on a document of about 3,000 elements | |
| `query.qs-relational-small` | `querySelector` in turn of two selectors that match and two that do not (the misses scan the document): `:has()` and the sibling combinators `~`, on a document of about 3,000 elements | |
| `query.matches-relational-small` | `matches` of 256 elements spread over the document against four selectors in turn: `:has()` and the sibling combinators `~`, on a document of about 3,000 elements | |
| `query.qs-compound-small` | `querySelector` in turn of two selectors that match and two that do not (the misses scan the document): a long compound selector and descendant chains, on a document of about 3,000 elements | |
| `query.matches-compound-small` | `matches` of 256 elements spread over the document against four selectors in turn: a long compound selector and descendant chains, on a document of about 3,000 elements | |
| `query.qsa-mix-small` | `querySelectorAll` over 32 different selectors in turn (the 16 kinds above and 16 more), so no one cached selector carries the row, on a document of about 3,000 elements | |
| `query.qs-mix-small` | `querySelector` over the same 32 selectors in turn, on a document of about 3,000 elements | |
| `query.matches-mix-small` | `matches` of 256 elements spread over the document against the same 32 selectors, on a document of about 3,000 elements | |
| `query.qsa-generated-small` | `querySelectorAll` of a selector made per operation (an id and a class pair, a `data-id`, an `href`, a prefix): none is parsed twice in a row, on a document of about 3,000 elements | |
| `query.agent-by-role-small` | a testing-library `getByRole('button', {name})`: `querySelectorAll` of the button candidates, then each one's `aria-label` or text read and compared, on a document of about 3,000 elements | |
| `query.agent-by-text-small` | `getByText`: every element's own text nodes joined and compared with the wanted text, on a document of about 3,000 elements | |
| `query.agent-by-label-small` | `getByLabelText`: every `label` read and compared, the match's control looked up by id, on a document of about 3,000 elements | |
| `query.agent-by-test-id-small` | `querySelector('[data-testid=...]')` of a card's test id, in turn, on a document of about 3,000 elements | |
| `query.agent-aria-scan-small` | every element with an ARIA attribute or a role (`querySelectorAll` of seven attribute selectors), its `role` and `aria-label` read, on a document of about 3,000 elements | |
| `query.agent-interactive-small` | the elements an agent can act on (links, enabled buttons and inputs, tabbable and editable elements), each tested for a hidden ancestor with `closest`, on a document of about 3,000 elements | |
| `query.get-element-by-id-hit-large` | `getElementById` of an id the document has, 1,700 or 100 in turn, on a document of about 53,000 elements | |
| `query.get-element-by-id-miss-large` | `getElementById` of an id it has not, on a document of about 53,000 elements | |
| `query.get-element-by-id-renamed-large` | an element's id changed, looked up under the new id (hit) and the old (miss), then changed back: the lookup table's update, on a document of about 53,000 elements | |
| `query.get-elements-by-tag-live-large` | a live `getElementsByTagName('li')` collection held and read (length and an item) after each op appended or removed a list item: a collection reads after a mutation, on a document of about 53,000 elements | |
| `query.get-elements-by-name-large` | `getElementsByName` of one of five names, read (length and an item), on a document of about 53,000 elements | |
| `query.get-elements-by-name-mutated-large` | one input's `name` changed, then `getElementsByName` of the new name, then changed back, on a document of about 53,000 elements | |
| `query.closest-hit-large` | `closest('article.card')` from 256 leaves 6 to 8 wrappers deep (8 to 15 steps up), on a document of about 53,000 elements | |
| `query.closest-miss-large` | `closest` of a class nothing has, from the same leaves: the walk to the root, on a document of about 53,000 elements | |
| `query.qsa-attr-presence-large` | `querySelectorAll` of `[data-x]`, on a document of about 53,000 elements | |
| `query.qsa-attr-equals-large` | `querySelectorAll` of `[data-x="y"]`, on a document of about 53,000 elements | |
| `query.qsa-attr-prefix-large` | `querySelectorAll` of `a[href^="/p/1"]`, on a document of about 53,000 elements | |
| `query.qsa-attr-substring-large` | `querySelectorAll` of `a[href*="/p/12"]`, on a document of about 53,000 elements | |
| `query.qsa-attr-case-insensitive-large` | `querySelectorAll` of `[data-x="Y" i]`, on a document of about 53,000 elements | |
| `query.qsa-nth-child-of-large` | `querySelectorAll` of `li:nth-child(2n+1 of .hot)`, on a document of about 53,000 elements | |
| `query.qsa-nth-of-type-large` | `querySelectorAll` of `li:nth-of-type(2n)`, on a document of about 53,000 elements | |
| `query.qsa-first-child-large` | `querySelectorAll` of `li:first-child`, on a document of about 53,000 elements | |
| `query.qsa-only-child-large` | `querySelectorAll` of `em:only-child`, on a document of about 53,000 elements | |
| `query.qsa-is-large` | `querySelectorAll` of `.card :is(h3, .tag, a.link)`, on a document of about 53,000 elements | |
| `query.qsa-where-large` | `querySelectorAll` of `:where(.card-head, .card-foot) > a`, on a document of about 53,000 elements | |
| `query.qsa-not-list-large` | `querySelectorAll` of `li:not(.hot, .last, [data-x="Y"])`, on a document of about 53,000 elements | |
| `query.qsa-has-large` | `querySelectorAll` of `article:has(li.hot > .leaf)`, on a document of about 53,000 elements | |
| `query.qsa-sibling-general-large` | `querySelectorAll` of `.title ~ .link`, on a document of about 53,000 elements | |
| `query.qsa-sibling-adjacent-large` | `querySelectorAll` of `.title + .tag`, on a document of about 53,000 elements | |
| `query.qsa-long-compound-large` | `querySelectorAll` of a long compound, `article.card.featured.k3[data-rank="3"][role="article"][data-testid^="card-"]:not(.pinned):not(.hidden)`, on a document of about 53,000 elements | |
| `query.qs-attr-large` | `querySelector` in turn of two selectors that match and two that do not (the misses scan the document): attribute selectors (presence, equals, `^=`, `i`), on a document of about 53,000 elements | |
| `query.matches-attr-large` | `matches` of 256 elements spread over the document against four selectors in turn: attribute selectors (presence, equals, `^=`, `i`), on a document of about 53,000 elements | |
| `query.qs-structural-large` | `querySelector` in turn of two selectors that match and two that do not (the misses scan the document): structural pseudo-classes (`:nth-child(... of .hot)`, `:first-child`, `:only-child`), on a document of about 53,000 elements | |
| `query.matches-structural-large` | `matches` of 256 elements spread over the document against four selectors in turn: structural pseudo-classes (`:nth-child(... of .hot)`, `:first-child`, `:only-child`), on a document of about 53,000 elements | |
| `query.qs-logical-large` | `querySelector` in turn of two selectors that match and two that do not (the misses scan the document): `:is()`, `:where()` and `:not()` with lists, on a document of about 53,000 elements | |
| `query.matches-logical-large` | `matches` of 256 elements spread over the document against four selectors in turn: `:is()`, `:where()` and `:not()` with lists, on a document of about 53,000 elements | |
| `query.qs-relational-large` | `querySelector` in turn of two selectors that match and two that do not (the misses scan the document): `:has()` and the sibling combinators `~`, on a document of about 53,000 elements | |
| `query.matches-relational-large` | `matches` of 256 elements spread over the document against four selectors in turn: `:has()` and the sibling combinators `~`, on a document of about 53,000 elements | |
| `query.qs-compound-large` | `querySelector` in turn of two selectors that match and two that do not (the misses scan the document): a long compound selector and descendant chains, on a document of about 53,000 elements | |
| `query.matches-compound-large` | `matches` of 256 elements spread over the document against four selectors in turn: a long compound selector and descendant chains, on a document of about 53,000 elements | |
| `query.qsa-mix-large` | `querySelectorAll` over 32 different selectors in turn (the 16 kinds above and 16 more), so no one cached selector carries the row, on a document of about 53,000 elements | |
| `query.qs-mix-large` | `querySelector` over the same 32 selectors in turn, on a document of about 53,000 elements | |
| `query.matches-mix-large` | `matches` of 256 elements spread over the document against the same 32 selectors, on a document of about 53,000 elements | |
| `query.qsa-generated-large` | `querySelectorAll` of a selector made per operation (an id and a class pair, a `data-id`, an `href`, a prefix): none is parsed twice in a row, on a document of about 53,000 elements | |
| `query.agent-by-role-large` | a testing-library `getByRole('button', {name})`: `querySelectorAll` of the button candidates, then each one's `aria-label` or text read and compared, on a document of about 53,000 elements | |
| `query.agent-by-text-large` | `getByText`: every element's own text nodes joined and compared with the wanted text, on a document of about 53,000 elements | |
| `query.agent-by-label-large` | `getByLabelText`: every `label` read and compared, the match's control looked up by id, on a document of about 53,000 elements | |
| `query.agent-by-test-id-large` | `querySelector('[data-testid=...]')` of a card's test id, in turn, on a document of about 53,000 elements | |
| `query.agent-aria-scan-large` | every element with an ARIA attribute or a role (`querySelectorAll` of seven attribute selectors), its `role` and `aria-label` read, on a document of about 53,000 elements | |
| `query.agent-interactive-large` | the elements an agent can act on (links, enabled buttons and inputs, tabbable and editable elements), each tested for a hidden ancestor with `closest`, on a document of about 53,000 elements | |
| `style.computed-read` | `getComputedStyle(el).getPropertyValue('color')` over 16 cells 8 deep in a plain div, in turn (from lane cs1, 2026-11-24) | |
| `style.computed-read-form` | the same over the same tree inside a `<form>` with controls: in Crane every style there is volatile, resolved again on each read (the UA sheet's `:autofill`) | |
| `style.inner-text` | `form.innerText` of that form: a computed style read per element | |
| `style.focus-loop` | `focus()` on its 16 inputs in turn: each focusability check reads style | |
| `style.geometry-read` | `clientHeight` of 250 news cards in turn (3,000 elements with class, sibling, structural, `::before` and `::after` rules and a transition), nothing changed between reads: each geometry read updates style first (from lane stylerecalc1, 2026-12-04, GitHub #131) | |
| `style.geometry-read-toggle-300` | `classList.toggle` on one card, then `clientHeight` of another, over 300 elements: the style update after one class change | |
| `style.geometry-read-toggle-3000` | the same over 3,000 elements: beside the 300 row, a cost that grows with the tree shows as the ratio | |
| `style.geometry-read-insert-3000` | an empty text node appended to the tree, then `clientHeight` of a card, over 3,000 elements: a child-list change no style reads (until lane stylerecalc1 batch 3 it left the whole document's style to the read) | |
| `style.geometry-read-text-3000` | a byline's text changed, then `clientHeight` of a card, over 3,000 elements: no style reads that text (lane stylerecalc1 batch 3) | |
| `style.geometry-read-prepend-3000` | a card put first in the section and removed again, each followed by `clientHeight`, over 3,000 elements: the first card's `:first-child` state moves twice (lane stylerecalc1 batch 3) | |
| `style.geometry-read-has-append-100` | under a `:has()` sheet, a row no `:has()` argument names appended to a feed and removed again, each followed by `clientHeight`, over 100 elements: a news page's churn (lane stylerecalc1 batch 4, queue 219; until then every child-list change under a `:has()` sheet left the whole document's style to the read) | |
| `style.geometry-read-has-append-3000` | the same over 3,000 elements | |
| `style.geometry-read-has-insert-100` | under the same sheet, a `.badge` put into one card's byline and taken out, each followed by `clientHeight`, over 100 elements: the card is the `:has()` anchor on its path, and an argument matching any element makes every insertion walk up for anchors - the walk against the whole-document update it replaces, on a small page | |
| `style.geometry-read-has-insert-3000` | the same over 3,000 elements | |
| `style.geometry-read-has-toggle-3000` | under the same sheet, a class a `:has()` argument names toggled on one card's byline span, then `clientHeight`, over 3,000 elements: the card resolves, not the document | |
| `style.geometry-read-ancestor-toggle-100` | a class a rule names in an ancestor position (`.section.zone .title`) toggled on the cards' section, then `clientHeight`, over 100 elements: the titles resolve, not the section's subtree (lane stylerecalc1 batch 5, queue 233: descendant invalidation sets; last on the page) | |
| `style.geometry-read-ancestor-toggle-3000` | the same over 3,000 elements | |
| `style.geometry-read-same-class-3000` | a card's class set to the value it has, then `clientHeight`, over 3,000 elements: an unchanged value reaches no style (lane stylerecalc1 batch 5) | |
| `style.geometry-read-svg-attr-3000` | an SVG path's `d` changed, then `clientHeight`, over 3,000 elements: a presentation attribute reaches its own element, not the document (lane stylerecalc1 batch 6: the audited attribute reader table) | |
| `style.geometry-read-insert-button-3000` | a subtree holding a button and an input inserted into a card and removed, each followed by `clientHeight`, over 3,000 elements: a form control reaches its subtree when no selector reads form-owner states (lane stylerecalc1 batch 6) | |
| `style.geometry-read-has-subject-3000` | a class `body:has(.flag)` reads toggled on a card's span while another `.flag` keeps the match, then `clientHeight`, over 3,000 elements: a subject :has() anchor is invalidated alone (lane stylerecalc1 batch 6) | |
| `style.geometry-read-background-toggle-3000` | a class that sets only `background-color` toggled on the body, then `clientHeight`, over 3,000 elements: a change of non-inherited values alone leaves the descendants cached (lane stylerecalc1 batch 7, the serial chain) | |
| `style.geometry-read-defined-3000` | a custom element appended and then defined (its upgrade makes it `:defined`, which `:not(:defined)` reads), then `clientHeight`, over 3,000 elements: a dynamic state change reaches its readers, not the document (lane stylerecalc1 batch 7, cause C) | |
| `style.geometry-read-has-ancestor-toggle-3000` | `.flag` toggled on a byline span under `.section:has(.flag) .title`, then `clientHeight`, over 3,000 elements: the restyle of `-ancestor-toggle-3000`, with every title's match asking the section's `:has(.flag)` - one walk of its argument per style update, not one per title (lane has1, 2026-12-18, GitHub #622; last on the page) | |
| `style.computed-read-toggle` | the same class change, then `getComputedStyle(card).display` of another card over 3,000 elements: one lineage resolved | |
| `style.custom-shared-3000` | a custom property on the root changed, then `clientHeight`, over 3,000 elements that each run the cascade (a style attribute of their own) under a `*` rule of 50 custom properties, 20 through `var()`: the custom-property store cache's hit row (lane cprop1, 2026-12-13, GitHub #426) | |
| `style.custom-unique-3000` | the same change over 1,500 parents that each declare a custom property of their own, each with a child whose custom properties read it: every child's lookup misses and enters, past the cache's 512-entry cap - its all-miss row | |
| `style.custom-one` | one parent's custom property changed, then its child's `clientHeight`: one miss and one entry per op, the cache's smallest unit | |
| `style.adopted-set` | `document.adoptedStyleSheets =` one of two 4-sheet arrays, in turn: the observable array attribute's setter (the sequence conversion, then set the length to 0 and the set steps per sheet; lanes hleakcss1 and oarray2, 2026-11-29) | |
| `style.adopted-push-pop` | `push` then `pop` of a sheet on a 4-sheet adoptedStyleSheets: the array's set, deleteProperty and get traps | |
| `style.adopted-read` | `adoptedStyleSheets[i & 7]` and `.length` of an 8-sheet array: its get trap | |
| `style.adopted-array-construct` | a shadow root attached to a new div, and its adoptedStyleSheets read: an observable array made per root | |
| `dom.inner-html-set` | `innerHTML =` a 100-item list (the fragment parser) | |
| `dom.inner-html-get` | reading `innerHTML` of 1,000 items (the serializer), two elements in turn | |
| `dom.insert-adjacent-html` | `insertAdjacentHTML('beforeend', ...)` | |
| `events.dispatch` | `dispatchEvent` to a target 10 deep, a capture and a bubble listener per level | |
| `events.add-remove-listener` | `addEventListener` + `removeEventListener` | |
| `events.custom-event` | `new CustomEvent` with a detail, dispatched to one listener | |
| `dom.dialog-modal` | `showModal()` then `close()` of one `<dialog>`: the top layer, inertness and `:modal` (from crane/dl1-modal-cost.html, lane perfmove1, 2026-12-03) | |
| `dom.slot-assignment` | 1,000 shadow hosts built from a template with a named and a default slot, filled, a child moved between slots by renaming, a slot removed and re-inserted, the hosts removed; time per host (from crane/sl-shadow-heavy-1000-hosts.html) | |
| `observers.mutation-construct` | `new MutationObserver(fn)`, `observe` and `disconnect`: a callback converted and kept per op (from lane bind1, 2026-11-23) | |
| `observers.mutation-deliver` | 20,000 MutationObserver deliveries one after another, each callback making the next mutation | |
| `observers.resize-construct` | `new ResizeObserver(fn)`, `observe` and `disconnect` (observations are the rendering steps', so none is delivered) | |
| `observers.intersection-construct` | `new IntersectionObserver(fn)`, `observe` and `disconnect`, as above | |
| `parser.inner-html-large` | a 300 KB document body through `innerHTML` | |
| `parser.dom-parser` | the same document through `DOMParser` | |
| `parser.document-write` | the same document in 400 `document.write` calls into a document a script opened | |
| `json.parse`, `json.stringify` | a 1 MB document of 5,000 records | |
| `fetch.data-url-text` | `fetch('data:...')` and `text()` | fetch-text |
| `fetch.response-text` | `new Response('x').text()` | response-text |
| `fetch.loopback-small` | 1 KB from the benchmark server on loopback | |
| `fetch.loopback-json` | 2,000 records from loopback, `json()` | |
| `fetch.loopback-stream` | 4 MB from loopback, read through `body.getReader()` | |
| `xhr.loopback-small` | 1 KB from loopback through an asynchronous `XMLHttpRequest`, one after another: the XHR side of `fetch.loopback-small` (from crane/xw1-xhr-async-cost.html) | |
| `url.anchor-href-set` | `a.href =` a URL: the URL parser through a reflected URL attribute (from crane/subtest-cost.html and throw-cost.html) | |
| `url.anchor-search-get` | `a.search` over 16 anchors in turn (from crane/subtest-cost.html) | |
| `storage.local-set-get` | `localStorage.setItem` then `getItem` of one key, each value new (from crane/partition1-storage-blob-cost.html) | |
| `storage.cookie-set-get` | `document.cookie =` a pair, then read back; the service worker container reached first, so the jar tells its manager of each change (from crane/sw1b9-cookie-cost.https.html) | |
| `storage.local-set-listened` | `localStorage.setItem` with a same-origin srcdoc frame listening: a sample ends when the frame has its last `storage` event (from crane/bc2-storage-loop-cost.html) | |
| `streams.reader` | `new ReadableStream(...).getReader()` | stream-reader |
| `streams.enqueue-read` | 20,000 chunks pulled and read | |
| `streams.pipe-through-decoder` | `Response.body.pipeThrough(new TextDecoderStream())` read to the end | pipe-through |
| `streams.transform-chain` | 2,000 chunks through three TransformStreams into a WritableStream | |
| `streams.blob-stream` | `new Blob(...).stream()` read to the end | blob-stream |
| `streams.pipe-to` | 10,000 pulled chunks `pipeTo` a WritableStream, nothing between (from crane/xs1-pipe-cost.html) | |
| `streams.body-pipe-to` | a 2 MiB `blob:` URL fetched and its body `pipeThrough(new TransformStream()).pipeTo(...)` to the end (from crane/xs1-fetch-pipe-cost.html) | |
| `timers.set-timeout-batch` | 1,000 `setTimeout(0)` scheduled together (no nesting clamp) | |
| `timers.promise-chain` | a chain of 100,000 `then` | |
| `timers.queue-microtask` | 100,000 `queueMicrotask` one after another | |
| `timers.message-channel` | 2,000 `MessageChannel` round trips | |
| `timers.post-message-self` | 5,000 `window.postMessage` to this window, heard here (from crane/bfa-cost-tasks.html) | |
| `timers.post-message-frame` | the same to an about:blank frame's window: each task's document checked fully active, its ancestors' too (from crane/bfa-cost-tasks.html) | |
| `timers.timeout-and-message` | a `setTimeout(0)` and a `postMessage` queued alternately, 5,000 of each (from crane/bfa-cost-timers.html) | |
| `timers.set-timeout-batch-frame` | 15,000 `setTimeout(0)` scheduled together in an about:blank frame's window (from crane/bfa-cost-timers.html; that page's this-window burst is `timers.set-timeout-batch`) | |
| `frames.about-blank` | an iframe inserted, its initial about:blank document's body written, the iframe removed: a child navigable and its realm, made synchronously (from crane/bf1-context-cost.html) | |
| `frames.srcdoc-load` | an iframe navigated to a srcdoc document, to its load event, then removed (from crane/xw1-iframe-start-cost.html) | |
| `workers.start-stop` | 8 dedicated workers one after another, each started, sent one message, answered and terminated: an engine instance's whole life, the worker doing nothing (from round 9) | |
| `workers.start-work-stop` | the same, each worker allocating 4,000 arrays of 1,024 numbers and keeping every second one until it answers: its heap grows and is given back at its end | |
| `workers.four-at-once` | four allocating workers alive together, then terminated, twice. The three rows exist from round 9 (rounds 0 to 8 have no value for them); an engine that has `Worker` but never runs one - no message, no error within 5 s of the page's first worker - reads `unsupported` (Lightpanda's nightly of 2026-11-05 as the suite launches it: its log says "resource skipped ... resource=worker") | |
| `load.news`, `load.docs`, `load.app` | a real-world-shaped page loaded 10 times in one tab: from the document's time origin to its load event, or to when its script says it is ready (the app's data rendered) | |
| `memory.idle-page` | one small page, left alone 3 s: the footprint | |
| `startup.idle-page` | from launching the engine to that page's load event: start-up, reported apart so no other row includes it | |
| `memory.page-growth` | 30 documents in one tab, each with 2,000 elements and listeners: the footprint the chain levels off at (each run's median over the second half of its steps), with that half's slope per page beside it - what each further page still keeps. Until lane perf2 batch 7 it was the slope over all 30 steps, which reads a footprint that levels off later as more growth (a tip below its base at every step read 1.175 of it); every round is read the new way from its journals' series | |
| `memory.instances` | 1 to 4 engines side by side on a small page: the footprint's slope per added instance | |
| `elements.*` | memory per element, a suite of its own (`tests/perf/elements.json`): see "Memory per element" | |

Rendering and layout are not Crane's (it draws nothing), so no workload times them; the
browsers' footprints include their rendering processes, as running them headless does.

**A cost measurement is a workload here, never a Crane WPT page's message** ([ruling gatefix1-2];
lane perfmove1, GitHub #27, 2026-12-03). Until then 21 pages in tests/wpt/crane/ timed a loop in
the page and put the time in a subtest that asserted nothing: one launch, one sample, no
alternation and no bar. Their measurements are the `storage.*`, `frames.*`, `url.*`, `xhr.*`,
`dom.dialog-modal`, `dom.slot-assignment`, `streams.pipe-to`, `streams.body-pipe-to` and the four cross-window
`timers.*` rows above (pages `storage.html`, `frames.html`, `url.html`, `xhr.html`,
`dialog.html`, `slots.html`, `streams-pipe.html`, `timers-windows.html`), or rows that already measured them
(`timers.set-timeout-batch`, `dom.getter-loop`, `dom.setter-loop`, `dom.create-element`,
`workers.start-stop`); the Crane pages keep their functional assertions only. What measured
testharness.js, the WPT runner or V8 alone (harness-cost, harness-scaling, scale-1k, scale-10k,
encoder-loop-cost, and the harness and pure-JS parts of subtest-cost and throw-cost) was dropped. So was the
blob URL made and revoked (partition1-storage-blob-cost): its launches read 15.0-17.3 ms with each
launch's samples within 2%, and three base-vs-base pairs of one console read 1.008, 0.954 and 1.024,
no level a 3% bar can judge.

### The query rows

`query.*` (lane qbench1, GitHub #548, [ruling qbench1-1]; 88 rows on six pages, `workloads/query-<lookups|kinds|mixes>-<small|large>.html`) time what pages, frameworks and agents ask a document: lookups, the selector kinds through `querySelector`, `querySelectorAll` and `matches`, mixes of selectors, and testing-library-style role, text, label and test-id queries and an ARIA scan. The older `dom.query-selector`, `dom.query-selector-all`, `dom.matches` and `dom.get-elements-by-class` stay as they were.

- **One document, two sizes.** `workloads/query-doc.js` builds the same page in every engine from the card's index alone (no random numbers): sections of cards in columns and rows, each card an article with a header, a body 1 to 8 wrapper divs deep (a list of four items with a leaf and a button each, a form with a label and an input) and a footer; about 60 classes, `data-` and ARIA attributes, ids, names and tab stops. `small` is 100 cards (about 3,100 elements), `large` 1,700 cards (about 53,000 elements). A row's name ends with its size, so the report shows how a kind's cost scales, and the row map (`tools/merge_gate_cost_rows.txt`) can send a `src/dom/**` change only the small rows.
- **Each page declares its rows in its own text** (`perf.add("query.<name>-<size>", queryDoc.row("<name>"))`), because `perf_bench check-suite` reads a page's source for its workload names and does not follow a script it loads.
- **The kinds**: 16 selectors, each one `querySelectorAll` row (`[data-x]`, `[data-x="y"]`, `^=`, `*=`, the `i` flag, `:nth-child(2n+1 of .hot)`, `:nth-of-type`, `:first-child`, `:only-child`, `:is()`, `:where()`, `:not()` with a list, `:has()`, `~`, `+` and a long compound), and five families of them (attribute, structural, logical, relational, compound), each a `querySelector` row (two selectors that match and two that do not: a miss scans the document) and a `matches` row (256 elements spread over the document against the family's four selectors).
- **The mixes** (`qsa-mix`, `qs-mix`, `matches-mix`: 32 different selectors in turn; `qsa-generated`: a selector made per operation, parsed afresh each time) keep a cache of the last selector, or of a few, from carrying a row.
- **Operations per row** are fixed in `query-doc.js`'s `OPS` table, chosen from a first run in Crane and Chrome (2026-12-16, Linux) so that a sample takes Crane about 40 ms (100 at most) and Chrome as long as that allows.
- **The operations are the same in every engine, and so are the results**: a copy of the pages whose rows posted their sums read the same 88 sums in Crane, Chrome, Firefox, Lightpanda and Ladybird. A selector an engine has not shipped is probed in the row's setup and the row is reported unsupported there.

### One timed row per page where rows steer one another

**What changed.** The four `observers.*` rows were one page until lane gatefix2 (queue 75, [ruling gatefix2-5], 2026-11-30). Now each has a page of its own, `workloads/observers-<row>.html`, with the workload's code byte for byte. Each row therefore runs in a fresh process, the rule the retained pages already follow ("Memory per element"). The single `page.observers` row became four `page.observers-<row>` rows.

**Why.** On the shared page, a row's memory read one of two or three levels, decided by how the row before it ended.

V8 15.7 holds a finished incremental marking for its task, up to 50 ms, when its recorded average time-to-task is short (`incremental-marking.cc` `TryInitializeTaskTimeout`). The end of the previous row sets that average. While the marking is held, the 20,000-observer loop's dead observers are allocated black and survive the cycle, and V8's next limits rise (lesson debugging-v8-delays-a-finished-marking-for-its-task-and-a-burst-of-task-reruns-arms-the-delay.md).

The census, on one console of main 24fd5c257 (wpt-results/lanes/gatefix2/census/census-3, 15 launches):
- resize-construct's steady figure read 41.8, 56.0-57.3 or 64.1-64.4 MB;
- intersection-construct's steady figure read 39-41, 70-71 or 79-82 MB, and its peak 49-127 MB;
- the traced console tied every launch's level to "Delaying GC via stack guard" against "Not delaying";
- with V8's marking task off (`--no-incremental-marking-task`), every row read one level.

A page of its own starts each row with the average unset, so V8 never delays. In the split test (census/split-1: 15 launches on each of two consoles), every row's steady and collected figures read one level. The V8 trace was identical in every launch: no delay, and the same scavenge and mark-compact counts.

**The one-time step.** From the first round after the split, the published series shows a step on these rows:
- resize-construct steady about 42 MB (was mostly 56);
- intersection-construct steady about 44 MB (was 39-82), collected about 17 MB;
- mutation-deliver steady about 30 MB, up from 25, because it no longer follows mutation-construct in the same process.

It is the instrument's change, not Crane's. Compare the rows across it only as such.

**Closed by the high-water mark** (queue 81, lane tools3). intersection-construct's peak spread 56.3-68.9 MB across launches whose V8 traces are identical: the 50 ms sampler's phase over a short spike. Measured on one console (macos-3, 2026-11-30, 15 launches a rate, the memory pass's settings; wpt-results/lanes/tools3/probe81/): the sampler read 53.3-58.4 MB at 50 ms, 64.5-66.1 at 5 ms and 64.6-66.6 at 1 ms, while the kernel's high-water mark read 66.6-66.7 MB in every launch of the 50 and 5 ms runs (relative MAD 0.02%). A cost pair now reads the peak from that mark ("How it is measured").

### Crane-only rows

`perf_bench gc-bench` runs gc_bench's rows (`tools/perf_bench/gcbench.zig`, the bodies the lanes'
cost series use) into the journal as kind `gc_bench`: instructions retired, wall time and peak
footprint of one gc_bench process, and from gc_bench's own report the resident bytes per cycle,
the engine heap and the live global handles. The statements have browser equivalents (the table
above); the measurement has none: a full collection forced between batches (`--gc`: what is
retained, not how fast), instructions counted for one process, and the engine adapter's counters.
Those rows stay Crane-only, with their history.

### The dump rows: MCP tools timed as workloads

`dump.*` (lane mdperf1, GitHub #557) time the HTML engine's document dumps as an agent calls
them: Crane's MCP tools `get_page_markdown` and `list_page_links`, over the crane's Streamable HTTP
MCP server, on the load suite's documentation page. No page script can reach a dump, so the page
asks the runner to call the tool for it:

- **An `mcp` page** (`"mcp": true` in `tests/perf/suite.json`, timed pages only) declares its rows
  with `perf.add` as any timed page does. Each run calls `perf.mcp(tool, args, n)`, which posts a
  `mcp` mark. The runner calls the tool `n` times on the page before it answers the mark
  (`tools/perf_bench/runner.zig` `McpLink`, `tools/perf_bench/mcp.zig`: one stateless
  2026-07-28 `tools/call` per HTTP request). So a run's instructions are the tool's: the HTTP
  request, the dump and the JSON answer, plus one `fetch` of the mark per run.
- **Only a Crane build serves the tools.** For a `crane` pin the runner opens the MCP listener on a
  free port (`--mcp-port=<port>`, recorded as `<port>`) and hands the crane a bearer token in
  `CRANE_MCP_TOKEN`. The token is made per launch from the operating system's entropy
  (`Io.randomSecure`), so the crane prints only where it came from, and no log, journal or flag
  line holds it. Every other engine's rows on the page are recorded unsupported, without a launch.
  So is the retired console's.
- **A page tool names its page.** The stateless era has no session and no selected page, so the
  rows pass `pageId: 1`, list_pages' number for the crane's first window. The server's rate limit
  (600 requests a token in 10 s) is far above what the rows ask; a 429 fails the row as
  `RateLimited`.
- **A failed call** fails its row: the record is an error naming the tool, the error and, for the
  tool's own error, the start of its text (`Collector.mcpFailed`), because the instructions it read
  are not the tool's.
- **The page**, `workloads/dump.html`: its setup makes the document `load/docs.html` (113 KB). It
  parses the markup, brings in the head's style sheet and the body under a base URL of the page's
  own directory, and runs `docs.js`, which highlights every code block. That leaves about 7,250
  elements, 5,760 of them spans.
  - `dump.markdown-docs`: get_page_markdown, `full`, 4 calls a run. It reads again the styles the
    first call resolved, as an agent's next read of an unchanged page does.
  - `dump.markdown-docs-restyled`: the same, one call a run, after the root's class `restyled`
    flips. A page rule `.restyled * { outline-offset: 0px }`, which changes nothing a dump reads, makes every element's style read it, so each call resolves
    every style again: the first read after a load or a style change, as `crane --html-dump` makes
    it.
  - `dump.markdown-fit-docs`: `content` (fit mode), whose scoring walks the whole page first.
  - `dump.links-docs`: list_page_links, every link with its accessible name and whether it is
    hidden.
- **What the rows found** (GitHub #557). A dump's reads are style reads, and they cost two things.
  - **Its first read of each element is that element's first resolution.** In a document with no
    animations no style update runs, and the read resolved without the ancestor filter the update
    keeps. Style resolution was 87% of the cold Markdown dump. The filter alone saved little on
    this page (its sheet has few descendant rules per element), and the rest is the cascade
    itself (#599, a style sharing cache).
  - **With every style cached, 40% of a warm call was per-read setup that cannot change during a
    dump:** the active sheets checked again (`ensureActive`), the property registry looked up, and
    the flat-tree lineage rebuilt from the root.
  - The dumps now read through `dom.style.engine.TreeStyleReader`. It resolves with the filter,
    prepares the per-read inputs once, and starts each read below the nearest ancestor it read.

### The reader rows: the accessibility snapshot and innerText

Lane treeread1 (GitHub #597) added two pages of whole-tree readers on the same documentation page,
each row as a warm read of an unchanged page and as the first read after the root's class flips
(`.restyled *`, which every element's style reads, as `dump.markdown-docs-restyled`):

- **`workloads/snapshot.html`**, an `mcp` page: `a11y.snapshot-docs` (4 calls a run) and
  `a11y.snapshot-docs-restyled` (1), Crane's MCP `take_snapshot`: the Accessibility domain's
  `getFullAXTree`, then the nodes Puppeteer keeps, one line each.
- **`workloads/inner-text-docs.html`**: `style.inner-text-docs` (4) and
  `style.inner-text-docs-restyled` (1), `document.body.innerText`.

What they found, measured as instructions of whole launches (`perf stat`, Linux): the accessibility
tree's warm call cost 93-97% of its cold one on every page measured, so its cost was not the
cascade. It read every element's style 61 times on the documentation page and 183 times on a
21,000-element article, and each read checked the active sheets again and walked its lineage from
the root. Two changes:

- **Every walk reads through one `TreeStyleReader`**, opened on the document's style engine for the
  walk's extent (`TreeStyleReader.open`), so a read from code the walk calls - the host's focus and
  inert answers, AccName's hidden checks, a pseudo-element's style - goes through it too: the
  active sheets checked once (445,154 checks to 2 on the documentation page), each read starting
  below the nearest ancestor read, every resolution filtered.
- **AccName's hidden check makes one read** (`displayNoneInFlatTree`): it read the style of every
  ancestor of the node it checked, for every check, two thirds of the article's reads.

Measured (Linux, `perf stat`, 7 launches each, cold / warm, M instructions, base to tip):

| reader | documentation page (7,251 elements) | 40-deep page (2,045) | article (20,978) |
|---|---|---|---|
| `getFullAXTree` | 3,567/3,314 to 1,796/1,587 | 3,633/3,581 to 1,244/1,196 | 38,145/36,771 to 11,272/10,445 |
| `take_snapshot` | 4,763/4,542 to 3,009/2,792 | 4,057/4,000 to 1,669/1,618 | 46,724/40,341 to 17,055/14,019 |
| `innerText` | 328/133 to 256/77 | 120/76 to 60/16 | 551/517 to 249/217 |
| `DOMSnapshot` | 1,087/546 to 848/434 | 780/528 to 539/407 | 3,933/2,304 to 2,463/1,654 |
| `window.find` | 315/120 to 242/64 | 112/70 to 51/10 | 565/469 to 186/178 |

Every answer was the same, base against tip, on the four local pages, and the accessibility tree
also on three live ones (the frame ids, random per process, set aside).

**What take_snapshot pays over the tree** (lane snap2, GitHub #618). The MCP server is a CDP client
of the page, as chrome-devtools-mcp is: it calls `getFullAXTree`, receives the tree as JSON, builds
Puppeteer's AXNode tree and prints the nodes it keeps. Each step's cost was measured by doing that
one step twice in one scratch build (an environment switch, never merged) and differencing the
two-point counts with and without it (warm M instructions a call, 7 launches a point, 5 for the
doubled steps):

| step | 40-deep page | documentation page | article |
|---|---|---|---|
| the call over `getFullAXTree` | 212.6 (23%) | 1,197.3 (43%) | 3,664.0 (24.5%) |
| writing the tree's JSON (inside `getFullAXTree`) | 54.1 | 309.7 | 977.1 |
| carrying it (`SessionLink.send` to `LocalLink.receive`) | a pointer handed on, no copy | | |
| parsing it into `std.json.Value` | 154.0 | 887.0 | 2,776.2 |
| building the AXNode tree | 15.1 | 84.9 | 242.7 |
| keeping and serializing the kept nodes | 21.9 | 116.7 | 345.7 |
| printing the text | 6.2 | 29.7 | 88.0 |

The parse was three quarters of it, 124 instructions a byte: `std.json.Value` copies every string
and builds a hash map for every object, the name `sources` Puppeteer never reads included. The
client now keeps the answer's text (`Client.callText`, the answer known by the id Crane's encoders
write first) and `ax_tree.readAnswer` reads it once with std.json's scanner into the fields
Puppeteer's AXNode reads, every other value skipped and strings left in the text - projection
pushdown, the method of Mison (Li et al., VLDB 2017). take_snapshot, warm: 922.0 to 821.9 M on the
40-deep page, 2,779.6 to 2,207.5 on the documentation page, 14,957.0 to 13,171.3 on the article
(cold 958.7/2,991.9/17,707.9 to 858.9/2,418.8/15,922.1); every snapshot and every `getFullAXTree`
answer byte-identical, base against tip, on nine pages (three live). What is left over the tree on
the documentation page is 625 M: the scanner about 296 M of it (42 instructions a byte; a
structural index that skips the unread values, as simdjson's does, is the next step), the kept
nodes' serializing and printing most of the rest.

**Writing CDP answers, and a document's image maps** (lane snap2 batch 2, GitHub #618, #624).
Every CDP answer and event is written by `json_rpc.Compiled`, an encoder made per type at compile
time - a struct field's `"name":` one literal, punctuation written where it is known, a string copied
in runs between the bytes JSON escapes - where std.json.Stringify paid its punctuation state machine,
a writer call per token and a run-time escape of every field name (114, 102 and 58 M of the 309.7 M
a documentation page's answer cost). Its bytes are Stringify's but for a NaN or an infinity, null as
Chrome's crdtp writes it (GitHub #629); Debug builds write each answer both ways and compare them.
Separately, an `<area>`'s image and an `<img>`'s map were found by walking the document per question,
so a tree whose map came late cost areas times nodes; the document's image maps are now one index at
its tree version (`dom.image_maps`), made by one walk at the first question. getFullAXTree, warm M
instructions (5 launches a point; base 2446b945d): the page with 100 areas after 10,000 paragraphs
5,114.0 to 1,672.0 with the index (the page without areas 1,657.9 on both), then 1,385.6 with the
encoder; 709.4 to 673.4 on the 40-deep page, 1,582.4 to 1,372.3 on the documentation page, 11,292.8
to 9,432.3 on the article (whose maps gain too). take_snapshot: 821.9 to 786.0, 2,207.2 to 1,997.2,
13,171.4 to 11,310.6. Every answer the same bytes on the local pages, base against tip. What is left
over the tree on the documentation page, 625 M, is std.json's scanner for 268 M of it.

**Passing over what take_snapshot never reads** (lane snap2 batch 3, GitHub #618). The answer's reader
now walks its structure (`ax_tree.Reader`): a value Puppeteer's AXNode never reads - the name's sources,
chromeRole, ignoredReasons, parentId, frameId, each AXValue's type - is passed 16 bytes at a time to the
next quote, bracket or backslash, its depth counted and its brackets paired, never tokenized; what is
read is decoded by std.json as before. It is On-demand JSON's skip (Keiser and Lemire, SPE 2024) over
simdjson's structural characters (Langdale and Lemire, VLDB J. 2019), with no index: the answer is read
once. Its contract is On-demand's, written at the reader: a skipped value's structure is checked, its
grammar is not. take_snapshot, warm M instructions (5 launches a point; base 5084c4eef): 787.0 to 750.9
on the 40-deep page, 2,000.9 to 1,794.8 on the documentation page (-10.3%), 11,326.2 to 10,691.4 on the
article; what it pays over getFullAXTree went 112.6 to 76.5, 625.0 to 419.1 and 1,878.0 to 1,243.3. By
branch stacks on the documentation page the scanner's 277 M (next, peekNextTokenType, nextAllocMax,
skipWhitespace) became the reader's 139 M (passValue, passString, key, readAnswer). Every snapshot and
every getFullAXTree answer the same bytes, base against tip, on the local pages.

## Memory per element

What one kept node costs each engine (the user, 2026-11-07: "can we get our nodes even
smaller?", and "yes" to a fair comparison with the browsers). The browsers' published object
sizes - Blink's Element at 80 bytes, Lightpanda's at 74 - leave out the JS wrapper and the side
tables, so they are not a comparison; this measures the whole engine, the same way in each.

- **Its own suite**, `tests/perf/elements.json`: six pages of kind `retained`
  (`tests/perf/memory/elements-*.html`, the cases in `elements.js`), so `suite.json` stays the
  pages every round repeats. One case per page, and each page in a fresh launch: memory one case
  freed stays in its allocators, and a second case in the same process would reuse it and read
  smaller.
- **A case** (`perf.retain(name, { setup(n), create(n) })`, harness.js): `setup` makes everything
  but the nodes - a slot for each in an array, a host element, the markup to parse - and the
  harness holds it to the end, so both readings hold it; then the page asks for a full collection
  where the engine lets it (`TestUtils.gc()` twice in Crane's console, launched with
  `--enable-test-utils` where it takes the switch - GitHub #601; a console from before it has
  TestUtils in every page; `gc()` twice in Chrome,
  launched with `--js-flags=--expose-gc`; Firefox, Safari, Lightpanda and Ladybird let a page ask
  for none),
  idles `settle_ms`, and posts `before`; makes and keeps `count` nodes; collects and idles again,
  and posts `after`. The runner reads the process set's footprint at each mark, as for every row.
- **The cases**, N = 100,000 in every engine: divs kept in a JS array; divs appended to the
  document; divs with two attributes (the same two values on each); text nodes; spans made by
  the fragment parser (innerHTML, the markup one flat string made in setup); and **the control**,
  the same steps with nothing made.
- **The figure** (`report.zig` `elementTable`): per run, (the case's footprint difference - the
  control's median difference) / N; the median over the runs, with the median absolute deviation
  shown where it is 5% or more. Where the engine tells a page its JS heap (Chrome's
  `performance.memory.usedJSHeapSize`, launched with `--enable-precise-memory-info`), the same
  figure for the heap beside it.
- **The journal**: one row of kind `retained` per case and run - `ops` = N, `footprint_start` /
  `footprint_end` the two readings, `wall_ms` the one sample of making them, counters `forced_gc`
  (1 when both readings followed a collection the page asked for), `settle_ms`, and
  `js_heap_before` / `js_heap_after` where reported. The report keeps these rows out of every
  other section: the headline, the round tables, the progress and the drift controls are the
  suite's alone.

```bash
zig-out/bin/perf_bench run --suite=tests/perf/elements.json --root=tests/perf --out=<dir> --round=<n> \
  --runs=5 --pin=crane.pin --pin=crane_fast.pin --pin=chrome.pin --pin=firefox.pin --pin=safari.pin \
  --pin=lightpanda.pin --pin=ladybird.pin --stop-file=<STOP>
```

## How it is measured

- `perf_bench run` serves `tests/perf/` on 127.0.0.1 with cross-origin isolation (COOP
  same-origin, COEP require-corp): `crossOriginIsolated` holds in every engine that has it, so
  `performance.now()` is at its finest resolution (HTML "coarsen time").
- **A launch shows its engine nothing of its role** (lane perfmove1, GitHub #27, 2026-12-03; runner.zig
  `launchNames`). The token in the page's URL (`?perf=<token>`) and the profile directory are the pin's
  index (`e00`, `e01`, ... - one length for every pin), and a Crane build is started through
  `<profile root>/bin/e<NN>/crane` (a retired console's `.../repl`), a link to its own directory - the
  binary's file name kept - so its argv[0] and working directory are
  one length whether the console sits in `tip-<sha>` or `main-<sha>`. The engine's name stays in the
  journal, the logs (`logs/<engine>.<page>.<run>.log`) and every report. Until then the token was
  `<engine>.<page>.<run>`, so a base's document URL (`crane_base`) was 5 bytes longer than its tip's
  (`crane`), and rows whose cost moves with the document URL read a gap no code made: a base-vs-base
  pair of one console (two copies) read `dom.dialog-modal` 1.045 and `url.anchor-search-get` 1.242 with
  the launches apart, and the same with the copies swapped; the same pages with their URL set to one
  length read 0.993 and 1.004 (lane perfmove1's
  A/As aa-7396e9891 and aa2-swapped-7396e9891, its diag-url-length run, and aa3-81e10aab5 after the fix,
  1.003 and 0.992). Every engine's token changed length with it (`crane` was 5 bytes,
  `chrome` 6, `crane_base` 10; each is now 3), so the first round after the change may step on rows that
  are sensitive to the document URL; compare those rows across it only as such.
- Each launch is a fresh process with a fresh profile. For run r the engines go in the order
  given rotated by r, page by page: no engine always first, last, or after the same other.
- The page reports with `POST /__perf/mark` (loaded, begin, end, step, error, done). On each mark
  the runner reads the engine's **process set** - the launched process and its descendants, and
  for Safari the WebKit processes launchd starts, by name - through `proc_pid_rusage`: CPU (user
  + system), instructions retired, cycles, `phys_footprint` (Activity Monitor's Memory: each page
  counted once) and resident size. It answers only after reading, so the page is idle while it is read.
  (On Linux the same set is read from `/proc`, and its instructions and cycles from the launch's own
  inherited counters: "perf_bench on Linux".)
- A timed row's CPU, instructions and cycles are the set's between its begin and end marks - its
  cycles over its CPU time are the clock it ran at, which the report gives in the time cell's
  title, so that a time that moved with the clock and not the code shows (GitHub #76); its memory,
  the footprints at both, the most a 50 ms sampler saw between them, and its **steady** footprint:
  after the workload's teardown, with the page left alone `--settle-ms` (500 ms by default), at
  its `settled` mark - what the workload left behind. Each timed page also gets its own row,
  `page.<file>`: its footprint from its load mark to its done mark (after the settle time) and the
  launch's peak. The report compares the steady footprint, and shows the peak beside it.
  The footprints at the begin and end marks are single readings of whatever the page is in the
  middle of, and no figure is taken from them alone.
- **The kernel's own high-water mark** is recorded beside the sampled peak on macOS
  (`footprint_peak_hw`; [ruling tools3-2], lane tools3, queue 81): the runner starts each process's
  phys_footprint interval again at a workload's begin mark (libproc's `proc_reset_footprint_interval`,
  found at run time; XNU's `proc_rlimit_control(pid, RLIMIT_FOOTPRINT_INTERVAL, FOOTPRINT_INTERVAL_RESET)`,
  allowed for a process of the caller's uid) and reads `ri_interval_max_phys_footprint` (RUSAGE_INFO_V4) at its
  end mark: the most the footprint reached over the workload, every transient spike between two samples
  included. A page's own row takes `ri_lifetime_max_phys_footprint`, the launch's. The figure is summed over
  the set's processes - exact for Crane's one process, an upper bound for a multi-process browser - and absent
  where the host keeps none (Linux; a macOS without the call). The 50 ms sampler reads a short spike at a
  random phase: `observers.intersection-construct` alone on its page read peaks of 56.3-68.9 MB with an
  identical V8 trace in every launch (lane gatefix2's split test). `perf_bench run --sample-ms=<n>` sets the
  sampler's period (50 by default). **A cost pair's peak is this mark** where the records carry it
  (`perf_bench cost`, which says so in its memory pass's header): the probe above read it within 0.2% on
  `observers.intersection-construct`, where the sampler spread 9%, and the sampler sat 6.6% under it on
  `dom.build-tree` and 5.1% under it on `page.attributes`. The figure is never below a footprint the runner
  read itself (the interval starts just after the begin mark's reading, and a workload that only frees after
  it reads a mark 0.2-0.6% under that reading: `dom.getter-loop`). The published rounds keep the sampler's
  peak beside every browser's. A 1 ms sampler moved no time row of `workloads/tree.html` or
  `workloads/attributes.html` beyond 1% (7 launches each), and is not needed. On the worker rows the end mark is answered
  while the workers the sample just terminated are still ending on their own threads (measured
  2026-11-15: 1 to 4 of them alive at every end mark and gone 1 to 5 ms later, the footprint then
  the settled mark's), and the last step of a chain reads wherever the collector's sawtooth is. A
  pair's memory is judged on the steady footprint and the peak.
- **A page that goes idle gives the allocator's free memory back** (lane idle1, 2026-11-16;
  `src/browser/memory_release.zig`): once a window's event loop has had nothing to run for 200 ms
  it starts a release of the system allocator's free memory on a detached thread - once per idle
  stretch, and for the whole process not again until 20 times the release's duration has passed,
  at least 5 seconds, whatever the release returned (WebKit's two numbers; its third, 30 seconds
  after a release that returned under 1 MiB, was dropped on 2026-11-16 - the user's decision,
  lane ev2).
  The settle time is 500 ms, so a `settled` mark reads after the release where the hold-off let
  one start. On Linux (glibc `malloc_trim(0)`) that lowers the rows that follow a large free:
  linux-1, the tip against main ca7726f6964, 7 launches a side - settled resident memory x0.943
  over 51 rows with no row above x0.995 (`streams.transform-chain` and `streams.blob-stream` 517
  -> 366 MB; the `dom.*` attribute rows 92.6 -> 81.9 MB; the page peaks x0.955 to x0.995), time
  x0.985 over 50 rows with no row outside the base's own spread. The first three streams rows stay
  near 510 MB, with the 30-second case or without it (linux-1, 2026-11-17, the streams page, 7
  launches a side, main b411b15afb5 against the 5-second rule: `streams.reader` 502.3 -> 509.1 MB,
  `streams.enqueue-read` 519.5 -> 520.7, `streams.pipe-through-decoder` 520.7 -> 521.8,
  `streams.blob-stream` 374.2 -> 372.1; time x0.992). On both sides the release that lowers the
  page comes at `streams.transform-chain`'s mark or the next one - that row reads one of two
  levels, about 376 or 520 MB, in both consoles (main: 4 launches of 7 on the low level; the
  5-second rule: 3 of 7) - so the page's first release returns at least 1 MiB and the 5-second
  floor, not the 30-second case, is what the first rows end inside. On macOS nothing is
  returned: since macOS 26 the system
  allocator ignores `malloc_zone_pressure_relief`, the one public call (macos-1.local, 27.0.1: time
  x0.999, footprint x1.004 on the default pass and x0.992 with `MallocLargeCache=0`; three
  `events.*` rows read 1.5 MB higher on the default pass in every launch and the same, 31 MB,
  with the ring off - the reclaim ring's phase, not bytes held). A row timed while a release
  runs does not wait for it; an allocation from the arena glibc is trimming at that moment does.
- Chrome: `--headless=new` with puppeteer's quiet-profile flags; Firefox: `--headless` with a
  profile whose `user.js` turns off first-run pages, telemetry and updates; Lightpanda: `serve`,
  then CDP (browser context, target, flat session, `Page.navigate`); Safari: `safaridriver`, a
  WebDriver session, Navigate To, and a Safari of the launch's own - the runner refuses a launch
  while a Safari runs and, when the launch ends, ends the automation Safari it started by exact
  pid (safaridriver leaves it running after Delete Session on Safari 27.2: in round 0's first
  window every launch reused one Safari, whose app, Networking and GPU processes were outside
  the set); Ladybird: the official Alpha's bundled `WebDriver --headless --listen-address 127.0.0.1
  --port <port> --profile-path <profile>`, a WebDriver session (`browserName: "ladybird"`) and
  Navigate To, with a fresh profile whose `config/Settings.json` disables `backgroundNetworking`,
  `contentBlockerSubscriptionUpdates`, `updateChecks` and `crashReportSending` (`"never"`). Every
  Ladybird process (`Ladybird`, `Hub`, `WebContent`, `RequestServer`, `Compositor`, `ProcessReaper`,
  and any on-demand helper such as `ImageDecoder`) is a descendant of `WebDriver`, so `proc_pid_rusage`
  (`phys_footprint`) sums the entire tree automatically (7 processes per single instance, 28 for
  `memory.instances`), and `Delete Session` exits the browser tree cleanly; Crane: `crane <url>
  --proxy=direct --remote-debugging-port=off --mcp-port=off` (GitHub #549: neither default listener -
  no client talks to a timed page), its stdin /dev/null, ended by SIGTERM, on which it shuts down
  cleanly - in the pressure pass of a lane's cost pair `crane <url> --proxy=direct
  --remote-debugging-port=<port> --mcp-port=off` ("The collected reading follows the critical
  memory-pressure notice") - started in its build's own directory: the binary restores the snapshot
  built into it (GitHub #211; a console from before read the snapshot file beside its executable),
  and nothing it reads by a relative path is another build's
  (docs/lessons/testing-a-runner-finds-its-snapshot-from-its-working-directory.md); `perf_bench
  check` refuses a build whose launch says it started without its snapshot. A pin whose binary is
  named `repl` - a console frozen before #549: an earlier round's drift control, the day before's
  console in the first round after the change, an instrument step's base - keeps the command line it
  was timed with ([ruling norepl1-1] Q4): `repl <url> --proxy=direct --timeout=900000`, its stdin
  held open (the page stays live) and closed at the end (the console exits as on Ctrl+D), and
  `--remote-debugging-port=<port>` appended in the pressure pass (`engines.zig` `craneBinaryOf`).
  Every row records the flags exactly (`engines.zig`).
- The harness's own costs are their own rows: `overhead.empty` (per sample) and
  `startup.idle-page` (launch to first load). No other row includes a launcher's time.

Check benchmark noise before explaining a difference: the same binary against itself first
(docs/lessons/testing-check-benchmark-noise-with-identical-binaries.md). The report prints each
cell's spread (the runs' relative median absolute deviation) when it is 5% or more.

## The CPU target

`build.zig` calls `b.standardTargetOptions(.{})`, which has no default: without `-Dcpu`, a build
is compiled for the CPU of the host that builds it. The pool's hosts differ (macos-1.local is an
M4 Pro, `apple_m4` to Zig; macos-3 an M2, `apple_a15`), and two builds of one source for two CPUs
are two code layouts: on 2026-11-06 a console of lane perf2's tip built on macos-3 was 12.6% slower
on `dom.getter-loop` than the same tip built on macos-1.local, with the same instructions retired
(docs/lessons/testing-a-frozen-console-is-one-builds-layout.md). Round 0's Crane was built that
way, natively on macos-1.local. So, since round 1:

- **Every Crane build a round times is built with `-Dcpu=apple_m1`**, in one build session on the
  timing host (the SDK and linker differ between hosts too).
- **The build records its target.** A release build's `zig-out/bin/crane.modes` (a retired
  console's `repl.modes`) is its build
  identity in the pin's own `key=value` lines (`tests/wpt_runner/build_mode.zig`,
  `writeModesFile`): `optimize=` its modes and `target_cpu=` the CPU its code is for, as `-Dcpu`
  spells it - the model, then `+feature` / `-feature` for each feature added to or removed from
  the model's own, and ` (native)` when no `-Dcpu` was given. It is the CPU Zig resolved, not the
  model asked for: `std.zig.system.resolveTargetQuery` drops `fuse_aes` from every Apple Silicon
  model (a workaround for ziglang/zig#37215), so `-Dcpu=apple_m1` records
  `target_cpu=apple_m1-fuse_aes`, and round 0's native build on macos-1.local was
  `apple_m4-fuse_aes (native)`. A window checks the model and that it is not native, never an
  exact string, and `perf_bench` holds the builds it compares to one target string.
- **The pin and every journal row carry it** (`target_cpu`): a `crane`, `crane_fast` or
  `crane_base` pin without one is refused (`PinMissingBuildIdentity`), and so is a set of pins
  whose Crane builds name different targets (`PinWrongTarget`). The drift control
  (`crane_control`, below) is exempt: it is an earlier round's binary, as that round built it.
- **The page names it**: the subtitle, the engines table and the method say which CPU Crane is
  built for.

## Running it

On the measuring host, from a checkout with the engines pinned:

```bash
zig build perf-bench -j2                     # zig-out/bin/perf_bench (std only; seconds)
zig build crane-release -j2 -Dcpu=apple_m1      # Crane's release build (+ zig-out/bin/crane.modes)
grep -qE '^target_cpu=apple_m1([+-][a-z0-9_]+)*$' zig-out/bin/crane.modes  # the model it is for, never native
# copy zig-out/bin/{crane,crane.modes} to <safe>/ before the next build replaces them (the snapshot
# is inside crane; a console from before GitHub #211 also needed the snapshot file beside it)
zig build crane-release -j2 -Dwpt-runner-release-fast -Dcpu=apple_m1 # the ReleaseFast column; copy the same to <fast>/

# Crane's pins (the browsers' pins are written by their setup scripts on the host); `optimize`
# and `target_cpu` are the build's own crane.modes lines. For the ReleaseFast build:
# name=crane_fast, <fast>/. `v8` is the LINKED archive's version - the directory -Dv8 selects,
# jsengines/v8/15.7.112.43-icu/include/v8-version.h (jsengines/v8/include is still 13.1.203's and is
# linked by nothing) - checked in the binary's own bytes before the pin is written:
LC_ALL=C grep -a -q -F 15.7.112.43 <safe>/crane
cat > crane.pin <<PIN
name=crane
version=$(git rev-parse --short=11 HEAD)
commit=$(git rev-parse --short=11 HEAD)
build=release: -Dwpt-runner-release -Dcpu=apple_m1 (ReleaseSafe everywhere, C .trap, libc malloc)
$(cat <safe>/crane.modes)
v8=15.7.112.43 static
binary=<safe>/crane
sha256=$(shasum -a 256 <safe>/crane | cut -d' ' -f1)
PIN

zig-out/bin/perf_bench check --suite=tests/perf/suite.json --root=tests/perf --pin=crane.pin --pin=chrome.pin ...
zig-out/bin/perf_bench run --suite=tests/perf/suite.json --root=tests/perf --out=<dir> \
  --round=0 --runs=5 --pin=crane.pin --pin=crane_fast.pin --pin=chrome.pin --pin=firefox.pin \
  --pin=safari.pin --pin=lightpanda.pin --pin=ladybird.pin --stop-file=<STOP>
zig-out/bin/perf_bench gc-bench --gc-bench=zig-out/bin/gc_bench --pin=crane.pin --out=<dir2> --round=0 --runs=5
zig-out/bin/perf_bench validate <dir>/journal.jsonl <dir2>/journal.jsonl
zig-out/bin/perf_bench report --journals=<journals> --out=<gh-pages>/performance
```

`--only=<text>` runs only the pages or workloads whose name contains it; `--iterations`,
`--warmup` and `--warmup-ms` change the samples and the warm-up before them (the journal
records what ran). A STOP file ends the run between
launches. `perf_bench serve --root=tests/perf` serves the pages alone, to open one by hand.

The `.pin` files are `key=value` lines: `name`, `version`, `build`, `binary`, `sha256`; Crane's
also `commit`, `optimize`, `target_cpu`, `v8`; Safari's and Ladybird's `webdriver`
(`/usr/bin/safaridriver` and `Ladybird.app/Contents/MacOS/WebDriver`).
`check` and `run` refuse a binary whose SHA-256 is not its pin's, a Crane pin whose `optimize` is
not its engine's modes as `build_mode.zig` `describe` writes them (`crane`: root ReleaseSafe ...;
`crane_fast`: root ReleaseFast ...) - the correctness runner, or one build under the other's name,
is never timed - and Crane builds of different CPU targets ("The CPU target").

## The journal

`journal.jsonl`: one JSON line per (engine, version, workload, run). `tools/perf_bench/journal.zig`
IS the format (`Record`), read strictly (an unknown or missing field is an error) and pinned by
its tests byte for byte; `perf_bench validate` reads journals the same way. The fields:

| Field | |
|---|---|
| `format` | `crane-perf/1` |
| `round`, `time` | the perf round (0: the baseline), and the launch's UTC time |
| `host` | name, OS, arch, CPU, cores, memory |
| `engine` | name (`crane`, `crane_fast`, `crane_base`, `crane_control`, `chrome`, `firefox`, `safari`, `lightpanda`, `ladybird`), version, build; Crane's commit, optimize modes, CPU target (`target_cpu`, absent from round 0's rows) and V8; the binary, its SHA-256, the launch flags |
| `page`, `workload`, `kind`, `run` | what ran: `timed`, `chain`, `idle`, `startup`, `instances`, `gc_bench`, `retained` |
| `status`, `message` | `ok`, `error`, `timeout`, `crash` or `unsupported`, and why |
| `ops`, `wall_ms` | operations per sample and each sample's time (a chain: each step's load) |
| `warmup` | a timed row's warm-up: the floor the run asked for (`min_runs`, `min_ms`) and what the page ran (`runs`, `ms`); absent from rows written before 2026-12-02 ("What each workload measures") |
| `cpu_ms`, `instructions`, `cycles` | the process set's between the workload's marks; instructions and cycles where the host counts them (macOS per process, kernel work included; Linux per launch, user space only, since 2026-12-10 and where `kernel.perf_event_paranoid` is 2 or less - "perf_bench on Linux"; absent elsewhere, and `cycles` from rows written before 2026-12-02) |
| `memory` | footprint at start and end, peak, steady (`footprint_settled`), resident at end, processes |
| `series` | a chain's footprint per step; instances' total with 1..k running |
| `counters` | figures beyond the common ones: gc_bench rows' (Crane only), retained rows' collection, idle time and JS heap; on Linux a timed row's `main_thread_instructions` (the launched process's main thread alone; the rest of `instructions` is its other threads' and processes') |
| `launch_ms` | launch to the page's load mark |

Journals are kept by round, outside git (`wpt-results/perf/rounds/<round>/...`, two levels below
`wpt-results/` so the WPT progress report never reads them as WPT journals).

## Re-measuring an engine

When one engine's rows of a round turn out wrong (round 0: Safari's process set), that engine
runs again in a second window, alternating with Crane ReleaseSafe as a **drift control**. The
round is then window 1's rows without that engine's, plus window 2's rows of it; window 2's
Crane rows never join the round's, they are compared with them:

```bash
grep -v '"engine":{"name":"safari"' <w1>/pages.jsonl > <round>/pages.jsonl   # a line's engine object starts with its name
grep '"engine":{"name":"safari"' <w2>/journal.jsonl > <round>/safari.jsonl
grep '"engine":{"name":"crane"' <w2>/journal.jsonl > <control>/crane.jsonl
zig-out/bin/perf_bench report --journals=<round> --control=<control> --remeasured=safari --out=<gh-pages>/performance
```

`report` prints the drift and the page gets a "Re-measured" section: the control's time and
memory over the round's (geometric means, and each workload's ratio), **within noise** when both
means are within 5% of 100%, with the workloads outside their own band (10%, or three times the
runs' spread) counted. A control that is not within noise means the host moved between the
windows: the re-measured rows are not comparable with the round's, and are not published.

## Re-measuring Crane: Crane-only windows

**The user's rule (2026-11-06): re-measuring /performance/ runs ONLY Crane** (ReleaseSafe, and
ReleaseFast where the round has it). Chrome, Firefox, Safari, Lightpanda and Ladybird keep their
last rows. A browser runs again only when it updates, and then only that browser.

A Crane-only window alternates the new Crane (`crane`, the tip) with the frozen previous Crane as
its base (`crane_base`: round 0's is macos-1.local `~/crane-work/perf0-bins/crane-9b0f1b1f382/`).
The base is an engine of its own: the same release build's modes (a pin whose `optimize` is not
ReleaseSafe's is refused), its own column in the round's tables, and its own commit in every row.
It runs in the run order like any other engine. `run` and `check` refuse a set of pins with:
- two pins for one engine;
- a `crane_base` without a `crane`;
- a `crane_base` of the same commit as another Crane pin, which would compare nothing.

```bash
# crane_base.pin: crane.pin's keys for the frozen base, with name=crane_base
zig-out/bin/perf_bench run --suite=tests/perf/suite.json --root=tests/perf --out=<dir> \
  --round=<n> --runs=7 --pin=crane.pin --pin=crane_base.pin --stop-file=<STOP>
zig-out/bin/perf_bench report --journals=<dir> --out=<scratch>
```

`report` prints the comparison and the page gets a "Crane against its base" section. Per
workload both ran it gives the tip's figure over the base's for time, steady memory and peak
memory. Each ratio has a noise band: 10%, or three times the runs' spread where that is wider
(memory never under 10%). A workload with any ratio outside its band has moved, and every one
that moved is listed. Two geometric means, time and steady memory, are taken over the headline's
workloads. A row whose runs read in two memory levels - two tight groups of launches at least 3%
apart, each of two runs or more (on macOS the system allocator gives freed pages back in steps, so
`dom.event-ctor` and the rows after it read 143.5 MB in some launches and 162.5 MB in the others
with the same bytes allocated) - keeps the median of all runs as its figure, shows both levels
with their counts beside it on a Crane build's rows ("two levels: 143.5 MB x3 / 162.5 MB x7"; a
browser's row gets no such note), and is compared level
against level where one Crane build is checked against another - the tip against its base here,
and a drift control against the round it repeats: low with low and high with high, their
geometric mean judged against the band, and a side with one level set against the level of the
other it is within 3% of (at neither, the figures' ratio; the counts beside each figure show such
a row: read it with care, a side that truly moved by the whole gap looks the same). The two
levels `fetch.loopback-gzip` read until 2026-11-16 had another cause, an under-count: V8's
default in-sandbox allocator gives free 1 MiB chunks up with `MADV_FREE_REUSABLE` and hands them
out again without `MADV_FREE_REUSE`, and macOS leaves such pages out of the footprint though they
are written again (lane mem2: 100-103 MB in 14 launches of 20 and 139-141 MB in 6; lesson
testing-two-footprint-levels-with-equal-dirty-bytes-are-one-level-undercounted.md). Crane now has
its own in-sandbox allocator (lane ab1, `src/runtime/engines/v8/sandbox_allocator.zig`), which
recommits the pages a block uses before it hands them out, so the footprint is the process's
dirty pages less about 1 MB in every launch. **The rows read after many ArrayBuffers were freed
rose with that merge, and the rise is the reading, not memory** (macos-1.local, 20 launches a side,
the tip against main 4d4cedb50d9; MB, median, with libmalloc's deferred reclamation off in
brackets): `fetch.loopback-gzip` 105.1 -> 145.4 (78.7 -> 119.7), its peak the same;
`fetch.loopback-br` steady 130.5 -> 131.7 (101.6 -> 103.2) and peak 131.9 -> 157.0 (101.7 ->
131.0); `fetch.loopback-stream` steady 97.5 -> 99.1 (78.7 -> 80.3) and peak 101.7 -> 135.1 (84.2
-> 108.8). With every in-sandbox allocation logged, the two allocators hold the same for the
same live bytes: dirty pages less live in-sandbox bytes 79.9-82.8 MiB on the tip and 79.3-81.7
on main, four launches each. What these rows hold at their mark is garbage V8 has not freed yet,
and how much is left differs from launch to launch on either allocator - on the gzip row 36 to
39 of its 1 MiB bodies and none to 41 of the stream row's 176 KiB pieces, 36 to 46 MiB - so the
gzip row's launches spread over about 10 MB (113-122 with the reclamation off) and
`fetch.loopback-stream` reads about 80 MB in 15 launches of 20 and about 122 in the other 5:
two states of the collector, both counted, not one level under-read (lesson
testing-footprint-levels-of-uncollected-garbage-hold-different-live-sets.md). A round measured
before that merge is low on these rows by what was reused, up to about 42 MB. Every published ratio - Crane against a browser,
ReleaseFast against ReleaseSafe, a round against the first - stays the medians'. Before the tip's rows are set beside the browsers' last ones, the base must be within
noise of its own earlier rows: compare the window's `crane_base` rows with the earlier round's
Crane rows as the drift control above does, with both geometric means within 5% of 100%.

**The browsers' rows stand; the drift control decides whether Crane's may stand beside them.** A
Crane-only round has no browser rows of its own: each browser's rows are its latest earlier
round's (`report.zig` `Model.standing`; a Crane build's rows never stand for a later round), and
the page says so where it shows them. Before the new Crane rows are set beside them, the host must
be shown not to have moved since: the window also runs **the binary the earlier round measured as
`crane`, unchanged**, as engine `crane_control` (its pin is that round's, renamed). The report
finds that round by the control's SHA-256, compares the control's rows with that round's Crane
rows (`controlDrift`, `driftBetween`: page workloads only, never gc_bench's), and prints a "Drift
control" section. `perf_bench report` refuses to write a round whose browsers' rows are carried
when it has no such control, or when the control is not within noise (both geometric means within
5% of 100%). Where the window also has a base of the control's commit built for the fixed target
(round 1: round 0's source for `apple_m1`), the base over the control is what the CPU target alone
did (`targetAlone`): the drift control section shows it per workload, and the Progress section
says it in one footnote sentence (`targetChanges`) - a methodology control, never a point of
Crane's progress.

```bash
# round 1: the tip and ReleaseFast for apple_m1, round 0's source for apple_m1, round 0's binary
zig-out/bin/perf_bench run --suite=tests/perf/suite.json --root=tests/perf --out=<dir> --round=1 --runs=7 \
  --pin=crane.pin --pin=crane_fast.pin --pin=crane_base.pin --pin=crane_control.pin --stop-file=<STOP>
zig-out/bin/perf_bench report --journals=<round 0's journals + <dir>> --out=<scratch>
```

**A micro row is one build's layout.** A sub-microsecond row can swing by about 15% between two
builds of the same source, with instructions retired equal within 0.5%: code placement. Builds on
different pool hosts also differ in code, because each targets its host's CPU. On 2026-11-06,
dom.getter-loop was +12.6% for a tip console built on macos-3 and -0.6% for the same tip built on
macos-1.local; main built on macos-3 was +0.6%
(docs/lessons/testing-a-frozen-console-is-one-builds-layout.md). So:
- every console of a timed comparison comes from ONE build environment, with the one pinned `-Dcpu`
  the published rounds use ("The CPU target"): built on the host that times it, or built on a sibling
  with the same toolchain and copied there byte for byte ("Built once per machine type", below);
- a surprising micro-row change is first re-checked with a second build, both sides rebuilt on the
  timing host, and with instructions retired (page minus a 0-iteration control) - only a change
  that survives both is chased.

### Built once per machine type

**The user's approval** (2026-12-13, "yes", to main's proposal of build-once-and-copy in place of a
central network drive; lane build435, GitHub #435, [rulings build435-1..5]): a change's release
console, WPT runners and perf_bench are built ONCE per machine type - on one Linux server, on one Mac
- and copied byte for byte to the siblings that time or run them.

**Why a copy stands for a build.** The rule "built on the host that times it" came from lane perf2's
case (lesson testing-a-frozen-console-is-one-builds-layout.md): its tip was built natively on macos-3
(M2, Xcode's SDK 27.0, ld-27037.1), its base natively on macos-1.local (M4 Pro, the 27.2 Command Line
Tools, ld-27106.1), and dom.getter-loop read +12.6% at equal instructions. What made the two layouts
differ was the CPU target (fixed since: `-Dcpu=apple_m1`, `-Dcpu=baseline`, native refused) and the
toolchain. Where the bytes were timed made no difference. A copy is the same bytes, so:
- **a pair is one build environment**: BUILD_INFO's `toolchain=<16 hex>` (`perf_bench toolchain`,
  tools/perf_bench/toolchain.zig) is the SHA-256 of Zig's version and executable, the target Zig
  resolves on the build host (`zig env`'s `.target`: the OS version a native build is for, the glibc),
  the V8 archive root's tree digest, and on macOS the SDK and ld64 versions. `pairProblem` takes two
  consoles from two hosts when both name the same `toolchain=`, and refuses two toolchains on one host
  or two; a console without `toolchain=` pairs only with its own host's, as before;
- **a copy is timed where it was copied**: `consoleHostProblem` takes a console built on X on host Y
  when its BUILD_INFO names `copied_to=Y` and a `toolchain=`, and `checkConsole` hashes every file
  against SHA256SUMS on Y before anything runs; a copy without `toolchain=` (a freeze from before) is
  refused;
- **the harness is portable too**: perf_bench rides in every console dir, and build.zig built it for
  the build graph's host - macos-2's was apple_m5 code that macos-1.local's apple_m4 lacks (lesson
  workflow-a-host-target-tool-in-a-frozen-dir-binds-the-dir-to-its-build-hosts-cpu.md). Since this
  lane it takes the build's target, and BUILD_INFO's `tools_cpu=` says which CPU it is for.

On 2026-12-13 macos-1.local and macos-2 had one toolchain (macOS 27.2.1, the Command Line Tools' SDK 27.2,
ld-27106.1, one Zig and one V8 by sha256) and macos-3 another (macOS 27.0.1, Xcode's SDK 27.0,
ld-27037.1); linux-1 and linux-2 had one (Ubuntu 26.04.1, glibc 2.43, one Zig, one V8, one CPU).
Measured (lane build435, wpt-results/lanes/build435/proof/): two hosts' builds of one commit in one
mirror path are ONE program but not one file. linux-2's and linux-1's builds of 28dbce22e
(`-Dcpu=baseline`) differ in whole-file sha256 for repl, wpt_runner and perf_bench, while every section
with the alloc flag and the program headers are byte-identical (repl and wpt_runner 28 of 28, perf_bench
25 of 25); what differs is never loaded: the debug sections, and .symtab/.strtab holding the same strings
in another order. Two macos-1.local builds of one console source read the same on Mach-O: every section
byte-identical, the load commands identical but LC_UUID, the load-time data in __LINKEDIT (rebase, bind,
weak and lazy bind, export, function starts, data in code) identical; the symbol table the same set, and
only the debug map's N_OSO entries (each object file's cache path and mtime) and the code signature differ
([ruling build435-9]; lesson testing-two-hosts-builds-of-one-commit-match-in-loaded-bytes-not-in-sha256.md).
So a rebuild on the sibling is the same program, and only a copy is the same file.

**The freeze** (every console freeze: a lane's, costbase.sh's, daily-cost.sh's): BUILD_INFO names
`host=` and `built_on=` (the build host's LocalHostName, or `hostname -s`), `commit=`, `v8=`, and the
line `perf_bench toolchain --v8-dir=jsengines/v8/<the root the build links>` prints (`toolchain=
zig_sha= v8_files= target= sdk= ld= v8_root= tools_cpu=`). SHA256SUMS never lists BUILD_INFO: a copy
appends to it.

**The copy**: `tmp/remote/crane-pool.sh copy <mirror> <frozen dir> <host>[,<host>...] [--from <host>]
[--replace]`, or `crane-remote.sh --copy=<dir> --copy-to=<hosts>` after a job that exits 0. Host to
host through the source's ssh, into `<dir>.tmp` on each destination: SHA256SUMS are checked there;
when BUILD_INFO names `toolchain=`, the dir's own perf_bench runs `toolchain` there and must give the
same fingerprint (the copy is then what a build there makes); a line `copied_to=<host> from=<host>
copied_at=<UTC> sha256=ok toolchain_here=<fingerprint>` is appended to BUILD_INFO; the dir moves into
place. Refused: another OS; no SHA256SUMS, sums that do not hold at the source, or sums that list
BUILD_INFO; a native or unsaid CPU target (crane.modes or a retired console's repl.modes, or BUILD_INFO's `target_cpu=` for a runner's
dir); a perf_bench not built for the portable model (`tools_cpu=`) to a host with another CPU; a
destination closed for a timed window; another dir of the same name there (`--replace` overwrites it).
Its dry self-test is a section of `crane-pool.sh selftest`.

**A change that touches no console byte: `--same-console`** ([ruling build435-7]). A diff that changes
only the harness - tools/perf_bench, or how build.zig builds perf_bench - leaves the console's bytes as
they were, and `perf_bench window` refuses such a pair ("the tip and the base are one binary: the pair
compares nothing"). With `--same-console` a two-commit pair whose console bytes are one runs: every file
either SHA256SUMS lists, perf_bench aside, must be listed by both with one sha256 (the crane, crane.modes,
a snapshot; whole files), the commits must differ (one commit is `--same-commit`'s pair), and the host
and toolchain rules hold. The tip's perf_bench drives both sides, so the window measures the harness;
WINDOW says `same_console=1`. A lane uses it only when its identity lines show the console bytes one:
the tip's and the base's crane, crane.modes and snapshot built in one mirror on one host, their sha256
quoted - which happens only when the diff leaves build.zig alone (the tip's compile is then a cache hit of
the base's). An edit to build.zig recompiles everything, and the two consoles are one program but never
one file (lesson testing-two-hosts-builds-of-one-commit-match-in-loaded-bytes-not-in-sha256.md); such a
lane ([ruling build435-11]) times two `--same-commit` A/As instead - the tip's harness over two copies of
the tip console, the base's harness over two copies of the base console - proves the consoles one program
by their loaded bytes, and compares each row's instructions across the two windows, with a `cost-base`
ruling for the first window's base. An instrument change also runs the base's harness over the same
bytes and compares each row's instructions under the two harnesses.

**Where to build**:
- Linux: linux-2 builds (linux-1 takes no lane builds); the tip console and the A/B runners go to
  linux-1 by `crane-pool.sh copy` (or `--copy-to=linux-1`), never rebuilt there. The cost store:
  `costbase.sh ensure linux-1` copies linux-2's.
- macOS: the tip console is built ONCE, on macos-1.local or macos-2 (one toolchain), and copied to the other
  when the memory window goes there. macos-2's cost store is the daily run's freeze; macos-1.local's is a
  copy of it (`costbase.sh ensure macos-1.local`, once the daily freeze names `toolchain=`; until then it
  is built there). A macos-3 build pairs only with a macos-3 build.
- The release smoke stays a job that builds the console as published and runs it (merge_gate reads
  that job's log); a freeze in the same job is the one that is copied.

**Before** (the 30 newest lanes' evidence and the cost stores' build logs, 194 crane-remote jobs, 12-10 10:56
AM to 12-13 8:47 PM ET): Linux already built each change once - linux-2 builds, linux-1 takes copies - with 0
same-tree builds on two Linux hosts and 3 rebuilds in another linux-2 mirror (74 build-min). The duplicates were
the Macs': 9 jobs rebuilt a tree's console on another Mac (428 build-min, 387 min of slot wait) and 4 in another
mirror of one Mac (148 min) - macos-1.local's cost store built again after macos-2's, base consoles rebuilt per lane,
pairs built on both Macs. A Mac release console with perf_bench took 22-43 min (median 32.5) and waited for a
slot a median 10 min (mean 43, worst 223 on macos-2); a Linux one 13-30 min (median 18).

**After** (lane build435's proof, 12-13/14): a copy replaces each of those rebuilds. linux-2 to linux-1 moved a
335 MB console dir in 65 s (the servers talk over Wi-Fi, about 5.5 MB/s), its SHA256SUMS and toolchain checked on
linux-1; macos-1.local to macos-2 moved a 118 MB console in 23 s, its toolchain fingerprint (fdd3fac971c07e6b) the same
on both Macs. Against a 13-43 minute build and its slot wait, the 13 Mac rebuilds of the before figure (576 build-
min, 404 min of wait) become about 13 copies of under half a minute each where the two Macs share a toolchain.

## A lane's cost pair

**The 3% memory bar in full** (Moved here from AGENTS.md on 2026-11-27 so that file stays under the 24 KB cap some agent harnesses put on rules files; AGENTS.md keeps the one-line rule.)

**The 3% memory bar reads what Crane holds** (the user, 2026-11-15): a cost pair's memory rows are judged on the steady figure and the peak - never the end mark, which can catch workers still tearing down - and on a second, memory-only pass with macOS malloc's deferred-reclamation ring off on BOTH sides (`MallocLargeCache=0`), because with the ring on the same bytes read in two levels ~20 MB apart by chance, and with ONE malloc magazine on both sides (`MallocMaxMagazines=1`, the user, 2026-11-23: "add it"), because per-CPU magazines leave freed small-zone pages in levels that differ by build layout, not by what Crane holds. Time and instructions stay on the default pass; published figures are unchanged. A memory row over 3% may be CLEARED (the user, 2026-11-17) when (a) both sides reached a common level and each level's tip/base ratio is within 3%, or (b) the collected figure (read in the pressure pass, `perf_bench run --pressure`: after a forced full collection, the critical memory-pressure notice sent over CDP, and a second settle - [ruling perf-2] and [ruling mempress1-3], "The collected reading follows the critical memory-pressure notice" below) is within 3% — or, when both sides' collected launches form two modes (the user, 2026-11-25), each shared mode's tip/base ratio is within 3% - in both cases with every launch's value printed; `perf_bench cost` applies the rule. The collected figure never replaces steady + peak.

A lane that changes how an object is built, a hot path or what Crane holds measures its cost as a
**pair**: its tip (`crane`) against the main it is based on (`crane_base`), both consoles built in
the lane's own mirror on the timing host, alternating in one window. The bar is 3% (AGENTS.md,
"The 3% memory bar reads what Crane holds"). The pair is two passes of `perf_bench run`, and one
command reads them:

```bash
# the default pass: time, CPU, instructions; steady and peak memory; the warm-up's floor in time
# (--warmup-ms, 200 by default)
perf_bench run --suite=tests/perf/suite.json --root=tests/perf --out=<D> --round=<n> --runs=7 \
  --pin=crane.pin --pin=crane_base.pin
# the memory pass: memory only, the allocator's deferred-reclamation ring off and ONE malloc magazine
# on BOTH sides (MallocMaxMagazines=1: the user, 2026-11-23), and ALWAYS --collected: each timed
# workload's footprint read once more after a full collection; a --collected pass asks for the
# warm-up of runs alone, warmup_ms=0 ([ruling netthread1-13])
MallocLargeCache=0 MallocMaxMagazines=1 perf_bench run --suite=... --root=tests/perf --out=<M> --round=<n> --runs=9 \
  --pin=crane.pin --pin=crane_base.pin --collected
# the pressure pass, where rule (b) is needed ([ruling mempress1-3]): the same, with Crane's consoles
# in their remote-debugging mode and the critical memory-pressure notice after each collection
MallocLargeCache=0 MallocMaxMagazines=1 perf_bench run --suite=... --root=tests/perf --out=<P> --round=<n> --runs=9 \
  --pin=crane.pin --pin=crane_base.pin --pressure [--only=<page>,<page>]
perf_bench cost --default=<D> --memory=<M> [--pressure=<P>] [--bar=1.03]
```

**A lane runs the pair with `perf_bench window`** (lane tool1, 2026-11-24), the one committed
window runner (`tools/perf_bench/window.zig`); the per-lane `costwin.sh` copies are retired. It
is the tip console's own `perf_bench`, queued as a timed window from the lane's mirror:

```bash
crane-pool.sh queue macos-1.local <mirror> cost --est <min> \
  '<bins>/tip-<sha>/perf_bench window --tip=<bins>/tip-<sha> --tip-commit=<sha> \
     --base=<bins>/main-<sha> --base-commit=<sha> --out=<bins>/costpair-<sha> \
     --tree-head=<mirror>/tmp/<lane>.tree.head --stop-file=<bins>/STOP-macos-1.local'
```

Each console dir is a frozen release build (crane, crane.modes - a dir frozen before GitHub #549 holds
the retired console's repl and repl.modes, and is read and launched as it was timed; and, for a console
from before GitHub #211, the snapshot file it reads beside itself - SHA256SUMS over them, and BUILD_INFO
naming its commit and `v8=<version>`). A pair is two builds of one program: the retired console against
the crane is refused, except at one commit with `--same-commit`, where it is the change of program's own
window and the log says INSTRUMENT STEP ("The change of program"). Before anything is measured the
window refuses, with exit 2 and the reason: an `--out` that exists (an earlier run's records
would be read as this window's; `--out-exists=move-aside` renames it with a stamp), a console
that does not match its SHA256SUMS, is not the ReleaseSafe release build for `apple_m1`, or
whose BUILD_INFO does not name the commit given or the host that times it (`host=`, written by
`scutil --get LocalHostName`: a timed console is built on its timing host, and a pair's two consoles
on one host - lane chat3cal1, 2026-12-02 - or, since lane build435, a byte copy whose BUILD_INFO names
`copied_to=` this host and `toolchain=`, and a pair from two hosts that name one `toolchain=`: "Built
once per machine type"), two sides that are one binary or one commit
(`--same-commit` allows that pair: a base-vs-base pair, one commit against itself, whose rows are
the pair's own noise - lane gatefix2, 2026-11-29; two commits under the flag are refused), a mirror whose
`tree.head` is not the tip (`--tree-differs=<reason>` measures anyway and prints the reason; keep the
file in the mirror's `tmp/`: crane-remote's sync runs `rsync --delete` and excludes only `tmp/` and a
few build directories, so a `.<lane>/tree.head` beside the source is deleted by the next job on that
mirror - lane survey1, 2026-12-10), a
host outside the timing hosts, macos-1.local and macos-2.local, named by the Mac's LocalHostName
(`--any-host`: a mechanism run, never a figure), and a `perf_bench
check` that fails (an engine with no result for its page, or a Crane console that says it started
without its snapshot). It writes the pins itself, then runs D (the default pass, `--runs=7`), M (the
memory pass: `MallocLargeCache=0 MallocMaxMagazines=1`, `--collected`, `--memory-runs=9`) and C
(`perf_bench cost`), each pass after a quiet-host gate - and, before C, P (the pressure pass) for
just the pages whose memory-pass figures are over the bar and not cleared by rule (a), when there
are any ("The collected reading follows the critical memory-pressure notice"); `--steps` naming P
runs a full one where it is named. `--steps=M,C` gives the memory verdict alone, time and
instructions not judged. After each pass it counts the journal's
records against runs x workloads x consoles, one per engine, workload and run, and prints the
count on the pass's END line. A pass that is not whole, or that `perf_bench run` ended early, gets
no verdict. Every START and END line has its time from the clock in 12-hour US Eastern. Exit: 0
within the bar, 1 over it, 2 an input check, 3 a STOP file, 4 a pass incomplete, 5 the host never
went quiet; `crane-pool.sh queue-wait` returns it. `--dry-run` makes every check, including the
check launches, and keeps nothing.

**Lanes waiting with one base share one window** ([ruling tools3-1], lane tools3, 2026-11-30; queue
102). macos-1.local runs one cost window at a time, and every pair window measures main's console again: on
2026-11-30 flakes4, icon2 and netthread1 each measured main 0d3ce3b39 in a window of its own. A cost window
queued with `--share` is grouped with the other `--share` cost windows waiting on the host that its tip's
perf_bench joins, at most four tips, and ONE window measures the base console once beside every member's tip:

```bash
crane-pool.sh queue macos-1.local <mirror> cost --share --est <min> \
  '<bins>/tip-<sha>/perf_bench window --tip=<bins>/tip-<sha> --tip-commit=<sha> \
     --base=<bins>/main-<sha> --base-commit=<sha> --out=<bins>/costpair-<sha> \
     --tree-head=<mirror>/tmp/<lane>.tree.head --stop-file=<bins>/STOP-macos-1.local'
```

- **Who joins.** When the head's drain is quiet, the keeper (tmp/remote/crane-wq.sh) asks the head's
  perf_bench, `perf_bench window --group-plan=<file>`, about each waiting `--share` cost window in queue order
  (its `--after` satisfied). A member joins with the head's base commit, steps, runs, round, suite and
  `--only`; a tip console that passes the window's checks and is no other member's; a mirror whose
  `tree.head` is its tip; and the head's **instrument** - the SHA-256 of its mirror's `tests/perf/**` and
  `tools/perf_bench/*.zig`, because the head's pages and the head's perf_bench measure every tip. A member that
  does not join stays queued in its place, and the event line says why. A `--share` command is one plain
  `<absolute path>/perf_bench window ...` (no quotes, variables, `~`, globs or chained commands): perf_bench
  reads its words, never a shell. The base console is the head's own build of the base commit.
- **The order.** One `perf_bench run` per pass holds the base (`crane_base`) and every tip (each a `crane` pin
  of its own binary: `--shared`) in the balanced order (`--order=balanced`, runner.zig `Order`): run r of page
  p takes row (r + p) mod R of a Williams design, so over R runs every console is in every position equally
  often and runs right after every other console equally often. A rotation keeps its cycle - with three
  consoles the third always runs right after the second unless it is first - and one lane's heavy tip would
  then precede the same other lane's tip in nearly every launch. For two consoles the balanced order is the
  rotation itself. Each member keeps a pair window's launch counts (7 + 9).
- **The pressure pass** runs on demand once for the group: over the pages any member's memory figures need,
  by the base and the members that need it.
- **What each member gets.** Its own `--out` holds exactly a pair window's files: `WINDOW` (`tip=`, `base=`,
  `only=` and the rest, plus `shared=`, `members=` and `member=`), `window.log` ending with ITS `WINDOW END ...
  exit N` line, `cost-tip-vs-base.txt` (plain `perf_bench cost` over its own journals), and
  `default/ memory/ [pressure/] journal.jsonl`: the base's records and its tip's, byte for byte, the journal a
  pair window of its tip writes. merge_gate reads it as it reads a pair's. Its `EXIT` holds its own exit code,
  which the keeper gives its `done` record and `crane-pool.sh queue-wait` returns. The group's own out
  (`<head>-bins/costgroup-<jid>`) holds the whole journals.
- **The verdicts are a pair's.** The base's launches are common to every member, so one base launch far off
  its level can put several members over the bar at once: the group log says so ("is over the bar for k of N
  members") for a row over in two members or more. Each verdict is still exactly the pair rule. On the cost base
  of the day every lane of that day reads against ONE base build: that line and the daily run are the two flags
  for a layout accident in it ("The cost base of the day", below).
- **Time.** A shared window of N tips takes about (N + 1) / 2 times a pair window, against N pair windows and
  N drains.
- **The proof** ([ruling tools3-1], [ruling tools3-7]; macos-1.local, 2026-12-01, wpt-results/lanes/tools3/proof/,
  scoring-f598cee2b.txt with its pre-registered bars). One release console was copied into three files: base
  bvb0, members bvb1 and bvb2, `--same-commit`, the whole suite, 7 + 9 launches, 89 minutes. Every pair read
  within the bar: bvb1/bvb0, bvb2/bvb0, and bvb1/bvb2 from the same journals. Each launch's figure over its
  row's median showed no order effect: by position 0.9998 / 1.0009 / 1.0012 (time) and 1.0010 / 0.9989 /
  0.9995 (steady), and by the console before it within 0.1%. Against W1 (gatefix2's base-vs-base, ONE file
  against itself), the base pairs' memory spread was wider: steady mean |r-1| .0041 against .0012. A CONTROL
  then ran: a plain pair window of two of those files, at the same counts. It read steady .0043 (p90 .0090)
  and peak .0029 (.0050), as wide as the shared window's base pairs (steady .0041, p90 .0080; peak .0035,
  .0060), and wider on time (.0113 against .0074-.0091). So the shared window adds no noise beyond a pair's.
  **A base-vs-base reference for the bar is two files of one commit, never one file against itself**, which
  read narrower than any real pair can.

**Bimodal collected launches are judged mode against mode** (the user, 2026-11-25, lane tool1): when
the collected launches of both sides form two modes — split at the widest gap, the gap at least 3%
of the lower mode's median, 2+ launches in each mode, and the gap wider than the lower mode's span
(the upper mode may be wide: retained allocator pages) — rule (b) judges mode against mode, as rule
(a) does for steady and peak: each shared mode's tip / base ratio within the bar clears. Steady and
peak grouping for rule (a) is unchanged. Nine launches put the raw median of a bimodal collected
figure on either mode by chance: cs1's `observers.resize-construct` read 1.033 peak and 1.059
collected at 9 launches a side (19.3-20.4 MB in 7 launches and 24.7-31.8 MB in 11, on both sides),
which clears at 9 launches mode against mode (low 19.3/20.4 = 0.946, high 27.5/27.4 = 1.004) and
read 1.009 and 0.980 at 15. A memory figure over the bar that rule (b) still does not clear (for
example, sides sharing no collected mode, or a wide single spread) is measured again before it goes
to a ruling (the integrator, 2026-11-24): the memory pass alone, 15 launches a side, on that row's
page - `perf_bench window ... --steps=M,C --memory-runs=15 --only=<page>` with a fresh `--out`.

**A broken console fails fast** (perf1-guard, 2026-11-24: on 2026-11-23 a release console whose
every script threw made every workload of two windows time out, for 7 h and for 5 h). `perf_bench
check` launches `workloads/overhead.html` once in every pinned engine and fails, naming the
engine and printing its output's last lines, when one gives no result within
`--check-timeout-s` (60 s). `perf_bench run` stops when `--max-timeouts` launches of one engine
in a row (3; 0: never) end in a timeout or a crash: its `STOPPED:` line names the engine, the
timeouts and crashes, and the last launch, and it exits 4. A STOP file ending it early exits 3.

**The memory pass is always run with `--collected`** (the integrator, 2026-11-17), so that
clearing (b) below is available for every row: a row whose launches form no two tight groups -
one stray launch far above a level is enough (lane impls8's window: one launch at 67.7 MB above a
level of 62 to 63 MB) - cannot be cleared by its levels, and without a collected figure it goes
to a ruling for nothing. In such a pass each row starts from a heap the row before it had
collected, so its steady and peak figures are the row's own, without what earlier rows left
uncollected; they are a pair's figures, compared only within the pass.

**The rule `cost` applies** (AGENTS.md, "The 3% memory bar reads what Crane holds"; the user,
2026-11-15, 2026-11-17 and 2026-11-25):

- time and instructions, on the default pass: a row is over when the tip's median over the base's
  is above the bar and the two sides' launches do not overlap - and **rule (a) applies to time
  and instructions too** ([ruling tools2-6], lane tools2, GitHub #82): when the launches of both
  sides together form two levels (the steady figure's grouping: two groups at least 3% apart, 2+
  launches in each, each tighter than half the gap) and the sides share one, the row is read
  level against level. A level both sides reached that reads above the bar, with that level's
  launches apart, is OVER - a real change the two-level medians can hide; a row above the bar
  whose every shared level reads within it is CLEARED (a), printed whole in a section of its own
  (`TIME AND INSTRUCTIONS ABOVE THE BAR, CLEARED BY (a) LEVEL AGAINST LEVEL`). Sides that share
  no level are read by the plain rule, every launch printed;
- memory, on the steady figure and the peak of the **memory pass** - the medians of all its
  launches - and only there: the default pass's memory figures are printed for information (the
  ring is on, so the same bytes read in two levels by chance) and never fail the verdict. A
  figure above the bar is **cleared**, with every launch's value printed, when
  (a) both sides reached a common level and each such level's tip / base ratio is within the bar,
  or (b) the row's collected figure is within the bar — or, when the collected launches of both
  sides form two modes (split at the widest gap, at least 3% of the lower mode's median, 2+
  launches in each mode, and the gap wider than the lower mode's span; the upper mode may be wide),
  both sides reached a shared mode and each shared mode's tip / base ratio is within the bar. A
  figure neither clears is over;
- the collected figure never replaces steady and peak: it is read only to clear a row they put
  above the bar.

`cost` prints the geometric means, every row above the bar with each launch's value on both sides
and its verdict (`CLEARED (a)`, `CLEARED (b)` or `OVER THE BAR`, with why), and a table of all
rows (`!` above the bar and not cleared, `c` above it and cleared - a memory-pass figure by (a) or
(b), a time or instruction figure level against level - `i` a default-pass memory figure above
the bar, for information, `*` the sides' launches apart, `L` two levels); under a row marked `L`,
one line per leveled figure (`time`, `instr`, `steady`, `peak`, `collected`) gives each level's
figure, each side's launches on it and the tip / base ratio on it (`-` where one side never
reached it), so a bimodal row's two levels are reported separately (lane cost1, 2026-11-29). Its
last line is the pair's verdict, and it exits 1 when a row is over the bar and not cleared.
Without a memory pass it says that memory was not judged.

**Why time and instructions are read level against level** (lane tools2, 2026-12-02, GitHub #82;
wpt-results/lanes/tools2/item2/). A row's instructions and its median sample can read one of two
levels per launch, the same build against itself, so a pair marked the row `!` by chance (macos-2's
smalls3 pair: blob.slice instructions 1.082, the tip on the high level in 4 launches of 7 and the
base in none) and could put it OVER whenever one side's lower level sat a hair above the
other's. Measured on one release console of main 3047b4ab2 against a copy of itself (macos-1.local,
9 launches a side, the warm-up floor in force):
- blob.slice instructions 2763-2813 M (8 launches) | 3119-3140 M (10), its median sample 9.1-9.75
  | 11.25-11.9 ms; in 16 of 18 launches the level follows the warm-up's run count (13 runs read
  high; 12 or 15 low), which the 200 ms floor makes 12 or 13 by chance;
- the time levels are a median's: every launch, on either level, holds two ~20 ms main-thread
  stalls in its 10 samples and the same wall total (129-136 ms); on the low level each stall falls
  inside one sample, on the high one it spans two, and four inflated samples move the median;
- CPU minus the samples' wall time is 3-5 ms on the low level and 20-22 ms on the high one;
- not a different V8 collection: a `--trace-gc` console (12 launches of the page, 12 of blob.slice
  alone, marks calibrated against a forced collection) shows the same collections in the samples
  on both levels - three incremental mark-compacts 60 ms apart, about 1 ms of pause each, and two
  or three scavenges.

**What the stalls and the instruction levels are** (lane stalls1, 2026-12-02, GitHub #90;
wpt-results/lanes/stalls1/: macos-1.local, a release console of main 1dd1cb284 and an uncommitted
probe of the same tree that stamps V8's collections and Crane's finalizer drains, per-thread CPU
read through libproc every ~1.5 ms, the begin and end POSTs stamped in a scratch copy of the
harness). Both are Crane's own work on the main thread, not V8's and not another thread's:
- each stall is a V8 collection (a scavenge of 2.4 ms, or a mark-compact of about 1 ms) followed at
  once by the agent's drain of the finalizers it queued for its dead wrappers (v8_wrapper.cpp
  `runQueuedFinalizers`, at the next binding exit into script): 65,400 dead Blobs in 12.6-13.3 ms
  after each scavenge, 14,000-31,000 in 2.7-6.1 ms after each mark-compact, about 195 ns each - 35
  to 38 ms of the samples' 131. The main thread is running throughout, its user CPU the stall's
  length; `--trace-gc` shows none of it because it is not a collection's pause;
- the instruction levels are that drain too, landing between the marks but outside the samples:
  on the high level a 12-16 ms drain runs inside the begin mark's POST, after perf_bench has read
  the mark, so the CPU and instructions count it and no sample does. At a fixed warm-up (12, 13 or
  15 runs, `--warmup-ms=0`, 18 launches) and in 7 launches of the default pass, the high level is
  exactly the launches with that drain. Off the main thread there are only V8's DefaultWorker
  threads, 5-10 ms between the marks on either level. So CPU minus wall is work outside the samples,
  on whichever thread: tools2's reading of it as work on other threads, and of a
  `--single-threaded-gc` console's 58 ms the same way, did not hold (lesson
  debugging-cpu-minus-wall-is-not-off-main-cpu-when-a-mark-lands-mid-work.md).

Rows that read two levels in A/A windows (the same build on both sides; lane tools2's scan of
macos-2's aa2-d186db350, macos-1.local's control-f598cee2b and the window above): blob.slice
(instructions, time), blob.filereader-memory (instructions), blob.structured-clone (time),
blob.text-memory (instructions), streams.enqueue-read (instructions),
streams.pipe-through-decoder (time), fetch.loopback-br (instructions) and
timers.set-timeout-batch (time). In lane stalls1's probe the finalizer drain is the mechanism of
blob.slice, blob.structured-clone and streams.pipe-through-decoder (a drain inside the begin POST
in some launches) and runs inside the samples of the other blob rows; fetch.loopback-br and
timers.set-timeout-batch run no drain at all (the first's work outside the main thread is the
network thread's, 24 ms of a 32 ms window), so their levels have another cause. No published
figure changes: the rule changes only a pair's verdict and table. A change large enough to widen both sides' groups past half the gap between
the levels leaves no two levels to read, and the plain rule decides it, as before.

**Since lane finpace1 the drain is sliced** (GitHub #90; docs/engine-protocol.md "Deferred
teardown"; v8_wrapper.cpp "The finalizers' slices"):
- a binding's return into script runs at most 500 us of finalizers, then none until 0.25 ms of
  script has passed (0.5 ms until lane finpile1, ruling finpile1-2);
- a pump between tasks runs at most 5 ms;
- the first safe point after a collection runs every record an earlier collection queued (the
  bound).

So the published medians of these rows no longer skip the drains: every sample pays its share.
Lane finpace1's window (macos-2, 2026-12-02; main f2216275b against the tip, both with probes; 5
launches, memory pass of 3) measured blob.slice at main / at the tip:
- median 7.75 / 9.69 ms;
- worst finalizer pause inside the samples 11.2 / 5.0 ms (a forced finish);
- steady 58.7 / 55.8 MB, peak 70.4 / 92.0 MB: one batch of dead Blobs is held longer, the trade
  the user accepted (2026-12-02).

The other rows:
- blob.structured-clone: pause 4.5 / 0.7 ms;
- fetch.response-text: pause 3.8 / 0.65 ms;
- 300,000 Events dropped in one script: 700 drains over 1 ms in 5 launches at main, none at the
  tip, peak unchanged.

Pauses of 2-2.6 ms left in async rows (blob.filereader-memory, fetch.data-url-text,
timers.message-channel) are slices between tasks, at most 5 ms by design.

**streams.enqueue-read's forced finish** (lane finpile1, GitHub #98; wpt-results/lanes/finpile1/):
one mark-compact finds about 570,000 dead ReadableStreams, controllers and readers that
streams.reader left, while enqueue-read runs. Its async loop reaches depth zero about 46,000
times a page, so the depth-zero slices did run, but:
- the binding exits inside the underlying source's pull() callback could only judge the records
  "made before this callback": a native frame below might hold them;
- at half the time (0.5 ms gap) the depth-zero slices alone drained 60-70% before the next
  collection queued anything;
- the bound then finished the rest at once: 160,000-242,000 records, 35-54 ms (macos-3, 3 launches).
Two changes (rulings finpile1-1, finpile1-2):
- a record a collection queued before the agent last passed a depth-zero safe point is CLEARED
  and runs at callback exits too (v8_wrapper.cpp `IsolateData::cleared_epoch`);
- the gap is 0.25 ms.
With both, the pile drains before the next collection in 3 launches of 3 (worst pause 1.06 ms,
the first slice after the pile's collection), and the peaks are unchanged level for level.
Measure such rows with no per-record census in the path: lane finpile1's first probe
classified every record where the slices run and read the finish at 74-87 ms instead of
35-54.

**The two readings that clear a row, and why a median needs them** (lane tl2, 2026-11-17). The
rows of the streams, attributes, page-growth and fetch pages sit on two memory levels: a median of
3 or 9 launches flips between them, and two consoles can sit on different levels with disjoint
ranges in either direction (lane wb1: +3.3% on one pair of trees, -3.3% on the next, the same
lane diff). With the ring off, what is left of a level is garbage waiting for a collection at the
settle mark - whether V8 started a marking task in the idle half second, whether a full
collection landed inside the page - and a build can prefer one level while it holds the same
bytes on each.

- **The levels of both sides together.** The two sides run the same page on the same host in
  alternation, so a level belongs to the page. `cost` looks for two levels in the launches of both
  sides at once (two groups at least 3% apart, two launches or more in each, each closer together
  than half the gap between them), puts each launch on the low or the high one, and prints the tip
  over the base **per
  level both sides reached**, each side's count on each level, and the chance of shares that far
  apart from one coin (Fisher's exact test, two-sided). A side with 8 launches low and 1 high, a
  pass of 3 launches, and a side that sits on one level are all read this way; the report's own
  levels need two groups on one side and miss each of them. A figure above the bar whose every
  shared level reads within it is a median that changed level: clearing (a).
- **Sides that share no level.** Every launch of the tip on one level and every launch of the
  base on the other is the row the steady figure cannot settle: the tip holds more (or less), or
  each build prefers a level. `cost` says so, whichever side is the higher - a row reading 0.967
  today is the row that reads 1.033 on the next pair.
- **The collected figure** (`--collected`, `memory.footprint_collected`). After a workload's
  `settled` mark the page asks for a full collection (`TestUtils.gc()` twice, as the retained
  pages do; the console launched with `--enable-test-utils` for it), stays idle for the settle time again and posts a `collected` mark. The footprint
  there is what the workload keeps once its garbage is gone, so the collector's schedule cannot
  choose it. A collected pass's page runs at another pace (each row starts from a collected heap),
  so its steady and peak figures are a pair's, compared only within the pass, and its times are not
  read. No published round is run with `--collected`: without `collect=1` in its URL the harness
  does what it always did. Rule (b) reads this figure from the pressure pass (below), after the
  critical memory-pressure notice as well.

**What the figures are worth, measured** (macos-1.local, 2026-11-17, main 4aa01442561: ONE console
as both sides of the pair, so every row's true ratio is 1.000; the attributes and streams pages,
9 launches a side, the ring off):

- the steady figure of a plain memory pass read 1.000 to 1.016 over the 15 rows: the five rows
  after `streams.reader` read 265-267, 270-272 or 276-281 MB by launch, one side had more launches
  on the middle group, and its medians read 1.015 to 1.017 for no difference at all; three
  attributes rows read 55.6 or 61.5 MB (4 launches and 5 on each side) and their medians 1.010;
- the collected figure read 0.998 to 1.002 over the same 15 rows. On the attributes page it is one
  level (42.5-43.0 MB in all 18 launches). On the streams page it is 81.2-82.7 MB in 13 launches of
  18 and 92-97 MB in the other 5 (2 of one side, 3 of the other), the same launches on every row
  after `streams.reader`: a collection frees the garbage, not the pages the heap's largest size
  left in the allocator, which macOS does not take back. So the collected figure is not one level
  everywhere; its median holds while fewer than half the launches are in that tail;
- a real pair read by the command (lane impls8's cost window, 7 launches a side): the attributes
  rows 1.116 by the rule on the ring-off pass; levels of both sides together 55.5 and 62.8 MB, the
  tip 3 low and 4 high, the base 5 low and 2 high (the chance of those shares from one coin 0.59),
  level against level 1.004 and 0.995. By the rule that window has 8 figures above the bar on its
  memory pass: 6 cleared by (a), and 2 peaks not cleared, where one launch of the tip at 67.7 MB
  sits far above the high level and the launches no longer form two groups (it had no collected
  pass to clear them by (b)); its 8 figures above the bar on the default pass, the `events` rows
  at 1.033 to 1.038, are for information and read 1.011 with the ring off.

The user's ruling on these figures (2026-11-17) is the rule above: steady and peak stay the bar,
and either reading may clear a row.

### The cost base of the day

**The user's approval** (2026-12-10 9:45 AM ET, "yes", to main's proposal "let every cost pair compare against
today's main instead of its own merge base, so up to 4 lanes share one window"; lane costbase1, [rulings
costbase1-1, costbase1-2]). Shared windows almost never formed: from 2026-11-30 to 2026-12-10, 90 `--share`
requests made 1 group (2 tips; `costbase.sh count`), because lanes rarely share a merge base, so each cost window
measured its own copy of main, and each lane built that copy's console. On 2026-12-10, main 9e612343f was built
four times on macos-2 (the daily run and three lanes); one lane queued `--share` 2 minutes after another's window
on that base had started, and a third queued without `--share` a minute before the second's started.

**What it is.** One main commit a day, pinned:
- its release build is frozen ONCE per cost host, in a store - `~/crane-costbase/<sha10>/console/` (crane,
  crane.modes - repl and repl.modes for a main from before GitHub #549's batch 3b -, perf_bench, SHA256SUMS,
  BUILD_INFO naming `host=` and `commit=`) and `FROZEN` (how and when) - and
  is never rebuilt by a lane;
- the WPT A/B base is frozen at the same commit (`abbase.sh freeze`), so a lane merges one commit for both.

The pin is its events line in `tmp/plans/held-files.md` - `cost base of the day <sha10> (main <sha40>), pinned
by <who> ...` - and the last such line is the current pin. Nothing else records it.

**Who pins** (`tmp/remote/costbase.sh`, uncommitted pool tooling like `abbase.sh`):
- every day, with the daily run of main: `daily-cost.sh` clones its freeze into macos-2's store (APFS clonefile on
  the same host: the same bytes, never a console copied in from another host) and names it in
  `~/crane-costbase/DAILY`. The Mac's LaunchAgent `com.crane.costbase` runs `costbase.sh pin --daily` at 4:45
  and 7:00 AM ET: it pins that commit when it is not the pin already, freezes the A/B base at it and writes the
  one events line naming both. A failure, or no daily console by 7:00 AM ET, is an ALERT line: it never pins
  silently, and the pin stays where it was;
- when main asks: `costbase.sh pin <sha>` does the same for any commit on main, building macos-2's console in the
  mirror `costbase-c3` when the daily run has none;
- a stale pin (main has moved on and lanes need a later base) is main's call, never automatic.

**The stores.** macos-2's console is the daily run's own build (or a `costbase-c3` build). macos-1.local's is built
when the first lane needs it, once, under a lock (`costbase.sh ensure macos-1.local`), in the mirror `costbase-c`.
Each store mirror is pinned to its host for good. A store is built as lanes freeze consoles (`zig build
crane-release perf-bench -Dwpt-runner-release -Dcpu=apple_m1`; for a main whose perf_bench times the
retired console, `repl-exe` in place of `crane-release`: "The change of program"), on its timing host, and refuses to freeze anywhere
else. `costbase.sh gc --keep=3` deletes older stores, never the pin, never one a queued or running window
names, and never on a host closed for a timed window.

**What a lane runs.**

```bash
tmp/remote/costbase.sh check <worktree>  # USE, ALREADY or OWN BASE, and why
git -C <worktree> merge --no-edit <pin>  # USE: at the start of the gate round, so the gates,
                                         # the A/B and the pair share one tree
tmp/remote/costbase.sh host              # the cost host: one where a --share window on the pin
                                         # waits (macos-2 first), else crane-pool.sh cost-host
tmp/remote/costbase.sh ensure <host>     # only when that host has no store yet, beside the tip's freeze
tmp/remote/costbase.sh words <host>      # --base=<store console> --base-commit=<sha10>
crane-pool.sh queue <host> <mirror> cost --share --est <min> --note '...' \
  '<bins>/tip-<sha>/perf_bench window --tip=<bins>/tip-<sha> --tip-commit=<sha> \
     --base=/Users/bcardarella/crane-costbase/<sha10>/console --base-commit=<sha10> --out=... \
     --tree-head=... --stop-file=...'
```

The lane freezes only its tip console, on that host, as before.

`check` says USE only when main's changes since the pin touch none of the lane's files. A later merge of main
then changes only files the lane does not touch, so merge_gate's MAIN-ONLY rule lets every piece of evidence
stand: the lane still merges once and gates once. When main changed one of the lane's files after the pin, or
the lane's merge base is newer than the pin, the answer is OWN BASE.

**A lane cut from a newer main** (OWN BASE) pairs against its own merge base, as before. It builds that base's
console on the cost host and still queues `--share`, so it groups with any lane on that same base. It never waits
for the next pin. Its READY line names how far its base is past the pin, so main can re-pin.

**How grouping happens** is unchanged ("Lanes waiting with one base share one window", above). The keeper's
`--group-plan` joins waiting `--share` windows that match the head on these points:
- base commit, steps, runs, round, suite and `--only`;
- instrument.

With the pin, the lanes' base commits match, and the store's console is the base arm: up to four tips, one arm
each, interleaved, with a verdict per lane. A lane whose targeted `--only` differs from the head's still runs
alone.

**What merge_gate checks** ([rulings costbase1-1, -2]). A cost window's base must be one of these:
- the merge base, with main, of the tip that window timed (WINDOW `tip=`: the run's own tree, not the lane's
  current tip - lesson workflow-a-checks-reference-comes-from-the-tree-the-run-had-not-the-tip-it-stands-for.md);
- a commit that differs from that merge base only in docs;
- the base named by main's `cost-base` ruling (`<id>\tcost-base\t<the window's tip>\t<its base>\t<why the pair
  stands on that base>`). This is a kind of its own: `cost-waived` says no pair was needed, `cost-base` that this
  pair stands on another base.

Why the gate checks it: `--group-plan` compares base commits by name, and a mirror carries no `.git`. So a lane
that named the pin without merging it would be grouped, and only merge_gate can see the difference. Before the
check, merge_gate accepted any base on main. A replay of the 110 windows kept in `wpt-results/lanes/` found:
- 92 whose base was the merge base of their tip;
- 2 whose base differed from it only in docs;
- 10 real pairs on an older base, 1 to 14 merges behind, passed unchecked;
- 6 not ancestors of their tip at all: A/A and proof windows.

The OK line names the cost base of the day when held-files announced the base, and how many first-parent merges
main moved before the tip's merge base. A day's pair that a later merge of main voided (main changed a file the
lane changes) is refused, naming the day's base and the two ways on: main's `evidence-stands` ruling for that
file, or a new pair.

**The cut-over is 12:00 PM ET 2026-12-10** (`cost_base_check_from` in tools/merge_gate.zig, the new merge_gate's
install, [ruling costbase1-2]). merge_gate compares it with the window's own `WINDOW END h:mm AM ET
YYYY-MM-DD` stamp in `window.log`, never a file's mtime; WINDOW itself records no time. A window that ended
before the cut-over is read as before, and its OK line says "before the cost-base check". A window whose END
line has no date cannot show it came first, so it is checked.

**The one change to what a pair reads: one base build for the day's lanes.** Two builds of one commit are two
binaries. The three builds of 9e612343f still on macos-2 on 2026-12-10 had three different `repl` hashes, so each
lane's base console was a layout of its own (lesson testing-a-frozen-console-is-one-builds-layout.md). With the
pin, every lane of the day reads against the SAME build, so a layout accident in that build is shared by the
day's lanes instead of drawn per lane. Main accepted that risk ([ruling costbase1-1]). Two things flag it:
- the group log's "is over the bar for k of N members" line, for a row that several members read over at once;
- the daily full run of main, which times the daily pin's own console as its tip against the previous day's: a
  row that moves there with no merge touching it points at the build, not the change. A pin main made by hand
  is built in `costbase-c3` and has no such run.

### Targeted and adaptive pairs, Linux cost hosts, and the daily run of main

**The user's decision** (2026-12-09 7:41 AM ET, "go" on the combined plan; lane costfast1, [ruling
costfast1-1]): a lane's cost check is targeted and adaptive, it may run on the Linux servers, and one
full Mac cost run of main a day is the net under it. Why: on the night of 2026-12-08 lanes waited 1 to
1.5 hours for one of the two Mac cost hosts, and each window held a Mac for about 90 minutes (102
workloads, 7 + 9 launches a side, three passes: 1,428 default records, 1,836 memory, 198 pressure),
while one check in four found a real regression (lane stylerecalc1's `style.computed-read-toggle`
1.300).

**Which rows: the row map.** `tools/merge_gate_cost_rows.txt`, read by merge_gate at merge-base(tip,
main) through `tools/cost_rows.zig`, replaces the hot-path list. Each line is `<path pattern> TAB
<workload globs, or *> TAB why`. For each path the lane changed, the FIRST line it matches decides,
so a specific line comes before a general one (`src/platform/kit/curl/**` before `**/*_build.zig`).
The pair covers the union of the matched lines' globs plus a baseline - `overhead.empty`,
`memory.idle-page`, `memory.page-growth` and `load.*`, about 7 seconds a launch - and a `*` line means
the whole suite. The wide lines are the instrument (`tests/perf/**`, `tools/perf_bench/**`, the timed
binary's `tools/crane.zig` and `tools/browser_cli.zig` - [ruling norepl1-4]), the build's flags, the bindings, the engine adapter, the Browser and its
event loop, the platform's core and allocators, `src/infra`, `src/base`, `src/hr_time` and the script
side of `src/html`. A path no line matches needs no pair, as one off the hot-path list did. The map
also requires a pair for areas the hot-path list left out (fetch, xhr, encoding, file, url, storage,
csp, mimesniff, the curl, image, sqlite and compression kits, `src/html` outside the parser, the
instrument): main kept them (2026-12-09), since a targeted pair costs minutes. `zig build test` holds
every workload of the suite to a targeted line or the baseline (`perf_bench check-suite
--cost-rows=`), so no row is measured only when a diff happens to touch a whole-suite path.
`merge_gate --cost-plan --tip=<sha>` prints the window's `--only` and `--steps`; merge_gate accepts a
window whose WINDOW `workloads=` line holds every workload the diff needs, or that ran the whole suite,
with no `cost-waived only` ruling.

**Which passes: the memory list.** `tools/merge_gate_memory_paths.txt`, read the same way, says when a
pair runs the memory pass (and the pressure pass on demand): a changed path on its list (the
instrument and build flags; the engine adapter, bindings, Browser and process; the allocators and
arenas; `src/infra`, `src/base`; all of `src/dom`; the parser's tree construction; streams, fetch,
file, xhr, encoding, structured clone, workers, storage; any file named like a cache, pool, arena,
buffer, store or heap), or rule (b), the construction-change rule made mechanical ([ruling
costfast1-3]): an ADDED line of Crane's own source (`src/`, not a test; `//` comments not counted) that
makes an allocation or ownership call (`.alloc(`, `.realloc(`, `.create(`, `dupe(`, `dupeZ(`,
`ensureTotalCapacity(`, `ensureUnusedCapacity(`, a new `ArrayList(`, `ArrayListUnmanaged(`, `HashMap(`
or `HashMapUnmanaged(`, `.ref(`, `node_holds`, and in C and C++ source `new`, `make_unique`,
`make_shared`; a bare name matches as a whole word). A removed call makes nothing, and the substring
`alloc` in a name or a parameter is not a call: the first form of the rule (any added or removed line
naming `alloc`) matched every one of the 84 replayed pairs. Replayed on the 83 real pairs of the kept
windows, the path list alone decides every one of them today (`src/dom/**` 34, `src/browser/**` 18,
`build.zig` 7, `src/runtime/**` 6, `src/fetch/**` 5, others 13), so no lane's pair skips the memory pass
yet: main kept the broad list ([ruling costfast1-4], 2026-12-09: memory is the user's hard bar). A
narrower list (the instrument, the build's flags, the engine adapter and bindings, the allocators and
arenas, `src/infra`, `src/base`, and files named like a cache, pool, arena, buffer, store or heap),
with rule (b) left to catch construction elsewhere, would have let 6 of the 83 skip it - none of whose
memory verdicts was over the bar - at the cost of a blind spot only the daily run sees (a change that
keeps memory longer without making an allocation call). **It is revisited after a week of the daily
run's history** (from 2026-12-16), with that history's numbers. A pair whose diff matches neither runs the default pass alone (`--steps=D,C`). merge_gate
refuses a memory-relevant pair with no memory pass unless main rules `cost-waived memory`; a lane that
knows its change builds objects differently runs M anyway, and merge_gate accepts more than it asks.

**How many launches: adaptive** (`perf_bench window --launches=adaptive`, the default;
`--launches=full` keeps 7 + 9). Every page starts at 3 launches a side. After the pass, a page goes on
to the full count - `perf_bench run --first-run=3 --only=<its pages>`, into `<pass>/more/`, each run
ordered as it would be in one pass - when any of its rows is not yet clear (`cost.rowUnclear`):
- time and instructions (default pass): the default pass's rule reads the 3 + 3 launches within (not
  over, not cleared level against level), the launches of both sides form one level, the ratio is at
  most 1.015 (half the bar), and all six launches lie within 5% of each other;
- steady and peak (memory pass): the ratio is at most 1.015, on one level.

A row over the bar at 3 launches is never clear: it goes on, so its ruling and rules (a) and (b) have
their launches. The pressure pass keeps its count. The window log names every page that goes on and
the row that sent it; in a shared window a page goes on when any member's row asks. merge_gate reads an
adaptive window as it reads any other, and `cost` reads each row on the launches its page got.

**Why this rule: the replay** (lane costfast1; the 91 cost windows under `wpt-results/lanes/` whose
full 7 + 9 journals were kept, 27 of them over the bar). Each window was read again by the rule with
only its first 3 launches a side, every page that rule extends given all its launches, and the rows
over the bar compared with the full window's. Launch time is weighted by each page's launch length
in lane conc1's B2 window on macos-2:

| Rule (a row is clear at 3 launches when...) | Windows whose over-bar rows change | Default pass time | Memory pass time |
|---|---|---|---|
| within, one level, ratio <= 1.015, launches within 5% (taken) | 0 of 91 | 82% | 49% |
| the same, without the 5% guard | 1 (hardfix3: two time rows) | 70% | 49% |
| within, one level | 3 | 58% | 46% |
| within | 4 | 50% | 39% |
| the taken rule, in steps 3, 5, 7 (9) | 0 | 81% | 47% |

The window the 5% guard saves holds rows the full method reads OVER level against level with one
launch a side on the low level, a level the first 3 launches never reach. Measured on one pair of
consoles on macos-1.local (lane snap1's, below): the whole suite at full counts took 77 minutes, adaptive
63 (25 of 35 pages went on in the default pass, 21 in the memory pass); a targeted window without the
memory pass (the parser line's 14 pages) 7. Of the 83 real pairs replayed,
the row map makes 15 targeted (each `src/webidl/impls/<Name>.zig` maps to the rows that call that
interface; the interfaces every page reaches, the generated interfaces and the codegen stay whole-suite)
and 68 whole-suite: the adaptive launches carry most of the saving.

**The full method's own spread from window to window** (lane costfast1, 2026-12-09). One pair of
consoles - lane snap1's tip 639f3a99a against main 67495d3b9, both built on macos-1.local - timed in three
windows on macos-1.local:

| Row | snap1's window (12-08, full) | adaptive (12-09 9:40 AM ET) | full, the control (12-09 11:27 AM ET) |
|---|---|---|---|
| `dom.create-element` time | **1.036, over** | 0.954 (7 launches) | 0.995 |
| `parser.dom-parser` instructions | **1.096, over** (sides on different levels) | 0.999 (7 launches, two levels shared) | 1.004 |
| `events.add-remove-listener` time | 1.051 (launches overlap) | **1.115, over** | **1.035, over** |

The adaptive window's verdict is the control's: one row over, `events.add-remove-listener`, and the
adaptive rule replayed on the control's own journals reads the same row and no other. Both differ from
snap1's window of the night before, and so does the full method from itself. Across six earlier pairs of
windows that timed one pair of consoles twice (150 time rows), a row's ratio moved from window to window
by |r1/r2 - 1| of .008 at the median, .023 at the 90th percentile, .034 at the 95th and .133 at the
99th, and three rows were over in one window and not the other (`dom.inner-html-get` 1.002 over / 1.001,
`events.add-remove-listener` 1.016 / 1.037 over, `url.anchor-search-get` 1.242 cleared / 1.230 over). A
row near the bar is read by the window it lands in.

**A near-bar row is confirmed in a second read** (approved by the user 2026-12-09; lane nearbar1,
[ruling nearbar1-1], capped by [ruling nearbar1-4]). A time or instruction row of the default pass is
read a second time, in the same window, when the verdict rule (`speedVerdictOf`) reads it OVER and its
medians are over the bar by at most `bar + .035` (1.065 at the 3% bar: the 95th percentile of the
window-to-window spread above; the limit is on the medians, 1.065 in and 1.066 out) - whatever the levels
say: a row whose sides share no level (`parser.dom-parser` above) is read again only within the cap too,
since the user approved a re-measure for a row 3.0% to 6.5% over, and a noisy second read must not be
able to clear a real 60% regression. A row over by more than 1.065, shared level or not, and every
memory row (rules (a) and (b), the pressure pass and the 15-launch re-measure), are untouched: they go
to a ruling as before.

How the window does it (`tools/perf_bench/window.zig`, `cost.zig`): after the default and memory passes
(and the on-demand pressure pass), before the verdict, `cost.nearBarRows` names the rows from the
default pass's records, and the window runs ONE `perf_bench run` of their pages (`--only=a,b`) at the
FULL default-pass count (`--runs`, 7 launches a side - not the adaptive start of 3, and never fewer), in
the same console order, into `<out>/second/`; a shared window runs the union once with the base and the
members that need it, as the on-demand pressure pass does, and projects it into each member's
`second/`. Its `window.log` line is `== SECOND READ ...` (rows, pages, launches), and WINDOW records
`second_read=near-bar, full launches`. Then `perf_bench cost --second=<out>/second` writes the verdict
(`cost-tip-vs-base.txt`): a row over in both reads stays in "TIME AND INSTRUCTIONS OVER THE BAR" and
fails the verdict, a row the second read does not read over leaves it, and the section "TIME AND
INSTRUCTIONS NEAR THE BAR, READ A SECOND TIME" prints each qualifying row with both readings -
`first read 1.049, second read 0.998: CLEARED BY SECOND READ`, or `OVER IN BOTH READS`, or `NO SECOND
READ OF THIS ROW (the first read stands)` - and, under it, the whole finding of each read: both
medians and every launch of both sides. The ALL ROWS table flags such a figure `s`; the SUMMARY adds a
`SECOND READ:` line. A cost report without `--second` (a window from before the rule, or one with no
qualifying row) is byte-for-byte the report it was.

What merge_gate reads (`tools/merge_gate.zig`, `secondReads`): a row the report lists as CLEARED BY
SECOND READ needs no ruling, and is printed `OK ... cleared by a second read (first read a, second read b)`;
it is REFUSED when the window's WINDOW file has no `second_read=` line, when `window.log` has no `== SECOND
READ` line (the second read did not run in that window), or when its first read is above 1.065. A row over in both reads is in the over rows and needs
its `cost` ruling, as ever; a window with no section (every older window) is read as before.

**What the rule changes, replayed** (lane nearbar1; the 177 cost reports under `wpt-results/lanes/`
with a first-read verdict). 56 of them put a time or instruction row over the bar (194 rows); 117 of those rows are over by at most
1.065 and so are read a second time (8 of them read by the plain rule with the sides on no common level),
and 32 windows hold no other time or instruction row, so the rule would have asked no ruling of them for
those rows if the second reads cleared them. The other 77 rows go to a ruling as before; they include 7
rows read with the sides on no common level that were over by 1.07 to 1.607 (`style.geometry-read`
1.607, a real regression), which the user's approval does not cover. Where a second reading exists, it
clears every near-bar row that was ruled on 2026-12-09:
conc1 B3 (`style.computed-read-toggle` instructions 1.049, then 0.977 in its 15-launch re-measure, and
`style.geometry-read-insert-3000` level against level 0.892 / 1.001), conc1 B4
(`style.geometry-read-toggle-300` time 1.031, a 125 us clock tick on a 4 ms row; the re-measure window
read within the bar), canvas1 A (`storage.local-set-get` time 1.037, then 1.031 with the launches
overlapping, instructions 1.000), and snap1's `dom.create-element` (1.036: 0.954 adaptive, 0.995 in the
control); snap1's `parser.dom-parser` instructions 1.096 (sides on different levels; 0.999 and 1.004 in the
two re-reads) is over the cap and goes to a ruling. That is 4 windows, 3 of whose rulings (conc1-27,
conc1-30, canvas1-20) a second read would have made unnecessary - and each of those was a judgment the
integrator made by hand that a measurement now makes. Where the rule does not help: a real cost
reproduces. `events.add-remove-listener` of the same snap1 pair read 1.115 in the adaptive window (over
the 1.065 limit: a ruling, as before) and 1.035 over in the full control; a second read of that row would
have read over again. The rule can also pass a real 3 to 6% cost whose second read lands within the bar
by the window-to-window spread above: the daily full run of main is the net under that.

**What a lane's check no longer sees, and what does.** A targeted pair does not measure rows outside
its groups (a change of code layout moves unrelated micro rows: "A micro row is one build's layout"),
and a Linux pair counted no instructions until 2026-12-10 ("perf_bench on Linux"; lane snap1's
`parser.dom-parser` read instructions 1.096 with its time within the bar). Both are left to **the daily full run of main** on a Mac: on macos-2.local
at 4:00 AM ET (`tmp/remote/daily-cost.sh`, LaunchAgent `com.crane.daily-cost`; macos-2's clock is US
Eastern, and the nightly holds linux-1 and macos-1.local, never macos-2) ONE window is queued in macos-2's
window queue - it preempts nothing - which fetches main from GitHub into its own clone, builds main's
release console as the published consoles are built, and runs `perf_bench window --launches=full`, the
whole suite and every pass, against the previous run's frozen main. `perf_bench daily-report` writes
its REPORT.txt (the verdict, every row over the bar, the first-parent merges between the two mains)
and one line the keeper relays into held-files.md: a note when the run is within the bar or main has
not moved, an ALERT naming each row over the bar and the merges to bisect when it is not.

### The collected reading follows the critical memory-pressure notice

**[ruling perf-2]** (the user, 2026-11-30, lane mempress1): rule (b)'s collected figure is read
after a forced collection AND the critical memory-pressure notice sent through CDP, not after a
longer wait. **[ruling mempress1-3]** (main, 2026-11-30): it is read in a pass of its own, the
**pressure pass**, and only where rule (b) is needed - steady, peak and the published series are
read exactly as before.

- **The memory pass is unchanged**: Crane's consoles as published, `--collected` with
  `TestUtils.gc()` only, no notice. A notice relieves the heap the next workload starts from - the
  first form of this lane sent it in the memory pass, and the rows after a notice read lower peaks
  (`dom.getter-loop` 0.686, `streams.enqueue-read` 0.787) and the page rows lower steady figures
  (`page.tree` 0.637, `page.parser` 0.574) against a base that got none - so no steady or peak
  figure is ever read in a launch that got one.
- **The pressure pass** (`perf_bench run --pressure`): a collected pass whose page posts a
  `pressure` mark after each collection (tests/perf/harness.js, `pressure=1` on its URL); the
  runner sends the engine `Memory.simulatePressureNotification {"level": "critical"}` on the browser
  session of the CDP connection it holds for the launch and answers the mark only after the reply
  (tools/perf_bench/runner.zig `PressureLink`; the endpoint is read from `GET /json/version`, as a
  CDP client finds it); the page then stays idle for the settle time (500 ms) and posts
  `collected`. Its Crane builds serve CDP, `crane <url> --proxy=direct --remote-debugging-port=<port>
  --mcp-port=off` (Puppeteer's launch: the page on the command line, the Browser on a thread of its own
  beside the DevTools server, no stdin read; a retired console, `repl <url> ... --remote-debugging-port=<port>`).
  Only its collected figure is read.
- **On demand**: `perf_bench window` runs D, M and C as before; before C it finds the memory
  pass's figures over the bar that rule (a) does not clear (`cost.pressureTriggers`), and when
  there are any runs P for just their pages, both sides, then judges with `cost --pressure`. A
  window whose memory figures are all within the bar or cleared by (a) runs no P, and stays at
  about an hour; a P pass adds about the memory pass's time over its pages. `--steps` naming P
  runs a full one (a base-vs-base proof, a re-measure). The cost output names the pressure pass's
  pages and the figures it was run for.
- It runs on macOS and Linux alike - the user's reason for CDP over macOS's own `memory_pressure
  -S -l critical`, which has no Linux counterpart.

Crane answers the notice as it answers the operating system's (src/browser/platform_events.zig):
V8's critical collection and the teardowns it lets go, then, in the next task, the Browser heap's
empty spans decommitted in every partition and the allocator's free memory released through the
release gate (`memory_release.zig`; on macOS since 26 the system allocator ignores the release, and
the pass runs with its deferred reclamation off anyway). Before lane mempress1 the heap was
relieved BEFORE the collection, so a real critical event left every span its collection emptied
committed too.

**Why.** Lane costfix1 (2026-11-30, wpt-results/lanes/costfix1/measure-1/): the Browser heap keeps
an emptied span committed for `decommit_age_ms` (1 s, src/runtime/heap/root.zig) and decommits it
on an idle turn after that, so a reading 500 ms after the forced collection counted the spans that
collection had just emptied - how many is the collector's schedule again. The rc9 pair's
`page.timers` read 1.068 at the default settle and 0.998 with a 2 s settle; main against rc9^
1.100 and 1.023 (the page 19.8 -> 14.4 MB once the spans went back).

**What the browsers do** (read 2026-11-30 at Chromium 157.0.8103.78, catapult a93a68f704ca,
Firefox 7de980e71adb; lane mempress1's evidence):

- Chromium's published memory benchmarks (Telemetry's system_health stories,
  `MeasureMemory(deterministic_mode=True)`, catapult `action_runner.py`) send no pressure signal:
  they wait 3 s, call `HeapProfiler.collectGarbage`, wait 6 s, collect twice more and take a
  deterministic memory dump (each isolate's `LowMemoryNotification` first,
  gin/v8_isolate_memory_dump_provider.cc). The 6 s wait spans PartitionAlloc's 4 s
  `MemoryReclaimer`, which decommits empty slot spans.
- Chromium's `memory_extras.py` (`memory.long_running_desktop_sites`, `_DumpMemory`) waits 3 s,
  forces the collections, sends `SimulateMemoryPressureNotification('critical')` - this CDP
  command - waits 3 s and dumps: the method this pass follows. In Chrome 157 the command notifies
  the browser process (content/browser/devtools/protocol/memory_handler.cc); a desktop renderer
  never gets it (RenderProcessHostImpl::OnMemoryPressure forwards only on Android and CastOS - a
  raw CDP probe of headless Chrome 157 confirmed it: an object only a WeakRef reached was not
  collected after the notice). Where it reaches a renderer, the renderer reclaims PartitionAlloc's
  empty spans (`MemoryReclaimer::ReclaimAll`) and V8 collects critically, releasing its pooled
  pages and the C++ heap's free pages inside that collection. Crane is browser and renderer in one
  process, as Chrome's single-process configuration, so the notice reaches the Browser that ran the
  page.
- Firefox's AWSY settles 30 s and then takes its "ForceGC" checkpoint with memory minimized:
  three `memory-pressure` / `heap-minimize` notices with the event loop turned between them (each
  a shrinking collection and a cycle collection), then jemalloc's dirty pages purged.
- Telemetry starts a fresh browser for each story run (catapult telemetry/page/shared_page_state.py:
  `ShouldReuseBrowserForAllStoryRuns` is False, and `DidRunStory` stops the browser), so the
  published dump is the last reading of its browser's life - nothing is read after the forced
  collection. memory_extras reuses one browser (its `DesktopMemorySharedState` returns True) and
  takes a pressure dump before and after its loads in it: the pressure pass's pattern, several
  pressure readings in one launch, none of them a steady or peak figure.

**Recorded and compared.** Every record of the pressure pass that has a collected figure carries
the counter `pressure_notice`: 1 when the notice was answered before the reading, 0 when it was
not (an engine the runner does not drive over CDP, or a console from before the command, which
answers "wasn't found"). `perf_bench cost --pressure` reads rule (b)'s figure from the pressure
pass; where that pass read the two sides differently - a base console from before the command -
it says so and reads the memory pass's own collected figure, read the old way on both sides.
**Collected figures and rulings read by rule (b) before lane mempress1's merge (500 ms after the
forced collection, no notice) cannot be set against pressure-pass figures**; steady, peak and the
published rounds are read exactly as before.

**The proof** (lane mempress1, 2026-11-30, the lane's tip 0cf2a11a3;
wpt-results/lanes/mempress1/evidence/):

- **Base-vs-base, macos-1.local** (one release console against itself, `--steps=M,P,C`, 9 launches a
  side, bvb-0cf2a11a3/): no memory figure above the bar. Outside the rows `cost` marks as two
  levels, the memory pass's tip/base ratios are within 1.7% (largest deviation: steady 0.015, peak
  0.017; mean 0.0016 and 0.0014). The pressure pass's collected figure reads a geometric mean of
  0.9993. Its launches spread less than the memory pass's collected figure: per-row relative median
  absolute deviation, 90th percentile, 0.0051 and 0.0056 against 0.0096 and 0.0094. Against the
  memory pass's collected figure it reads a geometric mean of 0.907 over 83 rows, with
  `parser.inner-html-large` 61.7 -> 15.1 MB, `parser.dom-parser` 44.6 -> 15.7 MB and `page.parser`
  26.1 -> 15.1 MB. The smallest pages read up to 3% higher in it (`dom.setter-loop` 14.0 ->
  14.5 MB); that pass also runs the consoles in their remote-debugging mode. Each pass took
  37 minutes.
- **The rc9 `page.timers` pair** (rc9 against rc9^, each with the lane's src commits applied,
  rc9pair-pressure-bc8908693/): the memory pass reads steady 1.068 (19.5 | 18.3 MB), as costfix1
  read it at the default settle. The pressure pass reads collected 0.999 (14.6 | 14.6 MB):
  CLEARED (b). Costfix1's 2 s settle read 0.998.
- **The cost pair, the tip against main a42968317** (costpair-0cf2a11a3/): D, M and C, with P on
  demand. P ran for `workloads/fetch.html` only (`fetch.loopback-json` steady 1.033) and took 4
  minutes. Main's console has no Memory domain, so its side read no notice, and `cost` fell back to
  the memory pass's own collected figure (1.002). Verdict: within the bar.
- **Linux, linux-1** (base-vs-base, 5 launches a side, the memory pass then a full pressure pass,
  linux-bvb-0cf2a11a3/): the notice was answered before 415 of the 415 collected readings on each
  side. Against the memory pass's collected figure, the pressure pass reads a geometric mean of
  0.904 (`parser.inner-html-large` 55.4 -> 8.9 MB). Base-vs-base, its collected figure reads a
  geometric mean of 1.0113, and two rows stay over the bar against themselves (`page.style` 1.057,
  `json.stringify` 1.054). That is Linux's memory noise at 5 launches (below), and it is why a
  Linux pair is evidence, never the bar.

## perf_bench on Linux

`perf_bench` runs on Linux (lane tl2, 2026-11-17: `tools/perf_bench/proc_linux.zig`), so a linux-1
pair uses the same tool, journal and `cost` table as a macos-1.local one. What differs is the
reading, so **a Linux row is compared only with a Linux row of the same host, and every published
figure stays macOS's**:

- memory: the footprint is `RssAnon + VmSwap` of `/proc/<pid>/status` - the process's own
  anonymous memory, resident or swapped out, the nearest Linux has to `phys_footprint`.
  `resident_end` is `VmRSS`, which also counts the executable's and the libraries' file pages
  (the tables lanes mem2, idle1 and ev2 wrote before this read `VmRSS`: they are higher by those
  pages);
- CPU: `utime + stime` of `/proc/<pid>/stat`, all threads, in clock ticks - 10 ms steps;
- instructions and cycles (lane icount1, 2026-12-10, `tools/perf_bench/perf_event_linux.zig`):
  the launch's, counted by the CPU's own counters through `perf_event_open(2)`. A counter opened on
  a process set from outside misses what each thread did before it was opened, so the runner starts
  each engine from a launcher thread that first opens two counters on itself with `inherit`: every
  process and thread the engine makes gets its own copy from its first instruction, and a read of
  the launcher's counter sums them, finished ones included - `perf stat -- <cmd>`'s own method
  (tools/perf/util/evlist.c, `evlist__prepare_workload`). The launcher then waits blocked in
  read(2), retiring nothing. A third counter, not inherited, counts the engine's main thread alone:
  the timed record's `main_thread_instructions` counter. User space only (`exclude_kernel`), which
  is what `kernel.perf_event_paranoid = 2` lets a user count of their own processes; macOS's figure
  includes the kernel's work for the process, so a Linux count is compared only with a Linux
  count. linux-1 and linux-2 are set to 2 (`/etc/sysctl.d/60-crane-perf.conf`); a host that refuses
  the counters (3 or more, as Ubuntu ships) runs as before, its records carry no instructions, and
  each launch's log says `perf_bench: instructions not counted`. The sampler reads memory only (a
  read of an inherited counter reaches every thread of the engine). What the counts are worth,
  measured: lesson testing-instruction-counts-carry-between-hosts-time-does-not.md;
- the process set: the launched process and its descendants, from every thread's
  `/proc/<pid>/task/<tid>/children`;
- `perf_bench gc-bench` runs each row under GNU time (`/usr/bin/time -v`): wall time and the
  largest resident size, which stands for the row's memory; no instructions.

**A Linux pair's memory rows are noisier than macOS's** (linux-1, 2026-11-17, one console as both
sides, the attributes and streams pages, 7 launches a side, a plain and a `--collected` pass, 210
of 210 records ok in each): time read 0.973 to 1.015 and the streams rows' memory 0.978 to 1.001
on the memory pass, but four rows of the attributes page read 1.029 to 1.065 there, on steady,
peak and collected alike -
one side's launches of `dom.event-ctor` read 45.6 to 57.3 MB, the other's 47.2 to 54.3, one wide
level (glibc keeps freed memory in per-thread arenas: lane mem2). So `cost` says OVER THE BAR for
a pair that is one binary: on Linux, 7 launches a side do not read a 3% memory bar on these rows,
and a Linux pair's memory verdict is evidence to weigh, not a gate. The bar is read on macos-1.local
or macos-2.local.

**Lane cost pairs on Linux** (the user, 2026-12-09; lane costfast1, [ruling costfast1-1]). That
measurement predates the arena cap (lane retain1: Crane caps glibc's arenas at 2 at process start, and
the arenas' free tops were most of the Linux spread). A Linux pair now reads:
- **the consoles**: both built on the server that times them, as the Macs' are, for the published
  Linux console's CPU, `-Dcpu=baseline` (`crane.modes`: `target_cpu=x86_64`); BUILD_INFO's `host=` is
  `hostname -s`. `perf_bench window` refuses a console built for the other OS's model;
- **the memory pass's settings**: glibc has no deferred-reclamation ring and no magazines. What it
  has in their place is a pair of thresholds it raises by itself as large blocks come and go - the mmap
  threshold (a block above it is mapped, and unmapped at its free) and the trim threshold (the heap's
  free top past it is given back) - so what a heap keeps depends on the blocks' history, not on what
  Crane holds. The memory and pressure passes fix both at glibc's own initial value on both sides,
  `GLIBC_TUNABLES=glibc.malloc.mmap_threshold=131072:glibc.malloc.trim_threshold=131072`
  (window.zig `TimingOs.memoryEnv`), as `MallocLargeCache=0 MallocMaxMagazines=1` do on macOS. Lane
  mem2 measured these values removing a 13% Linux-only excess (lane wrap1 batch 3: 99.1 against
  87.5 MB, then 87.8 against 87.1); their cost in time (`fetch.loopback-stream` x1.47) does not
  matter, because the memory pass reads no time. The arenas need nothing: Crane caps them itself;
- **what it cannot read**: until 2026-12-10, instructions, so an instruction-only regression was
  left to the daily full run of main on a Mac ("Targeted and adaptive pairs"). Linux now counts them
  (above), but no server is a timing host yet, and the instruction verdict on Linux comes with its own
  A/A on each server; CPU in 10 ms ticks (not judged); no kernel high-water mark, so the peak is the
  50 ms sampler's;
- **the bar**: the same 3% and the same rules (a) and (b), a Linux row compared only with the same
  host's. A server joins `timing_hosts` only with an A/A of its own, as macos-2 did: two copies of one
  console, the whole suite, 7 + 9 launches, the settings above. It passes when no row is over the bar
  and the mean |tip/base - 1| is within the Macs' (time .012, steady .005, peak .003). Where the
  memory pass reads noisier than that, Linux pairs judge time, and a memory-relevant lane keeps its
  memory pass on a Mac.

**The first Linux A/A failed** ([ruling costfast1-5], 2026-12-09). Two copies of one console of the
lane's tip f55f8c3e9, built on linux-1 for `-Dcpu=baseline`, the whole suite at 7 + 9 launches with the
glibc settings above, in an exclusive window (11:07 AM to 12:35 PM ET, load 0.5 to 2.7;
wpt-results/lanes/costfast1/evidence/aa-server1/) read OVER THE BAR against itself:
`url.anchor-href-set` time 1.031 with the launches apart (tip 24.9 to 25.4 ms, base 24.4 to 24.75).
Four more time rows read above 1.03 by their medians and were within or cleared (`frames.srcdoc-load`
1.032, `fetch.loopback-br` 1.034, `fetch.loopback-json` 1.053, `observers.intersection-construct` 1.145
cleared by (a)), and every memory figure above the bar was cleared by (a) or (b). Against the Macs' A/As
(mean / median |tip/base - 1| over the headline's rows):

| | linux-1 | macos-2.local (lane chat3cal1, aa2-d186db350) | macos-1.local (lane tools3, control-f598cee2b) |
|---|---|---|---|
| time | .0167 / .0090 | .0079 / .0044 | .0111 / .0068 |
| steady (memory pass) | .0227 / .0022 | .0018 / .0009 | .0046 / .0010 |
| peak (memory pass) | .0067 / .0022 | .0011 / .0005 | .0032 / .0009 |

(linux-1's steady mean is one two-level row, `streams.body-pipe-to` 2.826 cleared by (a); its 90th
percentile is .0100 against .0048 and .0087.) Every figure is about twice a Mac's, so `timing_hosts`
stays macos-1.local and macos-2.local; the Linux parts (the x86_64 console model, the glibc settings, a cost
window queued on a Linux host) stay in place for the next A/A. Lane drain1 found that a Linux window ran
in its ssh session's scope, where the CPU weight given other jobs is not honoured; the A/A runs again
after windows move into their own scope ([ruling costfast1-6]), and a server that passes joins the list
with that A/A as its evidence. Until then `crane-pool.sh cost-host` names the Mac with the shorter queue
([ruling costfast1-7]).

`crane-pool.sh cost-host` names the timing host where a window queued now would start first (`--os linux` for the
servers, once one qualifies); a lane builds and freezes both consoles there and queues its window there. Each
keeper's `waits` reports `start_in` (lane drain2, [ruling drain2-1], 2026-12-10), the sum of:
- the running window's time left, or the estimated time left of the build jobs holding its slots (each job's
  estimate, from `tmp/remote/pool/jobs.log`, recorded in its slot);
- the queued windows' estimates.

A host whose `start_in` is within `COST_HOST_LEAD_MIN` (30, about the time a lane takes to freeze its consoles)
counts as quiet now, and a tie goes to macos-2.local. In 12-03..10 a lane's cost window drained 16 minutes at the
median and 65 at the 90th percentile, waiting on jobs that were already running when it queued.
The Macs keep main's daily full run, the published rounds and the browser comparisons.

### A Linux instruction verdict

**The user's approval** (2026-12-10 8:26 PM ET, "yes", to lane icount1's proposal; lane linperf1, [rulings
linperf1-1, -4]): a lane's cost check moves to Linux instruction counts, after an A/A on each server under
real load and one shadow week. Instruction counts carry between the two servers and under load where time
does not (lesson testing-instruction-counts-carry-between-hosts-time-does-not.md), so the check needs no
drained Mac: it runs as a `job` beside the builds.

**The window** (`perf_bench window --verdict=instructions`, window.zig `Verdict`):
- timed on linux-1 or linux-2 (`linux_instruction_hosts`, `hostname -s`), never a Mac; queued as a job:
  `crane-pool.sh queue <server> <mirror> job --est <min> '<perf_bench window ... --verdict=instructions>'`;
- **no quiet gate**: the log says the load at each pass's start instead;
- **consoles built on either server** and timed as byte copies on the other: BUILD_INFO's `host=` names
  linux-1 or linux-2, the window checks every file against SHA256SUMS on the timing host, and the pair's two
  consoles name one build host or one `toolchain=` (`pairProblem`, "Built once per machine type"). Two builds are two layouts, which moves time; a byte copy is
  the same layout, and a count is what is judged;
- **D and C only** (`--steps=D,C`): memory verdicts stay on the Macs until the Linux memory pass is
  calibrated; **seven launches a side** by default (`--launches=full`, as approved);
- `perf_bench cost --judge=instructions`: instructions are judged by the same rule as a Mac pair's - levels
  against levels (rule (a)) and the near-bar second read, which reads instruction rows alone; time rows above
  the bar are printed in `TIME ABOVE THE BAR, REPORTED - NOT JUDGED` and never fail the verdict; the
  VERDICT line says `on instructions; TIME REPORTED, NOT JUDGED`. WINDOW records `verdict=instructions`;
- **a split row is labelled with where its gap was spent** (GitHub #443, [ruling build443-4], lane build443,
  2026-12-14): under an instruction row OVER the bar whose two sides share no level, `cost` prints how much of
  the levels' gap is off the main thread (each launch's instructions minus its `main_thread_instructions`).
  Half or more reads `OVER - SEPARATE LEVELS WITH THE GC PLACEMENT SIGNATURE`, with each side's low and high
  counts, the one-coin chance and the lesson; less reads `OVER - SEPARATE LEVELS`. The label is evidence for a
  ruling, never a clearing: a change that allocates more carries the same signature, and the row stays over
  (the second read within the 1.065 cap applies as before). The cause, traced on linux-1: a V8 concurrent
  major collection that lands inside the timed loop in some launches and outside it in others, the same
  work in every launch. In main a94ffc201's A/A, `style.adopted-array-construct` read 2290 M against 3368 M,
  with 79% of the gap on the worker threads (lesson
  testing-a-bimodal-instruction-row-is-a-gc-landing-in-the-timed-loop.md);
- every cost report now ends with a `SPREAD` line: the mean and median |tip / base - 1| of each figure over
  the headline's rows, an A/A's reading.

**The A/A on each server** (lane linperf1, 2026-12-10; `wpt-results/lanes/linperf1/c/aa-server2/`, `aa-server1/`): two
byte copies of one console (C's tip 791036bbd, built on linux-2), `--verdict=instructions --same-commit --steps=D,C`, the
whole suite at seven launches a side, as a job. The approved bar: no instruction row over 3% after rule (a), and mean
|1 - ratio| of the instructions at most .005.

| | linux-2 (beside the lanes' builds, load 22-37) | linux-1 (no build there, load 0.4-0.9) |
|---|---|---|
| instruction rows over the bar | 0 (1 above it, cleared by (a): `streams.body-pipe-to` 1.036, two levels) | 0 |
| instructions, mean / median \|1 - r\| (n=103) | .0047 / .0008 | .0029 / .0005 |
| time, mean / median \|1 - r\| (n=106), reported only | .066 / .038 (38 rows above the bar) | .013 / .010 (9 rows above the bar) |
| VERDICT | within the bar on instructions | within the bar on instructions |

Both pass. Time under the lanes' builds is what icount1 measured: unusable for a verdict. The instructions are not.

**The Linux memory pass, calibrated once** (lane linperf1, 2026-12-10, `wpt-results/lanes/linperf1/c/memcal-server2/`):
the same two byte copies on linux-2, `--steps=M,C --memory-runs=9 --same-commit` with the glibc settings above (the
first hour beside the lanes' builds, then quiet). Five figures read above the bar on the memory pass -
`dom.event-ctor` steady 1.108, `observers.mutation-deliver` steady 1.071, `streams.transform-chain` steady 1.085 and
peak 1.066, `timers.post-message-self` peak 1.030 - and the pressure pass's collected figure cleared all five by
rule (b); the VERDICT is within the bar. Mean / median |1 - r|: steady .0078 / .0029, peak .0057 / .0018,
collected .0046 / .0027. The Macs' A/A bar is steady .005 and peak .003, so the Linux memory pass is not
calibrated yet: memory verdicts stay on the Macs, a memory-relevant lane takes its memory pass from macos-2 (the
split pair), and only the collected figure reads within a Mac's spread. A second calibration on linux-1 at a quiet hour
(12:23-12:49 AM ET 2026-12-11, load under 1; `c/memcal-server1/`) read one figure above the bar
(`dom.event-ctor-dict` steady 1.159, cleared by (b), its collected launches in two modes) and steady .0059 / .0022,
peak .0052 / .0022, collected .0057 / .0030: nearer a Mac's, still outside it.

**A memory-relevant lane: the split pair.** Its memory verdict is a Mac window with the memory pass alone
(`--steps=M,C`); merge_gate reads it with the Linux window as one pair. Since lane mgpair1 (GitHub #582,
[ruling mgpair1-1]) each side may be several windows of one tip and base over disjoint workloads (a pair too
long for one window), each judged by its own verdict, their rows together covering what the diff needs; and
the memory window need not share the Linux window's tip: it stands for the lane's tip on its own, so a file
of the lane's changed after it needs main's `evidence-stands` ruling for its tree. Such a ruling may name the
kinds it covers (lane mgtool3, GitHub #602): `cost-memory` lets the memory window stand while the instruction
window at the same tree, which a per-call change can move, is refused (`cost-instructions`).

**Rows main added after a pair** (lane mgtool3, GitHub #619, [ruling mgtool3-1]): merge_gate holds each pair to
`tests/perf/suite.json` at its own tip. A row main added later is required only when a row-map line of the
lane's own diff names it by a glob (a WIDE line and the baseline name no row in particular); the others are
listed in a NOTE. A required new row is measured by a window over only the rows the older pair's tip lacked, at
the merged tip: it joins the older pair. seq1 re-ran its whole suite (65-68 min on linux-1) for mdperf1's four
dump rows, about 1% of a window's time ([ruling seq1-12]).

**What merge_gate reads** (`tools/merge_gate.zig` `linux_verdicts`): `accepted` since 2026-12-13 ([ruling shadow2-2]):
a Linux instruction window is the pair for time and instructions where no Mac pair is, and a memory-relevant diff
takes its memory pass from Mac memory windows that stand for the tip (the split pair). Through the shadow week it was
`shadow` - a Linux instruction window was noted (`cost (shadow): ...`) and never read as the pair; the mode stays
in the code (`Options.linux_verdicts`) for the tests and for a spot check.

**How a lane runs its Linux job** (in place of the Mac pair for time and instructions since 2026-12-13):

```bash
# 1. the tip's console, on linux-2 (the Linux build host), in the lane's Linux mirror, frozen as a cost console:
#    crane, crane.modes, perf_bench, SHA256SUMS (sha256sum), BUILD_INFO with host=$(hostname -s) built_on=$(hostname -s)
#    commit=<sha40> v8=<ver> and the line `./zig-out/bin/perf_bench toolchain --v8-dir=jsengines/v8/<root>` prints;
#    --copy-to=linux-1 copies it there when the job passes ("Built once per machine type")
crane-remote.sh --os linux --copy=<bins>/tip-<sha> --copy-to=linux-1 <wN-l> 'zig build crane-release perf-bench -j2 -Dcpu=baseline --summary line && <freeze>'
# 2. the base: the cost base of the day's Linux store (built once on linux-2, copied to linux-1)
tmp/remote/costbase.sh ensure linux-2        # and `ensure linux-1` when the job goes there
# 3. the server a job starts on first: a job waits only for a running window, and when both servers are free it
#    goes to linux-1 (no lane builds there; its A/A read .0029 against linux-2's .0047 beside the builds, near the
#    .005 limit - the integrator, 2026-12-10)
tmp/remote/crane-pool.sh cost-host --os linux --job
# 4. on linux-1, the tip console is the byte copy step 1 made (or: crane-pool.sh copy <wN-l> <bins>/tip-<sha> linux-1):
#    SHA256SUMS checked there, copied_to=linux-1 in its BUILD_INFO
# 5. the job: the whole suite or the row map's --only, D and C, seven launches a side
crane-pool.sh queue <server> <mirror> job --est 60 --note '...' \
  '<bins>/tip-<sha>/perf_bench window --verdict=instructions --tip=<bins>/tip-<sha> --tip-commit=<sha> \
     <the words `costbase.sh words <server>` prints> --steps=D,C --out=<mirror>/tmp/linux-<sha> --tree-head=... --stop-file=...'
# 6. both outs done (the Mac pair as before): the shadow line
tmp/remote/shadow-pair.sh <lane> <mac host> <mac out> <server> <linux out>
```

**The shadow week** (`perf_bench shadow --mac=<pair out> --linux=<pair out>`, shadow.zig): every lane pair
runs on macos-2 as before and as a Linux job; the tool compares them row by row and its last line goes to
held-files.md:
- an instruction row over the bar on both sides agrees; over on one side only is a DISAGREEMENT, unless
  either side reads the row on two levels with launches on both (EXPLAINED: the engine's own
  nondeterminism, which a median of seven reads by chance on either host);
- a Mac time row over the bar with the Mac's instructions within is a METHOD GAP: listed, every one, for main
  and the user, never a disagreement ([ruling linperf1-1] point 5). The daily full run on macos-2 is the net
  under it;
- memory is not compared;
- both outs are read whole: `shadow-pair.sh` copies every `journal.jsonl` of the Mac out's `default/` and
  `second/`, `more/` (an adaptive pass's launches past the third) included - a copy of the first journal alone
  reads every row on three launches and reports a disagreement the Mac window's own verdict never made (oom418,
  2026-12-13; lesson testing-a-comparison-of-two-runs-reads-every-journal-of-a-pass-not-the-first.md).
**The week ended 2026-12-13** ([ruling shadow2-2], [ruling linperf1-7]): 12 pairs agreed with no disagreement (gcs424,
oom418, cdp417, leak325, cookie2, conf3, crt1, survey1-d, nyt1, dialog396, sweep414, conf5) and the positive pair (load119
358232feb against 83955295f: Mac and Linux both read `style.geometry-read-ancestor-toggle-100` and `-3000` over; the one
disagreement, `streams.enqueue-read` Mac 1.085 against Linux 1.000, is the Mac's GC placement, and Linux is the steadier
reader). That is 12 + 1 pairs; lane cost checks run on Linux. `shadow-pair.sh` and `perf_bench shadow` stay for a spot check.

## Concurrent page loads: `perf_bench load`

`perf_bench load` (tools/perf_bench/load.zig; lane conc1, GH #208) is the external stress harness
that found #208, as a tool: one CDP client loading real sites `--concurrency` at a time until
`--pages` have loaded, in the default browser context or (`--ctx`) a context per page, against
Crane's daemon or Chrome:

```bash
perf_bench load --engine=crane  --bin=<dir>/crane --out=<dir> --concurrency=5 --pages=40 [--ctx] [--net] [--renderer-process-limit=<n>]
perf_bench load --engine=chrome --bin="<Chrome for Testing>" --out=<dir> --concurrency=5 --pages=40
```

- **A page loads** when its own session hears Page.loadEventFired, or a readiness read
  (`Runtime.evaluate` of `[document.readyState, document.title, location.href, window ===
  window.top]` every 500 ms) answers "complete" on a URL that is not about:blank - a new tab
  answers "complete" from its initial about:blank until its navigation commits, which the
  original harness counted as loads. Otherwise it fails at `--timeout-ms` (20 s).
- **The steps**: `Target.createBrowserContext` (`--ctx`), `Target.createTarget` about:blank, a
  flat `Target.attachToTarget`, `Network.enable` (`--net`), `Page.enable`, `Page.navigate`; each
  step's time is in the page's row. A page's target is closed when it ends and its context
  disposed 500 ms later, as the harness did. One warm-up page (example.com) loads alone first and
  is not counted (`--no-warmup` skips it).
- **Out**: `results.jsonl` (a row per page: load and readyState times, steps, readiness reads that
  failed or ran outside the top frame, and with `--net` the requests still open when a page never
  loaded), `summary.json` (pages, ok, failed, the load median, p95 and max - the harness's
  definitions: the sorted values' element at index n/2 and n*0.95 - per site, step medians,
  disposal times, the process tree's CPU median and maximum, and its footprint's and resident
  size's peaks) and `proc.jsonl` (the tree each second).
- **Where**: real sites, so the network is part of every figure; run it on a Mac pool host in a
  closed window and compare runs from one window only, interleaving the sides. It is a diagnosis
  and a done-when check, never a cost pair: the published performance series stays the suite's.
- **What #208's measurement read at main 2965c360c** (macos-2, 2026-12-08, the same method as a
  script before this tool; tmp/plans/conc1-design.md section 1): Crane c=1 1,595 ms median; c=5 in the default context 3,571-4,610 ms with the Browser thread
  79-87% busy (style recalculation 63-72% of its samples); c=5 with a context per page 1,531-1,627
  ms; Chrome 157 288 ms at c=1 and 347 ms at c=5.
- **`--renderer-process-limit=<n>`** starts the browser with Chrome's switch of that name: how
  many renderers a browser context's tabs may run on (docs/instances.md, "Profiles and the renderer
  pool"; Crane's default is `RendererPool.defaultCap`, a figure for the machine, since lane conc1
  B6b; `--renderer-process-limit=1` is the one-renderer path).
- **The renderer pool's first measure** (lane conc1 B2, macos-2, 10:42-10:44 PM ET 2026-12-08, the
  release CLI at 0d678c788, 20 pages at c=5, the two limits interleaved twice): in the default
  context, a limit of 1 (the default then) 4,682 and 3,680 ms median (wall 30.5 and 20.7 s, process CPU
  median 115%, footprint peak 474 and 379 MB); a limit of 5 1,618 and 1,193 ms (wall 11.5 and 9.4 s,
  CPU median 344% and 256%, peak 653 and 486 MB); a context per page 1,764 ms; Chrome 157 403 ms
  (peak 1,531 MB). The rest of the gap to Chrome is each page's own cost (style recalculation).
  Two runs loaded 19 of 20 pages: the first limit-1 round's bandcamp.com and the context-per-page
  run's goodreads.com each ran out the 20 s timeout with `document.readyState` "interactive" - no
  error and no crash (their browser logs hold only "Navigation aborted (stopped)" lines, from tabs
  closing). That is GH #119, the load event that never fires on those two sites, which section 1's
  runs found at main in every mode - not the pool: one failure was at the default limit, the other
  with a Browser per page.
- **The default limit's measure** (lane conc1 B6b, [ruling conc1-52]; macos-2, 18 cores, 64 GiB, so
  `defaultCap` 18; 1:14-1:20 AM ET 2026-12-12, the release CLI and this tool at 2dde96a02, 40 pages,
  each mode twice, interleaved; Chrome 157 for Testing):

  | Mode | median ms | p95 ms | wall s | CPU median | footprint peak MB | resident peak MB |
  |---|---|---|---|---|---|---|
  | default (`defaultCap`), c=5 | 1,487 / 1,086 | 2,846 / 2,811 | 14.7 / 20.0 | 246% / 240% | 581 / 762 | 1,000 / 1,191 |
  | `--renderer-process-limit=1`, c=5 | 3,021 / 2,467 | 10,097 / 8,167 | 34.7 / 32.5 | 124% / 133% | 587 / 618 | 726 / 760 |
  | a context per page, c=5 | 1,743 / 1,802 | 3,268 / 3,413 | 28.9 / 29.6 | 178% / 222% | 1,109 / 1,092 | 1,307 / 1,356 |
  | default, c=1 | 1,040 / 966 | 2,205 / 1,751 | 55.3 / 49.4 | 80% / 69% | 269 / 252 | 489 / 497 |
  | Chrome, c=5 | 222 / 303 | 2,017 / 2,653 | 7.3 / 7.2 | 200% / 204% | 1,755 / 1,732 | 4,217 / 4,248 |
  | Chrome, c=1 | 356 | 2,560 | 37.4 | 60% | 1,673 | 3,980 |

  The default at c=5 reads 1.43x and 1.12x its c=1 median, run against run (#208's "within about
  1.5x of a single load"), and 2.0x and 2.3x faster than a limit of 1; it holds 274 and 431 MB more
  resident memory at its peak than a limit of 1, and a quarter of Chrome's. Five loads failed, all
  goodreads.com stuck "interactive" at the 20 s timeout - at the default, at a limit of 1 and with a
  context per page alike; with `--net` its open requests are `ads.stickyadstv.com/user-matching`
  images, GH #119's finding, not the pool.

## /performance/

`perf_bench report` writes `index.html` and `card.png` from every journal below `--journals`:
the headline (Crane's time and memory as a percentage of each browser's: the geometric mean over
the workloads both ran; start-up and `overhead.empty` are rows of their own, never in it; always
Crane's ReleaseSafe build), where a round has it the Crane ReleaseFast section (the same means of
the ReleaseFast build against the ReleaseSafe one and each browser) and its own column in the
round's tables, the engines with versions, builds and flags, this round workload by
workload, each workload's history by round (a browser updated between rounds keeps a row per
version), the Crane-only rows, and Open Graph and Twitter `summary_large_image` metadata with the
headline and the 1200x630 card (`tools/perf_bench/card/README.md`). The content is all in the
HTML; the page uses the WPT site's stylesheet (`../site.css`) and lives at gh-pages
`performance/`, which the WPT site's generator leaves alone and links to.

**Progress over time** (the user, 2026-11-06: the page shows the progress Crane makes over
time; 2026-11-07, on the first version's chart of one line per browser with a CPU-target point:
"this graph is confusing for tracking Crane's progress"), from the second round on, all of it from
the rounds' journals. A point is a **measurement round** of Crane's release build, never a
methodology control: a round's base and drift control (`crane_base`, `crane_control`) are not
points (`report.zig` `progress`).
- **Progress**, right after the headline, in two parts:
  - **Crane over time**, first: two small charts, time and memory, each ONE line - Crane's
    geometric mean as a share of its first round's (round 0 = 100%; `compareRounds` over the
    workloads both rounds ran), lower is better. The x labels name the round, its date and
    Crane's commit; each point is labelled with its value (`chart.zig` `trendChart`: a linear
    scale from 0, 100% the reference line). A round that changed the CPU target and rebuilt an
    earlier round's source for it gets one footnote sentence instead of a point (`targetChanges`:
    round 1's apple_m1 rebuild of round 0's source changed time by 0.991x and memory by 1.010x,
    within the 5% noise limit). So does the round from which Crane's timed workloads warm up for a
    different least time (`warmupChanges`: a change of method in time, instructions and the
    round's memory figures, named again in that round's own section), and the round from which
    Crane is timed as another program (`programChanges`, "The change of program"). Under the charts, each round's line: its date, commit, CPU target,
    its two figures and what it changed (`round_notes`).
  - **The gap to the browsers**: a table, one row per browser, of Crane's time and memory as
    "N.NNx the browser's" in each round - the headline's geometric means, each round against each
    browser's rows as they stood then (its last-measured rows, `Model.standing`). From the second
    round on a cell is green when lower than the round before (whose column sits beside it), red
    when higher, and uncoloured when the change is within the drift control's own 5% limit
    (`changeOf`). At phone width each row lists its cells with their labels.
- **Crane, round by round**: each workload's time and steady memory in every measurement round,
  its change since the first round, and a sparkline per measure - Crane's own rounds only, with
  no target step (what a target alone did per workload is the drift control's table).
- **The card and the description** name the progress: Crane's time and memory against its first
  round's (`sinceFirst`), beside the gap to each browser.
- The charts are inline SVG the tool draws (`tools/perf_bench/chart.zig`), on the WPT site's chart
  classes, with a native tooltip per point; every number is also in the HTML beside them, and no
  script is needed. The line's colour is the first categorical slot of the dataviz reference
  palette, with its own step for dark (`report.zig` `style`).
- **What each round changed** is one line in `report.zig` `round_notes`, written when the round is
  published (a test holds every round to one, BY NUMBER through the latest: publishing round N
  extends the test's range to N first, then writes the line - rounds 3-6 went out with none while
  the test only walked the lines that existed); every figure beside it is the journals'.

## The Linux series

**The user's approval** (2026-12-10 8:26 PM ET, "yes", to lane icount1's proposal; lane linperf1): from round
14L on, /performance/ is measured on Linux and read in instructions. Why: one console's instruction counts
agree between linux-1 and linux-2 to about 0.1% at the median, under a light load as well, and its ratio to
another build carries between x86-64 and arm64, while its wall time moved 2% between the two "identical"
servers and tens of percent under load (lesson testing-instruction-counts-carry-between-hosts-time-does-not.md).
Crane's ratios to the browsers do NOT carry from macOS to Linux row by row (8-12% at the median), so the
Linux rounds are a series of their own, joined to the macOS one at round 14.

**What the page reads** (`tools/perf_bench/linux_report.zig`; `perf_bench report --journals=<Linux rounds>
--archive=<macOS rounds 0-14> [--safari=<Safari weeks>] --out=<gh-pages>/performance`):
- **instructions first**, for every engine: the user-space instructions the engine's whole process set
  retired between a workload's marks, each launch counted from before its fork ("perf_bench on Linux"); a
  timed row's figure is per operation (its samples' operations), like its time;
- **wall time**, the Linux clock, beside them; **memory**, the steady footprint and the peak, RssAnon + VmSwap
  summed over each engine's processes, the same reading for every engine. Crane's collected figure is not
  on the page: only a cost pair reads it (a collected pass runs at another pace);
- **the headline**: each Linux browser's geometric means (Chrome, Firefox, Lightpanda, Ladybird) over the
  workloads every browser ran - instructions, wall time, steady, peak;
- **each row's ratio with the browser's run range** (Crane's median over the browser's highest and lowest
  run), and a ratio whose browser's runs spread more than 10% of their median marked **noisy**
  (`report.noisy_spread`): a multi-process browser's tail is its own engine's (its GPU, browser and utility
  processes' background work), which five runs do not settle;
- **a fairness line**: what each count includes, each engine's processes (the median over the round's rows),
  and Chrome's `--no-sandbox` on Linux; **a host line**: the CPU, cores, OS and memory, never the host's name;
- **Crane against Crane** (`selfCheck`): round 14L ran a byte copy of the measured console beside it (the
  run's own A/A); a daily round runs the round before's console beside today's (its control);
- **the progress**, chained (`chained`): rounds 0-14 as they were (macOS wall time and steady memory as a
  share of round 0's); from round 14L - the same commit as round 14, timed on Linux - each Linux round carries
  round 14's value by its geometric mean over round 14L's (instructions, steady memory). The charts are on a
  date scale (`chart.dateScale`), with the change marked between 14 and 14L ("method change: macOS wall time
  -> Linux instructions", one of `chart.Trend.breaks`) and the line broken there, and each change of the
  program Crane is timed as marked the same way ("The change of program");
- **the tables** (round notes, the gap to the browsers) show the series' first round, every round of the
  last seven days and each Sunday's before them (`tableRounds`; the integrator, [ruling linperf1-1]);
- **notes**: round 14L's is written by hand (`linux_round_notes`); a daily round's is the daily job's, a
  `note.txt` beside its journal whose first line is `round=<n>`;
- **Safari's week** (`safariWeek`): Safari runs on macOS only, so it is measured weekly on a Mac beside
  Crane's macOS console of that day's main, in a section of its own under a banner: its ratios only, not
  comparable to the Linux rows except as ratios;
- **the card**: `card/base-linux.png` (`source.html?linux`): the four Linux browsers, instructions and
  memory, the chained progress since round 0.

**The archive**: rounds 0-14, the macOS wall-time series, keep their page at `performance/macos/`
(`renderArchive`: report.zig's page under a banner that links back). Round 14's note says what its two
query rows' memory was: the collector's phase, not a regression (GitHub #319).

**Round 14L** is lane icount1's linux-1 window W1 (2026-12-10, `wpt-results/lanes/icount1/data/s1/`), which
timed main 9e612343f as `crane_base`, a lane's tip as `crane` and a byte copy of the base as
`crane_control`, all as round 0, beside Chrome 160.0.8195.19, Firefox 162.0, Lightpanda's 2026-12-10 nightly
and Ladybird Alpha 2026.50.0 (round 14's releases, their Linux builds), 5 runs. It is published through a
committed rule, never a hand edit (`perf_bench relabel`, relabel.zig):

```bash
perf_bench relabel --round=14 --drop=crane --rename=crane_base:crane \
  --build='crane:release: -Dwpt-runner-release -Dcpu=baseline (ReleaseSafe everywhere, C .trap, libc malloc)' \
  --build='crane_control:a byte copy of the measured console (an A/A within the run)' \
  --out=<linux rounds>/14/journal.jsonl W1-a.jsonl W1-b.jsonl
```

### The change of program

**What changed** (GitHub #549, lane norepl1 batch 3b; the user, 2026-12-16: "We need to completely get rid
of the repl"; [rulings norepl1-1, -4]): the suite times Crane's own binary, the browser that ships -
`crane <url> --proxy=direct --remote-debugging-port=off --mcp-port=off`, built by `zig build crane-release`
- where it timed the console, `repl <url> --proxy=direct --timeout=900000`, built by `zig build repl-exe
-Dwpt-runner-release`. Both are one source over one production graph; the crane links its DevTools and MCP
servers and starts neither with both ports off, logs the page's console and navigations as it runs, and is
ended by SIGTERM where the console was ended by the end of its stdin. That is a change of instrument, not of
Crane, and the published series marks it where it lands:

- **the progress charts break** at the first round whose Crane rows were timed as the crane
  (`report.zig` `programChanges`: the file name of a round's `crane` rows' binary changes from one round
  with Crane rows to the next; gc_bench rows and the controls aside), labelled "instrument change: repl ->
  crane" (`linux_report.zig` `programBreakLabel`), each break's label on a line of its own above the plot;
- **a note under the charts** (`report.zig` `writeProgramNotes`) says what changed and, from
  `instrument_steps`, the step itself: measured at ONE commit, the commit's release console as the base and
  its release crane as the tip, one Linux instruction window with the base's harness ([ruling norepl1-1]
  Q8), its instructions and wall time as geometric means of the crane over the console;
- **Crane against Crane**: the first daily round after the change times the day before's console as its
  control, and its line says the control is the retired console, so its figures hold the change of
  instrument as well as the day's merges.
- **every page that publishes Crane rows carries it** ([ruling norepl1-5]): the macOS page's progress charts
  (`report.zig` `writeProgress`) break and note it as the Linux page's do; Safari's week (`linux_report.zig`
  `writeSafari`) says from which week its Crane side is the crane; and the method line names the program the
  latest round timed.

**What stays** ([ruling norepl1-1] Q4): every console frozen before keeps its command line. A pin whose
binary's file name is `repl` (`engines.zig` `craneBinaryOf`) - an earlier round's drift control, the day
before's console in that first round, the step window's base - launches as it was timed, its stdin held
open; a console dir that lists `repl` and no `crane` (`window.zig` `retired_console_files`) is read as one.
A cost pair is two builds of one program: `perf_bench window` refuses the console against the crane of two
commits (it would read the step as the change's cost), and takes them at one commit with `--same-commit`,
where its log says `INSTRUMENT STEP`.

**What a commit's consoles are**: the freezes in `tmp/remote/` (costbase.sh, daily-cost.sh, daily-linux.sh,
safari-weekly.sh, console-store.sh) build and freeze what that commit's perf_bench times. The marker is
`tools/perf_bench/window.zig`'s line starting `pub const console_files = `: where it names `"crane.modes"`
the commit times the crane (`zig build crane-release perf-bench`, crane and crane.modes frozen), and before,
the console (`zig build repl-exe perf-bench -Dwpt-runner-release`, repl and repl.modes) - never build.zig's
`repl-exe` step, which outlived the switch until #549's batch 3a deleted the console ([ruling norepl1-4]; a
test in window.zig pins the line). Read it with `git show <commit>:tools/perf_bench/window.zig | grep '^pub const
console_files = ' | grep crane.modes`, never `grep -q` under pipefail (lesson
workflow-grep-q-under-pipefail-kills-the-writer-of-a-long-input.md).

**The step window** (one commit whose perf_bench launches both programs by their file names, both built in
one mirror):

```bash
crane-remote.sh --os linux <wN-l> 'zig build repl-exe crane-release perf-bench -j2 -Dwpt-runner-release -Dcpu=baseline --summary line && <freeze step-repl-<sha> (repl, repl.modes, perf_bench) and step-crane-<sha> (crane, crane.modes, perf_bench)>'
crane-pool.sh queue <server> <wN-l> job --est 90 --note '...' \
  '<bins>/step-repl-<sha>/perf_bench window --verdict=instructions --same-commit --steps=D,C \
     --base=<bins>/step-repl-<sha> --base-commit=<sha> --tip=<bins>/step-crane-<sha> --tip-commit=<sha> \
     --out=<out> --tree-head=<mirror>/tree.head --stop-file=<stop>'
```

Its out goes into the lane's evidence; its figures into `report.zig` `instrument_steps`.

**The step, measured** (lane norepl1, 1:46-2:53 AM ET 2026-12-17, `wpt-results/lanes/norepl1/evidence/step/`): at
b8c825f5e, both built in one mirror on linux-2, the whole suite at seven launches a side beside the builds - the crane
over the console, geometric means: instructions **1.0009** (197 workloads), wall time 1.0059 (200, reported, not
judged), and on the default pass, for information, steady 0.9927 and peak 1.0016; no instruction row above the bar,
and the instructions' mean / median |tip / base - 1| .0031 / .0001, an A/A's spread. The two programs retire the same
work: the series moves by the step's noise, and the break marks where the instrument changed.

## The daily Linux report, Safari's week, and the browsers on the servers

**The user's approval** (2026-12-10 8:26 PM ET, "yes"; [ruling linperf1-1]: linux-1 only, after the nightly releases
it; the gh-pages push from this Mac, never a key on the servers): /performance/ is published every day from Linux,
and Safari's section every week from a Mac. The scripts are pool tooling (`tmp/remote/`, outside git):

| When (US Eastern) | Where | What |
|---|---|---|
| 2:30 AM daily | linux-2, systemd user timer `crane-daily-linux-build` | `daily-linux.sh build`: ONE job on linux-2's keeper - main from GitHub into its own clone, the release console for `-Dcpu=baseline` with perf_bench, frozen (SHA256SUMS, BUILD_INFO `host=linux-2`), the pages (`tests/perf`) and the first-parent merges since the last round beside it, copied byte for byte to linux-1 and checked there - never into a window: while linux-1 is closed (`~/crane-pool-closed`) the copy waits, up to 90 min, then ALERTs and no round runs that day. Main that has not moved builds nothing |
| 4:00 AM daily | linux-1, systemd user timer `crane-daily-linux` | `daily-linux.sh enqueue`: ONE short window on linux-1 (est 170 min), drained like any window, after the nightly's hold; another window there, or a job, goes first and the round starts after it |
| in the window | linux-1 | `daily-linux.sh run`: today's console (`crane`; a newest console over 20 h old is the day before's: no round, never a stale one) against the console built before it (`crane_control`), Chrome, Firefox, Lightpanda and Ladybird from `~/crane-browsers` (each checked against its sha256 first), 5 runs, Lightpanda skipping `frames.html`, `storage.html` and `observers-mutation-deliver.html` (`perf_bench run --skip=lightpanda:<page>`: it hangs to the page's timeout there); the journal into `~/crane-perf/linux/<round>/` with its `note.txt` (the merges); the report rendered (`perf_bench report --journals=~/crane-perf/linux --archive=~/crane-perf/macos --safari=~/crane-perf/safari`); one events line |
| 5:00 AM Sundays | macos-1.local, LaunchAgent `com.crane.safari-weekly` | `safari-weekly.sh enqueue`: ONE short window on macos-1.local (est 100): main's apple_m1 console, built in the window, and Safari, 5 runs, the suite but `blob.html` (Safari hangs there); the journal into `~/crane-work/safari-weekly-bins/week-<date>/` |
| 7:00 to 10:00 AM daily, hourly | this Mac, LaunchAgent `com.crane.perf-publish` | `perf-publish.sh run`, which does nothing while linux-1 is closed for a window (the daily round's own included; the next hour publishes): Safari's newest week carried to linux-1's store, the report rendered again there, `performance/` fetched into the dedicated worktree `.claude/worktrees/gh-pages-perf` (detached at origin/gh-pages), committed ("performance: round <n>L (<date>)") and pushed (a rejected push: fetch, rebase, three tries), and the Pages build checked (`gh api .../pages/builds/latest`, a build asked for when it lags) |

Each step's end is one events line through its host's keeper (the relay copies it into held-files.md): a note with
the round's headline, or an ALERT naming what failed. The rounds are numbered on from 14L: a daily round is the last
round + 1, labelled `<n>L`, its note generated from the merges.

**Logs and stopping.** The build job's and the window's output are the keeper's job logs on their hosts
(`~/crane-work/daily-linux-build/tmp/crane-pool-run-<jid>.log` on linux-2, `~/crane-work/daily-linux/tmp/...` on
linux-1, the round's own `run.log` and `report.log` beside its journal under `~/crane-work/daily-linux/tmp/round-*`);
Safari's under `~/crane-work/safari-weekly/tmp/` on macos-1.local (the LaunchAgent's own in
`~/crane-safari-weekly/launchd.log`); the publisher's in `tmp/remote/pool/perf-publish/` on this Mac. To stop: a timer,
`systemctl --user disable --now crane-daily-linux-build.timer` (linux-2) or `crane-daily-linux.timer` (linux-1); a
LaunchAgent, `perf-publish.sh agent uninstall` (this Mac) or `launchctl bootout gui/$(id -u)/com.crane.safari-weekly`
(macos-1.local); a queued job or window, `crane-wq.sh drop <owner>` on its host (owners `daily-linux-build`,
`daily-linux`, `safari-weekly`); a round already timing, `touch ~/crane-work/<owner>/STOP` (perf_bench's
`--stop-file`: it stops between launches).

**The browsers on the servers** (the user, 2026-12-10 8:31 PM ET: permanent, version-pinned copies in
`~/crane-browsers` on linux-1 and linux-2, the user's home only, nothing system-wide; upgraded only on purpose):
`tmp/remote/crane-browsers-linux.sh`, run on each server:
- `install`: Chrome for Testing (linux64), Firefox (the linux-x86_64 release), the Lightpanda nightly
  (`lightpanda-x86_64-linux`, by its fixed download URL: the GitHub API answers 403 to the servers' unauthenticated
  calls) and the Ladybird Alpha AppImage (its sha256 checked against `download.ladybird.org/releases.json`, then
  extracted: the browser and `ladybird-driver`). The first install takes round 14L's releases (Chrome 160.0.8195.19,
  Firefox 162.0, Ladybird 2026.50.0; Lightpanda's rolling nightly as of that day);
- `~/crane-browsers/PINS`: one line per browser (version, binary, sha256, the pin's public build text, WebDriver,
  source URL); `~/crane-browsers/HISTORY`: every install and upgrade with its time;
- `verify` (every binary against its sha256: the daily window runs it first), `check` (the newest each source
  offers: exit 10 when one is newer - a decision, never automatic), `upgrade <browser> [<version>]` (installs it,
  moves its PINS line, records the change in HISTORY), `pins <dir>` (perf_bench's `.pin` files), `prune`.
Every row of a round names its browser's version and binary sha256, so the page names exactly what ran.

## The browsers on macos-1.local

Each browser is pinned under `~/crane-browsers/` with a setup script that checks for an update
and installs it, writing the browser's `.pin`: Chrome for Testing (stable, with chromedriver),
Firefox (the latest release, with geckodriver), Lightpanda (the newest nightly from its GitHub
releases), Ladybird Alpha (the official macOS arm64 `.dmg` from
`https://download.ladybird.org/releases.json`, notarized by `KQT83NTQL8`, never a source build;
pinned at `2026.47.8`, commit `0be55a57cc07`, `.dmg` SHA-256 `a7d9b83e900b1001...`, installed
under `~/crane-browsers/ladybird-alpha-2026.47.8/` and managed by `~/crane-browsers/ladybird-setup.sh`;
rolling-channel auto-updates held via `SUEnableAutomaticChecks=false`, `SUAutomaticallyUpdate=false`,
and per-profile `config/Settings.json`, with its `Ladybird` binary SHA-256 verified on every run;
every workload in `suite.json` (61/61) and `elements.json` (6/6) runs `ok` with none unsupported;
performance matrix only — never part of golden rule 2's majority and no WPT column), and Safari (the
installed version; `softwareupdate --list` only - an update needs the admin password and a
restart, so it is reported to the user, never installed unattended). The user's rule: check daily
and before each round; an updated browser's benchmarks are re-run as a new data point, and the
report shows each browser's history by version.
