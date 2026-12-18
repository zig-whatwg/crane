---
paths:
  - "tests/wpt/**"
  - "tests/wpt_runner/**"
  - "tests/wpt_0_1_worklist.txt"
  - "tools/wpt*"
  - "tools/wpt*/**"
  - "wpt-results/**"
  - ".claude/worktrees/*/tests/wpt/**"
  - ".claude/worktrees/*/tests/wpt_runner/**"
  - ".claude/worktrees/*/tests/wpt_0_1_worklist.txt"
  - ".claude/worktrees/*/tools/wpt*"
  - ".claude/worktrees/*/tools/wpt*/**"
---

# The WPT workflow

Moved verbatim from AGENTS.md (2026-11-03). The core keeps each rule as one line and points here. Claude Code loads this file for the paths above; Codex and a Bash read find it through the core's index.

### Fixing a WPT failure

```bash
zig build wpt -- <path/to/test.html>
```

1. **Isolate.** Comment out every other test in the file, leaving only the
   failing one. Confirm it fails.
2. **Fix it.** Verify the isolated test passes.
3. **Uncomment everything.** Re-run the whole file. This is not optional —
   tests interact, and shared state shows up only here.
4. **Commit** fix + test together.

Isolated or custom tests live in `tests/wpt/crane/`.

### Keep the progress report current

The full gate text, with every exemption kind and its date (Moved here from AGENTS.md on 2026-11-27 so that file stays under the 24 KB cap some agent harnesses put on rules files; AGENTS.md keeps the one-line rule.)

**The 0.1 gate: no file in the worklist blocks.** A file blocks when it times out, errors or crashes, or finishes OK with none of its subtests passing; a file only ALL THREE browsers intentionally deviate on is exempt, and so is a file that fails identically in all three because of a test bug filed upstream, until that bug is resolved (the user, 2026-11-08), a file whose every failure is geometry no renderer answers yet (`needs-renderer`, the user, 2026-11-09: it still runs and shows on the site, and stops being exempt when a renderer exists), a file that fails only because the platform has no decoder for its media (`needs-decoder`, the user, 2026-11-18: until a video-capable platform runs WPT), and a file that blocks although Crane's result is the one golden rule 2 says is correct - it equals, subtest by subtest, the browser majority's, or a recorded ruling decides it (`follows-majority`, the user, 2026-11-18: "Add the exemption kind"; it comes off when the browsers change), and a file that tests a feature only ONE browser ships, whose remaining failures hinge on a mechanism where Crane does what the other two browsers and the spec do (`single-shipper`, the user, 2026-11-21: e.g. render-blocking-status-link - only Chrome ships renderBlockingStatus, and its last key needs Chrome-only in-body parser-blocking stylesheets; it comes off when a second browser ships the feature); each is listed with its evidence in `tools/wpt_gate_exemptions.txt`.

**The 0.1 gate: no file in the worklist blocks.** A file blocks when it times
out, errors or crashes, or when its harness finishes (OK) but none of its
subtests passes (`NONE-PASSED`, `gate_status` in `tools/wpt_progress.py`). "OK"
says only that the page ran to its end; 1,053 files were OK with nothing passing
when this rule was added (2026-09-30). Report blocking files by this rule, and
beside the headline subtest rate report the rate outside `encoding/` and the mean
per-file rate, which the page prints: `encoding/` holds most of the subtests.
One exception (the user, 2026-10-17): a file whose failures exist because ALL
THREE browsers intentionally deviate from the spec - golden rule 2's "all three
intentionally declined" case, each browser with evidence of intent - is omitted
from the blocking count. Each such file is listed with its evidence (the
wpt.fyi results and the standards position, WontFix bug or objection per
browser) in `tools/wpt_gate_exemptions.txt`, which `tools/wpt_progress.py`
reads and the page shows as its own group. A file every browser merely fails,
or that only some browsers decline, is NOT exempt.
A second exception (the user, 2026-11-08): a file that fails IDENTICALLY in Chrome,
Firefox and Safari because of a test bug filed upstream (a web-platform-tests
issue or PR) is omitted from the blocking count until that bug is resolved; it is
listed with the upstream issue and each browser's wpt.fyi result, and revisited
when the issue closes (the exemption ends then). The integrator files the upstream
issue itself (the user, 2026-12-02: "always file issues upstream if you can");
where only the user can file (a tracker needing their own account, such as
issues.chromium.org), the integrator writes a prompt for the user's browser agent.
A third exception (the user, 2026-11-09, choice (b)): a file whose EVERY failing
subtest fails only because no renderer answers geometry - Crane computes no box
itself; geometry is a read on the rendering engine the compiled-in platform plugs
in (docs/platform-protocol.md 6.9), and the default platform has none - still
runs and shows on the site, but does not block 0.1 until a renderer exists
(`needs-renderer`, its own group on the page). Its evidence is the failing
assertion and why it needs a layout box (e.g. getImageData(0, 0,
img.clientWidth, img.clientHeight) throws IndexSizeError when clientWidth is 0),
derived from a production run's messages and checked by hand. A file that also
fails for any other reason is NOT exempt.
A fourth exception (the user, 2026-11-18 2:36 PM ET, "Add the exemption kind"): a
file that blocks although Crane's result is the one golden rule 2 says is correct,
so no code change in Crane can clear it - Crane's result equals, subtest by
subtest (the same status and the same failing assertion), that of at least two of
Chrome, Firefox and Safari, or of the browsers a recorded ruling follows (the
user's, or the golden-rule-2 case that decides it: a newer spec one browser ships,
a mechanism-by-mechanism majority) - is `follows-majority`, its own group on the
page and the site ("Exempt: Crane follows the browser majority"), never blocking.
Each entry cites every browser's result on the aligned stable wpt.fyi runs at
Crane's own WPT revision, the browsers Crane matches, the ruling when there is
one, and when it is revisited; it comes off when the browsers change (or when
Crane's result moves: the progress page flags that). NOT this kind: a file Crane
fails like only one browser with no ruling, fails at another step than the
browsers it would cite, or fails a subtest the majority passes.
A fifth exception (the user, 2026-11-18 2:53 PM ET): a file that fails ONLY
because the platform WPT runs on has no decoder for its media - a wait on
canplay, stalled or playing that never settles, or a typed `<source>` skipped
because canPlayType answers "" - is exempt like needs-renderer until a
video-capable platform runs WPT (`needs-decoder`, its own group; its evidence is
the media the test needs and the failing assertion). A file that also fails for
any other reason is NOT exempt.
When a generation sweep lands in `wpt-results/<label>/`, append its line to
`tools/wpt_generation_hosts.txt` (`<label> <host> <os>-<arch> <runners>`) before
regenerating the site; an unlisted run shows "not recorded for this generation".


`wpt-results/progress.html` is how the 0.1 gate is watched. It is regenerated
from journals, and only from `wpt-results/*.jsonl` and
`wpt-results/<label>/*.jsonl` - ONE directory deep: it keeps the latest record
per file, ordered by the journal file's mtime, and accumulates them in
`tmp/wpt-progress-state.json`. A run whose journal lands anywhere else - a
scratchpad, `tmp/sweepNN/`, `wpt-results/<label>/<area>/` - never reaches the
page, and nothing says so: the headline simply does not move.

After every feature commit:

1. **Put main's WPT runs where the report reads them - and only main's.** A run
   of main (a sweep, or the integrator's targeted run after a merge): point
   `--output` at `wpt-results/<label>/` (e.g. `wpt-results/sweep-<short-sha>/`),
   or copy its `journal*.jsonl` there afterwards with `cp -p` - `-p` keeps the
   mtime, and the mtime decides which result is latest. Several runs under one
   label go side by side as `journal.<area>.jsonl`, never in subdirectories.
   **A lane's run (any branch that is not main) goes to `wpt-results/lanes/<label>/`**,
   which the report never reads: it takes the newest result per file, so a
   branch's run replaces main's - on 2026-10-04 a lane's full A/B, on a branch
   without main's IndexedDB merge, made a generation 25,000 subtests lower than
   main's own sweep ([lesson](../../docs/lessons/workflow-a-branchs-wpt-run-replaces-mains-in-the-report.md)).
   **A sweep brings its result streams too:** concatenate its
   `full/chunks/*/journal*.wptreport.jsonl` into `journal.wptreport.jsonl` beside its
   `journal.jsonl`. The site's file pages list each subtest's status and failure message only from
   the stream beside the journal that supplied the file's counts; without it, every page shows
   counts alone (generations 83-111 did). Delete the previous sweep's stream when the next lands.
2. **Regenerate:** `zig build wpt-progress -j2 --cache-dir ~/Library/Caches/crane-z16-cache`.
   `wpt-progress` also regenerates Crane's public results site
   (tools/wpt_site/generate.zig, published at https://crane-casa.github.io/crane/) into
   `wpt-results/site/`, and when that is the `gh-pages` worktree it commits there as
   "results: generation <n>, Crane <sha>". Push `gh-pages` with main
   (`git push origin main gh-pages`). `zig build wpt-site -- --out=<dir> --no-commit` writes
   a copy anywhere.
3. **Report the headline** - blocking files and passing subtests from the page -
   in your summary.
4. **Keep the roadmap current.** The same page renders the engine roadmap from
   `docs/roadmap.toml`: the shared infrastructure to finish before feature
   areas go to parallel agents, the prerequisites for that, and the areas to
   hand out. When a commit moves a roadmap item, flip its `status` and add the
   commit to its piece's `progress`. Write no numbers there - the page measures
   blocking files per area, retained heap per file and unpushed commits itself.

And at least once per working session, or every few feature commits: a full
worklist sweep at HEAD, from a frozen copy of the runner, into
`wpt-results/sweep-<short-sha>/`, then regenerate. Targeted runs keep the areas
you touched current; only a sweep catches what moved elsewhere.

### The two runs: production and bug-finding

**WPT runs Crane only in its production configuration** (the user, 2026-11-09: "I want our WPT to only ever run Crane with the exact same configuration and memory setup that Crane would have running in a production environment. We should never special case something" - "architect ours like the way browsers do it"): two builds of one tree. The PRODUCTION run, `wpt_runner` (`zig build wpt-runner`), is the release console's build and platform graph exactly, and it alone feeds generations, the site, A/B pass counts and every timing. The BUG-FINDING run, `wpt_runner_bug_finding`, adds detection only (debug allocator, poison-on-free, Debug checks, the full C sanitizer). It is never published or timed; its gate is no crash, poison read, leak or assertion, and any subtest that differs between the two runs is a bug, listed with an owner in `tools/wpt_build_differences.txt`, which only goes down (.claude/rules/wpt-workflow.md). (Moved here from AGENTS.md on 2026-11-27 so that file stays under the 24 KB cap some agent harnesses put on rules files; AGENTS.md keeps the one-line rule.)

**WPT runs Crane only in its production configuration, the way browsers run
it** (the user, 2026-11-09, 15:38 ET: "I want our WPT to only ever run Crane
with the exact same configuration and memory setup that Crane would have
running in a production environment. We should never special case
something."; 15:40 ET: "ok then we should architect ours like the way browsers
do it"). wpt.fyi scores the browsers' SHIPPING builds. Chromium's and
Firefox's own CI also run WPT on debug, AddressSanitizer and TSan builds,
which never feed a score: their expectations carry per-build conditions
(Firefox metadata's `if debug:` / `if asan:`, Chromium's `[ Debug ]`). Speed
is measured only on release builds. Crane does the same with two builds of one
tree (`tests/wpt_runner/build_mode.zig` `RunnerBuild`, pinned by its tests):

- **The PRODUCTION run: `wpt_runner`** (the `wpt-runner` step). It is Crane
  exactly as its own browser, the release console, runs. Every part is
  ReleaseSafe, the C code is at ReleaseSafe's own sanitizer (`.trap`), it
  allocates with libc's malloc (the allocator the console passes to
  Browser.init), and it links the console's platform graph (linux, darwin),
  the very graph the release console links. It has no poisoning, no debug
  allocator and no test-only hooks, and its banner says so. **It alone
  feeds:** generation sweeps and the progress site, every lane A/B's pass
  counts, cost pairs, perf pairs and every timing gate. Its journal records
  carry `"build":"production"`.
- **The BUG-FINDING run: `wpt_runner_bug_finding`** (the
  `wpt-runner-bug-finding` step). It is the same product on the same platform
  graph with detection added. Crane's modules keep `-Doptimize`'s Debug (the
  refcount ledger, the isolate cleanup validation, the teardown-hold checks).
  The C code runs under the full sanitizer. The allocator is the leak- and
  double-free-detecting one with poison-on-free (`CRANE_POISON_FREES`,
  `CRANE_LEAK_FILES`, `CRANE_LEAK_TRACES` and `CRANE_REFCOUNT_*` live here
  only), and its children start with libc's own scribble (`MallocScribble=1`
  on macOS, `MALLOC_PERTURB_=85` on glibc). Its Browsers poison a freed
  platform-object state block and hold it in a quarantine before reuse
  (`BrowserConfig.poison_freed_state`; 1 MiB per Browser, lane uaf1), so a
  liveness test of a freed node block and a write into a quarantined block
  are panics there. It runs the same worklist and is
  **never published and never timed**: `tools/wpt_progress.py` refuses a
  journal whose records say `"build":"bug-finding"`. **Its gate:** no crash,
  no poison read, no leak, no bad free, no panic or failed assertion, no
  refcount or ownership violation.
- **A subtest whose result differs between the two runs is a bug**, never
  accepted silently (flakes are bugs). The `wpt-build-compare` step
  (`-- --production=<dir> --bug-finding=<dir> --log=<bug sweep.log>`,
  `tests/wpt_runner/build_compare.zig`) checks the gate and every difference
  against `tools/wpt_build_differences.txt`. That file is Firefox-metadata
  style: one line per known difference, with an owner and its evidence. It
  only goes down: a difference no longer seen must be removed, and a new one
  fails the comparison until it has an owner and the integrator's OK.
- **A generation is both runs** (the integrator's `freeze-gen.sh` and
  `gen-sweep.sh`): the production journal goes to `wpt-results/<label>/` and
  the site; the bug-finding summary (`compare.txt`) goes to the held-files
  report. The first production generation carries the history's one-time
  marker, "configuration change: production build", and from then on each
  generation's line in `tools/wpt_generation_hosts.txt` records the host's
  font set (`fonts=<hash>`): the production run takes its fonts from the host,
  as a browser does.
- **WPT's own needs reach Crane the way they reach a browser.** The page
  fetches testharness.js from `wpt serve`. At /resources/testharnessreport.js
  the server serves the runner's own report through a config alias, as
  wptrunner serves its own (environment.py, `get_routes`). A runner refuses a
  server that serves the stock file. WPT's certificate authority goes in
  through the console's own `--ca-bundle` option (BrowserConfig.ca_bundle_path),
  and host names resolve through the host's resolver (/etc/hosts, as Safari
  does). testdriver goes the same way (GH #283): at
  /resources/testdriver-vendor.js the server serves the runner's vendor file -
  wptrunner's own message-queue.js and testdriver-extra.js, which wptrunner
  serves with testdriver.js - and the runner is an in-process WebDriver client
  of Crane's shipped remote end (src/webdriver), running wptrunner's executor
  loop (tests/wpt_runner/testdriver_client.zig: the resume script through
  Execute Async Script, each action as WebDriver commands, the answer by
  `window.postMessage`). No realm gets a native of the runner's: a page's
  realm is the shipped browser's. The pool hosts' persistent servers alias
  both files from main's tests/wpt_runner/resources.

**For a lane:** pass counts and timing come from the production runner, on
both sides of an A/B. **A batch that touches memory, object lifetime,
teardown, the engine adapter or the event loop also runs a bug-finding sweep
of the same directories** and reports its gate and its differences from the
production run. It never reports bug-finding pass counts as results.

### A lane's A/B: `wpt_ab`

**Every lane runs its targeted or full A/B with `wpt_ab`** (`tests/wpt_runner/ab.zig`, lane
tool1-ab, 2026-11-25), the one committed A/B runner. The per-lane `ab.sh` / `abfull.sh` copies are
retired. It is the tip's frozen `zig-out/bin/wpt_ab` (`zig build wpt-ab-exe`, frozen beside the
runners), queued as an `ab` window from the lane's mirror:

```bash
crane-pool.sh queue linux-1 <mirror> ab --est <min> \
  '<bins>/tip-<sha>/zig-out/bin/wpt_ab --tip=<bins>/tip-<sha> --tip-commit=<sha> \
     --base=<bins>/base-<sha> --base-commit=<sha> --wpt-root=$PWD/tests/wpt --measure=$HOME/crane-measure.sh \
     --out=<bins>/ab-<sha> --dirs=<prefix,...> --crane-tests=<crane/...> --label=<lane> --stop-file=<bins>/STOP'
```

- **Sides:** two frozen dirs, `--base`/`--tip`. Each holds its runners and a SHA256SUMS over them,
  in `<dir>/zig-out/bin` or flat, plus `worklist.txt`, `wpt_build_differences.txt` and a
  `BUILD_INFO` naming its commit. The side the bug-finding runner runs (the tip) also holds its
  tree's `wpt_handle_leaks_baseline.txt` (the runner's `--handle-baseline`) and
  `wpt_handle_unsettled.txt` (wpt_build_compare's `--unsettled`): the runs' directory is the WPT
  tree, which has no tools/ (lane gate2, 2026-11-27). Alternatively the base is a frozen generation
  (`--base-generation=~/crane-frozen/main-<sha>`): its full run is read for the listed files, only
  the tip runs, the tip retries failures as the generation did, and the tree defaults to the
  generation's.
- **The list:** `--dirs` (the tip's worklist under those prefixes) or `--full` (the whole
  worklist, run as a `crane-measure.sh sweep`), plus `--files`, `--crane-tests` and `--extra-dirs`
  (test files outside the worklist).
- **An empty list is refused at every step.** A runner given no file runs every test of the tree:
  hard1-usp's url/ window ran the whole tree as "timers" for 70 minutes. The `timers` step takes
  the html/webappapis/timers/ files of the WHOLE worklist and skips, with a line, when there are
  none.
- **Steps** (`--steps`, default `ab,bug,rerun,timers,verify`):
  - `ab`: both sides over the list, then:
    - each side's records counted against the list (a record per listed file, none twice, none
      unlisted; otherwise INCOMPLETE, exit 4, no verdict);
    - each side's OK/ERROR/TIMEOUT/CRASH, blocking files and passed subtests from the records;
    - every file and subtest that changed;
    - `changed.txt`.
  - `bug`: the tip's bug-finding runner and `wpt_build_compare`.
  - `rerun`: the changed files `--reruns` times on each side.
  - `timers`: `--timers` times on each side, crashes counted.
  - `verify` (and `verifybase`): `--repeat=10 --verify` over the Crane tests and the changed files.
- **Exit:** 0 clean; 1 a finding (a file that lost subtests, a newly blocking file or new crash, the
  bug-finding gate, an unstable verify), each named in the report, the ruling the integrator's;
  2 an input check; 3 STOP; 4 incomplete. Every START/END line is 12-hour US Eastern from the
  clock.

**Main's side runs once per base point and is shared** (the user's decision, 2026-12-09 8:42 AM ET,
"go 1+2"; lane abfast1, [rulings abfast1-1, -2, -4]). Why: A/B windows run one at a time per Linux
host, and each ran BOTH sides over its list while the base was the same main for every lane that
merged it in the same hour; on the night of 2026-12-08 linux-1 held about 3 hours of queued A/Bs. A
side's time is its list's summed wall time over the runners (snap1's full base: 8,333 s over 16
runners, 8.7 min), so the base is about a third of a window (base 9, tip 8, bug-finding 9, the rest
1-2 minutes for a full list).

- **Base points.** After each merge round main names a base point in held-files.md and freezes it
  (`tmp/remote/abbase.sh freeze <sha>`: main's production `wpt_runner` built ONCE on Linux and the same
  bytes copied to each Linux A/B host - two builds of one commit are different binaries). A lane merges
  main AT the base point before its A/B; a later merge of main still stands for the A/B by merge_gate's
  MAIN-ONLY rule.
- **The store** is `~/crane-abbase/<sha>/` on each Linux host: `frozen/` (the base side, a frozen dir
  wpt_ab checks as any other), `parts/NNN/` (base runs: each a journal and its result streams) and
  `MANIFEST`, which names for each file the part that holds its run. A run is keyed by the host (the
  `--pair` rule: never compare runs of two hosts), the store's one frozen runner, the runner count
  (`r16`), the file's served bytes (sha256) and its fingerprint: the host's font set (`fc-list`, or the
  font files fontconfig would find), the harness files, and for a Crane test the Crane helpers
  (`crane/resources/`). A file whose bytes or fingerprint moved is run again.
- **`wpt_ab --base-shared=<main sha> --store=$HOME/crane-abbase`** in place of `--base`: the window
  reads every compared file the store holds, runs the rest on the store's runner FIRST and adds them
  as a new part (the first lane on a base point runs its whole base, as before; the next reads it), then
  runs the tip. Lane cwl1's ADDED rule applies against `frozen/worklist.txt`.
- **Fairness:** the stored base ran at another time, so every file the comparison changed is run
  again on BOTH sides inside the lane's window (`--reruns`, default 3, at least 1), from the store's
  runner. A stored record that EVERY in-window base run contradicts (status or passed count) is
  STALE: the first in-window base run stands in for it, and the window's SHARED BASE section (after
  THE A/B block and ADDED) names it. The verdict stays STRICT ([ruling abfast1-2]): a loss against the
  base still needs a ruling or a timing-bound disposition, as before. Measured before the change: two
  runs of main 5a4bfd4a7 on linux-1 an hour apart, two different builds of it, differed in one file of
  3,981 - service-workers/service-worker/navigation-timing-extended.https.html, the known
  timing-bound one.
- **`--sample`** adds the fixed 1-in-4 sample of the tip's worklist (`awk 'NR%4==1'` over its
  non-comment lines: about a fifth of a full side's time) to a targeted list.

**Which files an A/B runs is the A/B map's, and merge_gate holds the list to it** (the same
decision; lane abfast1, [rulings abfast1-3, -4]). `tools/merge_gate_ab_dirs.txt`, read at the merge
base through `tools/ab_dirs.zig` (the cost-row map's design: `<path pattern> TAB <worklist prefixes |
* | - | none> TAB why`, first match wins), maps each changed path:

- `*` WIDE, the whole worklist (`--full`): the runner and its list, build.zig and the build files,
  the engine adapter, the Browser and its event loop, the bindings' core and codegen, the DOM's core
  (nodes, trees, events, documents, navigables, about 40 named files), src/html's script, parser,
  navigation, window and workers, the platform's adapters, posix and curl, url, infra, base, process;
- prefixes: every other area, by its files (impls and generated interfaces by name, the rest of
  src/dom file by file, src/html's feature files);
- `-` the sample alone (a file the runner links that no directory is its own), `none` no A/B (a
  file no runner on the A/B hosts links: another OS's adapter, another engine, the runner's unit tests);
- a path no line names (docs, specs, `*_test.zig`, tools outside the runner) needs no A/B and no
  `ab-waived` ruling.

A targeted A/B's list is the matched prefixes' worklist files, `--sample`, and the Crane tests the
lane's tests/wpt gitlink changes (read through the submodule: a changed Crane test by name, a changed
Crane helper all of crane/, any other WPT file - an update of the tree - the whole worklist).
`merge_gate --ab-plan --tip=<sha>` prints the wpt_ab options. An A/B made at an earlier tip than the
lane's is held to the sample (or, WIDE, the whole worklist) of the worklist at its own tip, where wpt_ab
drew it, and to the lane's mapped directories (a WIDE plan's too) and Crane changes at the lane's tip: a
file main added to the worklist after the A/B outside those areas is main's, gated by its own lane's
A/B, and needs neither a rerun nor an `ab-waived` ruling (lane mgpair1, GitHub #600, [ruling
mgpair1-1]). merge_gate refuses an A/B whose
`list.txt` (copy it beside `ab.log` into evidence/) lacks a file the diff needs, or is not the list the
A/B ran (wpt_ab logs its sha256), and an A/B whose base is not its tip's merge base with main (or a
commit that differs from it only in docs: an older base counts main's own changes as the lane's, or
hides a loss of something main fixed since) unless main rules `ab-base` for it - `<id>\tab-base\t<the
A/B's tip>\t<its base>\t<why>`, when main's later non-docs paths are disjoint from the lane's diff and
from the A/B's list ([ruling abfast1-8]; with a shared base a rerun at the merge base is cheap, so the
strict default stands). A lane may always run more. `zig build test` holds every
worklist directory (html/, css/ and dom/ to their second level) to a targeted line and every prefix to
a worklist file (`zig build test-ab-dirs`).

Replayed over the 62 lane A/Bs of 2026-12-01 to 12-09: the brief's first WIDE set (all of src/dom,
src/webidl, src/browser, src/html, the build files) made 57 FULL, the map above 54, where 26 had run
FULL. Most of the rest touched what the old written rule already sent to FULL (the engine adapter,
the event loop, codegen output, the curl kit's build): the map enforces it. The time comes from
sharing main's side: on linux-2, a store read in place of a base run took stylerecalc1's 6,162-file
window from 5 to 3 minutes and snap1's full one from 18 to 8, with the original verdicts.

### The runner's build modes

**The production runner's modes are the release console's** (above):
ReleaseSafe throughout. **The bug-finding runner is built optimized,
ReleaseSafe** (the user, 2026-10-11). Zig optimizes a compilation at its root
module's level, so the `wpt-runner-bug-finding` step puts ALL of its Zig
through LLVM's O3 pipeline. v8_wrapper.cpp and its own libcurl, mbedTLS, zlib
and nghttp2 build at -O2, with the full C sanitizer, so a failed check names
itself as it does in Debug. Crane's modules keep `-Doptimize`'s `builtin.mode`
(Debug), so the refcount ledger, the ownership checks and the cleanup
validation stay. Each banner names its build: `wpt_runner: the PRODUCTION run`
or `wpt_runner_bug_finding: the BUG-FINDING run`. gc_bench is built in the
bug-finding root's mode (or the release build under `-Dwpt-runner-release`).
The snapshot generator and every unit test stay Debug: the `test` step builds
neither runner nor gc_bench.

- **The price is the compile.** Each runner is one ReleaseSafe compile of the
  whole tree: on Zig 0.17 about 12 min and 20.5 GB cold. Build only the one a
  step needs.
- **`-Dwpt-runner-optimize=Debug`** (or an explicit `-Doptimize=Debug`)
  builds a Debug bug-finding runner and gc_bench. Use it for red/green
  iteration and for a diagnosis. `CRANE_LEAK_TRACES=1` traces need it:
  optimized, an allocation inlined into its caller is traced from that
  caller's return address, so the trace names no allocation site, and the
  runner says so when it starts. The production runner has no Debug variant:
  it is always the release console's build.
- **An A/B compares runners built in the same mode as its baseline.** Main's
  baselines are production runs from the first production generation on, and
  generation 213 and earlier were the hybrid runner (ReleaseSafe root, Debug
  Crane modules, the debug allocator, the testing platform). Between modes,
  timeouts move. A release build folds identical functions and merges equal
  constants: an identity built on either is Debug-only
  ([lesson](../../docs/lessons/debugging-equal-constants-share-one-address-in-a-release-build.md)).
