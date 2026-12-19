# Working on Crane: the details behind AGENTS.md

Moved verbatim from AGENTS.md (2026-11-03). The core keeps each rule as one line and points here.

## What Crane is: the details

A web platform engine in Zig. ~1M lines, 6,300+ files. V8 for JavaScript via a
hand-written C++ FFI wrapper (`src/runtime/engines/v8/v8_wrapper.cpp`, ~9.8k
lines).

Subsystems in `src/`: browser, dom, html, css, selector, fetch, streams, xhr,
websocket, service_worker, storage, cookiestore, csp, trusted_types,
permissions, webdriver, intl (CLDR), url, encoding, mimesniff, infra, webidl,
file, fs, quirks, referrer_policy, urlpattern, console, hr_time, platform,
js_bindings.

The WebIDL surface is **generated** from 341 official IDL files into 1,263
interfaces, with 1,270 hand-written impls behind them.

Layout is a pluggable backend (`src/platform/layout_backend.zig`) — Crane is the
web platform, the host supplies pixels. It links for `aarch64-ios`.

Conformance is judged by WPT (`zig build wpt`), not by our own tests.

So **"framework X does not use this" is not a reason to leave something out**,
and neither is it a reason to stop halfway through an algorithm. That criterion
was used by mistake early in this work and produced two real defects: an
`addEventListener` options flatten that handled only the boolean form because
"React passes booleans", which made `addEventListener(t, fn, 2.3)` register as
a bubble listener when the spec says capture; and `navigation-api/` excluded
from the WPT worklist on the grounds that React and Phoenix do not need it.
When in doubt, implement what the spec says and let WPT report the gap - and
where the spec text and the browsers disagree, golden rule 2 decides: the
browsers win, unless they are only behind a newer spec.

**Stuck on HOW to implement something? Read an engine that already has.**
The specs say what; V8, WebKit, Blink and Gecko show how, and every problem
this engine meets - wrapper lifetime, handle ownership, teardown order, event
dispatch, parser state - was met and solved there first. Read them BEFORE
designing a mechanism, not after a theory has failed:

**Compare all three, then choose for Crane** (the user, 2026-12-16 12:30 AM ET: "why not cite all of the browsers on what would be best for Crane?"). For an engine-internal design - anything a page cannot observe: threading, ownership, teardown, caching, process or renderer lifetime, data structures - read how Blink, Gecko and WebKit each solve it, compare them, and choose (or combine) what fits Crane's own architecture: one process with a thread per Browser, not a process per renderer; a reference-counted DOM; a renderer behind the platform layout protocol; Zig with an engine adapter. The commit or design note cites all three and says why the choice fits Crane. "Chrome does it this way" alone is never the reason. Web-observable behaviour is still decided by the spec and the three-browser majority (golden rule 2), and Chrome-defined surfaces (CDP, chrome-devtools-mcp parity) still follow Chrome.

**Read the research too** (the user, 2026-12-17 11:31 PM ET: "also consider any academic research. There may be solutions that vendors haven't implemented in academic research that would be best for us"). Before choosing a design, search the academic literature for the problem as well: papers and theses in the venues where browser, language-runtime and systems work is published (PLDI, OOPSLA, ISMM, ASPLOS, OSDI/SOSP, USENIX ATC and Security, WWW, IEEE S&P, CCS, NDSS; arXiv; the engines' own published papers). Weigh a published approach on the same terms as the three engines' designs: correctness, what real pages and agents need, security, performance, simplicity, and how it fits Crane's architecture. A design no browser ships can be the best one for Crane (golden rule 2 already allows departing from every browser); where a lane takes one, the design note cites the paper (authors, title, venue, year) beside the three engines and says why it fits Crane better, and a spec-observable departure gets its docs/deviations.md line as usual. Say so too when the search found nothing that beats the engines.


| Question | Where |
|----------|-------|
| V8's contract for an API (handles, weak callbacks, embedder roots, CHECKs) | `jsengines/v8/include/*.h` - V8 13.1 (the linked prebuilt), local; the doc comments ARE the contract. Source: `jsengines/v8/v8/` is a full checkout at a NEWER V8 (14.6 on 2026-10-19): read the linked version with `git -C jsengines/v8/v8 show 13.1.99:<path>` |
| How a browser binds the DOM to V8 | Blink: `third_party/blink/renderer/bindings/` and `platform/bindings/` (script_wrappable, dom_data_store, the GC controller) in https://github.com/chromium/chromium |
| The most readable DOM and bindings implementation | WebKit: `Source/WebCore/bindings/js/` (JSNodeCustom.cpp, JSDOMWrapper) and `Source/WebCore/dom/` in https://github.com/WebKit/WebKit |
| Implementations annotated with the spec's own step numbers | Gecko: `dom/base/`, `dom/bindings/`, `js/src/` via https://searchfox.org |

Fetch the file, read the function, cite it in the commit. Take the DESIGN,
never the code: the licences differ, and a copied function carries assumptions
about refcounting, tracing and threading that this engine does not share.

**Other engines' code: what the license allows** (the user, 2026-11-15; moved
here from AGENTS.md on 2026-12-15 so that file stays under its 24 KB cap;
AGENTS.md keeps the one-line rule). Reading their source is fine, and so is reproducing an algorithm a browser uses in Crane's own code ("you can reproduce this in Crane, just not directly copy/paste the original code"); cite the file and function you read. Copying (or translating statement by statement) is allowed ONLY where that file's license allows it in Crane, which is MIT-licensed ("unless the project's license allows for it ... if it is the preferred path"): check the license header of the exact upstream FILE, not the project's name.

- **Permissive - BSD-2/BSD-3 (Chromium, V8, most of WebKit's Apple-copyright files), MIT, Apache-2.0:** copying is allowed when it is the preferred path, and the source is always cited (the user: "in those cases we should cite the source"): a comment at the copied block names the upstream repo, file path, revision and license, beside the upstream copyright line and license notice; the same source goes in `THIRD_PARTY_NOTICES.md` and in the commit message.
- **Copyleft - LGPL (many older WebKit WebCore files, KHTML-derived), MPL 2.0 (Gecko), GPL:** never copy or translate; reproduce the algorithm only. These licenses would bind the copied code (and, for LGPL in a static build, the binary) to their terms.
- When a file's license is unclear, treat it as copyleft and ask "main".

For BEHAVIOUR, check all three browsers (Chrome, Firefox, Safari: wpt.fyi, their source, a probe), not Chrome alone - golden rule 2 decides between them.

## Engine work

**Engine work** (V8 handle ownership, allocator lifetimes, teardown order, the
FFI boundary, build/codegen): there is no spec. Read the code, and prefer a
measurement over an assumption — `gc_bench`, `leaks --atExit`, the live-handle
counters. Guessing at ownership here has shipped use-after-frees twice.

**A change's cost is a pair, read by one command** (docs/performance.md, "A lane's
cost pair"): the tip against its base, both consoles built in the lane's own
mirror, in a timed window on macos-1.local - a default pass for time and
instructions, and a memory-only pass with `MallocLargeCache=0 MallocMaxMagazines=1` on both sides and
ALWAYS `--collected` (so that a memory row over the bar can be cleared by its
collected figure as well as by its levels), then `perf_bench cost --default=<D>
--memory=<M>`. Its verdict is AGENTS.md's 3% rule, and its table, with every
launch of every row above the bar, goes into the merge report.

## Doing a task: batching the gates

### Batch the expensive gates (the user, 2026-11-01)

Wall-clock time matters as much as tokens. A full `zig build test` is 30-45 minutes on a shared host, a
ReleaseSafe runner build about 12, and a sweep over an hour. Never pay those for a two-line change on its own.

- **Each change still gets its own cheap proof:** its targeted test fails first, then passes
  (`-Dtest-file=`, `--repeat`, a few WPT files).
- **Changes whose files and WPT directories don't overlap share ONE native gate, ONE runner build and ONE
  A/B** over the union of their directories. The directories keep the attribution, and each change is
  still its own commit.
- **Before starting any gate or run over 20 minutes,** look at what else is about to land, and batch it in
  instead of starting the next long job the moment this one ends.
- **WPT pass counts and timing come only from the production runner** (`wpt_runner`, the release
  console's build: the user, 2026-11-09). A batch that touches memory, lifetime, teardown, the engine
  adapter or the event loop also runs the bug-finding runner (`wpt_runner_bug_finding`) over the same files
  and reports its gate and its differences, never its pass counts (.claude/rules/wpt-workflow.md, "The two
  runs").
- **A cost pair runs on the cost base of the day** (the user, 2026-12-10). Run `tmp/remote/costbase.sh check`;
  on USE, merge the pinned base (not a newer main) at the start of the gate round, and queue the pair `--share`
  against the store's console, so up to four lanes share one window (docs/performance.md "The cost base of the
  day").
- **A pair too long for one window may run as several** over disjoint workloads, of one tip and one base
  (lane mgpair1, GitHub #582): merge_gate judges each window's verdict and needs their rows together to
  cover the diff's. Keep only one window per workload in evidence/ (move a superseded one to superseded/).
  A Mac memory window from an earlier tip still pairs with a later Linux window when every file of yours
  changed since stands by main's `evidence-stands` ruling for the memory window's tree: ask for the ruling
  instead of re-running the Mac window.
- **An `evidence-stands` ruling may name the kinds of evidence it covers** (lane mgtool3, GitHub #602): an
  optional last column, `ab`, `native`, `smoke`, `cost-instructions`, `cost-memory`, comma-separated. A refactor
  on a per-call path leaves the A/B and the memory window standing, not the instruction pair; main names the
  kinds, and you write them into the line. A line without the column covers every kind.
- **Rows main added to the perf suite after your pair are not yours** (lane mgtool3, GitHub #619, [ruling
  mgtool3-1]): merge_gate holds a pair to the suite at its own tip. A new row is required only when a row-map
  line of your own diff names it (a WIDE line does not); then run a window over only the new rows at your
  merged tip - it joins the older pair - never the whole suite again.
- **A ruled flake clears in an `&&` chain** (lane mgtool3, GitHub #614): a job that stopped at a test step
  whose only failures are FLAKY / ORDER-DEPENDENT verdicts is read step by step; the flaky step counts by its
  `flaky` ruling, and each step the chain skipped is MISSING until it runs (one job of just those steps).
- **A merge of main that only adds worklist files does not void your A/B** (lane mgpair1, GitHub #600):
  merge_gate reads the sample at the A/B's own tip, and a file main added outside your mapped directories
  is not required. Re-run only for files added inside your areas.
- **Merge current main into your branch before you report.** If your gated tip's tree is the tree the
  integrator would merge, your gates stand and the merge needs no re-run.

### The merge train (the user, 2026-12-14)

The user decided this at 2:23 PM ET on 2026-12-14 ("1 yes"), on the scheduling research (tmp/research/sched/report-reconciled.md); [ruling gate2-1].

The Macs are the pool's binding constraint. A macOS gate takes 24-36 min alone and 51-104 min beside other jobs. So when lanes are ready together, the integrator builds their combined merge tree and runs three things ONCE on it:
- the macOS native gate (test, test-browser, the wpt-runner build);
- macOS plain test-verify;
- the release-console smoke.

That evidence counts for every member, because the combined tree is exactly the tree that merges: main fast-forwards to it. merge_gate checks this against git (tools/merge_gate.zig, `checkTrain`).

**What stays each lane's own, at its own tip, passing before it joins:**
- its Linux gates: test, test-browser, wpt-runner, and verify plain and under ThreadSanitizer;
- its macOS TSan verify, when its diff touches macOS-specific code (`merge_gate --verify-plan`);
- check-cross-links;
- its A/B with the bug-finding run;
- its cost pair.

merge_gate never counts a run of these kinds from a train.

**Who qualifies:**
- merge_gate refuses the lane for nothing but the macOS native gate, macOS plain verify and the smoke.
- The members' files are disjoint: no path is changed by both. Docs are the exception, because no gate reads them (merge_gate's `isDocsPath`). Two members may each change a section of one AGENTS.md, and the integrator resolves that while building the train.
- Their WPT areas are disjoint. Run `merge_gate --ab-plan --tip=<tip>` for each: a `--full` plan meets every other plan, and the two plans' `--dirs` must not nest. merge_gate reads the same A/B map at the merge base.
- Main has changed none of a member's files since that member last merged main. If it has, that member merges main first.
- At most two members: start with pairs (`train_max_members`). More only by main's ruling, once pairs run clean.

**The integrator's procedure:**
1. Pick a pair that qualifies, and note each tip.
2. Build the train tree in the integrate worktree. Each member keeps its own merge commit and message, `Fixes #N` included, and its lessons index line goes into its merge commit as usual, BEFORE the train's jobs run. The jobs must run on the tree that merges, and merge_gate lets docs differ from main only in the train tree itself. The merges are clean because the code files are disjoint; a conflict outside docs means the pair does not qualify.
   ```
   cd /Users/bcardarella/projects/crane/.claude/worktrees/integrate
   git merge -q --ff-only main
   git merge --no-ff -q <tipA> -m "Merge lane/<a> <tipA>: ..."
   git merge --no-ff -q <tipB> -m "Merge lane/<b> <tipB>: ..."
   git rev-parse HEAD        # T, the train tree
   ```
3. Write `wpt-results/lanes/train-<T10>/evidence/train.txt` (full commit ids):
   ```
   train <T>
   member <a> <tipA>
   member <b> <tipB>
   ```
4. Run the train's jobs from the integrate worktree, on a clean tree. Write each log whole into `wpt-results/lanes/train-<T10>/evidence/`.
   - The macOS gate and plain verify, as one job. `-Dverify-files` names every member's files: the `options:` line of `merge_gate --verify-plan --tip=<tip>`, joined.
     ```
     crane-remote.sh --os macos <mirror> 'zig build test -j2 -Dlaunch-seed=random --summary line && zig build test-browser -j2 --summary line && zig build wpt-runner -j2 --summary line && zig build test-verify -j2 -Dverify-files=<a's files>,<b's files> --summary line'
     ```
   - The release smoke, as one macOS job whose last command is the release crane's dump of the smoke page (AGENTS.md "The release crane runs before every merge"). The job's command:
     ```
     zig build crane-release -j2 -Dcpu=apple_m1 --summary line && ./zig-out/bin/crane --dump-dom 'data:text/html,<body><script>document.body.textContent=6*7</script>'
     ```
     It must print exactly `<html><head></head><body>42</body></html>` after the build. Or, when a Mac's store already holds the train tree's release crane (`tmp/remote/console-store.sh find <T>` prints a HIT whose path ends in `/crane`; lane gate3, [rulings gate3-1, gate3-2]), the smoke builds nothing. Its job's whole command is the store's verb, with the train's git tree written out (`git rev-parse <T>^{tree}`; the host has no git):
     ```
     crane-remote.sh --os macos --wall=15 <mirror> 'bash $HOME/crane-console-store.sh smoke <tree40>'
     ```
     The verb checks the entry (BUILD_INFO's tree= and zig=, SHA256SUMS, crane.modes ReleaseSafe + apple_m1), runs a clone's dump of the smoke page, and exits with the crane's status. merge_gate counts it only when tree= is exactly the train's git tree. If the job lands on a Mac without the release crane, it prints `MISS` and exits 1, and that log is no gate. Then `tmp/remote/console-store.sh get <T> <that host> <abs dir> --crane` copies it into that Mac's store (a Mac with the same toolchain only), and the verb runs again. Or build the smoke as above.
   - Merge nothing into main while they run. If main moves past the train, the train stands for nobody: rebuild it on main and run its jobs again.
5. Copy the train's directory into each member's evidence, for example `cp -R wpt-results/lanes/train-<T10>/evidence wpt-results/lanes/<a>/evidence/train-<T10>`, and the same for b.
6. Run merge_gate for each member: `merge_gate --lane=<a> --tip=<tipA>`, then b. Each must PASS. Its NOTE line says how the train stands, and the OK lines of the macOS gate, macOS plain verify and the smoke name "the train <T10> (members ...): the tree that merges".
7. Merge the train as its tree: `cd /Users/bcardarella/projects/crane && git merge -q --ff-only lane/integrate && git push -q origin main`. Never merge one member alone on train evidence: the train's tree is the only tree that evidence stands for.

**A red train is split and re-run:**
1. Move the red train's directory out of each member's evidence, to `superseded/train-<T10>/` beside `evidence/`. The newest run of a gate decides, so while the red run is there it refuses every member.
2. Read the failure. If it names one member's file or test, that member is out: it fixes the failure and gates again. The other member runs its own macOS gate and smoke, or joins the next train.
3. If it names neither member, split the pair: each member runs the macOS gate and smoke on its own, at its tip.
   - Red alone: that member owns the failure.
   - Both green alone: re-run the pair once.
     - Red again: the two members interact. Merge one; the other merges main and gates again on its own.
     - Green: the first red was a flake. File it as a bug with an owner (flakes are bugs), and the train merges on its green run.
4. A known flake in a train's run clears only when each member's rulings.txt has the `flaky` ruling, and only when no member changes the test's file.

**Measure it.** Count macOS gate jobs per merge and red trains. If red trains pass 15%, stay at pairs and fix the flakes first (the research's rule).

### The red in every merge report (the user, 2026-12-17, GH #594)

The user approved this at 9:20 AM ET on 2026-12-17. "Failing test first" was a claim in a merge report, which the integrator checked by reading the logs. On 2026-12-16 and 17 two lanes' red logs came from dirty trees, and only a reading caught them: one commit was made while crane-remote copied the tree, and one edit was never committed. merge_gate now checks the red itself (tools/AGENTS.md, merge_gate's paragraph, has the rule in full).

- **Which branches need a red.** A branch needs one when its diff changes code that `tools/merge_gate_red_paths.txt` names: src/, tools/ (but not its data files), the WPT runner's modules, build.zig, build.zig.zon, include/ and examples/. Docs, test files and gate data never need a red. A test-only branch needs none, because its tests are the change.
- **What counts as a red.** It is a crane-remote log, copied whole into evidence/, that meets all of these:
  - its header says `tree <sha> clean`;
  - it ran at a commit that is an ancestor of the tip, holds the new test and lacks the fix;
  - its output names the failing test, either as `error: '<name>' failed:` or, for a flake, as verify mode's `VERIFY FAIL <name>: batched a/b ..., alone c/d` (the failures in the repeat runs).
- **How to run one.** Run it from a detached worktree pinned at the red commit (`git worktree add --detach <dir> <commit>`). Never run it from a worktree you go on editing. A queued job copies the tree when it is placed, so an edit made while it waits ends up in the run. A DIRTY red is refused with "re-run it clean at <commit>". A red at a commit that already holds the whole fix is refused too, because the test failed with the fix in. So is a red from an earlier batch: once that batch has merged, its commit reached main through a merge, and its test passes because of that batch's own fix. A red run at a commit of main's own, such as a flake shown on main before the branch, still counts.
- **The same test must pass at the tip, by name.** The launcher prints a passing test's name only in verify mode (`VERIFY PASS <name>`). Otherwise the pass must come from a batch line of the test's suite, at a tree that stands for the tip. That line must select the test, with no filter or a `-Dtest-filter` that matches its name, and every selected test must pass with none skipped. The tip's whole `zig build test` gate does this when its suite skipped nothing, and so does a green run filtered to the test.
- **What the merge report shows.** merge_gate's PASS block quotes each red it accepted: the failing line, with its commit, and the passing line. Paste those lines into the merge report and the merge message.
- **When to ask main for `red-waived` instead.** The ruling's line is `<id>\tred-waived\t<why>\t<tree>`. Ask for it when no test can fail before the change:
  - a pure refactor with no behaviour change;
  - a performance-only change with no behaviour to fail (its cost pair is its proof);
  - coverage that already exists (name the test that pins the behaviour);
  - a deletion.

  The ruling must say why, and it binds to the tree main ruled it for, as every waiver does.
- **A main merge without the policy.** If the branch's merge base predates `tools/merge_gate_red_paths.txt`, merge_gate notes that and reads no red rule. Merge current main into the branch, as you do before reporting anyway, and the rule applies.

### The release note on every merge (the user, 2026-12-17, GH #589)

The nightly's notes read in categories ("### New", "### Breaking", "### Performance", "### Correctness", "### Fixes", "### Issues closed"), and nobody rewrites them by hand: they are the merge commits' own trailers, which the integrator writes at merge time, in the commit's body, as public text (the format and the rules: [docs/releasing.md](../releasing.md), "The release notes").

```
Release-note-category: New|Breaking|Performance|Correctness|Fixes|Internal
Release-note: **Short bold lead** (#123): one plain sentence a user can read.
 - or sub-bullets, each on a line that starts with a space
```

- **Every merge commit to main carries them**: one `Release-note-category:` line, then its `Release-note:` line(s); a merge that adds a feature and fixes a bug writes both categories, each followed by its notes. `Internal` (tooling, tests only, docs, process; nothing a user sees) takes no note and leaves the merge out of the notes.
- **A lane's batches share one entry** by giving their notes the same first line (the lead): their sub-bullets join in merge order.
- **Public text only**: no lane, ruling, host, queue, path or process word, never "the user" for the person (the same filter that cleans commit subjects; `merge_gate --check-message` and the publish step both apply it).
- **Check the drafted message before committing the merge**: write the message to a file and run `merge_gate --check-message=<file>`. It prints PASS, or REFUSE with what is wrong and the exact line to add. merge_gate's lane check (`--lane --tip`) cannot refuse a message, because it reads a lane tip and the merge commit does not exist yet; its PASS block ends with a reminder of the two trailers.
- A merge without a usable trailer is not lost: the publish step prints `WARNING release notes: commit <sha> ...` for each one in the nightly's log and lists its cleaned subject under "### Other changes". That warning is the gap made visible: fix the habit, not the notes.

### The real-site survey before merge (the user, GH #306, 2026-12-10)

WPT does not see what a real page does with a member it calls without feature detection. On 2026-12-10
hiding the whole-body stubs (#216) turned Airbnb's Range.getBoundingClientRect() from a NotSupportedError
into `TypeError: t.getBoundingClientRect is not a function` on every load, and every gate was green
([lesson](../lessons/workflow-hiding-stubs-before-backfilling-what-every-browser-ships.md)).

- **When:** a change that alters which members are exposed (a stub made or backfilled, codegen's
  exposure, an IDL or `[Exposed]` change), or that changes navigation or loading (navigate, history,
  iframes, fetch of documents or subresources, document abort/unload, the load event).
- **What:** load each site of the survey - YouTube home and a watch page, a GitHub issues list, Airbnb,
  Reddit, NYT, ESPN, vercel.com - through the Crane MCP (`navigate_page`, then
  `list_console_messages` and `list_network_requests`), once with the base (the nightly or main's
  release crane at the branch's merge base) and once with the branch's release crane, built as the
  release smoke builds it (`zig build crane-release -Dcpu=apple_m1` on a pool Mac) and run
  as an MCP server (`crane --mcp` over stdio, or the daemon's `--mcp-port`). Logged out, one tab, the
  same machine for both sides.
- **The merge report quotes, per site, the console errors before and after** (message and source
  location, with counts), and the network failures that changed. A new error is a finding: triage it in
  Chrome first ([lesson](../lessons/debugging-triage-a-real-site-error-in-chrome-and-an-isolated-shape-before-reading-crane.md)),
  and a TypeError for a missing member every browser ships blocks the merge until that member is
  implemented. A site that serves a challenge page (Reddit's reCAPTCHA) is reported as what it served;
  never try to get past it.

## Pool host names (renamed 2026-12-15)

The pool's machines were renamed on 2026-12-15 (the user, 2:39 PM ET: "I want to rename the server1 and
server2 to linux-1 and linux-2 and chat, chat2, chat3 to macos-1, macos-2, macos-3", then at 2:55 PM ET:
"chat2 is now macos-3 and chat3 is now macos-2" - the Mac minis take the lower numbers). Scripts, tools,
docs and rules use the new names; what was written before keeps the old ones - lessons, handoffs,
held-files.md, wpt-results/, logs, evidence, commit messages, and the rows already in
tools/wpt_generation_hosts.txt. They are the same machines:

| Before 2026-12-15 | Since | Machine |
|---|---|---|
| `server1` | `linux-1` | Linux, x86-64 (Ryzen AI Max+ 395, 32 threads) |
| `server2` | `linux-2` | Linux, x86-64 (Ryzen AI Max+ 395, 32 threads) |
| `chat.local` (`chat`) | `macos-1.local` (`macos-1`) | Mac, M4 Pro, 14 cores, 64 GB |
| `chat3.local` (`chat3`) | `macos-2.local` (`macos-2`) | Mac mini, M5 Pro, 18 cores, 64 GB; the release signing Mac |
| `chat2.local` (`chat2`) | `macos-3.local` (`macos-3`) | MacBook Air, M2, 8 cores, 24 GB |

A console or base store frozen before the rename records the old name (BUILD_INFO `host=`, `copied_to=`,
an A/B store's MANIFEST): `perf_bench window` and `wpt_ab` read an old name as its machine's
(`tools/window_common.zig`, `canonicalHost`). The GitHub self-hosted runner runs on linux-2 with the label
`crane-linux-2` (`crane-server1` before; [ruling rename1-1]); it keeps its registered name `server1` until it
registers again (`crane_release install-runner` names it `linux-2`): GitHub has no call that renames a runner.

## Timed windows: the window queue (2026-11-20)

A timed window needs a quiet host, with no build and no other window running beside it. Timed windows are a
FULL A/B with its bug-finding, rerun and verify steps, a cost window, and a generation sweep. Do not ask the
integrator for a window any more: **send READY = enqueue your window**, then wait for it with ONE background
command.

```bash
tmp/remote/crane-pool.sh queue linux-1 maj1-l ab --est 90 \
  --note 'FULL A/B tip-b738e997e62 vs gen 233 + bug + rerun + verify' \
  'TIP=$HOME/crane-work/maj1-l-bins/tip-b738e997e62 G=$HOME/crane-frozen/main-ace97d9c1e bash .maj1/window.sh'
tmp/remote/crane-pool.sh queue-wait linux-1 maj1-l   # follows the log; exits with the window's rc
```

- **The keeper runs your window when its turn comes.** Each host runs a keeper (`~/crane-wq.sh`). It closes
  the host to new jobs and waits until the running builds and WPT runs have ended and the 1-minute load is
  under the host's gate (linux-1 6, macos-1.local 3). Then it closes the host for your mirror and runs your
  command in `~/crane-work/<mirror>` exactly as `crane-pool.sh wpt` does:
  - the command runs detached;
  - its log is `~/crane-work/<mirror>/tmp/crane-pool-run-<id>.log`, with the exit status in `<log>.rc`;
  - `CRANE_POOL_MIRROR` and the host's `CRANE_POOL_PAIR` are exported;
  - an `ab` or `sweep` window starts on a fresh wpt serve.

  When the window ends, the host opens, or the next window takes it.
- **Kinds:** `ab` is a FULL A/B and its steps (linux-1). `sweep` is a generation sweep. `cost` is a perf_bench
  pair and runs on macOS only (macos-1.local). `short` is anything else that needs a quiet host. Give `--est` in
  minutes. Give a `--note`: held-files.md shows it in place of the command.
- **Work that needs no quiet is a `job`, not a window** (lane drain2, [ruling drain2-2], 2026-12-10): a deletion,
  a release dry run, a load-stress run that makes its own load. `crane-pool.sh queue <host> <mirror> job ...`
  takes the same options and `queue-wait`. The keeper never drains or closes the host for a job:
  - it starts the job as soon as no window holds the host: at once on an open host, otherwise at the next
    handoff, before the next window drains;
  - the job runs beside the builds;
  - a window's drain waits for a running job as it does for a build.

  So a job never runs inside someone's window, and windows that follow each other cannot starve it. On linux-1 in
  12-03..09, 33 short windows drew 16.4 h of drain, most of them work that timed nothing.
- **The Linux hosts have roles** (lane drain2, [ruling drain2-2], 2026-12-10):
  - linux-1 is the **window host**: generation sweeps, A/Bs and the frozen and A/B base stores. It takes no lane
    builds (`tmp/remote/pool/nobuild/linux-1`), except for a mirror pinned there.
  - linux-2 is the **build host**: lane Linux builds and targeted tests. It takes no windows
    (`pool/nowindow/linux-2`), so it never drains, and `queue` refuses a window there.
  - A mirror built on linux-2 follows its window to linux-1: `queue linux-1 <mirror> ...` copies the mirror's
    zig-out, tmp/ and `<mirror>-bins` from its home first, as a build that lands on another host brings them. It
    refuses while a job of that mirror still runs on its home.
- **A job with no `--os` goes to its mirror's OS, and a new mirror to Linux** (same ruling; lane compute1's rank 1:
  87-110 Mac slot-hours a week of targeted tests ran on the Macs only because macOS was the default, at 5-7 min each
  against about 2 on Linux). A command that needs macOS stays there:
  - `leaks --atExit`, MallocScribble, check-ios, an apple_m1 console, or a command naming perf_bench;
  - a new mirror named as the pool names its macOS mirrors: `<x>-m`, `<x>-m<N>`, `<x>-c`, `<x>-c<N>`.

  Any other macOS repro or macOS gate in a new mirror says `--os macos`.
- **The command runs in the foreground until its work is done**, so never use `&` without `wait`. The window
  ends when the command exits.
- **A release dry run takes whichever hosts are free** (the user, 2026-12-09 8:02 AM ET: "go 1+2"; lane drain1;
  a `job` since lane drain2: it no longer drains or closes its Linux host):
  `crane-pool.sh dryrun <mirror> --commit <full sha> [--est <min>] [--note '<text>'] [--script <file>]`.
  - It queues the dry run as a short window on the Linux pool host where a window queued now starts first, by
    each keeper's `crane-wq.sh waits`. Only a host that can build the release counts: the release root, the Sentry
    files and sentry-cli, the Linux V8 archives, llvm-objcopy 21 and the arm64 emulator. When none can, it refuses
    and says what each host lacks.
  - At its start, `crane_release` builds the macOS targets on the free Mac among the pool's macOS hosts
    (`CRANE_MAC_HOSTS`): ready, held by no nightly or other dry run, and with the running window that ends first.
    It holds only those two hosts.
  - The default script, `tmp/remote/release-dryrun.sh`, fetches the commit, builds the tool from it and runs
    `crane_release nightly --dry-run --commit=<sha>`. A lane's own `--script` gets the sha as `$1`.
  - The nightly keeps its hosts (linux-1, macos-1.local), its timer and the CI runner.
- **A build and a CI job never run beside a window.** Every window's drain waits for them. A CI job beside a window
  at CPUWeight=idle (#13) was reverted on 2026-12-09 (lane drain1, [ruling drain1-9]). The idle weight was not honoured
  against windows, and even placed as siblings, idle builds that went wide slowed a full WPT run's files 1.5x at p95
  and timed one out ([lesson](../lessons/workflow-a-cgroups-idle-weight-yields-only-to-its-siblings.md)).
- **Builds are not starved between windows.** Before each drain, the keeper opens a BUILD GAP when build jobs
  were already waiting for that host (`crane-remote.sh` records which hosts each waiting job could take). The
  host stays open until those jobs have their slots, for at most 15 minutes (`WQ_BUILD_GAP_MAX_MIN`). Then the
  drain starts and waits for them to finish. A build you ask for after the gap began waits for the next
  handoff.
  - The gap is for jobs that have nowhere else to go (lane drain2, [ruling drain2-1], 2026-12-10). Every job
    carries an estimate from `tmp/remote/pool/jobs.log`: the longest of its mirror's last three successful runs of
    the same build steps, else the steps' or the kind's 75th percentile. A job whose estimate does not fit a gap's
    minutes left takes a free slot on another host instead, and does not count as waiting for the gap's host while
    such a slot exists.
  - With no other free host, the job is admitted as before. Pinned jobs and other jobs bound to one host never
    move.
  - Lane drain2's replay of 12-03..10 found that refusing non-fitting jobs outright moves time from windows to
    builds on saturated Macs (about 1 drain minute saved for every 3 build minutes of extra waiting), so the gap
    never refuses a job that has nowhere else to go.
- **A window that is not moving is reported.** Ten minutes after the window starts, and every ten minutes after
  that, the keeper looks for CPU use in the window's process tree, or a changed file under your mirror's
  `tmp/`, `wpt-results/` or `-bins/`. If it finds neither, it writes `ALERT <time> <host> <mirror>: window
  not moving (<evidence>)` to held-files.md. A window that runs past twice its `--est` gets an ALERT too.
  Windows closed by hand get the same check.
- **The keeper writes the window lines itself:** QUEUED, DRAIN, WINDOW START, WINDOW END, HANDOFF and OPEN go to
  held-files.md. Your own END line carries the results.
- **To see or change your window:** `crane-pool.sh queue-list <host>` shows the queue, the window running now
  and its last movement check. `queue-drop <host> <mirror>` withdraws your window, and `--cancel` stops it while
  it runs. `--after <mirror>` holds your window until that mirror's window ends.
- **The integrator's controls:**
  - `queue-order` sets the order; the default is first come, first served.
  - `queue-pause` / `queue-resume` keep a host open for builds.
  - A `crane-pool.sh close` by hand always wins over the queue until `open`.
- **A window script started any other way (plain ssh) exports `CRANE_POOL_MIRROR=<its mirror>` before it
  sweeps.** Without it, `crane-measure.sh` takes the mirror from the runner's path, then from the working
  directory. The shared WPT tree's path names "main", so a FULL sweep there waits for its own window (lesson
  workflow-timed-windows-go-through-the-window-queue.md). `crane-measure.sh mirror <runner>` tells you which
  mirror a sweep will read as.

## Pool admission: memory, disk and the hosts' shared resources (GH #440, 2026-12-14)

Slots bound how many jobs a host runs. Three budgets bound what those jobs may hold. Lane pool440 measured all three
([rulings pool440-1, -2]; lesson
[workflow-a-hosts-swap-is-three-budgets-...](../lessons/workflow-a-hosts-swap-is-three-budgets-memory-reserved-disk-written-and-cleanup-that-ran.md)).
The scripts are in tmp/remote, and each has a dry self-test.

### Memory: the zig shim's ledger

- **Every `zig build` reserves memory.** That covers a pool job, CI and the daily builds, since all of them go through
  `~/crane-bin/zig`. The reservation is a file `~/crane-mem/<pid>`, which lives exactly as long as the build:
  `heavy roots x HEAVY_GB + j x ROOT_GB`.
  - A heavy root is a release compile that one process holds whole: wpt-runner, wpt-runner-bug-finding, gc-bench,
    install, crane-release, crane-lib-release and wpt. Under `-Dwpt-runner-release` or `-Doptimize=Release*`, the
    console steps count too.
  - `-Dsanitize-thread` sizes every root as ROOT_GB_TSAN.
- **The build's -j is what fits.** It gets the fair share (at most JOB_J_MAX), or less when that is all that fits
  beside the other live reservations and the memory already in use.
- **When it waits.** A build waits, oldest first, only while not one root fits, or while its heavy part does not
  fit. Its stderr and `~/crane-waits.log` (`mem-wait`) say so. A build never waits when nothing else is reserved.
- **Every admission is on record:** `~/crane-waits.log` gets a `mem-admit` line for each build: its j, heavy roots,
  the reservations and memory in use it saw, the room left, and how long it waited. A zig build started inside one
  gets a `mem-nested` line.
- **Starting sizes** (main's values in `~/crane-zig.conf`, measured on 12-14):

  | | ROOT_GB | ROOT_GB_TSAN | HEAVY_GB | HEADROOM_GB | JOB_J_MAX |
  |---|---|---|---|---|---|
  | Linux | 2.5 | 14 | 15 | 12 | 16 |
  | macOS | 8 | 12 | 18 | 8 | 4 |

  The measurements behind them:
  - Linux Debug roots average 1.5 GB at a build's peak; the largest is 5.1 GB.
  - TSan roots are 9.4-13.4 GB.
  - Linux release roots are 13.1-15.0 GB; macOS release roots are 15.5-17.4 GB.
  - macOS Debug roots are 6.6-9.6 GB.
- **Re-deriving the sizes.** Every job's line in `pool/jobs.log` carries its measured memory in columns 10-13: the
  peak resident sum of its process tree, its largest process, the ledger's j, and its mode. crane-remote's helper
  samples the tree every 5 s, and the job log's trailer says it: `crane-remote: memory: peak <N> MB resident ...`.
  - The integrator runs `bash -c '. tmp/remote/pool-lib.sh; pool_mem_sizes 7'`:
    - every Monday;
    - after a toolchain, V8 or build-graph change that adds roots;
    - whenever a host swaps (see the keeper's events and sar).
  - It prints, per OS: HEAVY_GB as the p95 of release jobs' largest process; ROOT_GB_TSAN as the same for TSan jobs;
    ROOT_GB as the p90 of a Debug build's peak over its j.
  - A size off by more than 10% from `~/crane-zig.conf` is changed there, on every host of that OS, and the change is
    named in held-files.md.
- **A capped scope still swaps the shared disk.** The ledger sizes what a build may hold in the host's memory. A
  memory-pressure test in a scope with `memory.high` (systemd-run --user --scope) reclaims its own pages into swap,
  however much the host has free. On 12-14 from 2:30 AM ET, lane oom422's capped scopes (12 GB peaks, 1.6-6.8 GB of
  swap each, two or three at once) filled linux-2's 8 GB swap file with 55-95 GB still available, and put that I/O
  on the disk every lane waits on (#445). The rule ([ruling pool440-6], and af-common's census rule): one capped scope
  per host, with `MemorySwapMax=0` (`~/crane-census.sh --mem-high` sets it). The keeper raises an ALERT for a capped
  scope that holds over 256 MB of swap. A later step could charge a capped scope's swap allowance in the ledger, or
  refuse swap to every lane scope by default.
- **The proof** that the ledger holds is a full gate round on linux-2 at the admitted maximum:
  - no swap-out;
  - no major-fault spike;
  - no direct reclaim in the gate jobs' own cgroups.
  sar's host-wide figures are read beside these. Host-wide direct reclaim also comes from page-cache fragmentation
  (compaction stalls at 70+ GB available). Only the kernel's watermarks fix that: tmp/remote/server-memory-sysctl-root.sh,
  the user's to run.

### Disk: the budget trim

- **What runs it.** `~/crane-cache-trim.sh` replaces the free-space wipe, and `~/crane-cache-wipe.sh` is now a stub
  that runs it. The keeper's host guard runs it every hour, never while the host is closed for a timed window. Its
  log is `~/crane-cache-trim.log`, with free disk measured before and after every run.
- **Its rules:**
  1. A cache not built on this host for 3 days goes.
  2. Over the host's budget, the least recently used cache goes first. A cache used in the last 6 h is spared,
     unless free disk is under 15%. Budgets: linux-1 150 GB, linux-2 800, macos-2 350, macos-1.local 200, macos-3 150.
  3. A warm slot's cache over the mirror cap (200 GB Linux, 150 macOS) is reset between lanes, at `warm-slot.sh
     release`. At a job's start the reset is only a backstop: crane-remote's helper resets a mirror's cache past 1.5x
     the cap ([ruling pool440-5]), so an active lane just over the line is not sent cold mid-gate.
  4. A mirror's tree and -bins go from a host it does not live on (`~/crane-trim-away`, written from pool/home on the
     Mac) once they are untouched for 7 days.
- **What it never touches:** a cache in use (a slot or its lease, a window of its mirror, a process that names it or
  works in it), main, costbase-*, abbase-*, daily-*, safari-weekly, and a pinned mirror on its pin host
  (`~/crane-trim-keep`).
- **`crane-cache-trim.sh plan`** prints what a run would remove.

### Shared kernel resources: conntrack

- **The guard.** The keeper writes the host's conntrack count to `~/crane-wq/conntrack`, and the probe reports it as
  `ct=`.
  - Over 60,000 the probe says `serve=conntrack`, so WPT placement starts no run there.
  - The keeper raises an ALERT that names the processes with the most sockets. Every new "table full" kernel line
    raises one too, and so does a memory-capped user scope holding over 256 MB of swap (see "A capped scope still
    swaps the shared disk" above).
- **A census runs through `~/crane-census.sh`,** which carries the af-common census rule:
  - one connection-heavy (`--net`) census per host;
  - conntrack and available memory checked before every round, stopping above 60,000;
  - a time bound checked each round;
  - memory-pressure rounds (`--mem-high`) in their own scope with no swap;
  - the kernel log read at the end.

## Generated files go in `tmp/`

Everything you generate that isn't source or a committed doc goes in `tmp/`
(gitignored):

```
tmp/summaries/   session summaries, reports
tmp/analysis/    investigation notes
tmp/plans/       design docs, decision logs
tmp/debug/       test output, traces
tmp/scratch/     everything else
```

Project root is for committed docs only (README, CHANGELOG, CONTRIBUTING). Put
something there only if the user explicitly asks for it.

**Background jobs**: use `$CLAUDE_JOB_DIR/tmp` instead — parallel jobs clobber
each other in `/tmp`.

## Clean up as you go: the details

Applies to: build caches, `/tmp` clones and scratch directories, git worktrees
and their branches, crash dumps, throwaway databases, captured logs and profiler
output, and anything under `tmp/` you have finished reading.

Concretely, while working:

- **Finished with a measurement?** Delete the logs it produced. A `leaks` or
  `heap` dump is worth keeping until you have extracted the number, and worthless
  after.
- **Switched approach?** The artifacts of the abandoned one go now.
- **Spawned load generators, servers or background jobs?** Kill them in the same
  step that stops needing them, and verify with `pgrep` rather than assuming.
- **Long session?** Check disk periodically — `df -h /` and
  `du -sh /tmp/* 2>/dev/null | sort -h | tail -5`. Do not wait to be surprised.

Build caches are the big one. `~/Library/Caches/crane-z16-cache` reached **31 GB** in a
single session; deleting it returned 398 GB free to 429 GB. It is worth keeping
while you are still building and worth deleting the moment you are not — a cold
rebuild is ~10 minutes, since V8 itself is prebuilt.

Before reporting a task complete, verify rather than claim:

```bash
git worktree list          # only the checkout you expect
pgrep -fl 'gc_bench|wpt_runner|zig build'   # nothing of yours running
du -sh /tmp/* 2>/dev/null | sort -h | tail -5
```

## When in doubt

1. **Have you committed recently?** If you have working changes, commit them now.
2. **Creating files?** `tmp/`, unless asked otherwise.
3. **Which subsystem?** Check the file path and imports.
4. **Spec work?** Read the complete section from `specs/whatwg/<spec>.md` or `specs/w3c/<spec>.md` (fetch it there first if it is missing or six months old).
5. **Engine work?** Read the code and measure.
6. **Check dependencies** in `src/` before mocking anything.
7. **Look at existing tests** for patterns in similar subsystems.
8. **Inventing a mechanism?** Check how V8, WebKit, Blink or Gecko do it
   first - see "Stuck on HOW" above. If they have a name for it, use theirs.


## Golden rule 2 before 2026-12-16 (history)

Until 2026-12-16 golden rule 2 read "Browsers decide - unless they are only behind the spec": where the spec text and the browsers disagreed, a newer spec shipped by any one browser (or lagging with implementer support) was implemented; otherwise the browsers' behaviour won, with the majority of Chrome, Firefox and Safari breaking a split, mechanism by mechanism when all three differed; and Crane kept spec behaviour the browsers merely had not caught up with (the user, 2026-10-08, refined 2026-10-17 and 2026-12-02). On 2026-12-16 the user replaced it: "stop following the browser majority. I want you to select the best solution", including against the spec ("B"). Rulings made under the old rule stand until someone revisits them; a lesson or comment that cites "golden rule 2" before that date means the old rule.
