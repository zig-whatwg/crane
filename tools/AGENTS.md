# Tools and their lints

Moved verbatim from AGENTS.md (2026-11-03). The core keeps each rule as one line and points here.

## Tools are Zig

Crane is a Zig repo, and its tools are Zig. Anything committed to `tools/` or
run by `build.zig` is written in Zig, built by `build.zig` for the host
(`.target = b.graph.host`, as `codegen` is), and tested with `std.testing`
test blocks that `zig build test` runs. No Python, shell or JavaScript tools -
with one exception, the existing WPT tools (below).

- **A gate must not add an interpreter to the build.** A Python lint wired into
  `zig build test` makes every machine that builds Crane need Python to run its
  tests, and cannot be tested the way this repo tests things.
- **Tests first applies to tools.** Pin a tool's rules in `std.testing` blocks
  before relying on it - the Zig port of the impls-boundary lint caught a swap
  the first draft's rule could not see.
- **Scratch analysis is not a tool** - a throwaway query over a journal in the
  scratchpad is fine. The moment it is committed, wired into a build step, or
  anyone would run it twice, it is written in Zig.
- **The existing WPT tools are allowed as they are, in whatever language they
  are written in.** That is the upstream harness in `tests/wpt/` (`wpt serve`
  and the rest of WPT's own tooling are Python) and Crane's WPT scripts,
  `tools/wpt_progress.py` (run by `zig build wpt-progress`) and
  `tools/wpt_subset.py`. Use and maintain them without porting them. A NEW tool
  is Zig, WPT-related or not.
- **Any other non-Zig tool is debt, not precedent:** today that is
  `tools/update_impl_signatures.py`. Port it to Zig when you next need to change
  it; never add another.

## lint-impls: the check of the impls boundary

The rule itself: [src/webidl/AGENTS.md](../src/webidl/AGENTS.md), "The impls boundary".

The boundary is held twice, and neither has a baseline (lane impls9,
2026-11-17; the debt reached zero in lane impls8):

- **The module graph** - `zig build check-impls-boundary`, part of `zig build
  test`: only the interfaces, namespaces and mixins modules import `impls`, and
  each impl is a module of its own, so the compiler rejects a reference from
  anywhere else (src/webidl/AGENTS.md, "The impls boundary", has the messages).
  build.zig's `checkImplsBoundary` walks every module of every compile at
  configure time - reading no file - and fails the step on any import the rule
  forbids; its compile-failure cases (`expect_errors`, a one-line file in a
  module with a copy of a real module's imports) pin the compiler's answers.
- **`zig build lint-impls`** - also part of `zig build test` - names any
  reference by file, line and `Impl.member`, before anything compiles:

```bash
zig build lint-impls -j2 --cache-dir ~/Library/Caches/crane-z16-cache                # fails on any reference into an impl
zig build lint-impls -j2 --cache-dir ~/Library/Caches/crane-z16-cache -- --list      # every site, path:line Impl.member
zig build lint-impls -j2 --cache-dir ~/Library/Caches/crane-z16-cache -- --update    # the naming and unchecked-state ratchets only
```

`tools/lint_impls_boundary.zig` scans src/ (outside the generated layers),
tests/ and tools/: in an impl, every reference to another impl, ancestors
included; elsewhere, every use of the `impls` module, `impls.<helper>` included.
A path import is resolved against its file's directory, so any path into
`src/webidl/impls/` counts; an alias nothing reaches through still counts once,
as `Impl.@import`, because the import is the edge. Every reference fails:
`tools/impls_boundary_baseline.txt` was deleted, and the tool refuses it if it
comes back. The `//! lint-impls: hook for <Owner>` line is documentation - it
names who installs the hook; the tool does not parse it. The generated layers
(interfaces, mixins, namespaces, codegen) are skipped: delegating to impls is
their job.

## lint-engine: the check of the engine boundary

The rule itself: [src/runtime/AGENTS.md](../src/runtime/AGENTS.md), "The engine boundary".

**Checked, and `zig build test` runs the check:**

```bash
zig build lint-engine -j2 --cache-dir ~/Library/Caches/crane-z16-cache               # fails on any new V8 reference outside the adapter
zig build lint-engine -j2 --cache-dir ~/Library/Caches/crane-z16-cache -- --update   # after paying debt down: record the lower baseline
```

`tools/lint_engine_boundary.zig` counts, per file AND per name, every import
whose path names V8, every `v8_*` identifier, and every member reached through
an alias of a V8 import (`v8.context_manager`, `v8.ffi.Isolate`), against
`tools/engine_boundary_baseline.txt`. A count that rises fails, and so does a
pair the baseline lacks - which catches a swap. The baseline only goes down;
when it reaches zero, "v8" leaves the non-adapter modules' imports in build.zig
and the module graph enforces the rule. Report the baseline's total in every
summary, beside blocking files and passing subtests. Why this rule exists:
[Crane's JavaScript engine is an adapter](../docs/lessons/architecture-the-javascript-engine-is-an-adapter.md);
why the seam is a protocol designed whole:
[Design the protocol before migrating](../docs/lessons/architecture-design-the-protocol-before-migrating.md).

## The other lints

- `zig build lint-global-state`: its rule, its inventory and `-- --update` / `-- --rename` are in [src/AGENTS.md](../src/AGENTS.md), "Global state", item 3.
- `zig build lint-platform`: [src/platform/AGENTS.md](../src/platform/AGENTS.md), "The platform boundary".
- `zig build lint-refcount`: [src/AGENTS.md](../src/AGENTS.md), "DOM lifetime: reference counting".
- The naming rule of `zig build lint-impls` (no baseline since lane mix1; `tools/impls_naming_baseline.txt` is refused if it comes back): [src/webidl/AGENTS.md](../src/webidl/AGENTS.md), "Names are the binding map".
- `zig build lint-build` (tools/lint_build_neutral.zig): build.zig and the neutral `.zig` files it imports name no engine, no operating system or platform adapter and no platform library (the user, 2026-11-12) - what is an adapter's goes in the adapter's own build file, behind the build side of its protocol (src/runtime/engine_build_protocol.zig for an engine; src/platform/platform_build_protocol.zig for a platform, whose adapters declare their extra kit parts and system libraries in `adapters/<platform>/platform_build.zig` - lane life1, 2026-11-21). It finds the words build.zig passes it - four classes: `engine`, `platform`, `target` (a branch on the target's OS) and `library` - per file, per word and per kind of text (code, comment, a line of an embedded script: comments count); test declarations are exempt, the engine's own build files are not counted, and the platform's are counted for engine words only. Not a ratchet since the build migration's last batch (lane bp1, P4, 2026-11-24): any name fails, printed with its file and line - move it behind its protocol's build side, or say what it meant without the name. `-- --list` prints every site; `-- --update` is refused, and so is `tools/build_neutral_baseline.txt` if it comes back.
- `zig build lint-hasdecl` (tools/lint_hasdecl.zig, lane tpg 2026-11-22): Zig 0.17's `@hasDecl` is false for every declaration that is not `pub` - in the probe's own file too - so a generic's optional hook (`if (@hasDecl(T, "drop"))`) declared without `pub` is silently compiled out. The lint resolves each `@hasDecl` / `std.meta.hasFn` / `hasMethod` probe's container (scopes, `@import` of a file or a build.zig module, aliases, field chains, a generic's call sites, `inline for` over string literals) and FAILS, with no baseline, on a probed name declared only without `pub`: make it `pub`, or rename it when the probe was never meant to find it. A probe it cannot resolve (an `anytype`'s type) needs a `// hasdecl: <the types that reach it, and that they declare it pub>` line; the unannotated ones are a ratchet in `tools/hasdecl_baseline.txt` (`-- --update`; `-- --list` prints each with the private declarations of its name). Where a missing hook is a bug, not an option, `@compileError` on `!@hasDecl` instead of skipping it.
- `zig build lint-css` (tools/lint_css_boundaries.zig): the CSS module's two cold Typed OM entries (Q59, Q61) stay off the parsing/computation files. Not a ratchet: any breach fails. A boundary rule like these is a lint here, never a `comptime {}` block that @embedFile's and searches sources: such a block runs in every binary that reaches its file - these two were 20 s of single-threaded Sema per test binary (lane compiletime1).
- `zig build check-src-tests` (tools/src_test_reach.zig, lane core1 2026-11-24; part of `zig build test` wherever it makes every suite): every src/ test block runs in some test step. `zig test` collects tests only from its root module's files, and only from a file something analyzes, so following the imports cannot tell which tests run. The executables can: each test executable rooted in src/ lists its test names (`test_launcher <exe> --list`, cached with the executable). A src/ file whose blocks no list names fails, unless `tools/src_test_reach_baseline.txt` records it (path, unrun count, why). `-- --update` lowers the baseline and refuses a new file or a rise; `-- --list` prints every file with unrun blocks. To fix a failure, root the module in a test executable (`addSuiteRun`), name the file in a test block its root analyzes (`_ = @import(...)`), or delete a test that pins nothing else ([lesson](../docs/lessons/testing-an-imported-files-tests-run-only-if-its-import-is-analyzed.md)). `--not-built=<dir>` skips a directory this configuration compiles nothing of (-Dcdp=false's src/devtools).
- `zig build lint-traced-edges` (tools/lint_traced_edges.zig, lane traceerr1 2026-11-30; part of `zig build test`): engine.traceChild, traceValue and keepPlatformObjectAlive (and the V8 adapter's own void paths) drop the failure of their checked operations - `traceChildChecked`, `traceValueChecked`, `keepPlatformObjectAliveChecked`, which report OutOfMemory with nothing bound - so an owner cannot know its child is kept. New code calls the checked operation BEFORE it names the child, and on failure frees what it made and fails its step ([lesson](../docs/lessons/architecture-draw-the-edge-before-the-owner-names-the-child.md)). A void call left must be one where a dropped failure only leaks (the child is named only through a generation link, a counted hold, or a JavaScript value no native pointer names), on a `// traced-edges: leak-shape: <why>` line in the comment block directly above it; an unmarked call, or any other reason, fails. The marked calls are a ratchet per function in `tools/traced_edges_baseline.txt` (`-- --update` only lowers it; `-- --list` prints every site with its reason); at zero the void helpers go and the checked operations take their names (rulings traceerr1-1, -3).
- `zig build lint-page-allocator` (tools/lint_page_allocator.zig, lane leak3 2026-11-22): no `std.heap.page_allocator` (or `PageAllocator`) in src/ without a `// page-allocator: <why>` line directly above it - the page allocator maps whole pages for every allocation, so a small record or a per-call temporary on it costs a page, and on Linux a mapping ([lesson](../docs/lessons/architecture-std-heap-page-allocator-maps-a-page-per-allocation.md)). Use the owner's allocator, a stack buffer over it (`std.heap.BufferFirstAllocator`), or libc's where none is in reach, said at the site. Tokenizer-based: comments and strings are never flagged. src/webidl/codegen/ (the build-time generator) is not scanned. Not a ratchet: any unmarked use fails.
- `zig build lint-invariants` (tools/lint_invariants.zig, lane assert1 2026-12-06, [ruling assert1-1]): src/ moves off std.debug.assert and bare run-time `unreachable` to src/base/invariant.zig's checks, which name their site ([src/AGENTS.md](../src/AGENTS.md), "Checks name their site"; [lesson](../docs/lessons/debugging-a-merged-panic-call-names-no-check-give-each-check-a-callee-of-its-own.md)). Through std.zig.Ast it counts, per file and kind (`std.debug.assert`, `unreachable`), every `debug.assert` reference and every `unreachable` keyword inside a function body, outside test declarations and comptime blocks or expressions (outside every function body Zig evaluates at compile time - a container-level initializer, a field default - [ruling assert1-3]); src/webidl/codegen/, impls_tmp/, the build files build.zig imports (`*_build.zig`, `*_build_protocol.zig`, an engine's `build/`) and src/base/invariant.zig are not scanned. A ratchet: `tools/invariants_baseline.txt` (`path kind count`) only goes down - a rise or a key it lacks fails, `-- --update` lowers it and refuses a rise, `-- --list` prints every site. An alias of std.debug.assert (a reference that is not a call) fails outright.
- `zig build lint-callbacks` (tools/lint_callback_invocations.zig, lane bindfix2 2026-11-29): a callback is invoked through its GENERATED invoker - `callbacks.call.<Type>.invoke` (`construct`, `invokePromiseResolve`) for a callback function, `interfaces.<Interface>.invoke_<op>` for a callback interface operation - never by calling the engine's invocation operations by hand (`invokeCallbackFunction`, `constructCallbackFunction`, `callUserObjectOperation` and their typed `*As` / `ToPromise` forms), so each argument is converted in F's realm and the result to the return type as WebIDL 3.11/3.12 and the IDL say. src/ outside the protocol (engine_protocol.zig), the adapters (src/runtime/engines/), the generated layer (src/webidl/callbacks/, interfaces/), the generator and its stubs; tests/ is not scanned ([ruling bindfix2-4]). One site is allowed by name with its exact count and ruling (src/dom/reporting.zig: each Report body converts with its own dictionary, [ruling bindfix2-2]). Tokenizer-based. Not a ratchet: any other use fails.
- `zig build lint-held-style` (tools/lint_held_style.zig, lane cs1 2026-11-25): every computed style a caller holds (`dom.style.computedStyle` and the other hold-answering functions: `dom.style.HeldStyle`) is released where it was taken - a binding is followed by `defer NAME.release();` (or `defer if (NAME) |h| h.release();`), an `if (...) |NAME| {` capture starts its block with it, a returned call hands the hold on; a discarded (`_ =`) or unbound hold fails ([lesson](../docs/lessons/architecture-a-borrow-the-next-call-can-free-is-a-hold-in-the-type-not-a-comment.md)). Scans src/ and tests/, not the files that make the holds (src/dom/style/engine.zig, held_style.zig). Tokenizer-based. A site that releases otherwise takes a `// held-style: <why>` line directly above. Not a ratchet: any unmarked site fails.
- `zig build lint-constructors` (tools/lint_constructors.zig, lane ctor1 2026-11-25): a WebIDL construction that fails frees its object WHOLE. The generated `call_constructor` makes the object (WebIDL 3.7.1 steps 1.8-1.9) and holds it under `errdefer` until the impl's constructor steps - `pub fn call_constructor(instance: *runtime.Instance, ...) !void`, the this form - return. Through std.zig.Ast, in src/webidl/impls/, the lint flags a constructor still in the factory form (it takes `ctx` and makes its own object), a this-form body that releases its receiver (a double free with the generated release), and a bare destructor in any constructor (`deinit(x)`, `Name.deinit(x)`, `interfaces.Name.deinit(x)`: a destructor, not a free - [lesson](../docs/lessons/architecture-an-interfaces-deinit-is-a-destructor-not-a-free.md)). A ratchet: `tools/constructors_baseline.txt` records the factories (a node made with its node document, an object a shared factory makes) and the bare destructors not yet converted (none by lane ctor1's merge), and only goes down; the receiver release has no baseline. `-- --update` after converting some; `-- --list` prints every one; a `// lint-constructors: <why>` line directly above a call exempts it.
- `zig build merge-gate -- --lane=<lane> --tip=<sha>` (tools/merge_gate.zig, lane mergegate1 2026-11-28): main runs it before every merge, and it refuses a tip whose evidence directory (`<main checkout>/wpt-results/lanes/<lane>/evidence/`, gitignored) lacks any gate's own output. It reads the gates' raw logs, never a line someone typed: crane-remote job logs, which carry `crane-remote: tree <sha> clean|DIRTY`, `host ... os ...`, `command:` and `exit <rc>` since 2026-11-28, with each `zig build` given `--summary line` so its Build Summary can be matched to it. Since 2026-11-29 (lane gatefix2) a multi-line command also comes as written, in a `crane-remote: script: N lines` block before `command:`. merge_gate reads that block the way the shell reads it: one command per line, `#` comments, heredocs, and the variables an earlier line assigns (`-Dverify-files="$FILES"`). A smoke may run a copy that a `cp` made of zig-out/bin/repl after the console's build. A log from before the block has only the flattened line, which still needs `;` after each command (lesson workflow-merge-gate-reads-the-command-line-crane-remote-flattens-end-each-command-with-a-semicolon.md); wpt_ab's out (`ab.log`, `ab-compare.txt`, `bug-compare.txt`); perf_bench window's out (`WINDOW`, `window.log`, `cost-tip-vs-base.txt`); and `rulings.txt` (`<ruling id>\t<kind>\t<key>`), whose ids count only on main's or the user's `[ruling <id>]` line in tmp/plans/held-files.md. An `evidence-stands` ruling (`<id>\tevidence-stands\t<path>\t<the evidence's tree>\t<why>`, lane tools2) lets one file the lane changes, which a merge of main changed after the evidence, stand for evidence at that one tree (the report prints "<path> stands by [ruling <id>]: <why>"); another tree is refused, and a ruling naming a test file or a gate data file is refused outright. A `verify` ruling (`<id>\tverify\t<test path>`, lane gatefix1) clears an unstable WPT verify's entries for that file only, read from the runner's tally (`verify.log` or `verify/repeat-tally.txt` in the A/B out), and prints each entry it cleared; every other unstable entry still refuses. A `flaky` ruling (`<id>\tflaky\t<suite>\t<test name>\t#<issue>\t<main commit>`, GitHub #210) clears a `zig build test` or test-browser run whose only failures are the launcher's FLAKY verdicts, each named exactly by one: refused when the issue is not open (read with gh), the commit is not main's, or the branch changes the test's file (every file named as the test name's file part); a FAIL, an ORDER-DEPENDENT or a crash beside it is never cleared. A known timing-bound result needs no ruling at all: an A/B loss or unstable verify entry of a file whose latest `tools/wpt_loss_dispositions.txt` entry is `kind = timing-bound`, or of a subtest `tools/wpt_build_differences.txt` lists PASS|FAIL on both builds (and a file loss made only of such subtests), is accepted and printed with its record, both files read at the merge base; only while the file's status is unchanged (a one-subtest file going OK 1 -> OK 0 included), never a crash, timeout or error. It requires the release-console smoke (`ran 42`, built `-Dwpt-runner-release -Dcpu=apple_m1` in the same job), `zig build test` (whole, with the global-state and engine-boundary lines), test-browser and wpt-runner on both OSes, test-verify plain and TSan on both OSes naming every changed `tests/**/*_test.zig` and every changed `tools/**/*.zig` or `tests/wpt_runner/*.zig` that declares a test (test-verify takes those from the suite rooted at the file, or from the one suite rooted in the deepest directory above it - build.zig `finishTestVerify`, lane gatefix2; tools/test_launcher/** is exempt and printed as a note: the launcher cannot verify itself, [ruling gatefix2-3]), a wpt_ab A/B with its bug-finding gate whose every lost file and every subtest that lost its PASS has a ruling, the WPT verify when the A/B changed files, a cost pair when the diff touches a path of `tools/merge_gate_cost_rows.txt` (read at the merge base; lane costfast1, [ruling costfast1-1]), whose window covers every workload the map gives the diff (its WINDOW `workloads=` line, or the whole suite) and runs the memory pass when `tools/merge_gate_memory_paths.txt` asks for it (a path on that list, or an allocation or ownership call an added line of src/ makes) - `merge_gate --cost-plan --tip=<sha>` prints the window's `--only` and `--steps`, and a merge base from before the map reads the retired hot-path list - and a ruling for each entry the branch adds to the exemptions, build differences, handle baseline or unsettled lists and each worklist line it removes. Evidence at another tree counts only when every path between it and the tip is docs, a test file the lane changed (build and A/B evidence only), main's own change to a file the lane does not touch (a test file included), or a gate data file (`gate_data_files`: the worklist, build differences, handle baseline and unsettled list, exemptions, loss dispositions), which voids the A/B and bug-finding evidence and, for the four the wpt_runner suites open at run time (build.zig `addSuiteRuntimeInputs`), `zig build test` and verify too, but never the smoke, the cost pair, test-browser or the wpt-runner build. It prints `OK`, `MISSING` and `REFUSED` lines, each with the line it matched, and exits 0 only when nothing is missing. Its first line names the git blob of the source it was built from. An A/B's list is held to the A/B map (`tools/merge_gate_ab_dirs.txt` at the merge base, read through `tools/ab_dirs.zig`; lane abfast1): the A/B out's `list.txt` must hold every file the diff needs and match the sha256 wpt_ab logged (`merge_gate --ab-plan --tip=<sha>` prints the wpt_ab options), a diff the map does not name needs no A/B, and an A/B's base must be its tip's merge base with main, or a commit that differs from it only in docs, or stand by main's `ab-base` ruling (`<id>\tab-base\t<the A/B's tip>\t<its base>\t<why main's later non-docs paths are disjoint from the lane's diff and the A/B's list>`, [ruling abfast1-8]). A cost window's near-bar time or instruction row (over the bar by its medians at most 1.065, or read with the sides on no common level) that the window's second read cleared (`== SECOND READ` in window.log, `second_read=` in WINDOW, the report's "READ A SECOND TIME" section, lane nearbar1, [ruling nearbar1-1]) needs no ruling and is printed OK with both readings; a row over in both reads is over as before, and a window from before the rule is read as before. What it cannot check (a red test's reason, frozen binaries' provenance, the logs' authenticity) main still checks by hand.
- `zig build check-configure-cache`: no configure poisons Zig 0.17's configure cache and no Run step copies the configure-time environment - a sub-build of `check-configure-environment` per flag set (none, `-Dtest-binaries=engine`, `-Dsanitize-thread`, `-Dverify-base=HEAD`, `-Dsystem-curl`) with `--cache-poison=disallowed`; nothing is compiled; and the missing-then-present case (tools/configure_absence_check.zig, GitHub #79): configured with the engine's configure-time files missing - in a missing directory, and behind a symbolic link whose target is missing - then with them there, the configuration must be made again with the engine ready (the engine names its option and files in the build protocol's `Facts.configure_reads`), and the third configure must come from the cache; part of the whole test run. What build.zig used to ask the machine at configure time, tools/build_probe.zig asks at make time (.claude/rules/build-and-toolchain.md, "The configuration is cached").
- `zig build check-suite-facts` (tools/configurations_agree.zig): what a test executable is told about the engine and the busy Browser is the same with and without -Dsanitize-thread; four configures of the build root, nothing built; part of the whole test run.

## Compile time: what to measure

- `zig build code-size -- <binary> [--base=<binary>]` (tools/code_size_report.zig) groups a binary's functions by generic family from its symbol table - every `V8Interface(X).MethodCallback(...).callback` is one family - with count and bytes: what LLVM emitted, so what LLVM Emit Object (about 60% of a test binary's compile) spent its time on. Pick compile-time targets from it, not from guesses.
- A table the compiler would compute (a sort, a reverse index, a `StaticStringMap.initComptime` of thousands of entries) is computed once by a build step whose output Zig caches, and embedded with `@embedFile` of an anonymous import (build.zig `addGeneratedTables`); its identity with the compile-time result is pinned by a test.

## Known debt — do not add to it

- API-named functions in mixin impls that nothing calls - recorded in
  `tools/impls_naming_baseline.txt`, which may only go down
- V8 references outside src/runtime/engines/v8/ - recorded in
  `tools/engine_boundary_baseline.txt`, which may only go down
- Process-global and threadlocal mutable state - recorded in
  `tools/global_state_baseline.txt`, which may only go down
- Non-Zig tools outside the WPT exception: `tools/update_impl_signatures.py`
- Untested and undocumented code exists

These are real and being paid down. Saying "zero tolerance" about them trains
you to skim.
