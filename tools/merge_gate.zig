//! `merge_gate`: a lane tip merges only with its evidence (lane mergegate1,
//! 2026-11-28). The Antigravity audit (tmp/audit-ag/) found merges whose
//! messages claimed gates that never ran, "0 losses" that were losses and
//! rulings no one made; a rule an agent reads is not a gate. This tool is:
//! main runs it before every merge, and it refuses unless the lane's
//! evidence directory holds, for exactly the tip or a tree that differs from
//! it only where that kind of evidence cannot see (below), every gate's own
//! output - never a line a lane typed.
//!
//!   merge_gate --lane=<lane> --tip=<sha> [--evidence=<dir>] [--held=<file>]
//!              [--main=<ref>] [--cost-rows=<file> --memory-paths=<file>]
//!   merge_gate --cost-plan --tip=<sha> [--main=<ref>]
//!   merge_gate --ab-plan --tip=<sha> [--main=<ref>] [--ab-dirs=<file>]
//!   merge_gate --check-message=<file>
//!
//! `--check-message` is the release-note check (lane notes2, #589): the merge
//! commit's message, drafted in <file> before main commits the merge, must
//! carry `Release-note-category:` (and, unless it is Internal, a public
//! `Release-note:`) - the nightly's notes are grouped by them
//! (tools/release/changes.zig). A message without them is refused with the
//! exact line to add. A lane tip is not a merge commit, so the lane's own
//! check cannot see the message; this one runs on the message main wrote.
//!
//! The evidence directory (default <main checkout>/wpt-results/lanes/<lane>/
//! evidence/, gitignored: the logs are megabytes, and a committed record
//! would move the tip it describes) holds:
//!
//! - crane-remote job logs, any names. Each carries the header and trailer
//!   tmp/remote/crane-remote.sh prints since 2026-11-28 (`crane-remote: tree
//!   <sha> clean|DIRTY ...`, `host <h> os <os> ...`, `command: <cmd>`, and
//!   `crane-remote: exit <rc> at ...`): the tree, the OS and the command are
//!   read from the log, the kind of gate from the command. A command of
//!   several lines is read from the `crane-remote: script: N lines` block
//!   before `command:` (crane-remote since lane gatefix2, 2026-11-29: each
//!   line as written), the way the shell reads it - lines, comments,
//!   heredocs, and the variables an earlier line assigns; a log from before
//!   the block has only the flattened line, read as it always was. A command
//!   may chain several `zig build` invocations; each must print its Build
//!   Summary (`--summary line`), and the summaries are matched to the
//!   invocations in order - a count that does not match is NOT RECONCILED;
//! - one directory per wpt_ab out (`ab.log`, `ab-compare.txt`,
//!   `bug-compare.txt`, and for a verify that was not STABLE the runner's
//!   tally, `verify.log` or `verify/repeat-tally.txt`), or the crane-pool
//!   window log that printed wpt_ab's log;
//! - one directory per perf_bench window out (`WINDOW`, `window.log`,
//!   `cost-tip-vs-base.txt`);
//! - `rulings.txt`: `<ruling id>\t<kind>\t<key>` per ruled finding - kinds
//!   wpt-loss (a file path, or `<test id> :: <subtest>`), bug-gate (a CRASH
//!   path, a NEW difference's `<test>\t<subtest>`, or `*`), cost (`<workload>
//!   <measure>`, or `*`), cost-waived (`*`, or `only`), ab-waived (`*`, or
//!   a worklist file the A/B's list may lack: lane mgred1), red-waived
//!   (main's reason the change needs no red: below),
//!   exemption, build-difference, handle-baseline, handle-unsettled and
//!   worklist-removal (the list entry's key), verify (a test path: it
//!   clears the unstable WPT verify entries of that file only, and every
//!   entry it clears is printed), evidence-stands (`<path>\t<the
//!   evidence's tree>\t<why>`: below), flaky (GitHub #210: below),
//!   ab-base and cost-base (`<tip>\t<base>\t<why>`: below), floor-moved
//!   (`<suite>\t<to suite>[,<to suite>...]`: below) and floor-removed
//!   (`<suite>`: below) and floor-retired (`<suite>\t<file>[,<file>...]`:
//!   below). An id
//!   counts only when tmp/plans/held-files.md has a line from main (` main:`)
//!   or a `USER RULING` line carrying `[ruling <id>]` - the newest such line,
//!   since two lanes that reuse a name reuse its ids: a lane cannot rule on
//!   its own findings.
//!
//! A waiver binds to the tree it was ruled for (lane mgfix1, post-audit 406):
//! `ab-waived`, `cost-waived`, `bug-gate *` and `cost *` waive a gate, not a
//! finding, so a line from a lane's last batch carried into its next one
//! (drain1, 2026-12-12). Such a line takes a tree column - `<id>\t<kind>\t
//! <key>\t<tree>` - or else stands for the commits main's lines for its id
//! name; it counts only where that tree stands for what it waives: the tip,
//! as an A/B's evidence would (`ab-waived`) or a build's (`cost-waived`), or
//! the A/B's or the window's own tip (`bug-gate *`, `cost *`). A waiver that
//! binds to no tree is refused with each tree and why it does not stand.
//!
//! The red (lane mgred1, GitHub #594; the user's approval of 2026-12-17
//! 9:20 AM ET): a branch that changes code tools/merge_gate_red_paths.txt
//! names (read at the merge base; docs, test files and gate data never
//! count; a merge base without the file reads no rule) needs a red log: a
//! crane-remote log on a CLEAN tree - a DIRTY one is refused, "re-run it
//! clean at <commit>" - at a commit that is a proper ancestor of the tip and
//! still lacks one of the branch's code changes (a red at a commit holding
//! the whole fix failed with the fix in; one that reached main through a
//! merge before the merge base is an earlier change's red, while main's own
//! first-parent commit counts), in which a test fails by name:
//! `error: '<name>' failed:` under its suite's launcher line, or verify
//! mode's `VERIFY FAIL <name>: batched a/b ..., alone c/d` (a flake's red is
//! its repeat count). That test must pass at the tip by name: a `VERIFY PASS
//! <name>` line, or a launcher batch line of its suite at a clean tree that
//! stands for the tip, selecting it (no filter, or a pattern that matches
//! the whole name) with every selected test passing and none skipped, its
//! `test "<decl>"` still in the tip - the launcher prints no other passing
//! test's name. Each red accepted is printed with both lines and quoted for
//! the merge message (`checkRed`). Main's `red-waived` ruling (`<id>\tred-
//! waived\t<why>\t<tree>`: a pure refactor, a performance-only change with
//! no behaviour to fail, coverage that already exists) stands in for one, at
//! the tree it was ruled for. On 2026-12-16 and 17 two lanes' reds came from
//! dirty trees and were caught only by reading them.
//!
//! When evidence at tree E counts for tip T: every path that differs between
//! them is one of
//!   DOCS      docs/**, .claude/rules/**, any *.md outside specs/, src/, tests/wpt*,
//!             and a *.md under src/ that no build step reads (lane mgfix2,
//!             after cdp2a added prose to src/devtools/README.md following its
//!             gates): one a .zig file at the evidence's tree or at the tip
//!             names in an `@embedFile("...")` (resolved against that file's
//!             directory), or build.zig (or a file it imports by path) names by
//!             its path, stays a lane file (`MdReads`, `Context.isDocs`). The
//!             A/B and cost bases (`docsOnlyBetween`) and a train's disjointness
//!             keep the path-only rule, which counts every src/ file as code;
//!   TESTFILE  tests/**/*_test.zig (not under tests/wpt/) the lane changed;
//!   MAIN-ONLY a path no lane commit changed at either end (its blob at E is
//!             the one at merge-base(E, main), and at T the one at
//!             merge-base(T, main)): main's own change to a file the lane
//!             does not touch (the integrator handoff's rule 8);
//!   GATE DATA one of the WPT gate's lists (`gate_data_files`): the
//!             worklist, the build differences, the handle baseline and
//!             unsettled list, the exemptions, the loss dispositions.
//! Build evidence (the release smoke, the cost pair) takes all four;
//! the WPT runners' evidence (the A/B, the bug-finding gate) takes DOCS,
//! TESTFILE and MAIN-ONLY - the runners read the gate data; the test suites'
//! (zig build test, verify) take DOCS, MAIN-ONLY and the gate data files no
//! suite opens at run time (build.zig addSuiteRuntimeInputs opens the
//! worklist, the build differences and the two handle lists); the other
//! native gates (test-browser, the wpt-runner build) take DOCS, MAIN-ONLY and
//! GATE DATA. A changed test needs its own run.
//!
//! A file the lane changes that differs between E and T (a later lane
//! commit, or main's hunk in it brought by a merge of main) voids every kind
//! of evidence, unless main rules that the evidence stands: an
//! `evidence-stands` ruling (tools2 item 0, [ruling tools2-1]; af-common.md
//! "EVIDENCE THAT STANDS") names that file, the tree E and why main's hunk
//! cannot affect it. It lets that one file stand for evidence at E only -
//! another tree is refused, and the report prints "<path> stands by [ruling
//! <id>]: <why>" beside each item it lets through. It never covers a test
//! file or a gate data file: a ruling naming one is refused.
//!
//! The kinds an evidence-stands ruling covers (lane mgtool3, GitHub #602):
//! an optional last column, `<path>\t<tree>\t<why>\t<kinds>`, names them,
//! comma-separated, from `ab` (the A/B, its bug-finding gate and WPT
//! verify), `native` (zig build test, test-browser, the wpt-runner build,
//! test-verify, check-cross-links), `smoke`, `cost-instructions` (a Linux
//! instruction window, or a Mac pair's default pass) and `cost-memory` (the
//! memory pass, a Mac pair's own included). Such a ruling lets the file stand
//! only for evidence of those kinds (`EvidenceKinds`, `Context.standing`):
//! a refactor on a per-call path leaves the A/B and the memory window
//! standing and not the instruction pair ([ruling clk574-10]). A ruling
//! without the column covers every kind, as before; an unknown kind refuses
//! the line.
//!
//! Known timing-bound results need no ruling (`TimingBound`): an A/B loss or
//! an unstable WPT verify entry of a file whose latest disposition in
//! tools/wpt_loss_dispositions.txt is timing-bound (and not resolved by a
//! fix, `resolved_by`: lane gatefix2), or of a subtest
//! tools/wpt_build_differences.txt lists PASS|FAIL on both builds, is
//! printed with that record and accepted; both files are read at the merge
//! base.
//!
//! Verify is required for every changed tests/**/*_test.zig, and for every
//! changed tools/**/*.zig or tests/wpt_runner/*.zig that declares a test,
//! but the test launcher's own files (tools/test_launcher/**: the launcher
//! cannot verify itself; [ruling gatefix2-3]).
//!
//! Verify runs plain on both OSes and under ThreadSanitizer on Linux; under
//! ThreadSanitizer on macOS too only when the branch touches macOS-specific
//! code: a path on main's macOS list (tools/merge_gate_macos_paths.txt, read
//! at the merge base), or a token of an OS branch that an added or removed
//! code line names (the user's decision of 2026-12-14 2:23 PM ET, "4 yes";
//! lane gate2, [ruling gate2-1]; `deriveMacosTsan`). With no list at the
//! merge base, both OSes. `--verify-plan` prints a tip's files and OSes.
//!
//! A merge train (the same decision, "1 yes"): a `train.txt` in the evidence
//! names a tree the integrator built from main and up to two ready lanes'
//! tips. The macOS native gate, macOS plain verify (naming every member's
//! changed tests) and the release smoke, run once at that tree, count for
//! each member when git shows the tree is main plus exactly its members
//! (docs aside: no gate reads them), their files and WPT areas disjoint
//! (`checkTrain`): the tree that merges.
//! Every other kind of evidence is the member's own, at its tip.
//!
//! The release smoke (lane norepl1, [ruling norepl1-1]: the repl is retired,
//! and the binary that ships is what the smoke proves): a macOS job builds
//! the release crane as published (`zig build crane-release -j2
//! -Dcpu=apple_m1`, never the ReleaseFast build) and runs `crane --dump-dom`
//! on the smoke page, which must print exactly
//! `<html><head></head><body>42</body></html>` after the build and never say
//! it started without its snapshot (`smokeShape`, `isSmokeLine`).
//!
//! A release smoke from the console store (lane gate3; main's rulings
//! macwork1-3, gate3-1 and gate3-2): a Mac that built the release crane as
//! published for a clean tree keeps it in its store (tmp/remote/
//! console-store.sh), and a later smoke at that tree needs no rebuild. Its
//! job's whole command is the store's verb, `bash $HOME/crane-console-store.sh
//! smoke <tree40>`, which clones the entry, prints its BUILD_INFO, its
//! SHA256SUMS and their check, and its crane.modes, runs the clone's dump of
//! the smoke page and prints the crane's exit (`storeSmokeItem`). The crane's
//! identity is what the store recorded when the building job kept it -
//! BUILD_INFO's tree= with zig=, and SHA256SUMS - never the smoke job's own
//! commit, so it stands only where tree= is exactly the git tree that
//! merges: the tip's, or a standing train's (`Context.storeStanding`). No
//! class of difference carries it, docs included. A MISS (that Mac's store
//! had no console of the tree) ran nothing and is no gate.
//!
//! Policy is read at merge-base(T, main), never from the lane's tree: the
//! cost pair's (lane costfast1, [ruling costfast1-1]; tools/cost_rows.zig).
//! The row map (tools/merge_gate_cost_rows.txt) says which changed paths
//! need a pair and which workloads it must cover - the window's WINDOW
//! `workloads=` line must hold every one, or it ran the whole suite - and
//! the memory list (tools/merge_gate_memory_paths.txt) whether it needs the
//! memory pass: a path on it, or an allocation call an added line
//! of src/ names. A window timed on Linux is noted: it counts no
//! instructions. `--cost-plan` prints the window's --only and --steps for a
//! tip. A merge base from before the row map reads the hot-path list
//! (tools/merge_gate_hot_paths.txt), any of whose paths needs a pair.
//!
//! A pair over several windows (lane mgpair1, GitHub #582; [ruling
//! mgpair1-1]): each side of a pair - a Mac pair, a Linux instruction
//! verdict, a split pair's Mac memory half - is the group of windows of that
//! kind that stand for the tip, of one tip and one base (`findCostGroup`); of
//! several groups the newest tree's decides, not folder order. A window that
//! printed no VERDICT (a diagnostic run) joins no group. The windows' WINDOW
//! `workloads=` must not overlap (two verdicts for one row) and together hold
//! every workload the diff needs; each is judged by its own verdict
//! (`checkGroupRows`). geo6's pair, split over the geometry pages and the
//! rest, was waived by hand ([ruling geo6-9]). The memory half need not share
//! the instruction side's tip: it stands for the lane's tip on its own, so a
//! file of the lane's changed after it needs main's `evidence-stands` ruling
//! for its tree (clk574's pair, waived by [ruling clk574-12]); its rows are
//! checked as the instruction side's are.
//!
//! Rows main added after a pair (lane mgtool3, GitHub #619, [ruling
//! mgtool3-1]): each group is held to tests/perf/suite.json at its own tip,
//! the state it was drawn from (`groupNeed`). A row the diff needs that the
//! suite there did not have - main added it after the pair - is required
//! only when a row-map line of the lane's own diff names it by a glob; a
//! WIDE line (`*`) and the baseline name no row in particular, and the rows
//! not required are listed in a NOTE. A whole-suite window measured the
//! suite at its own tip (`measuredRows`). A row the lane's line does name
//! is measured by a window over only the rows the older pair's tip lacked:
//! at a later tip that has it as an ancestor, such a window joins the older
//! group instead of deciding as the newest (`joinTarget`), so the lane never
//! re-runs the whole suite for it; a later window that measures a row the
//! older tip already had joins nothing. With the suite at a pair's tip
//! unreadable, every row is required, as before. seq1 re-ran its whole
//! suite for mdperf1's four dump rows ([ruling seq1-12]).
//!
//! The A/B's list (lane abfast1, [rulings abfast1-3, -4]; the user's
//! decision of 2026-12-09, "go 1+2"): the A/B map
//! (tools/merge_gate_ab_dirs.txt, read at the merge base through
//! tools/ab_dirs.zig) derives from the lane's paths - a moved tests/wpt
//! gitlink read through the submodule - the worklist files the A/B must
//! run: the whole worklist for a WIDE path, else the mapped directories, the
//! fixed 1-in-4 sample and the changed Crane tests. The A/B out's list.txt
//! must hold every one (more is allowed) and match the sha256 wpt_ab logged
//! for it. The sample (or, WIDE, the whole worklist) is read at the A/B's own
//! tip, where wpt_ab drew it - main's insertions shift a sample taken by line
//! number - and the lane's mapped directories (a WIDE plan's too) and Crane
//! changes at the lane's tip; a file main added to the worklist after the
//! A/B's tip outside those areas is main's, gated by its own lane's A/B, and
//! is not required (lane mgpair1, GitHub #600, [ruling mgpair1-1];
//! `abRunNeed`; it retires per-file waivers such as clk574-13, bfh1-21 and
//! geo6-11). A diff the map does not name needs no A/B and no ruling. Every
//! A/B's base must be its tip's merge base with main, or a commit that
//! differs from it only in docs, or stand by main's `ab-base` ruling
//! ([ruling abfast1-8]: `<id>\tab-base\t<the A/B's tip>\t<its base>\t<why
//! main's later non-docs paths are disjoint from the lane's diff and the
//! A/B's list>`). `--ab-plan` prints the wpt_ab options.
//!
//! A release build's graph (lane infra1, queue 244, [ruling infra1-2]): a
//! lane that changes a file the release builds' configuration depends on
//! (`changesBuildGraph`: build.zig and the files it imports by path,
//! build.zig.zon, every *_build.zig and *_build_protocol.zig, an engine's
//! build/ directory, tools/release/) needs `zig build check-cross-links`
//! with the nightly's flags (tools/release/targets.zig `checkArgs`) for each
//! release target, on that target's builder OS. The macos-x86_64 cross build
//! broke at 64576a980 (#105: a host snapshot generator linked with the
//! target's archives) and nobody saw it for three days, because only the
//! nightly cross-builds. The check is the configure-time graph rule that
//! fails there and passes at its parent: it compiles nothing.
//!
//! A test gate runs every suite (lane infra1, queue 284): `zig build test`
//! counts only with -Dlaunch-seed=random - with the default seed (or any
//! fixed one) a suite whose test binary already ran in that cache is a cache
//! hit, neither run nor counted, and infra1's batch 2 gate passed with 38 of
//! 175 suites. And a per-suite floor: the run must hold every suite of the
//! reference run on its OS - the newest (by commit time) passing random-seed
//! `zig build test` in another lane's evidence directory (`--floor-root`,
//! default <main checkout>/wpt-results/lanes) whose tree is an ancestor of the
//! RUN's own merge base with main - each with no more than max(3, 5%) fewer
//! tests (`floorAllows`). The run's base, not the tip's (queue 336,
//! [ruling infra2-17]): a run that stands for a later tip across a merge of
//! main (MAIN-ONLY) never ran the tests main added after its base, and held to
//! the tip's base it was refused until the lane ran the whole test step again
//! after every merge of main (net2, conc1: 1-2 h each, 2026-12-08). The delta
//! comes from git alone, so no ruling is asked for. With no reference on an
//! OS the floor is noted and not checked. A suite whose tests main moved into
//! other suites (queue 379: webdriver_keys into src-webdriver, d5f99b575,
//! merged by hand twice under [rulings vendor1-4, costbase1-4]) stands by
//! main's `floor-moved` ruling - `<suite>\t<to suite>[,<to suite>...]` - when
//! the run's count across it and the suites named reaches the reference's
//! count across them within the same slack; each named suite is still held
//! to its own count. A suite that left the build (lane mgfix1, post-audit
//! 407: drain1's #409 deleted tools-scope_leak_baseline with its tool, and
//! the reference - nyt1's run from before it, newer by commit time than any
//! run after it - refused every lane since) is read from the build files
//! (build.zig and the files it imports by path), where its name is a quoted
//! string: named at the reference's tree and at none of the run's merge
//! base, the run's tree or the tip, main removed it, and it is not expected;
//! named at the run's merge base but not at the run's tree or the tip, the
//! branch removed it, and it stands by main's `floor-removed` ruling
//! (`<suite>`); still named at the run's tree or the tip, it did not run
//! though the build has it, and no ruling excuses it. A name the build
//! computes (wpt_runner-<stem>, tests-<dir>) is in no build file, so the
//! floor holds for it and a `floor-removed` ruling is refused; post-audit 408
//! is the build's own record of the suites it registered.
//!
//! Tests that left with deleted files (lane mgfix2; rename3, #519, deleted four
//! src/platform files with 26 test blocks, so src-platform ran 13 tests against
//! a reference of 39, and main merged it by hand under [ruling rename3-8]): a
//! suite whose run is short because the branch deleted the source files that
//! held its tests stands by main's `floor-retired` ruling - `<suite>\t<file>
//! [,<file>...]`, each file repo-relative. merge_gate checks that each file
//! exists at the run's merge base and is absent at the tip, counts its
//! top-level `test "` blocks at the merge base (lines that start with
//! `test "`: a count, not a parse of Zig), lowers the suite's reference count
//! by the total, and applies the usual slack (`floorAllows`) to what is left.
//! It refuses a file still present at the tip, a file with no test block, a
//! file the merge base lacks, more blocks than the reference ran, and a suite
//! the reference did not run or the run did not. The OK line names the ruling,
//! the files and the count (`Context.retiredBlocks`).
//!
//! Tests main deleted with their files ([ruling mgfix2-1]; rename3 deleted
//! tests/platform/platform_backend_test.zig, and every lane gating before a
//! post-rename3 reference ran tests-platform 295 against 327): when a suite ran
//! fewer tests than the reference, the top-level test blocks of each file of
//! that suite that exists at the REFERENCE's tree and at none of the run's
//! merge base, the run's tree or the tip - main deleted it, the three-tree
//! test `suiteRemoval` uses - lower the suite's reference before `floorAllows`,
//! with no ruling. A file the branch deleted exists at the merge base and is
//! never counted (it needs `floor-retired`). A suite's files come from its name
//! (`suiteDir`): `tests-<dir>` is tests/<dir>/'s `*_test.zig` files, `src-<x>`
//! the `.zig` files under src/<x>/; any other name has none derivable, the floor
//! holds, and the refusal says so. The OK line names the files and the count.
//!
//! A known flake (GitHub #210): a `zig build test` or test-browser run
//! whose only failures are the launcher's FLAKY or ORDER-DEPENDENT verdicts
//! (`flakyVerdicts`; ORDER-DEPENDENT since lane build443, GitHub #446:
//! each `error: '<name>' failed:` followed by `FLAKY <name> (...)` or
//! `ORDER-DEPENDENT <name> (...)`, the
//! batch lines counting nothing else, the Build Summary's failed tests
//! those verdicts and its failed steps their suites, nothing crashed or
//! timed out) counts when each verdict has a `flaky` ruling of main's -
//! `<suite>\t<test name>\t#<issue>\t<main commit>`, the exact suite and
//! test - whose commit is one of main's, whose issue is open (gh, `Issues`:
//! unreadable is refused) and none of whose test's files (`testFiles`) the
//! branch changes. It clears that test's verdict only: a FAIL, a crash in
//! the summary or any other failure beside it
//! leaves the run refused, and a run with a FLAKY is never a per-suite
//! floor reference. Each cleared test is printed with its ruling.
//!
//! A flake in a chained gate (lane mgtool3, GitHub #614): a job whose steps
//! are chained with `&&` stops at the flaky step and exits 1, so the job's
//! exit was read as a failure of every step before the verdicts were. The
//! command's chain is now run as the shell runs it over the log's own Build
//! Summaries (`chainRun`: `&&`, `||`, `;`, newlines and `set -e`); when every
//! section is accounted for and the step whose status the job exited with is
//! a test or test-browser step that failed only by such verdicts
//! (`flakyStop`), the exit is that step's: each step that ran is judged by
//! its own Build Summary, the flaky one by its `flaky` rulings, and each step
//! the chain then skipped is no run - never the gate of its kind, and MISSING
//! with where the chain stopped unless another run of it stands. A chain with
//! a compound command or a negation, a job cut short, or any exit but 1 is
//! refused as before.
//!
//! Every count it accepts is printed with the line it matched (lesson
//! workflow-a-count-is-a-claim-about-its-pattern...). Exit: 0 every gate has
//! its evidence; 1 refused (each MISSING / REFUSED line says why); 2 an input
//! the tool cannot read.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const stdout_stream = @import("stdout_stream.zig");
const cost_rows = @import("cost_rows.zig");
const ab_dirs = @import("ab_dirs.zig");
const release_targets = @import("release_targets");
// The notes' trailer rules: the file the release tool prints the notes with (a relative import, so build.zig needs no change).
const release_changes = @import("release/changes.zig");
// The launcher's filter glob: a green batch line selected a test by name only as the launcher matches it (a relative import, as above).
const launcher_filter = @import("test_launcher/filter.zig");

const mem = std.mem;

/// This file's own text: the binary names the source it was built from as a
/// git blob id, which `git rev-parse <main>:tools/merge_gate.zig` checks.
const self_source = @embedFile("merge_gate.zig");

pub const Exit = enum(u8) { pass = 0, refuse = 1, input = 2 };

// ---------------------------------------------------------------------------
// Paths: what a difference between two trees can be.

/// A tool's file or a WPT-runner module, whose tests live in the file
/// itself (tools/**/*.zig, tests/wpt_runner/*.zig): test-verify takes it by
/// name from the executable that holds it (-Dverify-files=tools/merge_gate.zig,
/// tools/perf_bench/cost.zig; build.zig finishTestVerify, lane gatefix2).
pub fn isTestHostPath(p: []const u8) bool {
    if (!mem.endsWith(u8, p, ".zig")) return false;
    if (mem.startsWith(u8, p, "tools/")) return true;
    const runner = "tests/wpt_runner/";
    return mem.startsWith(u8, p, runner) and mem.indexOfScalar(u8, p[runner.len..], '/') == null;
}

/// A file of the test launcher's own: exempt from the verify requirement
/// ([ruling gatefix2-3], 2026-11-29). The launcher cannot verify itself: its
/// own tests (build.zig `own_tests`) run outside launch.test_exes, so
/// test-verify has no executable for them and ThreadSanitizer never
/// instruments them; they still run in `zig build test`.
pub fn isVerifyExempt(p: []const u8) bool {
    return mem.startsWith(u8, p, "tools/test_launcher/");
}

/// Whether a Zig file declares a test: a top-level `test "name" {`,
/// `test name {` or `test {` at the start of a line.
pub fn hasTestBlock(text: []const u8) bool {
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |l| {
        if (mem.startsWith(u8, l, "test ") or mem.startsWith(u8, l, "test{")) return true;
    }
    return false;
}

/// A path no build, test or gate reads: documentation. By the path alone:
/// Markdown under src/ is docs only when no build step reads it, which takes
/// the tree (`isSrcMarkdown`, `isDocsAt`), so here it is not.
pub fn isDocsPath(p: []const u8) bool {
    if (mem.startsWith(u8, p, "docs/")) return true;
    if (mem.startsWith(u8, p, ".claude/rules/")) return true;
    if (mem.endsWith(u8, p, ".md")) {
        // specs/ feeds codegen; src/ may embed a file (`isSrcMarkdown`); tests/wpt* are test inputs.
        for ([_][]const u8{ "specs/", "src/", "tests/wpt" }) |x| if (mem.startsWith(u8, p, x)) return false;
        return true;
    }
    return false;
}

/// Markdown under src/: docs (lane mgfix2) unless a build step reads it - a
/// `.zig` file's `@embedFile` or a build file's path (`MdReads`). cdp2a
/// (2026-12-16) added prose to src/devtools/README.md after its gates, and
/// merge_gate counted the file as a lane file and voided the evidence.
pub fn isSrcMarkdown(p: []const u8) bool {
    return mem.startsWith(u8, p, "src/") and mem.endsWith(u8, p, ".md");
}

/// What a tree's build reads of its Markdown (lane mgfix2): the targets of
/// every `@embedFile("...")` in its .zig files (`embedFileTargets`), and the
/// text of build.zig and the files it imports by path, where a Markdown file
/// is read when its repo-relative path appears.
pub const MdReads = struct {
    embedded: PathSet = .empty,
    build_texts: []const []const u8 = &.{},

    pub fn reads(r: MdReads, p: []const u8) bool {
        if (r.embedded.contains(p)) return true;
        for (r.build_texts) |t| if (mem.indexOf(u8, t, p) != null) return true;
        return false;
    }
};

/// `tree`'s `MdReads`: `git grep -l @embedFile` over its .zig files (no
/// match is git's exit 1, read as none), each file's targets, and the build
/// files' text.
pub fn mdReadsAt(arena: Allocator, git: Git, tree: []const u8) !MdReads {
    var r: MdReads = .{};
    const out = (try git.run(arena, &.{ "grep", "-l", "--no-color", "-F", "-e", "@embedFile", tree, "--", "*.zig" })) orelse "";
    const prefix = try std.fmt.allocPrint(arena, "{s}:", .{tree});
    var lines = mem.tokenizeAny(u8, out, "\r\n");
    while (lines.next()) |l| {
        const file = if (mem.startsWith(u8, l, prefix)) l[prefix.len..] else l;
        const text = (try git.show(arena, tree, file)) orelse continue;
        for (try embedFileTargets(arena, file, text)) |t| try r.embedded.put(arena, t, {});
    }
    var texts: std.ArrayList([]const u8) = .empty;
    if (try git.show(arena, tree, "build.zig")) |build| {
        try texts.append(arena, build);
        for (try buildImports(arena, build)) |imp| if (try git.show(arena, tree, imp)) |t| try texts.append(arena, t);
    }
    r.build_texts = texts.items;
    return r;
}

/// A native test file: compiled into a test executable only, never into
/// the release crane or the WPT runners.
pub fn isTestFilePath(p: []const u8) bool {
    if (!mem.startsWith(u8, p, "tests/") or !mem.endsWith(u8, p, "_test.zig")) return false;
    return !mem.startsWith(u8, p, "tests/wpt/");
}

/// `pattern` against `s`: `**` is any run of characters, `/` included; `*`
/// any run without `/`; every other character is itself (cost_rows.zig's).
pub const globMatch = cost_rows.globMatch;

/// Evidence kinds by what a tree difference may hide from them.
pub const Reach = enum {
    /// Built products: the release crane and the consoles a cost pair
    /// times. Test files, docs and the gate data files are not in them.
    build,
    /// The WPT runners' runs: an A/B and its bug-finding gate. Test files and
    /// docs are not in them; the gate data files are read by them.
    runner,
    /// The test suites' runs: `zig build test` and test-verify. Only docs are
    /// outside them, and the gate data files no suite opens.
    suites,
    /// The other native gates (test-browser, the wpt-runner build): only docs
    /// and the gate data files are outside them.
    native,
};

/// A gate data file: one of the WPT gate's lists.
pub const GateData = struct {
    path: []const u8,
    /// A test suite opens it at run time (build.zig addSuiteRuntimeInputs):
    /// a change to it can fail `zig build test`.
    suite_reads: bool,
};

/// The gate data files. No build compiles them in, so a lane change to one
/// leaves build evidence (the smoke, a cost pair) and the native builds
/// standing; the WPT runners and their tools read them, so it voids an A/B
/// and its bug-finding gate. The rule follows what reads each file: build.zig
/// `addSuiteRuntimeInputs` makes the wpt_runner suites open the first four at
/// run time (tests/wpt_runner/config.zig's worklist allowlist test,
/// build_compare.zig's "committed known-differences file parses" and
/// "checked-in unsettled list parses" tests), so a change to one of those
/// also voids `zig build test` and verify (main, 12:56 AM ET 2026-11-29).
pub const gate_data_files = [_]GateData{
    .{ .path = "tests/wpt_0_1_worklist.txt", .suite_reads = true },
    .{ .path = "tools/wpt_build_differences.txt", .suite_reads = true },
    .{ .path = "tools/wpt_handle_leaks_baseline.txt", .suite_reads = true },
    .{ .path = "tools/wpt_handle_unsettled.txt", .suite_reads = true },
    .{ .path = "tools/wpt_gate_exemptions.txt", .suite_reads = false },
    .{ .path = "tools/wpt_loss_dispositions.txt", .suite_reads = false },
};

/// Why `path`, which differs between the evidence's tree and the tip, does
/// or does not leave the evidence standing.
pub const PathClass = enum { docs, testfile, main_only, gate_data, lane };

pub fn classifyPath(path: []const u8, lane_at_evidence: *const PathSet, lane_at_tip: *const PathSet) PathClass {
    return classifyPathAs(path, isDocsPath(path), lane_at_evidence, lane_at_tip);
}

/// `classifyPath` with the docs question answered by the caller, who may
/// need a tree to answer it (`Context.isDocs`: Markdown under src/).
pub fn classifyPathAs(path: []const u8, is_docs: bool, lane_at_evidence: *const PathSet, lane_at_tip: *const PathSet) PathClass {
    if (is_docs) return .docs;
    // Main's own change first: a test file (or gate data file) only main
    // changed is main's, gated by main's merge (the integrator handoff's
    // rule 8), as any other file of main's the lane does not touch.
    if (!lane_at_evidence.contains(path) and !lane_at_tip.contains(path)) return .main_only;
    if (isTestFilePath(path)) return .testfile;
    if (gateData(path) != null) return .gate_data;
    return .lane;
}

pub fn gateData(path: []const u8) ?GateData {
    for (gate_data_files) |g| if (mem.eql(u8, g.path, path)) return g;
    return null;
}

pub fn classAllowed(c: PathClass, path: []const u8, reach: Reach) bool {
    return switch (c) {
        .docs, .main_only => true,
        .testfile => reach == .build or reach == .runner,
        .gate_data => switch (reach) {
            .build, .native => true,
            .runner => false,
            .suites => if (gateData(path)) |g| !g.suite_reads else false,
        },
        .lane => false,
    };
}

pub const PathSet = std.StringHashMapUnmanaged(void);

// ---------------------------------------------------------------------------
// git, behind a seam the tests replace.

pub const Git = struct {
    ctx: *anyopaque,
    /// stdout of `git <argv>`, or null when git exited non-zero.
    runFn: *const fn (ctx: *anyopaque, arena: Allocator, argv: []const []const u8) anyerror!?[]const u8,

    pub fn run(g: Git, arena: Allocator, argv: []const []const u8) !?[]const u8 {
        return g.runFn(g.ctx, arena, argv);
    }

    /// The full commit `rev` names, or null.
    pub fn resolve(g: Git, arena: Allocator, rev: []const u8) !?[]const u8 {
        const out = (try g.run(arena, &.{ "rev-parse", "--verify", "--quiet", try std.fmt.allocPrint(arena, "{s}^{{commit}}", .{rev}) })) orelse return null;
        const t = mem.trim(u8, out, " \t\r\n");
        return if (t.len == 40) t else null;
    }

    /// The git tree `rev` names (`<rev>^{tree}`), or null: a store console's
    /// identity is a tree, not a commit (lane gate3).
    pub fn treeOf(g: Git, arena: Allocator, rev: []const u8) !?[]const u8 {
        const out = (try g.run(arena, &.{ "rev-parse", "--verify", "--quiet", try std.fmt.allocPrint(arena, "{s}^{{tree}}", .{rev}) })) orelse return null;
        const t = mem.trim(u8, out, " \t\r\n");
        return if (isFullSha(t)) t else null;
    }

    pub fn mergeBase(g: Git, arena: Allocator, a: []const u8, b: []const u8) !?[]const u8 {
        const out = (try g.run(arena, &.{ "merge-base", a, b })) orelse return null;
        const t = mem.trim(u8, out, " \t\r\n");
        return if (t.len == 40) t else null;
    }

    pub fn isAncestor(g: Git, arena: Allocator, a: []const u8, b: []const u8) !bool {
        return (try g.run(arena, &.{ "merge-base", "--is-ancestor", a, b })) != null;
    }

    /// The paths that differ between two commits (renames as two paths).
    pub fn names(g: Git, arena: Allocator, a: []const u8, b: []const u8, filter: ?[]const u8) ![]const []const u8 {
        var argv: std.ArrayList([]const u8) = .empty;
        try argv.appendSlice(arena, &.{ "diff", "--name-only", "--no-renames", "-z" });
        if (filter) |f| try argv.append(arena, try std.fmt.allocPrint(arena, "--diff-filter={s}", .{f}));
        try argv.appendSlice(arena, &.{ a, b });
        const out = (try g.run(arena, argv.items)) orelse return error.GitDiffFailed;
        var list: std.ArrayList([]const u8) = .empty;
        var it = mem.tokenizeScalar(u8, out, 0);
        while (it.next()) |p| {
            const t = mem.trim(u8, p, "\n");
            if (t.len > 0) try list.append(arena, t);
        }
        return list.items;
    }

    pub fn show(g: Git, arena: Allocator, rev: []const u8, path: []const u8) !?[]const u8 {
        return g.run(arena, &.{ "show", try std.fmt.allocPrint(arena, "{s}:{s}", .{ rev, path }) });
    }

    /// The committer time of `rev` (seconds since the epoch), or null.
    pub fn commitTime(g: Git, arena: Allocator, rev: []const u8) !?i64 {
        const out = (try g.run(arena, &.{ "log", "-1", "--format=%ct", rev })) orelse return null;
        return std.fmt.parseInt(i64, mem.trim(u8, out, " \t\r\n"), 10) catch null;
    }
};

/// The real git, run in the current directory.
pub const ProcessGit = struct {
    io: Io,

    pub fn git(self: *ProcessGit) Git {
        return .{ .ctx = self, .runFn = runImpl };
    }

    fn runImpl(ctx: *anyopaque, arena: Allocator, argv: []const []const u8) anyerror!?[]const u8 {
        const self: *ProcessGit = @ptrCast(@alignCast(ctx));
        var full: std.ArrayList([]const u8) = .empty;
        try full.append(arena, "git");
        try full.appendSlice(arena, argv);
        const r = try std.process.run(arena, self.io, .{ .argv = full.items });
        return if (r.term.success()) r.stdout else null;
    }
};

/// The real issue states (GitHub #210): `gh api repos/<repo>/issues/<n>
/// --jq .state`, run where main runs merge_gate, with gh signed in there.
/// Anything but "open" or "closed" - gh missing, offline, signed out - is
/// null, and the `flaky` ruling is refused.
pub const GhIssues = struct {
    io: Io,
    repo: []const u8 = "crane-casa/crane",

    pub fn issues(self: *GhIssues) Issues {
        return .{ .ctx = self, .stateFn = stateImpl };
    }

    fn stateImpl(ctx: *anyopaque, arena: Allocator, number: u32) anyerror!?IssueState {
        const self: *GhIssues = @ptrCast(@alignCast(ctx));
        const path = try std.fmt.allocPrint(arena, "repos/{s}/issues/{d}", .{ self.repo, number });
        const r = std.process.run(arena, self.io, .{ .argv = &.{ "gh", "api", path, "--jq", ".state" } }) catch return null;
        if (!r.term.success()) return null;
        return parseIssueState(r.stdout);
    }
};

/// gh's `.state` of an issue: "open" or "closed"; anything else is null.
pub fn parseIssueState(text: []const u8) ?IssueState {
    const t = mem.trim(u8, text, " \t\r\n");
    if (mem.eql(u8, t, "open")) return .open;
    if (mem.eql(u8, t, "closed")) return .closed;
    return null;
}

// ---------------------------------------------------------------------------
// A crane-remote job log.

pub const Os = enum { macos, linux };

pub const RemoteLog = struct {
    tree: []const u8,
    clean: bool,
    tree_line: []const u8,
    host: []const u8,
    os: ?Os,
    command: []const u8,
    /// The command as written, when it has several lines (crane-remote since
    /// lane gatefix2, 2026-11-29): the header's `crane-remote: script: N
    /// lines` block, each of its N lines still after its `crane-remote> `
    /// prefix (`scriptText`). Null for a one-line command, a log from before
    /// the block, and a block that does not hold the lines it declares:
    /// `command` is then all there is.
    script: ?[]const u8 = null,
    /// null: no trailer (the job was killed, or the log is cut short).
    exit: ?u8,
    /// The job's own output: after the header, before the trailer.
    body: []const u8,
    /// The line number of the body's first line in the file.
    body_line: usize,
    /// When the job was placed, from its id in the host line (`job
    /// 20261212T140221-...`, UTC) as YYYYMMDDHHMMSS; 0 when the line has none.
    /// Of a gate's runs, the newest decides (`check`, lane mgfix1).
    stamp: u64 = 0,
};

/// A crane-remote job id's stamp (`20261212T140221-97823-359`, UTC) as
/// YYYYMMDDHHMMSS, or null.
pub fn jobStamp(id: []const u8) ?u64 {
    if (id.len < 15 or id[8] != 'T') return null;
    const day = std.fmt.parseInt(u64, id[0..8], 10) catch return null;
    const time = std.fmt.parseInt(u64, id[9..15], 10) catch return null;
    return day * 1_000_000 + time;
}

/// The header and trailer, or null when the file is not a crane-remote job
/// log written since the header exists.
pub fn parseRemoteLog(text: []const u8) ?RemoteLog {
    var log: RemoteLog = .{ .tree = "", .clean = false, .tree_line = "", .host = "", .os = null, .command = "", .exit = null, .body = "", .body_line = 0 };
    var have_tree = false;
    var have_command = false;
    var line_no: usize = 0;
    var offset: usize = 0;
    var body_start: ?usize = null;
    var body_end: usize = text.len;
    // The script block: its declared line count, where its lines start, and
    // how many of them have been seen.
    var script_declared: ?usize = null;
    var script_start: usize = 0;
    var script_seen: usize = 0;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        line_no += 1;
        const start = offset;
        offset += raw.len + 1;
        const line = mem.trimEnd(u8, raw, "\r");
        if (body_start == null) {
            if (script_declared) |n| if (script_seen < n) {
                if (isScriptLine(line)) {
                    script_seen += 1;
                    if (script_seen == n) log.script = text[script_start..@min(start + raw.len, text.len)];
                    continue;
                }
                // Fewer lines than declared: not the block crane-remote prints.
                script_declared = null;
            };
            if (have_tree and mem.startsWith(u8, line, script_header)) {
                const rest = line[script_header.len..];
                const sp = mem.indexOf(u8, rest, " lines") orelse continue;
                const n = std.fmt.parseInt(usize, rest[0..sp], 10) catch continue;
                if (n == 0) continue;
                script_declared = n;
                script_start = offset;
                script_seen = 0;
                log.script = null;
                continue;
            }
            if (mem.startsWith(u8, line, "crane-remote: tree ")) {
                const rest = line["crane-remote: tree ".len..];
                const sp = mem.indexOfScalar(u8, rest, ' ') orelse continue;
                log.tree = rest[0..sp];
                log.clean = mem.eql(u8, rest[sp + 1 ..], "clean");
                log.tree_line = line;
                have_tree = true;
            } else if (have_tree and mem.startsWith(u8, line, "crane-remote: host ")) {
                var it = mem.tokenizeScalar(u8, line["crane-remote: host ".len..], ' ');
                log.host = it.next() orelse "";
                if (it.next()) |kw| if (mem.eql(u8, kw, "os")) {
                    log.os = std.meta.stringToEnum(Os, it.next() orelse "");
                };
                while (it.next()) |kw| if (mem.eql(u8, kw, "job")) {
                    log.stamp = jobStamp(it.next() orelse "") orelse 0;
                    break;
                };
            } else if (have_tree and mem.startsWith(u8, line, "crane-remote: command: ")) {
                log.command = line["crane-remote: command: ".len..];
                have_command = true;
                body_start = offset;
                log.body_line = line_no + 1;
            }
            continue;
        }
        // The trailer; a job whose output ends without a newline (a
        // prompt) puts it after its last word: the last one counts.
        if (mem.indexOf(u8, line, "crane-remote: exit ")) |at| {
            var it = mem.tokenizeScalar(u8, line[at + "crane-remote: exit ".len ..], ' ');
            log.exit = std.fmt.parseInt(u8, it.next() orelse "", 10) catch null;
            body_end = start + at;
        }
    }
    if (!have_tree or !have_command) return null;
    const b = @min(body_start.?, text.len);
    log.body = text[b..@max(b, @min(body_end, text.len))];
    return log;
}

const script_header = "crane-remote: script: ";
const script_prefix = "crane-remote> ";

/// A line of the script block: its prefix (an empty line may have lost the
/// prefix's trailing blank).
fn isScriptLine(line: []const u8) bool {
    return mem.startsWith(u8, line, script_prefix) or mem.eql(u8, line, mem.trimEnd(u8, script_prefix, " "));
}

/// The command as written: the script block's lines without their prefix.
pub fn scriptText(arena: Allocator, block: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var it = mem.splitScalar(u8, block, '\n');
    var first = true;
    while (it.next()) |raw| {
        const line = mem.trimEnd(u8, raw, "\r");
        if (!first) try out.append(arena, '\n');
        first = false;
        try out.appendSlice(arena, if (mem.startsWith(u8, line, script_prefix)) line[script_prefix.len..] else "");
    }
    return out.items;
}

pub fn isFullSha(s: []const u8) bool {
    if (s.len != 40) return false;
    for (s) |c| if (!std.ascii.isHex(c)) return false;
    return true;
}

// ---------------------------------------------------------------------------
// The command: its `zig build` invocations.

pub const Invocation = struct {
    steps: []const []const u8,
    args: []const []const u8,
    /// After `--`: the run step's arguments.
    run_args: []const []const u8,
    /// Its output goes through a pipe: the job's exit status is then the
    /// pipe's last command's, not the build's.
    piped: bool = false,

    pub fn hasStep(inv: Invocation, step: []const u8) bool {
        for (inv.steps) |s| if (mem.eql(u8, s, step)) return true;
        return false;
    }
    pub fn hasArg(inv: Invocation, arg: []const u8) bool {
        for (inv.args) |a| if (mem.eql(u8, a, arg)) return true;
        return false;
    }
    pub fn argPrefixed(inv: Invocation, prefix: []const u8) ?[]const u8 {
        for (inv.args) |a| if (mem.startsWith(u8, a, prefix)) return a[prefix.len..];
        return null;
    }
};

/// How a command's text is read.
pub const CommandForm = enum {
    /// As written: the script block (or a one-line command). A `#` that
    /// starts a word comments to the end of its line, and a heredoc's lines
    /// are its text.
    script,
    /// The `command:` line of a multi-line command, its newlines turned into
    /// spaces (the only form before the script block): where a comment ended
    /// is lost, so `#` is an ordinary character, as merge_gate always read it.
    flattened,
};

/// A command's segments - its simple commands, split at `;`, `&&`, `||` and
/// newlines outside quotes - each as its words: the shell's quote removal and
/// expansion done (lane gatefix2). A segment of assignments alone
/// (`FILES=a,b`, `export F=x`) sets its names for the segments after it, as
/// the shell's variables; `$NAME` and `${NAME}` expand outside single quotes
/// (an unquoted one splits at blanks, but in an assignment's value); a name
/// no earlier segment sets stays as written (`$HOME`), and so do `$(...)`,
/// backquotes and every other `$` form - one word each, never split. A
/// `VAR=x cmd` prefix sets nothing after its command. `\` + newline joins two
/// lines. A single `|` or `&` stays part of the words, as before
/// (`invocationOf` reads a word starting with `|` as a pipe).
pub fn commandSegments(arena: Allocator, cmd: []const u8) ![]const []const []const u8 {
    return commandSegmentsAs(arena, cmd, .script);
}

pub fn commandSegmentsAs(arena: Allocator, cmd: []const u8, form: CommandForm) ![]const []const []const u8 {
    return (try commandChainAs(arena, cmd, form)).segments;
}

/// What ends a simple command (GitHub #614): `;` or a newline (`seq`: the
/// next runs whatever this one's status), `&&` (the next runs only when it
/// succeeded) or `||` (only when it failed). The command's end is `seq`.
pub const Sep = enum { seq, and_then, or_else };

/// A command's segments, each with the operator that ended it.
pub const CommandChain = struct {
    segments: []const []const []const u8,
    seps: []const Sep,
};

pub fn commandChainAs(arena: Allocator, cmd: []const u8, form: CommandForm) !CommandChain {
    var lx: Lexer = .{ .arena = arena, .cmd = cmd, .form = form };
    try lx.run();
    return .{ .segments = lx.segments.items, .seps = lx.seps.items };
}

/// `NAME=` at the start of a word: the shell's assignment (a name is a
/// letter or `_`, then letters, digits and `_`).
fn assignmentName(word: []const u8) ?[]const u8 {
    const eq = mem.indexOfScalar(u8, word, '=') orelse return null;
    return if (isShellName(word[0..eq])) word[0..eq] else null;
}

fn isShellName(s: []const u8) bool {
    if (s.len == 0 or !(std.ascii.isAlphabetic(s[0]) or s[0] == '_')) return false;
    for (s[1..]) |c| if (!(std.ascii.isAlphanumeric(c) or c == '_')) return false;
    return true;
}

/// The end of `$(...)` or `$((...))` whose `(` is at `open`: the index after
/// its matching `)`, quotes and nesting followed.
fn matchParen(cmd: []const u8, open: usize) usize {
    var depth: usize = 0;
    var quote: u8 = 0;
    var j = open;
    while (j < cmd.len) : (j += 1) {
        const c = cmd[j];
        if (quote != 0) {
            if (c == '\\' and quote != '\'') {
                j += 1;
            } else if (c == quote) quote = 0;
            continue;
        }
        switch (c) {
            '\'', '"', '`' => quote = c,
            '\\' => j += 1,
            '(' => depth += 1,
            ')' => {
                depth -= 1;
                if (depth == 0) return j + 1;
            },
            else => {},
        }
    }
    return cmd.len;
}

const Lexer = struct {
    arena: Allocator,
    cmd: []const u8,
    form: CommandForm,
    i: usize = 0,
    segments: std.ArrayList([]const []const u8) = .empty,
    /// What ended each segment (`Sep`), one per segment.
    seps: std.ArrayList(Sep) = .empty,
    words: std.ArrayList([]const u8) = .empty,
    word: std.ArrayList(u8) = .empty,
    in_word: bool = false,
    vars: std.StringHashMapUnmanaged([]const u8) = .empty,
    /// Heredocs whose text starts after the current line.
    heredocs: std.ArrayList(Heredoc) = .empty,

    const Heredoc = struct { delimiter: []const u8, strip_tabs: bool };

    fn run(lx: *Lexer) !void {
        const cmd = lx.cmd;
        while (lx.i < cmd.len) {
            const c = cmd[lx.i];
            switch (c) {
                ' ', '\t', '\r' => {
                    try lx.endWord();
                    lx.i += 1;
                },
                '\n' => {
                    try lx.endSegment(.seq);
                    lx.i += 1;
                    lx.skipHeredocs();
                },
                ';' => {
                    try lx.endSegment(.seq);
                    lx.i += 1;
                },
                '&', '|' => if (lx.i + 1 < cmd.len and cmd[lx.i + 1] == c) {
                    try lx.endSegment(if (c == '&') .and_then else .or_else);
                    lx.i += 2;
                } else {
                    try lx.char(c);
                    lx.i += 1;
                },
                '\'' => {
                    lx.in_word = true;
                    const end = mem.indexOfScalarPos(u8, cmd, lx.i + 1, '\'') orelse cmd.len;
                    try lx.word.appendSlice(lx.arena, cmd[lx.i + 1 .. end]);
                    lx.i = @min(end + 1, cmd.len);
                },
                '"' => try lx.doubleQuoted(),
                '\\' => {
                    if (lx.i + 1 >= cmd.len) {
                        lx.i += 1;
                        continue;
                    }
                    const n = cmd[lx.i + 1];
                    lx.i += 2;
                    // A continued line - flattened, its newline became a space.
                    if (n == '\n') continue;
                    if (n == ' ' and lx.form == .flattened) {
                        try lx.endWord();
                        continue;
                    }
                    try lx.char(n);
                },
                '$' => try lx.dollar(false),
                '`' => try lx.backquoted(),
                '#' => if (lx.form == .script and !lx.in_word) {
                    lx.i = mem.indexOfScalarPos(u8, cmd, lx.i, '\n') orelse cmd.len;
                } else {
                    try lx.char(c);
                    lx.i += 1;
                },
                '<' => if (lx.form == .script and mem.startsWith(u8, cmd[lx.i..], "<<") and !mem.startsWith(u8, cmd[lx.i..], "<<<")) {
                    try lx.heredoc();
                } else {
                    try lx.char(c);
                    lx.i += 1;
                },
                else => {
                    try lx.char(c);
                    lx.i += 1;
                },
            }
        }
        try lx.endSegment(.seq);
    }

    fn char(lx: *Lexer, c: u8) !void {
        lx.in_word = true;
        try lx.word.append(lx.arena, c);
    }

    fn endWord(lx: *Lexer) !void {
        if (!lx.in_word) return;
        try lx.words.append(lx.arena, try lx.word.toOwnedSlice(lx.arena));
        lx.in_word = false;
    }

    /// The end of a simple command, by `sep`: a segment of assignments alone
    /// sets its names for the segments after it. An empty segment (a newline
    /// after `&&`) keeps the operator of the segment before it.
    fn endSegment(lx: *Lexer, sep: Sep) !void {
        try lx.endWord();
        if (lx.words.items.len == 0) return;
        try lx.seps.append(lx.arena, sep);
        const words = try lx.words.toOwnedSlice(lx.arena);
        const first: usize = if (mem.eql(u8, words[0], "export")) 1 else 0;
        const all_assign = words.len > first and for (words[first..]) |w| {
            if (assignmentName(w) == null) break false;
        } else true;
        if (all_assign) for (words[first..]) |w| {
            const name = assignmentName(w).?;
            try lx.vars.put(lx.arena, name, w[name.len + 1 ..]);
        };
        try lx.segments.append(lx.arena, words);
    }

    /// Whether the word being read is an assignment's value: the words
    /// before it in the segment are assignments (or `export`), and it starts
    /// with `NAME=`. The shell does not split an expansion there.
    fn inAssignment(lx: *Lexer) bool {
        for (lx.words.items, 0..) |w, k| {
            if (k == 0 and mem.eql(u8, w, "export")) continue;
            if (assignmentName(w) == null) return false;
        }
        return lx.in_word and assignmentName(lx.word.items) != null;
    }

    /// A variable's value in the word: in double quotes or an assignment as
    /// it is, else split at blanks into words.
    fn expand(lx: *Lexer, value: []const u8, quoted: bool) !void {
        if (quoted or lx.inAssignment()) {
            lx.in_word = true;
            try lx.word.appendSlice(lx.arena, value);
            return;
        }
        var it = mem.splitAny(u8, value, " \t\n");
        var first = true;
        while (it.next()) |piece| {
            if (!first) try lx.endWord();
            first = false;
            if (piece.len == 0) continue;
            lx.in_word = true;
            try lx.word.appendSlice(lx.arena, piece);
        }
    }

    /// A `$` at `i`: `$(...)` kept whole, `$NAME` / `${NAME}` expanded when
    /// an earlier assignment set it, anything else as written.
    fn dollar(lx: *Lexer, quoted: bool) !void {
        const cmd = lx.cmd;
        const start = lx.i;
        if (start + 1 < cmd.len and cmd[start + 1] == '(') {
            const end = matchParen(cmd, start + 1);
            lx.in_word = true;
            try lx.word.appendSlice(lx.arena, cmd[start..end]);
            lx.i = end;
            return;
        }
        var name: []const u8 = "";
        var end = start + 1;
        if (start + 1 < cmd.len and cmd[start + 1] == '{') {
            const close = mem.indexOfScalarPos(u8, cmd, start + 2, '}') orelse cmd.len;
            if (close < cmd.len and isShellName(cmd[start + 2 .. close])) name = cmd[start + 2 .. close];
            end = @min(close + 1, cmd.len);
        } else {
            while (end < cmd.len and (std.ascii.isAlphanumeric(cmd[end]) or cmd[end] == '_') and (end > start + 1 or !std.ascii.isDigit(cmd[end]))) end += 1;
            name = cmd[start + 1 .. end];
            // `$?`, `$$`, `$1`, a lone `$`: the `$` alone; what follows is
            // read as itself.
            if (name.len == 0) end = start + 1;
        }
        lx.i = end;
        if (name.len > 0) if (lx.vars.get(name)) |value| return lx.expand(value, quoted);
        lx.in_word = true;
        try lx.word.appendSlice(lx.arena, cmd[start..end]);
    }

    /// A backquoted command, kept whole.
    fn backquoted(lx: *Lexer) !void {
        const cmd = lx.cmd;
        var j = lx.i + 1;
        while (j < cmd.len and cmd[j] != '`') : (j += 1) {
            if (cmd[j] == '\\') j += 1;
        }
        const end = @min(j + 1, cmd.len);
        lx.in_word = true;
        try lx.word.appendSlice(lx.arena, cmd[lx.i..end]);
        lx.i = end;
    }

    fn doubleQuoted(lx: *Lexer) !void {
        const cmd = lx.cmd;
        lx.in_word = true;
        lx.i += 1;
        while (lx.i < cmd.len) {
            const c = cmd[lx.i];
            switch (c) {
                '"' => {
                    lx.i += 1;
                    return;
                },
                '\\' => {
                    if (lx.i + 1 < cmd.len) switch (cmd[lx.i + 1]) {
                        '\n' => {
                            lx.i += 2;
                            continue;
                        },
                        '"', '\\', '$', '`' => {
                            try lx.word.append(lx.arena, cmd[lx.i + 1]);
                            lx.i += 2;
                            continue;
                        },
                        else => {},
                    };
                    try lx.word.append(lx.arena, c);
                    lx.i += 1;
                },
                '$' => try lx.dollar(true),
                '`' => try lx.backquoted(),
                else => {
                    try lx.word.append(lx.arena, c);
                    lx.i += 1;
                },
            }
        }
    }

    /// `<<DELIM` or `<<-DELIM` (the delimiter's quotes removed): its text
    /// starts on the next line and ends at the line that is the delimiter
    /// (`<<-`: after leading tabs).
    fn heredoc(lx: *Lexer) !void {
        const cmd = lx.cmd;
        try lx.endWord();
        lx.i += 2;
        var strip_tabs = false;
        if (lx.i < cmd.len and cmd[lx.i] == '-') {
            strip_tabs = true;
            lx.i += 1;
        }
        while (lx.i < cmd.len and (cmd[lx.i] == ' ' or cmd[lx.i] == '\t')) lx.i += 1;
        var delimiter: std.ArrayList(u8) = .empty;
        while (lx.i < cmd.len) {
            const c = cmd[lx.i];
            if (mem.indexOfScalar(u8, " \t\r\n;&|<>()", c) != null) break;
            if (c == '\'' or c == '"') {
                const end = mem.indexOfScalarPos(u8, cmd, lx.i + 1, c) orelse cmd.len;
                try delimiter.appendSlice(lx.arena, cmd[lx.i + 1 .. end]);
                lx.i = @min(end + 1, cmd.len);
                continue;
            }
            if (c == '\\' and lx.i + 1 < cmd.len) lx.i += 1;
            try delimiter.append(lx.arena, cmd[lx.i]);
            lx.i += 1;
        }
        try lx.words.append(lx.arena, "<<");
        if (delimiter.items.len == 0) return;
        try lx.words.append(lx.arena, delimiter.items);
        try lx.heredocs.append(lx.arena, .{ .delimiter = delimiter.items, .strip_tabs = strip_tabs });
    }

    /// After a newline: the text of each heredoc the line opened.
    fn skipHeredocs(lx: *Lexer) void {
        const cmd = lx.cmd;
        for (lx.heredocs.items) |h| {
            while (lx.i < cmd.len) {
                const eol = mem.indexOfScalarPos(u8, cmd, lx.i, '\n') orelse cmd.len;
                var line = mem.trimEnd(u8, cmd[lx.i..eol], "\r");
                if (h.strip_tabs) line = mem.trimStart(u8, line, "\t");
                lx.i = @min(eol + 1, cmd.len);
                if (mem.eql(u8, line, h.delimiter)) break;
            }
        }
        lx.heredocs.clearRetainingCapacity();
    }
};

/// The words a simple command starts with that are not its command: the
/// shell's reserved words that may come first (`if`, `then`, `!`, `{` ...)
/// and `NAME=value` prefixes.
fn commandStart(words: []const []const u8) usize {
    var i: usize = 0;
    while (i < words.len and isShellReserved(words[i])) : (i += 1) {}
    while (i < words.len and assignmentName(words[i]) != null) i += 1;
    return i;
}

/// The shell's reserved words that may come before a simple command's own
/// words (`commandStart`).
fn isShellReserved(word: []const u8) bool {
    const reserved = [_][]const u8{ "if", "then", "else", "elif", "do", "while", "until", "!", "time", "{", "(" };
    for (reserved) |x| if (mem.eql(u8, word, x)) return true;
    return false;
}

/// Whether a segment's first word makes it part of a compound command or a
/// negation (`if`, `while`, `for`, `case`, `!`, a group, `exit` ...): its
/// status is not the step's own, so `flakyStop` does not read such a chain.
fn isCompoundWord(word: []const u8) bool {
    const words = [_][]const u8{ "if", "then", "else", "elif", "fi", "do", "done", "while", "until", "for", "select", "case", "esac", "!", "{", "}", "(", ")", "exit", "return", "trap", "function" };
    for (words) |x| if (mem.eql(u8, word, x)) return true;
    return mem.startsWith(u8, word, "(") or mem.endsWith(u8, word, ")");
}

/// The `zig build` invocation a segment is, or null.
pub fn invocationOf(arena: Allocator, words: []const []const u8) !?Invocation {
    // Reserved words and VAR=value prefixes.
    var i = commandStart(words);
    if (i + 1 >= words.len or !mem.eql(u8, std.fs.path.basename(words[i]), "zig") or !mem.eql(u8, words[i + 1], "build")) return null;
    i += 2;
    const takes_value = [_][]const u8{ "--cache-dir", "--global-cache-dir", "--summary", "--prefix", "-p", "--zig-lib-dir", "--build-file", "--seed", "--maxrss", "--build-runner", "--prefix-lib-dir", "--prefix-exe-dir", "--prefix-include-dir", "--sysroot", "--search-prefix", "--libc", "-j" };
    var steps: std.ArrayList([]const u8) = .empty;
    var args: std.ArrayList([]const u8) = .empty;
    var run_args: []const []const u8 = &.{};
    var piped = false;
    while (i < words.len) : (i += 1) {
        const w = words[i];
        if (mem.startsWith(u8, w, "|")) {
            piped = true;
            break;
        }
        if (mem.eql(u8, w, "--")) {
            run_args = words[i + 1 ..];
            break;
        }
        if (mem.startsWith(u8, w, "-")) {
            try args.append(arena, w);
            for (takes_value) |t| if (mem.eql(u8, w, t) and i + 1 < words.len) {
                i += 1;
                try args.append(arena, words[i]);
            };
            continue;
        }
        try steps.append(arena, w);
    }
    for (run_args, 0..) |w, k| if (mem.startsWith(u8, w, "|")) {
        run_args = run_args[0..k];
        piped = true;
        break;
    };
    return .{ .steps = steps.items, .args = args.items, .run_args = run_args, .piped = piped };
}

// ---------------------------------------------------------------------------
// Build output.

pub const BuildSummary = struct {
    line: []const u8,
    line_no: usize,
    succeeded: u32,
    total: u32,
    failed: bool,

    pub fn ok(s: BuildSummary) bool {
        return s.succeeded == s.total and !s.failed;
    }
};

/// A `Build Summary:` line (Zig 0.17's Maker.zig), which starts its line:
/// the same words inside a test's name or a quoted JSON value are not one.
pub fn parseBuildSummary(line: []const u8) ?BuildSummary {
    const prefix = "Build Summary: ";
    if (!mem.startsWith(u8, line, prefix)) return null;
    const at: usize = 0;
    const rest = line[at + prefix.len ..];
    const slash = mem.indexOfScalar(u8, rest, '/') orelse return null;
    const sp = mem.indexOfScalar(u8, rest, ' ') orelse return null;
    if (sp < slash) return null;
    const a = std.fmt.parseInt(u32, rest[0..slash], 10) catch return null;
    const b = std.fmt.parseInt(u32, rest[slash + 1 .. sp], 10) catch return null;
    const failed = mem.indexOf(u8, rest, " failed") != null or mem.indexOf(u8, rest, " crashed") != null or mem.indexOf(u8, rest, " timed out") != null;
    return .{ .line = line[at..], .line_no = 0, .succeeded = a, .total = b, .failed = failed };
}

/// One invocation's part of a log: from after the previous Build Summary to
/// its own.
pub const Section = struct {
    text: []const u8,
    first_line: usize,
    summary: BuildSummary,
};

/// The body cut at its Build Summary lines; what follows the last is `tail`.
pub fn sections(arena: Allocator, body: []const u8, body_line: usize) !struct { parts: []const Section, tail: []const u8, tail_line: usize } {
    var parts: std.ArrayList(Section) = .empty;
    var start: usize = 0;
    var start_line = body_line;
    var offset: usize = 0;
    var line_no = body_line;
    var lines = mem.splitScalar(u8, body, '\n');
    while (lines.next()) |raw| {
        const end = offset + raw.len;
        if (parseBuildSummary(mem.trimEnd(u8, raw, "\r"))) |s| {
            var sum = s;
            sum.line_no = line_no;
            try parts.append(arena, .{ .text = body[start..@min(end, body.len)], .first_line = start_line, .summary = sum });
            start = @min(end + 1, body.len);
            start_line = line_no + 1;
        }
        offset = end + 1;
        line_no += 1;
    }
    return .{ .parts = parts.items, .tail = body[start..], .tail_line = start_line };
}

/// A line found in a text: its number and its text.
pub const Found = struct { line_no: usize, line: []const u8 };

pub fn findLine(text: []const u8, first_line: usize, comptime pred: fn ([]const u8) bool) ?Found {
    var n = first_line;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| : (n += 1) {
        const l = mem.trimEnd(u8, raw, "\r");
        if (pred(l)) return .{ .line_no = n, .line = l };
    }
    return null;
}

/// A failed test (`error: '<name>' failed`), or a test_launcher batch line
/// that counts a failure. Not `failed command:` alone: Zig prints a
/// successful step's stderr under that label (lesson
/// testing-zig-successful-stderr-can-say-failed-command).
fn isFailureLine(l: []const u8) bool {
    if (mem.startsWith(u8, l, "error: '")) return true;
    if (!mem.startsWith(u8, l, "test_launcher: ")) return false;
    const at = mem.indexOf(u8, l, ": PASS ") orelse return false;
    var it = mem.tokenizeAny(u8, l[at + 2 ..], " ;");
    while (it.next()) |word| {
        const n = it.next() orelse break;
        const bad = for ([_][]const u8{ "FAIL", "ORDER-DEPENDENT", "FLAKY", "NOT-RUN", "LAUNCHER-ERROR" }) |k| {
            if (mem.eql(u8, word, k)) break true;
        } else false;
        if (!bad) {
            if (mem.eql(u8, word, "PASS") or mem.eql(u8, word, "SKIP")) continue;
            break;
        }
        if (!mem.eql(u8, n, "0")) return true;
    }
    return false;
}
fn isGlobalStateLine(l: []const u8) bool {
    return mem.startsWith(u8, l, "global state: ") and mem.indexOf(u8, l, " variables, none above the baseline (") != null;
}
fn isByRuleLine(l: []const u8) bool {
    return mem.startsWith(u8, mem.trimStart(u8, l, " "), "by rule: ");
}
fn isEngineLine(l: []const u8) bool {
    return mem.startsWith(u8, l, "engine boundary: ") and mem.endsWith(u8, l, ", none above the baseline.");
}
fn isVerifyFail(l: []const u8) bool {
    return mem.indexOf(u8, l, "VERIFY FAIL") != null;
}
/// The release smoke's line: what `crane --dump-dom` prints for the smoke
/// page, alone on its line.
fn isSmokeLine(l: []const u8) bool {
    return mem.eql(u8, mem.trim(u8, l, " \t\r"), smoke_line);
}
/// A line saying the process started without the snapshot built into it
/// (browser process.zig `startOwn`; tools/release/smoke.zig's
/// `without_snapshot`).
fn isWithoutSnapshot(l: []const u8) bool {
    return mem.indexOf(u8, l, "starting without a snapshot") != null;
}

/// test_launcher's verify lines: "test_launcher: <suite>: verify: N of M
/// tests PASS, K FAIL; P processes".
pub const VerifyTally = struct { lines: u32 = 0, pass: u32 = 0, total: u32 = 0, fail: u32 = 0, first: ?Found = null };

pub fn verifyTally(text: []const u8, first_line: usize) VerifyTally {
    var t: VerifyTally = .{};
    var n = first_line;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| : (n += 1) {
        const l = mem.trimEnd(u8, raw, "\r");
        if (!mem.startsWith(u8, l, "test_launcher: ")) continue;
        const at = mem.indexOf(u8, l, ": verify: ") orelse continue;
        var it = mem.tokenizeAny(u8, l[at + ": verify: ".len ..], " ,;");
        const pass = std.fmt.parseInt(u32, it.next() orelse continue, 10) catch continue;
        if (!mem.eql(u8, it.next() orelse "", "of")) continue;
        const total = std.fmt.parseInt(u32, it.next() orelse continue, 10) catch continue;
        _ = it.next(); // tests
        _ = it.next(); // PASS
        const fail = std.fmt.parseInt(u32, it.next() orelse continue, 10) catch continue;
        t.lines += 1;
        t.pass += pass;
        t.total += total;
        t.fail += fail;
        if (t.first == null) t.first = .{ .line_no = n, .line = l };
    }
    return t;
}

// ---------------------------------------------------------------------------
// Native evidence from one job log.

pub const NativeKind = enum { test_all, test_browser, wpt_runner, verify_plain, verify_tsan, smoke, cross_links };

pub const Item = struct {
    kind: NativeKind,
    file: []const u8,
    tree: []const u8,
    os: ?Os,
    /// Null: the item is good; else why it is not.
    problem: ?[]const u8,
    /// The lines that show it, `<file>:<n>: <line>`.
    shown: []const []const u8,
    /// verify: the files -Dverify-files names.
    verify_files: []const []const u8 = &.{},
    /// check-cross-links: its -Dtarget, and every argument it was given.
    target: ?[]const u8 = null,
    args: []const []const u8 = &.{},
    /// zig build test: the tests each suite ran (`suiteCounts`), for the
    /// per-suite floor (queue 284).
    suites: []const SuiteCount = &.{},
    /// zig build test / test-browser: the tests the launcher classified
    /// FLAKY, when they are the run's only failures (GitHub #210,
    /// `flakyVerdicts`). Such an item has no `problem`: it counts only when
    /// `check` finds a `flaky` ruling for each of them.
    flaky: []const Flaky = &.{},
    /// Null: the run is a gate of its kind; else why it is none (lane
    /// mgfix1) - a tree that is not clean or names no commit, output through a
    /// pipe, a test run narrowed or with a fixed seed, a verify that names no
    /// files, a console not built as published or that never runs the smoke
    /// page, a cross check with no target. Such a run is never the gate,
    /// however it ended: a red (a narrowed run, failing as it should) and a
    /// console frozen for a cost pair are not attempts at the gate.
    shape: ?[]const u8 = null,
    /// The job's stamp (`RemoteLog.stamp`) and the invocation's place in it:
    /// of a gate's runs, the newest decides.
    stamp: u64 = 0,
    order: usize = 0,
    /// A release smoke run from the console store (lane gate3,
    /// `storeSmokeItem`): the console was built by an earlier job, so the
    /// run stands by the git tree its BUILD_INFO names (`console_tree`),
    /// never by the job's own commit.
    store: bool = false,
    /// A store smoke's git tree (`git rev-parse <rev>^{tree}`): BUILD_INFO's
    /// tree=, or else the tree the verb was asked for.
    console_tree: ?[]const u8 = null,
};

/// A test the launcher classified FLAKY (GitHub #210): its suite (the
/// `test_launcher: <suite>: seed ...` batch line above it in its step's
/// block) and its name as the build runner's `error: '<name>' failed:` line
/// and the launcher's `FLAKY <name> (...)` verdict print it.
pub const Flaky = struct {
    suite: []const u8,
    name: []const u8,
    /// The launcher's verdict: FLAKY, or ORDER-DEPENDENT (first run fail,
    /// alone pass pass, after the tests before it fail - GitHub #446, lane
    /// build443): a keyed `flaky` ruling clears either.
    kind: FlakyKind = .flaky,
    /// The verdict line, `<file>:<n>: <line>`.
    shown: []const u8,
};

pub const FlakyKind = enum {
    flaky,
    order_dependent,

    pub fn word(k: FlakyKind) []const u8 {
        return switch (k) {
            .flaky => "FLAKY",
            .order_dependent => "ORDER-DEPENDENT",
        };
    }
};

/// One test_launcher suite of a `zig build test` run: its name and how many
/// tests its batch lines counted (PASS, SKIP, FAIL, ORDER-DEPENDENT, FLAKY
/// and NOT-RUN together), summed over the suite's lines.
pub const SuiteCount = struct { name: []const u8, tests: u64 };

/// The suites a test run's text names in its `test_launcher: <suite>: seed
/// <s>, batch <n>: PASS p SKIP s FAIL f ORDER-DEPENDENT o FLAKY k NOT-RUN r
/// ...` lines, in first-seen order. A suite whose binary was a cache hit
/// prints no line: it is absent here (lane infra1 batch 2's fixed-seed gate
/// on a warm cache ran 38 of 175 suites).
pub fn suiteCounts(arena: Allocator, text: []const u8) ![]const SuiteCount {
    var list: std.ArrayList(SuiteCount) = .empty;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const l = mem.trimEnd(u8, raw, "\r");
        const head = "test_launcher: ";
        if (!mem.startsWith(u8, l, head)) continue;
        const rest = l[head.len..];
        const colon = mem.indexOf(u8, rest, ": seed ") orelse continue;
        const name = rest[0..colon];
        if (name.len == 0 or mem.indexOfScalar(u8, name, ' ') != null) continue;
        const batch = mem.indexOf(u8, rest, ", batch ") orelse continue;
        const counts = rest[batch..];
        var tests: u64 = 0;
        var any = false;
        for ([_][]const u8{ " PASS ", " SKIP ", " FAIL ", " ORDER-DEPENDENT ", " FLAKY ", " NOT-RUN " }) |key| {
            if (numberAfter(counts, key)) |n| {
                tests += n;
                any = true;
            }
        }
        if (!any) continue;
        const seen = for (list.items) |*s| {
            if (mem.eql(u8, s.name, name)) break s;
        } else null;
        if (seen) |s| s.tests += tests else try list.append(arena, .{ .name = name, .tests = tests });
    }
    return list.items;
}

/// A suite may hold this many fewer tests than the reference run's without
/// a refusal: max(3, 5%) - tests come and go with every lane; a suite that
/// lost a twentieth of its tests did not just change.
pub fn floorAllows(reference: u64, got: u64) bool {
    const slack = @max(3, reference / 20);
    return got + slack >= reference;
}

fn shownLine(arena: Allocator, file: []const u8, f: Found) ![]const u8 {
    return std.fmt.allocPrint(arena, "{s}:{d}: {s}", .{ file, f.line_no, f.line[0..@min(f.line.len, 300)] });
}

/// The release smoke (lane norepl1, [ruling norepl1-1]; AGENTS.md "The
/// release crane runs before every merge"): the release crane, built as
/// published, dumps this page - its script writes 6*7 as the body's text, so
/// `42` is printed only when the page loaded and its script ran, and the
/// number is nowhere in the command - and prints exactly `smoke_line`.
const smoke_url = "data:text/html,<body><script>document.body.textContent=6*7</script>";
const smoke_line = "<html><head></head><body>42</body></html>";

/// Whether a command's words after the program are the smoke's: exactly
/// `--dump-dom` and the smoke page, in either order. Any other switch could
/// change what is printed.
fn isSmokeRun(args: []const []const u8) bool {
    if (args.len != 2) return false;
    return (mem.eql(u8, args[0], "--dump-dom") and mem.eql(u8, args[1], smoke_url)) or
        (mem.eql(u8, args[1], "--dump-dom") and mem.eql(u8, args[0], smoke_url));
}

/// The paths a `cp` segment (its words from the command on) puts
/// zig-out/bin/crane at, or none: `cp [-opts] <sources...> <dest>` (the
/// destination a directory, `<dest>/crane`, or the file itself) and `cp -t
/// <dir> <sources...>`.
fn craneCopies(arena: Allocator, words: []const []const u8) ![]const []const u8 {
    if (words.len < 3 or !mem.eql(u8, std.fs.path.basename(words[0]), "cp")) return &.{};
    var operands: std.ArrayList([]const u8) = .empty;
    var target_dir: ?[]const u8 = null;
    var k: usize = 1;
    while (k < words.len) : (k += 1) {
        const w = words[k];
        if (mem.eql(u8, w, "-t") and k + 1 < words.len) {
            k += 1;
            target_dir = words[k];
        } else if (mem.startsWith(u8, w, "--target-directory=")) {
            target_dir = w["--target-directory=".len..];
        } else if (!mem.startsWith(u8, w, "-")) try operands.append(arena, w);
    }
    const sources = if (target_dir != null) operands.items else operands.items[0..operands.items.len -| 1];
    const from_build = for (sources) |s| {
        if (mem.endsWith(u8, s, "zig-out/bin/crane")) break true;
    } else false;
    if (!from_build) return &.{};
    var out: std.ArrayList([]const u8) = .empty;
    const dest = target_dir orelse operands.items[operands.items.len - 1];
    const dir = mem.trimEnd(u8, dest, "/");
    try out.append(arena, try std.fmt.allocPrint(arena, "{s}/crane", .{dir}));
    // One source to a path that is no directory: the copy is that path.
    if (target_dir == null and sources.len == 1 and !mem.endsWith(u8, dest, "/")) try out.append(arena, dest);
    return out.items;
}

/// Why invocation `inv` of `log` is no gate of `kind` (`Item.shape`), or
/// null: what the command and the header say, never how the run ended.
fn gateShape(arena: Allocator, log: RemoteLog, inv: Invocation, kind: NativeKind, crane_runs: u32) !?[]const u8 {
    if (!log.clean) return try std.fmt.allocPrint(arena, "the tree was not clean ({s})", .{log.tree_line});
    if (!isFullSha(log.tree)) return "the header names no commit";
    if (inv.piped) return "its output goes through a pipe, so the job's exit status is the pipe's last command's";
    switch (kind) {
        .test_all, .test_browser => {
            for ([_][]const u8{ "-Dspec=", "-Dtest-filter=", "-Dtest-file=" }) |narrow| if (inv.argPrefixed(narrow) != null)
                return try std.fmt.allocPrint(arena, "`zig build {s}` narrowed by {s}: not the whole suite", .{ if (kind == .test_all) "test" else "test-browser", narrow });
            if (kind == .test_all and !inv.hasArg("-Dlaunch-seed=random")) return "`zig build test` without -Dlaunch-seed=random: on a warm cache every suite whose test binary already ran there is a cache hit, neither run nor counted";
        },
        .verify_plain, .verify_tsan => {
            const list = inv.argPrefixed("-Dverify-files=") orelse "";
            if (mem.trim(u8, list, ", ").len == 0) return "test-verify without -Dverify-files=: the files it verified are not named";
            if (mem.indexOfScalar(u8, list, '$') != null) return try std.fmt.allocPrint(arena, "-Dverify-files={s} names a variable no assignment of the command sets: the files it verified are not known", .{list});
        },
        .smoke => return smokeShape(log, inv, crane_runs),
        .cross_links => if (inv.argPrefixed("-Dtarget=") == null) return "check-cross-links without -Dtarget=: the native configuration, which no cross link can break",
        .wpt_runner => {},
    }
    return null;
}

/// Why a crane-release build is no release smoke, or null: built on macOS
/// as published - `-Dcpu=apple_m1` (the published macOS binaries' CPU, never
/// the build host's), never the ReleaseFast build - and the build's crane (or
/// a copy a `cp` made of it after the build) run on the smoke page
/// (`isSmokeRun`).
fn smokeShape(log: RemoteLog, inv: Invocation, crane_runs: u32) ?[]const u8 {
    if (log.os == null or log.os.? != .macos) return "not built on macOS";
    if (!inv.hasArg("-Dcpu=apple_m1")) return "the release crane was not built as published: no -Dcpu=apple_m1";
    if (inv.hasArg("-Dwpt-runner-release-fast") or inv.hasArg("-Dwpt-runner-release-fast=true"))
        return "the release crane was not built as published: -Dwpt-runner-release-fast builds the ReleaseFast column, not the published ReleaseSafe crane";
    if (crane_runs == 0) return "the command never runs ./zig-out/bin/crane --dump-dom on the smoke page (nor a copy a `cp` made of it after the build), with no other switch";
    return null;
}

// The release smoke from the console store (lanes gate3 and norepl1; main's
// rulings macwork1-3, gate3-1, gate3-2 and norepl1-1). tmp/remote/console-store.sh keeps on
// each pool Mac the release crane a job built as published, keyed by its
// git tree (~/crane-consoles/<tree40>/crane: crane, crane.modes, SHA256SUMS
// over them, BUILD_INFO). Its `smoke <tree40>` verb, run by a crane-remote
// job in a mirror on that Mac, clones the entry, prints what it holds and
// runs the clone's page dump of the smoke page - each line after
// `console-store: smoke: `:
//
//   tree <tree40> on <host>: ~/crane-consoles/<tree40>/crane (<KEPT>)
//   BUILD_INFO <each line of BUILD_INFO>
//   SHA256SUMS <each line of SHA256SUMS>
//   check <each line of `shasum -a 256 -c SHA256SUMS`>
//   crane.modes <each line of crane.modes>
//   run <the clone>/crane --dump-dom '<the smoke page>'
//   <the crane's own output>
//   the crane exited <rc>
//
// or `MISS ...` (this Mac's store has no console of the tree: nothing ran)
// or `REFUSED: ...`, exiting non-zero. The console's identity is what the
// store recorded when the job that built it kept it - BUILD_INFO's tree=
// (with zig=) and SHA256SUMS - never the smoke job's own commit, which says
// nothing about the bytes run (lesson
// workflow-relocating-inputs-must-preserve-their-identity.md). So the job's
// command is the verb alone, the script the one `console-store.sh install`
// put on the Mac: beside any other command, a line could be anyone's.

/// The store's script as `console-store.sh install` puts it on a pool Mac.
const store_script = "crane-console-store.sh";
/// The verb's line prefix.
const store_line = "console-store: smoke: ";

/// A segment naming the store script and then `smoke`.
const StoreVerb = struct {
    /// The words are exactly `[bash] <script> smoke <one argument>`.
    exact: bool,
    /// The script is the one in the Mac's home (`isInstalledStoreScript`).
    installed: bool,
    /// The word after `smoke`: the tree asked for.
    arg: ?[]const u8,
};

fn storeVerbOf(words: []const []const u8) ?StoreVerb {
    for (words, 0..) |w, i| {
        if (!mem.eql(u8, std.fs.path.basename(w), store_script)) continue;
        if (i + 1 >= words.len or !mem.eql(u8, words[i + 1], "smoke")) continue;
        const lead = i == 0 or (i == 1 and (mem.eql(u8, words[0], "bash") or mem.eql(u8, words[0], "/bin/bash")));
        const rest = words[i + 2 ..];
        return .{ .exact = lead and rest.len == 1, .installed = isInstalledStoreScript(w), .arg = if (rest.len > 0) rest[0] else null };
    }
    return null;
}

/// `$HOME/`, `${HOME}/`, `~/` or `/Users/<user>/` + crane-console-store.sh.
fn isInstalledStoreScript(p: []const u8) bool {
    for ([_][]const u8{ "$HOME/", "${HOME}/", "~/" }) |pre| {
        if (mem.startsWith(u8, p, pre) and mem.eql(u8, p[pre.len..], store_script)) return true;
    }
    const home = "/Users/";
    if (!mem.startsWith(u8, p, home)) return false;
    const rest = p[home.len..];
    const slash = mem.indexOfScalar(u8, rest, '/') orelse return false;
    return slash > 0 and mem.eql(u8, rest[slash + 1 ..], store_script);
}

/// `target_cpu=apple_m1`, with any `+feature`/`-feature` suffixes: the CPU
/// the published consoles are built for (console-store.sh put's test).
fn isAppleM1Cpu(l: []const u8) bool {
    const head = "target_cpu=apple_m1";
    if (!mem.startsWith(u8, l, head)) return false;
    const rest = l[head.len..];
    if (rest.len == 0) return true;
    var it = mem.splitAny(u8, rest, "+-");
    if (it.next().?.len != 0) return false; // the suffix starts with + or -
    while (it.next()) |f| {
        if (f.len == 0) return false;
        for (f) |ch| if (!(std.ascii.isLower(ch) or std.ascii.isDigit(ch) or ch == '_')) return false;
    }
    return true;
}

/// The verb's lines in a job's output. Before its `run` line: the store
/// entry's; after it, the crane's own output and the verb's last line.
const StoreOutput = struct {
    build_info: std.ArrayList(Found) = .empty,
    sums: u32 = 0,
    checks: std.ArrayList(Found) = .empty,
    modes: std.ArrayList(Found) = .empty,
    miss: ?Found = null,
    refused: ?Found = null,
    run: ?Found = null,
    smoke: ?Found = null,
    without_snapshot: ?Found = null,
    exited: ?Found = null,
};

fn storeOutput(arena: Allocator, body: []const u8, first_line: usize) !StoreOutput {
    var out: StoreOutput = .{};
    var n = first_line;
    var lines = mem.splitScalar(u8, body, '\n');
    while (lines.next()) |raw| : (n += 1) {
        const l = mem.trimEnd(u8, raw, "\r");
        const f: Found = .{ .line_no = n, .line = l };
        if (out.run == null) {
            if (!mem.startsWith(u8, l, store_line)) continue;
            const rest = l[store_line.len..];
            if (mem.startsWith(u8, rest, "BUILD_INFO ")) {
                try out.build_info.append(arena, f);
            } else if (mem.startsWith(u8, rest, "SHA256SUMS ")) {
                out.sums += 1;
            } else if (mem.startsWith(u8, rest, "check ")) {
                try out.checks.append(arena, f);
            } else if (mem.startsWith(u8, rest, "crane.modes ")) {
                try out.modes.append(arena, f);
            } else if (mem.startsWith(u8, rest, "MISS ")) {
                out.miss = f;
            } else if (mem.startsWith(u8, rest, "REFUSED")) {
                out.refused = f;
            } else if (mem.startsWith(u8, rest, "run ")) out.run = f;
            continue;
        }
        if (out.smoke == null and isSmokeLine(l)) out.smoke = f;
        if (out.without_snapshot == null and isWithoutSnapshot(l)) out.without_snapshot = f;
        if (mem.startsWith(u8, l, store_line ++ "the crane exited ")) out.exited = f;
    }
    return out;
}

/// The smoke a `console-store.sh smoke` job ran (lane gate3): a gate of
/// its kind when the job ran the verb alone, on macOS, from a clean tree
/// naming a commit, and the store had the console (a MISS ran none); it
/// passes when BUILD_INFO names one tree= - the tree asked for - and a zig=
/// ([ruling gate3-2]), the SHA256SUMS check holds for every file it lists,
/// crane and crane.modes among them, crane.modes is the published release
/// crane's (ReleaseSafe, apple_m1), and the smoke page's one line
/// (`smoke_line`) follows the run of `crane --dump-dom` on it, which exited 0
/// and never said it started without its snapshot (lane norepl1). Which
/// tree it stands for is `Context.storeStanding`'s.
fn storeSmokeItem(arena: Allocator, file: []const u8, log: RemoteLog, verb: StoreVerb, alone: bool) !Item {
    const out = try storeOutput(arena, log.body, log.body_line);
    const arg = verb.arg orelse "";
    const shape: ?[]const u8 = blk: {
        if (!log.clean) break :blk try std.fmt.allocPrint(arena, "the tree was not clean ({s})", .{log.tree_line});
        if (!isFullSha(log.tree)) break :blk "the header names no commit";
        if (log.os == null or log.os.? != .macos) break :blk "not run on macOS: the store holds macOS release builds";
        if (!alone or !verb.exact) break :blk "a store smoke's command is the verb alone, `bash $HOME/crane-console-store.sh smoke <tree40>` - no prefix, no other command or argument, no pipe: beside anything else its lines could be anyone's";
        if (!verb.installed) break :blk "the script is not the store's installed one ($HOME/crane-console-store.sh on the Mac, where `console-store.sh install` puts it)";
        if (!isFullSha(arg)) break :blk try std.fmt.allocPrint(arena, "the verb's argument {s} is not a 40-hex git tree (`git rev-parse <tip>^{{tree}}`)", .{arg});
        if (out.miss) |m| if (out.run == null) break :blk try std.fmt.allocPrint(arena, "a MISS ({s}): that Mac's store had no console of the tree, so no console ran", .{try shownLine(arena, file, m)});
        break :blk null;
    };
    // BUILD_INFO's identity words: tree= (one) and zig=.
    var trees: std.ArrayList([]const u8) = .empty;
    var zig: ?[]const u8 = null;
    for (out.build_info.items) |f| {
        var words = mem.tokenizeScalar(u8, f.line[store_line.len + "BUILD_INFO ".len ..], ' ');
        while (words.next()) |w| {
            if (mem.startsWith(u8, w, "tree=")) {
                const t = w["tree=".len..];
                const seen = for (trees.items) |x| {
                    if (mem.eql(u8, x, t)) break true;
                } else false;
                if (!seen) try trees.append(arena, t);
            } else if (mem.startsWith(u8, w, "zig=")) zig = w["zig=".len..];
        }
    }
    var problem: ?[]const u8 = shape;
    if (problem == null) if (log.exit) |e| {
        if (e != 0) problem = if (out.refused) |r|
            try std.fmt.allocPrint(arena, "the job exited {d}: {s}", .{ e, try shownLine(arena, file, r) })
        else
            try std.fmt.allocPrint(arena, "the job exited {d}", .{e});
    } else {
        problem = "the log has no `crane-remote: exit` trailer (the job was killed, or the log is cut short)";
    };
    if (problem == null) {
        if (out.build_info.items.len == 0) {
            problem = "no `BUILD_INFO` line: the store console's identity was not printed";
        } else if (trees.items.len == 0) {
            problem = "BUILD_INFO names no tree=: a store console is known by the git tree its build recorded ([ruling gate3-2])";
        } else if (trees.items.len > 1) {
            problem = try std.fmt.allocPrint(arena, "BUILD_INFO names two trees ({s}, {s})", .{ trees.items[0], trees.items[1] });
        } else if (!mem.eql(u8, trees.items[0], arg)) {
            problem = try std.fmt.allocPrint(arena, "BUILD_INFO's tree={s} is not the tree the verb was asked for ({s})", .{ trees.items[0], arg });
        } else if (zig == null or zig.?.len == 0 or mem.eql(u8, zig.?, "-")) {
            problem = "BUILD_INFO names no zig= (the Zig that built the console: [ruling gate3-2])";
        }
    }
    if (problem == null) {
        if (out.checks.items.len == 0) {
            problem = "no SHA256SUMS check (`check <file>: OK` lines): the bytes run were not shown to be the ones the store kept";
        } else for (out.checks.items) |f| {
            if (!mem.endsWith(u8, f.line, ": OK")) {
                problem = try std.fmt.allocPrint(arena, "a failing SHA256SUMS check: {s}", .{try shownLine(arena, file, f)});
                break;
            }
        }
        if (problem == null and out.checks.items.len != out.sums) {
            problem = try std.fmt.allocPrint(arena, "NOT RECONCILED: SHA256SUMS lists {d} file(s), and the check printed {d} line(s)", .{ out.sums, out.checks.items.len });
        }
        if (problem == null) for ([_][]const u8{ "crane", "crane.modes" }) |name| {
            const want = try std.fmt.allocPrint(arena, "{s}check {s}: OK", .{ store_line, name });
            const covered = for (out.checks.items) |f| {
                if (mem.eql(u8, f.line, want)) break true;
            } else false;
            if (!covered) {
                problem = try std.fmt.allocPrint(arena, "the SHA256SUMS check does not cover {s}", .{name});
                break;
            }
        };
    }
    if (problem == null) {
        var release = false;
        var cpu = false;
        for (out.modes.items) |f| {
            const rest = f.line[store_line.len + "crane.modes ".len ..];
            if (mem.startsWith(u8, rest, "optimize=root ReleaseSafe, Crane modules ReleaseSafe")) release = true;
            if (isAppleM1Cpu(rest)) cpu = true;
        }
        if (!release) {
            problem = "crane.modes is not the published release crane's: no `optimize=root ReleaseSafe, Crane modules ReleaseSafe` line";
        } else if (!cpu) problem = "crane.modes is not the published release crane's: no `target_cpu=apple_m1` line (a crane built for another CPU)";
    }
    if (problem == null) {
        if (out.run) |r| {
            if (mem.indexOf(u8, r.line, smoke_url) == null) {
                problem = try std.fmt.allocPrint(arena, "the verb ran the release crane on another page than the smoke page: {s}", .{try shownLine(arena, file, r)});
            } else if (mem.indexOf(u8, r.line, " --dump-dom ") == null) {
                problem = try std.fmt.allocPrint(arena, "the verb's run is not `crane --dump-dom` of the smoke page: {s}", .{try shownLine(arena, file, r)});
            } else if (out.without_snapshot) |w| {
                problem = try std.fmt.allocPrint(arena, "the release crane started without the snapshot built into it: {s}", .{try shownLine(arena, file, w)});
            } else if (out.smoke == null) {
                problem = "no line `" ++ smoke_line ++ "` after the release crane's run";
            } else if (out.exited) |x| {
                const rc = mem.trim(u8, x.line[store_line.len + "the crane exited ".len ..], " ");
                if (!mem.eql(u8, rc, "0")) problem = try std.fmt.allocPrint(arena, "the crane exited {s}", .{rc});
            } else problem = "no `the crane exited` line: the run did not finish";
        } else problem = "the verb never ran the release crane (no `run` line)";
    }
    var shown: std.ArrayList([]const u8) = .empty;
    if (problem == null) {
        for (out.build_info.items) |f| try shown.append(arena, try shownLine(arena, file, f));
        for (out.checks.items) |f| try shown.append(arena, try shownLine(arena, file, f));
        for (out.modes.items) |f| try shown.append(arena, try shownLine(arena, file, f));
        try shown.append(arena, try shownLine(arena, file, out.smoke.?));
    }
    const console_tree: ?[]const u8 = if (trees.items.len == 1 and isFullSha(trees.items[0])) trees.items[0] else if (isFullSha(arg)) arg else null;
    return .{ .kind = .smoke, .file = file, .tree = log.tree, .os = log.os, .problem = problem, .shown = shown.items, .shape = shape, .stamp = log.stamp, .order = 0, .store = true, .console_tree = console_tree };
}

/// Every gate a crane-remote log holds.
pub fn nativeItems(arena: Allocator, file: []const u8, log: RemoteLog) ![]const Item {
    var items: std.ArrayList(Item) = .empty;
    // The command as written when crane-remote printed it (a multi-line
    // command's script block); else the one line the log has.
    const chain = if (log.script) |block|
        try commandChainAs(arena, try scriptText(arena, block), .script)
    else
        try commandChainAs(arena, log.command, .flattened);
    const segs = chain.segments;
    var invs: std.ArrayList(Invocation) = .empty;
    // Per segment, the invocation it is (GitHub #614: which ran is read
    // from the chain and the log together, `chainRun`).
    var seg_inv: std.ArrayList(?usize) = .empty;
    var crane_runs: u32 = 0;
    // The release crane's build, and where a `cp` after it put the crane it
    // built: a smoke may run that copy (`cp zig-out/bin/crane "$F/";
    // "$F/crane" --dump-dom ...`), never another crane because of its name (a
    // frozen crane of another tree is one).
    var crane_built = false;
    var copies: std.ArrayList([]const u8) = .empty;
    // A smoke run from the console store (lane gate3): the verb, which
    // builds nothing.
    var segments: usize = 0;
    for (segs) |words| {
        if (words.len > 0) segments += 1;
    }
    for (segs) |words| if (storeVerbOf(words)) |verb| {
        try items.append(arena, try storeSmokeItem(arena, file, log, verb, segments == 1));
        break;
    };
    for (segs) |words| {
        if (try invocationOf(arena, words)) |inv| {
            try seg_inv.append(arena, invs.items.len);
            try invs.append(arena, inv);
            if (inv.hasStep("crane-release")) crane_built = true;
            continue;
        }
        try seg_inv.append(arena, null);
        const cmd_words = words[commandStart(words)..];
        if (cmd_words.len == 0) continue;
        if (crane_built) try copies.appendSlice(arena, try craneCopies(arena, cmd_words));
        const runs_crane = mem.endsWith(u8, cmd_words[0], "zig-out/bin/crane") or for (copies.items) |c| {
            if (mem.eql(u8, c, cmd_words[0])) break true;
        } else false;
        if (runs_crane and isSmokeRun(cmd_words[1..])) crane_runs += 1;
    }
    if (invs.items.len == 0) return items.items;
    const cut = try sections(arena, log.body, log.body_line);
    var reconciled = cut.parts.len == invs.items.len;
    var exit_problem: ?[]const u8 = if (log.exit) |e| (if (e == 0) null else try std.fmt.allocPrint(arena, "the job exited {d}", .{e})) else "the log has no `crane-remote: exit` trailer (the job was killed, or the log is cut short)";
    // GitHub #614: a job that exited 1 only because a test step's failures
    // were FLAKY / ORDER-DEPENDENT verdicts. The exit is then explained by
    // that step, each step that ran is read from its own Build Summary (the
    // flaky one counts only by its `flaky` rulings, `check`), and each step
    // the chain then skipped is no run at all: missing evidence.
    var part_of: ?[]const ?usize = null;
    var not_run_why: []const u8 = "";
    if (log.exit != null and log.exit.? == 1) if (try flakyStop(arena, file, chain, seg_inv.items, invs.items, cut.parts)) |stop| {
        part_of = stop.part;
        exit_problem = null;
        reconciled = true;
        not_run_why = stop.why;
    };
    for (invs.items, 0..) |inv, k| {
        var kinds: std.ArrayList(NativeKind) = .empty;
        if (inv.hasStep("test")) try kinds.append(arena, .test_all);
        if (inv.hasStep("test-browser")) try kinds.append(arena, .test_browser);
        if (inv.hasStep("wpt-runner")) try kinds.append(arena, .wpt_runner);
        if (inv.hasStep("test-verify")) try kinds.append(arena, if (inv.hasArg("-Dsanitize-thread") or inv.hasArg("-Dsanitize-thread=true")) .verify_tsan else .verify_plain);
        if (inv.hasStep("crane-release")) try kinds.append(arena, .smoke);
        if (inv.hasStep("check-cross-links")) try kinds.append(arena, .cross_links);
        for (kinds.items) |kind| {
            // A step the chain skipped after a flaky step (GitHub #614): no
            // run, so never the gate of its kind - an older run of it may
            // stand, and with none it is MISSING, saying why.
            if (part_of) |p| if (p[k] == null) {
                const why = try std.fmt.allocPrint(arena, "the job never ran it: {s}", .{not_run_why});
                try items.append(arena, .{ .kind = kind, .file = file, .tree = log.tree, .os = log.os, .problem = why, .shown = &.{}, .args = inv.args, .shape = why, .stamp = log.stamp, .order = k });
                continue;
            };
            const part_index = if (part_of) |p| p[k].? else k;
            var shown: std.ArrayList([]const u8) = .empty;
            var problem: ?[]const u8 = null;
            if (!log.clean) problem = try std.fmt.allocPrint(arena, "the tree was not clean ({s})", .{log.tree_line});
            if (problem == null and !isFullSha(log.tree)) problem = "the header names no commit";
            if (problem == null) problem = exit_problem;
            if (problem == null and inv.piped) problem = "its output goes through a pipe, so the job's exit status is the pipe's last command's";
            if (problem == null and !reconciled) problem = try std.fmt.allocPrint(arena, "NOT RECONCILED: {d} `zig build` invocations but {d} Build Summary lines (give each `--summary line`)", .{ invs.items.len, cut.parts.len });
            var verify_files: []const []const u8 = &.{};
            var flaky: []const Flaky = &.{};
            if (problem == null) {
                const sec = cut.parts[part_index];
                try shown.append(arena, try shownLine(arena, file, .{ .line_no = sec.summary.line_no, .line = sec.summary.line }));
                const failed = !sec.summary.ok() or findLine(sec.text, sec.first_line, isFailureLine) != null;
                // A test run whose only failures are FLAKY verdicts counts
                // only by a `flaky` ruling for each (GitHub #210, `check`).
                const only_flaky: ?[]const Flaky = if (failed and (kind == .test_all or kind == .test_browser)) try flakyVerdicts(arena, file, sec) else null;
                if (only_flaky) |list| flaky = list else {
                    if (!sec.summary.ok()) problem = try std.fmt.allocPrint(arena, "its Build Summary is not all steps succeeded: {s}", .{sec.summary.line});
                    if (problem == null) if (findLine(sec.text, sec.first_line, isFailureLine)) |f| {
                        problem = try std.fmt.allocPrint(arena, "a failure line: {s}", .{try shownLine(arena, file, f)});
                    };
                }
                if (problem == null) switch (kind) {
                    .test_all => {
                        for ([_][]const u8{ "-Dspec=", "-Dtest-filter=", "-Dtest-file=" }) |narrow| if (inv.argPrefixed(narrow) != null) {
                            problem = try std.fmt.allocPrint(arena, "`zig build test` narrowed by {s}: not the whole suite", .{narrow});
                        };
                        if (problem == null) {
                            const gs = findLine(sec.text, sec.first_line, isGlobalStateLine);
                            const br = findLine(sec.text, sec.first_line, isByRuleLine);
                            const eb = findLine(sec.text, sec.first_line, isEngineLine);
                            if (gs == null) problem = "no `global state: N variables, none above the baseline (B).` line" else if (br == null) problem = "no global state `by rule:` line" else if (eb == null) problem = "no `engine boundary: ..., none above the baseline.` line" else {
                                try shown.append(arena, try shownLine(arena, file, gs.?));
                                try shown.append(arena, try shownLine(arena, file, br.?));
                                try shown.append(arena, try shownLine(arena, file, eb.?));
                            }
                        }
                        // Queue 284: with any other seed a suite whose binary
                        // already ran in that cache is a cache hit, neither
                        // run nor counted.
                        if (problem == null and !inv.hasArg("-Dlaunch-seed=random")) {
                            problem = "`zig build test` without -Dlaunch-seed=random: on a warm cache every suite whose test binary already ran there is a cache hit, neither run nor counted (infra1's batch 2 gate ran 38 of 175 suites and passed)";
                        }
                    },
                    .verify_plain, .verify_tsan => {
                        const list = inv.argPrefixed("-Dverify-files=") orelse "";
                        var files: std.ArrayList([]const u8) = .empty;
                        var it = mem.tokenizeAny(u8, list, ",");
                        while (it.next()) |p| try files.append(arena, p);
                        verify_files = files.items;
                        const t = verifyTally(sec.text, sec.first_line);
                        if (findLine(sec.text, sec.first_line, isVerifyFail)) |f| {
                            problem = try std.fmt.allocPrint(arena, "a VERIFY FAIL line: {s}", .{try shownLine(arena, file, f)});
                        } else if (t.lines == 0) {
                            problem = "no `test_launcher: <suite>: verify: N of M tests PASS` line: nothing was verified";
                        } else if (t.fail > 0 or t.pass != t.total or t.total == 0) {
                            problem = try std.fmt.allocPrint(arena, "verify: {d} of {d} tests PASS, {d} FAIL over {d} suite(s)", .{ t.pass, t.total, t.fail, t.lines });
                        } else if (files.items.len == 0) {
                            problem = "test-verify without -Dverify-files=: the files it verified are not named";
                        } else if (mem.indexOfScalar(u8, list, '$') != null) {
                            problem = try std.fmt.allocPrint(arena, "-Dverify-files={s} names a variable no assignment of the command sets: the files it verified are not known", .{list});
                        } else try shown.append(arena, try shownLine(arena, file, t.first.?));
                    },
                    .smoke => {
                        problem = smokeShape(log, inv, crane_runs);
                        if (problem == null) {
                            // The crane's output follows the last Build Summary.
                            if (findLine(cut.tail, cut.tail_line, isWithoutSnapshot)) |f| {
                                problem = try std.fmt.allocPrint(arena, "the release crane started without the snapshot built into it: {s}", .{try shownLine(arena, file, f)});
                            } else if (findLine(cut.tail, cut.tail_line, isSmokeLine)) |f| {
                                try shown.append(arena, try shownLine(arena, file, f));
                            } else problem = "no line `" ++ smoke_line ++ "` after the release crane's build";
                        }
                    },
                    .cross_links => if (inv.argPrefixed("-Dtarget=") == null) {
                        problem = "check-cross-links without -Dtarget=: the native configuration, which no cross link can break";
                    },
                    .test_browser, .wpt_runner => {},
                };
            }
            const suites: []const SuiteCount = if (kind == .test_all and problem == null) try suiteCounts(arena, cut.parts[part_index].text) else &.{};
            try items.append(arena, .{ .kind = kind, .file = file, .tree = log.tree, .os = log.os, .problem = problem, .shown = shown.items, .verify_files = verify_files, .target = inv.argPrefixed("-Dtarget="), .args = inv.args, .suites = suites, .flaky = if (problem == null) flaky else &.{}, .shape = try gateShape(arena, log, inv, kind, crane_runs), .stamp = log.stamp, .order = k });
        }
    }
    return items.items;
}

/// What the shell ran of a job's command (GitHub #614), read from its chain
/// (`CommandChain`) and the Build Summaries its log printed - a job's progress
/// is read from its log, never from its command line alone (lesson
/// workflow-a-job-chained-with-and-runs-only-as-far-as-its-first-failure).
pub const ChainRun = struct {
    /// Per `zig build` invocation, the Build Summary section it printed, or
    /// null: the shell never ran it.
    part: []const ?usize,
    /// Whether the last command that ran failed - the job's exit status -
    /// and which invocation it was (null: a segment that is no `zig build`).
    failed: bool,
    status_from: ?usize,
    /// The sections the run read.
    consumed: usize,
    /// False when the chain ran more invocations than the log has sections.
    complete: bool,
};

/// Runs `chain` as the shell does: after a segment, `&&` runs the next only
/// when it succeeded, `||` only when it failed, and `;` or a newline always -
/// unless `set -e` is on and the segment that just ran failed (a segment the
/// operators skipped never exits the shell: bash's errexit exempts every
/// command of an `&&` / `||` list but the last). Each invocation that runs
/// takes the next section; `part_failed[j]` is whether section j's step
/// failed. A segment that is no `zig build` is taken to succeed: when one
/// failed, the job's exit is not what this run says, and `flakyStop` reads
/// nothing.
pub fn chainRun(arena: Allocator, chain: CommandChain, seg_inv: []const ?usize, inv_count: usize, part_failed: []const bool) !ChainRun {
    const part = try arena.alloc(?usize, inv_count);
    @memset(part, null);
    var consumed: usize = 0;
    var failed = false;
    var from: ?usize = null;
    var run_next = true;
    var errexit = false;
    for (chain.segments, 0..) |words, i| {
        const sep: Sep = if (i < chain.seps.len) chain.seps[i] else .seq;
        var ran = false;
        if (run_next) {
            ran = true;
            if (seg_inv[i]) |k| {
                if (consumed >= part_failed.len) return .{ .part = part, .failed = failed, .status_from = from, .consumed = consumed, .complete = false };
                part[k] = consumed;
                failed = part_failed[consumed];
                consumed += 1;
                from = k;
            } else {
                failed = false;
                from = null;
                if (setErrexit(words)) |on| errexit = on;
            }
        }
        switch (sep) {
            .and_then => run_next = !failed,
            .or_else => run_next = failed,
            .seq => {
                if (errexit and ran and failed) break;
                run_next = true;
            },
        }
    }
    return .{ .part = part, .failed = failed, .status_from = from, .consumed = consumed, .complete = true };
}

/// What a `set` segment does to errexit: on (`set -e`, `set -eu`, `set -o
/// errexit`), off (`set +e`, `set +o errexit`), or null.
fn setErrexit(words: []const []const u8) ?bool {
    if (words.len < 2 or !mem.eql(u8, words[0], "set")) return null;
    var out: ?bool = null;
    var k: usize = 1;
    while (k < words.len) : (k += 1) {
        const w = words[k];
        if (w.len < 2 or (w[0] != '-' and w[0] != '+')) continue;
        const on = w[0] == '-';
        if (mem.eql(u8, w[1..], "o")) {
            if (k + 1 < words.len and mem.eql(u8, words[k + 1], "errexit")) out = on;
            k += 1;
            continue;
        }
        if (w[1] == '-') continue;
        if (mem.indexOfScalar(u8, w[1..], 'e') != null) out = on;
    }
    return out;
}

/// Whether a job that exited 1 did so only because a test step failed by
/// FLAKY / ORDER-DEPENDENT verdicts alone (GitHub #614): the chain, run as
/// the shell runs it over the log's own Build Summaries (`chainRun`), uses
/// every section the log printed, and the last command that ran - whose
/// status the job exited with - is a test or test-browser step whose only
/// failures are such verdicts (`flakyVerdicts`: its Build Summary's failed
/// tests are those verdicts, no batch line counts a FAIL, a NOT-RUN or a
/// launcher error, nothing else failed). Null otherwise, and then the job's
/// exit refuses every step as before. `part` maps each invocation to its
/// section, null for a step the chain skipped; `why` says where it stopped.
/// A chain with a compound command or a negation is not read: its statuses
/// are not its steps'.
pub fn flakyStop(arena: Allocator, file: []const u8, chain: CommandChain, seg_inv: []const ?usize, invs: []const Invocation, parts: []const Section) !?FlakyStop {
    for (chain.segments) |w| if (w.len > 0 and isCompoundWord(w[0])) return null;
    const failed = try arena.alloc(bool, parts.len);
    for (parts, 0..) |sec, j| failed[j] = !sec.summary.ok() or findLine(sec.text, sec.first_line, isFailureLine) != null;
    const run = try chainRun(arena, chain, seg_inv, invs.len, failed);
    if (!run.complete or run.consumed != parts.len or !run.failed) return null;
    const k = run.status_from orelse return null;
    const inv = invs[k];
    if (!inv.hasStep("test") and !inv.hasStep("test-browser")) return null;
    const sec = parts[run.part[k].?];
    _ = (try flakyVerdicts(arena, file, sec)) orelse return null;
    const why = try std.fmt.allocPrint(arena, "the chain stopped after the `{s}` step, which failed only by FLAKY or ORDER-DEPENDENT verdicts ({s}) - a ruled flake clears that step, and a step the chain skipped needs its own run", .{ try mem.join(arena, " ", inv.steps), try shownLine(arena, file, .{ .line_no = sec.summary.line_no, .line = sec.summary.line }) });
    return .{ .part = run.part, .why = why };
}

pub const FlakyStop = struct { part: []const ?usize, why: []const u8 };

// ---------------------------------------------------------------------------
// The tests a job log shows failing and passing, by name: the red (lane
// mgred1, GitHub #594).

/// How a red test failed.
pub const FailKind = enum {
    /// `error: '<name>' failed:` - the build runner's line for a test the
    /// launcher failed (its verdict on the next line: FAIL, FLAKY or
    /// ORDER-DEPENDENT).
    fail,
    flaky,
    order_dependent,
    /// `VERIFY FAIL <name>: batched a/b in one process, alone c/d`: verify
    /// mode's repeat runs, `failures` of them not a pass out of `runs` (a
    /// flake's red is a count).
    verify,
};

/// A test a log shows failing.
pub const FailingTest = struct {
    /// The launcher's suite (`test_launcher: <suite>: ...`), "" if none.
    suite: []const u8,
    name: []const u8,
    kind: FailKind,
    /// Verify mode: the runs that were not a pass, of `runs`.
    failures: u32 = 1,
    runs: u32 = 1,
    /// `<file>:<n>: <line>`.
    shown: []const u8,
};

/// A test verify mode passed: `VERIFY PASS <name>: ...`.
pub const VerifyPass = struct { suite: []const u8, name: []const u8, shown: []const u8 };

/// A launcher batch line: `test_launcher: <suite>: [filter <patterns>: k of
/// N tests; ]seed <s>, batch <b>: PASS p SKIP s FAIL f ORDER-DEPENDENT o
/// FLAKY y NOT-RUN r LAUNCHER-ERROR e; ...`.
pub const Batch = struct {
    suite: []const u8,
    /// The filter's patterns as the launcher joins them (", "), or null:
    /// every test of the suite was selected.
    filter: ?[]const u8 = null,
    /// `k of N tests`: k, when filtered.
    selected: ?u64 = null,
    pass: u64 = 0,
    skip: u64 = 0,
    /// FAIL, ORDER-DEPENDENT, FLAKY, NOT-RUN and LAUNCHER-ERROR together.
    bad: u64 = 0,
    shown: []const u8,

    /// Every test it selected ran and passed: nothing failed or was
    /// skipped (a skipped test may be the one asked about), and at least one
    /// ran.
    pub fn allPassed(b: Batch) bool {
        if (b.bad != 0 or b.skip != 0 or b.pass == 0) return false;
        return if (b.selected) |k| k == b.pass else true;
    }

    /// Whether the batch selected the test `name`: no filter, or a pattern
    /// of it matches the whole name (tools/test_launcher/filter.zig). The
    /// launcher joins its patterns with ", ", which a test's name may hold
    /// (a filter that is one whole name), so the whole text is tried too.
    pub fn selects(b: Batch, name: []const u8) bool {
        const f = b.filter orelse return true;
        if (launcher_filter.glob(f, name)) return true;
        var it = mem.splitSequence(u8, f, ", ");
        while (it.next()) |p| if (launcher_filter.glob(p, name)) return true;
        return false;
    }
};

/// What a job log shows of tests by name: the failing ones (a red's), the
/// ones verify mode passed and the launcher's batch lines (a green's).
pub const TestRun = struct {
    file: []const u8,
    tree: []const u8,
    clean: bool,
    tree_line: []const u8,
    os: ?Os,
    stamp: u64,
    failing: []const FailingTest = &.{},
    verify_pass: []const VerifyPass = &.{},
    batches: []const Batch = &.{},

    pub fn fails(r: TestRun, name: []const u8) bool {
        for (r.failing) |f| if (mem.eql(u8, f.name, name)) return true;
        return false;
    }
};

/// `VERIFY PASS|FAIL <name>: batched a/b in one process, alone c/d`: the
/// name and the four counts, or null.
fn parseVerifyLine(l: []const u8) ?struct { pass: bool, name: []const u8, batched_ok: u32, batched: u32, alone_ok: u32, alone: u32 } {
    const pass = mem.startsWith(u8, l, "VERIFY PASS ");
    if (!pass and !mem.startsWith(u8, l, "VERIFY FAIL ")) return null;
    const rest = l["VERIFY PASS ".len..];
    const at = mem.lastIndexOf(u8, rest, ": batched ") orelse return null;
    const name = rest[0..at];
    var it = mem.tokenizeAny(u8, rest[at + ": batched ".len ..], " /,");
    const bo = std.fmt.parseInt(u32, it.next() orelse return null, 10) catch return null;
    const b = std.fmt.parseInt(u32, it.next() orelse return null, 10) catch return null;
    // "in one process, alone c/d"
    while (it.next()) |w| if (mem.eql(u8, w, "alone")) break;
    const ao = std.fmt.parseInt(u32, it.next() orelse return null, 10) catch return null;
    const a = std.fmt.parseInt(u32, it.next() orelse return null, 10) catch return null;
    if (name.len == 0 or bo > b or ao > a) return null;
    return .{ .pass = pass, .name = name, .batched_ok = bo, .batched = b, .alone_ok = ao, .alone = a };
}

/// A launcher batch line (`Batch`), or null.
pub fn parseBatchLine(l: []const u8, shown: []const u8) ?Batch {
    const head = "test_launcher: ";
    if (!mem.startsWith(u8, l, head)) return null;
    const rest = l[head.len..];
    const colon = mem.indexOf(u8, rest, ": ") orelse return null;
    const suite = rest[0..colon];
    if (suite.len == 0 or mem.indexOfScalar(u8, suite, ' ') != null) return null;
    const after = rest[colon + 2 ..];
    const seed = mem.indexOf(u8, after, "seed ") orelse return null;
    const batch_at = mem.indexOf(u8, after, ", batch ") orelse return null;
    var b: Batch = .{ .suite = suite, .shown = shown };
    if (mem.startsWith(u8, after, "filter ")) {
        // "filter <patterns>: k of N tests; seed ...": the patterns may hold
        // ": " (a whole test name), so the count is after the last one.
        const semi = mem.lastIndexOf(u8, after[0..seed], "; ") orelse return null;
        const count_at = mem.lastIndexOf(u8, after[0..semi], ": ") orelse return null;
        if (count_at < "filter ".len) return null;
        b.filter = after["filter ".len..count_at];
        var it = mem.tokenizeScalar(u8, after[count_at + 2 .. semi], ' ');
        b.selected = std.fmt.parseInt(u64, it.next() orelse return null, 10) catch return null;
    } else if (seed != 0) return null;
    const counts = after[batch_at..];
    b.pass = numberAfter(counts, " PASS ") orelse return null;
    b.skip = numberAfter(counts, " SKIP ") orelse 0;
    for ([_][]const u8{ " FAIL ", " ORDER-DEPENDENT ", " FLAKY ", " NOT-RUN ", " LAUNCHER-ERROR " }) |key| b.bad += numberAfter(counts, key) orelse 0;
    return b;
}

/// The tests `log`'s output shows failing and passing by name, or null when
/// it shows none (no launcher line, no verify line, no failure).
///
/// A failure is an `error: '<name>' failed:` line under a launcher batch
/// line (its suite: the build runner prints it after the launcher's batch
/// line for the step), or a `VERIFY FAIL` line; a verify line's suite is the
/// `test_launcher: <suite>: verify:` line that follows the suite's verify
/// lines. The command is not read: a red may be any step (test-merge-gate,
/// perf-bench-test) or a script, and its own output names what failed.
pub fn testRun(arena: Allocator, file: []const u8, log: RemoteLog) !?TestRun {
    var failing: std.ArrayList(FailingTest) = .empty;
    var passes: std.ArrayList(VerifyPass) = .empty;
    var batches: std.ArrayList(Batch) = .empty;
    // Verify lines wait for their suite's summary line.
    var pending_fail: usize = 0;
    var pending_pass: usize = 0;
    var current: ?[]const u8 = null;
    var n = log.body_line;
    var lines = mem.splitScalar(u8, log.body, '\n');
    while (lines.next()) |raw| : (n += 1) {
        const l = mem.trimEnd(u8, raw, "\r");
        if (mem.startsWith(u8, l, "test_launcher: ")) {
            if (mem.indexOf(u8, l, ": verify: ")) |at| {
                const suite = l["test_launcher: ".len..at];
                for (failing.items[pending_fail..]) |*f| if (f.kind == .verify) {
                    f.suite = suite;
                };
                for (passes.items[pending_pass..]) |*p| p.suite = suite;
                pending_fail = failing.items.len;
                pending_pass = passes.items.len;
                continue;
            }
            if (parseBatchLine(l, "")) |b| {
                var batch = b;
                batch.shown = try shownLine(arena, file, .{ .line_no = n, .line = l });
                try batches.append(arena, batch);
                current = b.suite;
            }
            continue;
        }
        if (parseVerifyLine(l)) |v| {
            const shown = try shownLine(arena, file, .{ .line_no = n, .line = l });
            if (v.pass) {
                try passes.append(arena, .{ .suite = "", .name = v.name, .shown = shown });
            } else try failing.append(arena, .{ .suite = "", .name = v.name, .kind = .verify, .failures = (v.batched - v.batched_ok) + (v.alone - v.alone_ok), .runs = v.batched + v.alone, .shown = shown });
            continue;
        }
        const head = "error: '";
        const tail = "' failed:";
        if (mem.startsWith(u8, l, head) and mem.endsWith(u8, l, tail) and l.len > head.len + tail.len) {
            const suite = current orelse continue;
            const name = l[head.len .. l.len - tail.len];
            var kind: FailKind = .fail;
            // The launcher's verdict on the next line.
            var peek = lines;
            if (peek.next()) |next| {
                const v = mem.trim(u8, next, " \t\r");
                if (mem.startsWith(u8, v, "FLAKY ")) kind = .flaky else if (mem.startsWith(u8, v, "ORDER-DEPENDENT ")) kind = .order_dependent;
            }
            try failing.append(arena, .{ .suite = suite, .name = name, .kind = kind, .shown = try shownLine(arena, file, .{ .line_no = n, .line = l }) });
        }
    }
    if (failing.items.len == 0 and passes.items.len == 0 and batches.items.len == 0) return null;
    return .{ .file = file, .tree = log.tree, .clean = log.clean, .tree_line = log.tree_line, .os = log.os, .stamp = log.stamp, .failing = failing.items, .verify_pass = passes.items, .batches = batches.items };
}

/// The declaration a launcher test name came from: what follows its first
/// `.test.` (`internal.state_machine.test.State - setClient ...` -> `State -
/// setClient ...`), or null.
pub fn testDecl(name: []const u8) ?[]const u8 {
    const at = mem.indexOf(u8, name, ".test.") orelse return null;
    const d = name[at + ".test.".len ..];
    return if (d.len == 0) null else d;
}

/// How the declaration reads in Zig source: `test "<decl>"`, with `\` and
/// `"` escaped as a string literal writes them.
pub fn testDeclSource(arena: Allocator, decl: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.appendSlice(arena, "test \"");
    for (decl) |c| {
        if (c == '\\' or c == '"') try out.append(arena, '\\');
        try out.append(arena, c);
    }
    try out.append(arena, '"');
    return out.items;
}

/// The red policy (tools/merge_gate_red_paths.txt at the merge base): the
/// code whose change needs a red (`<pattern> TAB why`), less the paths a
/// `!<pattern> TAB why` line takes out.
pub const RedList = struct {
    patterns: []const cost_rows.Entry,
    exclusions: []const cost_rows.Entry,

    /// The pattern that makes `path` code that needs a red, or null.
    pub fn needs(l: RedList, path: []const u8) ?*const cost_rows.Entry {
        for (l.exclusions) |*e| if (globMatch(e.text, path)) return null;
        for (l.patterns) |*e| if (globMatch(e.text, path)) return e;
        return null;
    }
};

pub fn parseRedList(arena: Allocator, text: []const u8, problem: *cost_rows.Problem) (Allocator.Error || error{BadLine})!RedList {
    var patterns: std.ArrayList(cost_rows.Entry) = .empty;
    var exclusions: std.ArrayList(cost_rows.Entry) = .empty;
    var it = mem.splitScalar(u8, text, '\n');
    var n: usize = 0;
    while (it.next()) |raw| {
        n += 1;
        const l = mem.trimEnd(u8, raw, " \r");
        if (l.len == 0 or l[0] == '#') continue;
        const tab = mem.indexOfScalar(u8, l, '\t') orelse {
            problem.* = .{ .line_no = n, .text = "not <path pattern> TAB why, or !<path pattern> TAB why" };
            return error.BadLine;
        };
        const head = mem.trim(u8, l[0..tab], " ");
        const why = mem.trim(u8, l[tab + 1 ..], " ");
        if (head.len == 0 or (head[0] == '!' and head.len == 1) or why.len == 0) {
            problem.* = .{ .line_no = n, .text = "a pattern and why are required: <path pattern> TAB why, or !<path pattern> TAB why" };
            return error.BadLine;
        }
        if (head[0] == '!') {
            try exclusions.append(arena, .{ .line_no = n, .text = head[1..], .why = why });
        } else try patterns.append(arena, .{ .line_no = n, .text = head, .why = why });
    }
    return .{ .patterns = patterns.items, .exclusions = exclusions.items };
}

// ---------------------------------------------------------------------------
// wpt_ab.

pub const FileLine = struct {
    path: []const u8,
    base_status: []const u8,
    base_passed: u64,
    tip_status: []const u8,
    tip_passed: u64,
    newly_blocking: bool,
    line: Found,

    pub fn lost(f: FileLine) bool {
        return f.tip_passed < f.base_passed;
    }
    pub fn newCrash(f: FileLine) bool {
        return mem.eql(u8, f.tip_status, "CRASH") and !mem.eql(u8, f.base_status, "CRASH");
    }
};

pub const SubLine = struct {
    test_id: []const u8,
    subtest: []const u8,
    base: []const u8,
    tip: []const u8,
    line: Found,

    /// A subtest that passed on the base and does not on the tip; a test's
    /// own status (`<test>`) is the file lines' business.
    pub fn lost(s: SubLine) bool {
        return !mem.eql(u8, s.subtest, "<test>") and mem.eql(u8, s.base, "PASS") and !mem.eql(u8, s.tip, "PASS");
    }
};

pub const Compare = struct {
    header: ?Found = null,
    base: []const u8 = "",
    tip: []const u8 = "",
    declared_files: ?u64 = null,
    declared_subs: ?u64 = null,
    files: []const FileLine = &.{},
    subs: []const SubLine = &.{},

    pub fn reconciled(c: Compare) bool {
        return c.declared_files != null and c.declared_subs != null and c.declared_files.? == c.files.len and c.declared_subs.? == c.subs.len;
    }
};

fn numberAfter(text: []const u8, key: []const u8) ?u64 {
    const at = mem.indexOf(u8, text, key) orelse return null;
    var it = mem.tokenizeAny(u8, text[at + key.len ..], " ;(),");
    return std.fmt.parseInt(u64, it.next() orelse return null, 10) catch null;
}

/// wpt_ab's comparison block ("==== THE A/B ..." and what follows), from
/// ab-compare.txt or the log's copy of it.
pub fn parseCompare(arena: Allocator, text: []const u8, first_line: usize) !Compare {
    var c: Compare = .{};
    var files: std.ArrayList(FileLine) = .empty;
    var subs: std.ArrayList(SubLine) = .empty;
    var in_block = false;
    var n = first_line;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| : (n += 1) {
        const l = mem.trimEnd(u8, raw, "\r");
        if (mem.indexOf(u8, l, "==== THE A/B ")) |at| {
            if (c.header != null) break; // one block
            c.header = .{ .line_no = n, .line = l[at..] };
            const b_at = mem.indexOf(u8, l, ": base ") orelse continue;
            var it = mem.tokenizeScalar(u8, l[b_at + ": base ".len ..], ' ');
            c.base = it.next() orelse "";
            _ = it.next(); // against
            _ = it.next(); // tip
            c.tip = it.next() orelse "";
            in_block = true;
            continue;
        }
        if (!in_block) continue;
        // A log line (wpt_ab's own, or a window's) ends the block.
        if (l.len > 0 and l[0] != ' ') break;
        if (mem.startsWith(u8, l, "  files whose record changed: ")) {
            c.declared_files = numberAfter(l, "files whose record changed: ");
            c.declared_subs = numberAfter(l, "tests and subtests that differ: ");
            continue;
        }
        // The headline (tests/wpt_runner/ab.zig writeSides): upstream WPT and
        // Crane's own tests apart since lane mgfix2; the first two are the
        // headline of an A/B from before that.
        if (mem.startsWith(u8, l, "  upstream WPT: ") or mem.startsWith(u8, l, "  Crane's own tests (crane/): ")) continue;
        if (mem.startsWith(u8, l, "  files: ") or mem.startsWith(u8, l, "  passed subtests: ")) continue;
        if (mem.startsWith(u8, l, "    ")) {
            const s = l[4..];
            const arrow = mem.lastIndexOf(u8, s, " -> ") orelse continue;
            const tip = s[arrow + 4 ..];
            const before = mem.trimEnd(u8, s[0..arrow], " ");
            const sp = mem.lastIndexOfScalar(u8, before, ' ') orelse continue;
            const base = before[sp + 1 ..];
            const name = mem.trimEnd(u8, before[0..sp], " ");
            const sep = mem.indexOf(u8, name, " :: ") orelse continue;
            try subs.append(arena, .{ .test_id = name[0..sep], .subtest = name[sep + 4 ..], .base = base, .tip = tip, .line = .{ .line_no = n, .line = l } });
            continue;
        }
        if (mem.startsWith(u8, l, "  ")) {
            var s = l[2..];
            if (mem.startsWith(u8, s, "LOST ")) s = s[5..] else if (mem.startsWith(u8, s, "GAINED ")) s = s[7..];
            var newly = false;
            if (mem.startsWith(u8, s, "NEWLY-BLOCKING")) {
                newly = true;
                s = s["NEWLY-BLOCKING".len..];
            }
            s = mem.trimStart(u8, s, " ");
            const colon = mem.lastIndexOf(u8, s, ": ") orelse continue;
            var it = mem.tokenizeScalar(u8, s[colon + 2 ..], ' ');
            const bs = it.next() orelse continue;
            const bp = std.fmt.parseInt(u64, it.next() orelse continue, 10) catch continue;
            _ = it.next(); // ->
            const ts = it.next() orelse continue;
            const tp = std.fmt.parseInt(u64, it.next() orelse continue, 10) catch continue;
            try files.append(arena, .{ .path = s[0..colon], .base_status = bs, .base_passed = bp, .tip_status = ts, .tip_passed = tp, .newly_blocking = newly, .line = .{ .line_no = n, .line = l } });
        }
    }
    c.files = files.items;
    c.subs = subs.items;
    return c;
}

pub const BugGate = struct {
    gate: ?Found = null,
    passed: bool = false,
    differences: ?Found = null,
    new_differences: u64 = 0,
    stale_differences: u64 = 0,
    build_compare: ?Found = null,
    build_compare_pass: bool = false,
    handle_problem: ?Found = null,
    crashes: []const []const u8 = &.{},
    new_lines: []const []const u8 = &.{},
    /// `intermittent: seen|clean <test>\t<subtest>`: build_compare's note on
    /// each KNOWN intermittent entry of tools/wpt_build_differences.txt,
    /// whether this run showed it (for --history's STALE count) - never a
    /// NEW difference.
    intermittent_seen: u32 = 0,
    intermittent_clean: u32 = 0,
};

fn isHandleProblem(l: []const u8) bool {
    return mem.indexOf(u8, l, "handle gate: NOT RUN") != null or mem.indexOf(u8, l, "handle gate: NOT RECONCILED") != null;
}

/// wpt_build_compare's report (bug-compare.txt, or the tail the log quotes).
pub fn parseBugGate(arena: Allocator, text: []const u8, first_line: usize) !BugGate {
    var g: BugGate = .{};
    var crashes: std.ArrayList([]const u8) = .empty;
    var new_lines: std.ArrayList([]const u8) = .empty;
    var in_new = false;
    var n = first_line;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| : (n += 1) {
        const l = mem.trimEnd(u8, raw, "\r");
        if (mem.indexOf(u8, l, "bug-finding gate: ")) |at| {
            g.gate = .{ .line_no = n, .line = l[at..] };
            g.passed = mem.startsWith(u8, l[at + "bug-finding gate: ".len ..], "PASS");
            in_new = false;
        } else if (mem.indexOf(u8, l, "differences: ")) |at| {
            if (at == 0 or l[at - 1] == ' ') {
                g.differences = .{ .line_no = n, .line = l[at..] };
                g.new_differences = numberAfter(l, " known, ") orelse 0;
                g.stale_differences = numberAfter(l, " NEW, ") orelse 0;
            }
            in_new = false;
        } else if (mem.indexOf(u8, l, "build compare: PASS") != null or mem.indexOf(u8, l, "build compare: FAIL") != null) {
            const at = mem.indexOf(u8, l, "build compare: ").?;
            g.build_compare = .{ .line_no = n, .line = l[at..] };
            g.build_compare_pass = mem.startsWith(u8, l[at + "build compare: ".len ..], "PASS");
            in_new = false;
        } else if (isHandleProblem(l)) {
            if (g.handle_problem == null) g.handle_problem = .{ .line_no = n, .line = l };
        } else if (mem.startsWith(u8, mem.trimStart(u8, l, " "), "CRASH ")) {
            try crashes.append(arena, mem.trimStart(u8, l, " ")["CRASH ".len..]);
        } else if (mem.startsWith(u8, l, "NEW differences")) {
            in_new = true;
        } else if (mem.startsWith(u8, l, "STALE known differences")) {
            in_new = false;
        } else if (mem.startsWith(u8, l, "intermittent: ")) {
            // build_compare's note on a KNOWN intermittent entry, printed
            // after the NEW and STALE sections for the next runs' --history
            // (tests/wpt_runner/build_compare.zig): a known entry this run
            // did or did not show, never a NEW difference - though it holds
            // a tab, as a NEW line does (queue 94: icon2's 8 `clean` lines
            // were refused as NEW). It ends the NEW section.
            in_new = false;
            const rest = l["intermittent: ".len..];
            if (mem.startsWith(u8, rest, "seen ")) {
                g.intermittent_seen += 1;
            } else if (mem.startsWith(u8, rest, "clean ")) g.intermittent_clean += 1;
        } else if (in_new and mem.indexOfScalar(u8, l, '\t') != null) {
            // <test>\t<subtest>\t...: the key is the first two fields.
            var it = mem.splitScalar(u8, l, '\t');
            const t = it.next() orelse "";
            const s = it.next() orelse "";
            try new_lines.append(arena, try std.fmt.allocPrint(arena, "{s}\t{s}", .{ t, s }));
        }
    }
    g.crashes = crashes.items;
    g.new_lines = new_lines.items;
    return g;
}

pub const AbRun = struct {
    file: []const u8,
    start: ?Found = null,
    steps: []const []const u8 = &.{},
    end: ?Found = null,
    exit: ?u8 = null,
    verify: ?Found = null,
    verify_stable: bool = false,
    verify_not_run: ?Found = null,
    /// The runner's tally of the verify run's unstable entries, and the file
    /// it came from (the out's verify/repeat-tally.txt or verify.log).
    unstable: Unstable = .{},
    unstable_file: []const u8 = "",
    compare: Compare = .{},
    compare_file: []const u8 = "",
    bug: BugGate = .{},
    bug_file: []const u8 = "",
    /// The A/B's list.txt beside its log (lane abfast1), its sha256 as read,
    /// and the sha256 wpt_ab's log names for the list it ran.
    list: ?[]const []const u8 = null,
    list_file: []const u8 = "",
    list_sha_read: ?[]const u8 = null,
    list_sha_logged: ?[]const u8 = null,

    pub fn hasStep(r: AbRun, s: []const u8) bool {
        for (r.steps) |x| if (mem.eql(u8, x, s)) return true;
        return false;
    }
};

/// wpt_ab's log lines: START (steps), END (exit), the verify step.
pub fn parseAbLog(arena: Allocator, run: *AbRun, text: []const u8) !void {
    var n: usize = 1;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| : (n += 1) {
        const l = mem.trimEnd(u8, raw, "\r");
        if (mem.indexOf(u8, l, "A/B START ")) |at| {
            run.start = .{ .line_no = n, .line = l[at..] };
            if (mem.indexOf(u8, l, "; steps ")) |s| {
                const rest = l[s + "; steps ".len ..];
                const end = mem.indexOf(u8, rest, ";") orelse rest.len;
                var list: std.ArrayList([]const u8) = .empty;
                var it = mem.tokenizeScalar(u8, rest[0..end], ' ');
                while (it.next()) |x| try list.append(arena, x);
                run.steps = list.items;
            }
        } else if (mem.indexOf(u8, l, "A/B END ")) |at| {
            run.end = .{ .line_no = n, .line = l[at..] };
            run.exit = if (numberAfter(l, ": exit ")) |e| @intCast(@min(e, 255)) else null;
        } else if (mem.indexOf(u8, l, "-- verify END ")) |at| {
            run.verify = .{ .line_no = n, .line = l[at..] };
            run.verify_stable = mem.endsWith(u8, l, ": STABLE");
        } else if (mem.indexOf(u8, l, "== verify: ")) |at| {
            run.verify_not_run = .{ .line_no = n, .line = l[at..] };
        } else if (mem.indexOf(u8, l, ", list.txt sha256 ")) |at| {
            // wpt_ab's "list: N files, list.txt sha256 <hex>" (lane abfast1).
            if (mem.indexOf(u8, l, "list: ") != null) run.list_sha_logged = mem.trim(u8, l[at + ", list.txt sha256 ".len ..], " ");
        }
    }
}

/// One entry of the runner's `--verify` tally: its test file and line.
pub const UnstableEntry = struct {
    path: []const u8,
    line: Found,
    /// A `subtest` entry's name; null for a file or harness entry.
    subtest: ?[]const u8 = null,
};

pub const Unstable = struct {
    header: ?Found = null,
    declared: u64 = 0,
    entries: []const UnstableEntry = &.{},
};

/// The runner's `--verify` tally (tests/wpt_runner/repeat.zig writeVerify):
/// the last `verify: UNSTABLE - N with a status that differs ...` line (or
/// `verify (this): ...`; never the `--repeat-with` side's) and the entries
/// under it, `  <file|harness|subtest> <path>[ | <context or name>]: ...`.
pub fn parseUnstable(arena: Allocator, text: []const u8, first_line: usize) !Unstable {
    var u: Unstable = .{};
    var entries: std.ArrayList(UnstableEntry) = .empty;
    var in_block = false;
    var n = first_line;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| : (n += 1) {
        const l = mem.trimEnd(u8, raw, "\r");
        if ((mem.startsWith(u8, l, "verify: UNSTABLE - ") or mem.startsWith(u8, l, "verify (this): UNSTABLE - "))) {
            u = .{ .header = .{ .line_no = n, .line = l }, .declared = numberAfter(l, "UNSTABLE - ") orelse 0 };
            entries = .empty;
            in_block = true;
            continue;
        }
        if (!in_block) continue;
        if (!mem.startsWith(u8, l, "  ")) {
            in_block = false;
            continue;
        }
        const s = l[2..];
        const sp = mem.indexOfScalar(u8, s, ' ') orelse continue;
        const kind = s[0..sp];
        if (!mem.eql(u8, kind, "file") and !mem.eql(u8, kind, "harness") and !mem.eql(u8, kind, "subtest")) continue;
        const rest = s[sp + 1 ..];
        const colon = mem.indexOf(u8, rest, ": ") orelse continue;
        const bar = mem.indexOf(u8, rest, " | ");
        const end = if (bar) |b| @min(b, colon) else colon;
        // A subtest's name runs from the bar to the last ": " (names hold
        // ": " themselves; the statuses never do).
        var subtest: ?[]const u8 = null;
        if (mem.eql(u8, kind, "subtest")) if (bar) |b| if (mem.lastIndexOf(u8, rest, ": ")) |last| {
            if (last > b + 3) subtest = rest[b + 3 .. last];
        };
        try entries.append(arena, .{ .path = rest[0..end], .line = .{ .line_no = n, .line = l }, .subtest = subtest });
    }
    u.entries = entries.items;
    return u;
}

/// Known timing-bound results (main, 4:46 AM ET 2026-11-29): a result that
/// moves with a sub-tick timing gap, recorded once for main and never again
/// per lane. Read at the merge base, like the hot-path list, so a lane cannot
/// write its own:
/// - tools/wpt_loss_dispositions.txt: a path whose latest entry (the highest
///   generation; "a later exact entry for the path wins", the file's header)
///   is `kind = timing-bound` - the whole file, its file-level entries and
///   every subtest;
/// - tools/wpt_build_differences.txt: a subtest whose line reads PASS|FAIL on
///   both builds - that subtest only.
/// (The disposition's STALE check - a later commit touching its paths - is
/// tools/wpt_progress.py's, a warning there and not a block; not repeated.)
pub const TimingBound = struct {
    /// Path body (testPathBody) -> the generation of its timing-bound entry.
    files: std.StringHashMapUnmanaged(u32) = .empty,
    /// "<path body>\t<subtest>" -> its build-differences line.
    subtests: std.StringHashMapUnmanaged(SubtestFlip) = .empty,

    pub const SubtestFlip = struct { line_no: usize, label: []const u8 };

    pub fn fileGeneration(tb: *const TimingBound, path: []const u8) ?u32 {
        return tb.files.get(testPathBody(path));
    }

    pub fn subtestLine(tb: *const TimingBound, path: []const u8, name: []const u8) ?SubtestFlip {
        var buf: [1024]u8 = undefined;
        const key = std.fmt.bufPrint(&buf, "{s}\t{s}", .{ testPathBody(path), name }) catch return null;
        return tb.subtests.get(key);
    }

    /// Why a finding of `path` (and `subtest`, null for a file-level one) is
    /// known, or null when it is not.
    pub fn explain(tb: *const TimingBound, arena: Allocator, path: []const u8, subtest: ?[]const u8) !?[]const u8 {
        if (tb.fileGeneration(path)) |gen| return try std.fmt.allocPrint(arena, "known timing-bound (disposition {d})", .{gen});
        const name = subtest orelse return null;
        const flip = tb.subtestLine(path, name) orelse return null;
        return try std.fmt.allocPrint(arena, "known PASS|FAIL on both builds (tools/wpt_build_differences.txt:{d}, {s})", .{ flip.line_no, flip.label });
    }
};

fn bothOutcomes(field: []const u8) bool {
    var pass = false;
    var fail = false;
    var it = mem.splitScalar(u8, field, '|');
    while (it.next()) |x| {
        if (mem.eql(u8, x, "PASS")) pass = true;
        if (mem.eql(u8, x, "FAIL")) fail = true;
    }
    return pass and fail;
}

pub fn parseTimingBound(arena: Allocator, dispositions: []const u8, differences: []const u8) !TimingBound {
    var tb: TimingBound = .{};
    // The dispositions: per path, the entry of the highest generation. A
    // timing-bound entry resolved by a fix (`resolved_by`, lane gatefix2)
    // is not timing-bound: the merge base holds the fix.
    const Latest = struct { gen: u32, timing_bound: bool };
    var latest: std.StringArrayHashMapUnmanaged(Latest) = .empty;
    var path: ?[]const u8 = null;
    var gen: ?u32 = null;
    var kind: []const u8 = "";
    var resolved = false;
    var lines = mem.splitScalar(u8, dispositions, '\n');
    while (true) {
        const raw = lines.next();
        const l = if (raw) |r| mem.trim(u8, r, " \t\r") else "";
        const header = l.len > 2 and l[0] == '[' and l[l.len - 1] == ']';
        if (raw == null or header) {
            if (path) |pth| if (gen) |g| {
                const key = testPathBody(pth);
                const tbd = mem.eql(u8, kind, "timing-bound") and !resolved;
                const gop = try latest.getOrPut(arena, key);
                if (!gop.found_existing or g >= gop.value_ptr.gen) gop.value_ptr.* = .{ .gen = g, .timing_bound = tbd };
            };
            if (raw == null) break;
            path = l[1 .. l.len - 1];
            gen = null;
            kind = "";
            resolved = false;
            continue;
        }
        if (l.len == 0 or l[0] == '#' or path == null) continue;
        const eq = mem.indexOfScalar(u8, l, '=') orelse continue;
        const k = mem.trim(u8, l[0..eq], " ");
        const v = mem.trim(u8, l[eq + 1 ..], " ");
        if (mem.eql(u8, k, "generation")) gen = std.fmt.parseInt(u32, v, 10) catch null else if (mem.eql(u8, k, "kind")) kind = v else if (mem.eql(u8, k, "resolved_by")) resolved = true;
    }
    for (latest.keys(), latest.values()) |k, v| if (v.timing_bound) try tb.files.put(arena, k, v.gen);
    // The build differences: a subtest PASS|FAIL on both builds.
    var n: usize = 0;
    var dl = mem.splitScalar(u8, differences, '\n');
    while (dl.next()) |raw| {
        n += 1;
        const l = mem.trimEnd(u8, raw, "\r");
        if (l.len == 0 or l[0] == '#') continue;
        var it = mem.splitScalar(u8, l, '\t');
        const t = it.next() orelse continue;
        const sub = it.next() orelse continue;
        const prod = it.next() orelse continue;
        const bug = it.next() orelse continue;
        const label = it.next() orelse "";
        if (!bothOutcomes(prod) or !bothOutcomes(bug)) continue;
        try tb.subtests.put(arena, try std.fmt.allocPrint(arena, "{s}\t{s}", .{ testPathBody(t), sub }), .{ .line_no = n, .label = label });
    }
    return tb;
}

/// A test path in the forms lanes write it: `tests/wpt/crane/x.html`,
/// `crane/x.html`, `/crane/x.html`.
fn testPathBody(p: []const u8) []const u8 {
    var s = p;
    if (mem.startsWith(u8, s, "tests/wpt/")) s = s["tests/wpt".len..];
    return mem.trimStart(u8, s, "/");
}

/// Whether a `verify` ruling's key names an unstable entry's test file.
pub fn verifyKeyMatches(entry_path: []const u8, key: []const u8) bool {
    const k = testPathBody(key);
    return k.len > 0 and mem.eql(u8, testPathBody(entry_path), k);
}

// ---------------------------------------------------------------------------
// perf_bench window.

pub const CostRun = struct {
    dir: []const u8,
    tip: []const u8 = "",
    base: []const u8 = "",
    only: []const u8 = "",
    /// WINDOW's `workloads=`: the workloads the window measured (perf_bench
    /// window since lane costfast1); null in an older window's.
    workloads: ?[]const []const u8 = null,
    /// WINDOW's `steps=` named the memory pass (M, or a full P).
    memory_pass: bool = false,
    /// WINDOW's `host=`: the host that timed it.
    host: []const u8 = "",
    /// WINDOW's `os=` (perf_bench window since lane costfast1): macos or linux.
    os: []const u8 = "",
    /// WINDOW's `verdict=instructions` (lane linperf1): a Linux job's
    /// instruction verdict (`LinuxVerdicts`).
    instructions_verdict: bool = false,
    /// WINDOW's `steps=` named the default pass (D); true where it names no
    /// steps (a window from before the line).
    default_pass: bool = true,
    end: ?Found = null,
    exit: ?u8 = null,
    verdict: ?Found = null,
    within: bool = false,
    /// Rows over the bar and not cleared: "<workload> <measure>".
    over: []const []const u8 = &.{},
    /// WINDOW's `second_read=` line (perf_bench window since lane nearbar1):
    /// the window reads a near-bar row a second time before its verdict.
    second_read_rule: bool = false,
    /// window.log has a `== SECOND READ` line: the second read ran.
    second_read_logged: bool = false,
    /// The report's near-bar section (`SecondRead`): every row read twice.
    second: []const SecondRead = &.{},
};

/// One row of perf_bench cost's near-bar section: "  <workload>  <measure>:
/// first read <a>, second read <b>: <outcome>".
pub const SecondRead = struct {
    row: []const u8,
    first: f64,
    second: ?f64,
    cleared: bool,
    line_no: usize,
};

/// The largest first-read ratio a second read is run for when the sides
/// share a level (perf_bench cost.nearBarLimit at the 3% bar).
pub const near_bar_limit: f64 = 1.065;

/// WINDOW's `key=value` lines.
pub fn parseWindowFile(arena: Allocator, run: *CostRun, text: []const u8) Allocator.Error!void {
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const l = mem.trimEnd(u8, raw, "\r");
        const eq = mem.indexOfScalar(u8, l, '=') orelse continue;
        const key = l[0..eq];
        const value = l[eq + 1 ..];
        if (mem.eql(u8, key, "tip") or mem.eql(u8, key, "base")) {
            const commit = if (mem.lastIndexOfScalar(u8, value, ' ')) |sp| value[sp + 1 ..] else "";
            if (mem.eql(u8, key, "tip")) run.tip = commit else run.base = commit;
        } else if (mem.eql(u8, key, "only")) {
            run.only = value;
        } else if (mem.eql(u8, key, "workloads")) {
            var list: std.ArrayList([]const u8) = .empty;
            var it = mem.tokenizeScalar(u8, value, ',');
            while (it.next()) |w| try list.append(arena, mem.trim(u8, w, " "));
            run.workloads = list.items;
        } else if (mem.eql(u8, key, "steps")) {
            run.default_pass = false;
            var it = mem.tokenizeAny(u8, value, " ,");
            while (it.next()) |st| {
                if (mem.eql(u8, st, "M") or mem.eql(u8, st, "P")) run.memory_pass = true;
                if (mem.eql(u8, st, "D")) run.default_pass = true;
            }
        } else if (mem.eql(u8, key, "second_read")) {
            run.second_read_rule = true;
        } else if (mem.eql(u8, key, "host")) {
            run.host = value;
        } else if (mem.eql(u8, key, "os")) {
            run.os = value;
        } else if (mem.eql(u8, key, "verdict")) run.instructions_verdict = mem.eql(u8, value, "instructions");
    }
}

/// Whether a cost report's VERDICT line is within the bar for the pair it
/// stands for: every pass judged ("VERDICT: within the bar"), or a Linux
/// instruction verdict ("... on instructions; TIME REPORTED, NOT JUDGED
/// ...", lane linperf1), whose memory checkCostRows reads from the split
/// pair's Mac half where the diff needs it. A Mac pass alone ("... MEMORY NOT
/// JUDGED", "... TIME AND INSTRUCTIONS NOT JUDGED") is not within: as
/// before, it takes a `cost *` ruling; a memory pass alone is within only as
/// a split pair's memory half (`memoryWithin`).
pub fn verdictWithin(line: []const u8) bool {
    if (mem.eql(u8, line, "VERDICT: within the bar")) return true;
    for ([_][]const u8{ "VERDICT: within the bar on instructions;", "VERDICT: within the bar on instructions and memory;" }) |prefix| if (mem.startsWith(u8, line, prefix)) return true;
    return false;
}

/// A split pair's memory window: within on memory.
pub fn memoryWithin(line: []const u8) bool {
    return mem.eql(u8, line, "VERDICT: within the bar") or mem.startsWith(u8, line, "VERDICT: within the bar on memory;");
}

pub fn parseWindowLog(run: *CostRun, text: []const u8) void {
    var n: usize = 1;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| : (n += 1) {
        const l = mem.trimEnd(u8, raw, "\r");
        if (mem.startsWith(u8, l, "== SECOND READ")) run.second_read_logged = true;
        if (mem.indexOf(u8, l, "WINDOW END ")) |at| {
            run.end = .{ .line_no = n, .line = l[at..] };
            run.exit = if (numberAfter(l, ": exit ")) |e| @intCast(@min(e, 255)) else null;
        }
    }
}

/// A near-bar section line: "  <workload>  <measure>: first read <a>, second read <b|none>: <CLEARED BY SECOND READ|...>".
/// The row is "<workload> <measure>", as an over row is named.
pub fn parseSecondLine(arena: Allocator, l: []const u8) Allocator.Error!?SecondRead {
    var it = mem.tokenizeAny(u8, l, " :");
    const workload = it.next() orelse return null;
    const measure = it.next() orelse return null;
    if (!mem.eql(u8, measure, "time") and !mem.eql(u8, measure, "instructions")) return null;
    const at = mem.indexOf(u8, l, "first read ") orelse return null;
    const first = numberAt(l[at + "first read ".len ..]) orelse return null;
    const sat = mem.indexOf(u8, l, ", second read ") orelse return null;
    const second = numberAt(l[sat + ", second read ".len ..]);
    return .{
        .row = try std.fmt.allocPrint(arena, "{s} {s}", .{ workload, measure }),
        .first = first,
        .second = second,
        .cleared = mem.indexOf(u8, l, ": CLEARED BY SECOND READ") != null and second != null,
        .line_no = 0,
    };
}

fn numberAt(t: []const u8) ?f64 {
    var end: usize = 0;
    while (end < t.len and (std.ascii.isDigit(t[end]) or t[end] == '.')) end += 1;
    if (end == 0) return null;
    return std.fmt.parseFloat(f64, t[0..end]) catch null;
}

/// perf_bench cost's report: the VERDICT line and the rows it did not clear.
pub fn parseCost(arena: Allocator, run: *CostRun, text: []const u8) !void {
    var over: std.ArrayList([]const u8) = .empty;
    var second: std.ArrayList(SecondRead) = .empty;
    const Sec = enum { none, time, memory, info, second };
    var sec: Sec = .none;
    var pending: ?[]const u8 = null;
    var n: usize = 1;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| : (n += 1) {
        const l = mem.trimEnd(u8, raw, "\r");
        if (mem.startsWith(u8, l, "TIME AND INSTRUCTIONS OVER THE BAR")) {
            sec = .time;
            continue;
        }
        if (mem.startsWith(u8, l, "TIME AND INSTRUCTIONS NEAR THE BAR, READ A SECOND TIME")) {
            sec = .second;
            continue;
        }
        if (mem.startsWith(u8, l, "MEMORY ABOVE THE BAR ON STEADY OR PEAK")) {
            sec = .memory;
            continue;
        }
        if (mem.startsWith(u8, l, "MEMORY ABOVE THE BAR ON THE DEFAULT PASS")) {
            sec = .info;
            continue;
        }
        if (mem.startsWith(u8, l, "VERDICT: ")) {
            run.verdict = .{ .line_no = n, .line = l };
            run.within = verdictWithin(l);
            sec = .none;
            continue;
        }
        if (l.len > 0 and l[0] != ' ') {
            sec = .none;
            continue;
        }
        switch (sec) {
            .time => if (mem.startsWith(u8, l, "  ") and !mem.startsWith(u8, l, "   ")) {
                var it = mem.tokenizeAny(u8, l, " :");
                const workload = it.next() orelse continue;
                const measure = it.next() orelse continue;
                if (mem.eql(u8, measure, "time") or mem.eql(u8, measure, "instructions"))
                    try over.append(arena, try std.fmt.allocPrint(arena, "{s} {s}", .{ workload, measure }));
            },
            .memory => {
                if (mem.startsWith(u8, l, "  ") and !mem.startsWith(u8, l, "   ")) {
                    // "  <workload>  memory pass, <steady|peak>: ..."
                    var it = mem.tokenizeAny(u8, l, " :,");
                    const workload = it.next() orelse continue;
                    _ = it.next(); // memory
                    _ = it.next(); // pass
                    const measure = it.next() orelse continue;
                    pending = try std.fmt.allocPrint(arena, "{s} {s}", .{ workload, measure });
                } else if (mem.indexOf(u8, l, "VERDICT: OVER THE BAR") != null) {
                    if (pending) |p| try over.append(arena, p);
                    pending = null;
                } else if (mem.indexOf(u8, l, "VERDICT: CLEARED") != null) pending = null;
            },
            .second => if (mem.startsWith(u8, l, "  ") and !mem.startsWith(u8, l, "   ")) {
                if (try parseSecondLine(arena, l)) |r| {
                    var row = r;
                    row.line_no = n;
                    try second.append(arena, row);
                }
            },
            .none, .info => {},
        }
    }
    run.over = over.items;
    run.second = second.items;
}

// ---------------------------------------------------------------------------
// Rulings.

pub const RulingKind = enum { @"wpt-loss", @"bug-gate", cost, @"cost-waived", @"ab-waived", exemption, @"build-difference", @"handle-baseline", @"handle-unsettled", @"worklist-removal", verify, @"evidence-stands", flaky, @"ab-base", @"cost-base", @"floor-moved", @"floor-removed", @"floor-retired", @"red-waived" };

pub const Ruling = struct {
    id: []const u8,
    kind: RulingKind,
    key: []const u8,
    line_no: usize,
    used: bool = false,
    /// A waiver's tree column (`waiverParts`): the tree it was ruled for.
    tree: ?[]const u8 = null,
};

/// A waiver line's key and its optional tree column (lane mgfix1, post-audit
/// 406), or null when the line is no waiver. A waiver waives a gate, not a
/// finding: `ab-waived` and `cost-waived` (any key: `*`, `only`, `memory`),
/// `bug-gate *` and `cost *`. Before the column such a line bound to nothing,
/// and drain1's batch 2 `ab-waived *` / `cost-waived *` (2026-12-12) stayed in
/// the evidence folder and passed batch 3, whose diff no ruling had read.
/// `<id>\t<kind>\t<key>\t<tree>` names the tree it was ruled for; a line
/// without it takes the commits main's ruling names (`waiverRuled`).
pub fn waiverParts(kind: RulingKind, key: []const u8) ?struct { key: []const u8, tree: ?[]const u8 } {
    const tab = mem.indexOfScalar(u8, key, '\t');
    const first = if (tab) |t| key[0..t] else key;
    const waiver = switch (kind) {
        // red-waived (lane mgred1): its key is main's reason, never `*`.
        .@"ab-waived", .@"cost-waived", .@"red-waived" => true,
        .@"bug-gate", .cost => mem.eql(u8, first, "*"),
        else => false,
    };
    if (!waiver) return null;
    return .{ .key = first, .tree = if (tab) |t| mem.trim(u8, key[t + 1 ..], " ") else null };
}

/// A commit as a person writes one: 7 to 40 hex digits.
fn isCommitText(t: []const u8) bool {
    if (t.len < 7 or t.len > 40) return false;
    for (t) |c| if (!std.ascii.isHex(c)) return false;
    return true;
}

pub fn parseRulings(arena: Allocator, text: []const u8, bad: *std.ArrayList([]const u8)) ![]Ruling {
    var out: std.ArrayList(Ruling) = .empty;
    var n: usize = 0;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        n += 1;
        const l = mem.trimEnd(u8, raw, "\r");
        if (mem.trim(u8, l, " \t").len == 0 or l[0] == '#') continue;
        var it = mem.splitScalar(u8, l, '\t');
        const id = it.next() orelse "";
        const kind_text = it.next() orelse "";
        const key = it.rest();
        const kind = std.meta.stringToEnum(RulingKind, kind_text) orelse {
            try bad.append(arena, try std.fmt.allocPrint(arena, "rulings.txt:{d}: unknown kind \"{s}\" (want <id>\\t<kind>\\t<key>)", .{ n, kind_text }));
            continue;
        };
        if (id.len == 0 or key.len == 0) {
            try bad.append(arena, try std.fmt.allocPrint(arena, "rulings.txt:{d}: an id and a key are required", .{n}));
            continue;
        }
        if (kind == .@"evidence-stands" and EvidenceStands.parse(key) == null) {
            try bad.append(arena, try std.fmt.allocPrint(arena, "rulings.txt:{d}: evidence-stands wants <id>\\tevidence-stands\\t<path>\\t<the evidence's tree>\\t<why main's change cannot affect it>[\\t<kinds: ab, native, smoke, cost-instructions, cost-memory, comma-separated>]", .{n}));
            continue;
        }
        if (kind == .@"ab-base" and AbBaseKey.parse(key) == null) {
            try bad.append(arena, try std.fmt.allocPrint(arena, "rulings.txt:{d}: ab-base wants <id>\\tab-base\\t<the A/B's tip>\\t<its base>\\t<why main's later non-docs paths are disjoint from the lane's diff and the A/B's list>", .{n}));
            continue;
        }
        if (kind == .@"cost-base" and AbBaseKey.parse(key) == null) {
            try bad.append(arena, try std.fmt.allocPrint(arena, "rulings.txt:{d}: cost-base wants <id>\\tcost-base\\t<the window's tip>\\t<its base>\\t<why the pair stands on that base>", .{n}));
            continue;
        }
        if (kind == .@"floor-moved" and (try FloorMoved.parse(arena, key)) == null) {
            try bad.append(arena, try std.fmt.allocPrint(arena, "rulings.txt:{d}: floor-moved wants <id>\\tfloor-moved\\t<suite>\\t<to suite>[,<to suite>...] (suite names as the launcher prints them, none the suite itself)", .{n}));
            continue;
        }
        if (kind == .@"floor-removed" and !FloorMoved.suiteName(key)) {
            try bad.append(arena, try std.fmt.allocPrint(arena, "rulings.txt:{d}: floor-removed wants <id>\\tfloor-removed\\t<suite> (the suite's name as the launcher prints it)", .{n}));
            continue;
        }
        if (kind == .@"floor-retired" and (try FloorRetired.parse(arena, key)) == null) {
            try bad.append(arena, try std.fmt.allocPrint(arena, "rulings.txt:{d}: floor-retired wants <id>\\tfloor-retired\\t<suite>\\t<file>[,<file>...] (the suite's name as the launcher prints it; each file repo-relative, named once)", .{n}));
            continue;
        }
        if (kind == .flaky and FlakyKey.parse(key) == null) {
            try bad.append(arena, try std.fmt.allocPrint(arena, "rulings.txt:{d}: flaky wants <id>\\tflaky\\t<suite>\\t<the test's name as FLAKY prints it>\\t#<the issue that owns the flake>\\t<the main commit it was seen at>", .{n}));
            continue;
        }
        if (kind == .@"red-waived") {
            const why = mem.trim(u8, (waiverParts(kind, key) orelse unreachable).key, " ");
            if (why.len == 0 or mem.eql(u8, why, "*")) {
                try bad.append(arena, try std.fmt.allocPrint(arena, "rulings.txt:{d}: red-waived wants <id>\\tred-waived\\t<why the change needs no red: a pure refactor, a performance-only change, coverage that already exists>\\t<the tree main ruled it for>", .{n}));
                continue;
            }
        }
        if (waiverParts(kind, key)) |w| {
            if (w.tree) |t| if (!isCommitText(t)) {
                try bad.append(arena, try std.fmt.allocPrint(arena, "rulings.txt:{d}: a waiver's tree column names a commit (7 to 40 hex digits): <id>\\t{t}\\t{s}\\t<the tree main ruled it for>", .{ n, kind, w.key }));
                continue;
            };
            try out.append(arena, .{ .id = id, .kind = kind, .key = w.key, .line_no = n, .tree = w.tree });
            continue;
        }
        try out.append(arena, .{ .id = id, .kind = kind, .key = key, .line_no = n });
    }
    return out.items;
}

/// An `evidence-stands` ruling's key (tools2 item 0, [ruling tools2-1]): a
/// file the lane changes that a merge of main changed again after the
/// evidence was taken, the tree that evidence is at, and why main's hunk
/// cannot affect it. Context.standing lets that one file stand for evidence
/// at that one tree, and never for a test file or a gate data file, which
/// need their own runs whoever changed them.
pub const EvidenceStands = struct {
    path: []const u8,
    tree: []const u8,
    reason: []const u8,
    /// The kinds of evidence it covers (GitHub #602): the optional column
    /// after the reason. Null: every kind, as before the column.
    kinds: ?EvidenceKinds = null,

    pub fn parse(key: []const u8) ?EvidenceStands {
        var it = mem.splitScalar(u8, key, '\t');
        const path = it.next() orelse return null;
        const tree = it.next() orelse return null;
        var rest = it.rest();
        var kinds: ?EvidenceKinds = null;
        if (mem.lastIndexOfScalar(u8, rest, '\t')) |t| {
            kinds = parseEvidenceKinds(rest[t + 1 ..]) orelse return null;
            rest = rest[0..t];
        }
        const reason = mem.trim(u8, rest, " ");
        if (path.len == 0 or tree.len == 0 or reason.len == 0) return null;
        return .{ .path = path, .tree = tree, .reason = reason, .kinds = kinds };
    }
};

/// The kinds of evidence an `evidence-stands` ruling may name (lane mgtool3,
/// GitHub #602): the A/B (with its bug-finding gate and WPT verify), the
/// native gates (`zig build test`, test-browser, the wpt-runner build,
/// test-verify, check-cross-links), the release smoke, and each half of a
/// cost pair - its instruction (or a Mac pair's time) verdict and its memory
/// pass. A refactor on a per-call path may leave the A/B and the memory
/// window standing but not the instruction pair ([ruling clk574-10]).
pub const EvidenceKind = enum { ab, native, smoke, @"cost-instructions", @"cost-memory" };
pub const EvidenceKinds = std.EnumSet(EvidenceKind);

/// A kinds column: kinds by name, comma-separated, at least one; null when a
/// name is no kind.
pub fn parseEvidenceKinds(text: []const u8) ?EvidenceKinds {
    var set: EvidenceKinds = .empty;
    var it = mem.splitScalar(u8, text, ',');
    while (it.next()) |raw| {
        const name = mem.trim(u8, raw, " ");
        set.insert(std.meta.stringToEnum(EvidenceKind, name) orelse return null);
    }
    if (set.count() == 0) return null;
    return set;
}

/// A set of kinds as a person reads it: `ab, cost-memory`.
fn kindsText(arena: Allocator, set: EvidenceKinds) ![]const u8 {
    var names: std.ArrayList([]const u8) = .empty;
    var copy = set;
    var it = copy.iterator();
    while (it.next()) |k| try names.append(arena, @tagName(k));
    return mem.join(arena, ", ", names.items);
}

/// The kind a native gate's run is.
fn nativeEvidenceKind(kind: NativeKind) EvidenceKind {
    return if (kind == .smoke) .smoke else .native;
}

/// An `ab-base` ruling's key ([ruling abfast1-8]): an A/B whose base is not
/// its tip's merge base with main stands when main rules that main's later
/// non-docs paths are disjoint from the lane's diff and from the A/B's list -
/// `<the A/B's tip>\t<its base>\t<why>`, each commit as the A/B's header
/// names it (any abbreviation of at least 7 digits).
pub const AbBaseKey = struct {
    tip: []const u8,
    base: []const u8,
    reason: []const u8,

    pub fn parse(key: []const u8) ?AbBaseKey {
        var it = mem.splitScalar(u8, key, '\t');
        const tip = mem.trim(u8, it.next() orelse return null, " ");
        const base = mem.trim(u8, it.next() orelse return null, " ");
        const reason = mem.trim(u8, it.rest(), " ");
        if (tip.len < 7 or base.len < 7 or reason.len == 0) return null;
        return .{ .tip = tip, .base = base, .reason = reason };
    }

    /// Whether the key names this A/B: its tip and its base, each by a
    /// common prefix of at least 7 digits.
    pub fn names(k: AbBaseKey, run: AbRun) bool {
        return sameCommitPrefix(k.tip, run.compare.tip) and sameCommitPrefix(k.base, run.compare.base);
    }
};

/// Two abbreviations of one commit: hex, at least 7 digits each, and the
/// shorter a prefix of the longer.
fn sameCommitPrefix(a: []const u8, b: []const u8) bool {
    if (a.len < 7 or b.len < 7) return false;
    for (a) |c| if (!std.ascii.isHex(c)) return false;
    for (b) |c| if (!std.ascii.isHex(c)) return false;
    const n = @min(a.len, b.len);
    return mem.eql(u8, a[0..n], b[0..n]);
}

/// Main's `ab-base` ruling for this A/B, with its held-files line, or null.
fn abBaseRuling(rulings: []Ruling, held: []const u8, run: AbRun) ?*Ruling {
    for (rulings) |*r| {
        if (r.kind != .@"ab-base") continue;
        const k = AbBaseKey.parse(r.key) orelse continue;
        if (!k.names(run)) continue;
        var buf: [256]u8 = undefined;
        if (rulingSource(held, r.id, &buf) == null) continue;
        return r;
    }
    return null;
}

/// Main's `cost-base` ruling for a cost pair whose base is not the merge
/// base of its window's tip (lane costbase1, [ruling costbase1-1]), with its
/// held-files line, or null. The key has an `ab-base` key's shape - `<the
/// window's tip>\t<its base>\t<why the pair stands on that base>` - and is a
/// kind of its own: a `cost-waived` ruling says no pair was needed, a
/// `cost-base` ruling that this pair stands on another base.
pub fn costBaseRuling(rulings: []Ruling, held: []const u8, tip: []const u8, base: []const u8) ?*Ruling {
    for (rulings) |*r| {
        if (r.kind != .@"cost-base") continue;
        const k = AbBaseKey.parse(r.key) orelse continue;
        if (!sameCommitPrefix(k.tip, tip) or !sameCommitPrefix(k.base, base)) continue;
        var buf: [256]u8 = undefined;
        if (rulingSource(held, r.id, &buf) == null) continue;
        return r;
    }
    return null;
}

/// The cost-base check's cut-over ([ruling costbase1-2]): the US Eastern
/// minute (YYYYMMDDHHMM, 24-hour) at which the merge_gate that holds a cost
/// pair's base to its window tip's merge base was installed. A window whose
/// own WINDOW END line is stamped before it is read as it was before the
/// check; from it on, every window is checked. Recorded in docs/performance.md
/// ("The cost base of the day").
pub const cost_base_check_from: u64 = 202612101200;

/// A window.log `WINDOW END <h:mm> <AM|PM> ET <YYYY-MM-DD> ...` line's stamp,
/// as `cost_base_check_from` writes one, or null when the line carries no
/// such time (perf_bench window's `easternTime` with the date).
pub fn windowEndStamp(line: []const u8) ?u64 {
    const at = mem.indexOf(u8, line, "WINDOW END ") orelse return null;
    var it = mem.tokenizeScalar(u8, line[at + "WINDOW END ".len ..], ' ');
    const hm = it.next() orelse return null;
    const half = it.next() orelse return null;
    const zone = it.next() orelse return null;
    const date = it.next() orelse return null;
    if (!mem.eql(u8, zone, "ET")) return null;
    const colon = mem.indexOfScalar(u8, hm, ':') orelse return null;
    const h = std.fmt.parseInt(u64, hm[0..colon], 10) catch return null;
    const m = std.fmt.parseInt(u64, hm[colon + 1 ..], 10) catch return null;
    if (h < 1 or h > 12 or m > 59 or hm.len - colon - 1 != 2) return null;
    const h24 = if (mem.eql(u8, half, "AM")) h % 12 else if (mem.eql(u8, half, "PM")) h % 12 + 12 else return null;
    if (date.len != 10 or date[4] != '-' or date[7] != '-') return null;
    const y = std.fmt.parseInt(u64, date[0..4], 10) catch return null;
    const mo = std.fmt.parseInt(u64, date[5..7], 10) catch return null;
    const d = std.fmt.parseInt(u64, date[8..10], 10) catch return null;
    if (mo < 1 or mo > 12 or d < 1 or d > 31) return null;
    return ((y * 100 + mo) * 100 + d) * 10000 + h24 * 100 + m;
}

/// The held-files line that announced `base` as a cost base of the day
/// (tmp/remote/costbase.sh writes "cost base of the day <sha10> ..." through
/// the window queue's events), the latest such line, or null. Only the
/// report's wording reads it - no verdict depends on it - so any held-files
/// line that names the base this way counts.
pub fn costBaseOfTheDay(held: []const u8, base: []const u8) ?[]const u8 {
    const marker = "cost base of the day ";
    var found: ?[]const u8 = null;
    var lines = mem.splitScalar(u8, held, '\n');
    while (lines.next()) |raw| {
        const l = mem.trimEnd(u8, raw, "\r");
        var from: usize = 0;
        while (mem.indexOfPos(u8, l, from, marker)) |at| {
            const start = at + marker.len;
            var end = start;
            while (end < l.len and std.ascii.isHex(l[end])) end += 1;
            if (sameCommitPrefix(l[start..end], base)) {
                found = l;
                break;
            }
            from = start;
        }
    }
    return found;
}

/// A `floor-moved` ruling's key (queue 379): a suite whose tests moved into
/// other suites - `<suite>\t<to suite>[,<to suite>...]`, each a suite name as
/// the launcher prints it, none the suite itself. The per-suite floor then
/// holds the run to the reference's count across the suite and the suites it
/// names, not to the suite alone (`floorProblem`).
pub const FloorMoved = struct {
    from: []const u8,
    to: []const []const u8,

    pub fn parse(arena: Allocator, key: []const u8) Allocator.Error!?FloorMoved {
        var it = mem.splitScalar(u8, key, '\t');
        const from = mem.trim(u8, it.next() orelse return null, " ");
        const list = mem.trim(u8, it.next() orelse return null, " ");
        if (it.next() != null or !suiteName(from) or list.len == 0) return null;
        var to: std.ArrayList([]const u8) = .empty;
        var names = mem.splitScalar(u8, list, ',');
        while (names.next()) |raw| {
            const n = mem.trim(u8, raw, " ");
            if (!suiteName(n) or mem.eql(u8, n, from)) return null;
            try to.append(arena, n);
        }
        return .{ .from = from, .to = to.items };
    }

    fn suiteName(n: []const u8) bool {
        return n.len > 0 and mem.indexOfAny(u8, n, " \t,") == null;
    }
};

/// Main's `floor-moved` ruling for `suite`, with its held-files line, or null.
fn floorMovedRuling(arena: Allocator, rulings: []Ruling, held: []const u8, suite: []const u8) !?struct { ruling: *Ruling, key: FloorMoved } {
    for (rulings) |*r| {
        if (r.kind != .@"floor-moved") continue;
        const k = (try FloorMoved.parse(arena, r.key)) orelse continue;
        if (!mem.eql(u8, k.from, suite)) continue;
        var buf: [256]u8 = undefined;
        if (rulingSource(held, r.id, &buf) == null) continue;
        return .{ .ruling = r, .key = k };
    }
    return null;
}

/// A `floor-retired` ruling's key (lane mgfix2, after rename3, 2026-12-16): a
/// suite that lost tests because the branch deleted source files that held
/// them - `<suite>\t<file>[,<file>...]`, each file repo-relative.
/// `floor-moved` needs a suite the tests moved to, and `floor-removed` refuses
/// a suite the build still names; rename3 deleted four src/platform files
/// with 26 test blocks, the src-platform suite ran 13 tests against a
/// reference of 39, and main merged it by hand ([ruling rename3-8]). The
/// per-suite floor (`floorProblem`) lowers the reference by the test blocks
/// those files had at the run's merge base (`Context.retiredBlocks`).
pub const FloorRetired = struct {
    suite: []const u8,
    files: []const []const u8,

    pub fn parse(arena: Allocator, key: []const u8) Allocator.Error!?FloorRetired {
        var it = mem.splitScalar(u8, key, '\t');
        const suite = mem.trim(u8, it.next() orelse return null, " ");
        const list = mem.trim(u8, it.next() orelse return null, " ");
        if (it.next() != null or !FloorMoved.suiteName(suite) or list.len == 0) return null;
        var files: std.ArrayList([]const u8) = .empty;
        var names = mem.splitScalar(u8, list, ',');
        while (names.next()) |raw| {
            const f = mem.trim(u8, raw, " ");
            if (!repoRelative(f)) return null;
            // A file named twice would count its test blocks twice.
            for (files.items) |seen| if (mem.eql(u8, seen, f)) return null;
            try files.append(arena, f);
        }
        return .{ .suite = suite, .files = files.items };
    }

    /// A path git can name in a tree: no leading `/`, no empty, `.` or `..`
    /// component, no whitespace.
    fn repoRelative(p: []const u8) bool {
        if (p.len == 0 or mem.indexOfAny(u8, p, " \t\r\n\\") != null) return false;
        var parts = mem.splitScalar(u8, p, '/');
        while (parts.next()) |c| if (c.len == 0 or mem.eql(u8, c, ".") or mem.eql(u8, c, "..")) return false;
        return true;
    }
};

/// Where a suite's tests come from, by its name (mgfix2-1): `tests-<dir>` is
/// built from tests/<dir>/'s `*_test.zig` files, `src-<x>` from the `.zig`
/// files under src/<x>/ (its tests are inline). A suite the build groups
/// with others may hold more files than its own directory: counting only
/// that directory lowers the reference less, never more. Any other name
/// (wpt_runner-<stem>, tools-<x>, a joined suite) has no derivable files.
pub fn suiteDir(arena: Allocator, suite: []const u8) ?struct { prefix: []const u8, only_test_files: bool } {
    const kinds = [_]struct { name: []const u8, root: []const u8, only_test_files: bool }{
        .{ .name = "tests-", .root = "tests/", .only_test_files = true },
        .{ .name = "src-", .root = "src/", .only_test_files = false },
    };
    for (kinds) |k| {
        if (!mem.startsWith(u8, suite, k.name)) continue;
        const dir = suite[k.name.len..];
        if (dir.len == 0 or mem.indexOfAny(u8, dir, "/-. ") != null) return null;
        return .{ .prefix = std.fmt.allocPrint(arena, "{s}{s}/", .{ k.root, dir }) catch return null, .only_test_files = k.only_test_files };
    }
    return null;
}

/// The top-level test blocks of a Zig file: lines that start (at column 0)
/// with `test "`. A count, not a parse (lane mgfix2): an indented `test "`
/// (inside a struct), a comment or a `test name {` is not one.
pub fn countTestBlocks(text: []const u8) u64 {
    var n: u64 = 0;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |l| {
        if (mem.startsWith(u8, l, "test \"")) n += 1;
    }
    return n;
}

/// Main's `floor-retired` ruling for `suite`, with its held-files line, or null.
fn floorRetiredRuling(arena: Allocator, rulings: []Ruling, held: []const u8, suite: []const u8) !?struct { ruling: *Ruling, key: FloorRetired } {
    for (rulings) |*r| {
        if (r.kind != .@"floor-retired") continue;
        const k = (try FloorRetired.parse(arena, r.key)) orelse continue;
        if (!mem.eql(u8, k.suite, suite)) continue;
        var buf: [256]u8 = undefined;
        if (rulingSource(held, r.id, &buf) == null) continue;
        return .{ .ruling = r, .key = k };
    }
    return null;
}

/// The files a Markdown path under src/ could be read from (lane mgfix2):
/// every `@embedFile("<path>")` of `text` - the text of `file`, a repo-relative
/// path - resolved against `file`'s directory, as repo-relative paths. A path
/// that climbs out of the repository is dropped, and so is a line comment.
pub fn embedFileTargets(arena: Allocator, file: []const u8, text: []const u8) ![]const []const u8 {
    const dir = if (mem.lastIndexOfScalar(u8, file, '/')) |i| file[0..i] else "";
    const marker = "@embedFile(\"";
    var out: std.ArrayList([]const u8) = .empty;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (mem.startsWith(u8, line, "//")) continue;
        var rest = line;
        while (mem.indexOf(u8, rest, marker)) |at| {
            const after = rest[at + marker.len ..];
            const end = mem.indexOfScalar(u8, after, '"') orelse break;
            rest = after[end + 1 ..];
            var parts: std.ArrayList([]const u8) = .empty;
            var ok = true;
            for ([_][]const u8{ dir, after[0..end] }) |piece| {
                var segs = mem.splitScalar(u8, piece, '/');
                while (segs.next()) |seg| {
                    if (seg.len == 0 or mem.eql(u8, seg, ".")) continue;
                    if (mem.eql(u8, seg, "..")) {
                        if (parts.items.len == 0) ok = false else _ = parts.pop();
                        continue;
                    }
                    try parts.append(arena, seg);
                }
            }
            if (ok and parts.items.len > 0) try out.append(arena, try mem.join(arena, "/", parts.items));
        }
    }
    return out.items;
}

/// Main's `floor-removed` ruling for `suite` (lane mgfix1, post-audit 407),
/// with its held-files line, or null. Its key is the suite alone: a suite
/// the branch deletes from the build with its tool (drain1's
/// tools-scope_leak_baseline, #409), which `floor-moved` cannot record.
fn floorRemovedRuling(rulings: []Ruling, held: []const u8, suite: []const u8) ?*Ruling {
    for (rulings) |*r| {
        if (r.kind != .@"floor-removed" or !mem.eql(u8, r.key, suite)) continue;
        var buf: [256]u8 = undefined;
        if (rulingSource(held, r.id, &buf) == null) continue;
        return r;
    }
    return null;
}

/// A `flaky` ruling's key (GitHub #210): a known launcher FLAKY in a native
/// test run, owned by an open issue -
/// `<suite>\t<test name>\t#<issue>\t<main commit>`: the suite and the test's
/// exact name as the launcher prints them, the issue that owns the flake,
/// and a commit of main's at which the flake was seen.
pub const FlakyKey = struct {
    suite: []const u8,
    name: []const u8,
    issue: u32,
    commit: []const u8,

    pub fn parse(key: []const u8) ?FlakyKey {
        var it = mem.splitScalar(u8, key, '\t');
        const suite = it.next() orelse return null;
        const name = it.next() orelse return null;
        const issue_text = it.next() orelse return null;
        const commit = mem.trim(u8, it.next() orelse return null, " ");
        if (it.next() != null) return null;
        if (suite.len == 0 or mem.indexOfScalar(u8, suite, ' ') != null or name.len == 0) return null;
        const digits = if (mem.startsWith(u8, issue_text, "#")) issue_text[1..] else issue_text;
        const issue = std.fmt.parseInt(u32, digits, 10) catch return null;
        if (issue == 0) return null;
        if (commit.len < 7 or commit.len > 40) return null;
        for (commit) |c| if (!std.ascii.isHex(c)) return null;
        return .{ .suite = suite, .name = name, .issue = issue, .commit = commit };
    }
};

/// The files of a test (GitHub #210): every path of `tree` whose name is
/// the file part of the test's name - Zig names a test `<module path>.test.
/// <its description>`, and the last part of the module path is its file's
/// name (`cdpt2_target_lifecycle_test.test.G7: ...` is a test of
/// cdpt2_target_lifecycle_test.zig; `dom.node.test.x` one of a node.zig).
/// Every file of that name counts, wherever it is: a branch that changes
/// any of them may have made the flake. None when the name has no file part
/// (a root module's `test.x`) or no such file exists.
pub fn testFiles(arena: Allocator, name: []const u8, tree: []const []const u8) ![]const []const u8 {
    const at = mem.indexOf(u8, name, ".test.") orelse return &.{};
    const module_path = name[0..at];
    const stem = module_path[if (mem.lastIndexOfScalar(u8, module_path, '.')) |dot| dot + 1 else 0..];
    if (stem.len == 0) return &.{};
    var out: std.ArrayList([]const u8) = .empty;
    for (tree) |p| {
        const base = std.fs.path.basename(p);
        if (base.len == stem.len + ".zig".len and mem.startsWith(u8, base, stem) and mem.endsWith(u8, base, ".zig")) try out.append(arena, p);
    }
    return out.items;
}

/// What a Build Summary line counts as failed: its failed steps and failed
/// tests (GitHub #210). Null when it counts anything else - a crashed or a
/// timed-out test is never a flake's - or cannot be read. The shape is
/// Zig 0.17's (lib/compiler/Maker.zig): `N/M steps succeeded (S skipped, F
/// failed); P/T tests passed (S skipped, F failed, C crashed, O timed out)`.
pub const SummaryFailures = struct { steps: u32 = 0, tests: u32 = 0 };

pub fn summaryFailures(line: []const u8) ?SummaryFailures {
    const prefix = "Build Summary: ";
    if (!mem.startsWith(u8, line, prefix)) return null;
    var out: SummaryFailures = .{};
    var parts = mem.splitSequence(u8, line[prefix.len..], "; ");
    while (parts.next()) |part| {
        const is_steps = mem.indexOf(u8, part, " steps succeeded") != null;
        const is_tests = mem.indexOf(u8, part, " tests passed") != null;
        if (is_steps == is_tests) return null;
        const open = mem.indexOfScalar(u8, part, '(') orelse continue;
        if (!mem.endsWith(u8, part, ")")) return null;
        var items = mem.splitSequence(u8, part[open + 1 .. part.len - 1], ", ");
        while (items.next()) |item| {
            const sp = mem.indexOfScalar(u8, item, ' ') orelse return null;
            const n = std.fmt.parseInt(u32, item[0..sp], 10) catch return null;
            const word = item[sp + 1 ..];
            if (mem.eql(u8, word, "skipped")) continue;
            if (!mem.eql(u8, word, "failed")) return null;
            if (is_steps) out.steps += n else out.tests += n;
        }
    }
    return out;
}

/// The tests a test step's section shows FLAKY, when those verdicts are all
/// its failures (GitHub #210): every `error: '<name>' failed:` line is
/// followed by the launcher's `FLAKY <name> (...)` verdict; every batch
/// line counts no FAIL, ORDER-DEPENDENT, NOT-RUN or LAUNCHER-ERROR, and
/// each suite's FLAKY count is the number of verdicts under it; the Build
/// Summary's failed tests are those verdicts and its failed steps their
/// suites, with nothing crashed or timed out. Null otherwise - and when
/// nothing in it is FLAKY - so every other failure stays a problem.
pub fn flakyVerdicts(arena: Allocator, file: []const u8, sec: Section) !?[]const Flaky {
    const counted = summaryFailures(sec.summary.line) orelse return null;
    const SuiteFlaky = struct { name: []const u8, counted: u64, seen: u64 = 0 };
    var suites: std.ArrayList(SuiteFlaky) = .empty;
    var list: std.ArrayList(Flaky) = .empty;
    var current: ?[]const u8 = null;
    var n = sec.first_line;
    var lines = mem.splitScalar(u8, sec.text, '\n');
    while (lines.next()) |raw| : (n += 1) {
        const l = mem.trimEnd(u8, raw, "\r");
        if (mem.startsWith(u8, l, "test_launcher: ")) {
            const rest = l["test_launcher: ".len..];
            const colon = mem.indexOf(u8, rest, ": seed ") orelse continue;
            const batch = mem.indexOf(u8, rest, ", batch ") orelse continue;
            const name = rest[0..colon];
            const counts = rest[batch..];
            for ([_][]const u8{ " FAIL ", " NOT-RUN ", " LAUNCHER-ERROR " }) |key| {
                if ((numberAfter(counts, key) orelse 0) != 0) return null;
            }
            // A FLAKY and an ORDER-DEPENDENT (GitHub #446: first run fail,
            // alone pass pass, after the tests before it fail) are both a
            // test that passes alone; a keyed ruling clears either.
            const k = (numberAfter(counts, " FLAKY ") orelse 0) + (numberAfter(counts, " ORDER-DEPENDENT ") orelse 0);
            current = name;
            if (k == 0) continue;
            const seen = for (suites.items) |*s| {
                if (mem.eql(u8, s.name, name)) break s;
            } else null;
            if (seen) |s| s.counted += k else try suites.append(arena, .{ .name = name, .counted = k });
            continue;
        }
        if (!mem.startsWith(u8, l, "error:")) continue;
        const head = "error: '";
        const tail = "' failed:";
        if (!mem.startsWith(u8, l, head) or !mem.endsWith(u8, l, tail) or l.len < head.len + tail.len) return null;
        const name = l[head.len .. l.len - tail.len];
        const verdict_raw = lines.next() orelse return null;
        n += 1;
        const verdict = mem.trim(u8, mem.trimEnd(u8, verdict_raw, "\r"), " \t");
        const kind: FlakyKind = if (mem.startsWith(u8, verdict, "FLAKY ")) .flaky else if (mem.startsWith(u8, verdict, "ORDER-DEPENDENT ")) .order_dependent else return null;
        const after = verdict[kind.word().len + 1 ..];
        if (!mem.startsWith(u8, after, name)) return null;
        const rest = after[name.len..];
        if (rest.len != 0 and !mem.startsWith(u8, rest, " (")) return null;
        const suite = current orelse return null;
        const owner = for (suites.items) |*s| {
            if (mem.eql(u8, s.name, suite)) break s;
        } else return null;
        owner.seen += 1;
        try list.append(arena, .{ .suite = suite, .name = name, .kind = kind, .shown = try shownLine(arena, file, .{ .line_no = n, .line = verdict }) });
    }
    if (list.items.len == 0) return null;
    for (suites.items) |s| if (s.seen != s.counted) return null;
    if (counted.tests != list.items.len or counted.steps != suites.items.len) return null;
    return list.items;
}

/// A GitHub issue's state, behind a seam the tests replace (GitHub #210):
/// a `flaky` ruling counts only while the issue that owns the flake is open.
pub const IssueState = enum { open, closed };

pub const Issues = struct {
    ctx: *anyopaque,
    /// The issue's state, or null when it cannot be read.
    stateFn: *const fn (ctx: *anyopaque, arena: Allocator, number: u32) anyerror!?IssueState,

    pub fn state(i: Issues, arena: Allocator, number: u32) !?IssueState {
        return i.stateFn(i.ctx, arena, number);
    }
};

/// The held-files line that makes `id` a ruling: from main (` main:`) or the
/// user (`USER RULING`), carrying `[ruling <id>]` - the NEWEST such line
/// (held-files is appended to in time order). Two lanes that reuse a name
/// reuse its ids: drain1's batch 4 `drain1-9` (2026-12-12) was matched to a
/// 12-09 drain1 lane's `drain1-9`, the first line with the id (lane mgfix1).
pub fn rulingSource(held: []const u8, id: []const u8, buf: []u8) ?[]const u8 {
    const token = std.fmt.bufPrint(buf, "[ruling {s}]", .{id}) catch return null;
    var found: ?[]const u8 = null;
    var lines = mem.splitScalar(u8, held, '\n');
    while (lines.next()) |l| {
        if (mem.indexOf(u8, l, token) == null) continue;
        if (isRulingLine(l)) found = l;
    }
    return found;
}

/// A held-files line a ruling may come from: main's or the user's.
fn isRulingLine(l: []const u8) bool {
    return mem.indexOf(u8, l, " main:") != null or mem.indexOf(u8, l, "USER RULING") != null;
}

/// Whether `key` (from a finding) and `ruled_key` (from rulings.txt) name the
/// same thing. wpt_ab cuts a subtest name at 160 bytes: a cut name matches a
/// ruling key that begins with it.
pub fn keysMatch(key: []const u8, ruled_key: []const u8) bool {
    if (mem.eql(u8, key, ruled_key)) return true;
    if (mem.indexOf(u8, key, " :: ")) |sep| {
        if (key.len - sep - 4 == 160 and mem.startsWith(u8, ruled_key, key)) return true;
    }
    return false;
}

// ---------------------------------------------------------------------------
// Ruled files: what the branch adds to the lists that need a ruling.

/// `[path]` blocks of tools/wpt_gate_exemptions.txt: path -> block text.
pub fn exemptionBlocks(arena: Allocator, text: []const u8) !std.StringArrayHashMapUnmanaged([]const u8) {
    var map: std.StringArrayHashMapUnmanaged([]const u8) = .empty;
    var current: ?[]const u8 = null;
    var block: std.ArrayList(u8) = .empty;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const l = mem.trimEnd(u8, raw, "\r");
        if (l.len > 0 and l[0] == '#') continue;
        if (l.len > 2 and l[0] == '[' and l[l.len - 1] == ']') {
            if (current) |c| try map.put(arena, c, try block.toOwnedSlice(arena));
            current = l[1 .. l.len - 1];
            continue;
        }
        if (current != null and mem.trim(u8, l, " \t").len > 0) {
            try block.appendSlice(arena, mem.trim(u8, l, " \t"));
            try block.append(arena, '\n');
        }
    }
    if (current) |c| try map.put(arena, c, try block.toOwnedSlice(arena));
    return map;
}

/// A TAB-separated list's lines keyed by their first `key_fields` fields.
pub fn keyedLines(arena: Allocator, text: []const u8, key_fields: usize) !std.StringArrayHashMapUnmanaged([]const u8) {
    var map: std.StringArrayHashMapUnmanaged([]const u8) = .empty;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const l = mem.trimEnd(u8, raw, "\r");
        if (l.len == 0 or l[0] == '#') continue;
        var end: usize = 0;
        var fields: usize = 0;
        while (fields < key_fields) : (fields += 1) {
            const tab = mem.indexOfScalarPos(u8, l, end, '\t') orelse l.len;
            end = if (fields + 1 < key_fields) @min(tab + 1, l.len) else tab;
        }
        try map.put(arena, l[0..end], l);
    }
    return map;
}

/// Whether a handle-baseline line raises a cap: either of its two counts
/// above the old line's.
pub fn capRaised(old: []const u8, new: []const u8) bool {
    var a = mem.splitScalar(u8, old, '\t');
    var b = mem.splitScalar(u8, new, '\t');
    _ = a.next();
    _ = b.next();
    var i: usize = 0;
    while (i < 2) : (i += 1) {
        const x = std.fmt.parseInt(i64, a.next() orelse "0", 10) catch 0;
        const y = std.fmt.parseInt(i64, b.next() orelse "0", 10) catch 0;
        if (y > x) return true;
    }
    return false;
}

// ---------------------------------------------------------------------------
// The check.

pub const Options = struct {
    lane: []const u8,
    tip: []const u8,
    evidence: []const u8,
    held: []const u8,
    main_ref: []const u8 = "main",
    hot_paths: ?[]const u8 = null,
    /// `--cost-rows=<file>`, `--memory-paths=<file>`: the cost policy from
    /// these files instead of the merge base's (lane costfast1).
    cost_rows: ?[]const u8 = null,
    memory_paths: ?[]const u8 = null,
    /// `--cost-plan`: print what the tip's cost window must run, and stop.
    cost_plan: bool = false,
    /// `--ab-plan`: print the wpt_ab list options the tip's A/B must run
    /// with, and stop (lane abfast1); `--ab-dirs=<file>`: the A/B map from
    /// this file instead of the merge base's.
    ab_plan: bool = false,
    ab_dirs: ?[]const u8 = null,
    /// `--verify-plan`: print the files test-verify must name and the OSes
    /// its ThreadSanitizer run needs, and stop (lane gate2);
    /// `--macos-paths=<file>`: the macOS list from this file instead of the
    /// merge base's.
    verify_plan: bool = false,
    macos_paths: ?[]const u8 = null,
    /// `--red-paths=<file>`: the red policy from this file instead of the
    /// merge base's (lane mgred1).
    red_paths: ?[]const u8 = null,
    /// `--check-message=<file>`: check a drafted merge message's release-note
    /// trailers and stop (lane notes2).
    check_message: ?[]const u8 = null,
    /// Where the other lanes' evidence directories are (`<root>/<lane>/
    /// evidence/`): the per-suite floor's references (queue 284). Default:
    /// the main checkout's wpt-results/lanes.
    floor_root: ?[]const u8 = null,
    /// Where a `flaky` ruling's issue state is read (GitHub #210); null: it
    /// cannot be, and every `flaky` ruling is refused.
    issues: ?Issues = null,
    /// How a Linux instruction verdict is read (`linux_verdicts`).
    linux_verdicts: LinuxVerdicts = linux_verdicts,
};

/// How merge_gate reads a Linux instruction verdict (`perf_bench window
/// --verdict=instructions`, lane linperf1; the user's approval of 2026-12-10
/// 8:26 PM ET): through the shadow week (every lane pair run on chat3 as
/// before AND as a Linux job) it was `shadow` - each such window was noted and
/// never read as the pair. It is `accepted` since 2026-12-13 ([ruling
/// shadow2-2]; 12 agreeing pairs and the positive pair load119 358232feb,
/// `perf_bench shadow`): the Linux window is the pair for time and
/// instructions, and a memory-relevant diff takes its memory pass from a Mac
/// window of the same tip and base (the split pair).
pub const LinuxVerdicts = enum { shadow, accepted };
pub const linux_verdicts: LinuxVerdicts = .accepted;

/// What a run of the check found, in the order it prints.
pub const Report = struct {
    arena: Allocator,
    lines: std.ArrayList([]const u8) = .empty,
    problems: u32 = 0,
    quoted: std.ArrayList([]const u8) = .empty,

    pub fn ok(r: *Report, comptime fmt: []const u8, args: anytype) !void {
        try r.lines.append(r.arena, try std.fmt.allocPrint(r.arena, "OK " ++ fmt, args));
    }
    pub fn missing(r: *Report, comptime fmt: []const u8, args: anytype) !void {
        r.problems += 1;
        try r.lines.append(r.arena, try std.fmt.allocPrint(r.arena, "MISSING " ++ fmt, args));
    }
    pub fn refused(r: *Report, comptime fmt: []const u8, args: anytype) !void {
        r.problems += 1;
        try r.lines.append(r.arena, try std.fmt.allocPrint(r.arena, "REFUSED " ++ fmt, args));
    }
    pub fn note(r: *Report, comptime fmt: []const u8, args: anytype) !void {
        try r.lines.append(r.arena, try std.fmt.allocPrint(r.arena, "NOTE " ++ fmt, args));
    }
    pub fn quote(r: *Report, line: []const u8) !void {
        try r.quoted.append(r.arena, line);
    }
};

/// The evidence directory, read.
pub const Evidence = struct {
    items: []const Item = &.{},
    abs: []const AbRun = &.{},
    costs: []const CostRun = &.{},
    rulings: []Ruling = &.{},
    ignored: []const []const u8 = &.{},
    bad_rulings: []const []const u8 = &.{},
    /// Other lanes' passing `zig build test -Dlaunch-seed=random` runs
    /// (`floorItems`): the per-suite floor's references (queue 284).
    floor: []const Item = &.{},
    /// The merge trains the lane is in: each `train.txt` (lane gate2).
    trains: []const TrainFile = &.{},
    /// What each crane-remote log shows of tests by name (`testRun`): the
    /// reds and the greens (lane mgred1).
    runs: []const TestRun = &.{},
};

/// The passing whole-suite test runs among `files` (other lanes' evidence):
/// the candidates for the per-suite floor's reference.
pub fn floorItems(arena: Allocator, files: []const EvidenceFile) ![]const Item {
    var out: std.ArrayList(Item) = .empty;
    for (files) |f| {
        const log = parseRemoteLog(f.text) orelse continue;
        for (try nativeItems(arena, f.path, log)) |it| {
            // A run with a FLAKY is no reference, ruled or not (#210).
            if (it.kind == .test_all and it.problem == null and it.flaky.len == 0 and it.suites.len > 0) try out.append(arena, it);
        }
    }
    return out.items;
}

/// A file of the evidence directory: its path there and its text.
pub const EvidenceFile = struct { path: []const u8, text: []const u8 };

/// The evidence from its files (the directory walk, or a test's list).
pub fn readEvidence(arena: Allocator, files: []const EvidenceFile) !Evidence {
    var items: std.ArrayList(Item) = .empty;
    var abs: std.ArrayList(AbRun) = .empty;
    // A window log that printed an A/B goes after the A/B out directories:
    // the out holds what the log only names (the verify tally).
    var window_abs: std.ArrayList(AbRun) = .empty;
    var costs: std.ArrayList(CostRun) = .empty;
    var ignored: std.ArrayList([]const u8) = .empty;
    var bad: std.ArrayList([]const u8) = .empty;
    var rulings: []Ruling = &.{};
    var trains: std.ArrayList(TrainFile) = .empty;
    var runs: std.ArrayList(TestRun) = .empty;
    var dirs: std.StringArrayHashMapUnmanaged(void) = .empty;
    const text_of = struct {
        fn f(list: []const EvidenceFile, path: []const u8) ?[]const u8 {
            for (list) |e| if (mem.eql(u8, e.path, path)) return e.text;
            return null;
        }
    }.f;
    // Directories that are an A/B's or a cost window's out.
    for (files) |f| {
        const base = std.fs.path.basename(f.path);
        if (mem.eql(u8, base, "ab.log") or mem.eql(u8, base, "cost-tip-vs-base.txt"))
            try dirs.put(arena, std.fs.path.dirname(f.path) orelse ".", {});
    }
    for (files) |f| {
        const base = std.fs.path.basename(f.path);
        const dir = std.fs.path.dirname(f.path) orelse ".";
        if (mem.eql(u8, f.path, "rulings.txt")) {
            rulings = try parseRulings(arena, f.text, &bad);
            continue;
        }
        if (mem.eql(u8, base, "train.txt")) {
            try trains.append(arena, .{ .path = f.path, .parsed = try parseTrain(arena, f.text) });
            continue;
        }
        if (dirs.contains(dir)) {
            const j = (struct {
                fn p(a: Allocator, d: []const u8, name: []const u8) ![]const u8 {
                    return if (mem.eql(u8, d, ".")) name else std.fs.path.join(a, &.{ d, name });
                }
            }).p;
            if (mem.eql(u8, base, "ab.log")) {
                var run: AbRun = .{ .file = f.path };
                try parseAbLog(arena, &run, f.text);
                const cmp_path = try j(arena, dir, "ab-compare.txt");
                if (text_of(files, cmp_path)) |t| {
                    run.compare = try parseCompare(arena, t, 1);
                    run.compare_file = cmp_path;
                } else {
                    run.compare = try parseCompare(arena, f.text, 1);
                    run.compare_file = f.path;
                }
                for ([_][]const u8{ "verify/repeat-tally.txt", "verify.log" }) |name| {
                    const vp = try j(arena, dir, name);
                    const t = text_of(files, vp) orelse continue;
                    run.unstable = try parseUnstable(arena, t, 1);
                    run.unstable_file = vp;
                    break;
                }
                const list_path = try j(arena, dir, "list.txt");
                if (text_of(files, list_path)) |t| {
                    run.list = try ab_dirs.worklistPaths(arena, t);
                    run.list_file = list_path;
                    var digest: [32]u8 = undefined;
                    std.crypto.hash.sha2.Sha256.hash(t, &digest, .{});
                    const hex = std.fmt.bytesToHex(digest, .lower);
                    run.list_sha_read = try arena.dupe(u8, &hex);
                }
                const bug_path = try j(arena, dir, "bug-compare.txt");
                if (text_of(files, bug_path)) |t| {
                    run.bug = try parseBugGate(arena, t, 1);
                    run.bug_file = bug_path;
                } else {
                    run.bug = try parseBugGate(arena, f.text, 1);
                    run.bug_file = f.path;
                }
                try abs.append(arena, run);
            } else if (mem.eql(u8, base, "cost-tip-vs-base.txt")) {
                var run: CostRun = .{ .dir = dir };
                try parseCost(arena, &run, f.text);
                if (text_of(files, try j(arena, dir, "WINDOW"))) |t| try parseWindowFile(arena, &run, t);
                if (text_of(files, try j(arena, dir, "window.log"))) |t| parseWindowLog(&run, t);
                try costs.append(arena, run);
            }
            continue;
        }
        if (parseRemoteLog(f.text)) |log| {
            const found = try nativeItems(arena, f.path, log);
            try items.appendSlice(arena, found);
            const run = try testRun(arena, f.path, log);
            if (run) |r| try runs.append(arena, r);
            if (found.len == 0 and run == null) try ignored.append(arena, try std.fmt.allocPrint(arena, "{s}: a crane-remote log with no `zig build` gate ({s})", .{ f.path, log.command[0..@min(log.command.len, 120)] }));
            continue;
        }
        if (mem.indexOf(u8, f.text, "A/B START ") != null and mem.indexOf(u8, f.text, "==== THE A/B ") != null) {
            var run: AbRun = .{ .file = f.path, .compare_file = f.path, .bug_file = f.path, .unstable_file = f.path };
            try parseAbLog(arena, &run, f.text);
            run.unstable = try parseUnstable(arena, f.text, 1);
            run.compare = try parseCompare(arena, f.text, 1);
            run.bug = try parseBugGate(arena, f.text, 1);
            try window_abs.append(arena, run);
            continue;
        }
        try ignored.append(arena, try std.fmt.allocPrint(arena, "{s}: no crane-remote header, not a wpt_ab or perf_bench window output", .{f.path}));
    }
    try abs.appendSlice(arena, window_abs.items);
    return .{ .items = items.items, .abs = abs.items, .costs = costs.items, .rulings = rulings, .ignored = ignored.items, .bad_rulings = bad.items, .trains = trains.items, .runs = runs.items };
}

/// Why evidence at `tree` does not count for the tip, or null when it does
/// (and then `how` says by which classes).
pub const Standing = struct {
    problem: ?[]const u8,
    how: []const u8,
};

pub const Context = struct {
    arena: Allocator,
    git: Git,
    tip: []const u8,
    main_ref: []const u8,
    tip_base: []const u8,
    lane_at_tip: PathSet,
    /// tree -> the paths its lane side changed (cached).
    lane_sets: std.StringHashMapUnmanaged(PathSet) = .empty,
    /// The evidence's rulings and held-files, for `evidence-stands`.
    rulings: []Ruling = &.{},
    held: []const u8 = "",
    /// Where a `flaky` ruling's issue state is read (GitHub #210).
    issues: ?Issues = null,
    /// The tip's files (cached): where a FLAKY test's file is found.
    tip_files: ?[]const []const u8 = null,
    /// The merge trains in the evidence, as each stands for this lane
    /// (`checkTrain`, lane gate2).
    trains: []const TrainStanding = &.{},
    /// tree -> what its build reads of Markdown (cached; `mdReadsAt`).
    md_reads: std.StringHashMapUnmanaged(MdReads) = .empty,

    /// The train whose tree is `tree` - one that stands, if any does - or
    /// null. The tip itself is never a train's tree: evidence there is the
    /// lane's own.
    fn trainAt(c: *Context, tree: []const u8) ?*const TrainStanding {
        if (mem.eql(u8, tree, c.tip)) return null;
        var found: ?*const TrainStanding = null;
        for (c.trains) |*t| if (mem.eql(u8, t.tree, tree)) {
            if (t.problem == null) return t;
            if (found == null) found = t;
        };
        return found;
    }

    /// Whether run `it` stands for the tip: from a train when it ran at a
    /// train's tree (lane gate2), else by `standing`.
    fn standingOf(c: *Context, it: Item) !Standing {
        if (it.store) return c.storeStanding(it);
        if (c.trainAt(it.tree)) |t| {
            const short = t.tree[0..@min(10, t.tree.len)];
            if (!inTrainScope(it.kind, it.os)) return .{ .problem = try std.fmt.allocPrint(c.arena, "at the train tree {s}: a train stands for a member's macOS native gate, macOS plain test-verify and release smoke only; {s} on {s} is the lane's own, at its tip", .{ short, kindName(it.kind), if (it.os) |o| @tagName(o) else "an unknown OS" }), .how = "" };
            if (t.problem) |p| return .{ .problem = try std.fmt.allocPrint(c.arena, "at the train tree {s} ({s}): {s}", .{ short, t.file, p }), .how = "" };
            return .{ .problem = null, .how = t.how };
        }
        return c.standing(it.tree, reachOf(it.kind), .initOne(nativeEvidenceKind(it.kind)));
    }

    /// Whether a smoke run from the console store stands for the tip (lane
    /// gate3): only where its console's git tree is exactly the tree that
    /// merges - the tip's own, or the tree of a train that stands for the
    /// lane (main fast-forwards to it). No class of difference carries it,
    /// docs included: the console was built from that tree and no other
    /// (the brief; lesson debugging-a-mirrors-zig-out-snapshot-is-another-trees).
    fn storeStanding(c: *Context, it: Item) !Standing {
        const want = it.console_tree orelse return .{ .problem = "a store smoke that names no git tree", .how = "" };
        const tip_tree = (try c.git.treeOf(c.arena, c.tip)) orelse
            return .{ .problem = try std.fmt.allocPrint(c.arena, "the tip {s}'s git tree cannot be read, so whether the store console's tree {s} is the tree that merges cannot be told", .{ c.tip[0..10], want[0..12] }), .how = "" };
        if (mem.eql(u8, want, tip_tree)) return .{ .problem = null, .how = try std.fmt.allocPrint(c.arena, "a console from the store whose BUILD_INFO tree= is the tip's own git tree {s}", .{tip_tree[0..12]}) };
        var others: std.ArrayList(u8) = .empty;
        for (c.trains) |*t| {
            const short = t.tree[0..@min(10, t.tree.len)];
            const train_tree = (try c.git.treeOf(c.arena, t.tree)) orelse continue;
            if (!mem.eql(u8, want, train_tree)) {
                try others.print(c.arena, ", the train {s}'s {s}", .{ short, train_tree[0..12] });
                continue;
            }
            if (t.problem) |p| return .{ .problem = try std.fmt.allocPrint(c.arena, "its console's tree {s} is the train {s}'s ({s}), and the train counts for no gate of the lane: {s}", .{ want[0..12], short, t.file, p }), .how = "" };
            return .{ .problem = null, .how = try std.fmt.allocPrint(c.arena, "{s}; a console from the store whose BUILD_INFO tree= is the train's git tree {s}", .{ t.how, train_tree[0..12] }) };
        }
        return .{ .problem = try std.fmt.allocPrint(c.arena, "the store console's tree {s} is not the tree that merges: the tip's git tree is {s}{s} (a store console stands only for exactly the tree it was built from)", .{ want[0..12], tip_tree[0..12], others.items }), .how = "" };
    }

    fn tipFiles(c: *Context) ![]const []const u8 {
        if (c.tip_files) |f| return f;
        const out = (try c.git.run(c.arena, &.{ "ls-tree", "-r", "--name-only", "-z", c.tip })) orelse "";
        var list: std.ArrayList([]const u8) = .empty;
        var it = mem.tokenizeScalar(u8, out, 0);
        while (it.next()) |p| {
            const t = mem.trim(u8, p, "\n");
            if (t.len > 0) try list.append(c.arena, t);
        }
        c.tip_files = list.items;
        return list.items;
    }

    /// Whether every FLAKY verdict of `it` has a `flaky` ruling that holds
    /// (GitHub #210): main's (`[ruling <id>]` in held-files) and naming the
    /// suite and the exact test; its commit one of main's (a flake is known
    /// only where main showed it); its issue open (the flake still has an
    /// owner); and no file of the test changed by the branch (else the flake
    /// may be the branch's). `lines` says, per test, what cleared it.
    fn flakyRuled(c: *Context, it: Item) !struct { problem: ?[]const u8 = null, lines: []const []const u8 = &.{} } {
        var lines: std.ArrayList([]const u8) = .empty;
        for (it.flaky) |f| {
            const what = try std.fmt.allocPrint(c.arena, "{s} {s} in {s} ({s})", .{ f.kind.word(), f.name, f.suite, f.shown });
            const r = for (c.rulings) |*r| {
                if (r.kind != .flaky) continue;
                const k = FlakyKey.parse(r.key) orelse continue;
                if (mem.eql(u8, k.suite, f.suite) and mem.eql(u8, k.name, f.name)) break r;
            } else return .{ .problem = try std.fmt.allocPrint(c.arena, "{s}: no `flaky` ruling names it (<id>\\tflaky\\t{s}\\t<the test's name>\\t#<the issue that owns it>\\t<the main commit it was seen at>)", .{ what, f.suite }) };
            r.used = true;
            const k = FlakyKey.parse(r.key).?;
            var buf: [256]u8 = undefined;
            const src = rulingSource(c.held, r.id, &buf) orelse
                return .{ .problem = try std.fmt.allocPrint(c.arena, "{s}: rulings.txt:{d} cites ruling {s}, but held-files has no `[ruling {s}]` line from main or the user", .{ what, r.line_no, r.id, r.id }) };
            const commit = (try c.git.resolve(c.arena, k.commit)) orelse
                return .{ .problem = try std.fmt.allocPrint(c.arena, "{s}: [ruling {s}] names {s}, which is no commit here", .{ what, r.id, k.commit }) };
            if (!try c.git.isAncestor(c.arena, commit, c.main_ref))
                return .{ .problem = try std.fmt.allocPrint(c.arena, "{s}: [ruling {s}]: {s} is not a commit of main's ({s}): a flake is known only where main showed it", .{ what, r.id, commit[0..10], c.main_ref }) };
            const state = if (c.issues) |is| try is.state(c.arena, k.issue) else null;
            switch (state orelse return .{ .problem = try std.fmt.allocPrint(c.arena, "{s}: [ruling {s}]: the state of issue #{d} cannot be read, and the ruling counts only while the issue is open", .{ what, r.id, k.issue }) }) {
                .open => {},
                .closed => return .{ .problem = try std.fmt.allocPrint(c.arena, "{s}: [ruling {s}]: issue #{d} is closed: the flake has no owner, so it is no known flake", .{ what, r.id, k.issue }) },
            }
            const files = try testFiles(c.arena, f.name, try c.tipFiles());
            if (files.len == 0) return .{ .problem = try std.fmt.allocPrint(c.arena, "{s}: [ruling {s}]: no file of the tip is the test's, so whether the branch changes it cannot be told", .{ what, r.id }) };
            for (files) |p| if (c.lane_at_tip.contains(p))
                return .{ .problem = try std.fmt.allocPrint(c.arena, "{s}: [ruling {s}]: the branch changes {s}, the test's file: the flake may be the branch's", .{ what, r.id, p }) };
            // A train's run: no member may change it either (lane gate2).
            if (c.trainAt(it.tree)) |t| if (t.problem == null) for (files) |p| if (t.paths.contains(p))
                return .{ .problem = try std.fmt.allocPrint(c.arena, "{s}: [ruling {s}]: the train changes {s} (a member's file), the test's file: the flake may be the train's", .{ what, r.id, p }) };
            const t = mem.trim(u8, src, " ");
            try lines.append(c.arena, try std.fmt.allocPrint(c.arena, "{s} {s} {s} cleared by [ruling {s}]: issue #{d} open; seen at main {s}; {s} unchanged by the branch; {s}; {s}", .{ f.kind.word(), f.suite, f.name, r.id, k.issue, commit[0..10], try mem.join(c.arena, ", ", files), f.shown, t[0..@min(t.len, 240)] }));
        }
        return .{ .lines = lines.items };
    }

    /// Whether `path`, which differs between `tree` and the tip, is docs: by
    /// its path (`isDocsPath`), or Markdown under src/ that no build step
    /// reads at `tree` or at the tip (lane mgfix2). Read at either end counts
    /// as read: a file one of them embeds is code to the evidence it feeds.
    fn isDocs(c: *Context, path: []const u8, tree: []const u8) !bool {
        if (isDocsPath(path)) return true;
        if (!isSrcMarkdown(path)) return false;
        for ([_][]const u8{ tree, c.tip }) |t| {
            const gop = try c.md_reads.getOrPut(c.arena, t);
            if (!gop.found_existing) gop.value_ptr.* = try mdReadsAt(c.arena, c.git, t);
            if (gop.value_ptr.reads(path)) return false;
        }
        return true;
    }

    fn laneSet(c: *Context, tree: []const u8) !PathSet {
        if (c.lane_sets.get(tree)) |s| return s;
        var set: PathSet = .empty;
        if (try c.git.mergeBase(c.arena, tree, c.main_ref)) |mb| {
            for (try c.git.names(c.arena, mb, tree, null)) |p| try set.put(c.arena, p, {});
        }
        try c.lane_sets.put(c.arena, tree, set);
        return set;
    }

    /// Whether evidence at `tree` (any abbreviation git resolves) stands
    /// for the tip, for a kind of evidence with `reach`; `kinds` are what the
    /// evidence is, which an `evidence-stands` ruling with a kinds column
    /// must cover (GitHub #602).
    pub fn standing(c: *Context, tree_text: []const u8, reach: Reach, kinds: EvidenceKinds) !Standing {
        const tree = (try c.git.resolve(c.arena, tree_text)) orelse return .{ .problem = try std.fmt.allocPrint(c.arena, "names {s}, which is no commit here", .{tree_text}), .how = "" };
        if (mem.eql(u8, tree, c.tip)) return .{ .problem = null, .how = "the tip itself" };
        const diff = try c.git.names(c.arena, tree, c.tip, null);
        const lane_e = try c.laneSet(tree);
        var docs: u32 = 0;
        var tests: u32 = 0;
        var data: u32 = 0;
        var main_only: u32 = 0;
        var stood: std.ArrayList(u8) = .empty;
        for (diff) |p| {
            const class = classifyPathAs(p, try c.isDocs(p, tree), &lane_e, &c.lane_at_tip);
            if (class == .lane) {
                // A file the lane changes, changed again after the evidence:
                // it stands only by main's `evidence-stands` ruling for this
                // file at this tree ([ruling tools2-1]).
                switch (try c.evidenceStands(p, tree, kinds)) {
                    .stands => |by| {
                        if (by.kinds) |k|
                            try stood.print(c.arena, "; {s} stands by [ruling {s}] for {s}: {s}", .{ p, by.id, try kindsText(c.arena, k), by.reason })
                        else
                            try stood.print(c.arena, "; {s} stands by [ruling {s}]: {s}", .{ p, by.id, by.reason });
                        continue;
                    },
                    .none => {},
                    .refused => |why| return .{ .problem = try std.fmt.allocPrint(c.arena, "at {s}, which differs from the tip in {s} (a file the lane changes, changed again after the evidence - by the lane, or by a merge of main that overlaps it; {s})", .{ tree[0..10], p, why }), .how = "" },
                }
            }
            if (!classAllowed(class, p, reach)) return .{ .problem = try std.fmt.allocPrint(c.arena, "at {s}, which differs from the tip in {s} ({s})", .{ tree[0..10], p, switch (class) {
                .testfile => "a test file: it needs its own run",
                .gate_data => if (reach == .runner) "a gate data file the WPT runners read: it needs a new run" else "a gate data file a test suite opens at run time (build.zig addSuiteRuntimeInputs): it needs its own run",
                .lane => "a file the lane changes, changed again after the evidence - by the lane, or by a merge of main that overlaps it",
                else => unreachable,
            } }), .how = "" };
            switch (class) {
                .docs => docs += 1,
                .testfile => tests += 1,
                .main_only => main_only += 1,
                .gate_data => data += 1,
                .lane => unreachable,
            }
        }
        return .{ .problem = null, .how = try std.fmt.allocPrint(c.arena, "at {s}, which differs from the tip only in {d} docs, {d} test files, {d} gate data files and {d} files of main's the lane does not touch{s}", .{ tree[0..10], docs, tests, data, main_only, stood.items }) };
    }

    /// Where `tree`'s build files name `suite` as a quoted string (lane
    /// mgfix1, post-audit 407): build.zig, then each .zig file it imports by
    /// path (`buildImports`). `unreadable` when one of them cannot be read
    /// there: absence is then not shown.
    fn suiteInBuild(c: *Context, tree: []const u8, suite: []const u8) !union(enum) { named: []const u8, absent, unreadable } {
        const build = (try c.git.show(c.arena, tree, "build.zig")) orelse return .unreadable;
        const quoted = try std.fmt.allocPrint(c.arena, "\"{s}\"", .{suite});
        if (mem.indexOf(u8, build, quoted) != null) return .{ .named = "build.zig" };
        for (try buildImports(c.arena, build)) |p| {
            const text = (try c.git.show(c.arena, tree, p)) orelse return .unreadable;
            if (mem.indexOf(u8, text, quoted) != null) return .{ .named = p };
        }
        return .absent;
    }

    /// Whether a suite the floor's reference ran (at `ref_tree`) and a run
    /// (at `run_tree`, merge base `run_base`) did not has left the build
    /// (lane mgfix1, post-audit 407): `main` - the reference's build files
    /// name it and none do at the run's merge base, the run's tree or the
    /// tip, so main's history removed it (drain1's #409 deleted
    /// tools-scope_leak_baseline, and the floor's reference, nyt1's run from
    /// before it, refused every lane after); `lane` - the build files name it
    /// at the run's merge base and not at the run's tree or the tip, so the
    /// branch removed it; `built` - the build files still name it at the
    /// run's tree or the tip: it did not run though the build has it;
    /// `unknown` - the reference's build files do not name it (a name the
    /// build computes: wpt_runner-<stem>, tests-<dir>) or cannot be read, so
    /// whether it left cannot be read from them. The record that would
    /// answer every suite - the build printing what it registered - is
    /// post-audit 408.
    fn suiteRemoval(c: *Context, suite: []const u8, ref_tree: []const u8, run_base: []const u8, run_tree: []const u8) !union(enum) { main: []const u8, lane: []const u8, built: []const u8, unknown: []const u8 } {
        const a = c.arena;
        const ref_path = switch (try c.suiteInBuild(ref_tree, suite)) {
            .named => |p| p,
            .absent => return .{ .unknown = try std.fmt.allocPrint(a, "no build file of the reference's tree {s} names \"{s}\" (a name the build computes), so whether it left the build cannot be read from them", .{ ref_tree[0..@min(10, ref_tree.len)], suite }) },
            .unreadable => return .{ .unknown = try std.fmt.allocPrint(a, "the build files of the reference's tree {s} cannot be read", .{ref_tree[0..@min(10, ref_tree.len)]}) },
        };
        for ([_][]const u8{ run_tree, c.tip }) |t| switch (try c.suiteInBuild(t, suite)) {
            .named => |p| return .{ .built = try std.fmt.allocPrint(a, "{s} at {s} still names \"{s}\"", .{ p, t[0..@min(10, t.len)], suite }) },
            .absent => {},
            .unreadable => return .{ .unknown = try std.fmt.allocPrint(a, "the build files at {s} cannot be read", .{t[0..@min(10, t.len)]}) },
        };
        const where = try std.fmt.allocPrint(a, "no build file does at the run's tree {s} or the tip {s}", .{ run_tree[0..@min(10, run_tree.len)], c.tip[0..@min(10, c.tip.len)] });
        return switch (try c.suiteInBuild(run_base, suite)) {
            .named => |p| .{ .lane = try std.fmt.allocPrint(a, "{s} names it at the run's merge base {s}, and {s}", .{ p, run_base[0..@min(10, run_base.len)], where }) },
            .absent => .{ .main = try std.fmt.allocPrint(a, "{s} named it at the reference's tree {s}, and none at the run's merge base {s}; {s}", .{ ref_path, ref_tree[0..@min(10, ref_tree.len)], run_base[0..@min(10, run_base.len)], where }) },
            .unreadable => .{ .unknown = try std.fmt.allocPrint(a, "the build files at the run's merge base {s} cannot be read", .{run_base[0..@min(10, run_base.len)]}) },
        };
    }

    /// Tests main deleted with their files ([ruling mgfix2-1], lane mgfix2;
    /// rename3 deleted tests/platform/platform_backend_test.zig and every lane
    /// after it ran tests-platform 295 against a reference of 327): the
    /// top-level test blocks (`countTestBlocks`) of each file of `suite` that
    /// exists at the reference's tree and at none of the run's merge base, the
    /// run's tree or the tip - main removed it, as `suiteRemoval` reads a
    /// suite main removed. A file the branch deleted exists at the merge base
    /// and is never counted: it needs `floor-retired`. The suite's files come
    /// from its name (`suiteDir`); `derived` is false when they cannot.
    fn mainRetired(c: *Context, suite: []const u8, ref_tree: []const u8, run_base: []const u8, run_tree: []const u8) !struct { derived: bool, blocks: u64 = 0, files: []const []const u8 = &.{} } {
        const a = c.arena;
        const dir = suiteDir(a, suite) orelse return .{ .derived = false };
        const listing = (try c.git.run(a, &.{ "ls-tree", "-r", "--name-only", "-z", ref_tree, "--", dir.prefix })) orelse return .{ .derived = false };
        var files: std.ArrayList([]const u8) = .empty;
        var blocks: u64 = 0;
        var it = mem.tokenizeScalar(u8, listing, 0);
        while (it.next()) |raw| {
            const f = mem.trim(u8, raw, "\n");
            if (!mem.endsWith(u8, f, ".zig") or !mem.startsWith(u8, f, dir.prefix)) continue;
            if (dir.only_test_files and !mem.endsWith(u8, f, "_test.zig")) continue;
            var elsewhere = false;
            for ([_][]const u8{ run_base, run_tree, c.tip }) |t| {
                if ((try c.git.show(a, t, f)) != null) {
                    elsewhere = true;
                    break;
                }
            }
            if (elsewhere) continue;
            const n = countTestBlocks((try c.git.show(a, ref_tree, f)) orelse continue);
            if (n == 0) continue;
            blocks += n;
            try files.append(a, f);
        }
        return .{ .derived = true, .blocks = blocks, .files = files.items };
    }

    /// What a `floor-retired` ruling takes off the reference (lane mgfix2):
    /// the top-level test blocks (`countTestBlocks`) its files had at the
    /// run's merge base, `count`, when every file exists there with at least
    /// one and is absent at the tip; else `problem`, naming the first file
    /// that is not a retired file.
    fn retiredBlocks(c: *Context, run_base: []const u8, key: FloorRetired) !union(enum) { count: u64, problem: []const u8 } {
        const a = c.arena;
        var total: u64 = 0;
        for (key.files) |f| {
            if ((try c.git.show(a, c.tip, f)) != null)
                return .{ .problem = try std.fmt.allocPrint(a, "{s} is still present at the tip {s}: a file the branch keeps retires no tests", .{ f, c.tip[0..@min(10, c.tip.len)] }) };
            const text = (try c.git.show(a, run_base, f)) orelse
                return .{ .problem = try std.fmt.allocPrint(a, "{s} does not exist at the merge base {s} the run's reference is taken at", .{ f, run_base[0..@min(10, run_base.len)] }) };
            const n = countTestBlocks(text);
            if (n == 0)
                return .{ .problem = try std.fmt.allocPrint(a, "{s} has no test block at the merge base {s}: it retires no tests", .{ f, run_base[0..@min(10, run_base.len)] }) };
            total += n;
        }
        return .{ .count = total };
    }

    /// The commits main's (or the user's) held-files lines for ruling `id`
    /// name - each word of 7 to 40 hex digits git resolves to a commit, as
    /// written - for a waiver whose rulings.txt line names no tree (`waiverRuled`).
    fn heldCommits(c: *Context, id: []const u8) ![]const []const u8 {
        var buf: [256]u8 = undefined;
        const token = std.fmt.bufPrint(&buf, "[ruling {s}]", .{id}) catch return &.{};
        var out: std.ArrayList([]const u8) = .empty;
        var lines = mem.splitScalar(u8, c.held, '\n');
        while (lines.next()) |l| {
            if (mem.indexOf(u8, l, token) == null or !isRulingLine(l)) continue;
            var words = mem.tokenizeAny(u8, l, " \t,;:.()[]'\"`/");
            while (words.next()) |w| {
                if (!isCommitText(w)) continue;
                const seen = for (out.items) |o| {
                    if (mem.eql(u8, o, w)) break true;
                } else false;
                if (seen or (try c.git.resolve(c.arena, w)) == null) continue;
                try out.append(c.arena, w);
            }
        }
        return out.items;
    }

    /// Whether a waiver ruled for `tree_text` stands for what it waives
    /// (`WaiverFor`): `binds` says how, `not` why not.
    fn waiverBinds(c: *Context, tree_text: []const u8, want: WaiverFor, kinds: EvidenceKinds) !union(enum) { binds: []const u8, not: []const u8 } {
        switch (want) {
            .tip => |reach| {
                const st = try c.standing(tree_text, reach, kinds);
                if (st.problem) |p| return .{ .not = p };
                return .{ .binds = st.how };
            },
            .evidence => |ev_tree| {
                const a = (try c.git.resolve(c.arena, tree_text)) orelse return .{ .not = try std.fmt.allocPrint(c.arena, "names {s}, which is no commit here", .{tree_text}) };
                const b = (try c.git.resolve(c.arena, ev_tree)) orelse return .{ .not = try std.fmt.allocPrint(c.arena, "the waived evidence's tree {s} is no commit here", .{ev_tree}) };
                if (!mem.eql(u8, a, b)) return .{ .not = try std.fmt.allocPrint(c.arena, "ruled for {s}, not for the tree of the evidence here, {s}", .{ a[0..10], b[0..10] }) };
                return .{ .binds = try std.fmt.allocPrint(c.arena, "the tree of the evidence it waives ({s})", .{b[0..10]}) };
            },
        }
    }

    const Stands = union(enum) {
        /// No `evidence-stands` ruling names the file.
        none,
        /// Main's ruling lets the file stand for evidence at this tree (for
        /// `kinds` only, when it names them).
        stands: struct { id: []const u8, reason: []const u8, kinds: ?EvidenceKinds = null },
        /// A ruling names the file but not for this evidence: why.
        refused: []const u8,
    };

    /// Whether an `evidence-stands` ruling lets `path` (a file the lane
    /// changes) stand for evidence at `tree` (a full commit id): the ruling
    /// must name this file and a tree git resolves to `tree`, and main's (or
    /// the user's) held-files line must carry its id. Never a test file or a
    /// gate data file (`checkEvidenceStandsRulings` refuses such a ruling).
    /// A ruling with a kinds column covers only evidence whose every kind in
    /// `kinds` it names (GitHub #602); one without covers every kind.
    fn evidenceStands(c: *Context, path: []const u8, tree: []const u8, kinds: EvidenceKinds) !Stands {
        var other: ?[]const u8 = null;
        for (c.rulings) |*r| {
            if (r.kind != .@"evidence-stands") continue;
            const key = EvidenceStands.parse(r.key) orelse continue;
            if (!mem.eql(u8, key.path, path)) continue;
            if (isTestFilePath(path) or gateData(path) != null) continue;
            const named = (try c.git.resolve(c.arena, key.tree)) orelse {
                if (other == null) other = try std.fmt.allocPrint(c.arena, "[ruling {s}] names the tree {s}, which is no commit here", .{ r.id, key.tree });
                continue;
            };
            if (!mem.eql(u8, named, tree)) {
                if (other == null) other = try std.fmt.allocPrint(c.arena, "[ruling {s}] lets {s} stand for evidence at {s} only", .{ r.id, path, named[0..@min(named.len, 10)] });
                continue;
            }
            if (key.kinds) |k| if (!k.supersetOf(kinds)) {
                if (other == null) other = try std.fmt.allocPrint(c.arena, "[ruling {s}] lets {s} stand at {s} for {s} only, not for {s}", .{ r.id, path, named[0..@min(named.len, 10)], try kindsText(c.arena, k), try kindsText(c.arena, kinds.differenceWith(k)) });
                r.used = true;
                continue;
            };
            var buf: [256]u8 = undefined;
            if (rulingSource(c.held, r.id, &buf) == null) {
                if (other == null) other = try std.fmt.allocPrint(c.arena, "ruling {s}: rulings.txt:{d} cites it, but held-files has no `[ruling {s}]` line from main or the user", .{ r.id, r.line_no, r.id });
                continue;
            }
            r.used = true;
            return .{ .stands = .{ .id = r.id, .reason = key.reason, .kinds = key.kinds } };
        }
        if (other) |why| return .{ .refused = why };
        return .none;
    }
};

/// Whether an item from `got` meets a need for `want` (null: any OS).
/// The per-suite floor's reference on `os` (queue 284): of `floor` (other
/// lanes' passing random-seed test runs), the newest by commit time whose
/// tree is an ancestor of `run_base` - the run's own merge base with main
/// (queue 336): what main's tree had run when the lane's run was made.
/// Null when there is none.
fn floorReference(arena: Allocator, git: Git, run_base: []const u8, floor: []const Item, os: Os) !?Item {
    var best: ?Item = null;
    var best_time: i64 = 0;
    for (floor) |c| {
        if (c.os == null or c.os.? != os) continue;
        if (!try git.isAncestor(arena, c.tree, run_base)) continue;
        const t = (try git.commitTime(arena, c.tree)) orelse continue;
        if (best == null or t > best_time) {
            best = c;
            best_time = t;
        }
    }
    return best;
}

/// The merge base a run's floor reference is taken at (queue 336): the run's
/// own tree's merge base with `main_ref`, or `tip_base` when it has none.
pub fn floorBase(arena: Allocator, git: Git, run_tree: []const u8, main_ref: []const u8, tip_base: []const u8) ![]const u8 {
    return (try git.mergeBase(arena, run_tree, main_ref)) orelse tip_base;
}

/// What the per-suite floor finds (queue 284): `problem`, why `it`'s suites
/// fall below `ref`'s - a suite the reference ran that did not run here, or
/// one that ran too few of its tests (`floorAllows`) - or null when every
/// suite holds; `moved`, the suites main's `floor-moved` rulings let stand
/// (queue 379), for the OK line. A moved suite stands when this run's count
/// across it and the suites the ruling names reaches the reference's count
/// across them, within the same slack; each named suite is still held to its
/// own count.
///
/// A suite the reference ran and this run did not may have left the build
/// (lane mgfix1, post-audit 407; `Context.suiteRemoval`): when main's history
/// removed it - its name quoted in the reference's build files and in none
/// at the run's merge base, the run's tree or the tip - it is not expected
/// here; when the branch removed it, it stands only by main's `floor-removed`
/// ruling; while the build still names it, or when the build files cannot
/// say (a name the build computes), the floor holds and no ruling excuses it.
const FloorCheck = struct { problem: ?[]const u8 = null, moved: []const u8 = "" };

fn floorProblem(ctx: *Context, it: Item, ref: Item, run_base: []const u8) !FloorCheck {
    const arena = ctx.arena;
    const rulings = ctx.rulings;
    const held = ctx.held;
    const at = ref.tree[0..@min(10, ref.tree.len)];
    var moved: std.ArrayList(u8) = .empty;
    // A `floor-retired` ruling names a suite the reference ran (lane mgfix2).
    for (rulings) |*r| {
        if (r.kind != .@"floor-retired") continue;
        const k = (try FloorRetired.parse(arena, r.key)) orelse continue;
        var buf: [256]u8 = undefined;
        if (rulingSource(held, r.id, &buf) == null) continue;
        if (suiteTests(ref.suites, k.suite) != null) continue;
        r.used = true;
        return .{ .problem = try std.fmt.allocPrint(arena, "per-suite floor: [ruling {s}] (floor-retired) names {s}, which the reference ({s} at {s}) did not run", .{ r.id, k.suite, ref.file, at }) };
    }
    for (ref.suites) |rs| {
        const got = suiteTests(it.suites, rs.name);
        if (got != null and floorAllows(rs.tests, got.?)) continue;
        if (try floorMovedRuling(arena, rulings, held, rs.name)) |fm| {
            fm.ruling.used = true;
            var ref_total: u64 = rs.tests;
            var run_total: u64 = got orelse 0;
            for (fm.key.to) |t| {
                ref_total += suiteTests(ref.suites, t) orelse 0;
                run_total += suiteTests(it.suites, t) orelse 0;
            }
            const names = try mem.join(arena, ", ", fm.key.to);
            if (!floorAllows(ref_total, run_total))
                return .{ .problem = try std.fmt.allocPrint(arena, "per-suite floor: {s} moved to {s} by [ruling {s}], but the reference ran {d} tests across them and this run {d} ({s} at {s})", .{ rs.name, names, fm.ruling.id, ref_total, run_total, ref.file, at }) };
            try moved.print(arena, "; {s} moved to {s} by [ruling {s}]: the reference ran {d} tests across them, this run {d}", .{ rs.name, names, fm.ruling.id, ref_total, run_total });
            continue;
        }
        // Tests that left with files the branch deleted (lane mgfix2): the
        // reference drops those files' test blocks, then the usual slack.
        const gone = if (got != null) try ctx.mainRetired(rs.name, ref.tree, run_base, it.tree) else null;
        const main_blocks: u64 = if (gone) |g| g.blocks else 0;
        const main_files: []const u8 = if (gone) |g| try mem.join(arena, ", ", g.files) else "";
        if (got != null) if (try floorRetiredRuling(arena, rulings, held, rs.name)) |fr| {
            fr.ruling.used = true;
            const ran = got.?;
            switch (try ctx.retiredBlocks(run_base, fr.key)) {
                .problem => |why| return .{ .problem = try std.fmt.allocPrint(arena, "per-suite floor: {s} ran {d} tests, the reference {d} ({s} at {s}); [ruling {s}] (floor-retired) cannot lower the reference: {s}", .{ rs.name, ran, rs.tests, ref.file, at, fr.ruling.id, why }) },
                .count => |blocks| {
                    if (blocks > rs.tests)
                        return .{ .problem = try std.fmt.allocPrint(arena, "per-suite floor: {s} ran {d} tests, the reference {d} ({s} at {s}); [ruling {s}] (floor-retired) names files with more test blocks ({d}) than the reference ran ({d})", .{ rs.name, ran, rs.tests, ref.file, at, fr.ruling.id, blocks, rs.tests }) };
                    if (blocks + main_blocks > rs.tests)
                        return .{ .problem = try std.fmt.allocPrint(arena, "per-suite floor: {s} ran {d} tests, the reference {d} ({s} at {s}); the test blocks of the files deleted ({d} named by [ruling {s}] and {d} deleted by main) exceed what the reference ran", .{ rs.name, ran, rs.tests, ref.file, at, blocks, fr.ruling.id, main_blocks }) };
                    const lowered = rs.tests - blocks - main_blocks;
                    if (!floorAllows(lowered, ran))
                        return .{ .problem = try std.fmt.allocPrint(arena, "per-suite floor: {s} ran {d} tests, {d} after [ruling {s}] retired {d} of the reference's {d}{s} ({s} at {s})", .{ rs.name, ran, lowered, fr.ruling.id, blocks, rs.tests, if (main_blocks > 0) try std.fmt.allocPrint(arena, " and main's deletion of {d} test blocks", .{main_blocks}) else "", ref.file, at }) };
                    const files = try mem.join(arena, ", ", fr.key.files);
                    try moved.print(arena, "; {s} retired {d} test blocks of {d} files by [ruling {s}] ({s}){s}: the reference ran {d} tests, {d} after, this run {d}", .{ rs.name, blocks, fr.key.files.len, fr.ruling.id, files, if (main_blocks > 0) try std.fmt.allocPrint(arena, ", and main deleted {d} test blocks of {s}", .{ main_blocks, main_files }) else "", rs.tests, lowered, ran });
                    continue;
                },
            }
        };
        // Tests that left with files main deleted ([ruling mgfix2-1]): no
        // ruling is needed, and the reference drops those files' test blocks.
        if (gone) |g| if (g.blocks > 0) {
            const ran = got.?;
            const lowered = rs.tests -| g.blocks;
            if (!floorAllows(lowered, ran))
                return .{ .problem = try std.fmt.allocPrint(arena, "per-suite floor: {s} ran {d} tests, the reference {d} ({s} at {s}); {d} after main's deletion of {d} test blocks ({s})", .{ rs.name, ran, rs.tests, ref.file, at, lowered, g.blocks, main_files }) };
            try moved.print(arena, "; {s} lost {d} test blocks of {d} files main deleted ({s}; each exists at the reference's tree {s} and at none of the run's merge base, the run's tree or the tip): the reference ran {d} tests, {d} after, this run {d}", .{ rs.name, g.blocks, g.files.len, main_files, at, rs.tests, lowered, ran });
            continue;
        };
        if (got == null) {
            const did_not_run = try std.fmt.allocPrint(arena, "per-suite floor: suite {s} did not run ({d} tests in {s} at {s})", .{ rs.name, rs.tests, ref.file, at });
            const removed_by = floorRemovedRuling(rulings, held, rs.name);
            switch (try ctx.suiteRemoval(rs.name, ref.tree, run_base, it.tree)) {
                .main => |how| {
                    try moved.print(arena, "; {s} left the build on main: {s}", .{ rs.name, how });
                    continue;
                },
                .lane => |how| {
                    if (removed_by) |r| {
                        r.used = true;
                        try moved.print(arena, "; {s} removed by the branch by [ruling {s}]: {s}", .{ rs.name, r.id, how });
                        continue;
                    }
                    return .{ .problem = try std.fmt.allocPrint(arena, "{s}, and the branch removed it from the build ({s}): main's `floor-removed` ruling (<id>\\tfloor-removed\\t{s})", .{ did_not_run, how, rs.name }) };
                },
                .built => |how| if (removed_by) |r| {
                    r.used = true;
                    return .{ .problem = try std.fmt.allocPrint(arena, "{s}; [ruling {s}] (floor-removed) cannot excuse it: {s} - a suite still in the build that did not run", .{ did_not_run, r.id, how }) };
                },
                .unknown => |why| if (removed_by) |r| {
                    r.used = true;
                    return .{ .problem = try std.fmt.allocPrint(arena, "{s}; [ruling {s}] (floor-removed) cannot be checked: {s}", .{ did_not_run, r.id, why }) };
                },
            }
            return .{ .problem = did_not_run };
        }
        const why = if (gone) |g| (if (g.derived) "" else "; the files of this suite cannot be derived from its name, so no deletion of main's lowers its reference") else "";
        return .{ .problem = try std.fmt.allocPrint(arena, "per-suite floor: {s} ran {d} tests, the reference {d} ({s} at {s}){s}", .{ rs.name, got.?, rs.tests, ref.file, at, why }) };
    }
    return .{ .moved = moved.items };
}

/// How many tests a run's `suite` ran, or null when it did not run.
fn suiteTests(suites: []const SuiteCount, suite: []const u8) ?u64 {
    for (suites) |s| if (mem.eql(u8, s.name, suite)) return s.tests;
    return null;
}

fn osMatches(want: ?Os, got: ?Os) bool {
    const w = want orelse return true;
    const g = got orelse return false;
    return w == g;
}

fn reachOf(kind: NativeKind) Reach {
    return switch (kind) {
        // The release steps' graph: no test file, doc or gate list is in it.
        .smoke, .cross_links => .build,
        .test_all, .verify_plain, .verify_tsan => .suites,
        .test_browser, .wpt_runner => .native,
    };
}

fn kindName(kind: NativeKind) []const u8 {
    return switch (kind) {
        .test_all => "zig build test",
        .test_browser => "zig build test-browser",
        .wpt_runner => "zig build wpt-runner",
        .verify_plain => "test-verify (plain)",
        .verify_tsan => "test-verify (-Dsanitize-thread)",
        .smoke => "release smoke",
        .cross_links => "zig build check-cross-links",
    };
}

/// Whether a change to `path` can change a release build's configuration
/// (queue 244): build.zig, `build_imports` (the files it imports by path,
/// `buildImports`), build.zig.zon, a build file of the engine or platform
/// protocols or of an adapter or a kit library, an engine's build/
/// directory, the release tooling.
pub fn changesBuildGraph(path: []const u8, build_imports: []const []const u8) bool {
    const patterns = [_][]const u8{ "build.zig", "build.zig.zon", "**/*_build.zig", "**/*_build_protocol.zig", "src/runtime/engines/*/build/**", "tools/release/**" };
    for (patterns) |pattern| if (globMatch(pattern, path)) return true;
    for (build_imports) |imported| if (mem.eql(u8, imported, path)) return true;
    return false;
}

/// The files `build_zig` imports by path (`@import("<path>.zig")`), in
/// order; std, builtin and commented-out lines are not imports.
pub fn buildImports(arena: Allocator, build_zig: []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var lines = mem.splitScalar(u8, build_zig, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (mem.startsWith(u8, line, "//")) continue;
        var rest = line;
        const marker = "@import(\"";
        while (mem.indexOf(u8, rest, marker)) |at| {
            const after = rest[at + marker.len ..];
            const end = mem.indexOfScalar(u8, after, '"') orelse break;
            const name = after[0..end];
            if (mem.endsWith(u8, name, ".zig")) try out.append(arena, name);
            rest = after[end..];
        }
    }
    return out.items;
}

/// Finds a ruling of `kind` for `key`; marks it used.
fn ruled(rulings: []Ruling, held: []const u8, kind: RulingKind, key: []const u8, report: *Report) !bool {
    for (rulings) |*r| {
        if (r.kind != kind or !keysMatch(key, r.key)) continue;
        var buf: [256]u8 = undefined;
        if (rulingSource(held, r.id, &buf)) |src| {
            r.used = true;
            try report.ok("ruling {s} ({t} {s}): {s}", .{ r.id, kind, key[0..@min(key.len, 200)], mem.trim(u8, src, " ")[0..@min(mem.trim(u8, src, " ").len, 240)] });
            return true;
        }
        try report.refused("ruling {s}: rulings.txt:{d} cites it, but held-files has no `[ruling {s}]` line from main or the user", .{ r.id, r.line_no, r.id });
        r.used = true;
        return true; // refused once, not again as unruled
    }
    return false;
}

/// What a waiver must stand for (lane mgfix1, post-audit 406): the tip, as
/// evidence of the kind it waives would - `ab-waived` the runners' reach,
/// `cost-waived` a build's (`Context.standing`) - or the tree of the one
/// piece of evidence whose finding it waives: `bug-gate *` its A/B's tip,
/// `cost *` its window's.
pub const WaiverFor = union(enum) { tip: Reach, evidence: []const u8 };

/// The kinds of evidence a waiver stands in for (GitHub #602): its tree
/// must stand as that evidence would. `ab-waived` the A/B; `cost-waived
/// memory` the memory pass and every other `cost-waived` the instruction
/// side; anything else every kind, as before the kinds.
fn waiverKinds(kind: RulingKind, key: []const u8) EvidenceKinds {
    return switch (kind) {
        .@"ab-waived" => .initOne(.ab),
        .@"cost-waived" => if (mem.eql(u8, key, "memory")) .initOne(.@"cost-memory") else .initOne(.@"cost-instructions"),
        else => .full,
    };
}

/// What a search for a waiver found (`waiverFind`).
pub const WaiverHit = union(enum) {
    /// No line of that kind and key.
    none,
    /// The line that binds, the tree it binds for, how that tree stands and
    /// main's held-files line.
    binds: struct { ruling: *Ruling, tree: []const u8, how: []const u8, src: []const u8 },
    /// Lines of that kind and key, none of which binds: the first, and why
    /// each tree it was tried for does not stand.
    refused: struct { ruling: *Ruling, why: []const u8, unheld: bool },
};

/// Finds a waiver of `kind` for `key` (`waiverParts`; null: any key) that
/// binds: main's ruling, for a tree that stands for what it waives
/// (`WaiverFor`). The tree is the line's own column, or else each commit
/// main's lines for its id name. Reports nothing and marks nothing used.
fn waiverFind(ctx: *Context, kind: RulingKind, key: ?[]const u8, want: WaiverFor) !WaiverHit {
    const arena = ctx.arena;
    var why: std.ArrayList(u8) = .empty;
    var refused: ?*Ruling = null;
    for (ctx.rulings) |*r| {
        if (r.kind != kind) continue;
        if (key) |k| if (!mem.eql(u8, r.key, k)) continue;
        var buf: [256]u8 = undefined;
        const src = rulingSource(ctx.held, r.id, &buf) orelse
            return .{ .refused = .{ .ruling = r, .why = try std.fmt.allocPrint(arena, "rulings.txt:{d} cites it, but held-files has no `[ruling {s}]` line from main or the user", .{ r.line_no, r.id }), .unheld = true } };
        const trees: []const []const u8 = if (r.tree) |t| try arena.dupe([]const u8, &.{t}) else try ctx.heldCommits(r.id);
        if (trees.len == 0) try why.print(arena, "; rulings.txt:{d} names no tree, and main's [ruling {s}] line names no commit", .{ r.line_no, r.id });
        for (trees) |t| switch (try ctx.waiverBinds(t, want, waiverKinds(kind, r.key))) {
            .binds => |how| return .{ .binds = .{ .ruling = r, .tree = t, .how = how, .src = mem.trim(u8, src, " ") } },
            .not => |p| try why.print(arena, "; rulings.txt:{d} for {s}: {s}", .{ r.line_no, t, p }),
        };
        if (refused == null) refused = r;
    }
    const r = refused orelse return .none;
    return .{ .refused = .{ .ruling = r, .why = why.items, .unheld = false } };
}

/// Marks the lines of `kind` (and `key`, unless null) used, up to and
/// including `last` when it is given: the lines the search read.
fn markWaivers(ctx: *Context, kind: RulingKind, key: ?[]const u8, last: ?*Ruling) void {
    for (ctx.rulings) |*r| {
        if (r.kind != kind) continue;
        if (key) |k| if (!mem.eql(u8, r.key, k)) continue;
        r.used = true;
        if (last) |l| if (r == l) return;
    }
}

/// The refusal of a waiver that binds to no tree.
fn reportWaiverRefused(report: *Report, kind: RulingKind, hit: anytype) !void {
    const r = hit.ruling;
    if (hit.unheld) return report.refused("ruling {s}: {s}", .{ r.id, hit.why });
    try report.refused("ruling {s} ({t} {s}) binds to no tree that stands here{s}. A waiver counts only for the tree it was ruled for: name it in rulings.txt ({s}\\t{t}\\t{s}\\t<that tree>), or ask main for a ruling at this tip", .{ r.id, kind, r.key, hit.why, r.id, kind, r.key });
}

/// `waiverFind`, reported: an OK line naming the waiver, its tree and main's
/// line, or one REFUSED line with every tree it was tried for and why that
/// tree does not stand; a line from another batch beside one that binds is
/// passed over. Marks the lines it read used. False: no line at all.
fn waiverRuled(ctx: *Context, kind: RulingKind, key: ?[]const u8, want: WaiverFor, report: *Report) !bool {
    const hit = try waiverFind(ctx, kind, key, want);
    switch (hit) {
        .none => return false,
        .binds => |b| {
            markWaivers(ctx, kind, key, b.ruling);
            try report.ok("ruling {s} ({t} {s}) for {s}, {s}: {s}", .{ b.ruling.id, kind, b.ruling.key, b.tree, b.how, b.src[0..@min(b.src.len, 240)] });
        },
        .refused => |f| {
            markWaivers(ctx, kind, key, if (f.unheld) f.ruling else null);
            try reportWaiverRefused(report, kind, f);
        },
    }
    return true;
}

/// The cost policy at the merge base: the row map, the memory list and the
/// suite (lane costfast1, [ruling costfast1-1]); before them, the hot-path
/// list, any of whose paths needs a whole-suite pair.
pub const CostPolicy = struct {
    hot: ?[]const u8 = null,
    rows: ?[]const u8 = null,
    memory: ?[]const u8 = null,
    suite: ?[]const u8 = null,
    /// tools/merge_gate_ab_dirs.txt at the merge base (lane abfast1); null:
    /// a merge base from before the A/B map, whose A/B list nothing checks.
    ab_dirs: ?[]const u8 = null,
    /// tools/merge_gate_macos_paths.txt at the merge base (lane gate2); null:
    /// a merge base from before the list, where TSan verify runs on both OSes.
    macos: ?[]const u8 = null,
    /// tools/merge_gate_red_paths.txt at the merge base (lane mgred1); null:
    /// a merge base from before the red rule, whose red is checked by hand.
    red: ?[]const u8 = null,
};

/// What the A/B map at the merge base asks of a lane's diff (lane abfast1,
/// [rulings abfast1-3, -4]; the user's decision of 2026-12-09, "go 1+2").
pub const AbNeed = struct {
    plan: ab_dirs.Plan,
    /// The worklist files the A/B's list must hold, sorted.
    required: []const []const u8,
    /// The tip's worklist paths: an A/B made at an earlier tip is held to
    /// its own tip's sample and to what the lane's areas reach here
    /// (`abRunNeed`, lane mgpair1).
    worklist: []const []const u8 = &.{},
};

pub const AbDerived = union(enum) {
    /// No map at the merge base: the A/B's list is not checked.
    unmapped,
    /// The map or the tip's worklist does not read: the text says why.
    bad: []const u8,
    /// No path the map names changed: no A/B is required.
    none: ab_dirs.Plan,
    need: AbNeed,
};

/// The A/B the diff `base..tip` (its `paths`) needs, from the map in
/// `policy` and the tip's worklist.
pub fn deriveAb(arena: Allocator, git: Git, base: []const u8, tip: []const u8, paths: []const []const u8, policy: CostPolicy) !AbDerived {
    const text = policy.ab_dirs orelse return .unmapped;
    var problem: ab_dirs.Problem = .{};
    const map = ab_dirs.parseMap(arena, text, &problem) catch |err| switch (err) {
        error.OutOfMemory => return err,
        error.BadLine => return .{ .bad = try std.fmt.allocPrint(arena, "tools/merge_gate_ab_dirs.txt:{d}: {s}", .{ problem.line_no, problem.text }) },
    };
    var wpt: ?[]const []const u8 = null;
    for (paths) |p| if (mem.eql(u8, p, ab_dirs.gitlink)) {
        wpt = try submoduleChanges(arena, git, base, tip);
        break;
    };
    const p = try ab_dirs.plan(arena, map, paths, wpt);
    if (!p.required()) return .{ .none = p };
    const wl_text = (try git.show(arena, tip, "tests/wpt_0_1_worklist.txt")) orelse return .{ .bad = "tests/wpt_0_1_worklist.txt is not at the tip" };
    const worklist = try ab_dirs.worklistPaths(arena, wl_text);
    return .{ .need = .{ .plan = p, .required = try ab_dirs.requiredList(arena, p, worklist), .worklist = worklist } };
}

/// The paths the tests/wpt gitlink's move changes inside the submodule;
/// null when either end or the diff cannot be read (a shallow submodule may
/// lack the old commit): the map's own tests/wpt line decides then.
fn submoduleChanges(arena: Allocator, git: Git, base: []const u8, tip: []const u8) !?[]const []const u8 {
    const a = (try gitlinkAt(arena, git, base)) orelse return null;
    const b = (try gitlinkAt(arena, git, tip)) orelse return null;
    if (mem.eql(u8, a, b)) return &.{};
    const out = (try git.run(arena, &.{ "-C", ab_dirs.gitlink, "diff", "--name-only", "--no-renames", a, b })) orelse return null;
    var list: std.ArrayList([]const u8) = .empty;
    var it = mem.tokenizeAny(u8, out, "\r\n");
    while (it.next()) |x| {
        const t = mem.trim(u8, x, " ");
        if (t.len > 0) try list.append(arena, t);
    }
    return list.items;
}

/// The commit the tests/wpt gitlink names at `rev`, or null.
fn gitlinkAt(arena: Allocator, git: Git, rev: []const u8) !?[]const u8 {
    const out = (try git.run(arena, &.{ "ls-tree", rev, ab_dirs.gitlink })) orelse return null;
    var it = mem.tokenizeAny(u8, out, " \t\r\n");
    _ = it.next() orelse return null; // the mode
    const kind = it.next() orelse return null;
    if (!mem.eql(u8, kind, "commit")) return null;
    return it.next();
}

/// What a plan's list is, for the report; `at`: the A/B's own tip, when
/// the sample (or the whole worklist) was read there (`abRunNeed`).
fn abScope(arena: Allocator, p: ab_dirs.Plan, at: ?[]const u8) ![]const u8 {
    const where = if (at) |t| try std.fmt.allocPrint(arena, " of the worklist at the A/B's tip {s}", .{t}) else "";
    if (p.wide) return if (at) |t| try std.fmt.allocPrint(arena, "the whole worklist at the A/B's tip {s}", .{t}) else "the whole worklist";
    var parts: std.ArrayList(u8) = .empty;
    try parts.appendSlice(arena, "targeted: ");
    if (p.dirs.len > 0) {
        try parts.appendSlice(arena, try mem.join(arena, ", ", p.dirs));
        try parts.appendSlice(arena, " and ");
    }
    if (p.crane.len > 0) try parts.print(arena, "{d} changed Crane file(s), ", .{p.crane.len});
    try parts.appendSlice(arena, "the 1-in-4 sample");
    try parts.appendSlice(arena, where);
    return parts.items;
}

fn reachText(arena: Allocator, r: ab_dirs.Reach) ![]const u8 {
    return switch (r) {
        .wide => "the whole worklist",
        .sample => "the 1-in-4 sample",
        .none => "no A/B (no runner on the A/B hosts reads it)",
        .dirs => |d| try mem.join(arena, ",", d),
    };
}

/// The per-file `ab-waived` rulings that bind (lane mgred1, main's ADDITION
/// of 2026-12-17: rulings bfh1-21 and geo6-11 waived a whole A/B for three
/// files main added to the worklist after the lane's A/B): file -> the hit.
pub const AbFileWaivers = std.StringArrayHashMapUnmanaged(WaiverHit);

/// Why `run`'s list does not stand for `need`, or null. A file `waived`
/// names may be missing from the list; every other check still holds.
pub fn abListProblem(arena: Allocator, run: AbRun, need: AbRunNeed, waived: *const AbFileWaivers) !?[]const u8 {
    const list = run.list orelse return "no list.txt beside it: copy the A/B out's list.txt with ab.log (the list the A/B ran)";
    if (run.list_sha_logged) |logged| {
        const read = run.list_sha_read orelse "";
        if (!mem.eql(u8, logged, read)) return try std.fmt.allocPrint(arena, "{s} is not the list the A/B ran: its sha256 is {s}, the log names {s}", .{ run.list_file, read, logged });
    }
    var have: std.StringHashMapUnmanaged(void) = .empty;
    for (list) |x| try have.put(arena, x, {});
    var lacking: usize = 0;
    var first: []const u8 = "";
    for (need.required) |r| if (!have.contains(r) and !waived.contains(r)) {
        if (lacking == 0) first = r;
        lacking += 1;
    };
    if (lacking > 0) return try std.fmt.allocPrint(arena, "{s} lacks {d} of the {d} files the diff needs (the first: {s}): an A/B over the list `merge_gate --ab-plan` prints, or main's `ab-waived <file>` ruling for each file it may lack", .{ run.list_file, lacking, need.required.len, first });
    return null;
}

/// What one A/B's list must hold (lane mgpair1, GitHub #600; [ruling
/// mgpair1-1]). The 1-in-4 sample is taken by line number, so main's
/// insertions into the worklist after an A/B shift it; and a file main added
/// after the A/B was never run with the lane's change. Read where the A/B
/// ran: the sample (or, for a WIDE plan, the whole worklist) of the worklist
/// at the A/B's own tip - the list wpt_ab drew - and, at the lane's tip, the
/// files the lane's own areas reach (its mapped directories, a WIDE plan's
/// included, and its Crane changes: `ab_dirs.reachedFiles`). A file main
/// added after the A/B outside those areas is main's, gated by its own
/// lane's A/B, and is not required: `left` names them. Between the A/B's
/// tip and the lane's the worklist can differ only by main's change (the
/// standing check refuses runner evidence across the lane's own).
pub const AbRunNeed = struct {
    required: []const []const u8,
    plan: ab_dirs.Plan,
    /// The A/B's tip (10 digits) when its worklist is not the lane tip's.
    at: ?[]const u8 = null,
    /// Worklist files main added after the A/B's tip that the lane's areas
    /// do not reach, sorted.
    left: []const []const u8 = &.{},
};

/// The directories a plan's targeted lines map - a WIDE plan's too, whose
/// `dirs` the whole worklist made moot - sorted, each once.
fn mappedDirs(arena: Allocator, p: ab_dirs.Plan) ![]const []const u8 {
    if (!p.wide) return p.dirs;
    var dirs: std.ArrayList([]const u8) = .empty;
    for (p.hits) |h| switch (h.reach) {
        .dirs => |ds| try dirs.appendSlice(arena, ds),
        else => {},
    };
    return ab_dirs.sortUnique(arena, dirs.items);
}

pub fn abRunNeed(arena: Allocator, git: Git, need: AbNeed, run: AbRun) !AbRunNeed {
    const same: AbRunNeed = .{ .required = need.required, .plan = need.plan };
    const atip = (try git.resolve(arena, run.compare.tip)) orelse return same;
    const text = (try git.show(arena, atip, "tests/wpt_0_1_worklist.txt")) orelse return same;
    const at_ab = try ab_dirs.worklistPaths(arena, text);
    if (at_ab.len == need.worklist.len) {
        const equal = for (at_ab, need.worklist) |x, y| {
            if (!mem.eql(u8, x, y)) break false;
        } else true;
        if (equal) return same;
    }
    var in_tip: std.StringHashMapUnmanaged(void) = .empty;
    for (need.worklist) |w| try in_tip.put(arena, w, {});
    var in_ab: std.StringHashMapUnmanaged(void) = .empty;
    for (at_ab) |w| try in_ab.put(arena, w, {});
    var out: std.ArrayList([]const u8) = .empty;
    const drawn = if (need.plan.wide) at_ab else try ab_dirs.sample(arena, at_ab);
    for (drawn) |w| if (in_tip.contains(w)) try out.append(arena, w);
    try out.appendSlice(arena, try ab_dirs.reachedFiles(arena, try mappedDirs(arena, need.plan), need.plan.crane, need.worklist));
    const required = try ab_dirs.sortUnique(arena, out.items);
    var wanted: std.StringHashMapUnmanaged(void) = .empty;
    for (required) |w| try wanted.put(arena, w, {});
    var left: std.ArrayList([]const u8) = .empty;
    for (need.worklist) |w| if (!in_ab.contains(w) and !wanted.contains(w)) try left.append(arena, w);
    return .{ .required = required, .plan = need.plan, .at = atip[0..10], .left = try ab_dirs.sortUnique(arena, left.items) };
}

/// Whether `run`'s base stands for its tip's merge base with `main_ref`:
/// the same commit, or one that differs from it only in docs. A base older
/// or newer than that counts main's own changes as the lane's (or hides a
/// loss of something main fixed between them) ([ruling abfast1-4]).
pub fn abBaseStanding(arena: Allocator, git: Git, run: AbRun, main_ref: []const u8) !Standing {
    const b_text = run.compare.base;
    const bad = struct {
        fn f(a: Allocator, comptime fmt: []const u8, args: anytype) !Standing {
            return .{ .problem = try std.fmt.allocPrint(a, fmt, args), .how = "" };
        }
    }.f;
    const base = (try git.resolve(arena, b_text)) orelse return bad(arena, "its base {s} is no commit here", .{b_text});
    const atip = (try git.resolve(arena, run.compare.tip)) orelse return bad(arena, "its tip {s} is no commit here", .{run.compare.tip});
    const mb = (try git.mergeBase(arena, atip, main_ref)) orelse return bad(arena, "its tip {s} has no merge base with {s}", .{ run.compare.tip, main_ref });
    if (mem.eql(u8, base, mb)) return .{ .problem = null, .how = try std.fmt.allocPrint(arena, "{s} is its tip's merge base with {s}", .{ b_text, main_ref }) };
    return switch (try docsOnlyBetween(arena, git, base, mb)) {
        .failed => bad(arena, "base {s} is not its tip's merge base with {s} ({s}), and git cannot diff the two", .{ b_text, main_ref, mb[0..10] }),
        .other => |o| bad(arena, "base {s} is not its tip's merge base with {s} ({s}): {d} paths differ between them, {s} among them - the A/B would count main's changes as the lane's", .{ b_text, main_ref, mb[0..10], o.total, o.path }),
        .docs => |docs| .{ .problem = null, .how = try std.fmt.allocPrint(arena, "{s} differs from its tip's merge base with {s} ({s}) only in {d} docs path{s}", .{ b_text, main_ref, mb[0..10], docs, if (docs == 1) "" else "s" }) },
    };
}

/// Whether `run` was made before the A/B map: its own tip's tree has no
/// tools/merge_gate_ab_dirs.txt (the transition, [ruling abfast1-11]).
pub fn abPredatesMap(arena: Allocator, git: Git, run: AbRun) !bool {
    const atip = (try git.resolve(arena, run.compare.tip)) orelse return false;
    return (try git.show(arena, atip, "tools/merge_gate_ab_dirs.txt")) == null;
}

/// What a lane's A/B must list (`merge_gate --ab-plan`).
pub fn writeAbPlan(arena: Allocator, w: *Io.Writer, git: Git, tip_rev: []const u8, main_ref: []const u8, policy: CostPolicy) !void {
    const tip = (try git.resolve(arena, tip_rev)) orelse return w.print("merge_gate --ab-plan: {s} is no commit here\n", .{tip_rev});
    const base = (try git.mergeBase(arena, tip, main_ref)) orelse return w.print("merge_gate --ab-plan: {s} has no merge base with {s}\n", .{ tip, main_ref });
    const paths = try git.names(arena, base, tip, null);
    try w.print("ab plan: tip {s}, merge base {s} with {s}: {d} paths changed\n", .{ tip[0..10], base[0..10], main_ref, paths.len });
    switch (try deriveAb(arena, git, base, tip, paths, policy)) {
        .unmapped => try w.print("no A/B map at the merge base (tools/merge_gate_ab_dirs.txt): the A/B's list is not checked\n", .{}),
        .bad => |why| try w.print("the A/B map at the merge base does not read: {s}\n", .{why}),
        .none => try w.print("no A/B required: no path the A/B map names changed\n", .{}),
        .need => |n| {
            for (n.plan.hits) |h| try w.print("  {s} -> {s} (line {d}): {s}\n", .{ h.path, h.pattern, h.line_no, try reachText(arena, h.reach) });
            try w.print("list: {d} files ({s})\n", .{ n.required.len, try abScope(arena, n.plan, null) });
            if (n.plan.wide) return w.print("wpt_ab options: --full\n", .{});
            // A listed Crane test by name; any other changed Crane file
            // (a helper) lists every Crane test: the crane/ directory.
            var listed: std.StringHashMapUnmanaged(void) = .empty;
            for (n.required) |r| try listed.put(arena, r, {});
            var dirs: std.ArrayList([]const u8) = .empty;
            try dirs.appendSlice(arena, n.plan.dirs);
            var crane_tests: std.ArrayList([]const u8) = .empty;
            for (n.plan.crane) |c| {
                if (listed.contains(c)) try crane_tests.append(arena, c) else {
                    try dirs.append(arena, ab_dirs.crane_dir);
                }
            }
            const d = try ab_dirs.sortUnique(arena, dirs.items);
            var opts: std.ArrayList(u8) = .empty;
            if (d.len > 0) try opts.print(arena, "--dirs={s} ", .{try mem.join(arena, ",", d)});
            try opts.appendSlice(arena, "--sample");
            if (crane_tests.items.len > 0) try opts.print(arena, " --crane-tests={s}", .{try mem.join(arena, ",", crane_tests.items)});
            try w.print("wpt_ab options: {s}\n", .{opts.items});
        },
    }
}

/// What a lane's window must run (`merge_gate --cost-plan`).
pub fn writeCostPlan(arena: Allocator, w: *Io.Writer, git: Git, tip_rev: []const u8, main_ref: []const u8, policy: CostPolicy) !void {
    const tip = (try git.resolve(arena, tip_rev)) orelse return w.print("merge_gate --cost-plan: {s} is no commit here\n", .{tip_rev});
    const base = (try git.mergeBase(arena, tip, main_ref)) orelse return w.print("merge_gate --cost-plan: {s} has no merge base with {s}\n", .{ tip, main_ref });
    const paths = try git.names(arena, base, tip, null);
    try w.print("cost plan: tip {s}, merge base {s} with {s}: {d} paths changed\n", .{ tip[0..10], base[0..10], main_ref, paths.len });
    switch (try deriveCost(arena, git, base, tip, paths, policy)) {
        .bad => |why| try w.print("the cost policy at the merge base does not parse: {s}\n", .{why}),
        .none => try w.print("no cost pair required: no path the row map names changed\n", .{}),
        .need => |n| {
            for (n.hits) |h| try w.print("  {s} -> {s} (line {d}): {s}\n", .{ h.path, h.line.pattern, h.line.line_no, try globsText(arena, h.line) });
            if (n.memory) |m| try w.print("memory pass: required - {s}\n", .{m}) else try w.print("memory pass: not required (no path on the memory list, and no allocation call in the diff)\n", .{});
            try w.print("rows: {d} workloads on {d} pages ({s})\n", .{ n.workloads.len, n.pages.len, if (n.whole) "the whole suite" else "targeted" });
            const steps = if (n.memory != null) "D,M,C" else "D,C";
            if (n.whole) {
                try w.print("window options: --steps={s}\n", .{steps});
            } else try w.print("window options: --only={s} --steps={s}\n", .{ try mem.join(arena, ",", n.pages), steps });
        },
    }
}

// ---------------------------------------------------------------------------
// ThreadSanitizer verify on macOS: only for a macOS-specific diff (the
// user's decision of 2026-12-14 2:23 PM ET, "4 yes"; lane gate2, [ruling
// gate2-1]). Verify runs plain on both OSes and under ThreadSanitizer on
// Linux; it runs under ThreadSanitizer on macOS too only when the branch
// touches code that runs on macOS alone, which Linux's sanitizer never
// executes. The research (tmp/research/sched/, W6) measured a macOS TSan
// verify at 13.8-25.5 GB, the Macs' largest roots.
//
// What is macOS-specific is main's list, tools/merge_gate_macos_paths.txt,
// read at merge-base(tip, main) as the memory list is (a lane cannot narrow
// it in its own branch), in the memory list's two kinds of line:
//   <path pattern> TAB why   a changed path that matches it (globMatch);
//   @<token> TAB why         a changed source file (`tokenRuleReads`) whose
//                            ADDED or REMOVED code - `//` comments not
//                            counted - names the token as written: an OS
//                            branch added, removed or re-conditioned in a
//                            file the list does not name.
// With no list at the merge base, or a diff that cannot be read, macOS
// TSan is required: the safe answer, today's rule.

/// The macOS list (tools/merge_gate_macos_paths.txt), parsed.
pub const MacosList = struct {
    patterns: []const cost_rows.Entry,
    tokens: []const cost_rows.Entry,
};

pub fn parseMacosList(arena: Allocator, text: []const u8, problem: *cost_rows.Problem) (Allocator.Error || error{BadLine})!MacosList {
    var patterns: std.ArrayList(cost_rows.Entry) = .empty;
    var tokens: std.ArrayList(cost_rows.Entry) = .empty;
    var it = mem.splitScalar(u8, text, '\n');
    var n: usize = 0;
    while (it.next()) |raw| {
        n += 1;
        const l = mem.trimEnd(u8, raw, " \r");
        if (l.len == 0 or l[0] == '#') continue;
        const tab = mem.indexOfScalar(u8, l, '\t');
        const head = mem.trim(u8, if (tab) |t| l[0..t] else l, " ");
        const why = if (tab) |t| mem.trim(u8, l[t + 1 ..], " ") else "";
        if (head.len == 0) {
            problem.* = .{ .line_no = n, .text = "not <path pattern> TAB why, or @<token> TAB why" };
            return error.BadLine;
        }
        if (head[0] == '@') {
            if (head.len == 1) {
                problem.* = .{ .line_no = n, .text = "an empty token: @<text> TAB why" };
                return error.BadLine;
            }
            try tokens.append(arena, .{ .line_no = n, .text = head[1..], .why = why });
        } else try patterns.append(arena, .{ .line_no = n, .text = head, .why = why });
    }
    return .{ .patterns = patterns.items, .tokens = tokens.items };
}

/// Whether the token rule reads `path`'s changed lines: a file a compiler
/// reads (Zig, C, C++, Objective-C, assembly), outside the WPT tree.
pub fn tokenRuleReads(path: []const u8) bool {
    if (mem.startsWith(u8, path, "tests/wpt/")) return false;
    for ([_][]const u8{ ".zig", ".c", ".cc", ".cpp", ".h", ".hpp", ".m", ".mm", ".S", ".s" }) |ext| if (mem.endsWith(u8, path, ext)) return true;
    return false;
}

pub const TokenHit = struct { path: []const u8, line: []const u8, entry: *const cost_rows.Entry };

/// The first ADDED or REMOVED line of `diff` (`git diff -U0` over the
/// branch, a/ and b/ prefixes) in a file `tokenRuleReads` whose code names
/// one of the list's tokens. A file's path is its header's (`--- a/`, then
/// `+++ b/`); after a hunk's `@@` every `+` or `-` line is the file's own,
/// whatever it reads like.
pub fn tokenInDiff(list: MacosList, diff: []const u8) ?TokenHit {
    var path: []const u8 = "";
    var header = false;
    var it = mem.splitScalar(u8, diff, '\n');
    while (it.next()) |raw| {
        const l = mem.trimEnd(u8, raw, "\r");
        if (mem.startsWith(u8, l, "diff --git ")) {
            header = true;
            path = "";
            continue;
        }
        if (header) {
            if (mem.startsWith(u8, l, "--- a/")) {
                path = l["--- a/".len..];
            } else if (mem.startsWith(u8, l, "+++ b/")) {
                path = l["+++ b/".len..];
            } else if (mem.startsWith(u8, l, "@@")) header = false;
            continue;
        }
        if (l.len == 0 or (l[0] != '+' and l[0] != '-')) continue;
        if (!tokenRuleReads(path)) continue;
        const code = cost_rows.codeOf(l[1..]);
        for (list.tokens) |*e| if (mem.indexOf(u8, code, e.text) != null) return .{ .path = path, .line = l, .entry = e };
    }
    return null;
}

pub const MacosTsan = union(enum) {
    /// The list at the merge base does not parse: where.
    bad: []const u8,
    /// Required: why (a path and its pattern, or a line and its token).
    required: []const u8,
    /// The diff touches no macOS-specific code.
    not_required,
};

/// Whether the branch `base..tip` (its changed `paths`) needs test-verify
/// under ThreadSanitizer on macOS as well as on Linux.
pub fn deriveMacosTsan(arena: Allocator, git: Git, base: []const u8, tip: []const u8, paths: []const []const u8, policy: CostPolicy) !MacosTsan {
    const text = policy.macos orelse return .{ .required = "tools/merge_gate_macos_paths.txt is not at the merge base: TSan verify runs on both OSes, as before the list" };
    var problem: cost_rows.Problem = .{};
    const list = parseMacosList(arena, text, &problem) catch |err| switch (err) {
        error.OutOfMemory => return err,
        error.BadLine => return .{ .bad = try std.fmt.allocPrint(arena, "tools/merge_gate_macos_paths.txt:{d}: {s}", .{ problem.line_no, problem.text }) },
    };
    for (paths) |p| for (list.patterns) |*e| if (globMatch(e.text, p))
        return .{ .required = try std.fmt.allocPrint(arena, "{s} ({s}: {s})", .{ p, e.text, e.why }) };
    if (list.tokens.len == 0) return .not_required;
    const reads = for (paths) |p| {
        if (tokenRuleReads(p)) break true;
    } else false;
    if (!reads) return .not_required;
    const diff = (try git.run(arena, &.{ "diff", "-U0", "--no-color", "--no-ext-diff", "--no-renames", "--src-prefix=a/", "--dst-prefix=b/", base, tip })) orelse
        return .{ .required = "the branch's diff cannot be read, so whether it touches macOS-specific code cannot be told" };
    if (tokenInDiff(list, diff)) |hit| return .{ .required = try std.fmt.allocPrint(arena, "{s} names {s} ({s}): {s}", .{ hit.path, hit.entry.text, hit.entry.why, mem.trim(u8, hit.line[0..@min(hit.line.len, 160)], " ") }) };
    return .not_required;
}

/// The files test-verify must name: every changed tests/**/*_test.zig, and
/// every changed tools/**/*.zig or tests/wpt_runner/*.zig that declares a
/// test - but the launcher's own (`exempt`, [ruling gatefix2-3]).
pub const VerifyNeed = struct {
    files: []const []const u8,
    exempt: []const []const u8,
};

pub fn verifyNeed(arena: Allocator, git: Git, base: []const u8, tip: []const u8) !VerifyNeed {
    var files: std.ArrayList([]const u8) = .empty;
    var exempt: std.ArrayList([]const u8) = .empty;
    for (try git.names(arena, base, tip, "AMR")) |p| {
        if (isTestFilePath(p)) {
            try files.append(arena, p);
        } else if (isTestHostPath(p)) {
            if (try git.show(arena, tip, p)) |text| if (hasTestBlock(text)) {
                if (isVerifyExempt(p)) try exempt.append(arena, p) else try files.append(arena, p);
            };
        }
    }
    return .{ .files = files.items, .exempt = exempt.items };
}

/// What a lane's test-verify runs must name and where they run
/// (`merge_gate --verify-plan`).
pub fn writeVerifyPlan(arena: Allocator, w: *Io.Writer, git: Git, tip_rev: []const u8, main_ref: []const u8, policy: CostPolicy) !void {
    const tip = (try git.resolve(arena, tip_rev)) orelse return w.print("merge_gate --verify-plan: {s} is no commit here\n", .{tip_rev});
    const base = (try git.mergeBase(arena, tip, main_ref)) orelse return w.print("merge_gate --verify-plan: {s} has no merge base with {s}\n", .{ tip, main_ref });
    const paths = try git.names(arena, base, tip, null);
    try w.print("verify plan: tip {s}, merge base {s} with {s}: {d} paths changed\n", .{ tip[0..10], base[0..10], main_ref, paths.len });
    const need = try verifyNeed(arena, git, base, tip);
    for (need.exempt) |p| try w.print("  {s} is exempt ([ruling gatefix2-3]): the launcher cannot verify itself\n", .{p});
    if (need.files.len == 0) return w.print("verify: not required (the branch adds or changes no test file)\n", .{});
    try w.print("verify files: {d}\n", .{need.files.len});
    try w.print("test-verify (plain): linux and macos\n", .{});
    switch (try deriveMacosTsan(arena, git, base, tip, paths, policy)) {
        .bad => |why| try w.print("test-verify -Dsanitize-thread: linux and macos (the macOS list at the merge base does not read: {s})\n", .{why}),
        .required => |why| try w.print("test-verify -Dsanitize-thread: linux and macos (macos required - {s})\n", .{why}),
        .not_required => try w.print("test-verify -Dsanitize-thread: linux; macos not required (the diff touches no macOS-specific code: tools/merge_gate_macos_paths.txt at the merge base)\n", .{}),
    }
    try w.print("options: -Dverify-files={s}\n", .{try mem.join(arena, ",", need.files)});
}

// ---------------------------------------------------------------------------
// The merge train (the user's decision of 2026-12-14 2:23 PM ET, "1 yes";
// lane gate2, [ruling gate2-1]). When several lanes are ready, the
// integrator merges their tips onto main in one tree - the train - and runs
// the macOS native gate (test, test-browser, the wpt-runner build), macOS
// plain test-verify (-Dverify-files naming every member's changed tests:
// main's addition to the decision) and the release smoke ONCE there. That
// evidence counts for every member, because the train's tree is exactly the
// tree that merges: main fast-forwards to it. Each member's Linux gates,
// verify under ThreadSanitizer, check-cross-links, A/B and cost pair stay
// its own, at its own tip. Start with pairs (`train_max_members`); a red
// train is split and re-run (docs/agents/working-on-crane.md, "The merge
// train").
//
// merge_gate learns of a train from a `train.txt` in the member's evidence
// (the integrator copies the train's directory - train.txt and the train's
// crane-remote logs - into each member's evidence):
//
//   train <the train tree's full commit id>
//   member <lane> <its tip's full commit id>     (one line per member)
//
// and believes it only as far as git shows it (`checkTrain`): the lane is a
// member with exactly this tip; every member's tip is in the train tree;
// main is an ancestor of the train tree (main moved past it: the train is
// not the tree that merges); the train is main plus its members and nothing
// else (every path that differs between main and the train is a member's,
// and none of a member's paths differs between its tip and the train); the
// members' files are disjoint, and their WPT areas (each one's A/B plan from
// the A/B map at the merge base, `abAreasOverlap`); a pair at most. Docs
// (`isDocsPath`) are no gate's, and no part of those file checks: the merge
// commits add the members' lessons index lines, and two members may each
// change a section of one AGENTS.md. A run
// stands from a train only at exactly its tree, and only for the kinds
// `inTrainScope` names.

/// "Start with pairs" (the user, 2026-12-14). Raising it is main's ruling.
pub const train_max_members = 2;

pub const TrainMember = struct { lane: []const u8, tip: []const u8 };

pub const Train = struct {
    tree: []const u8,
    members: []const TrainMember,
};

pub const ParsedTrain = union(enum) { ok: Train, bad: []const u8 };

pub fn parseTrain(arena: Allocator, text: []const u8) !ParsedTrain {
    var tree: ?[]const u8 = null;
    var members: std.ArrayList(TrainMember) = .empty;
    var lines = mem.splitScalar(u8, text, '\n');
    var n: usize = 0;
    while (lines.next()) |raw| {
        n += 1;
        const l = mem.trim(u8, raw, " \t\r");
        if (l.len == 0 or l[0] == '#') continue;
        var words = mem.tokenizeAny(u8, l, " \t");
        const keyword = words.next().?;
        var rest: [2][]const u8 = .{ "", "" };
        var count: usize = 0;
        while (words.next()) |w| {
            if (count < rest.len) rest[count] = w;
            count += 1;
        }
        if (mem.eql(u8, keyword, "train")) {
            if (count != 1 or !isFullSha(rest[0])) return .{ .bad = try std.fmt.allocPrint(arena, "line {d}: `train <tree>` takes the train tree's full commit id: {s}", .{ n, l }) };
            if (tree != null) return .{ .bad = try std.fmt.allocPrint(arena, "line {d}: a second `train` line", .{n}) };
            tree = rest[0];
        } else if (mem.eql(u8, keyword, "member")) {
            if (count != 2 or !isFullSha(rest[1])) return .{ .bad = try std.fmt.allocPrint(arena, "line {d}: `member <lane> <tip>` takes the lane and its tip's full commit id: {s}", .{ n, l }) };
            for (members.items) |m| if (mem.eql(u8, m.lane, rest[0]))
                return .{ .bad = try std.fmt.allocPrint(arena, "line {d}: {s} is a member twice", .{ n, rest[0] }) };
            try members.append(arena, .{ .lane = rest[0], .tip = rest[1] });
        } else return .{ .bad = try std.fmt.allocPrint(arena, "line {d}: neither `train <tree>` nor `member <lane> <tip>`: {s}", .{ n, l }) };
    }
    const t = tree orelse return .{ .bad = "no `train <tree>` line" };
    if (members.items.len == 0) return .{ .bad = "no `member <lane> <tip>` line" };
    return .{ .ok = .{ .tree = t, .members = members.items } };
}

pub const TrainFile = struct { path: []const u8, parsed: ParsedTrain };

/// Whether a run of `kind` on `os` may stand from a train: the macOS native
/// gate, macOS plain test-verify and the release smoke ([ruling gate2-1]).
pub fn inTrainScope(kind: NativeKind, os: ?Os) bool {
    const o = os orelse return false;
    if (o != .macos) return false;
    return switch (kind) {
        .test_all, .test_browser, .wpt_runner, .verify_plain, .smoke => true,
        .verify_tsan, .cross_links => false,
    };
}

/// Whether two WPT areas meet: the same directory or file, or one under the
/// other ("dom" takes "dom/nodes", not "domparsing").
fn areasMeet(x: []const u8, y: []const u8) bool {
    const a = mem.trim(u8, x, "/");
    const b = mem.trim(u8, y, "/");
    return mem.eql(u8, a, b) or ab_dirs.under(a, b) or ab_dirs.under(b, a);
}

/// Why two members' A/B plans (`deriveAb`) share a WPT area, or null: a
/// WIDE plan meets every plan that needs an A/B; else a directory or a
/// changed Crane test of one meets one of the other's. A plan that needs no
/// A/B, or the sample alone, has no area of its own.
pub fn abAreasOverlap(arena: Allocator, a_lane: []const u8, a: ab_dirs.Plan, b_lane: []const u8, b: ab_dirs.Plan) !?[]const u8 {
    if (!a.required() or !b.required()) return null;
    if (a.wide) return try std.fmt.allocPrint(arena, "{s}'s A/B is the whole worklist (a WIDE path)", .{a_lane});
    if (b.wide) return try std.fmt.allocPrint(arena, "{s}'s A/B is the whole worklist (a WIDE path)", .{b_lane});
    for ([_][]const []const u8{ a.dirs, a.crane }) |xs| for (xs) |x| {
        for ([_][]const []const u8{ b.dirs, b.crane }) |ys| for (ys) |y| {
            if (areasMeet(x, y)) return try std.fmt.allocPrint(arena, "{s}'s {s} and {s}'s {s}", .{ a_lane, x, b_lane, y });
        };
    };
    return null;
}

/// A train as it stands for the lane being gated (`checkTrain`).
pub const TrainStanding = struct {
    file: []const u8,
    /// The train tree, resolved (as written when it is no commit here).
    tree: []const u8,
    /// Null: it stands; else why it counts for no gate of the lane.
    problem: ?[]const u8,
    /// How a run at its tree stands (the OK lines).
    how: []const u8 = "",
    /// What git showed it is (the NOTE line).
    detail: []const u8 = "",
    /// Every member's changed paths: a FLAKY's test file is checked
    /// against them, not the lane's alone.
    paths: PathSet = .empty,
};

/// `set`'s paths, sorted: a report names the same path on every machine.
fn sortedPaths(arena: Allocator, set: PathSet) ![]const []const u8 {
    var list: std.ArrayList([]const u8) = .empty;
    var it = set.keyIterator();
    while (it.next()) |k| try list.append(arena, k.*);
    mem.sort([]const u8, list.items, {}, struct {
        fn lt(_: void, x: []const u8, y: []const u8) bool {
            return mem.lessThan(u8, x, y);
        }
    }.lt);
    return list.items;
}

/// Train `t` (from `file`) checked against git for `lane` at the context's
/// tip.
pub fn checkTrain(c: *Context, t: Train, file: []const u8, lane: []const u8, policy: CostPolicy) !TrainStanding {
    const a = c.arena;
    var out: TrainStanding = .{ .file = file, .tree = t.tree, .problem = null };
    var members_text: std.ArrayList(u8) = .empty;
    for (t.members, 0..) |m, k| try members_text.print(a, "{s}{s} {s}", .{ if (k > 0) ", " else "", m.lane, m.tip[0..@min(10, m.tip.len)] });
    const tree = (try c.git.resolve(a, t.tree)) orelse {
        out.problem = try std.fmt.allocPrint(a, "names {s}, which is no commit here", .{t.tree});
        return out;
    };
    out.tree = tree;
    if (t.members.len > train_max_members) {
        out.problem = try std.fmt.allocPrint(a, "{d} members: a train holds at most {d} (\"start with pairs\", the user's decision of 2026-12-14; [ruling gate2-1])", .{ t.members.len, train_max_members });
        return out;
    }
    const me = for (t.members) |m| {
        if (mem.eql(u8, m.lane, lane)) break m;
    } else {
        out.problem = try std.fmt.allocPrint(a, "{s} is not a member (members: {s})", .{ lane, members_text.items });
        return out;
    };
    const my_tip = (try c.git.resolve(a, me.tip)) orelse me.tip;
    if (!mem.eql(u8, my_tip, c.tip)) {
        out.problem = try std.fmt.allocPrint(a, "its member line names {s} for {s}, not the tip {s}: the train merges that tip, not this one", .{ me.tip[0..@min(10, me.tip.len)], lane, c.tip[0..10] });
        return out;
    }
    // Each member's tip is in the train tree.
    var tips: std.ArrayList([]const u8) = .empty;
    for (t.members) |m| {
        const tip = (try c.git.resolve(a, m.tip)) orelse {
            out.problem = try std.fmt.allocPrint(a, "{s}'s tip {s} is no commit here", .{ m.lane, m.tip[0..10] });
            return out;
        };
        if (!try c.git.isAncestor(a, tip, tree)) {
            out.problem = try std.fmt.allocPrint(a, "{s}'s tip {s} is not in the train tree", .{ m.lane, tip[0..10] });
            return out;
        }
        try tips.append(a, tip);
    }
    // Main has not moved past it: main fast-forwards to the train tree.
    if (!try c.git.isAncestor(a, c.main_ref, tree)) {
        out.problem = try std.fmt.allocPrint(a, "{s} is not an ancestor of the train tree: main moved after the train was built, so the train is not the tree that merges (rebuild it on main and run its gates again)", .{c.main_ref});
        return out;
    }
    // The members' files are disjoint. Docs are no gate's (`isDocsPath`:
    // every kind of evidence stands across them), so two members may share
    // one - an AGENTS.md section each - and the merge commits may add their
    // own: the integrator writes each member's lessons index line in its
    // merge commit (10 of main's last 12 merges did, 2026-12-14).
    var owner: std.StringHashMapUnmanaged([]const u8) = .empty;
    var member_paths: std.ArrayList([]const []const u8) = .empty;
    for (t.members, tips.items) |m, tip| {
        const paths = try sortedPaths(a, try c.laneSet(tip));
        try member_paths.append(a, paths);
        for (paths) |p| {
            try out.paths.put(a, p, {});
            if (isDocsPath(p)) continue;
            const gop = try owner.getOrPut(a, p);
            if (gop.found_existing) {
                out.problem = try std.fmt.allocPrint(a, "{s} is changed by both {s} and {s}: a train's members change disjoint files", .{ p, gop.value_ptr.*, m.lane });
                return out;
            }
            gop.value_ptr.* = m.lane;
        }
    }
    // The train is main plus its members, and nothing else but docs.
    var docs_added: usize = 0;
    for (try c.git.names(a, c.main_ref, tree, null)) |p| {
        if (isDocsPath(p)) {
            if (!out.paths.contains(p)) docs_added += 1;
            continue;
        }
        if (!owner.contains(p)) {
            out.problem = try std.fmt.allocPrint(a, "{s} differs between main and the train tree, and no member changes it: the train is not main plus its members", .{p});
            return out;
        }
    }
    for (t.members, tips.items) |m, tip| {
        const set = try c.laneSet(tip);
        for (try c.git.names(a, tip, tree, null)) |p| if (set.contains(p) and !isDocsPath(p)) {
            out.problem = try std.fmt.allocPrint(a, "{s}, a file {s} changes, differs between its tip and the train tree (main changed it too, or the train's merge did): merge main into {s} and rebuild the train", .{ p, m.lane, m.lane });
            return out;
        };
    }
    // Their WPT areas are disjoint.
    var areas: []const u8 = "their WPT areas disjoint";
    if (policy.ab_dirs == null) areas = "no A/B map at the merge base: WPT areas not compared" else {
        var plans: std.ArrayList(ab_dirs.Plan) = .empty;
        for (t.members, tips.items, member_paths.items) |m, tip, paths| {
            const base = (try c.git.mergeBase(a, tip, c.main_ref)) orelse {
                out.problem = try std.fmt.allocPrint(a, "{s}'s tip {s} has no merge base with {s}", .{ m.lane, tip[0..10], c.main_ref });
                return out;
            };
            switch (try deriveAb(a, c.git, base, tip, paths, policy)) {
                .unmapped => {},
                .bad => |why| {
                    out.problem = try std.fmt.allocPrint(a, "{s}'s WPT areas cannot be read: {s}", .{ m.lane, why });
                    return out;
                },
                .none => |p| try plans.append(a, p),
                .need => |n| try plans.append(a, n.plan),
            }
        }
        if (plans.items.len == t.members.len) for (plans.items, 0..) |p, i| for (plans.items[i + 1 ..], i + 1..) |q, j| {
            if (try abAreasOverlap(a, t.members[i].lane, p, t.members[j].lane, q)) |why| {
                out.problem = try std.fmt.allocPrint(a, "the members' WPT areas overlap: {s}", .{why});
                return out;
            }
        };
    }
    out.how = try std.fmt.allocPrint(a, "the train {s} (members {s}): the tree that merges", .{ tree[0..10], members_text.items });
    out.detail = try std.fmt.allocPrint(a, "{s} plus its members, their files disjoint (docs, which no gate reads, aside: {d} docs path(s) no member changes, as the lessons index lines the merge commits add); {s}", .{ c.main_ref, docs_added, areas });
    return out;
}

pub fn check(arena: Allocator, git: Git, opts: Options, ev: Evidence, held: []const u8, policy: CostPolicy) !Report {
    const hot_text = policy.hot;
    var report: Report = .{ .arena = arena };
    const tip = (try git.resolve(arena, opts.tip)) orelse {
        try report.refused("tip: {s} is no commit here", .{opts.tip});
        return report;
    };
    const tip_base = (try git.mergeBase(arena, tip, opts.main_ref)) orelse {
        try report.refused("tip: {s} has no merge base with {s}", .{ tip, opts.main_ref });
        return report;
    };
    var ctx: Context = .{ .arena = arena, .git = git, .tip = tip, .main_ref = opts.main_ref, .tip_base = tip_base, .lane_at_tip = .empty, .rulings = ev.rulings, .held = held, .issues = opts.issues };
    const lane_paths = try git.names(arena, tip_base, tip, null);
    for (lane_paths) |p| try ctx.lane_at_tip.put(arena, p, {});
    try report.note("lane {s} tip {s}, merge base with {s} {s}: {d} paths changed", .{ opts.lane, tip, opts.main_ref, tip_base[0..10], lane_paths.len });
    for (ev.ignored) |x| try report.note("ignored {s}", .{x});
    for (ev.bad_rulings) |x| try report.refused("{s}", .{x});
    // An `evidence-stands` ruling covers a file of the lane's that main's
    // merge changed, never a test file or a gate data file: those need their
    // own runs whoever changed them ([ruling tools2-1]).
    for (ev.rulings) |*r| {
        if (r.kind != .@"evidence-stands") continue;
        const key = EvidenceStands.parse(r.key) orelse continue;
        if (!isTestFilePath(key.path) and gateData(key.path) == null) continue;
        r.used = true;
        try report.refused("ruling {s}: rulings.txt:{d}: evidence-stands never covers a test file or a gate data file: {s} needs its own run", .{ r.id, r.line_no, key.path });
    }

    // 0. Merge trains (lane gate2, [ruling gate2-1]): each train.txt,
    // believed only as far as git shows it.
    var train_list: std.ArrayList(TrainStanding) = .empty;
    for (ev.trains) |tf| switch (tf.parsed) {
        .bad => |why| try report.refused("train file {s}: {s}", .{ tf.path, why }),
        .ok => |t| {
            const ts = try checkTrain(&ctx, t, tf.path, opts.lane, policy);
            const short = ts.tree[0..@min(10, ts.tree.len)];
            if (ts.problem) |p| {
                try report.note("train {s} ({s}): counts for no gate of {s}: {s}", .{ short, tf.path, opts.lane, p });
            } else try report.note("train {s} ({s}): {s}; stands for {s}'s macOS native gate, its macOS plain test-verify and the release smoke ({s})", .{ short, tf.path, ts.how, opts.lane, ts.detail });
            try train_list.append(arena, ts);
        },
    };
    ctx.trains = train_list.items;

    // 1. Native gates and the smoke, per OS.
    const Need = struct { kind: NativeKind, os: ?Os };
    var needs: std.ArrayList(Need) = .empty;
    try needs.append(arena, .{ .kind = .smoke, .os = .macos });
    for ([_]Os{ .macos, .linux }) |os| for ([_]NativeKind{ .test_all, .test_browser, .wpt_runner }) |k| try needs.append(arena, .{ .kind = k, .os = os });
    // Verify: the changed test files.
    const verify_need = try verifyNeed(arena, git, tip_base, tip);
    for (verify_need.exempt) |p| try report.note("verify: {s} is exempt ([ruling gatefix2-3]): the launcher cannot verify itself - its own tests (own_tests) run outside launch.test_exes and ThreadSanitizer; they still run in zig build test", .{p});
    const changed_tests = verify_need.files;
    if (changed_tests.len > 0) {
        try report.note("verify needs: {s}", .{try mem.join(arena, ",", changed_tests)});
        // Plain on both OSes; under ThreadSanitizer on Linux, and on macOS
        // only for a macOS-specific diff (the user's decision of 2026-12-14,
        // "4 yes"; [ruling gate2-1]).
        const macos_tsan = switch (try deriveMacosTsan(arena, git, tip_base, tip, lane_paths, policy)) {
            .bad => |why| blk: {
                try report.refused("verify: the macOS list at the merge base does not read: {s}; TSan verify on macOS is required until it does", .{why});
                break :blk true;
            },
            .required => |why| blk: {
                try report.note("verify: TSan on macOS required - {s}", .{why});
                break :blk true;
            },
            .not_required => blk: {
                try report.note("verify: TSan on macOS not required: the diff touches no macOS-specific code (tools/merge_gate_macos_paths.txt at the merge base); TSan on Linux satisfies it (the user's decision of 2026-12-14, \"4 yes\")", .{});
                break :blk false;
            },
        };
        try needs.append(arena, .{ .kind = .verify_plain, .os = .macos });
        if (macos_tsan) try needs.append(arena, .{ .kind = .verify_tsan, .os = .macos });
        try needs.append(arena, .{ .kind = .verify_plain, .os = .linux });
        try needs.append(arena, .{ .kind = .verify_tsan, .os = .linux });
    } else try report.note("verify: the branch adds or changes no test file (tests/**/*_test.zig, or a tools/**/*.zig or tests/wpt_runner/*.zig with test blocks)", .{});
    // The gate of each need (lane mgfix1): of the runs of its kind on its OS
    // that are a gate of that kind (`Item.shape`: a red - a narrowed run,
    // failing as it should - is not one, nor a console frozen for a cost
    // pair) and whose tree stands for the tip, the NEWEST - by the job's own
    // stamp, then its place in the job - decides, however it ended: an older
    // run that passed does not hide a newer one that failed. With no such
    // run, the newest other run says why none counts. sweep414 (2026-12-12):
    // the first refused log in the folder's order was quoted, a red, and it
    // hid the real gate log's refusal.
    for (needs.items) |need| {
        const kind_text = kindName(need.kind);
        const os_text = if (need.os) |o| @tagName(o) else "any";
        var gate: ?Item = null;
        var gate_how: []const u8 = "";
        var runs: u32 = 0;
        var nearest: ?[]const u8 = null;
        var nearest_stamp: u64 = 0;
        for (ev.items) |cand| {
            if (cand.kind != need.kind or !osMatches(need.os, cand.os)) continue;
            const not_gate: ?[]const u8 = blk: {
                if (cand.shape) |sh| break :blk sh;
                if (need.kind == .verify_plain or need.kind == .verify_tsan) for (changed_tests) |t| {
                    const covered = for (cand.verify_files) |v| {
                        if (mem.eql(u8, v, t)) break true;
                    } else false;
                    if (!covered) break :blk try std.fmt.allocPrint(arena, "its -Dverify-files does not name {s}", .{t});
                };
                const st = try ctx.standingOf(cand);
                if (st.problem) |p| break :blk p;
                runs += 1;
                const newer = if (gate) |g| cand.stamp > g.stamp or (cand.stamp == g.stamp and mem.eql(u8, cand.file, g.file) and cand.order > g.order) else true;
                if (newer) {
                    gate = cand;
                    gate_how = st.how;
                }
                break :blk null;
            };
            if (not_gate) |w| if (nearest == null or cand.stamp > nearest_stamp) {
                nearest = try std.fmt.allocPrint(arena, "{s}: {s}", .{ cand.file, w });
                nearest_stamp = cand.stamp;
            };
        }
        const it = gate orelse {
            try report.missing("{s} on {s}: {s}", .{ kind_text, os_text, nearest orelse "no log of it in the evidence directory" });
            continue;
        };
        const decides: []const u8 = if (runs > 1) try std.fmt.allocPrint(arena, " (the newest of {d} runs whose tree stands: the newest decides)", .{runs}) else "";
        if (it.problem) |p| {
            try report.missing("{s} on {s}: {s}: {s}{s}", .{ kind_text, os_text, it.file, p, decides });
            continue;
        }
        // A run whose only failures are FLAKY verdicts: each needs a
        // `flaky` ruling that holds (GitHub #210).
        var flaky_lines: []const []const u8 = &.{};
        if (it.flaky.len > 0) {
            const fr = try ctx.flakyRuled(it);
            if (fr.problem) |p| {
                try report.missing("{s} on {s}: {s}: {s}{s}", .{ kind_text, os_text, it.file, p, decides });
                continue;
            }
            flaky_lines = fr.lines;
        }
        var floor_line: ?[]const u8 = null;
        if (need.kind == .test_all) if (need.os) |os| {
            // Queue 284's per-suite floor, against what main's tree had run
            // at this run's own merge base (queue 336). Where that base has
            // no reference, or the run has no base, the tip's base decides
            // as it always did ([ruling infra2-18]): the fallback refuses
            // what it refused, and never passes a run unchecked.
            const run_base = try floorBase(arena, git, it.tree, opts.main_ref, tip_base);
            const run_ref = try floorReference(arena, git, run_base, ev.floor, os);
            const reference = run_ref orelse if (!mem.eql(u8, run_base, tip_base)) try floorReference(arena, git, tip_base, ev.floor, os) else null;
            if (reference) |ref| {
                const fc = try floorProblem(&ctx, it, ref, run_base);
                if (fc.problem) |p| {
                    try report.missing("{s} on {s}: {s}: {s}{s}", .{ kind_text, os_text, it.file, p, decides });
                    continue;
                }
                floor_line = if (fc.moved.len == 0)
                    try std.fmt.allocPrint(arena, "per-suite floor: {d} suites of {s} (tree {s}) all ran here, each within max(3, 5%) of its count", .{ ref.suites.len, ref.file, ref.tree[0..@min(10, ref.tree.len)] })
                else
                    try std.fmt.allocPrint(arena, "per-suite floor: {d} suites of {s} (tree {s}): each ran here within max(3, 5%) of its count, or moved, left the build or retired tests{s}", .{ ref.suites.len, ref.file, ref.tree[0..@min(10, ref.tree.len)], fc.moved });
            } else try report.note("per-suite floor on {s}: no reference run (another lane's passing random-seed test run at an ancestor of {s}'s merge base {s}): not checked", .{ @tagName(os), it.file, run_base[0..@min(10, run_base.len)] });
        };
        try report.ok("{s} on {s}: {s}, {s}{s}", .{ kind_text, os_text, it.file, gate_how, decides });
        for (it.shown) |sl| {
            try report.ok("  {s}", .{sl});
            try report.quote(try std.fmt.allocPrint(arena, "{s} ({s}): {s}", .{ kind_text, os_text, sl }));
        }
        if (floor_line) |sl| {
            try report.ok("  {s}", .{sl});
            try report.quote(try std.fmt.allocPrint(arena, "{s} ({s}): {s}", .{ kind_text, os_text, sl }));
        }
        for (flaky_lines) |sl| {
            try report.ok("  {s}", .{sl});
            try report.quote(try std.fmt.allocPrint(arena, "{s} ({s}): {s}", .{ kind_text, os_text, sl }));
        }
    }

    // 1b. A release build's graph (queue 244, [ruling infra1-2]): every
    // release target's check-cross-links on its builder's OS.
    const build_zig = (try git.show(arena, tip, "build.zig")) orelse "";
    const build_imports = try buildImports(arena, build_zig);
    var graph_paths: std.ArrayList([]const u8) = .empty;
    for (lane_paths) |p| if (changesBuildGraph(p, build_imports)) try graph_paths.append(arena, p);
    if (graph_paths.items.len == 0) {
        try report.note("check-cross-links: not required (the branch changes no file of a release build's graph)", .{});
    } else {
        try report.note("check-cross-links needs: {s}", .{try mem.join(arena, ",", graph_paths.items)});
        for (release_targets.all) |t| {
            const os: Os = switch (t.builder) {
                .linux => .linux,
                .macos => .macos,
            };
            const want = try release_targets.checkArgs(arena, t);
            const target_arg = want[0]["-Dtarget=".len..];
            var nearest: ?[]const u8 = null;
            var accepted = false;
            for (ev.items) |it| {
                if (it.kind != .cross_links or !osMatches(os, it.os)) continue;
                const it_target = it.target orelse continue;
                if (!mem.eql(u8, it_target, target_arg)) continue;
                if (it.problem) |p| {
                    if (nearest == null) nearest = try std.fmt.allocPrint(arena, "{s}: {s}", .{ it.file, p });
                    continue;
                }
                const lacking: ?[]const u8 = for (want) |w| {
                    const has = for (it.args) |a| {
                        if (mem.eql(u8, a, w)) break true;
                    } else false;
                    if (!has) break w;
                } else null;
                if (lacking) |w| {
                    if (nearest == null) nearest = try std.fmt.allocPrint(arena, "{s}: its arguments lack {s}", .{ it.file, w });
                    continue;
                }
                const st = try ctx.standing(it.tree, reachOf(it.kind), .initOne(.native));
                if (st.problem) |p| {
                    if (nearest == null) nearest = try std.fmt.allocPrint(arena, "{s}: {s}", .{ it.file, p });
                    continue;
                }
                accepted = true;
                try report.ok("{s} for {s} on {t}: {s}, {s}", .{ kindName(.cross_links), t.name, os, it.file, st.how });
                for (it.shown) |s| {
                    try report.ok("  {s}", .{s});
                    try report.quote(try std.fmt.allocPrint(arena, "{s} for {s} ({t}): {s}", .{ kindName(.cross_links), t.name, os, s }));
                }
                break;
            }
            if (!accepted) try report.missing("{s} for {s} on {t}: {s}; run: zig build check-cross-links {s} -j2 --summary line", .{ kindName(.cross_links), t.name, os, nearest orelse "no log of it in the evidence directory", try mem.join(arena, " ", want) });
        }
    }

    // 1c. The red (lane mgred1, GitHub #594): a code change's test failed
    // before the fix and passes at the tip.
    try checkRed(&ctx, ev, lane_paths, policy, &report);

    // Known timing-bound results, at the merge base like the hot-path list.
    const tb = try parseTimingBound(arena, (try git.show(arena, tip_base, "tools/wpt_loss_dispositions.txt")) orelse "", (try git.show(arena, tip_base, "tools/wpt_build_differences.txt")) orelse "");

    // 2. The A/B and the bug-finding gate. The A/B map at the merge base
    // says which files its list must hold (lane abfast1, [ruling abfast1-3]).
    const ab_need = try deriveAb(arena, git, tip_base, tip, lane_paths, policy);
    switch (ab_need) {
        .unmapped => {},
        .bad => |why| try report.refused("A/B map: {s}", .{why}),
        .none => try report.note("A/B: not required (no path tools/merge_gate_ab_dirs.txt names changed)", .{}),
        .need => |n| {
            for (n.plan.hits) |h| try report.note("A/B: {s} -> {s} (line {d}): {s}", .{ h.path, h.pattern, h.line_no, try reachText(arena, h.reach) });
            try report.note("A/B: its list must hold {d} files ({s})", .{ n.required.len, try abScope(arena, n.plan, null) });
        },
    }
    // Per-file `ab-waived` rulings (lane mgred1): each binds, as any
    // waiver, to the tree main ruled it for; one that binds nowhere is
    // refused here, once.
    var ab_file_waivers: AbFileWaivers = .empty;
    for (ev.rulings) |*r| {
        if (r.kind != .@"ab-waived" or mem.eql(u8, r.key, "*") or ab_file_waivers.contains(r.key)) continue;
        const hit = try waiverFind(&ctx, .@"ab-waived", r.key, .{ .tip = .runner });
        switch (hit) {
            .none => {},
            .binds => try ab_file_waivers.put(arena, r.key, hit),
            .refused => |f| {
                markWaivers(&ctx, .@"ab-waived", r.key, null);
                try reportWaiverRefused(&report, .@"ab-waived", f);
            },
        }
    }
    var ab_ok: ?AbRun = null;
    var ab_nearest: ?[]const u8 = null;
    for (ev.abs) |run| {
        const why: ?[]const u8 = blk: {
            if (run.compare.header == null) break :blk "no `==== THE A/B` block";
            if (run.end == null) break :blk "no `A/B END` line: the A/B did not finish";
            if (run.exit) |e| if (e > 1) break :blk try std.fmt.allocPrint(arena, "wpt_ab exited {d} (2 input, 3 stopped, 4 incomplete): no verdict", .{e});
            if (!run.hasStep("ab") or !run.hasStep("bug")) break :blk "its steps do not include both ab and bug";
            if (!run.compare.reconciled()) break :blk try std.fmt.allocPrint(arena, "NOT RECONCILED: the block declares {?d} files and {?d} subtests that changed, {s} lists {d} and {d} (a cut log head? give ab-compare.txt)", .{ run.compare.declared_files, run.compare.declared_subs, run.compare_file, run.compare.files.len, run.compare.subs.len });
            if (run.bug.gate == null or run.bug.differences == null or run.bug.build_compare == null) break :blk try std.fmt.allocPrint(arena, "{s} lacks wpt_build_compare's `bug-finding gate:`, `differences:` or `build compare:` line", .{run.bug_file});
            const st = try ctx.standing(run.compare.tip, .runner, .initOne(.ab));
            if (st.problem) |p| break :blk p;
            // An A/B made before the map is held to the rules it was made under.
            if (!try abPredatesMap(arena, git, run)) {
                if (ab_need == .need) if (try abListProblem(arena, run, try abRunNeed(arena, git, ab_need.need, run), &ab_file_waivers)) |p| break :blk p;
                if ((try abBaseStanding(arena, git, run, opts.main_ref)).problem) |p| if (abBaseRuling(ev.rulings, held, run) == null) break :blk p;
            }
            break :blk null;
        };
        if (why) |w| {
            if (ab_nearest == null) ab_nearest = try std.fmt.allocPrint(arena, "{s}: {s}", .{ run.file, w });
            continue;
        }
        ab_ok = run;
        break;
    }
    if (ab_ok) |run| {
        const st = try ctx.standing(run.compare.tip, .runner, .initOne(.ab));
        try report.ok("A/B: {s}, tip {s}", .{ run.file, st.how });
        try report.ok("  {s}:{d}: {s}", .{ run.compare_file, run.compare.header.?.line_no, run.compare.header.?.line });
        try report.ok("  {s}:{d}: {s}", .{ run.file, run.end.?.line_no, run.end.?.line });
        const legacy = try abPredatesMap(arena, git, run);
        const base_st = try abBaseStanding(arena, git, run, opts.main_ref);
        if (legacy) {
            try report.note("A/B: {s} predates the A/B map (its tip {s} has no tools/merge_gate_ab_dirs.txt): its list and base are checked by hand, as before ([ruling abfast1-11])", .{ run.file, run.compare.tip });
        } else if (base_st.problem) |p| {
            const r = abBaseRuling(ev.rulings, held, run).?;
            r.used = true;
            try report.ok("A/B base: {s} stands by [ruling {s}]: {s} (without it: {s})", .{ run.compare.base, r.id, AbBaseKey.parse(r.key).?.reason, p });
        } else try report.ok("A/B base: {s}", .{base_st.how});
        if (ab_need == .need and !legacy) {
            const run_need = try abRunNeed(arena, git, ab_need.need, run);
            if (run_need.left.len > 0) try report.note("A/B list: {d} worklist file{s} main added after the A/B's tip {s} lie{s} outside the lane's areas and {s} not required ([ruling mgpair1-1]: main's own lane gated {s}): {s}", .{ run_need.left.len, if (run_need.left.len == 1) "" else "s", run_need.at.?, if (run_need.left.len == 1) "s" else "", if (run_need.left.len == 1) "is" else "are", if (run_need.left.len == 1) "it" else "them", try someOf(arena, run_need.left, 12) });
            var have: std.StringHashMapUnmanaged(void) = .empty;
            for (run.list orelse &.{}) |x| try have.put(arena, x, {});
            var waived_n: usize = 0;
            for (run_need.required) |f| {
                if (have.contains(f)) continue;
                const b = (ab_file_waivers.get(f) orelse continue).binds;
                waived_n += 1;
                markWaivers(&ctx, .@"ab-waived", f, b.ruling);
                try report.ok("A/B list: {s} is not in {s}, waived by ruling {s} (ab-waived {s}) for {s}, {s}: {s}", .{ f, run.list_file, b.ruling.id, f, b.tree, b.how, b.src[0..@min(b.src.len, 240)] });
                try report.quote(try std.fmt.allocPrint(arena, "A/B list: {s} waived by [ruling {s}]", .{ f, b.ruling.id }));
            }
            if (waived_n == 0) {
                try report.ok("A/B list: {s} holds the {d} files the diff needs ({s})", .{ run.list_file, run_need.required.len, try abScope(arena, run_need.plan, run_need.at) });
            } else try report.ok("A/B list: {s} holds {d} of the {d} files the diff needs ({s}); {d} waived file by file above", .{ run.list_file, run_need.required.len - waived_n, run_need.required.len, try abScope(arena, run_need.plan, run_need.at), waived_n });
        }
        try report.quote(try std.fmt.allocPrint(arena, "A/B: {s}", .{run.compare.header.?.line}));
        var lost_files: u32 = 0;
        var lost_subs: u32 = 0;
        var known: u32 = 0;
        for (run.compare.files) |f| {
            if (!(f.lost() or f.newly_blocking or f.newCrash())) continue;
            // A lost subtest count of a timing-bound file, its status
            // unchanged: never a status change (a new crash, timeout or
            // error). A one-subtest file whose flip leaves it OK with none
            // passing is newly blocking and still only the flip.
            if (mem.eql(u8, f.base_status, f.tip_status)) {
                // Known when the file is timing-bound, or when every subtest
                // it lost is a known flip (and it lost at least one).
                var why = try tb.explain(arena, f.path, null);
                if (why == null) {
                    var lost_here: usize = 0;
                    var known_here: usize = 0;
                    var last_why: ?[]const u8 = null;
                    for (run.compare.subs) |s| if (s.lost() and mem.eql(u8, testPathBody(s.test_id), testPathBody(f.path))) {
                        lost_here += 1;
                        if (try tb.explain(arena, s.test_id, s.subtest)) |w| {
                            known_here += 1;
                            last_why = w;
                        }
                    };
                    if (lost_here > 0 and known_here == lost_here) why = last_why;
                }
                if (why) |w| {
                    known += 1;
                    try report.ok("A/B loss, {s}: {s}:{d}: {s}", .{ w, run.compare_file, f.line.line_no, f.line.line });
                    continue;
                }
            }
            lost_files += 1;
            if (!try ruled(ev.rulings, held, .@"wpt-loss", f.path, &report))
                try report.refused("A/B loss without a ruling: {s}:{d}: {s}", .{ run.compare_file, f.line.line_no, f.line.line });
        }
        for (run.compare.subs) |s| {
            if (!s.lost()) continue;
            if (try tb.explain(arena, s.test_id, s.subtest)) |why| {
                known += 1;
                try report.ok("A/B subtest loss, {s}: {s}:{d}: {s}", .{ why, run.compare_file, s.line.line_no, mem.trim(u8, s.line.line, " ") });
                continue;
            }
            lost_subs += 1;
            const key = try std.fmt.allocPrint(arena, "{s} :: {s}", .{ s.test_id, s.subtest });
            if (!try ruled(ev.rulings, held, .@"wpt-loss", key, &report))
                try report.refused("A/B subtest loss without a ruling: {s}:{d}: {s}", .{ run.compare_file, s.line.line_no, mem.trim(u8, s.line.line, " ") });
        }
        try report.ok("A/B losses counted here: {d} file(s) lost, newly blocking or crashing; {d} subtest(s) PASS -> not PASS; {d} files and {d} subtests changed in all; {d} known timing-bound", .{ lost_files, lost_subs, run.compare.files.len, run.compare.subs.len, known });
        try report.quote(try std.fmt.allocPrint(arena, "A/B losses: {d} files, {d} subtests (PASS -> not PASS), each ruled or refused above", .{ lost_files, lost_subs }));
        // The bug-finding gate.
        const g = run.bug;
        try report.ok("  {s}:{d}: {s}", .{ run.bug_file, g.gate.?.line_no, g.gate.?.line });
        try report.ok("  {s}:{d}: {s}", .{ run.bug_file, g.differences.?.line_no, g.differences.?.line });
        try report.quote(try std.fmt.allocPrint(arena, "bug-finding: {s}; {s}", .{ g.gate.?.line, g.differences.?.line }));
        if (g.intermittent_seen + g.intermittent_clean > 0)
            try report.note("bug-finding: {d} known intermittent entr(ies) of tools/wpt_build_differences.txt seen and {d} clean in this run ({s}: `intermittent:` lines; known, not NEW)", .{ g.intermittent_seen, g.intermittent_clean, run.bug_file });
        if (g.handle_problem) |h| try report.refused("bug-finding gate: {s}:{d}: {s}", .{ run.bug_file, h.line_no, h.line });
        if (!g.passed or !g.build_compare_pass or g.new_differences > 0 or g.stale_differences > 0) {
            var keyed: u32 = 0;
            for (g.crashes) |cr| {
                keyed += 1;
                if (!try ruled(ev.rulings, held, .@"bug-gate", cr, &report)) try report.refused("bug-finding gate: CRASH {s} without a ruling", .{cr});
            }
            for (g.new_lines) |d| {
                keyed += 1;
                if (!try ruled(ev.rulings, held, .@"bug-gate", d, &report)) try report.refused("bug-finding gate: NEW difference {s} without a ruling", .{d});
            }
            // Counters with no key (leaks, poison reads, STALE entries...): the
            // gate as a whole.
            if (keyed == 0 or g.stale_differences > 0 or !g.build_compare_pass) {
                if (!try waiverRuled(&ctx, .@"bug-gate", "*", .{ .evidence = run.compare.tip }, &report)) try report.refused("bug-finding gate failed: {s} / {s} / {s}: needs a `bug-gate *` ruling", .{ g.gate.?.line, g.differences.?.line, g.build_compare.?.line });
            }
        }
        // WPT verify: the Crane tests and the files the A/B changed. A verify
        // that ran is judged whether or not the A/B changed a file.
        if (run.verify) |v| {
            if (run.verify_stable) {
                try report.ok("  {s}:{d}: {s}", .{ run.file, v.line_no, v.line });
                try report.quote(try std.fmt.allocPrint(arena, "WPT verify: {s}", .{v.line}));
            } else try checkUnstableVerify(arena, run, v, ev.rulings, held, &tb, &report);
        } else if (run.compare.files.len + run.compare.subs.len > 0) {
            try report.missing("WPT --repeat=10 --verify: the A/B changed files, and {s} has no `-- verify END ...: STABLE` line", .{run.file});
        } else try report.note("WPT verify: the A/B changed no file and ran no verify (Crane tests the lane added are checked by hand)", .{});
    } else if (ab_need == .none) {
        // Noted above: no path the A/B map names changed.
    } else if (!try waiverRuled(&ctx, .@"ab-waived", "*", .{ .tip = .runner }, &report))
        try report.missing("A/B: {s}", .{ab_nearest orelse "no wpt_ab output in the evidence directory (a branch that changes nothing a runner runs needs an `ab-waived *` ruling)"});

    // 3. The cost pair: the rows and passes the diff needs, from the row map
    // and the memory list at the merge base (lane costfast1, [ruling
    // costfast1-1]); before them, any window when a hot path changed.
    if (policy.rows != null) {
        try checkCostRows(arena, &ctx, git, opts, ev, held, tip_base, tip, lane_paths, policy, &report);
    } else {
        var hot_hit: ?[]const u8 = null;
        if (hot_text) |text| {
            var lines = mem.splitScalar(u8, text, '\n');
            outer: while (lines.next()) |raw| {
                const l = mem.trimEnd(u8, raw, "\r");
                if (l.len == 0 or l[0] == '#') continue;
                const pat = if (mem.indexOfScalar(u8, l, '\t')) |t| l[0..t] else mem.trim(u8, l, " ");
                for (lane_paths) |p| if (globMatch(pat, p)) {
                    hot_hit = try std.fmt.allocPrint(arena, "{s} (pattern {s})", .{ p, pat });
                    break :outer;
                };
            }
        } else try report.refused("cost: no cost policy (tools/merge_gate_cost_rows.txt or tools/merge_gate_hot_paths.txt at the merge base, or --hot-paths=)", .{});
        if (hot_hit) |hit| {
            const found = try findCostRun(arena, &ctx, git, opts, ev);
            if (found.run) |run| {
                try reportCostRun(arena, &ctx, run, try std.fmt.allocPrint(arena, "hot path {s}", .{hit}), &report);
                if (run.only.len > 0 and !try waiverRuled(&ctx, .@"cost-waived", "only", .{ .tip = .build }, &report))
                    try report.refused("cost: the window ran only {s} (--only): the whole suite, or a `cost-waived only` ruling", .{run.only});
                try costVerdict(&ctx, run, ev, held, &report);
            } else if (!try waiverRuled(&ctx, .@"cost-waived", "*", .{ .tip = .build }, &report))
                try report.missing("cost pair: {s} changed, {s}", .{ hit, found.nearest orelse "and the evidence holds no perf_bench window output" });
        } else if (hot_text != null) try report.note("cost: not required (no hot-path file changed)", .{});
    }

    // 4. The lists every addition to which is a ruling.
    try checkRuledFiles(arena, git, tip_base, tip, ev.rulings, held, &report);

    for (ev.rulings) |r| if (!r.used) try report.note("rulings.txt:{d}: {s} ({t} {s}) matched no finding", .{ r.line_no, r.id, r.kind, r.key });
    return report;
}

/// The first cost window in the evidence that is whole and of this tip on a
/// base of main's, or why the nearest is not.
const FoundCost = struct { run: ?CostRun, nearest: ?[]const u8 };

/// Which windows a search reads (lane linperf1): a Mac pair (a window with
/// the default pass, its verdict judged), a Linux instruction verdict, or a
/// split pair's memory half - a Mac window with the memory pass. Since lane
/// mgpair1 (GitHub #582) the memory half need not share the instruction
/// window's tip or base: it stands for the lane's tip on its own
/// (`Context.standing`), so every file of the lane's changed after it needs
/// main's `evidence-stands` ruling for its tree.
const CostWant = enum {
    full,
    instructions,
    memory,

    /// The kind of evidence such a window is to an `evidence-stands` ruling
    /// (GitHub #602). A Mac pair's own memory pass is checked as the memory
    /// half apart (`checkCostRows`).
    fn evidenceKind(want: CostWant) EvidenceKind {
        return switch (want) {
            .full, .instructions => .@"cost-instructions",
            .memory => .@"cost-memory",
        };
    }

    fn takes(want: CostWant, run: CostRun) bool {
        return switch (want) {
            .full => !run.instructions_verdict and run.default_pass,
            .instructions => run.instructions_verdict,
            .memory => !run.instructions_verdict and run.memory_pass,
        };
    }
};

fn findCostRun(arena: Allocator, ctx: *Context, git: Git, opts: Options, ev: Evidence) !FoundCost {
    const found = try findCostGroup(arena, ctx, git, opts, ev, .full);
    const g = found.group orelse return .{ .run = null, .nearest = found.nearest };
    return .{ .run = g.runs[0], .nearest = null };
}

/// Why a cost window does not stand as a pair (or a pair's part) for the
/// tip, or null when it does.
fn costRunProblem(arena: Allocator, ctx: *Context, git: Git, opts: Options, run: CostRun, kind: EvidenceKind) !?[]const u8 {
    if (run.verdict == null) return "no VERDICT line";
    if (run.tip.len == 0) return "no WINDOW file naming the tip";
    if (run.exit) |e| if (e > 1) return try std.fmt.allocPrint(arena, "perf_bench window exited {d}: no verdict", .{e});
    const st = try ctx.standing(run.tip, .build, .initOne(kind));
    if (st.problem) |p| {
        // A pair on the cost base of the day that a later merge of
        // main voided: say so, so main can rule on it at once.
        if (costBaseOfTheDay(ctx.held, run.base) != null) return try dayBaseVoided(arena, ctx, run, p);
        return p;
    }
    const base = (try git.resolve(arena, run.base)) orelse return "its base is no commit here";
    if (!try git.isAncestor(arena, base, opts.main_ref)) return try std.fmt.allocPrint(arena, "its base {s} is not on {s}", .{ run.base, opts.main_ref });
    switch (try costBase(arena, ctx, run)) {
        .problem => |p| return p,
        else => {},
    }
    return null;
}

/// One side of a cost pair (lane mgpair1, GitHub #582; [ruling mgpair1-1]):
/// every window of one kind that stands for the tip, of one tip and one base
/// (full commit ids). A pair too long for one window runs as several over
/// disjoint workloads; each is judged by its own verdict, and together they
/// must cover the rows the diff needs (`checkGroupRows`).
const CostGroup = struct {
    tip: []const u8,
    base: []const u8,
    runs: []const CostRun,

    fn dirs(g: CostGroup, arena: Allocator) ![]const u8 {
        var names: std.ArrayList([]const u8) = .empty;
        for (g.runs) |r| try names.append(arena, r.dir);
        return mem.join(arena, ", ", names.items);
    }

    fn allMemory(g: CostGroup) bool {
        for (g.runs) |r| if (!r.memory_pass) return false;
        return true;
    }
};

const FoundGroup = struct {
    group: ?CostGroup,
    nearest: ?[]const u8,
    /// What the joins found (GitHub #619): a window that joined an older
    /// group, or one that could not, and why.
    notes: []const []const u8 = &.{},
};

/// The windows of `want` that stand for the tip, grouped by tip and base;
/// of the groups, the one at the newest tree decides - a tree that has
/// another group's tree as its ancestor, else the later commit time, else
/// the first in the evidence's order (lesson workflow-evidence-is-chosen-
/// by-its-tree-and-the-run-that-decides-is-the-one-quoted). A window with no
/// VERDICT line (a diagnostic run) joins no group. `nearest`: why the first
/// window that does not stand does not, when no group is found.
///
/// A group at a later tip whose windows measure only rows the suite at an
/// older group's tip did not have - rows main added after that pair - joins
/// that older group instead of deciding as the newest ([ruling mgtool3-1],
/// GitHub #619, `joinTarget`): a lane whose own row-map line names a row main
/// added measures that row alone, never the whole suite again. A later
/// window that measures a row the older tip already had joins nothing.
fn findCostGroup(arena: Allocator, ctx: *Context, git: Git, opts: Options, ev: Evidence, want: CostWant) !FoundGroup {
    var nearest: ?[]const u8 = null;
    const Building = struct { tip: []const u8, base: []const u8, runs: std.ArrayList(CostRun), joined: bool = false };
    var groups: std.ArrayList(Building) = .empty;
    for (ev.costs) |run| {
        if (!want.takes(run)) continue;
        if (try costRunProblem(arena, ctx, git, opts, run, want.evidenceKind())) |w| {
            if (nearest == null) nearest = try std.fmt.allocPrint(arena, "{s}: {s}", .{ run.dir, w });
            continue;
        }
        // costRunProblem resolved both.
        const tip = (try git.resolve(arena, run.tip)).?;
        const base = (try git.resolve(arena, run.base)).?;
        const g = for (groups.items) |*g| {
            if (mem.eql(u8, g.tip, tip) and mem.eql(u8, g.base, base)) break g;
        } else blk: {
            try groups.append(arena, .{ .tip = tip, .base = base, .runs = .empty });
            break :blk &groups.items[groups.items.len - 1];
        };
        try g.runs.append(arena, run);
    }
    if (groups.items.len == 0) return .{ .group = null, .nearest = nearest };
    // GitHub #619 (B): each group that measures only rows an older group's
    // tip lacked joins the newest such group.
    var notes: std.ArrayList([]const u8) = .empty;
    for (groups.items, 0..) |*h, hi| {
        var target: ?usize = null;
        var refusal: ?[]const u8 = null;
        for (groups.items, 0..) |*o, oi| {
            if (oi == hi or o.joined or mem.eql(u8, o.tip, h.tip)) continue;
            if (!try git.isAncestor(arena, o.tip, h.tip)) continue;
            switch (try joinTarget(arena, git, o.tip, h.runs.items)) {
                .joins => {
                    if (target) |t| {
                        if (try git.isAncestor(arena, groups.items[t].tip, o.tip)) target = oi;
                    } else target = oi;
                },
                .shares => |row| if (refusal == null) {
                    refusal = try std.fmt.allocPrint(arena, "cost: {s} at {s} joins no older pair: it measures {s}, which the suite at the older pair's tip {s} already had - a window joins an older pair only over rows that tip lacked (GitHub #619)", .{ try runDirs(arena, h.runs.items), h.tip[0..10], row, o.tip[0..10] });
                },
                .not => {},
            }
        }
        if (target) |t| {
            const o = &groups.items[t];
            try o.runs.appendSlice(arena, h.runs.items);
            h.joined = true;
            try notes.append(arena, try std.fmt.allocPrint(arena, "cost: {s} at {s} (base {s}) joins the pair at {s}: it measures only rows the suite at {s} did not have, rows main added after that pair (GitHub #619, [ruling mgtool3-1])", .{ try runDirs(arena, h.runs.items), h.tip[0..10], h.base[0..10], o.tip[0..10], o.tip[0..10] }));
        } else if (refusal) |r| try notes.append(arena, r);
    }
    var best: ?*Building = null;
    for (groups.items) |*g| {
        if (g.joined) continue;
        const b = best orelse {
            best = g;
            continue;
        };
        if (mem.eql(u8, g.tip, b.tip)) continue;
        if (try git.isAncestor(arena, b.tip, g.tip)) {
            best = g;
        } else if (!try git.isAncestor(arena, g.tip, b.tip)) {
            const a = try git.commitTime(arena, b.tip);
            const c = try git.commitTime(arena, g.tip);
            if (a != null and c != null and c.? > a.?) best = g;
        }
    }
    const chosen = best.?;
    return .{ .group = .{ .tip = chosen.tip, .base = chosen.base, .runs = chosen.runs.items }, .nearest = null, .notes = notes.items };
}

fn runDirs(arena: Allocator, runs: []const CostRun) ![]const u8 {
    var names: std.ArrayList([]const u8) = .empty;
    for (runs) |r| try names.append(arena, r.dir);
    return mem.join(arena, ", ", names.items);
}

/// Whether windows `runs` (a later group's) may join the group at `older`
/// (GitHub #619): each names the workloads it measured (`--only`, WINDOW
/// `workloads=`) and none of them is a row of the suite at `older`. `shares`
/// names a row the older tip already had; `not` when the suite at `older`
/// cannot be read or a window names no workloads (a whole-suite window is
/// never a join: it is a pair of its own).
fn joinTarget(arena: Allocator, git: Git, older: []const u8, runs: []const CostRun) !union(enum) { joins, shares: []const u8, not } {
    const then = (try suiteWorkloadsAt(arena, git, older)) orelse return .not;
    for (runs) |r| {
        if (r.only.len == 0) return .not;
        const rows = r.workloads orelse return .not;
        if (rows.len == 0) return .not;
        for (rows) |w| if (containsStr(then, w)) return .{ .shares = w };
    }
    return .joins;
}

fn containsStr(list: []const []const u8, s: []const u8) bool {
    for (list) |x| if (mem.eql(u8, x, s)) return true;
    return false;
}

/// The workloads tests/perf/suite.json names at `rev`, or null when it
/// cannot be read there or does not parse.
fn suiteWorkloadsAt(arena: Allocator, git: Git, rev: []const u8) !?[]const []const u8 {
    const text = (try git.show(arena, rev, "tests/perf/suite.json")) orelse return null;
    const pages = cost_rows.parseSuite(arena, text) catch return null;
    var out: std.ArrayList([]const u8) = .empty;
    for (pages) |p| try out.appendSlice(arena, p.workloads);
    return out.items;
}

/// Whether a row-map line of the lane's own diff names workload `w` by a
/// glob - a WIDE line (`*`) names no row in particular, and the baseline is
/// every pair's, not the diff's (GitHub #619).
fn laneNamesRow(need: CostNeed, w: []const u8) bool {
    for (need.hits) |h| {
        if (h.line.wide) continue;
        for (h.line.globs) |glob| if (cost_rows.globMatch(glob, w)) return true;
    }
    return false;
}

/// The rows a group must cover (lane mgtool3, GitHub #619, [ruling
/// mgtool3-1]): each window is held to the suite at its group's tip, the
/// state it was drawn from (lesson workflow-check-evidence-against-the-state-
/// it-was-drawn-from-not-the-state-now). Of the rows the diff needs at the
/// tip's merge base, a row the suite at the group's tip did not have - main
/// added it after the pair - is required only when a row-map line of the
/// lane's own diff names it (`laneNamesRow`); the others are named in a
/// NOTE. When the suite at the group's tip cannot be read, every row is
/// required, as before.
fn groupNeed(arena: Allocator, git: Git, need: CostNeed, g: CostGroup, what: []const u8, report: *Report) ![]const []const u8 {
    const then = (try suiteWorkloadsAt(arena, git, g.tip)) orelse return need.workloads;
    var required: std.ArrayList([]const u8) = .empty;
    var later: std.ArrayList([]const u8) = .empty;
    for (need.workloads) |w| {
        if (containsStr(then, w) or laneNamesRow(need, w)) try required.append(arena, w) else try later.append(arena, w);
    }
    if (later.items.len > 0) try report.note("cost: {d} row(s) main added to the suite after the {s}s' tip {s} are not required of them - no row-map line of the lane's own diff names them (GitHub #619): {s}", .{ later.items.len, what, g.tip[0..10], try someOf(arena, later.items, 12) });
    return required.items;
}

/// The rows a window measured: a targeted window its WINDOW `workloads=`
/// (`unknown` without it: a window from before lane costfast1); a
/// whole-suite window the suite at its own tip (GitHub #619: a row main added
/// later is not one it ran), or every workload when that cannot be read.
const Measured = union(enum) { all, rows: []const []const u8, unknown };

fn measuredRows(arena: Allocator, git: Git, run: CostRun) !Measured {
    if (run.only.len > 0) return if (run.workloads) |w| .{ .rows = w } else .unknown;
    const tip = (try git.resolve(arena, run.tip)) orelse return .all;
    return if (try suiteWorkloadsAt(arena, git, tip)) |w| .{ .rows = w } else .all;
}

fn firstRow(m: Measured) []const u8 {
    return switch (m) {
        .rows => |r| if (r.len > 0) r[0] else "every workload",
        else => "every workload",
    };
}

/// Whether `g`'s windows cover the rows `need` asks for (GitHub #582): no
/// two of them measure one workload (an overlap leaves a row with two
/// verdicts, and the lane would choose between them), and their union holds
/// every workload the group must cover (`groupNeed`, GitHub #619), or one
/// window ran the whole suite. `what` names the windows ("window", "memory
/// window"). One window reads as before.
fn checkGroupRows(arena: Allocator, ctx: *Context, need: CostNeed, g: CostGroup, comptime what: []const u8, report: *Report) !void {
    const rows = try arena.alloc(Measured, g.runs.len);
    for (g.runs, 0..) |run, i| rows[i] = try measuredRows(arena, ctx.git, run);
    // Overlaps: a whole-suite window measures every workload of the suite at its tip.
    for (g.runs, 0..) |a, i| for (g.runs[i + 1 ..], i + 1..) |b, j| {
        const shared: ?[]const u8 = blk: {
            if (rows[i] == .all) break :blk firstRow(rows[j]);
            if (rows[j] == .all) break :blk firstRow(rows[i]);
            const wa = switch (rows[i]) {
                .rows => |r| r,
                else => break :blk null,
            };
            const wb = switch (rows[j]) {
                .rows => |r| r,
                else => break :blk null,
            };
            for (wa) |x| for (wb) |y| if (mem.eql(u8, x, y)) break :blk x;
            break :blk null;
        };
        if (shared) |w| try report.refused("cost: {s} and {s}, {s}s of one tip {s} and base {s}, both measure {s}: a split pair's windows are disjoint - keep one, and move the superseded one to superseded/ beside evidence/", .{ a.dir, b.dir, what, g.tip[0..10], g.base[0..10], w });
    };
    const req = try groupNeed(arena, ctx.git, need, g, what, report);
    if (g.runs.len == 1) {
        const run = g.runs[0];
        const measured = switch (rows[0]) {
            .all => return report.ok("cost: the " ++ what ++ " ran the whole suite", .{}),
            .rows => |r| r,
            .unknown => {
                if (comptime mem.eql(u8, what, "memory window")) return report.note("cost: the memory window ran only {s} (--only) and names no workloads (a window from before lane costfast1): its rows are not checked", .{run.only});
                if (!try waiverRuled(ctx, .@"cost-waived", "only", .{ .tip = .build }, report))
                    try report.refused("cost: the window ran only {s} (--only) and names no workloads (a window from before lane costfast1): the whole suite, or a `cost-waived only` ruling", .{run.only});
                return;
            },
        };
        const gone = try cost_rows.missing(arena, req, measured);
        if (gone.len == 0) {
            if (run.only.len == 0) return report.ok("cost: the " ++ what ++ " ran the whole suite ({d} workloads at its tip {s}; the diff needs {d} of them)", .{ measured.len, g.tip[0..10], req.len });
            return report.ok("cost: the " ++ what ++ "'s rows cover the {d} workloads the diff needs (--only={s})", .{ req.len, run.only });
        }
        if (!try waiverRuled(ctx, .@"cost-waived", "only", .{ .tip = .build }, report))
            try report.refused("cost: the " ++ what ++ "'s rows do not cover {d} workload(s) the diff needs: {s} (a window over them, or a `cost-waived only` ruling)", .{ gone.len, try someOf(arena, gone, 12) });
        return;
    }
    var measured: std.ArrayList([]const u8) = .empty;
    for (g.runs, 0..) |run, i| switch (rows[i]) {
        .all => return report.ok("cost: {s} ran the whole suite ({s}: the {d} {s}s of one tip and base)", .{ run.dir, try g.dirs(arena), g.runs.len, what }),
        .rows => |r| try measured.appendSlice(arena, r),
        .unknown => {
            if (!try waiverRuled(ctx, .@"cost-waived", "only", .{ .tip = .build }, report))
                try report.refused("cost: {s} ran only {s} (--only) and names no workloads (a window from before lane costfast1): a split pair's parts name their workloads", .{ run.dir, run.only });
            return;
        },
    };
    const gone = try cost_rows.missing(arena, req, measured.items);
    if (gone.len == 0) return report.ok("cost: the {d} " ++ what ++ "s' rows cover the {d} workloads the diff needs ({s})", .{ g.runs.len, req.len, try g.dirs(arena) });
    if (!try waiverRuled(ctx, .@"cost-waived", "only", .{ .tip = .build }, report))
        try report.refused("cost: the {d} " ++ what ++ "s' rows do not cover {d} workload(s) the diff needs: {s} ({s}: a window over them, or a `cost-waived only` ruling)", .{ g.runs.len, gone.len, try someOf(arena, gone, 12), try g.dirs(arena) });
}

/// Whether every window of `g` stands for the tip as evidence of `kind`
/// (GitHub #602: a Mac pair that stands for its instruction verdict by an
/// `evidence-stands` ruling naming only that kind does not stand for its
/// memory pass).
fn groupStandsFor(ctx: *Context, g: CostGroup, kind: EvidenceKind) !bool {
    for (g.runs) |r| if ((try ctx.standing(r.tip, .build, .initOne(kind))).problem != null) return false;
    return true;
}

/// The window found, what its base is to its tip, and its verdict line,
/// quoted.
fn reportCostRun(arena: Allocator, ctx: *Context, run: CostRun, why: []const u8, report: *Report) !void {
    const st = try ctx.standing(run.tip, .build, .initOne(.@"cost-instructions"));
    try report.ok("cost pair ({s}): {s}, tip {s} base {s}, {s}", .{ why, run.dir, run.tip, run.base, st.how });
    switch (try costBase(arena, ctx, run)) {
        .before => |ended| try report.ok("cost pair base: {s}: before the cost-base check: the window ended {s}, before its cut-over {s} ([ruling costbase1-2]): its base is read as it was, not checked", .{ run.base, try stampText(arena, ended), try stampText(arena, cost_base_check_from) }),
        .ok => |how| try report.ok("cost pair base: {s}{s}", .{ how, try dayBaseText(arena, ctx, run) }),
        .ruled => |by| {
            by.ruling.used = true;
            try report.ok("cost pair base: {s} stands by [ruling {s}]: {s} (without it: {s}){s}", .{ run.base, by.ruling.id, AbBaseKey.parse(by.ruling.key).?.reason, by.problem, try dayBaseText(arena, ctx, run) });
        },
        // findCostRun refused such a window; never read one as OK.
        .problem => |p| try report.refused("cost pair base: {s}", .{p}),
    }
    try report.ok("  {s}/cost-tip-vs-base.txt:{d}: {s}", .{ run.dir, run.verdict.?.line_no, run.verdict.?.line });
    try report.quote(try std.fmt.allocPrint(arena, "cost: {s}", .{run.verdict.?.line}));
}

/// What a cost window's base is to the tip it timed (lane costbase1, [ruling
/// costbase1-1]): the merge base of THAT tip with main - the run's own tree,
/// not the lane's current tip (lesson workflow-a-checks-reference-comes-from-
/// the-tree-the-run-had-not-the-tip-it-stands-for.md) - or a commit that
/// differs from it only in docs, or the base main's `cost-base` ruling names.
/// Any other base would count main's changes between the two as the lane's:
/// a lane that named the cost base of the day without merging it, or that
/// merged main after freezing its base console. `--group-plan` cannot see it
/// (it compares base commits by name, and a mirror has no .git), so the gate
/// does. A window that ended before the check's cut-over is read as before
/// ([ruling costbase1-2]); one whose END line has no date is checked.
const CostBase = union(enum) {
    /// The window's END stamp, before `cost_base_check_from`.
    before: u64,
    ok: []const u8,
    ruled: struct { ruling: *Ruling, problem: []const u8 },
    problem: []const u8,
};

fn costBase(arena: Allocator, ctx: *Context, run: CostRun) !CostBase {
    if (run.end) |end| if (windowEndStamp(end.line)) |ended| if (ended < cost_base_check_from) return .{ .before = ended };
    const git = ctx.git;
    const problem: []const u8 = blk: {
        const base = (try git.resolve(arena, run.base)) orelse break :blk try std.fmt.allocPrint(arena, "its base {s} is no commit here", .{run.base});
        const tip = (try git.resolve(arena, run.tip)) orelse break :blk try std.fmt.allocPrint(arena, "its tip {s} is no commit here", .{run.tip});
        const mb = (try git.mergeBase(arena, tip, ctx.main_ref)) orelse break :blk try std.fmt.allocPrint(arena, "its tip {s} has no merge base with {s}", .{ run.tip, ctx.main_ref });
        if (mem.eql(u8, base, mb)) return .{ .ok = try std.fmt.allocPrint(arena, "{s} is the merge base of its tip {s} with {s}", .{ run.base, run.tip, ctx.main_ref }) };
        switch (try docsOnlyBetween(arena, git, base, mb)) {
            .docs => |n| return .{ .ok = try std.fmt.allocPrint(arena, "{s} differs from the merge base of its tip {s} with {s} ({s}) only in {d} docs path{s}", .{ run.base, run.tip, ctx.main_ref, mb[0..10], n, if (n == 1) "" else "s" }) },
            .other => |o| break :blk try std.fmt.allocPrint(arena, "base {s} is not the merge base of its tip {s} with {s} ({s}): {d} paths differ between them, {s} among them - the pair would count main's changes as the lane's", .{ run.base, run.tip, ctx.main_ref, mb[0..10], o.total, o.path }),
            .failed => break :blk try std.fmt.allocPrint(arena, "base {s} is not the merge base of its tip {s} with {s} ({s}), and git cannot diff the two", .{ run.base, run.tip, ctx.main_ref, mb[0..10] }),
        }
    };
    if (costBaseRuling(ctx.rulings, ctx.held, run.tip, run.base)) |r| return .{ .ruled = .{ .ruling = r, .problem = problem } };
    return .{ .problem = try std.fmt.allocPrint(arena, "{s} (a pair against that tip's merge base, or main's `cost-base` ruling)", .{problem}) };
}

/// What lies between two commits: only docs (how many), or a path that is
/// not (the first, and how many differ), or git could not say.
const BaseDiff = union(enum) { docs: usize, other: struct { path: []const u8, total: usize }, failed };

fn docsOnlyBetween(arena: Allocator, git: Git, a: []const u8, b: []const u8) !BaseDiff {
    const paths = git.names(arena, a, b, null) catch return .failed;
    var docs: usize = 0;
    for (paths) |p| {
        if (!isDocsPath(p)) return .{ .other = .{ .path = p, .total = paths.len } };
        docs += 1;
    }
    return .{ .docs = docs };
}

/// " - the cost base of the day <base> (held-files: <its line>)" when a
/// held-files line pinned the window's base, and "; the tip's merge base
/// with main is now <m>, <k> first-parent merges of main later" when the
/// lane merged a newer main after the pair.
fn dayBaseText(arena: Allocator, ctx: *Context, run: CostRun) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    if (costBaseOfTheDay(ctx.held, run.base)) |line| {
        const t = mem.trim(u8, line, " ");
        try out.print(arena, " - the cost base of the day {s} (held-files: {s})", .{ run.base, t[0..@min(t.len, 200)] });
    }
    const base = (try ctx.git.resolve(arena, run.base)) orelse return out.items;
    if (!mem.eql(u8, base, ctx.tip_base)) {
        try out.print(arena, "; the tip's merge base with {s} is now {s}", .{ ctx.main_ref, ctx.tip_base[0..10] });
        if (try firstParentCount(arena, ctx.git, base, ctx.tip_base)) |k| try out.print(arena, ", {d} first-parent merges of {s} later", .{ k, ctx.main_ref });
    }
    return out.items;
}

/// The refusal of a pair on the cost base of the day that no longer stands
/// for the tip (a merge of main changed a file the lane changes, or the lane
/// changed one again): where the pair stood, and the two ways on.
fn dayBaseVoided(arena: Allocator, ctx: *Context, run: CostRun, problem: []const u8) ![]const u8 {
    const base = (try ctx.git.resolve(arena, run.base)) orelse run.base;
    const tree = (try ctx.git.resolve(arena, run.tip)) orelse run.tip;
    var moved: []const u8 = "";
    if (!mem.eql(u8, base, ctx.tip_base)) {
        const k = try firstParentCount(arena, ctx.git, base, ctx.tip_base);
        moved = if (k) |n|
            try std.fmt.allocPrint(arena, ", {d} first-parent merges of {s} before the tip's merge base {s}", .{ n, ctx.main_ref, ctx.tip_base[0..10] })
        else
            try std.fmt.allocPrint(arena, ", before the tip's merge base {s}", .{ctx.tip_base[0..10]});
    }
    return std.fmt.allocPrint(arena, "a pair on the cost base of the day {s}{s}: {s} - main's `evidence-stands` ruling for that file at {s}, or a new pair", .{ base[0..@min(base.len, 10)], moved, problem, tree[0..@min(tree.len, 10)] });
}

/// `git rev-list --first-parent --count a..b`, or null.
fn firstParentCount(arena: Allocator, git: Git, a: []const u8, b: []const u8) !?u64 {
    const out = (try git.run(arena, &.{ "rev-list", "--first-parent", "--count", try std.fmt.allocPrint(arena, "{s}..{s}", .{ a, b }) })) orelse return null;
    return std.fmt.parseInt(u64, mem.trim(u8, out, " \t\r\n"), 10) catch null;
}

/// A `cost_base_check_from` stamp as a person reads it: "h:mm AM ET YYYY-MM-DD".
fn stampText(arena: Allocator, stamp: u64) ![]const u8 {
    const m = stamp % 100;
    const h24 = stamp / 100 % 100;
    const day = stamp / 10000;
    const h = if (h24 % 12 == 0) 12 else h24 % 12;
    return std.fmt.allocPrint(arena, "{d}:{d:0>2} {s} ET {d}-{d:0>2}-{d:0>2}", .{ h, m, if (h24 < 12) "AM" else "PM", day / 10000, day / 100 % 100, day % 100 });
}

/// A verdict over the bar needs a ruling per row it names.
fn costVerdict(ctx: *Context, run: CostRun, ev: Evidence, held: []const u8, report: *Report) !void {
    try secondReads(run, report);
    if (run.within) return;
    if (run.over.len == 0 and !try waiverRuled(ctx, .cost, "*", .{ .evidence = run.tip }, report))
        try report.refused("cost: {s} and no row is named: a `cost *` ruling", .{run.verdict.?.line});
    for (run.over) |row| if (!try ruled(ev.rulings, held, .cost, row, report))
        try report.refused("cost row over the bar without a ruling: {s}", .{row});
}

/// The near-bar second read (lane nearbar1, [ruling nearbar1-1]): a row the
/// window's second read cleared needs no ruling - the cost report lists it
/// with both readings - but only where the window could have read it so: its
/// WINDOW file names the rule (`second_read=`), its log says the second read
/// ran, the second reading is there and is not over, and the first read was
/// one the rule reads again (a ratio at most 1.065, [ruling nearbar1-4]). A row over in both reads stays in the report's over rows and needs
/// its ruling as always. A window from before the rule has no section.
pub fn secondReads(run: CostRun, report: *Report) !void {
    for (run.second) |r| {
        const shown = if (r.second) |x| try std.fmt.allocPrint(report.arena, "{d:.3}", .{x}) else "none";
        if (!r.cleared) {
            try report.note("cost: {s}: first read {d:.3}, second read {s}: over in both reads (or never read twice): it needs its ruling", .{ r.row, r.first, shown });
            continue;
        }
        if (!run.second_read_rule) {
            try report.refused("cost: {s}/cost-tip-vs-base.txt:{d}: {s} is cleared by a second read, but the window's WINDOW file has no second_read= line (a window of the rule records it)", .{ run.dir, r.line_no, r.row });
            continue;
        }
        if (!run.second_read_logged) {
            try report.refused("cost: {s}/cost-tip-vs-base.txt:{d}: {s} is cleared by a second read, but window.log has no \"== SECOND READ\" line: the second read did not run in this window", .{ run.dir, r.line_no, r.row });
            continue;
        }
        if (r.first > near_bar_limit) {
            try report.refused("cost: {s}/cost-tip-vs-base.txt:{d}: {s} read {d:.3} in the first read, above {d:.3}: the rule gives a row over by more no second read (whatever its levels) - a ruling", .{ run.dir, r.line_no, r.row, r.first, near_bar_limit });
            continue;
        }
        try report.ok("cost: {s} cleared by a second read (first read {d:.3}, second read {s}; {s}/cost-tip-vs-base.txt:{d}): no ruling needed", .{ r.row, r.first, shown, run.dir, r.line_no });
    }
}

/// What the cost policy at the merge base asks of a lane's diff.
pub const CostDerived = union(enum) {
    /// A policy file does not parse: the text says where.
    bad: []const u8,
    /// No path the row map names changed.
    none,
    need: CostNeed,
};

pub const CostNeed = struct {
    hits: []const cost_rows.Hit,
    whole: bool,
    /// The suite's workloads the window must cover (every one when `whole`).
    workloads: []const []const u8,
    /// The pages that hold them: the window's --only (every page when `whole`).
    pages: []const []const u8,
    /// Why the memory pass is needed; null: it is not.
    memory: ?[]const u8,
};

/// The rows and passes the diff `base..tip` (its `paths`) needs.
pub fn deriveCost(arena: Allocator, git: Git, base: []const u8, tip: []const u8, paths: []const []const u8, policy: CostPolicy) !CostDerived {
    var problem: cost_rows.Problem = .{};
    const map = cost_rows.parseMap(arena, policy.rows orelse "", &problem) catch |err| switch (err) {
        error.OutOfMemory => return err,
        error.BadLine => return .{ .bad = try std.fmt.allocPrint(arena, "tools/merge_gate_cost_rows.txt:{d}: {s}", .{ problem.line_no, problem.text }) },
    };
    const p = try cost_rows.plan(arena, map, paths);
    if (!p.required()) return .none;
    const suite_text = policy.suite orelse return .{ .bad = "tests/perf/suite.json is not at the merge base" };
    const pages = cost_rows.parseSuite(arena, suite_text) catch return .{ .bad = "tests/perf/suite.json at the merge base does not parse" };
    var memory: ?[]const u8 = null;
    if (policy.memory) |text| {
        const list = cost_rows.parseMemory(arena, text, &problem) catch |err| switch (err) {
            error.OutOfMemory => return err,
            error.BadLine => return .{ .bad = try std.fmt.allocPrint(arena, "tools/merge_gate_memory_paths.txt:{d}: {s}", .{ problem.line_no, problem.text }) },
        };
        for (paths) |path| if (cost_rows.memoryPattern(list, path)) |e| {
            memory = try std.fmt.allocPrint(arena, "{s} ({s}: {s})", .{ path, e.text, e.why });
            break;
        };
        // Rule (b) ([ruling costfast1-3]): a call an added line of Crane's
        // source makes.
        if (memory == null) for (paths) |path| {
            if (!cost_rows.callRuleReads(path)) continue;
            const diff = (try git.run(arena, &.{ "diff", "-U0", "--no-color", base, tip, "--", path })) orelse continue;
            if (cost_rows.callInDiff(list, path, diff)) |hit| {
                memory = try std.fmt.allocPrint(arena, "{s} names {s} ({s}): {s}", .{ path, hit.entry.text, hit.entry.why, mem.trim(u8, hit.line[0..@min(hit.line.len, 160)], " ") });
                break;
            }
        };
    } else memory = "tools/merge_gate_memory_paths.txt is not at the merge base";
    return .{ .need = .{
        .hits = p.hits,
        .whole = p.whole,
        .workloads = try cost_rows.requiredWorkloads(arena, p, pages),
        .pages = try cost_rows.pagesFor(arena, p, pages),
        .memory = memory,
    } };
}

/// A line's globs as the report prints them.
fn globsText(arena: Allocator, line: *const cost_rows.Line) ![]const u8 {
    if (line.wide) return "the whole suite";
    return mem.join(arena, ",", line.globs);
}

/// At most `n` of `items`, comma-separated, and how many more.
fn someOf(arena: Allocator, items: []const []const u8, n: usize) ![]const u8 {
    const shown = try mem.join(arena, ", ", items[0..@min(n, items.len)]);
    if (items.len <= n) return shown;
    return std.fmt.allocPrint(arena, "{s} and {d} more", .{ shown, items.len - n });
}

fn checkCostRows(arena: Allocator, ctx: *Context, git: Git, opts: Options, ev: Evidence, held: []const u8, base: []const u8, tip: []const u8, paths: []const []const u8, policy: CostPolicy, report: *Report) !void {
    const need = switch (try deriveCost(arena, git, base, tip, paths, policy)) {
        .bad => |why| return report.refused("cost: {s}", .{why}),
        .none => return report.note("cost: not required (no path the row map names changed)", .{}),
        .need => |n| n,
    };
    for (need.hits) |h| try report.note("cost: {s} -> {s} (line {d}): {s}", .{ h.path, h.line.pattern, h.line.line_no, try globsText(arena, h.line) });
    if (need.memory == null) try report.note("cost: the memory pass is not required (no path on the memory list, and no allocation call in the diff)", .{});
    const first = need.hits[0];
    const why = try std.fmt.allocPrint(arena, "{s}, row map line {d} {s}", .{ first.path, first.line.line_no, first.line.pattern });
    // The pair's sides, each a group of windows of one tip and base (lane
    // mgpair1, GitHub #582): a Mac pair, else - once main accepts Linux
    // verdicts (lane linperf1) - a Linux instruction verdict, its memory
    // half from Mac memory windows.
    const full = try findCostGroup(arena, ctx, git, opts, ev, .full);
    for (full.notes) |n| try report.note("{s}", .{n});
    var linux: ?CostGroup = null;
    // Why no Linux instruction window stood, when one was there (lane build443: build435's W_new, its base the lane's
    // own merge commit, read "the evidence holds no perf_bench window output").
    var linux_nearest: ?[]const u8 = null;
    switch (opts.linux_verdicts) {
        .shadow => for (ev.costs) |r| if (r.instructions_verdict) try report.note("cost (shadow): {s}: a Linux instruction verdict on {s}, read beside the pair through the shadow week and never as it ([ruling linperf1-1]): {s}", .{ r.dir, r.host, if (r.verdict) |v| v.line else "no VERDICT line" }),
        .accepted => if (full.group == null) {
            const lin = try findCostGroup(arena, ctx, git, opts, ev, .instructions);
            for (lin.notes) |n| try report.note("{s}", .{n});
            linux = lin.group;
            linux_nearest = lin.nearest;
        },
    }
    const pair = linux orelse full.group orelse {
        // Memory windows alone are a split pair's half, never its pair.
        const memory_only = for (ev.costs) |r| {
            if (CostWant.memory.takes(r) and !r.default_pass) break try std.fmt.allocPrint(arena, "and the evidence holds memory windows only ({s}, --steps without D): the pair's instruction side (a Linux window, --steps=D,C) is missing", .{r.dir});
        } else null;
        if (!try waiverRuled(ctx, .@"cost-waived", "*", .{ .tip = .build }, report))
            try report.missing("cost pair: {s} changed, {s}", .{ why, full.nearest orelse linux_nearest orelse memory_only orelse "and the evidence holds no perf_bench window output" });
        return;
    };
    for (pair.runs) |run| try reportCostRun(arena, ctx, run, why, report);
    // The rows: the whole suite, or every workload the diff needs.
    try checkGroupRows(arena, ctx, need, pair, "window", report);
    // The memory pass: the pair's own, or a split pair's memory half - Mac
    // memory windows that stand for the tip on their own, at the pair's tip
    // or an earlier one (GitHub #582).
    var memory: ?CostGroup = null;
    if (need.memory) |m| {
        if (pair.allMemory() and try groupStandsFor(ctx, pair, .@"cost-memory")) {
            try report.ok("cost: the memory pass ran, as {s} needs", .{m});
        } else {
            const found_m = try findCostGroup(arena, ctx, git, opts, ev, .memory);
            for (found_m.notes) |n| try report.note("{s}", .{n});
            if (found_m.group) |mg| {
                memory = mg;
                const host = mg.runs[0].host;
                var where: []const u8 = "";
                if (!mem.eql(u8, mg.tip, pair.tip)) {
                    const st = try ctx.standing(mg.tip, .build, .initOne(.@"cost-memory"));
                    where = try std.fmt.allocPrint(arena, " at {s}, instructions at {s}: the memory windows stand for the tip - {s}", .{ mg.tip[0..10], pair.tip[0..10], st.how });
                }
                try report.ok("cost: the memory pass ran, as {s} needs - the split pair: instructions on {s}, memory on {s} ({s}){s}", .{ m, pair.runs[0].host, host, try mg.dirs(arena), where });
                for (mg.runs) |mr| try report.ok("  {s}/cost-tip-vs-base.txt:{d}: {s}", .{ mr.dir, mr.verdict.?.line_no, mr.verdict.?.line });
                try checkGroupRows(arena, ctx, need, mg, "memory window", report);
            } else if (!try waiverRuled(ctx, .@"cost-waived", "memory", .{ .tip = .build }, report)) {
                const near = if (found_m.nearest) |n| try std.fmt.allocPrint(arena, "; no memory window stands - {s}", .{n}) else "";
                try report.refused("cost: the memory pass is required ({s}): the window ran none (--steps with M), or a `cost-waived memory` ruling{s}", .{ m, near });
            }
        }
    }
    for (pair.runs) |run| {
        if (run.instructions_verdict) {
            try report.note("cost: a Linux instruction verdict on {s}: instructions judged, time reported, not judged; memory judged on a Mac", .{run.host});
        } else if (mem.eql(u8, run.os, "linux"))
            try report.note("cost: timed on {s} (Linux): Linux counts no instructions, so an instruction-only regression is left to the daily full run of main on a Mac", .{run.host});
    }
    for (pair.runs) |run| try costVerdict(ctx, run, ev, held, report);
    if (memory) |mg| for (mg.runs) |mr| {
        var half = mr;
        half.within = if (mr.verdict) |v| memoryWithin(v.line) else false;
        try costVerdict(ctx, half, ev, held, report);
    };
}

/// An unstable WPT verify passes only when every unstable entry's test file
/// has a `verify` ruling (`<id>\tverify\t<test path>`): the ruling covers
/// that file's entries and no other, and each entry it covered is printed.
fn checkUnstableVerify(arena: Allocator, run: AbRun, v: Found, rulings: []Ruling, held: []const u8, tb: *const TimingBound, report: *Report) !void {
    const u = run.unstable;
    const header = u.header orelse {
        try report.refused("WPT verify not STABLE: {s}:{d}: {s}; and the evidence holds no tally of its unstable entries (copy the A/B out's verify.log or verify/repeat-tally.txt beside ab.log)", .{ run.file, v.line_no, v.line });
        return;
    };
    if (u.declared != u.entries.len or u.entries.len == 0) {
        try report.refused("WPT verify NOT RECONCILED: {s}:{d}: {s} declares {d} unstable entries, and {d} follow it", .{ run.unstable_file, header.line_no, header.line, u.declared, u.entries.len });
        return;
    }
    try report.note("WPT verify not STABLE: {s}:{d}: {s}; its {d} unstable entries ({s}:{d}) need a `verify` ruling for their files", .{ run.file, v.line_no, v.line, u.entries.len, run.unstable_file, header.line_no });
    const covered = try arena.alloc(bool, u.entries.len);
    @memset(covered, false);
    var all_ruled = true;
    for (u.entries, 0..) |e, i| if (try tb.explain(arena, e.path, e.subtest)) |why| {
        covered[i] = true;
        try report.ok("WPT verify entry, {s}: {s}:{d}: {s}", .{ why, run.unstable_file, e.line.line_no, mem.trim(u8, e.line.line, " ")[0..@min(mem.trim(u8, e.line.line, " ").len, 300)] });
    };
    for (rulings) |*r| {
        if (r.kind != .verify) continue;
        var count: usize = 0;
        for (u.entries, 0..) |e, i| count += @intFromBool(!covered[i] and verifyKeyMatches(e.path, r.key));
        if (count == 0) continue;
        r.used = true;
        var buf: [256]u8 = undefined;
        if (rulingSource(held, r.id, &buf)) |src| {
            const t = mem.trim(u8, src, " ");
            try report.ok("ruling {s} (verify {s}): covers {d} of the {d} unstable entries: {s}", .{ r.id, r.key, count, u.entries.len, t[0..@min(t.len, 240)] });
            for (u.entries, 0..) |e, i| if (!covered[i] and verifyKeyMatches(e.path, r.key)) {
                covered[i] = true;
                try report.ok("  covered by {s}: {s}:{d}: {s}", .{ r.id, run.unstable_file, e.line.line_no, mem.trim(u8, e.line.line, " ")[0..@min(mem.trim(u8, e.line.line, " ").len, 300)] });
            };
        } else {
            all_ruled = false;
            try report.refused("ruling {s}: rulings.txt:{d} cites it, but held-files has no `[ruling {s}]` line from main or the user", .{ r.id, r.line_no, r.id });
            // Refused once, its entries not again as unruled.
            for (u.entries, 0..) |e, i| if (verifyKeyMatches(e.path, r.key)) {
                covered[i] = true;
            };
        }
    }
    for (u.entries, 0..) |e, i| if (!covered[i]) {
        all_ruled = false;
        try report.refused("WPT verify unstable entry without a `verify` ruling for its file: {s}:{d}: {s}", .{ run.unstable_file, e.line.line_no, mem.trim(u8, e.line.line, " ")[0..@min(mem.trim(u8, e.line.line, " ").len, 300)] });
    };
    if (all_ruled) try report.quote(try std.fmt.allocPrint(arena, "WPT verify: {s}; its {d} unstable entries each known timing-bound or covered by a `verify` ruling for its file", .{ v.line, u.entries.len }));
}

/// A log at a tree that stands for the tip showing a red's test passing.
const Green = struct { shown: []const u8, how: []const u8, by: []const u8 };

/// Where test `f` passes at the tip (`checkRed`), or why nowhere: a clean
/// log, at a tree that stands for the tip as a test suite's run would
/// (`Reach.suites`), that does not show it failing and shows it passing BY
/// NAME - its `VERIFY PASS` line, or a launcher batch line of its suite that
/// selected it (no filter, or a pattern matching its whole name) with every
/// selected test passing and none skipped, while its `test "<decl>"` is
/// still in the tip (a batch line counts; it names no test). The launcher
/// prints no other passing test's name.
fn findGreen(ctx: *Context, ev: Evidence, f: FailingTest) !union(enum) { green: Green, none: []const u8 } {
    const arena = ctx.arena;
    var decl_at_tip: ?bool = null;
    var nearest: ?[]const u8 = null;
    for (ev.runs) |g| {
        if (!g.clean or !isFullSha(g.tree) or g.fails(f.name)) continue;
        var shown: ?[]const u8 = null;
        var by: []const u8 = "";
        for (g.verify_pass) |v| if (mem.eql(u8, v.name, f.name)) {
            shown = v.shown;
            by = "verify mode passed it by name";
            break;
        };
        if (shown == null and f.suite.len > 0) {
            var any = false;
            var all = true;
            var line: []const u8 = "";
            for (g.batches) |b| if (mem.eql(u8, b.suite, f.suite) and b.selects(f.name)) {
                any = true;
                if (!b.allPassed()) all = false;
                line = b.shown;
            };
            if (any and all) {
                if (decl_at_tip == null) {
                    const decl = testDecl(f.name);
                    decl_at_tip = if (decl) |d| (try ctx.git.run(arena, &.{ "grep", "-l", "--no-color", "-F", "-e", try testDeclSource(arena, d), ctx.tip, "--" })) != null else false;
                }
                if (decl_at_tip.?) {
                    shown = line;
                    by = try std.fmt.allocPrint(arena, "its suite {s} ran it {s}, every selected test passing and none skipped, and its declaration is in the tip", .{ f.suite, if (mem.indexOf(u8, line, ": filter ") != null) "under a filter that selects its name" else "whole" });
                } else if (nearest == null) nearest = try std.fmt.allocPrint(arena, "{s} passes its suite {s}, but `{s}` is in no file of the tip: the test was renamed or removed, so the line does not show it", .{ g.file, f.suite, if (testDecl(f.name)) |d| try testDeclSource(arena, d) else "test \"...\" (its name has no `.test.`)" });
            }
        }
        const line = shown orelse continue;
        const st = try ctx.standing(g.tree, .suites, .initOne(.native));
        if (st.problem) |p| {
            if (nearest == null) nearest = try std.fmt.allocPrint(arena, "{s} shows it passing, {s}", .{ g.file, p });
            continue;
        }
        return .{ .green = .{ .shown = line, .how = st.how, .by = by } };
    }
    return .{ .none = nearest orelse try std.fmt.allocPrint(arena, "no clean log at a tree that stands for the tip shows it passing by name: a `VERIFY PASS {s}` line (test-verify), or a launcher line of suite {s} whose filter selects it, every selected test passing and none skipped", .{ f.name, if (f.suite.len > 0) f.suite else "<its suite>" }) };
}

/// What a failing test's line says, for the report.
fn failText(arena: Allocator, f: FailingTest) ![]const u8 {
    return switch (f.kind) {
        .fail => "fails",
        .flaky => "fails, FLAKY",
        .order_dependent => "fails, ORDER-DEPENDENT",
        .verify => try std.fmt.allocPrint(arena, "fails {d} of {d} repeat runs (verify mode)", .{ f.failures, f.runs }),
    };
}

/// The failing-first ("red") evidence of a code change (lane mgred1, GitHub
/// #594; the user's approval of 2026-12-17 9:20 AM ET). merge_gate took a
/// lane's word that its new tests failed before the fix, and on 2026-12-16
/// and 17 two lanes' red logs came from dirty trees (a commit made while
/// crane-remote copied the tree; an uncommitted edit), caught only by
/// reading them.
///
/// A branch that changes code the red policy names (tools/merge_gate_red_
/// paths.txt at the merge base: docs, test files and gate data never need
/// one; a merge base without the file reads no rule, checked by hand as
/// before) needs a red log in its evidence: a crane-remote log
///   - on a CLEAN tree (a DIRTY one is refused: re-run it clean),
///   - at a commit R that is a proper ancestor of the tip and lacks the fix:
///     R differs from the tip in at least one of the branch's code paths
///     (a red at a commit that already holds every code change of the
///     branch failed with the fix in),
///   - showing a test failing BY NAME: `error: '<name>' failed:` under its
///     suite's launcher line, or `VERIFY FAIL <name>` (verify mode's repeat
///     runs: a flake's red is its count, N failures in M runs),
///   - and that same test passing at the tip (`findGreen`).
/// Every red it accepts is printed and quoted for the merge message; with
/// none, main's `red-waived` ruling (`<id>\tred-waived\t<why>\t<tree>`: a
/// pure refactor, a performance-only change with no behaviour to fail,
/// coverage that already exists) stands for the tree it was ruled for.
fn checkRed(ctx: *Context, ev: Evidence, lane_paths: []const []const u8, policy: CostPolicy, report: *Report) !void {
    const arena = ctx.arena;
    const text = policy.red orelse {
        try report.note("red: tools/merge_gate_red_paths.txt is not at the merge base: the failing-first run is checked by hand, as before the rule (lane mgred1)", .{});
        return;
    };
    var problem: cost_rows.Problem = .{};
    const list = parseRedList(arena, text, &problem) catch |err| switch (err) {
        error.OutOfMemory => return err,
        error.BadLine => return report.refused("red: tools/merge_gate_red_paths.txt:{d} at the merge base: {s}", .{ problem.line_no, problem.text }),
    };
    var code: PathSet = .empty;
    var code_list: std.ArrayList([]const u8) = .empty;
    for (lane_paths) |p| {
        if (try ctx.isDocs(p, ctx.tip)) continue;
        if (isTestFilePath(p) or gateData(p) != null) continue;
        if (list.needs(p) == null) continue;
        try code.put(arena, p, {});
        try code_list.append(arena, p);
    }
    if (code_list.items.len == 0) {
        try report.note("red: not required: the branch changes no code tools/merge_gate_red_paths.txt names (docs, test files, gate data or paths it leaves out): its tests are the change", .{});
        return;
    }
    try report.note("red needed: the branch changes {d} code path(s) ({s}): a test must fail before the fix, on a clean tree, and pass at the tip", .{ code_list.items.len, try someOf(arena, code_list.items, 4) });

    var accepted: usize = 0;
    var refusals: std.ArrayList([]const u8) = .empty;
    for (ev.runs) |run| {
        if (run.failing.len == 0) continue;
        const why: ?[]const u8 = blk: {
            if (!isFullSha(run.tree)) break :blk try std.fmt.allocPrint(arena, "the header names no commit ({s})", .{run.tree_line});
            if (!run.clean) break :blk try std.fmt.allocPrint(arena, "the red ran on a tree with uncommitted changes ({s}); re-run it clean at {s}", .{ run.tree_line, run.tree[0..10] });
            const r = (try ctx.git.resolve(arena, run.tree)) orelse break :blk try std.fmt.allocPrint(arena, "names {s}, which is no commit here", .{run.tree[0..10]});
            if (mem.eql(u8, r, ctx.tip)) break :blk "it ran at the tip itself: a red runs at a commit before the fix";
            if (!try ctx.git.isAncestor(arena, r, ctx.tip)) break :blk try std.fmt.allocPrint(arena, "its commit {s} is not an ancestor of the tip: a red runs on the branch's own history", .{r[0..10]});
            // On main's history: main's own commit (its first-parent line: a
            // flake shown on main before the branch) counts; a commit that
            // reached main through a merge is an earlier change's - a lane's
            // earlier batch, whose test that batch's fix made pass. Its tip
            // still differs from it in code, so the fix check alone would
            // take it.
            if (try ctx.git.isAncestor(arena, r, ctx.tip_base)) {
                const line = (try ctx.git.run(arena, &.{ "rev-list", "--first-parent", ctx.tip_base })) orelse "";
                if (mem.indexOf(u8, line, r) == null) break :blk try std.fmt.allocPrint(arena, "its commit {s} reached main through a merge before the branch's merge base {s}: an earlier change's red, whose test that change made pass - run the red at a commit of this change (or at the merge base, for a test main already had)", .{ r[0..10], ctx.tip_base[0..10] });
            }
            const fix_path: ?[]const u8 = for (try ctx.git.names(arena, r, ctx.tip, null)) |p| {
                if (code.contains(p)) break p;
            } else null;
            const fp = fix_path orelse break :blk try std.fmt.allocPrint(arena, "its commit {s} already holds every code change of the branch (it differs from the tip only in docs, tests, gate data or main's files): the test failed with the fix in, so its pass at the tip is not the fix's - run the red at a commit with the test and without the fix", .{r[0..10]});
            var first_none: ?[]const u8 = null;
            var any = false;
            for (run.failing) |f| switch (try findGreen(ctx, ev, f)) {
                .green => |g| {
                    if (!any) try report.ok("red: {s}: at {s} (clean), before the fix (the tip changes the branch's {s} after it)", .{ run.file, r[0..10], fp });
                    any = true;
                    try report.ok("  {s} {s}: {s}", .{ f.name[0..@min(f.name.len, 200)], try failText(arena, f), f.shown });
                    try report.ok("  passes at the tip, {s}: {s} ({s})", .{ g.by, g.shown, g.how });
                    try report.quote(try std.fmt.allocPrint(arena, "red at {s} ({s}): {s}", .{ r[0..10], try failText(arena, f), f.shown }));
                    try report.quote(try std.fmt.allocPrint(arena, "red's test passes at the tip: {s}", .{g.shown}));
                },
                .none => |w| if (first_none == null) {
                    first_none = try std.fmt.allocPrint(arena, "{s}: {s}", .{ f.name[0..@min(f.name.len, 200)], w });
                },
            };
            if (any) {
                accepted += 1;
                break :blk null;
            }
            break :blk try std.fmt.allocPrint(arena, "none of the {d} test(s) it shows failing passes at the tip: {s}", .{ run.failing.len, first_none.? });
        };
        if (why) |w| try refusals.append(arena, try std.fmt.allocPrint(arena, "{s}: {s}", .{ run.file, w }));
    }
    if (accepted > 0) {
        for (refusals.items) |x| try report.note("red: not counted: {s}", .{x});
        return;
    }
    const hit = try waiverFind(ctx, .@"red-waived", null, .{ .tip = .build });
    switch (hit) {
        .none => {},
        .binds => |b| {
            markWaivers(ctx, .@"red-waived", null, b.ruling);
            try report.ok("red: waived by ruling {s} (red-waived: {s}) for {s}, {s}: {s}", .{ b.ruling.id, b.ruling.key, b.tree, b.how, b.src[0..@min(b.src.len, 240)] });
            try report.quote(try std.fmt.allocPrint(arena, "red: waived by [ruling {s}]: {s}", .{ b.ruling.id, b.ruling.key }));
            for (refusals.items) |x| try report.note("red: not counted: {s}", .{x});
            return;
        },
        .refused => |f| {
            markWaivers(ctx, .@"red-waived", null, if (f.unheld) f.ruling else null);
            try reportWaiverRefused(report, .@"red-waived", f);
        },
    }
    for (refusals.items) |x| try report.refused("red: {s}", .{x});
    if (refusals.items.len == 0) try report.missing("red: the branch changes code and the evidence holds no red: a crane-remote log, on a clean tree at a commit with the new test and without the fix (a detached worktree pinned there), in which the test fails by name (`error: '<name>' failed:` or `VERIFY FAIL <name>`); copy the whole log into evidence/, or ask main for a `red-waived` ruling (<id>\\tred-waived\\t<why>\\t<the tip>) for a pure refactor, a performance-only change or coverage that already exists", .{});
}

fn checkRuledFiles(arena: Allocator, git: Git, base: []const u8, tip: []const u8, rulings: []Ruling, held: []const u8, report: *Report) !void {
    const empty = "";
    // Exemptions: a new or changed [path] block.
    {
        const old = try exemptionBlocks(arena, (try git.show(arena, base, "tools/wpt_gate_exemptions.txt")) orelse empty);
        const new = try exemptionBlocks(arena, (try git.show(arena, tip, "tools/wpt_gate_exemptions.txt")) orelse empty);
        for (new.keys(), new.values()) |k, v| {
            const was = old.get(k);
            if (was != null and mem.eql(u8, was.?, v)) continue;
            if (!try ruled(rulings, held, .exemption, k, report)) try report.refused("tools/wpt_gate_exemptions.txt: {s} [{s}] without a ruling", .{ if (was == null) "new exemption" else "changed exemption", k });
        }
    }
    const Tab = struct { path: []const u8, fields: usize, kind: RulingKind };
    for ([_]Tab{
        .{ .path = "tools/wpt_build_differences.txt", .fields = 2, .kind = .@"build-difference" },
        .{ .path = "tools/wpt_handle_leaks_baseline.txt", .fields = 1, .kind = .@"handle-baseline" },
        .{ .path = "tools/wpt_handle_unsettled.txt", .fields = 1, .kind = .@"handle-unsettled" },
    }) |t| {
        const old = try keyedLines(arena, (try git.show(arena, base, t.path)) orelse empty, t.fields);
        const new = try keyedLines(arena, (try git.show(arena, tip, t.path)) orelse empty, t.fields);
        for (new.keys(), new.values()) |k, v| {
            const was = old.get(k);
            const needs = if (was) |w| (t.kind == .@"handle-baseline" and capRaised(w, v)) else true;
            if (!needs) continue;
            if (!try ruled(rulings, held, t.kind, k, report)) try report.refused("{s}: {s} {s} without a ruling", .{ t.path, if (was == null) "new entry" else "raised cap", k });
        }
    }
    // The worklist: a removed line.
    {
        const old = try keyedLines(arena, (try git.show(arena, base, "tests/wpt_0_1_worklist.txt")) orelse empty, 1);
        const new = try keyedLines(arena, (try git.show(arena, tip, "tests/wpt_0_1_worklist.txt")) orelse empty, 1);
        for (old.keys()) |k| if (!new.contains(k)) {
            if (!try ruled(rulings, held, .@"worklist-removal", k, report)) try report.refused("tests/wpt_0_1_worklist.txt: {s} removed without a ruling", .{k});
        };
    }
}

/// The git blob id of this file's text, as `git hash-object` gives it.
pub fn blobId(text: []const u8, out: *[40]u8) []const u8 {
    var h = std.crypto.hash.Sha1.init(.{});
    var hdr: [32]u8 = undefined;
    h.update(std.fmt.bufPrint(&hdr, "blob {d}\x00", .{text.len}) catch unreachable);
    h.update(text);
    var digest: [20]u8 = undefined;
    h.final(&digest);
    const hex = std.fmt.bytesToHex(digest, .lower);
    out.* = hex;
    return out;
}

/// The trailers every merge commit carries (tools/release/changes.zig).
const release_note_template = "Release-note-category: New|Breaking|Performance|Correctness|Fixes|Internal\nRelease-note: **<short bold lead>** (#<issue>): <one plain public sentence>\n";

/// `--check-message`: the verdict on a drafted merge message, written to `w`.
/// A refusal names what is wrong and the line to add.
pub fn writeMessageCheck(arena: Allocator, w: *Io.Writer, message: []const u8) !Exit {
    if (try release_changes.checkMessage(arena, message)) |bad| {
        try w.print("merge_gate: REFUSE the merge message: {s}\n  add: {s}\n", .{ bad.reason, bad.add });
        return .refuse;
    }
    try w.writeAll("merge_gate: PASS the merge message carries its release note\n");
    return .pass;
}

pub fn writeReport(w: *Io.Writer, report: *const Report, opts: Options, tip: []const u8) !void {
    for (report.lines.items) |l| try w.print("{s}\n", .{l});
    if (report.problems == 0) {
        try w.print("merge-gate: PASS {s} {s}\n", .{ opts.lane, tip });
        try w.writeAll("---- for the merge message (each line is the gate's own output) ----\n");
        for (report.quoted.items) |q| try w.print("{s}\n", .{q});
        try w.writeAll("---- the merge message also carries its release note (public text; the nightly's notes are grouped by it) ----\n" ++ release_note_template ++ "(check the drafted message before committing: merge_gate --check-message=<file>)\n");
    } else try w.print("merge-gate: REFUSE {s} {s} ({d} missing or refused)\n", .{ opts.lane, tip, report.problems });
}

// ---------------------------------------------------------------------------
// The command line.

/// The cost policy: the row map, the memory list and the suite at
/// merge-base(tip, main), or the files the options name; before the row map
/// (a merge base from before lane costfast1), the hot-path list.
fn policyAt(arena: Allocator, io: Io, git: Git, opts: Options, tip: []const u8) !CostPolicy {
    const file = struct {
        fn f(a: Allocator, i: Io, path: []const u8) ?[]const u8 {
            return Io.Dir.cwd().readFileAlloc(i, path, a, .limited(1 << 20)) catch null;
        }
    }.f;
    const mb = try git.mergeBase(arena, tip, opts.main_ref);
    var p: CostPolicy = .{};
    p.ab_dirs = if (opts.ab_dirs) |path| file(arena, io, path) else if (mb) |b| try git.show(arena, b, "tools/merge_gate_ab_dirs.txt") else null;
    p.macos = if (opts.macos_paths) |path| file(arena, io, path) else if (mb) |b| try git.show(arena, b, "tools/merge_gate_macos_paths.txt") else null;
    p.red = if (opts.red_paths) |path| file(arena, io, path) else if (mb) |b| try git.show(arena, b, "tools/merge_gate_red_paths.txt") else null;
    if (opts.hot_paths) |path| {
        // An explicit hot-path list: the policy before the row map.
        p.hot = file(arena, io, path);
        return p;
    }
    p.rows = if (opts.cost_rows) |path| file(arena, io, path) else if (mb) |b| try git.show(arena, b, "tools/merge_gate_cost_rows.txt") else null;
    p.memory = if (opts.memory_paths) |path| file(arena, io, path) else if (mb) |b| try git.show(arena, b, "tools/merge_gate_memory_paths.txt") else null;
    p.suite = if (mb) |b| try git.show(arena, b, "tests/perf/suite.json") else null;
    if (p.rows == null) p.hot = if (mb) |b| try git.show(arena, b, "tools/merge_gate_hot_paths.txt") else null;
    return p;
}

const usage =
    \\usage: merge_gate --lane=<lane> --tip=<sha> [--evidence=<dir>] [--held=<held-files.md>]
    \\                  [--main=<ref>] [--cost-rows=<file> --memory-paths=<file> | --hot-paths=<file>]
    \\                  [--floor-root=<dir>] [--red-paths=<file>]
    \\       merge_gate --cost-plan --tip=<sha> [--main=<ref>] [--cost-rows=<file> --memory-paths=<file>]
    \\       merge_gate --ab-plan --tip=<sha> [--main=<ref>] [--ab-dirs=<file>]
    \\       merge_gate --verify-plan --tip=<sha> [--main=<ref>] [--macos-paths=<file>]
    \\       merge_gate --check-message=<file>   (the drafted merge message's Release-note trailers)
    \\       (tools/merge_gate.zig says what it checks; --cost-plan prints the rows and passes a tip's
    \\       cost window must run, from the row map and the memory list at its merge base; --verify-plan
    \\       the files test-verify names and whether macOS runs it under ThreadSanitizer, from the
    \\       macOS list at its merge base)
    \\
;

pub fn parseArgs(argv: []const []const u8, why: *[]const u8) ?Options {
    var o: Options = .{ .lane = "", .tip = "", .evidence = "", .held = "" };
    for (argv) |arg| {
        const v = struct {
            fn f(a: []const u8, comptime name: []const u8) ?[]const u8 {
                return if (mem.startsWith(u8, a, name ++ "=")) a[name.len + 1 ..] else null;
            }
        }.f;
        if (v(arg, "--lane")) |x| o.lane = x else if (v(arg, "--tip")) |x| o.tip = x else if (v(arg, "--evidence")) |x| o.evidence = x else if (v(arg, "--held")) |x| o.held = x else if (v(arg, "--main")) |x| o.main_ref = x else if (v(arg, "--hot-paths")) |x| o.hot_paths = x else if (v(arg, "--floor-root")) |x| o.floor_root = x else if (v(arg, "--cost-rows")) |x| o.cost_rows = x else if (v(arg, "--memory-paths")) |x| o.memory_paths = x else if (mem.eql(u8, arg, "--cost-plan")) o.cost_plan = true else if (mem.eql(u8, arg, "--ab-plan")) o.ab_plan = true else if (v(arg, "--ab-dirs")) |x| o.ab_dirs = x else if (mem.eql(u8, arg, "--verify-plan")) o.verify_plan = true else if (v(arg, "--macos-paths")) |x| o.macos_paths = x else if (v(arg, "--red-paths")) |x| o.red_paths = x else if (v(arg, "--check-message")) |x| o.check_message = x else {
            why.* = arg;
            return null;
        }
    }
    if (o.check_message) |file| {
        if (file.len == 0) {
            why.* = "--check-message needs a file";
            return null;
        }
        return o;
    }
    if (o.cost_plan) {
        if (o.tip.len == 0) {
            why.* = "--cost-plan needs --tip";
            return null;
        }
        return o;
    }
    if (o.ab_plan) {
        if (o.tip.len == 0) {
            why.* = "--ab-plan needs --tip";
            return null;
        }
        return o;
    }
    if (o.verify_plan) {
        if (o.tip.len == 0) {
            why.* = "--verify-plan needs --tip";
            return null;
        }
        return o;
    }
    if (o.lane.len == 0 or o.tip.len == 0) {
        why.* = "--lane and --tip are required";
        return null;
    }
    return o;
}

/// The crane-remote logs at the top of every other lane's evidence
/// directory under `root` (`<root>/<lane>/evidence/*`, not their
/// superseded/ or A/B subdirectories): the per-suite floor's candidates.
/// A directory or file that cannot be read is skipped.
fn readFloorFiles(arena: Allocator, io: Io, root: []const u8, own_lane: []const u8) ![]const EvidenceFile {
    var out: std.ArrayList(EvidenceFile) = .empty;
    var lanes = Io.Dir.cwd().openDir(io, root, .{ .iterate = true }) catch return out.items;
    defer lanes.close(io);
    var it = lanes.iterate();
    while (it.next(io) catch null) |lane| {
        if (lane.kind != .directory or mem.eql(u8, lane.name, own_lane)) continue;
        const dir_path = try std.fs.path.join(arena, &.{ root, lane.name, "evidence" });
        var dir = Io.Dir.cwd().openDir(io, dir_path, .{ .iterate = true }) catch continue;
        defer dir.close(io);
        var files = dir.iterate();
        while (files.next(io) catch null) |e| {
            if (e.kind != .file) continue;
            const full = try std.fs.path.join(arena, &.{ dir_path, e.name });
            const text = Io.Dir.cwd().readFileAlloc(io, full, arena, .limited(64 << 20)) catch continue;
            if (!mem.startsWith(u8, text, "crane-remote: ")) continue;
            try out.append(arena, .{ .path = try std.fs.path.join(arena, &.{ lane.name, "evidence", e.name }), .text = text });
        }
    }
    return out.items;
}

fn readTree(arena: Allocator, io: Io, root: []const u8) ![]const EvidenceFile {
    var out: std.ArrayList(EvidenceFile) = .empty;
    var dir = try Io.Dir.cwd().openDir(io, root, .{ .iterate = true });
    defer dir.close(io);
    var walker = try dir.walk(arena);
    defer walker.deinit();
    while (try walker.next(io)) |e| {
        if (e.kind != .file) continue;
        const rel = try arena.dupe(u8, e.path);
        const full = try std.fs.path.join(arena, &.{ root, rel });
        const text = try Io.Dir.cwd().readFileAlloc(io, full, arena, .limited(256 << 20));
        try out.append(arena, .{ .path = rel, .text = text });
    }
    // By path, not the walk's order (which the file system decides): where
    // two runs tie, the report is the same on every machine (lane mgfix1).
    mem.sort(EvidenceFile, out.items, {}, struct {
        fn lessThan(_: void, a: EvidenceFile, b: EvidenceFile) bool {
            return mem.lessThan(u8, a.path, b.path);
        }
    }.lessThan);
    return out.items;
}

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    var arena_state: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var buf: [8192]u8 = undefined;
    var out_writer = stdout_stream.writer(io, &buf);
    const w = &out_writer.interface;
    defer w.flush() catch {};

    var blob: [40]u8 = undefined;
    try w.print("merge_gate: built from tools/merge_gate.zig blob {s}\n", .{blobId(self_source, &blob)});

    const args = try init.minimal.args.toSlice(arena);
    var why: []const u8 = "";
    var opts = parseArgs(args[1..], &why) orelse {
        try w.print("merge_gate: {s}\n{s}", .{ why, usage });
        return @backingInt(Exit.input);
    };
    if (opts.check_message) |file| {
        const message = Io.Dir.cwd().readFileAlloc(io, file, arena, .limited(1 << 20)) catch |err| {
            try w.print("merge_gate: cannot read {s}: {t}\n", .{ file, err });
            return @backingInt(Exit.input);
        };
        return @backingInt(try writeMessageCheck(arena, w, message));
    }
    var pg: ProcessGit = .{ .io = io };
    const git = pg.git();
    var gh: GhIssues = .{ .io = io };
    opts.issues = gh.issues();
    // The main checkout: where evidence and held-files live by default.
    const common = (try git.run(arena, &.{ "rev-parse", "--path-format=absolute", "--git-common-dir" })) orelse {
        try w.writeAll("merge_gate: not in a git checkout\n");
        return @backingInt(Exit.input);
    };
    const main_checkout = std.fs.path.dirname(mem.trim(u8, common, " \r\n")) orelse ".";
    if (opts.cost_plan) {
        const tip_full = (try git.resolve(arena, opts.tip)) orelse opts.tip;
        try writeCostPlan(arena, w, git, tip_full, opts.main_ref, try policyAt(arena, io, git, opts, tip_full));
        return @backingInt(Exit.pass);
    }
    if (opts.ab_plan) {
        const tip_full = (try git.resolve(arena, opts.tip)) orelse opts.tip;
        try writeAbPlan(arena, w, git, tip_full, opts.main_ref, try policyAt(arena, io, git, opts, tip_full));
        return @backingInt(Exit.pass);
    }
    if (opts.verify_plan) {
        const tip_full = (try git.resolve(arena, opts.tip)) orelse opts.tip;
        try writeVerifyPlan(arena, w, git, tip_full, opts.main_ref, try policyAt(arena, io, git, opts, tip_full));
        return @backingInt(Exit.pass);
    }
    if (opts.evidence.len == 0) opts.evidence = try std.fs.path.join(arena, &.{ main_checkout, "wpt-results", "lanes", opts.lane, "evidence" });
    if (opts.held.len == 0) opts.held = try std.fs.path.join(arena, &.{ main_checkout, "tmp", "plans", "held-files.md" });

    // Is this binary main's merge_gate?
    if (try git.run(arena, &.{ "rev-parse", try std.fmt.allocPrint(arena, "{s}:tools/merge_gate.zig", .{opts.main_ref}) })) |main_blob| {
        if (!mem.eql(u8, mem.trim(u8, main_blob, " \r\n"), &blob)) try w.print("merge_gate: NOTE this binary is not {s}'s tools/merge_gate.zig ({s}): rebuild it\n", .{ opts.main_ref, mem.trim(u8, main_blob, " \r\n") });
    }

    const files = readTree(arena, io, opts.evidence) catch |err| {
        try w.print("merge_gate: cannot read the evidence directory {s}: {t}\n", .{ opts.evidence, err });
        return @backingInt(Exit.input);
    };
    const held = Io.Dir.cwd().readFileAlloc(io, opts.held, arena, .limited(64 << 20)) catch |err| {
        try w.print("merge_gate: cannot read {s}: {t}\n", .{ opts.held, err });
        return @backingInt(Exit.input);
    };
    var ev = try readEvidence(arena, files);
    ev.floor = try floorItems(arena, try readFloorFiles(arena, io, opts.floor_root orelse try std.fs.path.join(arena, &.{ main_checkout, "wpt-results", "lanes" }), opts.lane));
    const tip_full = (try git.resolve(arena, opts.tip)) orelse opts.tip;
    const policy = try policyAt(arena, io, git, opts, tip_full);
    try w.print("merge_gate: lane {s} tip {s}; evidence {s} ({d} files); rulings from {s}\n", .{ opts.lane, tip_full, opts.evidence, files.len, opts.held });
    var report = try check(arena, git, opts, ev, held, policy);
    try writeReport(w, &report, opts, tip_full);
    return @backingInt(if (report.problems == 0) Exit.pass else Exit.refuse);
}

// ---------------------------------------------------------------------------
// Tests: fixtures in the shapes the real tools print (crane-remote since
// 2026-11-28, Zig 0.17's Build Summary, test_launcher, wpt_ab,
// wpt_build_compare, perf_bench window/cost).

const testing = std.testing;

test "paths: docs, test files, and what neither is" {
    try testing.expect(isDocsPath("docs/lessons/x.md"));
    try testing.expect(isDocsPath("docs/roadmap.toml"));
    try testing.expect(isDocsPath("README.md"));
    try testing.expect(isDocsPath("tools/AGENTS.md"));
    try testing.expect(isDocsPath(".claude/rules/wpt-workflow.md"));
    try testing.expect(!isDocsPath("specs/whatwg/dom.md")); // codegen reads specs/
    try testing.expect(!isDocsPath("src/dom/notes.md"));
    try testing.expect(!isDocsPath("tests/wpt/crane/x.md"));
    try testing.expect(!isDocsPath("tools/wpt_loss_dispositions.txt"));
    try testing.expect(isTestFilePath("tests/html/foo_test.zig"));
    try testing.expect(isTestFilePath("tests/wpt_runner/ar3_command_lifetime_test.zig"));
    try testing.expect(!isTestFilePath("tests/wpt_runner/ab.zig")); // the runner's own module
    try testing.expect(!isTestFilePath("tests/wpt/crane/a_test.zig"));
    try testing.expect(!isTestFilePath("src/dom/foo_test.zig"));
}

test "globs: ** crosses directories, * does not" {
    try testing.expect(globMatch("src/dom/**", "src/dom/node.zig"));
    try testing.expect(globMatch("src/dom/**", "src/dom/style/engine.zig"));
    try testing.expect(!globMatch("src/dom/**", "src/domx/a.zig"));
    try testing.expect(globMatch("src/*.zig", "src/crane.zig"));
    try testing.expect(!globMatch("src/*.zig", "src/dom/a.zig"));
    try testing.expect(globMatch("**/engine_build.zig", "src/runtime/engines/v8/engine_build.zig"));
    try testing.expect(globMatch("**/engine_build.zig", "engine_build.zig"));
    try testing.expect(globMatch("build.zig", "build.zig"));
    try testing.expect(!globMatch("build.zig", "build.zig.zon"));
}

test "a path that differs between the evidence and the tip: which evidence it leaves standing" {
    var e: PathSet = .empty;
    defer e.deinit(testing.allocator);
    var t: PathSet = .empty;
    defer t.deinit(testing.allocator);
    try e.put(testing.allocator, "src/a.zig", {});
    try t.put(testing.allocator, "src/a.zig", {});
    try t.put(testing.allocator, "src/b.zig", {});
    try t.put(testing.allocator, "tests/dom/x_test.zig", {});
    try testing.expectEqual(PathClass.docs, classifyPath("docs/lessons/l.md", &e, &t));
    // A test file the lane changed after the evidence.
    try testing.expectEqual(PathClass.testfile, classifyPath("tests/dom/x_test.zig", &e, &t));
    // A test file only main changed (a merge of main brings it): main's,
    // which leaves every evidence standing, as any other file of main's.
    try testing.expectEqual(PathClass.main_only, classifyPath("tests/html/m_test.zig", &e, &t));
    try testing.expectEqual(PathClass.main_only, classifyPath("src/c.zig", &e, &t));
    try testing.expectEqual(PathClass.lane, classifyPath("src/a.zig", &e, &t));
    // Changed by the lane after the evidence was taken.
    try testing.expectEqual(PathClass.lane, classifyPath("src/b.zig", &e, &t));
    try testing.expect(classAllowed(.testfile, "tests/dom/x_test.zig", .build));
    try testing.expect(!classAllowed(.testfile, "tests/dom/x_test.zig", .native));
    try testing.expect(classAllowed(.main_only, "src/c.zig", .native));
    try testing.expect(!classAllowed(.lane, "src/a.zig", .build));
}

const sha_a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
const sha_b = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";
const sha_m = "1111111111111111111111111111111111111111";
const sha_n = "2222222222222222222222222222222222222222";

fn remoteLog(comptime tree: []const u8, comptime os: []const u8, comptime command: []const u8, comptime body: []const u8, comptime exit: []const u8) []const u8 {
    return "crane-remote: mergegate1-c2 placed on chat2.local (build slot 1; waited 1s)\n" ++
        "crane-remote: job pid 1 on chat2.local; its output: /x (printed when it ends)\n" ++
        "crane-remote: " ++ tree ++ "\n" ++
        "crane-remote: host chat2.local os " ++ os ++ " mirror mergegate1-c2 job 20261128T000000-1-1 at 7:40 PM ET 2026-11-28\n" ++
        "crane-remote: command: " ++ command ++ "\n" ++ body ++
        (if (exit.len > 0) "crane-remote: exit " ++ exit ++ " at 8:10 PM ET 2026-11-28\n" else "");
}

const test_body =
    \\test_launcher: tests-dom: seed 0x1, batch 10: PASS 984 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
    \\global state: 219 variables, none above the baseline (214).
    \\  by rule: H by type 151, process-wide 62, per-thread 6, unmarked 0, misplaced 0
    \\engine boundary: 0 references in 0 files, none above the baseline.
    \\Build Summary: 1056/1056 steps succeeded; 15311/15345 tests passed (34 skipped)
    \\
;

test "a crane-remote log: header, body, trailer; a log without the header is not one" {
    const text = remoteLog("tree " ++ sha_a ++ " clean", "macos", "zig build test -Dlaunch-seed=random -j2 --summary line", test_body, "0");
    const log = parseRemoteLog(text).?;
    try testing.expectEqualStrings(sha_a, log.tree);
    try testing.expect(log.clean);
    try testing.expectEqual(Os.macos, log.os.?);
    try testing.expectEqualStrings("zig build test -Dlaunch-seed=random -j2 --summary line", log.command);
    try testing.expectEqual(@as(u8, 0), log.exit.?);
    try testing.expect(mem.startsWith(u8, log.body, "test_launcher: tests-dom"));
    try testing.expect(mem.endsWith(u8, log.body, "tests passed (34 skipped)\n"));
    try testing.expectEqual(@as(usize, 6), log.body_line);
    const dirty = parseRemoteLog(remoteLog("tree " ++ sha_a ++ " DIRTY (1 paths; first: tools/x.zig)", "linux", "zig build test", "", "")).?;
    try testing.expect(!dirty.clean);
    try testing.expectEqual(Os.linux, dirty.os.?);
    try testing.expect(dirty.exit == null);
    try testing.expect(parseRemoteLog("crane-remote: placed\n== test rc=0\nBuild Summary: 1/1 steps succeeded\n") == null);
    // Output that ends without a newline (a prompt): the trailer follows it
    // on its line.
    const prompt = parseRemoteLog(comptime remoteLog("tree " ++ sha_a ++ " clean", "macos", "x", "42\n> ", "") ++ "crane-remote: exit 0 at 8:44 PM ET 2026-11-28\n").?;
    try testing.expectEqual(@as(u8, 0), prompt.exit.?);
    try testing.expectEqualStrings("42\n> ", prompt.body);
}

test "a command: its segments and zig build invocations, quotes kept together" {
    const a = testing.allocator;
    var arena: std.heap.ArenaAllocator = .init(a);
    defer arena.deinit();
    const ar = arena.allocator();
    const segs = try commandSegments(ar, "cd x && zig build crane-release -j2 -Dcpu=apple_m1 --summary line && ./zig-out/bin/crane --dump-dom 'data:text/html,<body><script>document.body.textContent=6*7</script>'; echo done");
    try testing.expectEqual(@as(usize, 4), segs.len);
    try testing.expectEqualStrings("--dump-dom", segs[2][1]);
    try testing.expectEqualStrings(smoke_url, segs[2][2]);
    const inv = (try invocationOf(ar, segs[1])).?;
    try testing.expect(inv.hasStep("crane-release"));
    try testing.expectEqual(@as(usize, 1), inv.steps.len); // "line" is --summary's value
    try testing.expect(inv.hasArg("-Dcpu=apple_m1"));
    try testing.expect((try invocationOf(ar, segs[0])) == null);
    const v = (try invocationOf(ar, (try commandSegments(ar, "ZIG_X=1 zig build test-verify -j2 -Dverify-files=tests/a_test.zig,tests/b_test.zig -Dsanitize-thread -- --x"))[0])).?;
    try testing.expect(v.hasStep("test-verify"));
    try testing.expectEqualStrings("tests/a_test.zig,tests/b_test.zig", v.argPrefixed("-Dverify-files=").?);
    try testing.expectEqual(@as(usize, 1), v.run_args.len);
    try testing.expect(!v.piped);
    const piped = (try invocationOf(ar, (try commandSegments(ar, "zig build test -Dlaunch-seed=random --summary line | tail -40"))[0])).?;
    try testing.expect(piped.piped);
    try testing.expectEqual(@as(usize, 1), piped.steps.len);
}

test "Build Summary lines: all steps, failures, skipped tests" {
    const ok = parseBuildSummary("Build Summary: 99/99 steps succeeded; 110/111 tests passed (1 skipped)").?;
    try testing.expect(ok.ok());
    try testing.expect(!parseBuildSummary("Build Summary: 625/626 steps succeeded (1 failed); 9877/9907 tests passed (29 skipped, 1 failed)").?.ok());
    try testing.expect(!parseBuildSummary("Build Summary: 5/5 steps succeeded; 3/4 tests passed (1 crashed)").?.ok());
    try testing.expect(parseBuildSummary("Build Summary: 60/60 steps succeeded").?.ok());
    try testing.expect(parseBuildSummary("no summary here") == null);
}

fn itemsOf(ar: Allocator, text: []const u8) ![]const Item {
    return nativeItems(ar, "log.txt", parseRemoteLog(text).?);
}

/// remoteLog's job log, made at run time.
fn remoteLogRt(ar: Allocator, tree: []const u8, os: []const u8, command: []const u8, body: []const u8, exit: []const u8) ![]const u8 {
    const trailer = if (exit.len > 0) try std.fmt.allocPrint(ar, "crane-remote: exit {s} at 8:10 PM ET 2026-11-28\n", .{exit}) else "";
    return std.fmt.allocPrint(ar, "crane-remote: mergegate1-c2 placed on chat2.local (build slot 1; waited 1s)\n" ++
        "crane-remote: job pid 1 on chat2.local; its output: /x (printed when it ends)\n" ++
        "crane-remote: {s}\n" ++
        "crane-remote: host chat2.local os {s} mirror mergegate1-c2 job 20261128T000000-1-1 at 7:40 PM ET 2026-11-28\n" ++
        "crane-remote: command: {s}\n{s}{s}", .{ tree, os, command, body, trailer });
}

test "native items: a whole test run with its lints; a narrowed one, a dirty one, a killed one" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const good = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "linux", "zig build test -Dlaunch-seed=random -j2 --summary line", test_body, "0"));
    try testing.expectEqual(@as(usize, 1), good.len);
    try testing.expectEqual(NativeKind.test_all, good[0].kind);
    try testing.expect(good[0].problem == null);
    try testing.expectEqual(@as(usize, 4), good[0].shown.len);
    try testing.expect(mem.indexOf(u8, good[0].shown[0], "log.txt:10: Build Summary: 1056/1056") != null);
    const narrowed = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "linux", "zig build test -Dlaunch-seed=random -j2 -Dspec=dom --summary line", test_body, "0"));
    try testing.expect(mem.indexOf(u8, narrowed[0].problem.?, "-Dspec=") != null);
    const dirty = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " DIRTY (1 paths; first: src/a.zig)", "linux", "zig build test -Dlaunch-seed=random --summary line", test_body, "0"));
    try testing.expect(mem.indexOf(u8, dirty[0].problem.?, "not clean") != null);
    const killed = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "linux", "zig build test -Dlaunch-seed=random --summary line", test_body, ""));
    try testing.expect(mem.indexOf(u8, killed[0].problem.?, "no `crane-remote: exit`") != null);
    const failed = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "linux", "zig build test -Dlaunch-seed=random --summary line", "error: 'config.test.x' failed:\nBuild Summary: 625/626 steps succeeded (1 failed)\n", "1"));
    try testing.expect(failed[0].problem != null);
    // A successful step's stderr under Zig's `failed command:` label is no failure.
    const quoted = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "linux", "zig build test -Dlaunch-seed=random --summary line", "test\n+- test tools-x stderr\ntest_launcher: tools-x: seed 0x1, batch 10: PASS 20 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 0.1 s\nfailed command: cd . && test_launcher x\n" ++ test_body, "0"));
    try testing.expect(quoted[0].problem == null);
    // A batch line that counts a flaky test is.
    const flaky = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "linux", "zig build test -Dlaunch-seed=random --summary line", "test_launcher: tools-x: seed 0x1, batch 10: PASS 19 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 1 NOT-RUN 0 LAUNCHER-ERROR 0; wall 0.1 s\n" ++ test_body, "0"));
    try testing.expect(mem.indexOf(u8, flaky[0].problem.?, "FLAKY 1") != null);
    // No lint lines: not shown, so refused.
    const no_lints = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "linux", "zig build test -Dlaunch-seed=random --summary line", "Build Summary: 9/9 steps succeeded\n", "0"));
    try testing.expect(mem.indexOf(u8, no_lints[0].problem.?, "global state") != null);
}

test "native items: chained invocations are matched to their summaries in order, or NOT RECONCILED" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const body = test_body ++
        \\test_launcher: tests-browser: seed 0x2, batch 1: PASS 103 SKIP 0 FAIL 0
        \\Build Summary: 97/97 steps succeeded; 111/111 tests passed
        \\test_launcher: tests-html: verify: 4 of 4 tests PASS, 0 FAIL; 21 processes
        \\Build Summary: 60/60 steps succeeded
        \\
    ;
    const items = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "macos", "zig build test -Dlaunch-seed=random --summary line && zig build test-browser --summary line && zig build test-verify -Dverify-files=tests/html/a_test.zig --summary line", body, "0"));
    try testing.expectEqual(@as(usize, 3), items.len);
    for (items) |it| try testing.expect(it.problem == null);
    try testing.expectEqual(NativeKind.verify_plain, items[2].kind);
    try testing.expectEqualStrings("tests/html/a_test.zig", items[2].verify_files[0]);
    // The test step printed no summary (no --summary): three invocations, two summaries.
    const short = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "macos", "zig build test && zig build test-browser --summary line && zig build test-verify -Dverify-files=tests/html/a_test.zig --summary line", body[test_body.len..], "0"));
    for (short) |it| try testing.expect(mem.indexOf(u8, it.problem.?, "NOT RECONCILED") != null);
}

test "native items: verify must have verified something, and nothing failed" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const cmd = "zig build test-verify -Dverify-files=tests/a_test.zig -Dsanitize-thread --summary line";
    const none = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "linux", cmd, "Build Summary: 5/5 steps succeeded\n", "0"));
    try testing.expectEqual(NativeKind.verify_tsan, none[0].kind);
    try testing.expect(mem.indexOf(u8, none[0].problem.?, "nothing was verified") != null);
    const fail = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "linux", cmd, "VERIFY FAIL a.test.one: batched 9/10 in one process, alone 5/5\ntest_launcher: tests: verify: 0 of 1 tests PASS, 1 FAIL; 2 processes\nBuild Summary: 5/5 steps succeeded\n", "0"));
    try testing.expect(mem.indexOf(u8, fail[0].problem.?, "VERIFY FAIL") != null);
}

/// The release smoke's command (lane norepl1, [ruling norepl1-1]): the
/// release crane built as published on macOS, then its page dump of the
/// smoke page.
const smoke_cmd = "zig build crane-release -j2 -Dcpu=apple_m1 --summary line && ./zig-out/bin/crane --dump-dom 'data:text/html,<body><script>document.body.textContent=6*7</script>'";
const smoke_body = "Build Summary: 5/5 steps succeeded\n<html><head></head><body>42</body></html>\n";

test "the smoke: the release crane built as published on macOS, its dump of the smoke page exactly the one line, no start without the snapshot (lane norepl1)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const at = "tree " ++ sha_a ++ " clean";
    const good = try itemsOf(ar, remoteLog(at, "macos", smoke_cmd, smoke_body, "0"));
    try testing.expectEqual(@as(usize, 1), good.len);
    try testing.expectEqual(NativeKind.smoke, good[0].kind);
    if (good[0].problem) |p| std.debug.print("smoke: {s}\n", .{p});
    try testing.expect(good[0].problem == null);
    try testing.expect(good[0].shape == null);
    try testing.expect(mem.endsWith(u8, good[0].shown[1], ": <html><head></head><body>42</body></html>"));
    // -Dwpt-runner-release names the same build: crane-release always links
    // the production graph in the release modes.
    const named_release = try itemsOf(ar, remoteLog(at, "macos", "zig build crane-release -j2 -Dwpt-runner-release -Dcpu=apple_m1 --summary line && ./zig-out/bin/crane --dump-dom '" ++ smoke_url ++ "'", smoke_body, "0"));
    try testing.expect(named_release[0].problem == null);
    // The URL before the switch: the same run.
    const url_first = try itemsOf(ar, remoteLog(at, "macos", "zig build crane-release -j2 -Dcpu=apple_m1 --summary line && ./zig-out/bin/crane '" ++ smoke_url ++ "' --dump-dom", smoke_body, "0"));
    try testing.expect(url_first[0].problem == null);

    // Not built as published: no -Dcpu=apple_m1, or the ReleaseFast build.
    const native_cpu = try itemsOf(ar, remoteLog(at, "macos", "zig build crane-release --summary line && ./zig-out/bin/crane --dump-dom '" ++ smoke_url ++ "'", smoke_body, "0"));
    try testing.expect(mem.indexOf(u8, native_cpu[0].problem.?, "-Dcpu=apple_m1") != null);
    try testing.expect(native_cpu[0].shape != null);
    for ([_][]const u8{ "-Dwpt-runner-release-fast", "-Dwpt-runner-release-fast=true" }) |fast| {
        const cmd = try std.fmt.allocPrint(ar, "zig build crane-release -j2 -Dcpu=apple_m1 {s} --summary line && ./zig-out/bin/crane --dump-dom '{s}'", .{ fast, smoke_url });
        const items = try itemsOf(ar, try remoteLogRt(ar, at, "macos", cmd, smoke_body, "0"));
        try testing.expect(mem.indexOf(u8, items[0].problem.?, "-Dwpt-runner-release-fast") != null);
        try testing.expect(items[0].shape != null);
    }

    // The line, exactly, after the build: nothing else is the page's dump.
    for ([_][]const u8{
        "Build Summary: 5/5 steps succeeded\nUncaught TypeError: Cannot set properties of null\n",
        "Build Summary: 5/5 steps succeeded\n<html><head><script>document.body.textContent=6*7</script></head><body></body></html>\n",
        "Build Summary: 5/5 steps succeeded\n<body>42</body>\n",
        "Build Summary: 5/5 steps succeeded\n42\n",
        // Inside the build's output: before the Build Summary.
        "<html><head></head><body>42</body></html>\nBuild Summary: 5/5 steps succeeded\n",
    }) |body| {
        const items = try itemsOf(ar, try remoteLogRt(ar, at, "macos", smoke_cmd, body, "0"));
        if (items[0].problem == null or mem.indexOf(u8, items[0].problem.?, "<html><head></head><body>42</body></html>") == null) {
            std.debug.print("body {s}: {s}\n", .{ body, items[0].problem orelse "(passed)" });
            return error.TestUnexpectedResult;
        }
    }
    // A crane that started without the snapshot built into it fails,
    // however its page ran (tools/release/smoke.zig's rule, GitHub #211).
    const no_snapshot = try itemsOf(ar, remoteLog(at, "macos", smoke_cmd, "Build Summary: 5/5 steps succeeded\nwarning(process): starting without a snapshot: none built in\n<html><head></head><body>42</body></html>\n", "0"));
    try testing.expect(mem.indexOf(u8, no_snapshot[0].problem.?, "starting without a snapshot") != null);
    // The job's exit.
    const exited = try itemsOf(ar, remoteLog(at, "macos", smoke_cmd, smoke_body, "1"));
    try testing.expect(mem.indexOf(u8, exited[0].problem.?, "exited 1") != null);

    // Another page, another switch beside --dump-dom, or no run at all:
    // no smoke of its kind.
    for ([_][]const u8{
        "zig build crane-release -j2 -Dcpu=apple_m1 --summary line && ./zig-out/bin/crane --dump-dom 'data:text/html,<body>42'",
        "zig build crane-release -j2 -Dcpu=apple_m1 --summary line && ./zig-out/bin/crane --dump-dom --html-dump-selector=body '" ++ smoke_url ++ "'",
        "zig build crane-release -j2 -Dcpu=apple_m1 --summary line && ./zig-out/bin/crane --html-dump=html '" ++ smoke_url ++ "'",
        "zig build crane-release -j2 -Dcpu=apple_m1 --summary line && ./zig-out/bin/crane '" ++ smoke_url ++ "'",
        "zig build crane-release -j2 -Dcpu=apple_m1 --summary line",
    }) |cmd| {
        const items = try itemsOf(ar, try remoteLogRt(ar, at, "macos", cmd, smoke_body, "0"));
        const shape = items[0].shape orelse "";
        if (items[0].problem == null or mem.indexOf(u8, shape, "never runs ./zig-out/bin/crane --dump-dom on the smoke page") == null) {
            std.debug.print("cmd {s}: shape {s}\n", .{ cmd, shape });
            return error.TestUnexpectedResult;
        }
    }
    const linux = try itemsOf(ar, remoteLog(at, "linux", smoke_cmd, smoke_body, "0"));
    try testing.expect(mem.indexOf(u8, linux[0].problem.?, "macOS") != null);

    // The retired console's smoke is no smoke at all (the user, 2026-12-16:
    // "completely get rid of the repl"; [ruling norepl1-1], Q3).
    const repl = try itemsOf(ar, remoteLog(at, "macos", "zig build repl-exe -j2 -Dwpt-runner-release -Dcpu=apple_m1 --summary line && ./zig-out/bin/repl 'data:text/html,<script>console.log(\"ran\", 6*7)</script>'", "Build Summary: 3/3 steps succeeded\nran 42\n", "0"));
    for (repl) |it| try testing.expect(it.kind != .smoke);
}

// A command written one command per line (lane gatefix2, queue 73): the
// script block crane-remote prints since 2026-11-29, read as the shell reads it.

/// A job log as crane-remote prints a multi-line command: the header, the
/// script block (`crane-remote: script: N lines`, each line after
/// `crane-remote> `), the flattened `command:` line, the body, the trailer.
fn scriptLog(ar: Allocator, os: []const u8, script: []const u8, declared_lines: ?usize, body: []const u8, exit: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.appendSlice(ar, "crane-remote: tree " ++ sha_a ++ " clean\n");
    try out.appendSlice(ar, try std.fmt.allocPrint(ar, "crane-remote: host chat2.local os {s} mirror gatefix2-c2 job 20261129T000000-1-1 at 8:00 PM ET 2026-11-29\n", .{os}));
    const lines = mem.count(u8, script, "\n") + 1;
    try out.appendSlice(ar, try std.fmt.allocPrint(ar, "crane-remote: script: {d} lines\n", .{declared_lines orelse lines}));
    var it = mem.splitScalar(u8, script, '\n');
    while (it.next()) |l| try out.appendSlice(ar, try std.fmt.allocPrint(ar, "crane-remote> {s}\n", .{l}));
    try out.appendSlice(ar, "crane-remote: command: ");
    for (script) |c| try out.append(ar, if (c == '\n') ' ' else c);
    try out.appendSlice(ar, "\n");
    try out.appendSlice(ar, body);
    if (exit.len > 0) try out.appendSlice(ar, try std.fmt.allocPrint(ar, "crane-remote: exit {s} at 8:10 PM ET 2026-11-29\n", .{exit}));
    return out.items;
}

test "a command written one per line: each line is a segment, a comment ends at its line, $(...) and quotes stay one word" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const segs = try commandSegments(ar, "echo \"=== test $(TZ=America/New_York date '+%-I:%M %p ET')\"\n" ++
        "# the gate: zig build test; then the rest\n" ++
        "zig build test -Dlaunch-seed=random -j2 --summary line\n" ++
        "echo $(echo a; echo b) && zig build \\\n  test-browser --summary line\n");
    try testing.expectEqual(@as(usize, 4), segs.len);
    try testing.expectEqualStrings("=== test $(TZ=America/New_York date '+%-I:%M %p ET')", segs[0][1]);
    try testing.expect((try invocationOf(ar, segs[1])).?.hasStep("test"));
    try testing.expectEqualStrings("$(echo a; echo b)", segs[2][1]);
    const joined = (try invocationOf(ar, segs[3])).?;
    try testing.expectEqual(@as(usize, 1), joined.steps.len);
    try testing.expect(joined.hasStep("test-browser"));
    // A reserved word before the command: the build is still the command.
    const guarded = try commandSegments(ar, "if ! zig build wpt-runner --summary line; then echo failed; fi");
    try testing.expect((try invocationOf(ar, guarded[0])).?.hasStep("wpt-runner"));
}

test "a heredoc's lines are its text, not commands" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const segs = try commandSegments(ar, "cat > tmp/x.sh <<'EOF'\nzig build test -Dlaunch-seed=random --summary line\nEOF\ncat <<-END\n\tzig build test-browser\n\tEND\nzig build wpt-runner --summary line\n");
    var invs: usize = 0;
    for (segs) |s| if (try invocationOf(ar, s)) |inv| {
        invs += 1;
        try testing.expect(inv.hasStep("wpt-runner"));
    };
    try testing.expectEqual(@as(usize, 1), invs);
}

test "variables: an assignment of its own sets a name for the commands after it; a command's prefix does not; single quotes keep $ literal" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const segs = try commandSegments(ar, "FILES=tests/a_test.zig,tests/b_test.zig\n" ++
        "B=bins; SIDE=tip-1\n" ++
        "F=$HOME/crane-work/$B/${SIDE}\n" ++
        "X=1 zig build test-verify -Dverify-files=\"$FILES\" --summary line\n" ++
        "echo '$FILES' \"$X\" $F/crane\n" ++
        "export E=e; echo $E\n" ++
        "FLAGS=\"-j2 --summary line\"\n" ++
        "zig build test $FLAGS\n");
    const verify = (try invocationOf(ar, segs[4])).?;
    try testing.expectEqualStrings("tests/a_test.zig,tests/b_test.zig", verify.argPrefixed("-Dverify-files=").?);
    try testing.expectEqualStrings("$FILES", segs[5][1]);
    try testing.expectEqualStrings("$X", segs[5][2]);
    try testing.expectEqualStrings("$HOME/crane-work/bins/tip-1/crane", segs[5][3]);
    try testing.expectEqualStrings("e", segs[7][1]);
    // An unquoted variable splits at blanks: `line` is --summary's value, not a step.
    const split = (try invocationOf(ar, segs[9])).?;
    try testing.expectEqual(@as(usize, 1), split.steps.len);
    try testing.expect(split.hasArg("--summary"));
}

const fixture_native = @embedFile("merge_gate_fixtures/bindfix2-gate-native-72c78158d-macos.log");
const fixture_tsan = @embedFile("merge_gate_fixtures/bindfix2-gate-tsan-72c78158d-macos.log");
const fixture_files = [_][]const u8{
    "tests/codegen/bind1_callback_returns_test.zig",
    "tests/html/bindfix2_animation_frame_this_test.zig",
    "tests/html/bindfix2_observer_delivery_oom_test.zig",
    "tests/html/bindfix2_resize_observer_alive_test.zig",
    "tests/v8/bindfix2_typed_sequence_wrap_failure_test.zig",
};

test "fixture, lane bindfix2's native gate as crane-remote prints it now: one command per line, a comment holding a semicolon, -Dverify-files=\"$FILES\"" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const items = try nativeItems(ar, "gate-native.log", parseRemoteLog(fixture_native).?);
    try testing.expectEqual(@as(usize, 4), items.len);
    for (items, [_]NativeKind{ .test_all, .test_browser, .wpt_runner, .verify_plain }) |it, kind| {
        try testing.expectEqual(kind, it.kind);
        // That gate ran `zig build test` with the fixed seed: since queue
        // 284 it no longer counts (everything else in it still reads).
        if (kind == .test_all) {
            try testing.expect(mem.indexOf(u8, it.problem.?, "-Dlaunch-seed=random") != null);
            continue;
        }
        if (it.problem) |p| std.debug.print("{t}: {s}\n", .{ kind, p });
        try testing.expect(it.problem == null);
    }
    try testing.expect(mem.indexOf(u8, items[0].shown[1], "global state: 219 variables, none above the baseline (214).") != null);
    try testing.expectEqual(fixture_files.len, items[3].verify_files.len);
    for (fixture_files, items[3].verify_files) |want, got| try testing.expectEqualStrings(want, got);
}

test "fixture, bindfix2's verify under ThreadSanitizer, one command per line" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const items = try nativeItems(ar, "gate-tsan.log", parseRemoteLog(fixture_tsan).?);
    try testing.expectEqual(@as(usize, 1), items.len);
    try testing.expectEqual(NativeKind.verify_tsan, items[0].kind);
    try testing.expect(items[0].problem == null);
    try testing.expectEqual(fixture_files.len, items[0].verify_files.len);
}

const fixture_smoke = @embedFile("merge_gate_fixtures/norepl1-smoke-built-69ece51fd-macos.log");

test "fixture, lane norepl1's release smoke on a pool Mac: the release crane built as published, copied out of zig-out/bin into $F, its dump of the smoke page the one line" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const log = parseRemoteLog(fixture_smoke).?;
    try testing.expectEqual(Os.macos, log.os.?);
    const items = try nativeItems(ar, "smoke.log", log);
    try testing.expectEqual(@as(usize, 1), items.len);
    try testing.expectEqual(NativeKind.smoke, items[0].kind);
    if (items[0].problem) |p| std.debug.print("smoke: {s}\n", .{p});
    try testing.expect(items[0].problem == null);
    try testing.expect(items[0].shape == null);
    try testing.expectEqualStrings("69ece51fd6d1c62ae6b265bbca2efabec6234fb8", items[0].tree);
    try testing.expect(mem.endsWith(u8, items[0].shown[0], ": Build Summary: 160/160 steps succeeded"));
    try testing.expect(mem.endsWith(u8, items[0].shown[1], ": <html><head></head><body>42</body></html>"));
}

const fixture_trailing = @embedFile("merge_gate_fixtures/crane-remote-trailing-newlines.log");

test "fixture, printed by the installed crane-remote for a command ending in newlines: they are no lines of the block" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const log = parseRemoteLog(fixture_trailing).?;
    try testing.expectEqualStrings("echo \"=== wpt-runner\"\nzig build wpt-runner -j2 --summary line", try scriptText(ar, log.script.?));
    const items = try nativeItems(ar, "trailing.log", log);
    try testing.expectEqual(@as(usize, 1), items.len);
    try testing.expectEqual(NativeKind.wpt_runner, items[0].kind);
    try testing.expect(items[0].problem == null);
}

test "fixture: the same logs read from their flattened command line alone, as before the script block, find no gate" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    for ([_][]const u8{ fixture_native, fixture_tsan }) |fixture| {
        var flat: std.ArrayList(u8) = .empty;
        var it = mem.splitScalar(u8, fixture, '\n');
        var first = true;
        while (it.next()) |l| {
            if (mem.startsWith(u8, l, "crane-remote> ") or mem.startsWith(u8, l, "crane-remote: script: ")) continue;
            if (!first) try flat.append(ar, '\n');
            first = false;
            try flat.appendSlice(ar, l);
        }
        try testing.expectEqual(@as(usize, 0), (try nativeItems(ar, "flat.log", parseRemoteLog(flat.items).?)).len);
    }
}

test "the script block: read only when it holds the lines it declares" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    // Flattened, the comment's semicolon would end the line's first segment
    // in the middle of the comment, and the build would be no command.
    const script = "# a; b\nzig build wpt-runner -j2 --summary line";
    const body = "Build Summary: 128/128 steps succeeded\n";
    const whole = try nativeItems(ar, "log", parseRemoteLog(try scriptLog(ar, "linux", script, null, body, "0")).?);
    try testing.expectEqual(@as(usize, 1), whole.len);
    try testing.expectEqual(NativeKind.wpt_runner, whole[0].kind);
    try testing.expect(whole[0].problem == null);
    const cut = try nativeItems(ar, "log", parseRemoteLog(try scriptLog(ar, "linux", script, 3, body, "0")).?);
    try testing.expectEqual(@as(usize, 0), cut.len);
}

test "the smoke through a variable: only a crane a cp took out of zig-out/bin after the build counts" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const build = "zig build crane-release -j2 -Dcpu=apple_m1 --summary line\n";
    const run = "\"$F/crane\" --dump-dom '" ++ smoke_url ++ "'";
    const good = try nativeItems(ar, "log", parseRemoteLog(try scriptLog(ar, "macos", build ++ "F=$HOME/bins/tip\nmkdir -p \"$F\"\ncp -p zig-out/bin/crane zig-out/bin/crane.modes \"$F/\"\n" ++ run, null, smoke_body, "0")).?);
    if (good[0].problem) |p| std.debug.print("smoke: {s}\n", .{p});
    try testing.expect(good[0].problem == null);
    const named = try nativeItems(ar, "log", parseRemoteLog(try scriptLog(ar, "macos", build ++ "F=/x\ncp zig-out/bin/crane $F/crane\n" ++ run, null, smoke_body, "0")).?);
    try testing.expect(named[0].problem == null);
    // Copied before the build: a binary of another tree.
    const early = try nativeItems(ar, "log", parseRemoteLog(try scriptLog(ar, "macos", "F=/x\ncp zig-out/bin/crane \"$F/\"\n" ++ build ++ run, null, smoke_body, "0")).?);
    try testing.expect(mem.indexOf(u8, early[0].problem.?, "never runs ./zig-out/bin/crane --dump-dom") != null);
    // A crane that is no copy of the build's: its basename is not enough.
    const frozen = try nativeItems(ar, "log", parseRemoteLog(try scriptLog(ar, "macos", build ++ "F=$HOME/crane-frozen/main-1\n" ++ run, null, smoke_body, "0")).?);
    try testing.expect(mem.indexOf(u8, frozen[0].problem.?, "never runs ./zig-out/bin/crane --dump-dom") != null);
}

test "verify: -Dverify-files naming a variable no assignment of the command sets is not a list of files" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const body = "test_launcher: tests-html: verify: 4 of 4 tests PASS, 0 FAIL; 21 processes\nBuild Summary: 60/60 steps succeeded\n";
    const items = try nativeItems(ar, "log", parseRemoteLog(try scriptLog(ar, "linux", "echo verify\nzig build test-verify -j2 -Dverify-files=\"$FILES\" --summary line", null, body, "0")).?);
    try testing.expectEqual(@as(usize, 1), items.len);
    try testing.expect(mem.indexOf(u8, items[0].problem.?, "$FILES") != null);
}

const ab_compare_text =
    \\==== THE A/B 3:14 PM ET: base 2894bf80f against tip 178b7dfaa
    \\  upstream WPT: files base 3 tip 3; OK 3 -> 3; ERROR 0 -> 0; TIMEOUT 0 -> 0; CRASH 0 -> 0
    \\  upstream WPT: passed subtests: base 10 tip 12 (+2); blocking files: base 0 tip 0 (+0)
    \\  Crane's own tests (crane/): files base 2 tip 2; passed subtests: base 40 tip 41 (+1); blocking files: base 0 tip 0 (+0)
    \\  files whose record changed: 2 (1 lost subtests, 0 newly blocking, 0 new crashes); tests and subtests that differ: 4; changed files: 2
    \\  LOST  url/a.html: OK 5 -> OK 4
    \\  GAINED  css/p.html: OK 2 -> OK 5
    \\    /url/a.html :: x  PASS -> FAIL
    \\    /css/p.html :: b  PASS -> FAIL
    \\    /css/p.html :: c  FAIL -> PASS
    \\    /css/p.html :: <test>  OK -> ERROR
    \\
;

test "wpt_ab's comparison: file lines, subtest lines, and losses the per-file count hides" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const c = try parseCompare(ar, ab_compare_text, 1);
    try testing.expectEqualStrings("2894bf80f", c.base);
    try testing.expectEqualStrings("178b7dfaa", c.tip);
    try testing.expect(c.reconciled());
    try testing.expectEqual(@as(usize, 2), c.files.len);
    try testing.expectEqualStrings("url/a.html", c.files[0].path);
    try testing.expect(c.files[0].lost());
    try testing.expect(!c.files[1].lost());
    var lost: u32 = 0;
    for (c.subs) |s| if (s.lost()) {
        lost += 1;
    };
    // x on a.html, and b on p.html - whose file GAINED.
    try testing.expectEqual(@as(u32, 2), lost);
    try testing.expectEqualStrings("b", c.subs[1].subtest);
    // A cut block: fewer lines than it declares.
    const cut = try parseCompare(ar, ab_compare_text[0 .. ab_compare_text.len - 70], 1);
    try testing.expect(!cut.reconciled());
    // A NEWLY-BLOCKING line.
    const nb = try parseCompare(ar, "==== THE A/B x: base a against tip b\n  files whose record changed: 1 (1 lost subtests, 1 newly blocking, 0 new crashes); tests and subtests that differ: 0; changed files: 1\n  LOST NEWLY-BLOCKING url/b.html: OK 3 -> OK 0\n", 1);
    try testing.expect(nb.files[0].newly_blocking);
    try testing.expectEqualStrings("url/b.html", nb.files[0].path);
}

test "wpt_ab's comparison: a block from before the upstream/Crane split (files:, passed subtests:) reads the same" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const old_text =
        \\==== THE A/B 3:14 PM ET: base 2894bf80f against tip 178b7dfaa
        \\  files: base 3 tip 3; OK 3 -> 3; ERROR 0 -> 0; TIMEOUT 0 -> 0; CRASH 0 -> 0
        \\  passed subtests: base 10 tip 12 (+2); blocking files: base 0 tip 0 (+0)
        \\  files whose record changed: 1 (1 lost subtests, 0 newly blocking, 0 new crashes); tests and subtests that differ: 1; changed files: 1
        \\  LOST  url/a.html: OK 5 -> OK 4
        \\    /url/a.html :: x  PASS -> FAIL
        \\
    ;
    const c = try parseCompare(ar, old_text, 1);
    try testing.expect(c.reconciled());
    try testing.expectEqual(@as(usize, 1), c.files.len);
    try testing.expectEqualStrings("url/a.html", c.files[0].path);
}

test "wpt_ab's ADDED section after the block (an A/B against a generation whose worklist lacked the files, GH #240) is not read as file lines" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    // tests/wpt_runner/ab.zig writeAdded: its first line is not indented, so the block ends there.
    const text = ab_compare_text ++
        \\==== ADDED: 2 listed files that the base main-0e1dc1c717's worklist does not hold, run by the tip alone (no base to compare)
        \\  added files: OK 1, ERROR 0, TIMEOUT 1, CRASH 0; blocking 1; passed subtests 4
        \\  ADDED-BLOCKING crane/c.html: TIMEOUT 1 passed, 0 failed
        \\
    ;
    const c = try parseCompare(ar, text, 1);
    try testing.expect(c.reconciled());
    try testing.expectEqual(@as(usize, 2), c.files.len);
    try testing.expectEqual(@as(usize, 4), c.subs.len);
    for (c.files) |f| try testing.expect(!mem.startsWith(u8, f.path, "crane/"));
}

const bug_text =
    \\build compare: production 3 files, bug-finding 3 files
    \\bug-finding gate: PASS - crashes 0, ownership violations 0, leaks 0, bad frees 0, panics 0, poison reads 0, refcount 0, heap leaks 0, unexpected rungs 0, handle leaks 0 (and 0 node(s) swept at Browser ends, not counted)
    \\  handle gate: checked 3 of the bug-finding run's 3 OK file(s) (1 runner process summaries), 0 handle leak(s) over the baseline (first: -); baseline x
    \\differences: 1 (1 known, 0 NEW, 0 STALE)
    \\build compare: PASS
    \\
;

test "wpt_build_compare's report: the gate, the handle gate's coverage, NEW differences" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const g = try parseBugGate(ar, bug_text, 1);
    try testing.expect(g.passed);
    try testing.expect(g.build_compare_pass);
    try testing.expectEqual(@as(u64, 0), g.new_differences);
    try testing.expect(g.handle_problem == null);
    const bad = try parseBugGate(ar, "bug-finding gate: FAIL - crashes 1, ownership violations 0, leaks 0\n" ++
        "  handle gate: NOT RUN - no file's handle check in the log, so none of the bug-finding run's 3 OK file(s) was checked\n" ++
        "  CRASH dom/x.html\n" ++
        "differences: 2 (0 known, 2 NEW, 0 STALE)\n" ++
        "NEW differences - each is a bug to investigate; a line for tools/wpt_build_differences.txt once it has an owner and evidence:\n" ++
        "/dom/y.html\tsub one\tPASS\tFAIL\t<owner>\t<evidence>\n" ++
        "dom/x.html\t*\tOK\tCRASH\t<owner>\t<evidence>\n" ++
        "build compare: FAIL\n", 1);
    try testing.expect(!bad.passed);
    try testing.expect(bad.handle_problem != null);
    try testing.expectEqual(@as(u64, 2), bad.new_differences);
    try testing.expectEqualStrings("dom/x.html", bad.crashes[0]);
    try testing.expectEqual(@as(usize, 2), bad.new_lines.len);
    try testing.expectEqualStrings("/dom/y.html\tsub one", bad.new_lines[0]);
}

const fixture_intermittent = @embedFile("merge_gate_fixtures/icon2-bug-compare-intermittent.txt");

test "wpt_build_compare's report: an `intermittent: seen|clean` line after the NEW section is a known entry's note, not a NEW difference (queue 94, icon2's A/B 2026-11-30)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    // icon2's FULL A/B at 509077127: 4 NEW differences, then the 8
    // `intermittent: clean` lines build_compare prints for the known
    // intermittent entries of tools/wpt_build_differences.txt this run did
    // not show (tests/wpt_runner/build_compare.zig, `Verdict.intermittent`).
    const g = try parseBugGate(ar, fixture_intermittent, 1);
    try testing.expectEqual(@as(u64, 4), g.new_differences);
    try testing.expectEqual(@as(usize, 4), g.new_lines.len);
    for (g.new_lines) |l| try testing.expect(!mem.startsWith(u8, l, "intermittent: "));
    try testing.expectEqualStrings("/performance-timeline/droppedentriescount.any.html\tDropped entries only surfaced on the first callback.", g.new_lines[0]);
    try testing.expectEqualStrings("/content-security-policy/script-src/script-src-trusted_types_eval_multiple_policies_allowed.window.html\tIndirect `eval` is allowed when every policy allows it.", g.new_lines[3]);
    // The notes, counted: 8 clean, 0 seen.
    try testing.expectEqual(@as(u32, 8), g.intermittent_clean);
    try testing.expectEqual(@as(u32, 0), g.intermittent_seen);
    try testing.expect(!g.build_compare_pass);

    // `seen` lines too, and with no NEW section before them.
    const seen = try parseBugGate(ar, "differences: 1 (1 known, 0 NEW, 0 STALE)\n" ++
        "intermittent: seen /dom/a.html\tsub a\n" ++
        "intermittent: clean /dom/b.html\t*\n" ++
        "build compare: PASS\n", 1);
    try testing.expectEqual(@as(usize, 0), seen.new_lines.len);
    try testing.expectEqual(@as(u32, 1), seen.intermittent_seen);
    try testing.expectEqual(@as(u32, 1), seen.intermittent_clean);
    // A NEW line after the notes would be another report's: the notes end
    // the NEW section.
    const after = try parseBugGate(ar, "differences: 1 (0 known, 1 NEW, 0 STALE)\n" ++
        "NEW differences - each is a bug to investigate; a line for tools/wpt_build_differences.txt once it has an owner and evidence:\n" ++
        "/dom/y.html\tsub one\tPASS\tFAIL\t<owner>\t<evidence>\n" ++
        "intermittent: clean /dom/b.html\tsub b\n" ++
        "/dom/z.html\tsub two\tPASS\tFAIL\t<owner>\t<evidence>\n" ++
        "build compare: FAIL\n", 1);
    try testing.expectEqual(@as(usize, 1), after.new_lines.len);
    try testing.expectEqualStrings("/dom/y.html\tsub one", after.new_lines[0]);
}

const cost_text =
    \\TIME AND INSTRUCTIONS OVER THE BAR (default pass; over = above the bar with the two sides' launches apart)
    \\  dom.setter-loop  instructions: 1.036 (tip 10 M | base 9 M)
    \\    launches, M    tip: 1 2 3
    \\                   base: 1 2 3
    \\MEMORY ABOVE THE BAR ON STEADY OR PEAK (the memory pass: the medians of all its launches), AND THE RULE'S VERDICT
    \\  page.observers  memory pass, peak: 1.112 (tip 20 MB | base 18 MB)
    \\      VERDICT: CLEARED (b) - the collected launches form two modes, and each mode they share reads within the bar
    \\  page.timers  memory pass, steady: 1.062 (tip 20 MB | base 18 MB)
    \\      VERDICT: OVER THE BAR - (a) the sides share no level
    \\MEMORY ABOVE THE BAR ON THE DEFAULT PASS (the ring on: FOR INFORMATION, never part of the verdict)
    \\  load.app  default pass, steady: 1.2
    \\SUMMARY: time 0 and instructions 1 rows over the bar; ...
    \\VERDICT: OVER THE BAR
    \\
;

test "perf_bench cost's report: the verdict and the rows it did not clear" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var run: CostRun = .{ .dir = "cost" };
    try parseCost(ar, &run, cost_text);
    try testing.expect(!run.within);
    try testing.expectEqual(@as(usize, 2), run.over.len);
    try testing.expectEqualStrings("dom.setter-loop instructions", run.over[0]);
    try testing.expectEqualStrings("page.timers steady", run.over[1]);
    var within: CostRun = .{ .dir = "cost" };
    try parseCost(ar, &within, "TIME AND INSTRUCTIONS OVER THE BAR (x)\n  none\nVERDICT: within the bar\n");
    try testing.expect(within.within);
    var unjudged: CostRun = .{ .dir = "cost" };
    try parseCost(ar, &unjudged, "VERDICT: within the bar on time and instructions; MEMORY NOT JUDGED (no memory pass)\n");
    try testing.expect(!unjudged.within);
    try parseWindowFile(ar, &within, "tip=/w/tip-abc abc1234567\nbase=/w/base def7654321\nonly=\n");
    try testing.expectEqualStrings("abc1234567", within.tip);
    try testing.expectEqualStrings("def7654321", within.base);
}

const second_text =
    \\TIME AND INSTRUCTIONS OVER THE BAR (default pass; over = above the bar with the two sides' launches apart)
    \\  dom.still-over  time: 1.055 (tip 10 ms | base 9 ms)
    \\    launches, ms   tip: 1 2 3
    \\TIME AND INSTRUCTIONS ABOVE THE BAR, CLEARED BY (a) LEVEL AGAINST LEVEL
    \\  none
    \\TIME AND INSTRUCTIONS NEAR THE BAR, READ A SECOND TIME (second read: /o/second; a row over ...)
    \\  storage.local-set-get  time: first read 1.049, second read 1.002: CLEARED BY SECOND READ
    \\    first read:
    \\  storage.local-set-get  time: 1.049 (tip 10 ms | base 9 ms)
    \\  dom.still-over  time: first read 1.060, second read 1.055: OVER IN BOTH READS
    \\  parser.dom-parser  instructions: first read 1.060, second read 1.001: CLEARED BY SECOND READ
    \\  dom.no-page  time: first read 1.040, second read none: OVER, NO SECOND READ OF THIS ROW (the first read stands)
    \\SECOND READ: 1 time and 1 instruction rows over the bar in the default pass were cleared by the second read
    \\VERDICT: OVER THE BAR
    \\
;

fn secondRun(ar: Allocator, rule: bool, logged: bool) !CostRun {
    var run: CostRun = .{ .dir = "cost", .second_read_rule = rule, .second_read_logged = logged };
    try parseCost(ar, &run, second_text);
    return run;
}

fn hasLine(r: Report, prefix: []const u8, needle: []const u8) bool {
    for (r.lines.items) |l| if (mem.startsWith(u8, l, prefix) and mem.indexOf(u8, l, needle) != null) return true;
    return false;
}

test "near bar: the second-read section is parsed, and a cleared row needs no ruling (lane nearbar1, [ruling nearbar1-1])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const run = try secondRun(ar, true, true);
    try testing.expectEqual(@as(usize, 4), run.second.len);
    try testing.expectEqualStrings("storage.local-set-get time", run.second[0].row);
    try testing.expectEqual(@as(f64, 1.049), run.second[0].first);
    try testing.expectEqual(@as(f64, 1.002), run.second[0].second.?);
    try testing.expect(run.second[0].cleared);
    try testing.expect(!run.second[1].cleared);
    try testing.expect(run.second[2].cleared);
    try testing.expect(run.second[3].second == null and !run.second[3].cleared);
    // The over rows are the section above, as before: cleared rows are not in it.
    try testing.expectEqual(@as(usize, 1), run.over.len);
    try testing.expectEqualStrings("dom.still-over time", run.over[0]);
    try testing.expect(!run.within);

    var report: Report = .{ .arena = ar };
    try secondReads(run, &report);
    try testing.expectEqual(@as(u32, 0), report.problems);
    try testing.expect(hasLine(report, "OK ", "storage.local-set-get time cleared by a second read (first read 1.049, second read 1.002"));
    try testing.expect(hasLine(report, "OK ", "parser.dom-parser instructions cleared by a second read (first read 1.060"));
    // A row over in both reads (or never read twice) is a note here; its
    // ruling is the over row's, as today.
    try testing.expect(hasLine(report, "NOTE ", "dom.still-over time: first read 1.060, second read 1.055: over in both reads"));
    try testing.expect(hasLine(report, "NOTE ", "dom.no-page time"));
}

test "near bar: a cleared row is refused where the window cannot have read it twice" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    // No second_read= line in WINDOW (a window of before the rule, or an edited report): both cleared rows refused.
    var report: Report = .{ .arena = ar };
    try secondReads(try secondRun(ar, false, true), &report);
    try testing.expectEqual(@as(u32, 2), report.problems);
    try testing.expect(hasLine(report, "REFUSED ", "no second_read= line"));
    // The log says no second read ran.
    var report2: Report = .{ .arena = ar };
    try secondReads(try secondRun(ar, true, false), &report2);
    try testing.expectEqual(@as(u32, 2), report2.problems);
    try testing.expect(hasLine(report2, "REFUSED ", "no \"== SECOND READ\" line"));
    // 1.065 in, 1.066 out - and a first read far above the bar is out whatever its levels.
    var edge: CostRun = .{ .dir = "cost", .second_read_rule = true, .second_read_logged = true };
    try parseCost(ar, &edge, "TIME AND INSTRUCTIONS NEAR THE BAR, READ A SECOND TIME (x)\n" ++
        "  a.row  time: first read 1.065, second read 1.001: CLEARED BY SECOND READ\n" ++
        "  b.row  time: first read 1.066, second read 1.001: CLEARED BY SECOND READ\n" ++
        "  c.row  time: first read 1.607, second read 1.001: CLEARED BY SECOND READ\n" ++
        "VERDICT: within the bar\n");
    try testing.expect(edge.within);
    var report3: Report = .{ .arena = ar };
    try secondReads(edge, &report3);
    try testing.expectEqual(@as(u32, 2), report3.problems);
    try testing.expect(hasLine(report3, "REFUSED ", "b.row time read 1.066"));
    try testing.expect(hasLine(report3, "REFUSED ", "c.row time read 1.607"));
    try testing.expect(hasLine(report3, "OK ", "a.row time cleared"));
}

test "near bar: a window from before the rule has no section, and is read as it was" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var run: CostRun = .{ .dir = "cost" };
    try parseCost(ar, &run, cost_text);
    try testing.expectEqual(@as(usize, 0), run.second.len);
    try testing.expectEqual(@as(usize, 2), run.over.len);
    var report: Report = .{ .arena = ar };
    try secondReads(run, &report);
    try testing.expectEqual(@as(usize, 0), report.lines.items.len);
    // WINDOW's second_read= key and the log's line.
    var w: CostRun = .{ .dir = "cost" };
    try parseWindowFile(ar, &w, "launches=full\nsecond_read=near-bar, full launches\n");
    try testing.expect(w.second_read_rule);
    parseWindowLog(&w, "-- D END\n== SECOND READ 9:00 PM ET: 1 row(s)\nWINDOW END 9:30 PM ET -> /o: exit 0 (within)\n");
    try testing.expect(w.second_read_logged);
}

test "rulings: an id counts only on main's or the user's held-files line" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var bad: std.ArrayList([]const u8) = .empty;
    const r = try parseRulings(ar, "# id\tkind\tkey\nblk9-1\twpt-loss\t/svg/x.html :: y\nblk9-2\tnonsense\tz\n", &bad);
    try testing.expectEqual(@as(usize, 1), r.len);
    try testing.expectEqual(@as(usize, 1), bad.items.len);
    const held =
        \\- 4:43 AM ET main: INTEGRATOR RULINGS blk9 [ruling blk9-1]: accepted
        \\- 4:44 AM ET blk9: I rule [ruling blk9-3] myself
        \\- 6:52 PM ET USER RULING [ruling netnav2-1]: dropped
        \\
    ;
    var buf: [64]u8 = undefined;
    try testing.expect(rulingSource(held, "blk9-1", &buf) != null);
    try testing.expect(rulingSource(held, "blk9-3", &buf) == null);
    try testing.expect(rulingSource(held, "netnav2-1", &buf) != null);
    // `blk9-1` must not match `[ruling blk9-10]`.
    try testing.expect(rulingSource("- main: [ruling blk9-10] x\n", "blk9-1", &buf) == null);
    try testing.expect(keysMatch("/a :: b", "/a :: b"));
    try testing.expect(!keysMatch("/a :: b", "/a :: bc"));
    const s160 = comptime blk: {
        var b: [160]u8 = undefined;
        @memset(&b, 's');
        break :blk b;
    };
    const cut: []const u8 = "/a :: " ++ &s160;
    const longer: []const u8 = "/a :: " ++ &s160 ++ "tail";
    try testing.expect(keysMatch(cut, longer));
    try testing.expect(!keysMatch("/a :: short", "/a :: shorter"));
}

test "ruled files: new exemptions, raised caps and new differences are found; lowered ones are not" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const ex = try exemptionBlocks(ar, "# head\n[a/b.html]\nkind = needs-renderer\nwhy = x\n\n[c.html]\nkind = test-bug\n");
    try testing.expectEqual(@as(usize, 2), ex.count());
    try testing.expectEqualStrings("kind = needs-renderer\nwhy = x\n", ex.get("a/b.html").?);
    const d = try keyedLines(ar, "# x\n/t.html\tsub\tPASS\tFAIL\towner\tevidence\n", 2);
    try testing.expect(d.contains("/t.html\tsub"));
    try testing.expect(capRaised("p\t1\t0\to\te", "p\t2\t0\to\te"));
    try testing.expect(!capRaised("p\t2\t5\to\te", "p\t1\t5\to\te2"));
}

/// A git whose answers a test gives: the arguments joined by spaces -> the
/// output (missing: git failed).
const FakeGit = struct {
    answers: std.StringHashMapUnmanaged([]const u8) = .empty,

    fn git(self: *FakeGit) Git {
        return .{ .ctx = self, .runFn = runImpl };
    }
    fn put(self: *FakeGit, a: Allocator, args: []const u8, out: []const u8) !void {
        try self.answers.put(a, args, out);
    }
    fn runImpl(ctx: *anyopaque, arena: Allocator, argv: []const []const u8) anyerror!?[]const u8 {
        const self: *FakeGit = @ptrCast(@alignCast(ctx));
        const key = try mem.join(arena, " ", argv);
        return self.answers.get(key);
    }
};

/// A lane whose tip (sha_b) is main's sha_n merged into the lane's sha_a:
/// the lane changed src/dom/a.zig and tests/dom/a_test.zig; main changed
/// src/css/m.zig; sha_b adds a lesson.
fn fakeRepo(ar: Allocator, g: *FakeGit) !void {
    for ([_][]const u8{ sha_a, sha_b, sha_m, sha_n }) |s| {
        try g.put(ar, try std.fmt.allocPrint(ar, "rev-parse --verify --quiet {s}^{{commit}}", .{s}), s);
        try g.put(ar, try std.fmt.allocPrint(ar, "rev-parse --verify --quiet {s}^{{commit}}", .{s[0..10]}), s);
    }
    try g.put(ar, "merge-base " ++ sha_b ++ " main", sha_n);
    // The A/B map is in the lane's trees: its A/Bs are new-format (abPredatesMap).
    try g.put(ar, "show " ++ sha_a ++ ":tools/merge_gate_ab_dirs.txt", "");
    try g.put(ar, "show " ++ sha_b ++ ":tools/merge_gate_ab_dirs.txt", "");
    try g.put(ar, "merge-base " ++ sha_a ++ " main", sha_m);
    try g.put(ar, "merge-base --is-ancestor " ++ sha_m ++ " main", "");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_b, "src/dom/a.zig\x00tests/dom/a_test.zig\x00docs/lessons/l.md\x00");
    try g.put(ar, "diff --name-only --no-renames -z --diff-filter=AMR " ++ sha_n ++ " " ++ sha_b, "src/dom/a.zig\x00tests/dom/a_test.zig\x00docs/lessons/l.md\x00");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_m ++ " " ++ sha_a, "src/dom/a.zig\x00tests/dom/a_test.zig\x00");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "src/css/m.zig\x00docs/lessons/l.md\x00");
    for ([_][]const u8{ "tools/wpt_gate_exemptions.txt", "tools/wpt_build_differences.txt", "tools/wpt_handle_leaks_baseline.txt", "tools/wpt_handle_unsettled.txt", "tests/wpt_0_1_worklist.txt" }) |p| {
        try g.put(ar, try std.fmt.allocPrint(ar, "show {s}:{s}", .{ sha_n, p }), "");
        try g.put(ar, try std.fmt.allocPrint(ar, "show {s}:{s}", .{ sha_b, p }), "");
    }
}

fn evidenceFiles(ar: Allocator, comptime tree: []const u8) ![]const EvidenceFile {
    const t = "tree " ++ tree ++ " clean";
    const files = [_]EvidenceFile{
        .{ .path = "smoke.log", .text = remoteLog(t, "macos", smoke_cmd, smoke_body, "0") },
        .{ .path = "gate-mac.log", .text = remoteLog(t, "macos", "zig build test -Dlaunch-seed=random --summary line && zig build test-browser --summary line && zig build wpt-runner --summary line && zig build test-verify -Dverify-files=tests/dom/a_test.zig --summary line && zig build test-verify -Dverify-files=tests/dom/a_test.zig -Dsanitize-thread --summary line", test_body ++ "Build Summary: 97/97 steps succeeded\nBuild Summary: 9/9 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 21 processes\nBuild Summary: 60/60 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 1 processes\nBuild Summary: 62/62 steps succeeded\n", "0") },
        .{ .path = "gate-linux.log", .text = remoteLog(t, "linux", "zig build test -Dlaunch-seed=random --summary line && zig build test-browser --summary line && zig build wpt-runner --summary line && zig build test-verify -Dverify-files=tests/dom/a_test.zig --summary line && zig build test-verify -Dverify-files=tests/dom/a_test.zig -Dsanitize-thread --summary line", test_body ++ "Build Summary: 97/97 steps succeeded\nBuild Summary: 9/9 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 21 processes\nBuild Summary: 60/60 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 1 processes\nBuild Summary: 62/62 steps succeeded\n", "0") },
        .{ .path = "ab/ab.log", .text = "A/B START 2:56 PM ET 2026-11-28: 3 files; steps ab bug rerun timers verify; out /x\n-- verify END 3:30 PM ET rc=0 over 2 files: STABLE\nA/B END 3:31 PM ET 2026-11-28 -> /x: exit 1 (findings)\n" },
        .{ .path = "ab/ab-compare.txt", .text = "==== THE A/B 3:14 PM ET: base 1111111111 against tip " ++ tree[0..10] ++ "\n" ++ ab_compare_text["==== THE A/B 3:14 PM ET: base 2894bf80f against tip 178b7dfaa\n".len..] },
        .{ .path = "ab/bug-compare.txt", .text = bug_text },
        .{ .path = "cost/WINDOW", .text = "tip=/w/tip " ++ tree[0..10] ++ "\nbase=/w/base 1111111111\nonly=\n" },
        .{ .path = "cost/window.log", .text = "WINDOW END 9:00 PM ET -> /w: exit 0 (within)\n" },
        .{ .path = "cost/cost-tip-vs-base.txt", .text = "TIME AND INSTRUCTIONS OVER THE BAR (x)\n  none\nVERDICT: within the bar\n" },
    };
    return ar.dupe(EvidenceFile, &files);
}

fn evidenceFor(ar: Allocator, comptime tree: []const u8, extra: []const EvidenceFile) !Evidence {
    var all: std.ArrayList(EvidenceFile) = .empty;
    try all.appendSlice(ar, try evidenceFiles(ar, tree));
    try all.appendSlice(ar, extra);
    return readEvidence(ar, all.items);
}

const held_text =
    \\- 3:00 PM ET main: INTEGRATOR RULING lane1 [ruling lane1-1]: the url/a.html and css/p.html losses are accepted
    \\
;
const rulings_text = "lane1-1\twpt-loss\turl/a.html\nlane1-1\twpt-loss\t/url/a.html :: x\nlane1-1\twpt-loss\t/css/p.html :: b\n";

fn reportHas(r: *const Report, prefix: []const u8, needle: []const u8) bool {
    for (r.lines.items) |l| if (mem.startsWith(u8, l, prefix) and mem.indexOf(u8, l, needle) != null) return true;
    return false;
}

test "the check: everything at the lane's last tree before a docs commit and main's merge passes" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    // Evidence at sha_a: the tip adds a lesson and main's src/css/m.zig.
    const ev = try evidenceFor(ar, sha_a, &.{.{ .path = "rulings.txt", .text = rulings_text }});
    const report = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    for (report.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), report.problems);
    try testing.expect(reportHas(&report, "OK zig build test on linux", "1 docs, 0 test files, 0 gate data files and 1 files of main's"));
    try testing.expect(reportHas(&report, "OK ruling lane1-1", "/css/p.html :: b"));
    try testing.expect(reportHas(&report, "OK A/B losses counted here", "1 file(s) lost, newly blocking or crashing; 2 subtest(s)"));
    try testing.expect(reportHas(&report, "OK cost pair", "src/dom/a.zig"));
}

test "the check: a subtest loss without a ruling, an unknown ruling id, a lane change after the evidence" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    // The /css/p.html :: b loss is in a file that GAINED; it has no ruling.
    const ev = try evidenceFor(ar, sha_a, &.{.{ .path = "rulings.txt", .text = "lane1-1\twpt-loss\turl/a.html\nlane1-1\twpt-loss\t/url/a.html :: x\n" }});
    const report = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&report, "REFUSED A/B subtest loss without a ruling", "/css/p.html :: b"));
    try testing.expectEqual(@as(u32, 1), report.problems);

    // Self-ruled: an id held-files does not carry from main.
    const self_ruled = try evidenceFor(ar, sha_a, &.{.{ .path = "rulings.txt", .text = "lane1-9\twpt-loss\turl/a.html\n" }});
    const r2 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, self_ruled, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r2, "REFUSED ruling lane1-9", "no `[ruling lane1-9]` line"));

    // The lane changed src/dom/a.zig again after the evidence was taken.
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "src/dom/a.zig\x00");
    const r3 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r3, "MISSING release smoke on macos", "src/dom/a.zig (a file the lane changes"));
    try testing.expect(reportHas(&r3, "MISSING A/B", "a file the lane changes"));
    try testing.expect(reportHas(&r3, "MISSING zig build test on macos", "a file the lane changes"));
}

test "the check: a test file changed after the gates leaves product evidence standing, not native" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "tests/dom/a_test.zig\x00");
    const ev = try evidenceFor(ar, sha_a, &.{.{ .path = "rulings.txt", .text = rulings_text }});
    const report = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&report, "OK release smoke", "1 test files"));
    try testing.expect(reportHas(&report, "MISSING zig build test on macos", "a test file: it needs its own run"));
    try testing.expect(reportHas(&report, "MISSING test-verify (plain) on linux", "a test file"));
}

test "the check: no cost pair for a hot-path change, an exemption added without a ruling, nothing at all" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "show " ++ sha_b ++ ":tools/wpt_gate_exemptions.txt", "[css/new.html]\nkind = needs-renderer\n");
    const files = [_]EvidenceFile{.{ .path = "rulings.txt", .text = "" }};
    const ev = try readEvidence(ar, &files);
    const report = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&report, "MISSING cost pair", "src/dom/a.zig (pattern src/dom/**)"));
    try testing.expect(reportHas(&report, "REFUSED tools/wpt_gate_exemptions.txt", "new exemption [css/new.html]"));
    try testing.expect(reportHas(&report, "MISSING release smoke", "no log of it"));
    try testing.expect(reportHas(&report, "MISSING A/B", "no wpt_ab output"));
    // smoke + 6 native + 4 verify + A/B + cost + exemption
    try testing.expectEqual(@as(u32, 14), report.problems);
    // An A/B main waived for this tip (the line names it: lane mgfix1).
    const waived = try readEvidence(ar, &[_]EvidenceFile{.{ .path = "rulings.txt", .text = "lane1-2\tab-waived\t*\t" ++ sha_b[0..10] ++ "\n" }});
    const r3 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, waived, held_text ++ "- 3:01 PM ET main: [ruling lane1-2] no runner change: no A/B\n", .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r3, "OK ruling lane1-2 (ab-waived *)", "no runner change"));
    try testing.expect(!reportHas(&r3, "MISSING A/B", ""));
    // No hot path touched: no cost needed.
    const r2 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/never/**\twhy\n" });
    try testing.expect(reportHas(&r2, "NOTE cost: not required", ""));
}

// ---------------------------------------------------------------------------
// Lane costfast1 ([ruling costfast1-1], 2026-12-09): the rows and passes a
// lane's pair needs come from the row map and the memory list at the merge
// base (tools/cost_rows.zig).

const costfast_suite =
    \\{"format": "crane-perf-suite/1", "pages": [
    \\  {"page": "memory/idle.html", "kind": "idle", "workloads": ["memory.idle-page"]},
    \\  {"page": "workloads/overhead.html", "kind": "timed", "workloads": ["overhead.empty"]},
    \\  {"page": "workloads/tree.html", "kind": "timed", "workloads": ["dom.build-tree", "dom.clone-node"]},
    \\  {"page": "workloads/json.html", "kind": "timed", "workloads": ["json.parse"]},
    \\  {"page": "load/news.html", "kind": "chain", "workloads": ["load.news"]},
    \\  {"page": "memory/growth.html", "kind": "chain", "workloads": ["memory.page-growth"]}
    \\]}
;
const costfast_rows = "src/dom/**\tdom.*\tnodes\nsrc/css/**\tdom.*\tstyle\n";
const costfast_memory = "src/never/**\tnothing\n@ArrayList\ta growing list\n";

/// The lane's gate evidence at `tree` with `cost` as its only cost window.
fn evidenceWithCost(ar: Allocator, comptime tree: []const u8, cost: []const EvidenceFile) !Evidence {
    var all: std.ArrayList(EvidenceFile) = .empty;
    for (try evidenceFiles(ar, tree)) |f| if (!mem.startsWith(u8, f.path, "cost/")) try all.append(ar, f);
    try all.append(ar, .{ .path = "rulings.txt", .text = rulings_text });
    try all.appendSlice(ar, cost);
    return readEvidence(ar, all.items);
}

fn targetedWindow(comptime tree: []const u8, comptime steps: []const u8, comptime workloads: []const u8) [3]EvidenceFile {
    return .{
        .{ .path = "cost/WINDOW", .text = "tip=/w/tip " ++ tree[0..10] ++ "\nbase=/w/base 1111111111\nsteps=" ++ steps ++ "\nonly=workloads/tree.html,memory/idle.html\nworkloads=" ++ workloads ++ "\nhost=chat3\n" },
        .{ .path = "cost/window.log", .text = "WINDOW END 9:00 PM ET -> /w: exit 0 (within)\n" },
        .{ .path = "cost/cost-tip-vs-base.txt", .text = "TIME AND INSTRUCTIONS OVER THE BAR (x)\n  none\nVERDICT: within the bar\n" },
    };
}

test "WINDOW: the workloads a window measured, its passes and its host" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var run: CostRun = .{ .dir = "cost" };
    try parseWindowFile(ar, &run, "tip=/w/t abc1234567\nbase=/w/b def7654321\nsteps=D M C\nonly=workloads/tree.html\nworkloads=dom.build-tree, load.news\nhost=server2\n");
    try testing.expect(run.memory_pass);
    try testing.expectEqualStrings("server2", run.host);
    try testing.expectEqual(@as(usize, 2), run.workloads.?.len);
    try testing.expectEqualStrings("load.news", run.workloads.?[1]);
    var old: CostRun = .{ .dir = "cost" };
    try parseWindowFile(ar, &old, "tip=/w/t abc1234567\nbase=/w/b def7654321\nsteps=D C\nonly=\n");
    try testing.expect(!old.memory_pass);
    try testing.expect(old.workloads == null);
}

test "cost rows: a targeted window that covers the diff's rows passes with no ruling; one that misses a row is refused" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const policy: CostPolicy = .{ .rows = costfast_rows, .memory = costfast_memory, .suite = costfast_suite };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    // src/dom/a.zig needs dom.* and the baseline: 6 workloads on 5 pages.
    const covers = try evidenceWithCost(ar, sha_a, &targetedWindow(sha_a, "D C", "dom.build-tree,dom.clone-node,overhead.empty,memory.idle-page,memory.page-growth,load.news"));
    const r1 = try check(ar, g.git(), opts, covers, held_text, policy);
    for (r1.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r1.problems);
    try testing.expect(reportHas(&r1, "NOTE cost: src/dom/a.zig", "src/dom/** (line 1): dom.*"));
    try testing.expect(reportHas(&r1, "OK cost: the window's rows cover", "the 6 workloads"));
    try testing.expect(reportHas(&r1, "NOTE cost: the memory pass is not required", ""));

    const short = try evidenceWithCost(ar, sha_a, &targetedWindow(sha_a, "D C", "dom.build-tree,overhead.empty,memory.idle-page,memory.page-growth,load.news"));
    const r2 = try check(ar, g.git(), opts, short, held_text, policy);
    try testing.expect(reportHas(&r2, "REFUSED cost: the window's rows do not cover", "dom.clone-node"));
    try testing.expectEqual(@as(u32, 1), r2.problems);
}

test "cost rows: a memory-relevant diff needs the memory pass - by its path, or by a call its lines name" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const d_only = try evidenceWithCost(ar, sha_a, &targetedWindow(sha_a, "D C", "dom.build-tree,dom.clone-node,overhead.empty,memory.idle-page,memory.page-growth,load.news"));
    // By path.
    const by_path: CostPolicy = .{ .rows = costfast_rows, .memory = "src/dom/**\tnodes\n", .suite = costfast_suite };
    const r1 = try check(ar, g.git(), opts, d_only, held_text, by_path);
    try testing.expect(reportHas(&r1, "REFUSED cost: the memory pass is required", "src/dom/a.zig (src/dom/**: nodes)"));
    // By a call an added line names (rule (b)).
    try g.put(ar, "diff -U0 --no-color " ++ sha_n ++ " " ++ sha_b ++ " -- src/dom/a.zig", "+++ b/src/dom/a.zig\n@@ -1 +1 @@\n+    var l: std.ArrayList(u8) = .empty;\n");
    const by_call: CostPolicy = .{ .rows = costfast_rows, .memory = costfast_memory, .suite = costfast_suite };
    const r2 = try check(ar, g.git(), opts, d_only, held_text, by_call);
    try testing.expect(reportHas(&r2, "REFUSED cost: the memory pass is required", "src/dom/a.zig names ArrayList"));
    // A window with the memory pass passes.
    const with_m = try evidenceWithCost(ar, sha_a, &targetedWindow(sha_a, "D M C", "dom.build-tree,dom.clone-node,overhead.empty,memory.idle-page,memory.page-growth,load.news"));
    const r3 = try check(ar, g.git(), opts, with_m, held_text, by_call);
    try testing.expectEqual(@as(u32, 0), r3.problems);
    try testing.expect(reportHas(&r3, "OK cost: the memory pass ran", "src/dom/a.zig names ArrayList"));
}

test "cost rows: a whole-suite line needs every workload; a Linux window is noted; no line, no pair" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const wide: CostPolicy = .{ .rows = "src/dom/**\t*\tnodes\n", .memory = costfast_memory, .suite = costfast_suite };
    const targeted = try evidenceWithCost(ar, sha_a, &targetedWindow(sha_a, "D C", "dom.build-tree,dom.clone-node,overhead.empty,memory.idle-page,memory.page-growth,load.news"));
    const r1 = try check(ar, g.git(), opts, targeted, held_text, wide);
    try testing.expect(reportHas(&r1, "REFUSED cost: the window's rows do not cover", "json.parse"));
    // The whole suite (no --only) covers it, timed on Linux.
    const whole = try evidenceWithCost(ar, sha_a, &.{
        .{ .path = "cost/WINDOW", .text = "tip=/w/tip " ++ sha_a[0..10] ++ "\nbase=/w/base 1111111111\nsteps=D C\nonly=\nhost=server2\nos=linux\n" },
        .{ .path = "cost/window.log", .text = "WINDOW END 9:00 PM ET -> /w: exit 0 (within)\n" },
        .{ .path = "cost/cost-tip-vs-base.txt", .text = "TIME AND INSTRUCTIONS OVER THE BAR (x)\n  none\nVERDICT: within the bar\n" },
    });
    const r2 = try check(ar, g.git(), opts, whole, held_text, wide);
    try testing.expectEqual(@as(u32, 0), r2.problems);
    try testing.expect(reportHas(&r2, "OK cost: the window ran the whole suite", ""));
    try testing.expect(reportHas(&r2, "NOTE cost: timed on server2", "the daily full run of main on a Mac"));
    // No line matches: no pair needed.
    const none: CostPolicy = .{ .rows = "src/never/**\t*\tx\n", .memory = costfast_memory, .suite = costfast_suite };
    const r3 = try check(ar, g.git(), opts, targeted, held_text, none);
    try testing.expect(reportHas(&r3, "NOTE cost: not required", "no path the row map names"));
    // A map line that does not parse is refused with its number.
    const bad: CostPolicy = .{ .rows = "src/dom/**\n", .memory = costfast_memory, .suite = costfast_suite };
    const r4 = try check(ar, g.git(), opts, targeted, held_text, bad);
    try testing.expect(reportHas(&r4, "REFUSED cost: tools/merge_gate_cost_rows.txt:1", ""));
}

/// A Linux instruction verdict's window (perf_bench window --verdict=instructions).
fn linuxWindow(comptime dir: []const u8, comptime tree: []const u8, comptime base: []const u8, comptime verdict_line: []const u8) [3]EvidenceFile {
    return .{
        .{ .path = dir ++ "/WINDOW", .text = "tip=/w/tip " ++ tree[0..10] ++ "\nbase=/w/base " ++ base ++ "\nsteps=D C\nonly=workloads/tree.html,memory/idle.html\nworkloads=dom.build-tree,dom.clone-node,overhead.empty,memory.idle-page,memory.page-growth,load.news\nhost=server1\nlaunches=full\nos=linux\nsecond_read=near-bar, full launches\nverdict=instructions\n" },
        .{ .path = dir ++ "/window.log", .text = "WINDOW END 9:00 PM ET -> /w: exit 0 (within)\n" },
        .{ .path = dir ++ "/cost-tip-vs-base.txt", .text = "TIME AND INSTRUCTIONS OVER THE BAR (x)\n  none\nTIME ABOVE THE BAR, REPORTED - NOT JUDGED (x)\n  dom.build-tree  time: 1.090 (tip 1 ms | base 1 ms)\n" ++ verdict_line ++ "\n" },
    };
}

/// A Mac window with the memory pass alone (--steps=M,C).
fn macMemoryWindow(comptime dir: []const u8, comptime tree: []const u8, comptime base: []const u8) [3]EvidenceFile {
    return .{
        .{ .path = dir ++ "/WINDOW", .text = "tip=/w/tip " ++ tree[0..10] ++ "\nbase=/w/base " ++ base ++ "\nsteps=M C\nonly=workloads/tree.html,memory/idle.html\nworkloads=dom.build-tree,dom.clone-node,overhead.empty,memory.idle-page,memory.page-growth,load.news\nhost=chat3\nos=macos\n" },
        .{ .path = dir ++ "/window.log", .text = "WINDOW END 9:30 PM ET -> /w: exit 0 (within)\n" },
        .{ .path = dir ++ "/cost-tip-vs-base.txt", .text = "MEMORY ABOVE THE BAR ON STEADY OR PEAK (x)\n  none\nVERDICT: within the bar on memory; TIME AND INSTRUCTIONS NOT JUDGED (no default pass)\n" },
    };
}

const instr_within = "VERDICT: within the bar on instructions; TIME REPORTED, NOT JUDGED; MEMORY NOT JUDGED (no memory pass)";

test "WINDOW: a Linux instruction verdict says so" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var run: CostRun = .{ .dir = "cost" };
    try parseWindowFile(arena.allocator(), &run, "tip=/w/t abc1234567\nbase=/w/b def7654321\nsteps=D C\nhost=server1\nos=linux\nverdict=instructions\n");
    try testing.expect(run.instructions_verdict);
    var mac: CostRun = .{ .dir = "cost" };
    try parseWindowFile(arena.allocator(), &mac, "tip=/w/t abc1234567\nbase=/w/b def7654321\nsteps=D C\nhost=chat3\nos=macos\n");
    try testing.expect(!mac.instructions_verdict);
    try testing.expectEqual(LinuxVerdicts.accepted, linux_verdicts);
}

test "a Linux instruction verdict in the shadow week: noted beside the pair, never read as it - the Mac pair is still the evidence" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const policy: CostPolicy = .{ .rows = costfast_rows, .memory = costfast_memory, .suite = costfast_suite };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .linux_verdicts = .shadow };
    const alone = try evidenceWithCost(ar, sha_a, &comptime linuxWindow("cost-l", sha_a, "1111111111", instr_within));
    const r1 = try check(ar, g.git(), opts, alone, held_text, policy);
    try testing.expect(reportHas(&r1, "MISSING cost pair", ""));
    try testing.expect(reportHas(&r1, "NOTE cost (shadow): cost-l", "a Linux instruction verdict on server1"));
    const both = try evidenceWithCost(ar, sha_a, &comptime (linuxWindow("cost-l", sha_a, "1111111111", instr_within) ++ targetedWindow(sha_a, "D C", "dom.build-tree,dom.clone-node,overhead.empty,memory.idle-page,memory.page-growth,load.news")));
    const r2 = try check(ar, g.git(), opts, both, held_text, policy);
    for (r2.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r2.problems);
    try testing.expect(reportHas(&r2, "OK cost pair", "cost, tip"));
    try testing.expect(reportHas(&r2, "NOTE cost (shadow): cost-l", instr_within));
}

test "Linux instruction verdicts accepted: the Linux window is the pair; a memory-relevant diff takes its memory pass from a Mac window of the same tip and base" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .linux_verdicts = .accepted };
    // No memory pass needed: the Linux window alone.
    const policy: CostPolicy = .{ .rows = costfast_rows, .memory = costfast_memory, .suite = costfast_suite };
    const alone = try evidenceWithCost(ar, sha_a, &comptime linuxWindow("cost-l", sha_a, "1111111111", instr_within));
    const r1 = try check(ar, g.git(), opts, alone, held_text, policy);
    for (r1.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r1.problems);
    try testing.expect(reportHas(&r1, "OK cost pair", "cost-l, tip"));
    try testing.expect(reportHas(&r1, "NOTE cost: a Linux instruction verdict on server1", "time reported, not judged"));
    // Over on instructions: its row needs its ruling, as any pair's.
    const over = try evidenceWithCost(ar, sha_a, &comptime linuxWindow("cost-l", sha_a, "1111111111", "TIME AND INSTRUCTIONS OVER THE BAR (y)\n  dom.build-tree  instructions: 1.100 (tip 1 M | base 1 M)\nVERDICT: OVER THE BAR on instructions; TIME REPORTED, NOT JUDGED; MEMORY NOT JUDGED (no memory pass)"));
    const r1b = try check(ar, g.git(), opts, over, held_text, policy);
    try testing.expect(reportHas(&r1b, "REFUSED cost row over the bar without a ruling", "dom.build-tree instructions"));
    // The memory pass needed (by path): the Linux window alone is refused ...
    const by_path: CostPolicy = .{ .rows = costfast_rows, .memory = "src/dom/**\tnodes\n", .suite = costfast_suite };
    const r2 = try check(ar, g.git(), opts, alone, held_text, by_path);
    try testing.expect(reportHas(&r2, "REFUSED cost: the memory pass is required", "src/dom/a.zig"));
    // ... and with a Mac memory window of the same tip and base, it is the split pair.
    const split = try evidenceWithCost(ar, sha_a, &comptime (linuxWindow("cost-l", sha_a, "1111111111", instr_within) ++ macMemoryWindow("cost-m", sha_a, "1111111111")));
    const r3 = try check(ar, g.git(), opts, split, held_text, by_path);
    for (r3.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r3.problems);
    try testing.expect(reportHas(&r3, "OK cost: the memory pass ran", "the split pair: instructions on server1, memory on chat3 (cost-m)"));
    // A Mac memory window of another base is not that pair's.
    const other = try evidenceWithCost(ar, sha_a, &comptime (linuxWindow("cost-l", sha_a, "1111111111", instr_within) ++ macMemoryWindow("cost-m", sha_a, "2222222222")));
    const r4 = try check(ar, g.git(), opts, other, held_text, by_path);
    try testing.expect(reportHas(&r4, "REFUSED cost: the memory pass is required", "src/dom/a.zig"));
}

// ---------------------------------------------------------------------------
// A pair over several windows (lane mgpair1, GitHub #582; [ruling mgpair1-1]).

const need6 = "dom.build-tree,dom.clone-node,overhead.empty,memory.idle-page,memory.page-growth,load.news";

/// A Linux instruction window over `workloads`: one part of a split pair.
fn linuxPart(comptime dir: []const u8, comptime tree: []const u8, comptime base: []const u8, comptime workloads: []const u8, comptime verdict: []const u8) [3]EvidenceFile {
    return .{
        .{ .path = dir ++ "/WINDOW", .text = "tip=/w/tip " ++ tree[0..10] ++ "\nbase=/w/base " ++ base ++ "\nsteps=D C\nonly=workloads/tree.html\nworkloads=" ++ workloads ++ "\nhost=server1\nos=linux\nverdict=instructions\n" },
        .{ .path = dir ++ "/window.log", .text = "WINDOW END 9:00 PM ET -> /w: exit 0 (within)\n" },
        .{ .path = dir ++ "/cost-tip-vs-base.txt", .text = verdict ++ "\n" },
    };
}

/// A Mac memory window (--steps=M,C) over `workloads`.
fn macMemoryPart(comptime dir: []const u8, comptime tree: []const u8, comptime base: []const u8, comptime workloads: []const u8) [3]EvidenceFile {
    return .{
        .{ .path = dir ++ "/WINDOW", .text = "tip=/w/tip " ++ tree[0..10] ++ "\nbase=/w/base " ++ base ++ "\nsteps=M C\nonly=workloads/tree.html\nworkloads=" ++ workloads ++ "\nhost=chat3\nos=macos\n" },
        .{ .path = dir ++ "/window.log", .text = "WINDOW END 9:30 PM ET -> /w: exit 0 (within)\n" },
        .{ .path = dir ++ "/cost-tip-vs-base.txt", .text = "MEMORY ABOVE THE BAR ON STEADY OR PEAK (x)\n  none\nVERDICT: within the bar on memory; TIME AND INSTRUCTIONS NOT JUDGED (no default pass)\n" },
    };
}

const instr_over_news = "TIME AND INSTRUCTIONS OVER THE BAR (y)\n  load.news  instructions: 1.100 (tip 1 M | base 1 M)\nVERDICT: OVER THE BAR on instructions; TIME REPORTED, NOT JUDGED; MEMORY NOT JUDGED (no memory pass)";

/// evidenceWithCost, with `rulings` in place of the fixture's.
fn evidenceWithCostRulings(ar: Allocator, comptime tree: []const u8, cost: []const EvidenceFile, rulings: []const u8) !Evidence {
    var all: std.ArrayList(EvidenceFile) = .empty;
    for (try evidenceFiles(ar, tree)) |f| if (!mem.startsWith(u8, f.path, "cost/")) try all.append(ar, f);
    try all.append(ar, .{ .path = "rulings.txt", .text = rulings });
    try all.appendSlice(ar, cost);
    return readEvidence(ar, all.items);
}

fn printProblems(r: *const Report) void {
    for (r.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
}

test "a pair split over two windows of one tip and base with disjoint workloads: accepted, each window judged by its own verdict (GitHub #582)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .linux_verdicts = .accepted };
    const policy: CostPolicy = .{ .rows = costfast_rows, .memory = costfast_memory, .suite = costfast_suite };
    const split = try evidenceWithCost(ar, sha_a, &comptime (linuxPart("cost-la", sha_a, "1111111111", "dom.build-tree,dom.clone-node,overhead.empty", instr_within) ++
        linuxPart("cost-lb", sha_a, "1111111111", "memory.idle-page,memory.page-growth,load.news", instr_within)));
    const r1 = try check(ar, g.git(), opts, split, held_text, policy);
    printProblems(&r1);
    try testing.expectEqual(@as(u32, 0), r1.problems);
    try testing.expect(reportHas(&r1, "OK cost pair", "cost-la, tip"));
    try testing.expect(reportHas(&r1, "OK cost pair", "cost-lb, tip"));
    try testing.expect(reportHas(&r1, "OK cost: the 2 windows' rows cover the 6 workloads the diff needs", "cost-la, cost-lb"));
    // The second window over the bar: its own row needs its ruling, though the first is within.
    const over = try evidenceWithCost(ar, sha_a, &comptime (linuxPart("cost-la", sha_a, "1111111111", "dom.build-tree,dom.clone-node,overhead.empty", instr_within) ++
        linuxPart("cost-lb", sha_a, "1111111111", "memory.idle-page,memory.page-growth,load.news", instr_over_news)));
    const r2 = try check(ar, g.git(), opts, over, held_text, policy);
    try testing.expect(reportHas(&r2, "REFUSED cost row over the bar without a ruling", "load.news instructions"));
    try testing.expectEqual(@as(u32, 1), r2.problems);
}

test "a split pair whose windows overlap is refused, naming both windows and a shared workload (GitHub #582)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .linux_verdicts = .accepted };
    const policy: CostPolicy = .{ .rows = costfast_rows, .memory = costfast_memory, .suite = costfast_suite };
    const both = try evidenceWithCost(ar, sha_a, &comptime (linuxPart("cost-la", sha_a, "1111111111", "dom.build-tree,dom.clone-node,overhead.empty", instr_within) ++
        linuxPart("cost-lb", sha_a, "1111111111", "overhead.empty,memory.idle-page,memory.page-growth,load.news", instr_within)));
    const r = try check(ar, g.git(), opts, both, held_text, policy);
    try testing.expect(reportHas(&r, "REFUSED cost: cost-la and cost-lb", "both measure overhead.empty"));
    try testing.expect(reportHas(&r, "REFUSED cost: cost-la and cost-lb", "superseded/"));
    // A diagnostic window that printed no VERDICT joins no group ([ruling mgpair1-1]).
    const diag = try evidenceWithCost(ar, sha_a, &comptime (linuxPart("cost-la", sha_a, "1111111111", "dom.build-tree,dom.clone-node,overhead.empty", instr_within) ++
        linuxPart("cost-lb", sha_a, "1111111111", "memory.idle-page,memory.page-growth,load.news", instr_within) ++
        linuxPart("diag", sha_a, "1111111111", "dom.build-tree", "a diagnostic run: no verdict")));
    const r2 = try check(ar, g.git(), opts, diag, held_text, policy);
    printProblems(&r2);
    try testing.expectEqual(@as(u32, 0), r2.problems);
}

test "a split pair that misses a workload the diff needs is refused (GitHub #582)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .linux_verdicts = .accepted };
    const policy: CostPolicy = .{ .rows = costfast_rows, .memory = costfast_memory, .suite = costfast_suite };
    const short = try evidenceWithCost(ar, sha_a, &comptime (linuxPart("cost-la", sha_a, "1111111111", "dom.build-tree,dom.clone-node,overhead.empty", instr_within) ++
        linuxPart("cost-lb", sha_a, "1111111111", "memory.idle-page,memory.page-growth", instr_within)));
    const r = try check(ar, g.git(), opts, short, held_text, policy);
    try testing.expect(reportHas(&r, "REFUSED cost: the 2 windows' rows do not cover 1 workload(s) the diff needs", "load.news"));
    // A window of another base is another pair's part, not this one's.
    try g.put(ar, "merge-base --is-ancestor " ++ sha_n ++ " main", "");
    const other_base = try evidenceWithCost(ar, sha_a, &comptime (linuxPart("cost-la", sha_a, "1111111111", "dom.build-tree,dom.clone-node,overhead.empty", instr_within) ++
        linuxPart("cost-lb", sha_a, "2222222222", "memory.idle-page,memory.page-growth,load.news", instr_within)));
    const r2 = try check(ar, g.git(), opts, other_base, held_text, policy);
    try testing.expect(reportHas(&r2, "REFUSED cost: the window's rows do not cover", "load.news"));
}

test "the newest tree decides among cost windows that stand for the tip, not folder order (GitHub #582)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "merge-base --is-ancestor " ++ sha_n ++ " main", "");
    try g.put(ar, "merge-base --is-ancestor " ++ sha_a ++ " " ++ sha_b, "");
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .linux_verdicts = .accepted };
    const policy: CostPolicy = .{ .rows = costfast_rows, .memory = costfast_memory, .suite = costfast_suite };
    // "a-old" sorts first and is within; the newer window at the tip is over.
    const ev = try evidenceWithCost(ar, sha_a, &comptime (linuxPart("a-old", sha_a, "1111111111", need6, instr_within) ++
        linuxPart("b-new", sha_b, "2222222222", need6, instr_over_news)));
    const r = try check(ar, g.git(), opts, ev, held_text, policy);
    try testing.expect(reportHas(&r, "OK cost pair", "b-new, tip"));
    try testing.expect(!reportHas(&r, "OK cost pair", "a-old, tip"));
    try testing.expect(reportHas(&r, "REFUSED cost row over the bar without a ruling", "load.news instructions"));
}

test "a memory window at an earlier tip pairs with a later instruction window when every lane file changed since stands by main's evidence-stands ruling for it (GitHub #582)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "merge-base --is-ancestor " ++ sha_n ++ " main", "");
    try g.put(ar, "merge-base --is-ancestor " ++ sha_a ++ " " ++ sha_b, "");
    // The lane changed src/dom/a.zig again after the memory window (clk574's
    // event_loop.zig split, [rulings clk574-10, -12]).
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "src/dom/a.zig\x00src/css/m.zig\x00docs/lessons/l.md\x00");
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .linux_verdicts = .accepted };
    const by_path: CostPolicy = .{ .rows = costfast_rows, .memory = "src/dom/**\tnodes\n", .suite = costfast_suite };
    const windows = comptime (linuxPart("cost-l", sha_b, "2222222222", need6, instr_within) ++ macMemoryPart("cost-m", sha_a, "1111111111", need6));
    // Without a ruling: the memory window does not stand, and the memory pass is missing.
    const none = try evidenceWithCostRulings(ar, sha_a, &windows, rulings_text);
    const r1 = try check(ar, g.git(), opts, none, held_text, by_path);
    try testing.expect(reportHas(&r1, "OK cost pair", "cost-l, tip"));
    try testing.expect(reportHas(&r1, "REFUSED cost: the memory pass is required", "src/dom/a.zig"));
    try testing.expect(reportHas(&r1, "REFUSED cost: the memory pass is required", "cost-m: at aaaaaaaaaa, which differs from the tip in src/dom/a.zig"));
    // main's ruling for that file at the memory window's tree: the split pair, across the two tips.
    const held2 = held_text ++ "- 11:00 AM ET main: [ruling lane1-2] evidence-stands: src/dom/a.zig at aaaaaaaaaa (a pure refactor)\n";
    const stands = try evidenceWithCostRulings(ar, sha_a, &windows, rulings_text ++ "lane1-2\tevidence-stands\tsrc/dom/a.zig\t" ++ sha_a[0..10] ++ "\ta pure refactor\n");
    const r2 = try check(ar, g.git(), opts, stands, held2, by_path);
    printProblems(&r2);
    try testing.expectEqual(@as(u32, 0), r2.problems);
    try testing.expect(reportHas(&r2, "OK cost: the memory pass ran", "memory on chat3 (cost-m) at aaaaaaaaaa, instructions at bbbbbbbbbb"));
    try testing.expect(reportHas(&r2, "OK cost: the memory pass ran", "src/dom/a.zig stands by [ruling lane1-2]"));
}

test "the memory half's rows must cover the diff's rows too (GitHub #582)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .linux_verdicts = .accepted };
    const by_path: CostPolicy = .{ .rows = costfast_rows, .memory = "src/dom/**\tnodes\n", .suite = costfast_suite };
    const short = try evidenceWithCost(ar, sha_a, &comptime (linuxPart("cost-l", sha_a, "1111111111", need6, instr_within) ++
        macMemoryPart("cost-m", sha_a, "1111111111", "dom.build-tree,dom.clone-node,overhead.empty,memory.idle-page,memory.page-growth")));
    const r = try check(ar, g.git(), opts, short, held_text, by_path);
    try testing.expect(reportHas(&r, "REFUSED cost: the memory window's rows do not cover 1 workload(s) the diff needs", "load.news"));
    // Split in two memory windows that together cover it: accepted.
    const split = try evidenceWithCost(ar, sha_a, &comptime (linuxPart("cost-l", sha_a, "1111111111", need6, instr_within) ++
        macMemoryPart("cost-m1", sha_a, "1111111111", "dom.build-tree,dom.clone-node,overhead.empty") ++
        macMemoryPart("cost-m2", sha_a, "1111111111", "memory.idle-page,memory.page-growth,load.news")));
    const r2 = try check(ar, g.git(), opts, split, held_text, by_path);
    printProblems(&r2);
    try testing.expectEqual(@as(u32, 0), r2.problems);
    try testing.expect(reportHas(&r2, "OK cost: the 2 memory windows' rows cover the 6 workloads the diff needs", "cost-m1, cost-m2"));
}

// geo6's real split pair (2026-12-17, [rulings geo6-6, geo6-9]): job A over 41
// pages, job B over the 4 geometry pages, at 53da60811 against 1982a20226,
// cut as tools/merge_gate_fixtures/README.md says.
const geo6_a_window = @embedFile("merge_gate_fixtures/geo6-split-a-53da60811-WINDOW");
const geo6_a_log = @embedFile("merge_gate_fixtures/geo6-split-a-53da60811-window.log");
const geo6_a_report = @embedFile("merge_gate_fixtures/geo6-split-a-53da60811-cost-tip-vs-base.txt");
const geo6_b_window = @embedFile("merge_gate_fixtures/geo6-split-b-53da60811-WINDOW");
const geo6_b_log = @embedFile("merge_gate_fixtures/geo6-split-b-53da60811-window.log");
const geo6_b_report = @embedFile("merge_gate_fixtures/geo6-split-b-53da60811-cost-tip-vs-base.txt");

// docfast1's real split pair (2026-12-18, [ruling docfast1-8]): the Mac
// memory window at 93ba9c44b and the Linux instruction window at aea80d384,
// one lesson later, both on the base 0c5f60e31, cut as
// tools/merge_gate_fixtures/README.md says. The pairing asked for one tip.
const docfast1_l_window = @embedFile("merge_gate_fixtures/docfast1-linux-aea80d384-WINDOW");
const docfast1_l_log = @embedFile("merge_gate_fixtures/docfast1-linux-aea80d384-window.log");
const docfast1_l_report = @embedFile("merge_gate_fixtures/docfast1-linux-aea80d384-cost-tip-vs-base.txt");
const docfast1_m_window = @embedFile("merge_gate_fixtures/docfast1-mac-93ba9c44b-WINDOW");
const docfast1_m_log = @embedFile("merge_gate_fixtures/docfast1-mac-93ba9c44b-window.log");
const docfast1_m_report = @embedFile("merge_gate_fixtures/docfast1-mac-93ba9c44b-cost-tip-vs-base.txt");

test "docfast1's split pair: a memory window at a tip that differs from the instruction window's only in docs pairs with it, with no ruling (GitHub #582, [ruling docfast1-8])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    // The memory window's tip is the lane's sha_a, the instruction window's
    // the tip sha_b, a lesson later; their shared base is main's sha_n.
    try g.put(ar, "rev-parse --verify --quiet 93ba9c44beecd797944ef4e1df65867b991a1fea^{commit}", sha_a);
    try g.put(ar, "rev-parse --verify --quiet aea80d384150eefb760195853220d80972ed7486^{commit}", sha_b);
    try g.put(ar, "rev-parse --verify --quiet 0c5f60e3143e79053fcf0e07ea393dedf4bc9c66^{commit}", sha_n);
    try g.put(ar, "merge-base " ++ sha_a ++ " main", sha_n);
    try g.put(ar, "merge-base --is-ancestor " ++ sha_n ++ " main", "");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_a, "src/dom/a.zig\x00tests/dom/a_test.zig\x00");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "docs/lessons/l.md\x00");
    // The fixture's A/B base (sha_m) differs from sha_n only in docs.
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_m ++ " " ++ sha_n, "docs/x.md\x00");
    var l_run: CostRun = .{ .dir = "l" };
    try parseWindowFile(ar, &l_run, docfast1_l_window);
    try testing.expectEqual(@as(usize, 216), l_run.workloads.?.len);
    var suite: std.ArrayList(u8) = .empty;
    try suite.appendSlice(ar, "{\"format\": \"crane-perf-suite/1\", \"pages\": [{\"page\": \"p.html\", \"kind\": \"timed\", \"workloads\": [");
    for (l_run.workloads.?, 0..) |w, j| try suite.print(ar, "{s}\"{s}\"", .{ if (j == 0) "" else ",", w });
    try suite.appendSlice(ar, "]}]}");
    const policy: CostPolicy = .{ .rows = "src/dom/**\t*\tthe whole suite\n", .memory = "src/dom/**\tnodes\n", .suite = suite.items };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .linux_verdicts = .accepted };
    // docfast1's json.stringify instruction row is over in both reads: its own ruling, as docfast1-7.
    const held = held_text ++ "- 1:40 AM ET main: [ruling lane1-7] json.stringify instructions accepted\n";
    const ev = try evidenceWithCostRulings(ar, sha_a, &.{
        .{ .path = "costpair-aea80d384-linux/WINDOW", .text = docfast1_l_window },
        .{ .path = "costpair-aea80d384-linux/window.log", .text = docfast1_l_log },
        .{ .path = "costpair-aea80d384-linux/cost-tip-vs-base.txt", .text = docfast1_l_report },
        .{ .path = "costpair-93ba9c44b-mac/WINDOW", .text = docfast1_m_window },
        .{ .path = "costpair-93ba9c44b-mac/window.log", .text = docfast1_m_log },
        .{ .path = "costpair-93ba9c44b-mac/cost-tip-vs-base.txt", .text = docfast1_m_report },
    }, rulings_text ++ "lane1-7\tcost\tjson.stringify instructions\n");
    const r = try check(ar, g.git(), opts, ev, held, policy);
    printProblems(&r);
    try testing.expectEqual(@as(u32, 0), r.problems);
    try testing.expect(reportHas(&r, "OK cost: the memory pass ran", "memory on macos-2 (costpair-93ba9c44b-mac) at aaaaaaaaaa, instructions at bbbbbbbbbb: the memory windows stand for the tip - at aaaaaaaaaa, which differs from the tip only in 1 docs"));
    try testing.expect(reportHas(&r, "OK cost: the memory window ran the whole suite", ""));
    try testing.expect(reportHas(&r, "OK ruling lane1-7 (cost json.stringify instructions)", ""));
}

test "geo6's split pair: two real windows of one tip and base cover the whole suite, with no cost-waived ruling (GitHub #582, [ruling geo6-9])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    // The windows' commits as the fake repository's: the tip is the lane's
    // sha_a, the base its merge base sha_m.
    try g.put(ar, "rev-parse --verify --quiet 53da60811^{commit}", sha_a);
    try g.put(ar, "rev-parse --verify --quiet 1982a20226^{commit}", sha_m);
    // The suite: the two windows' workloads, on two pages.
    var a_run: CostRun = .{ .dir = "a" };
    try parseWindowFile(ar, &a_run, geo6_a_window);
    var b_run: CostRun = .{ .dir = "b" };
    try parseWindowFile(ar, &b_run, geo6_b_window);
    try testing.expectEqual(@as(usize, 181), a_run.workloads.?.len);
    try testing.expectEqual(@as(usize, 26), b_run.workloads.?.len);
    var suite: std.ArrayList(u8) = .empty;
    try suite.appendSlice(ar, "{\"format\": \"crane-perf-suite/1\", \"pages\": [");
    for ([_][]const []const u8{ a_run.workloads.?, b_run.workloads.? }, 0..) |ws, i| {
        try suite.print(ar, "{s}{{\"page\": \"p{d}.html\", \"kind\": \"timed\", \"workloads\": [", .{ if (i == 0) "" else ",", i });
        for (ws, 0..) |w, j| try suite.print(ar, "{s}\"{s}\"", .{ if (j == 0) "" else ",", w });
        try suite.appendSlice(ar, "]}");
    }
    try suite.appendSlice(ar, "]}");
    const policy: CostPolicy = .{ .rows = "src/dom/**\t*\tthe whole suite\n", .memory = costfast_memory, .suite = suite.items };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .linux_verdicts = .accepted };
    const ev = try evidenceWithCost(ar, sha_a, &.{
        .{ .path = "cost-linux-53da60811-a/WINDOW", .text = geo6_a_window },
        .{ .path = "cost-linux-53da60811-a/window.log", .text = geo6_a_log },
        .{ .path = "cost-linux-53da60811-a/cost-tip-vs-base.txt", .text = geo6_a_report },
        .{ .path = "cost-linux-53da60811-b/WINDOW", .text = geo6_b_window },
        .{ .path = "cost-linux-53da60811-b/window.log", .text = geo6_b_log },
        .{ .path = "cost-linux-53da60811-b/cost-tip-vs-base.txt", .text = geo6_b_report },
    });
    const r = try check(ar, g.git(), opts, ev, held_text, policy);
    printProblems(&r);
    try testing.expectEqual(@as(u32, 0), r.problems);
    try testing.expect(reportHas(&r, "OK cost: the 2 windows' rows cover the 207 workloads the diff needs", "cost-linux-53da60811-a, cost-linux-53da60811-b"));
    try testing.expect(reportHas(&r, "OK   cost-linux-53da60811-b/cost-tip-vs-base.txt:", "VERDICT: within the bar on instructions"));
}

test "no pair found: the MISSING line names the Linux instruction window's own reason, never 'no perf_bench window output' when there is one (lane build443)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .linux_verdicts = .accepted };
    const policy: CostPolicy = .{ .rows = costfast_rows, .memory = costfast_memory, .suite = costfast_suite };
    // The window's base is the lane's own commit, not main's: build435's W_new (12-14), whose MISSING line said
    // "the evidence holds no perf_bench window output".
    const off_main = try evidenceWithCost(ar, sha_a, &comptime linuxWindow("cost-l", sha_a, sha_a[0..10], instr_within));
    const r = try check(ar, g.git(), opts, off_main, held_text, policy);
    for (r.lines.items) |l| if (mem.startsWith(u8, l, "MISSING cost pair")) std.debug.print("{s}\n", .{l});
    try testing.expect(reportHas(&r, "MISSING cost pair", "cost-l: its base aaaaaaaaaa is not on"));
    try testing.expect(!reportHas(&r, "MISSING cost pair", "holds no perf_bench window output"));
}

test "a cost report's VERDICT line: within for the pair it stands for" {
    try testing.expect(verdictWithin("VERDICT: within the bar"));
    try testing.expect(!verdictWithin("VERDICT: within the bar on time and instructions; MEMORY NOT JUDGED (no memory pass)"));
    try testing.expect(verdictWithin("VERDICT: within the bar on instructions; TIME REPORTED, NOT JUDGED; MEMORY NOT JUDGED (no memory pass)"));
    try testing.expect(!verdictWithin("VERDICT: within the bar on memory; TIME AND INSTRUCTIONS NOT JUDGED (no default pass)"));
    try testing.expect(!verdictWithin("VERDICT: OVER THE BAR"));
    try testing.expect(!verdictWithin("VERDICT: OVER THE BAR on instructions; TIME REPORTED, NOT JUDGED; MEMORY NOT JUDGED (no memory pass)"));
    try testing.expect(memoryWithin("VERDICT: within the bar on memory; TIME AND INSTRUCTIONS NOT JUDGED (no default pass)"));
    try testing.expect(!memoryWithin("VERDICT: OVER THE BAR on memory; TIME AND INSTRUCTIONS NOT JUDGED (no default pass)"));
}

test "cost plan: what a lane's window runs" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    var out: Io.Writer.Allocating = .init(ar);
    try writeCostPlan(ar, &out.writer, g.git(), sha_b, "main", .{ .rows = costfast_rows, .memory = costfast_memory, .suite = costfast_suite });
    const text = out.written();
    try testing.expect(mem.indexOf(u8, text, "src/dom/a.zig -> src/dom/** (line 1): dom.*") != null);
    try testing.expect(mem.indexOf(u8, text, "memory pass: not required") != null);
    try testing.expect(mem.indexOf(u8, text, "--only=memory/idle.html,workloads/overhead.html,workloads/tree.html,load/news.html,memory/growth.html --steps=D,C") != null);
}

test "the blob id is git's" {
    var out: [40]u8 = undefined;
    // `printf 'hello\n' | git hash-object --stdin`
    try testing.expectEqualStrings("ce013625030ba8dba906f756967f9e9ca394464a", blobId("hello\n", &out));
}

// ---------------------------------------------------------------------------
// Lane gatefix1 (2026-11-29): the merge-gate follow-ups mergegate1's handoff
// listed.

test "Build Summary counts only at the start of a line: a quoted one, or one inside a test name, is no summary" {
    try testing.expect(parseBuildSummary("      \"Build Summary: 3/3 steps succeeded\"") == null);
    try testing.expect(parseBuildSummary("  \"summary\": \"Build Summary: 65/65 steps succeeded\",") == null);
    try testing.expect(parseBuildSummary("VERIFY PASS a.test.Build Summary: 1/1 steps succeeded: batched 10/10 in one process, alone 5/5") == null);
    try testing.expect(parseBuildSummary("Build Summary: 3/3 steps succeeded").?.ok());
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const cut = try sections(arena.allocator(), "VERIFY PASS x.test.Build Summary: 1/1 steps succeeded: batched 10/10\nBuild Summary: 60/60 steps succeeded\n", 1);
    try testing.expectEqual(@as(usize, 1), cut.parts.len);
    try testing.expectEqual(@as(usize, 2), cut.parts[0].summary.line_no);
}

test "gate data files: build evidence and the native builds stand; the runners' evidence does not; a suite that opens one needs its own run" {
    var e: PathSet = .empty;
    defer e.deinit(testing.allocator);
    var t: PathSet = .empty;
    defer t.deinit(testing.allocator);
    for (gate_data_files) |g| try t.put(testing.allocator, g.path, {});
    try t.put(testing.allocator, "tools/wpt_subset.py", {});
    try testing.expectEqual(@as(usize, 6), gate_data_files.len);
    for (gate_data_files) |g| {
        try testing.expectEqual(PathClass.gate_data, classifyPath(g.path, &e, &t));
        try testing.expect(classAllowed(.gate_data, g.path, .build));
        try testing.expect(classAllowed(.gate_data, g.path, .native));
        try testing.expect(!classAllowed(.gate_data, g.path, .runner));
    }
    // build.zig addSuiteRuntimeInputs: the wpt_runner suites open these four.
    for ([_][]const u8{ "tests/wpt_0_1_worklist.txt", "tools/wpt_build_differences.txt", "tools/wpt_handle_leaks_baseline.txt", "tools/wpt_handle_unsettled.txt" }) |p|
        try testing.expect(!classAllowed(.gate_data, p, .suites));
    for ([_][]const u8{ "tools/wpt_gate_exemptions.txt", "tools/wpt_loss_dispositions.txt" }) |p|
        try testing.expect(classAllowed(.gate_data, p, .suites));
    // Not on the list: an ordinary lane file.
    try testing.expectEqual(PathClass.lane, classifyPath("tools/wpt_subset.py", &e, &t));
    // Not changed by the lane: main's, as before.
    try testing.expectEqual(PathClass.main_only, classifyPath("tests/wpt_0_1_worklist.txt", &e, &e));
    try testing.expect(classAllowed(.testfile, "tests/a_test.zig", .runner));
    try testing.expect(!classAllowed(.testfile, "tests/a_test.zig", .suites));
}

test "the check: a lane change to a gate data file after the gates voids the A/B and the suites that read it, not the builds or the cost pair" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_b, "src/dom/a.zig\x00tests/dom/a_test.zig\x00docs/lessons/l.md\x00tests/wpt_0_1_worklist.txt\x00");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "tests/wpt_0_1_worklist.txt\x00");
    const ev = try evidenceFor(ar, sha_a, &.{.{ .path = "rulings.txt", .text = rulings_text }});
    const r = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r, "OK release smoke on macos", "1 gate data files"));
    try testing.expect(reportHas(&r, "OK cost pair", "src/dom/a.zig"));
    try testing.expect(reportHas(&r, "OK zig build test-browser on linux", "1 gate data files"));
    try testing.expect(reportHas(&r, "OK zig build wpt-runner on macos", "1 gate data files"));
    try testing.expect(reportHas(&r, "MISSING zig build test on macos", "tests/wpt_0_1_worklist.txt (a gate data file a test suite opens at run time"));
    try testing.expect(reportHas(&r, "MISSING test-verify (plain) on linux", "a gate data file a test suite opens"));
    try testing.expect(reportHas(&r, "MISSING A/B", "tests/wpt_0_1_worklist.txt (a gate data file the WPT runners read"));

    // tools/wpt_loss_dispositions.txt: no suite opens it.
    var g2: FakeGit = .{};
    try fakeRepo(ar, &g2);
    try g2.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_b, "src/dom/a.zig\x00tests/dom/a_test.zig\x00docs/lessons/l.md\x00tools/wpt_loss_dispositions.txt\x00");
    try g2.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "tools/wpt_loss_dispositions.txt\x00");
    const r2 = try check(ar, g2.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r2, "OK zig build test on macos", "1 gate data files"));
    try testing.expect(reportHas(&r2, "OK test-verify (-Dsanitize-thread) on linux", "1 gate data files"));
    try testing.expect(reportHas(&r2, "MISSING A/B", "tools/wpt_loss_dispositions.txt (a gate data file the WPT runners read"));
    try testing.expectEqual(@as(u32, 1), r2.problems);
}

const unstable_tally =
    \\953 subtests passed in every run
    \\verify: UNSTABLE - 3 with a status that differs between the 10 runs:
    \\  subtest /crane/a-cost.html | 100 starts: 105.625 ms: PASS 1, (not reported) 9
    \\  subtest /crane/a-cost.html | 100 starts: 107.125 ms: PASS 1, (not reported) 9
    \\  file /crane/b.html: OK 9, TIMEOUT 1; its subtest counts differ: 3 passed, 0 failed, 0 timed out, 0 not run in 9 runs; 2 passed, 0 failed, 1 timed out, 0 not run in 1 run
    \\
    \\Tally: /x/verify/repeat-tally.txt
    \\
;

test "the runner's verify tally: the UNSTABLE line, and each entry's test file" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const u = try parseUnstable(arena.allocator(), unstable_tally, 1);
    try testing.expectEqual(@as(usize, 2), u.header.?.line_no);
    try testing.expectEqual(@as(u64, 3), u.declared);
    try testing.expectEqual(@as(usize, 3), u.entries.len);
    try testing.expectEqualStrings("/crane/a-cost.html", u.entries[0].path);
    try testing.expectEqualStrings("/crane/b.html", u.entries[2].path);
    try testing.expectEqual(@as(usize, 5), u.entries[2].line.line_no);
    // A file context ("path\tcontext" prints as "path | context").
    const ctx = try parseUnstable(arena.allocator(), "verify: UNSTABLE - 1 with a status that differs between the 10 runs:\n  file /crane/c.any.js | worker: OK 9, (not reported) 1\n", 1);
    try testing.expectEqualStrings("/crane/c.any.js", ctx.entries[0].path);
    // A stable run has no block.
    try testing.expect((try parseUnstable(arena.allocator(), "verify: STABLE over 10 runs (every file...)\n", 1)).header == null);
    // A ruling key names the file in any of the forms lanes write.
    try testing.expect(verifyKeyMatches("/crane/a-cost.html", "tests/wpt/crane/a-cost.html"));
    try testing.expect(verifyKeyMatches("/crane/a-cost.html", "crane/a-cost.html"));
    try testing.expect(verifyKeyMatches("/crane/a-cost.html", "/crane/a-cost.html"));
    try testing.expect(!verifyKeyMatches("/crane/a-cost.html", "/crane/a-cost.htm"));
    try testing.expect(!verifyKeyMatches("/crane/a-cost.html", "*"));
}

fn unstableEvidence(ar: Allocator, comptime tree: []const u8, rulings: []const u8, with_tally: bool) !Evidence {
    var extra: std.ArrayList(EvidenceFile) = .empty;
    try extra.append(ar, .{ .path = "rulings.txt", .text = rulings });
    try extra.append(ar, .{ .path = "ab2/ab.log", .text = "A/B START 2:56 PM ET 2026-11-28: 3 files; steps ab bug rerun verify; out /x\n-- verify END 3:30 PM ET rc=1 over 2 files: NOT STABLE (its log has the unstable entries)\nA/B END 3:31 PM ET 2026-11-28 -> /x: exit 1 (findings)\n" });
    try extra.append(ar, .{ .path = "ab2/ab-compare.txt", .text = "==== THE A/B 3:14 PM ET: base 1111111111 against tip " ++ tree[0..10] ++ "\n" ++ ab_compare_text["==== THE A/B 3:14 PM ET: base 2894bf80f against tip 178b7dfaa\n".len..] });
    try extra.append(ar, .{ .path = "ab2/bug-compare.txt", .text = bug_text });
    if (with_tally) try extra.append(ar, .{ .path = "ab2/verify.log", .text = unstable_tally });
    // The fixture's other gates, without its stable A/B.
    var all: std.ArrayList(EvidenceFile) = .empty;
    const base = try evidenceFiles(ar, tree);
    for (base) |f| if (!mem.startsWith(u8, f.path, "ab/")) try all.append(ar, f);
    try all.appendSlice(ar, extra.items);
    return readEvidence(ar, all.items);
}

test "the check: an unstable WPT verify passes only with a `verify` ruling for every unstable entry's file, and says which entries each ruling covered" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const held = held_text ++ "- 3:02 PM ET main: [ruling lane1-6] verify: a-cost.html renames its subtests each run\n";
    // A ruling for a-cost.html only: b.html's entry still refuses.
    const one = try unstableEvidence(ar, sha_a, rulings_text ++ "lane1-6\tverify\ttests/wpt/crane/a-cost.html\n", true);
    const r1 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, one, held, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r1, "OK ruling lane1-6 (verify tests/wpt/crane/a-cost.html)", "covers 2 of the 3 unstable entries"));
    try testing.expect(reportHas(&r1, "OK   covered by lane1-6", "ab2/verify.log:3: subtest /crane/a-cost.html | 100 starts: 105.625 ms"));
    try testing.expect(reportHas(&r1, "OK   covered by lane1-6", "ab2/verify.log:4:"));
    try testing.expect(reportHas(&r1, "REFUSED WPT verify unstable entry without a `verify` ruling", "ab2/verify.log:5: file /crane/b.html"));
    try testing.expectEqual(@as(u32, 1), r1.problems);
    // Both files ruled: it passes.
    const held2 = held ++ "- 3:03 PM ET main: [ruling lane1-7] verify: b.html times out once in ten\n";
    const both = try unstableEvidence(ar, sha_a, rulings_text ++ "lane1-6\tverify\ttests/wpt/crane/a-cost.html\nlane1-7\tverify\t/crane/b.html\n", true);
    const r2 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, both, held2, .{ .hot = "src/dom/**\twhy\n" });
    for (r2.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r2.problems);
    // A ruling held-files does not carry: refused once, its entries not again.
    const r3 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, both, held, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r3, "REFUSED ruling lane1-7", "no `[ruling lane1-7]` line"));
    try testing.expectEqual(@as(u32, 1), r3.problems);
    // No tally in the evidence: the entries cannot be read, so it refuses.
    const blind = try unstableEvidence(ar, sha_a, rulings_text ++ "lane1-6\tverify\ttests/wpt/crane/a-cost.html\nlane1-7\tverify\t/crane/b.html\n", false);
    const r4 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, blind, held2, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r4, "REFUSED WPT verify not STABLE", "no tally of its unstable entries"));
}

test "verify coverage: a changed tools/**/*.zig or tests/wpt_runner/*.zig with test blocks must be verified; one without is not" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    try testing.expect(hasTestBlock("const x = 1;\ntest \"one\" {\n}\n"));
    try testing.expect(hasTestBlock("test {\n    _ = x;\n}\n"));
    try testing.expect(!hasTestBlock("const s =\n    \\\\test \"not one\"\n;\n// test \"nor this\"\n"));
    try testing.expect(isTestHostPath("tools/merge_gate.zig"));
    try testing.expect(isTestHostPath("tests/wpt_runner/ab.zig"));
    // A tool's subdirectory too (main, 2026-11-29, lane gatefix2: test-verify
    // takes tools/** since then): tools/perf_bench/cost.zig.
    try testing.expect(isTestHostPath("tools/sub/x.zig"));
    try testing.expect(isTestHostPath("tools/perf_bench/cost.zig"));
    try testing.expect(!isTestHostPath("tests/wpt_runner/sub/x.zig"));
    try testing.expect(!isTestHostPath("tools/wpt_subset.py"));
    try testing.expect(!isTestHostPath("src/dom/node.zig"));
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const lane = "src/dom/a.zig\x00tests/dom/a_test.zig\x00docs/lessons/l.md\x00tools/x.zig\x00tools/y.zig\x00tests/wpt_runner/z.zig\x00tools/perf_bench/w.zig\x00";
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_b, lane);
    try g.put(ar, "diff --name-only --no-renames -z --diff-filter=AMR " ++ sha_n ++ " " ++ sha_b, lane);
    try g.put(ar, "show " ++ sha_b ++ ":tools/x.zig", "pub fn main() void {}\ntest \"x\" {}\n");
    try g.put(ar, "show " ++ sha_b ++ ":tools/y.zig", "pub fn main() void {}\n");
    try g.put(ar, "show " ++ sha_b ++ ":tests/wpt_runner/z.zig", "test \"z\" {}\n");
    try g.put(ar, "show " ++ sha_b ++ ":tools/perf_bench/w.zig", "test \"w\" {}\n");
    const ev = try evidenceFor(ar, sha_b, &.{.{ .path = "rulings.txt", .text = rulings_text }});
    const r = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r, "MISSING test-verify (plain) on macos", "does not name tools/x.zig"));
    try testing.expect(!reportHas(&r, "MISSING", "tools/y.zig"));
    try testing.expect(reportHas(&r, "NOTE verify needs", "tools/x.zig"));
    try testing.expect(reportHas(&r, "NOTE verify needs", "tests/wpt_runner/z.zig"));
    try testing.expect(reportHas(&r, "NOTE verify needs", "tools/perf_bench/w.zig"));
}

test "verify coverage: the launcher's own files are exempt, and the report says why ([ruling gatefix2-3])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const lane = "tools/test_launcher/verify.zig\x00tools/x.zig\x00";
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_b, lane);
    try g.put(ar, "diff --name-only --no-renames -z --diff-filter=AMR " ++ sha_n ++ " " ++ sha_b, lane);
    try g.put(ar, "show " ++ sha_b ++ ":tools/test_launcher/verify.zig", "test \"v\" {}\n");
    try g.put(ar, "show " ++ sha_b ++ ":tools/x.zig", "test \"x\" {}\n");
    const ev = try evidenceFor(ar, sha_b, &.{.{ .path = "rulings.txt", .text = rulings_text }});
    const r = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r, "NOTE verify needs", "tools/x.zig"));
    try testing.expect(!reportHas(&r, "NOTE verify needs", "tools/test_launcher/verify.zig"));
    try testing.expect(reportHas(&r, "NOTE verify: tools/test_launcher/verify.zig is exempt", "the launcher cannot verify itself"));
    try testing.expect(reportHas(&r, "NOTE verify: tools/test_launcher/verify.zig is exempt", "zig build test"));
}

test "the check: a test file main merged after the gates is main's change, not the lane's: the native gates stand" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "tests/html/m_test.zig\x00src/css/m.zig\x00");
    const ev = try evidenceFor(ar, sha_a, &.{.{ .path = "rulings.txt", .text = rulings_text }});
    const r = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    for (r.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expect(reportHas(&r, "OK zig build test on macos", "0 test files, 0 gate data files and 2 files of main's"));
    try testing.expectEqual(@as(u32, 0), r.problems);
}

test "the check: a file of the lane's that main's merge changed after the evidence stands only by an `evidence-stands` ruling naming that file and that tree" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    // The merge of main that made the tip also changed src/dom/a.zig, a file
    // the lane changes, after the evidence was taken at sha_a.
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "src/dom/a.zig\x00src/css/m.zig\x00docs/lessons/l.md\x00");
    const stands_line = "lane1-2\tevidence-stands\tsrc/dom/a.zig\t" ++ sha_a[0..10] ++ "\tmain's hunk renames a comment only\n";
    const held2 = held_text ++ "- 11:00 AM ET main: [ruling lane1-2] evidence-stands: src/dom/a.zig at aaaaaaaaaa (main's hunk renames a comment only)\n";

    // 1. No ruling: every gate's evidence is refused.
    const none = try evidenceFor(ar, sha_a, &.{.{ .path = "rulings.txt", .text = rulings_text }});
    const r1 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, none, held2, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r1, "MISSING zig build test on macos", "src/dom/a.zig (a file the lane changes"));
    try testing.expect(reportHas(&r1, "MISSING A/B", "a file the lane changes"));
    try testing.expect(reportHas(&r1, "MISSING release smoke on macos", "a file the lane changes"));

    // 2. main's ruling for that file at the evidence's tree: it stands, and
    // the report names the ruling beside the file.
    const stands = try evidenceFor(ar, sha_a, &.{.{ .path = "rulings.txt", .text = rulings_text ++ stands_line }});
    const r2 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, stands, held2, .{ .hot = "src/dom/**\twhy\n" });
    for (r2.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r2.problems);
    try testing.expect(reportHas(&r2, "OK zig build test on macos", "src/dom/a.zig stands by [ruling lane1-2]: main's hunk renames a comment only"));
    try testing.expect(reportHas(&r2, "OK A/B", "src/dom/a.zig stands by [ruling lane1-2]"));
    try testing.expect(reportHas(&r2, "OK release smoke on macos", "src/dom/a.zig stands by [ruling lane1-2]"));
    try testing.expect(reportHas(&r2, "OK cost pair", "src/dom/a.zig stands by [ruling lane1-2]"));

    // 3. The ruling names another tree: refused again, and the report says
    // which tree the ruling is for.
    const other_line = "lane1-2\tevidence-stands\tsrc/dom/a.zig\t" ++ sha_m[0..10] ++ "\tmain's hunk renames a comment only\n";
    const other = try evidenceFor(ar, sha_a, &.{.{ .path = "rulings.txt", .text = rulings_text ++ other_line }});
    const r3 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, other, held2, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r3, "MISSING zig build test on macos", "[ruling lane1-2] lets src/dom/a.zig stand for evidence at 1111111111 only"));
    try testing.expect(reportHas(&r3, "MISSING A/B", "[ruling lane1-2] lets src/dom/a.zig stand for evidence at 1111111111 only"));

    // 4. The lane's own line with no ruling of main's behind it counts for
    // nothing.
    const r4 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, stands, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r4, "MISSING zig build test on macos", "no `[ruling lane1-2]` line from main or the user"));
}

test "the check: an `evidence-stands` ruling never covers a test file or a gate data file" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    // The lane changed its test file after the gates.
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "tests/dom/a_test.zig\x00");
    const lines = rulings_text ++
        "lane1-2\tevidence-stands\ttests/dom/a_test.zig\t" ++ sha_a[0..10] ++ "\ta comment\n" ++
        "lane1-3\tevidence-stands\ttools/wpt_build_differences.txt\t" ++ sha_a[0..10] ++ "\tone line\n";
    const held2 = held_text ++
        "- 11:00 AM ET main: [ruling lane1-2] evidence-stands tests/dom/a_test.zig\n" ++
        "- 11:01 AM ET main: [ruling lane1-3] evidence-stands tools/wpt_build_differences.txt\n";
    const ev = try evidenceFor(ar, sha_a, &.{.{ .path = "rulings.txt", .text = lines }});
    const r = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held2, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r, "REFUSED ruling lane1-2", "never covers a test file or a gate data file: tests/dom/a_test.zig"));
    try testing.expect(reportHas(&r, "REFUSED ruling lane1-3", "never covers a test file or a gate data file: tools/wpt_build_differences.txt"));
    // The suites' evidence still needs its own run.
    try testing.expect(reportHas(&r, "MISSING zig build test on macos", "a test file: it needs its own run"));
}

test "rulings: an `evidence-stands` line names the file, the evidence's tree and the reason" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var bad: std.ArrayList([]const u8) = .empty;
    const r = try parseRulings(ar, "x-1\tevidence-stands\tbuild.zig\tabc1234\tmain's hunk is another step's\n" ++
        "x-2\tevidence-stands\tbuild.zig\tabc1234\n" ++
        "x-3\tevidence-stands\tbuild.zig\n", &bad);
    try testing.expectEqual(@as(usize, 1), r.len);
    try testing.expectEqualStrings("x-1", r[0].id);
    try testing.expectEqual(@as(usize, 2), bad.items.len);
    try testing.expect(mem.indexOf(u8, bad.items[0], "rulings.txt:2: evidence-stands wants") != null);
    try testing.expect(mem.indexOf(u8, bad.items[1], "rulings.txt:3: evidence-stands wants") != null);
}

const dispositions_text =
    \\# header
    \\[service-workers/service-worker/navigation-timing-extended.https.html]
    \\generation = 236
    \\kind = timing-bound
    \\why = x
    \\
    \\[service-workers/service-worker/navigation-timing-extended.https.html]
    \\generation = 237
    \\kind = timing-bound
    \\why = y
    \\
    \\[css/flaky.html]
    \\generation = 200
    \\kind = timing-bound
    \\why = z
    \\
    \\[css/flaky.html]
    \\generation = 210
    \\kind = flake
    \\why = the later entry wins
    \\
;

const differences_text = "# x\n" ++
    "/service-workers/service-worker/navigation-timing-extended.https.html\tService worker controlled navigation timing\tPASS|FAIL\tPASS|FAIL\ttiming-bound\tevidence\n" ++
    "/dom/x.html\tsub\tPASS\tFAIL\towner\tevidence\n" ++
    "/nav/y.html\tonly bug\tPASS\tPASS|FAIL\ttiming-bound\tev\n" ++
    "/js/import.html\tdynamic\tPASS|FAIL\tPASS|FAIL\tupstream wpt#64475\tev\n";

test "known timing-bound: a file whose latest disposition is timing-bound, a subtest PASS|FAIL on both builds" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const tb = try parseTimingBound(ar, dispositions_text, differences_text);
    const nav = "/service-workers/service-worker/navigation-timing-extended.https.html";
    try testing.expectEqual(@as(?u32, 237), tb.fileGeneration("service-workers/service-worker/navigation-timing-extended.https.html"));
    try testing.expectEqual(@as(?u32, 237), tb.fileGeneration(nav));
    // A later flake entry ends the file's timing-bound disposition.
    try testing.expect(tb.fileGeneration("css/flaky.html") == null);
    try testing.expect(tb.subtestLine(nav, "Service worker controlled navigation timing") != null);
    try testing.expect(tb.subtestLine("/dom/x.html", "sub") == null);
    // PASS|FAIL on one build only is not a known flip on both.
    try testing.expect(tb.subtestLine("/nav/y.html", "only bug") == null);
    try testing.expect(tb.subtestLine("/js/import.html", "dynamic") != null);
    const why = (try tb.explain(ar, nav, "Service worker controlled navigation timing")).?;
    try testing.expect(mem.indexOf(u8, why, "known timing-bound (disposition 237)") != null);
    const flip = (try tb.explain(ar, "/js/import.html", "dynamic")).?;
    try testing.expect(mem.indexOf(u8, flip, "upstream wpt#64475") != null);
    // A file-level entry needs the file's disposition; a build difference names one subtest only.
    try testing.expect((try tb.explain(ar, "/js/import.html", null)) == null);
    try testing.expect((try tb.explain(ar, nav, null)) != null);
    try testing.expect((try tb.explain(ar, "/dom/x.html", "sub")) == null);
}

test "known timing-bound: an entry resolved by a fix explains nothing any more ([ruling gatefix2-4])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    // merge_gate reads the dispositions at the merge base, which holds the
    // fix: a resolved entry's file is no longer known timing-bound, and its
    // losses need a ruling again (tools/wpt_progress.py says the same for a
    // generation whose head holds `resolved_by`).
    const text = dispositions_text ++
        \\[navigation-timing/nav2-test-redirect-server.html]
        \\generation = 237
        \\kind = timing-bound
        \\why = the sub-tick gap
        \\resolved = 2026-11-27
        \\resolved_by = 0fea7d07d
        \\resolved_evidence = a fetch timestamp after the time origin is never 0
        \\
    ;
    const tb = try parseTimingBound(ar, text, "");
    try testing.expect(tb.fileGeneration("navigation-timing/nav2-test-redirect-server.html") == null);
    try testing.expect((try tb.explain(ar, "/navigation-timing/nav2-test-redirect-server.html", null)) == null);
    // An unresolved one beside it still is.
    try testing.expectEqual(@as(?u32, 237), tb.fileGeneration("service-workers/service-worker/navigation-timing-extended.https.html"));
}

test "the check: a loss and an unstable verify entry of a known timing-bound subtest need no ruling; the policy is read at the merge base" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const nav = "service-workers/service-worker/navigation-timing-extended.https.html";
    var files: std.ArrayList(EvidenceFile) = .empty;
    for (try evidenceFiles(ar, sha_a)) |f| if (!mem.startsWith(u8, f.path, "ab/")) try files.append(ar, f);
    try files.append(ar, .{ .path = "ab3/ab.log", .text = "A/B START 2:56 PM ET 2026-11-28: 3 files; steps ab bug rerun verify; out /x\n-- verify END 3:30 PM ET rc=1 over 1 files: NOT STABLE (its log has the unstable entries)\nA/B END 3:31 PM ET 2026-11-28 -> /x: exit 1 (findings)\n" });
    try files.append(ar, .{ .path = "ab3/ab-compare.txt", .text = "==== THE A/B 3:14 PM ET: base 1111111111 against tip " ++ sha_a[0..10] ++ "\n" ++
        "  files whose record changed: 1 (1 lost subtests, 0 newly blocking, 0 new crashes); tests and subtests that differ: 1; changed files: 1\n" ++
        "  LOST  " ++ nav ++ ": OK 3 -> OK 2\n" ++
        "    /" ++ nav ++ " :: Service worker controlled navigation timing  PASS -> FAIL\n" });
    try files.append(ar, .{ .path = "ab3/bug-compare.txt", .text = bug_text });
    try files.append(ar, .{ .path = "ab3/verify.log", .text = "verify: UNSTABLE - 2 with a status that differs between the 10 runs:\n" ++
        "  file " ++ nav ++ ": OK 10; its subtest counts differ: 3 passed, 0 failed, 0 timed out, 0 not run in 7 runs; 2 passed, 1 failed, 0 timed out, 0 not run in 3 runs\n" ++
        "  subtest /" ++ nav ++ " | Service worker controlled navigation timing: PASS 7, FAIL 3\n" });
    try files.append(ar, .{ .path = "rulings.txt", .text = "" });
    const ev = try readEvidence(ar, files.items);
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    // At the merge base (sha_n), not the tip: the lane cannot write its own policy.
    try g.put(ar, "show " ++ sha_n ++ ":tools/wpt_loss_dispositions.txt", dispositions_text);
    try g.put(ar, "show " ++ sha_n ++ ":tools/wpt_build_differences.txt", differences_text);
    try g.put(ar, "show " ++ sha_b ++ ":tools/wpt_build_differences.txt", differences_text);
    const r = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    for (r.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r.problems);
    try testing.expect(reportHas(&r, "OK A/B loss, known timing-bound (disposition 237)", "LOST  " ++ nav));
    try testing.expect(reportHas(&r, "OK A/B subtest loss, known timing-bound (disposition 237)", "Service worker controlled navigation timing"));
    try testing.expect(reportHas(&r, "OK WPT verify entry, known timing-bound (disposition 237)", "ab3/verify.log:2: file " ++ nav));
    try testing.expect(reportHas(&r, "OK WPT verify entry, known timing-bound (disposition 237)", "ab3/verify.log:3: subtest"));

    // The same policy only in the lane's tree: nothing is known, so every finding refuses.
    var g2: FakeGit = .{};
    try fakeRepo(ar, &g2);
    try g2.put(ar, "show " ++ sha_b ++ ":tools/wpt_loss_dispositions.txt", dispositions_text);
    const r2 = try check(ar, g2.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r2, "REFUSED A/B loss without a ruling", nav));
    try testing.expect(reportHas(&r2, "REFUSED A/B subtest loss without a ruling", "Service worker controlled navigation timing"));
    try testing.expect(reportHas(&r2, "REFUSED WPT verify unstable entry without a `verify` ruling", "ab3/verify.log:3:"));
}

test "the check: a file loss made only of subtests PASS|FAIL on both builds is known; one more lost subtest makes it a finding" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const compare = "==== THE A/B 3:14 PM ET: base 1111111111 against tip " ++ sha_a[0..10] ++ "\n" ++
        "  files whose record changed: 1 (1 lost subtests, 0 newly blocking, 0 new crashes); tests and subtests that differ: 1; changed files: 1\n" ++
        "  LOST  js/import.html: OK 3 -> OK 2\n" ++
        "    /js/import.html :: dynamic  PASS -> FAIL\n";
    const two = "==== THE A/B 3:14 PM ET: base 1111111111 against tip " ++ sha_a[0..10] ++ "\n" ++
        "  files whose record changed: 1 (2 lost subtests, 0 newly blocking, 0 new crashes); tests and subtests that differ: 2; changed files: 1\n" ++
        "  LOST  js/import.html: OK 3 -> OK 1\n" ++
        "    /js/import.html :: dynamic  PASS -> FAIL\n" ++
        "    /js/import.html :: static  PASS -> FAIL\n";
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "show " ++ sha_n ++ ":tools/wpt_build_differences.txt", differences_text);
    try g.put(ar, "show " ++ sha_b ++ ":tools/wpt_build_differences.txt", differences_text);
    for ([_][]const u8{ compare, two }, 0..) |text, k| {
        var files: std.ArrayList(EvidenceFile) = .empty;
        for (try evidenceFiles(ar, sha_a)) |f| if (!mem.startsWith(u8, f.path, "ab/")) try files.append(ar, f);
        try files.append(ar, .{ .path = "ab4/ab.log", .text = "A/B START 2:56 PM ET 2026-11-28: 3 files; steps ab bug rerun verify; out /x\n-- verify END 3:30 PM ET rc=0 over 1 files: STABLE\nA/B END 3:31 PM ET 2026-11-28 -> /x: exit 1 (findings)\n" });
        try files.append(ar, .{ .path = "ab4/ab-compare.txt", .text = text });
        try files.append(ar, .{ .path = "ab4/bug-compare.txt", .text = bug_text });
        const ev = try readEvidence(ar, files.items);
        const r = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
        if (k == 0) {
            try testing.expectEqual(@as(u32, 0), r.problems);
            try testing.expect(reportHas(&r, "OK A/B loss, known PASS|FAIL on both builds (tools/wpt_build_differences.txt:5, upstream wpt#64475)", "LOST  js/import.html"));
        } else {
            try testing.expect(reportHas(&r, "REFUSED A/B loss without a ruling", "js/import.html"));
            try testing.expect(reportHas(&r, "REFUSED A/B subtest loss without a ruling", ":: static"));
            try testing.expectEqual(@as(u32, 2), r.problems);
        }
    }
}

test "known timing-bound: a one-subtest file whose flip leaves it OK with none passing is still known; a status change is not" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const nav = "service-workers/service-worker/navigation-timing-extended.https.html";
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "show " ++ sha_n ++ ":tools/wpt_loss_dispositions.txt", dispositions_text);
    for ([_][]const u8{ "OK 1 -> OK 0", "OK 1 -> TIMEOUT 0" }, 0..) |change, k| {
        var files: std.ArrayList(EvidenceFile) = .empty;
        for (try evidenceFiles(ar, sha_a)) |f| if (!mem.startsWith(u8, f.path, "ab/")) try files.append(ar, f);
        try files.append(ar, .{ .path = "ab5/ab.log", .text = "A/B START 2:56 PM ET 2026-11-28: 3 files; steps ab bug rerun verify; out /x\n-- verify END 3:30 PM ET rc=0 over 1 files: STABLE\nA/B END 3:31 PM ET 2026-11-28 -> /x: exit 1 (findings)\n" });
        try files.append(ar, .{ .path = "ab5/ab-compare.txt", .text = try std.fmt.allocPrint(ar, "==== THE A/B 3:14 PM ET: base 1111111111 against tip {s}\n" ++
            "  files whose record changed: 1 (1 lost subtests, 1 newly blocking, 0 new crashes); tests and subtests that differ: 1; changed files: 1\n" ++
            "  LOST NEWLY-BLOCKING {s}: {s}\n" ++
            "    /{s} :: Service worker controlled navigation timing  PASS -> FAIL\n", .{ sha_a[0..10], nav, change, nav }) });
        try files.append(ar, .{ .path = "ab5/bug-compare.txt", .text = bug_text });
        const ev = try readEvidence(ar, files.items);
        const r = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
        if (k == 0) {
            for (r.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
            try testing.expectEqual(@as(u32, 0), r.problems);
            try testing.expect(reportHas(&r, "OK A/B loss, known timing-bound (disposition 237)", "NEWLY-BLOCKING"));
        } else {
            try testing.expect(reportHas(&r, "REFUSED A/B loss without a ruling", "OK 1 -> TIMEOUT 0"));
        }
    }
}

test "evidence: an A/B out directory is read before a window log that printed the same A/B" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const log = "A/B START 2:56 PM ET 2026-11-28: 3 files; steps ab bug rerun verify; out /x\n" ++ ab_compare_text ++ "A/B END 3:31 PM ET 2026-11-28 -> /x: exit 1 (findings)\n";
    const ev = try readEvidence(ar, &[_]EvidenceFile{
        .{ .path = "ab-window.log", .text = log },
        .{ .path = "ab-x/ab.log", .text = "A/B START 2:56 PM ET 2026-11-28: 3 files; steps ab bug rerun verify; out /x\nA/B END 3:31 PM ET 2026-11-28 -> /x: exit 1 (findings)\n" },
        .{ .path = "ab-x/ab-compare.txt", .text = ab_compare_text },
    });
    try testing.expectEqual(@as(usize, 2), ev.abs.len);
    try testing.expectEqualStrings("ab-x/ab.log", ev.abs[0].file);
    try testing.expectEqualStrings("ab-window.log", ev.abs[1].file);
}

// ---------------------------------------------------------------------------
// A release build's graph (lane infra1, queue 244, [ruling infra1-2]).

test "a path that can change a release build's graph" {
    const imports = [_][]const u8{"tools/zig_toolchain.zig"};
    for ([_][]const u8{
        "build.zig",
        "build.zig.zon",
        "src/runtime/engines/v8/engine_build.zig",
        "src/platform/kit/curl/curl_build.zig",
        "src/platform/kit/kit_build.zig",
        "src/platform/platform_build_protocol.zig",
        "src/runtime/engine_build_protocol.zig",
        "src/runtime/engines/v8/build/archives.zig",
        "tools/release/targets.zig",
        "tools/release/systemd/crane-nightly.service",
        "tools/zig_toolchain.zig",
    }) |p| if (!changesBuildGraph(p, &imports)) {
        std.debug.print("not a build graph path: {s}\n", .{p});
        return error.TestUnexpectedResult;
    };
    for ([_][]const u8{ "src/dom/a.zig", "tests/release/targets_test.zig", "docs/lessons/l.md", "tools/merge_gate.zig", "src/runtime/engines/v8/engine.zig", "src/html/parser/tree_builder.zig" }) |p| if (changesBuildGraph(p, &imports)) {
        std.debug.print("a build graph path: {s}\n", .{p});
        return error.TestUnexpectedResult;
    };
}

test "the files build.zig imports by path, not std's and not a comment's" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const text =
        \\const std = @import("std");
        \\const toolchain = @import("tools/zig_toolchain.zig");
        \\// const old = @import("tools/retired.zig");
        \\const engine_build = @import("src/runtime/engine_build_protocol.zig"); const b = @import("builtin");
        \\
    ;
    const got = try buildImports(arena.allocator(), text);
    try testing.expectEqual(@as(usize, 2), got.len);
    try testing.expectEqualStrings("tools/zig_toolchain.zig", got[0]);
    try testing.expectEqualStrings("src/runtime/engine_build_protocol.zig", got[1]);
}

const cross_mac_cmd = "zig build check-cross-links -Dtarget=aarch64-macos.13.0 -Dcpu=apple_m1 -Dchannel=nightly -j2 --summary line; zig build check-cross-links -Dtarget=x86_64-macos.13.0 -Dcpu=baseline -Dchannel=nightly -frosetta -j2 --summary line;";
const cross_linux_cmd = "zig build check-cross-links -Dtarget=x86_64-linux-gnu.2.31 -Dcpu=baseline -Dchannel=nightly -j2 --summary line; zig build check-cross-links -Dtarget=aarch64-linux-gnu.2.31 -Dcpu=baseline -Dchannel=nightly -fqemu -j2 --summary line;";
const two_ok = "Build Summary: 1/1 steps succeeded\nBuild Summary: 1/1 steps succeeded\n";

/// fakeRepo, with the lane changing build.zig too (at its evidence's tree
/// and at its tip).
fn fakeBuildRepo(ar: Allocator, g: *FakeGit) !void {
    try fakeRepo(ar, g);
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_b, "build.zig\x00src/dom/a.zig\x00tests/dom/a_test.zig\x00docs/lessons/l.md\x00");
    try g.put(ar, "diff --name-only --no-renames -z --diff-filter=AMR " ++ sha_n ++ " " ++ sha_b, "build.zig\x00src/dom/a.zig\x00tests/dom/a_test.zig\x00docs/lessons/l.md\x00");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_m ++ " " ++ sha_a, "build.zig\x00src/dom/a.zig\x00tests/dom/a_test.zig\x00");
    try g.put(ar, "show " ++ sha_b ++ ":build.zig", "const std = @import(\"std\");\n");
}

test "the check: a lane that changes the build graph needs check-cross-links for every release target, on its builder's OS" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeBuildRepo(ar, &g);
    const rulings = EvidenceFile{ .path = "rulings.txt", .text = rulings_text };
    const t = "tree " ++ sha_a ++ " clean";

    // No check at all: each target is missing, with the command to run.
    const none = try evidenceFor(ar, sha_a, &.{rulings});
    const r1 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, none, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r1, "NOTE check-cross-links needs", "build.zig"));
    try testing.expect(reportHas(&r1, "MISSING zig build check-cross-links for macos-x86_64 on macos", "zig build check-cross-links -Dtarget=x86_64-macos.13.0 -Dcpu=baseline -Dchannel=nightly -frosetta -j2 --summary line"));
    try testing.expect(reportHas(&r1, "MISSING zig build check-cross-links for linux-arm64 on linux", "-Dtarget=aarch64-linux-gnu.2.31 -Dcpu=baseline -Dchannel=nightly -fqemu"));
    try testing.expect(reportHas(&r1, "MISSING zig build check-cross-links for macos-arm64 on macos", "no log of it"));
    try testing.expect(reportHas(&r1, "MISSING zig build check-cross-links for linux-x86_64 on linux", "no log of it"));
    try testing.expectEqual(@as(u32, 4), r1.problems);

    // All four, each on its builder's OS: nothing missing.
    const all = try evidenceFor(ar, sha_a, &.{
        rulings,
        .{ .path = "cross-mac.log", .text = remoteLog(t, "macos", cross_mac_cmd, two_ok, "0") },
        .{ .path = "cross-linux.log", .text = remoteLog(t, "linux", cross_linux_cmd, two_ok, "0") },
    });
    const r2 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, all, held_text, .{ .hot = "src/dom/**\twhy\n" });
    for (r2.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r2.problems);
    try testing.expect(reportHas(&r2, "OK zig build check-cross-links for macos-x86_64 on macos", "cross-mac.log"));
    try testing.expect(reportHas(&r2, "OK zig build check-cross-links for linux-arm64 on linux", "cross-linux.log"));

    // The macOS rows run on Linux, a row without its emulator flag, a row
    // whose Build Summary failed: none counts.
    const wrong = try evidenceFor(ar, sha_a, &.{
        rulings,
        .{ .path = "cross-mac-on-linux.log", .text = remoteLog(t, "linux", cross_mac_cmd, two_ok, "0") },
        .{ .path = "cross-mac.log", .text = remoteLog(t, "macos", "zig build check-cross-links -Dtarget=aarch64-macos.13.0 -Dcpu=apple_m1 -Dchannel=nightly -j2 --summary line; zig build check-cross-links -Dtarget=x86_64-macos.13.0 -Dcpu=baseline -Dchannel=nightly -j2 --summary line;", two_ok, "0") },
        .{ .path = "cross-linux.log", .text = remoteLog(t, "linux", cross_linux_cmd, "Build Summary: 1/1 steps succeeded\nBuild Summary: 0/2 steps succeeded (1 failed)\n", "1") },
    });
    const r3 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, wrong, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r3, "OK zig build check-cross-links for macos-arm64 on macos", "cross-mac.log"));
    try testing.expect(reportHas(&r3, "MISSING zig build check-cross-links for macos-x86_64 on macos", "cross-mac.log: its arguments lack -frosetta"));
    try testing.expect(reportHas(&r3, "MISSING zig build check-cross-links for linux-arm64 on linux", "cross-linux.log"));
    try testing.expect(reportHas(&r3, "MISSING zig build check-cross-links for linux-x86_64 on linux", "cross-linux.log"));
    try testing.expectEqual(@as(u32, 3), r3.problems);
}

test "the check: a lane that changes no build file needs no check-cross-links" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const ev = try evidenceFor(ar, sha_a, &.{.{ .path = "rulings.txt", .text = rulings_text }});
    const r = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r, "NOTE check-cross-links: not required", "changes no file of a release build's graph"));
    try testing.expectEqual(@as(u32, 0), r.problems);
}

// ---------------------------------------------------------------------------
// Queue 284 (lane infra1 batch 3): a test gate runs every suite. infra1's
// batch 2 gate ran `zig build test` with the fixed launch seed on a warm
// mirror cache: each suite whose binary had already run there was a cache
// hit, neither run nor counted - 38 of 175 suites on Linux - and the gate
// passed.

const floor_body =
    \\test_launcher: tests-dom: seed 0x9, batch 10: PASS 984 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
    \\test_launcher: tests-css: seed 0x9, batch 10: PASS 1870 SKIP 2 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
    \\global state: 219 variables, none above the baseline (214).
    \\  by rule: H by type 151, process-wide 62, per-thread 6, unmarked 0, misplaced 0
    \\engine boundary: 0 references in 0 files, none above the baseline.
    \\Build Summary: 1056/1056 steps succeeded; 2854/2856 tests passed (2 skipped)
    \\
;

test "native items: zig build test without -Dlaunch-seed=random is refused; its suites are counted (queue 284)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const fixed = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "linux", "zig build test -j2 --summary line", test_body, "0"));
    try testing.expect(fixed[0].problem != null);
    try testing.expect(mem.indexOf(u8, fixed[0].problem.?, "-Dlaunch-seed=random") != null);
    const random = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "linux", "zig build test -Dlaunch-seed=random -j2 --summary line", floor_body, "0"));
    try testing.expect(random[0].problem == null);
    try testing.expectEqual(@as(usize, 2), random[0].suites.len);
    try testing.expectEqualStrings("tests-dom", random[0].suites[0].name);
    try testing.expectEqual(@as(u64, 984), random[0].suites[0].tests);
    try testing.expectEqualStrings("tests-css", random[0].suites[1].name);
    try testing.expectEqual(@as(u64, 1872), random[0].suites[1].tests);
    // A seed given as a value is a fixed seed too: the run caches like the default's.
    const valued = try itemsOf(ar, remoteLog("tree " ++ sha_a ++ " clean", "linux", "zig build test -Dlaunch-seed=0x5 -j2 --summary line", test_body, "0"));
    try testing.expect(valued[0].problem != null);
}

test "suite counts: every counted column, summed over a suite's lines; the floor's slack" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const text =
        \\test_launcher: tests-a: seed 0x1, batch 10: PASS 5 SKIP 1 FAIL 2 ORDER-DEPENDENT 3 FLAKY 4 NOT-RUN 6 LAUNCHER-ERROR 9; wall 0.1 s
        \\test_launcher: tests-a: verify: 4 of 4 tests PASS, 0 FAIL; 21 processes
        \\test_launcher: tests-b: seed 0x1, batch 1: PASS 7 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 0.1 s
        \\test_launcher: tests-a: seed 0x1, batch 10: PASS 10 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 0.1 s
        \\  test_launcher: tests-c: seed 0x1, batch 1: PASS 99 SKIP 0 FAIL 0
        \\
    ;
    const s = try suiteCounts(ar, text);
    try testing.expectEqual(@as(usize, 2), s.len);
    try testing.expectEqualStrings("tests-a", s[0].name);
    try testing.expectEqual(@as(u64, 21 + 10), s[0].tests);
    try testing.expectEqualStrings("tests-b", s[1].name);
    try testing.expectEqual(@as(u64, 7), s[1].tests);
    try testing.expect(floorAllows(100, 95));
    try testing.expect(!floorAllows(100, 94));
    try testing.expect(floorAllows(40, 37));
    try testing.expect(!floorAllows(40, 36));
    try testing.expect(floorAllows(1000, 950));
    try testing.expect(!floorAllows(1000, 949));
    try testing.expect(floorAllows(10, 200));
}

/// fakeRepo, plus two references for the floor: sha_m (older) and sha_n
/// (newer), both ancestors of the tip's merge base sha_n.
fn floorRepo(ar: Allocator, g: *FakeGit) !void {
    try fakeRepo(ar, g);
    try g.put(ar, "merge-base --is-ancestor " ++ sha_m ++ " " ++ sha_n, "");
    try g.put(ar, "merge-base --is-ancestor " ++ sha_n ++ " " ++ sha_n, "");
    try g.put(ar, "log -1 --format=%ct " ++ sha_m, "100\n");
    try g.put(ar, "log -1 --format=%ct " ++ sha_n, "200\n");
    // The lane's runs are at sha_a, whose merge base is sha_m (queue 336):
    // sha_m and an older main commit, sha_o, are ancestors of it.
    try g.put(ar, "merge-base --is-ancestor " ++ sha_m ++ " " ++ sha_m, "");
    try g.put(ar, "merge-base --is-ancestor " ++ sha_o ++ " " ++ sha_m, "");
    try g.put(ar, "log -1 --format=%ct " ++ sha_o, "50\n");
}

/// An older main commit than sha_m (queue 336's floor tests).
const sha_o = "3333333333333333333333333333333333333333";

/// The lane's evidence with every `zig build test` given -Dlaunch-seed=random
/// and `body` as its run.
fn randomEvidence(ar: Allocator, comptime body: []const u8) !Evidence {
    const t = "tree " ++ sha_a ++ " clean";
    const rest = "Build Summary: 97/97 steps succeeded\nBuild Summary: 9/9 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 21 processes\nBuild Summary: 60/60 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 1 processes\nBuild Summary: 62/62 steps succeeded\n";
    const cmd = "zig build test -Dlaunch-seed=random --summary line && zig build test-browser --summary line && zig build wpt-runner --summary line && zig build test-verify -Dverify-files=tests/dom/a_test.zig --summary line && zig build test-verify -Dverify-files=tests/dom/a_test.zig -Dsanitize-thread --summary line";
    var all: std.ArrayList(EvidenceFile) = .empty;
    for (try evidenceFiles(ar, sha_a)) |f| {
        if (mem.startsWith(u8, f.path, "gate-")) continue;
        try all.append(ar, f);
    }
    try all.append(ar, .{ .path = "gate-mac.log", .text = remoteLog(t, "macos", cmd, body ++ rest, "0") });
    try all.append(ar, .{ .path = "gate-linux.log", .text = remoteLog(t, "linux", cmd, body ++ rest, "0") });
    try all.append(ar, .{ .path = "rulings.txt", .text = rulings_text });
    return readEvidence(ar, all.items);
}

fn floorFiles(ar: Allocator, comptime tree: []const u8, comptime body: []const u8) ![]const Item {
    const t = "tree " ++ tree ++ " clean";
    return floorItems(ar, &.{
        .{ .path = "other/evidence/gate-mac.log", .text = remoteLog(t, "macos", "zig build test -Dlaunch-seed=random -j2 --summary line", body, "0") },
        .{ .path = "other/evidence/gate-linux.log", .text = remoteLog(t, "linux", "zig build test -Dlaunch-seed=random -j2 --summary line", body, "0") },
        // A fixed-seed run is never a reference: it may have skipped suites.
        .{ .path = "fixed/evidence/gate-linux.log", .text = remoteLog(t, "linux", "zig build test -j2 --summary line", body, "0") },
    });
}

test "the check: a test run must hold every suite the newest reference run held (queue 284)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try floorRepo(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };

    // The reference ran tests-dom and tests-css; the lane's run only tests-dom.
    // The reference is at the run's own merge base, sha_m (queue 336).
    var ev = try randomEvidence(ar, test_body);
    ev.floor = try floorFiles(ar, sha_m, floor_body);
    try testing.expectEqual(@as(usize, 2), ev.floor.len);
    const r1 = try check(ar, g.git(), opts, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r1, "MISSING zig build test on macos", "tests-css"));
    try testing.expect(reportHas(&r1, "MISSING zig build test on linux", "tests-css"));
    try testing.expect(reportHas(&r1, "MISSING zig build test on linux", "other/evidence/gate-linux.log"));

    // Every suite, at the reference's count: no problem, and the reference is named.
    var ev2 = try randomEvidence(ar, floor_body);
    ev2.floor = ev.floor;
    const r2 = try check(ar, g.git(), opts, ev2, held_text, .{ .hot = "src/dom/**\twhy\n" });
    for (r2.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r2.problems);
    try testing.expect(reportHas(&r2, "OK   per-suite floor", "2 suites"));

    // A suite with far fewer tests than the reference's is refused.
    var ev3 = try randomEvidence(ar,
        \\test_launcher: tests-dom: seed 0x9, batch 10: PASS 984 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
        \\test_launcher: tests-css: seed 0x9, batch 10: PASS 1000 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
        \\global state: 219 variables, none above the baseline (214).
        \\  by rule: H by type 151, process-wide 62, per-thread 6, unmarked 0, misplaced 0
        \\engine boundary: 0 references in 0 files, none above the baseline.
        \\Build Summary: 1056/1056 steps succeeded; 1984/1984 tests passed
        \\
    );
    ev3.floor = ev.floor;
    const r3 = try check(ar, g.git(), opts, ev3, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r3, "MISSING zig build test on linux", "tests-css ran 1000 tests, the reference 1872"));

    // The newest reference wins: an older one (sha_o) with a suite main has
    // since removed does not hold the lane to it.
    var ev4 = try randomEvidence(ar, floor_body);
    var refs: std.ArrayList(Item) = .empty;
    try refs.appendSlice(ar, try floorFiles(ar, sha_o,
        \\test_launcher: tests-gone: seed 0x9, batch 10: PASS 5 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
        \\global state: 219 variables, none above the baseline (214).
        \\  by rule: H by type 151, process-wide 62, per-thread 6, unmarked 0, misplaced 0
        \\engine boundary: 0 references in 0 files, none above the baseline.
        \\Build Summary: 1056/1056 steps succeeded; 5/5 tests passed
        \\
    ));
    try refs.appendSlice(ar, ev.floor);
    ev4.floor = refs.items;
    const r4 = try check(ar, g.git(), opts, ev4, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expectEqual(@as(u32, 0), r4.problems);

    // No reference at all: the floor is not checked, and says so.
    const ev5 = try randomEvidence(ar, test_body);
    const r5 = try check(ar, g.git(), opts, ev5, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expectEqual(@as(u32, 0), r5.problems);
    try testing.expect(reportHas(&r5, "NOTE per-suite floor", "no reference"));
}

test "a run made before a merge of main is held to the reference at its own merge base: tests main added since do not refuse it (queue 336)" {
    // 2026-12-08: net2 and conc1 re-ran `zig build test` after every merge of
    // main (1-2 h each). Their runs predated the merge; the floor took its
    // reference at the TIP's merge base, whose newer main had added tests.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try floorRepo(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    // The lane's run is at sha_a (merge base sha_m), and its tip merges main's
    // sha_n, by which main had added 200 tests to tests-css.
    const main_added =
        \\test_launcher: tests-dom: seed 0x9, batch 10: PASS 984 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
        \\test_launcher: tests-css: seed 0x9, batch 10: PASS 2070 SKIP 2 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
        \\global state: 219 variables, none above the baseline (214).
        \\  by rule: H by type 151, process-wide 62, per-thread 6, unmarked 0, misplaced 0
        \\engine boundary: 0 references in 0 files, none above the baseline.
        \\Build Summary: 1056/1056 steps succeeded; 3054/3056 tests passed (2 skipped)
        \\
    ;
    var refs: std.ArrayList(Item) = .empty;
    try refs.appendSlice(ar, try floorFiles(ar, sha_m, floor_body));
    try refs.appendSlice(ar, try floorFiles(ar, sha_n, main_added));
    var ev = try randomEvidence(ar, floor_body);
    ev.floor = refs.items;
    const r = try check(ar, g.git(), opts, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    for (r.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r.problems);
    try testing.expect(reportHas(&r, "OK   per-suite floor", "(tree " ++ sha_m[0..10] ++ ")"));

    // Its own base's reference still holds it: a run short of what main ran
    // at sha_m is refused.
    var ev2 = try randomEvidence(ar,
        \\test_launcher: tests-dom: seed 0x9, batch 10: PASS 984 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
        \\test_launcher: tests-css: seed 0x9, batch 10: PASS 1000 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
        \\global state: 219 variables, none above the baseline (214).
        \\  by rule: H by type 151, process-wide 62, per-thread 6, unmarked 0, misplaced 0
        \\engine boundary: 0 references in 0 files, none above the baseline.
        \\Build Summary: 1056/1056 steps succeeded; 1984/1984 tests passed
        \\
    );
    ev2.floor = refs.items;
    const r2 = try check(ar, g.git(), opts, ev2, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r2, "MISSING zig build test on linux", "tests-css ran 1000 tests, the reference 1872"));

    // [ruling infra2-18]: the fallbacks keep the old behaviour, and never pass
    // a run unchecked. A run's base with no reference: the tip's base decides
    // (sha_n's 2072, so this run of 1872 is refused as it always was).
    var ev3 = try randomEvidence(ar, floor_body);
    ev3.floor = try floorFiles(ar, sha_n, main_added);
    const r3 = try check(ar, g.git(), opts, ev3, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r3, "MISSING zig build test on linux", "tests-css ran 1872 tests, the reference 2072"));
    // A run with no merge base with main: the tip's base.
    var lone: FakeGit = .{};
    try testing.expectEqualStrings(sha_n, try floorBase(ar, lone.git(), sha_a, "main", sha_n));
    try testing.expectEqualStrings(sha_m, try floorBase(ar, g.git(), sha_a, "main", sha_n));
}

// ---------------------------------------------------------------------------
// GitHub #210: a known launcher FLAKY, owned by an open issue, in a native
// test run.

const flaky_name = "cdpt2_target_lifecycle_test.test.G7: a closing tab's page target goes first - its session's detach on the tab session, its targetDestroyed - then the tab session's detach on the browser session";

/// A `zig build test` whose one failure is a FLAKY: the shape of a real
/// gate's log (2026-12-07, the crash GitHub #199 owns), its trace cut short.
fn flakyTestBody(comptime batch_counts: []const u8, comptime verdict: []const u8, comptime extra: []const u8, comptime summary: []const u8) []const u8 {
    return "test_launcher: tests-dom: seed 0x1, batch 10: PASS 984 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s\n" ++
        "test\n" ++
        "+- test tests-devtools 480 pass, 1 skip, 1 fail (482 total)\n" ++
        "test_launcher: tests-devtools: seed 0xc4ecad659660f388, batch 10: " ++ batch_counts ++ "; wall 41.5 s, child CPU 85.0 s, 53 processes, peak child RSS 652 MB\n" ++
        "  replay: test_launcher /x/tests-devtools --seed=0xc4ecad659660f388 --batch=10\n" ++
        "error: '" ++ flaky_name ++ "' failed:\n" ++
        "       " ++ verdict ++ " " ++ flaky_name ++ " (first run: crash, batch 42 position 4, seed 0xc4ecad659660f388; alone: pass pass; after the tests before it in its process (from position 0): pass)\n" ++
        "       launcher: test process terminated with signal ABRT\n" ++
        "       /x/src/devtools/browser_target.zig:690:42: 0x7fcc22b in run (root.zig)\n" ++
        "               defer task.side.allocator.destroy(task);\n" ++
        "failed command: cd . && /x/test_launcher /x/tests-devtools --name=tests-devtools --batch=10 --launch-seed=random --timeout=300\n" ++
        extra ++
        "global state: 219 variables, none above the baseline (214).\n" ++
        "  by rule: H by type 151, process-wide 62, per-thread 6, unmarked 0, misplaced 0\n" ++
        "engine boundary: 0 references in 0 files, none above the baseline.\n" ++
        summary ++ "\n";
}

const flaky_counts = "PASS 480 SKIP 1 FAIL 0 ORDER-DEPENDENT 0 FLAKY 1 NOT-RUN 0 LAUNCHER-ERROR 0";
const flaky_summary = "Build Summary: 1217/1219 steps succeeded (1 failed); 19113/19150 tests passed (36 skipped, 1 failed)";
const flaky_body = flakyTestBody(flaky_counts, "FLAKY", "", flaky_summary);

fn flakyItems(ar: Allocator, comptime body: []const u8) ![]const Item {
    return nativeItems(ar, "gate-linux.log", parseRemoteLog(remoteLog("tree " ++ sha_a ++ " clean", "linux", "zig build test -j2 -Dlaunch-seed=random --summary line;", body, "0")).?);
}

test "a FLAKY verdict, the run's only failure: the item names the test and its suite and has no problem of its own (#210)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const items = try flakyItems(ar, flaky_body);
    try testing.expectEqual(@as(usize, 1), items.len);
    try testing.expectEqual(NativeKind.test_all, items[0].kind);
    if (items[0].problem) |p| std.debug.print("problem: {s}\n", .{p});
    try testing.expect(items[0].problem == null);
    try testing.expectEqual(@as(usize, 1), items[0].flaky.len);
    try testing.expectEqualStrings("tests-devtools", items[0].flaky[0].suite);
    try testing.expectEqualStrings(flaky_name, items[0].flaky[0].name);
    try testing.expect(mem.startsWith(u8, items[0].flaky[0].shown, "gate-linux.log:"));
    try testing.expect(mem.indexOf(u8, items[0].flaky[0].shown, "FLAKY cdpt2_target_lifecycle_test.test.G7") != null);
    // A run with a FLAKY is never a per-suite floor reference.
    const floor = try floorItems(ar, &.{.{ .path = "other/evidence/gate-linux.log", .text = remoteLog("tree " ++ sha_a ++ " clean", "linux", "zig build test -j2 -Dlaunch-seed=random --summary line;", flaky_body, "0") }});
    try testing.expectEqual(@as(usize, 0), floor.len);
}

test "a failure that is not only FLAKY verdicts stays a problem, whatever else is FLAKY (#210)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    // The same test, FAIL: a ruling for a flake can never clear it.
    const fail = try flakyItems(ar, flakyTestBody("PASS 480 SKIP 1 FAIL 1 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0", "FAIL", "", flaky_summary));
    try testing.expect(fail[0].problem != null);
    try testing.expectEqual(@as(usize, 0), fail[0].flaky.len);
    // An ORDER-DEPENDENT beside a FAIL in another suite: the run is a failure (GitHub #446).
    const order_fail = try flakyItems(ar, flakyTestBody(order_counts, "ORDER-DEPENDENT", "test\n+- test tests-css 9 pass, 1 fail (10 total)\n" ++
        "test_launcher: tests-css: seed 0x2, batch 10: PASS 9 SKIP 0 FAIL 1 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s\n" ++
        "error: 'values.test.a' failed:\n       FAIL values.test.a (first run: fail; alone: fail fail)\n", "Build Summary: 1216/1219 steps succeeded (2 failed); 19112/19150 tests passed (36 skipped, 2 failed)"));
    try testing.expect(order_fail[0].problem != null);
    try testing.expectEqual(@as(usize, 0), order_fail[0].flaky.len);
    // A FLAKY beside a FAIL in another suite: the run is a failure.
    const both = try flakyItems(ar, flakyTestBody(flaky_counts, "FLAKY", "test\n+- test tests-css 9 pass, 1 fail (10 total)\n" ++
        "test_launcher: tests-css: seed 0x2, batch 10: PASS 9 SKIP 0 FAIL 1 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s\n" ++
        "error: 'values.test.a' failed:\n       FAIL values.test.a (first run: fail; alone: fail fail)\n", "Build Summary: 1216/1219 steps succeeded (2 failed); 19112/19150 tests passed (36 skipped, 2 failed)"));
    try testing.expect(both[0].problem != null);
    try testing.expectEqual(@as(usize, 0), both[0].flaky.len);
    // A summary that counts more failures than the FLAKY verdicts account for.
    const more = try flakyItems(ar, flakyTestBody(flaky_counts, "FLAKY", "", "Build Summary: 1216/1219 steps succeeded (2 failed); 19112/19150 tests passed (36 skipped, 2 failed)"));
    try testing.expect(more[0].problem != null);
    try testing.expectEqual(@as(usize, 0), more[0].flaky.len);
    // A crash or a timeout in the summary is never a flake's.
    const crashed = try flakyItems(ar, flakyTestBody(flaky_counts, "FLAKY", "", "Build Summary: 1217/1219 steps succeeded (1 failed); 19113/19150 tests passed (36 skipped, 1 failed, 1 crashed)"));
    try testing.expect(crashed[0].problem != null);
    try testing.expectEqual(@as(usize, 0), crashed[0].flaky.len);
}

const order_counts = "PASS 480 SKIP 1 FAIL 0 ORDER-DEPENDENT 1 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0";
const order_body = flakyTestBody(order_counts, "ORDER-DEPENDENT", "", flaky_summary);

test "an ORDER-DEPENDENT verdict, the run's only failure, is collected as a FLAKY is, by its kind (GitHub #446)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const items = try flakyItems(ar, order_body);
    try testing.expectEqual(@as(usize, 1), items.len);
    if (items[0].problem) |p| std.debug.print("problem: {s}\n", .{p});
    try testing.expect(items[0].problem == null);
    try testing.expectEqual(@as(usize, 1), items[0].flaky.len);
    try testing.expectEqual(FlakyKind.order_dependent, items[0].flaky[0].kind);
    try testing.expectEqualStrings("tests-devtools", items[0].flaky[0].suite);
    try testing.expectEqualStrings(flaky_name, items[0].flaky[0].name);
    try testing.expect(mem.indexOf(u8, items[0].flaky[0].shown, "ORDER-DEPENDENT cdpt2_target_lifecycle_test.test.G7") != null);
    // A FLAKY stays a FLAKY.
    try testing.expectEqual(FlakyKind.flaky, (try flakyItems(ar, flaky_body))[0].flaky[0].kind);
    // A verdict line of another kind after the error line is no flake's.
    const other = try flakyItems(ar, flakyTestBody(order_counts, "FAIL", "", flaky_summary));
    try testing.expect(other[0].problem != null);
}

test "rulings: a `flaky` line names the suite, the test, the owning issue and a commit of main's (#210)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const k = FlakyKey.parse("tests-devtools\t" ++ flaky_name ++ "\t#199\t2965c360c").?;
    try testing.expectEqualStrings("tests-devtools", k.suite);
    try testing.expectEqualStrings(flaky_name, k.name);
    try testing.expectEqual(@as(u32, 199), k.issue);
    try testing.expectEqualStrings("2965c360c", k.commit);
    try testing.expect(FlakyKey.parse("tests-devtools\tx.test.a\t199\t" ++ sha_m) != null);
    var bad: std.ArrayList([]const u8) = .empty;
    const r = try parseRulings(ar, "x-1\tflaky\ttests-devtools\tx.test.a\t#199\t2965c360c\n" ++
        "x-2\tflaky\ttests-devtools\tx.test.a\t#199\n" ++ // no commit
        "x-3\tflaky\ttests-devtools\tx.test.a\t#none\t2965c360c\n" ++ // no issue number
        "x-4\tflaky\ttests-devtools\tx.test.a\t#199\tmain\n" ++ // a name, not a commit
        "x-5\tflaky\t\tx.test.a\t#199\t2965c360c\n", &bad); // no suite
    try testing.expectEqual(@as(usize, 1), r.len);
    try testing.expectEqual(RulingKind.flaky, r[0].kind);
    try testing.expectEqual(@as(usize, 4), bad.items.len);
    try testing.expect(mem.indexOf(u8, bad.items[0], "rulings.txt:2: flaky wants") != null);
}

/// Issue states a test gives.
const FakeIssues = struct {
    open: []const u32 = &.{},
    closed: []const u32 = &.{},

    fn issues(self: *FakeIssues) Issues {
        return .{ .ctx = self, .stateFn = stateImpl };
    }
    fn stateImpl(ctx: *anyopaque, arena: Allocator, number: u32) anyerror!?IssueState {
        _ = arena;
        const self: *FakeIssues = @ptrCast(@alignCast(ctx));
        if (mem.indexOfScalar(u32, self.open, number) != null) return .open;
        if (mem.indexOfScalar(u32, self.closed, number) != null) return .closed;
        return null;
    }
};

/// The standard evidence, with the Linux gate's `zig build test` failing on
/// one FLAKY.
fn flakyEvidence(ar: Allocator, rulings: []const u8) !Evidence {
    return flakyEvidenceWith(ar, rulings, flaky_body);
}

/// The same, with the gate's test output `body` (an ORDER-DEPENDENT's, GitHub #446).
fn flakyEvidenceWith(ar: Allocator, rulings: []const u8, comptime body: []const u8) !Evidence {
    const t = "tree " ++ sha_a ++ " clean";
    const rest = "Build Summary: 97/97 steps succeeded\nBuild Summary: 9/9 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 21 processes\nBuild Summary: 60/60 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 1 processes\nBuild Summary: 62/62 steps succeeded\n";
    const cmd = "zig build test -Dlaunch-seed=random --summary line; zig build test-browser --summary line; zig build wpt-runner --summary line; zig build test-verify -Dverify-files=tests/dom/a_test.zig --summary line; zig build test-verify -Dverify-files=tests/dom/a_test.zig -Dsanitize-thread --summary line;";
    var all: std.ArrayList(EvidenceFile) = .empty;
    for (try evidenceFiles(ar, sha_a)) |f| {
        if (mem.eql(u8, f.path, "gate-linux.log")) continue;
        try all.append(ar, f);
    }
    try all.append(ar, .{ .path = "gate-linux.log", .text = remoteLog(t, "linux", cmd, body ++ rest, "0") });
    try all.append(ar, .{ .path = "rulings.txt", .text = try std.fmt.allocPrint(ar, "{s}{s}", .{ rulings_text, rulings }) });
    return readEvidence(ar, all.items);
}

test "the check: a FLAKY clears only by a `flaky` ruling of main's whose issue is open, whose commit is main's, and whose test the branch leaves alone (#210)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "ls-tree -r --name-only -z " ++ sha_b, "src/dom/a.zig\x00tests/dom/a_test.zig\x00tests/devtools/cdpt2_target_lifecycle_test.zig\x00src/css/m.zig\x00");
    var fi: FakeIssues = .{ .open = &.{199}, .closed = &.{50} };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .issues = fi.issues() };
    const ruling = "lane1-5\tflaky\ttests-devtools\t" ++ flaky_name ++ "\t#199\t" ++ sha_m[0..10] ++ "\n";
    const held5 = held_text ++ "- 1:21 PM ET main: [ruling lane1-5] flaky: devtools G7, the known #199 crash, present at main\n";

    // 1. No ruling: the Linux test gate is missing, and says what it needs.
    const r1 = try check(ar, g.git(), opts, try flakyEvidence(ar, ""), held5, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r1, "MISSING zig build test on linux", "FLAKY " ++ flaky_name[0..40]));
    try testing.expect(reportHas(&r1, "MISSING zig build test on linux", "no `flaky` ruling"));
    try testing.expect(reportHas(&r1, "OK zig build test on macos", ""));

    // 2. main's ruling: the gate counts, and the report names the test, the
    // issue and the commit.
    const r2 = try check(ar, g.git(), opts, try flakyEvidence(ar, ruling), held5, .{ .hot = "src/dom/**\twhy\n" });
    for (r2.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r2.problems);
    try testing.expect(reportHas(&r2, "OK zig build test on linux", ""));
    try testing.expect(reportHas(&r2, "OK   FLAKY tests-devtools " ++ flaky_name[0..40], "[ruling lane1-5]: issue #199 open; seen at main 1111111111; tests/devtools/cdpt2_target_lifecycle_test.zig unchanged by the branch"));

    // 3. The owning issue is closed: the flake is no longer known.
    const closed_line = "lane1-5\tflaky\ttests-devtools\t" ++ flaky_name ++ "\t#50\t" ++ sha_m[0..10] ++ "\n";
    const r3 = try check(ar, g.git(), opts, try flakyEvidence(ar, closed_line), held5, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r3, "MISSING zig build test on linux", "issue #50 is closed"));

    // 4. The commit is not main's (a lane commit): refused.
    const lane_line = "lane1-5\tflaky\ttests-devtools\t" ++ flaky_name ++ "\t#199\t" ++ sha_a[0..10] ++ "\n";
    const r4 = try check(ar, g.git(), opts, try flakyEvidence(ar, lane_line), held5, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r4, "MISSING zig build test on linux", "aaaaaaaaaa is not a commit of main's"));

    // 5. The issue's state cannot be read: refused.
    var none: FakeIssues = .{};
    const r5 = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .issues = none.issues() }, try flakyEvidence(ar, ruling), held5, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r5, "MISSING zig build test on linux", "the state of issue #199 cannot be read"));
    const r5b = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, try flakyEvidence(ar, ruling), held5, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r5b, "MISSING zig build test on linux", "the state of issue #199 cannot be read"));

    // 6. The lane's own line with no ruling of main's behind it.
    const r6 = try check(ar, g.git(), opts, try flakyEvidence(ar, ruling), held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r6, "MISSING zig build test on linux", "no `[ruling lane1-5]` line from main or the user"));

    // 7. A ruling for another test of the suite clears nothing.
    const other_line = "lane1-5\tflaky\ttests-devtools\tcdpt2_target_lifecycle_test.test.G8\t#199\t" ++ sha_m[0..10] ++ "\n";
    const r7 = try check(ar, g.git(), opts, try flakyEvidence(ar, other_line), held5, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r7, "MISSING zig build test on linux", "no `flaky` ruling"));

    // 8. The branch changes the test's file: the flake may be the branch's.
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_b, "src/dom/a.zig\x00tests/dom/a_test.zig\x00tests/devtools/cdpt2_target_lifecycle_test.zig\x00docs/lessons/l.md\x00");
    const r8 = try check(ar, g.git(), opts, try flakyEvidence(ar, ruling), held5, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r8, "MISSING zig build test on linux", "the branch changes tests/devtools/cdpt2_target_lifecycle_test.zig"));
}

test "the check: an ORDER-DEPENDENT clears by a keyed `flaky` ruling of main's as a FLAKY does - issue open, commit main's, its test left alone (GitHub #446)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "ls-tree -r --name-only -z " ++ sha_b, "src/dom/a.zig\x00tests/dom/a_test.zig\x00tests/devtools/cdpt2_target_lifecycle_test.zig\x00src/css/m.zig\x00");
    var fi: FakeIssues = .{ .open = &.{446}, .closed = &.{50} };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .issues = fi.issues() };
    const ruling = "lane1-5\tflaky\ttests-devtools\t" ++ flaky_name ++ "\t#446\t" ++ sha_m[0..10] ++ "\n";
    const held5 = held_text ++ "- 1:21 PM ET main: [ruling lane1-5] flaky: devtools G7 order-dependent, #446, present at main\n";

    // No ruling: missing, and it names the verdict as the launcher did.
    const r1 = try check(ar, g.git(), opts, try flakyEvidenceWith(ar, "", order_body), held5, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r1, "MISSING zig build test on linux", "ORDER-DEPENDENT " ++ flaky_name[0..40]));
    try testing.expect(reportHas(&r1, "MISSING zig build test on linux", "no `flaky` ruling"));

    // main's ruling: the gate counts, and the report names the verdict, the issue and the commit.
    const r2 = try check(ar, g.git(), opts, try flakyEvidenceWith(ar, ruling, order_body), held5, .{ .hot = "src/dom/**\twhy\n" });
    for (r2.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r2.problems);
    try testing.expect(reportHas(&r2, "OK   ORDER-DEPENDENT tests-devtools " ++ flaky_name[0..40], "[ruling lane1-5]: issue #446 open; seen at main 1111111111; tests/devtools/cdpt2_target_lifecycle_test.zig unchanged by the branch"));

    // The guards hold as for a FLAKY: a closed issue, and a branch that changes the test's file.
    const closed_line = "lane1-5\tflaky\ttests-devtools\t" ++ flaky_name ++ "\t#50\t" ++ sha_m[0..10] ++ "\n";
    const r3 = try check(ar, g.git(), opts, try flakyEvidenceWith(ar, closed_line, order_body), held5, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r3, "MISSING zig build test on linux", "issue #50 is closed"));
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_b, "src/dom/a.zig\x00tests/dom/a_test.zig\x00tests/devtools/cdpt2_target_lifecycle_test.zig\x00docs/lessons/l.md\x00");
    const r4 = try check(ar, g.git(), opts, try flakyEvidenceWith(ar, ruling, order_body), held5, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r4, "MISSING zig build test on linux", "the branch changes tests/devtools/cdpt2_target_lifecycle_test.zig"));
}

test "a test's files: every path whose name is the file part of the test's name (#210)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const tree = [_][]const u8{ "tests/devtools/cdpt2_target_lifecycle_test.zig", "src/dom/node.zig", "src/html/node.zig", "src/dom/nodes.zig", "tools/x.zig" };
    const one = try testFiles(ar, flaky_name, &tree);
    try testing.expectEqual(@as(usize, 1), one.len);
    try testing.expectEqualStrings("tests/devtools/cdpt2_target_lifecycle_test.zig", one[0]);
    // A test in a module's file: the last part before `.test.`, wherever it is.
    const two = try testFiles(ar, "dom.node.test.append: a.test.b", &tree);
    try testing.expectEqual(@as(usize, 2), two.len);
    // No file part, or no such file: none (and the ruling is refused).
    try testing.expectEqual(@as(usize, 0), (try testFiles(ar, "test.top level", &tree)).len);
    try testing.expectEqual(@as(usize, 0), (try testFiles(ar, "gone_test.test.a", &tree)).len);
}

test "gh's issue state: open, closed, and nothing else (#210)" {
    try testing.expectEqual(IssueState.open, parseIssueState("open\n").?);
    try testing.expectEqual(IssueState.closed, parseIssueState("closed\n").?);
    try testing.expect(parseIssueState("") == null);
    try testing.expect(parseIssueState("{\"message\":\"Not Found\"}") == null);
}

test "gh's issue state is read from crane-casa/crane, the organization's name since 2026-12-17" {
    const gh: GhIssues = .{ .io = testing.io };
    try testing.expectEqualStrings("crane-casa/crane", gh.repo);
}

const fixture_flaky = @embedFile("merge_gate_fixtures/tabclose1-gate-linux-flaky-0ac5c9936.log");

const fixture_order = @embedFile("merge_gate_fixtures/load119-gate-macos-order-dependent-95e9fad59.log");

test "fixture, a real macOS gate whose one failure was an ORDER-DEPENDENT (load119, GitHub #446): the test run names it by its kind, every other gate in the log reads as before" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const items = try nativeItems(ar, "gate-macos.log", parseRemoteLog(fixture_order).?);
    var test_all: ?Item = null;
    for (items) |it| {
        if (it.problem) |p| std.debug.print("{t}: {s}\n", .{ it.kind, p });
        try testing.expect(it.problem == null);
        if (it.kind == .test_all) test_all = it else try testing.expectEqual(@as(usize, 0), it.flaky.len);
    }
    const t = test_all.?;
    try testing.expectEqual(@as(usize, 1), t.flaky.len);
    try testing.expectEqual(FlakyKind.order_dependent, t.flaky[0].kind);
    try testing.expectEqualStrings("tests-css", t.flaky[0].suite);
    try testing.expectEqualStrings("cprop1_store_cache_test.test.a store whose entries never serve keeps first sightings out, and keeps them again once lookups hit", t.flaky[0].name);
}

test "fixture, a real Linux gate whose one failure was the FLAKY GitHub #199 owns: the test run names it, every other gate in the log reads as before (#210)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const items = try nativeItems(ar, "gate-linux.log", parseRemoteLog(fixture_flaky).?);
    var test_all: ?Item = null;
    for (items) |it| {
        if (it.problem) |p| std.debug.print("{t}: {s}\n", .{ it.kind, p });
        try testing.expect(it.problem == null);
        if (it.kind == .test_all) test_all = it else try testing.expectEqual(@as(usize, 0), it.flaky.len);
    }
    try testing.expectEqual(@as(usize, 5), items.len);
    const t = test_all.?;
    try testing.expectEqual(@as(usize, 1), t.flaky.len);
    try testing.expectEqualStrings("tests-devtools", t.flaky[0].suite);
    try testing.expectEqualStrings(flaky_name, t.flaky[0].name);
}

// ---------------------------------------------------------------------------
// A ruled flake in a chained gate (lane mgtool3, GitHub #614): a job whose
// steps are chained with `&&` stops at a flaky test step and exits 1. The
// exit is that step's, the steps it skipped never ran.

/// The chain of `cmd` run over sections whose steps failed as `failed` says:
/// which section each invocation printed (null: skipped).
fn chainParts(ar: Allocator, cmd: []const u8, failed: []const bool) !ChainRun {
    const chain = try commandChainAs(ar, cmd, .script);
    var seg_inv: std.ArrayList(?usize) = .empty;
    var n: usize = 0;
    for (chain.segments) |w| {
        if ((try invocationOf(ar, w)) != null) {
            try seg_inv.append(ar, n);
            n += 1;
        } else try seg_inv.append(ar, null);
    }
    return chainRun(ar, chain, seg_inv.items, n, failed);
}

test "the chain: `&&` runs the next step only after a success, `||` only after a failure, `;` always, `set -e` stops at a failure that is not inside an `&&` list (GitHub #614)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const a = "zig build test --summary line";
    const b = "zig build test-browser --summary line";
    const c = "zig build wpt-runner --summary line";
    // `&&`: the first step fails, the other two never run.
    const r1 = try chainParts(ar, a ++ " && " ++ b ++ " && " ++ c, &.{true});
    try testing.expect(r1.complete and r1.failed);
    try testing.expectEqual(@as(?usize, 0), r1.status_from);
    try testing.expectEqual(@as(?usize, 0), r1.part[0]);
    try testing.expect(r1.part[1] == null and r1.part[2] == null);
    try testing.expectEqual(@as(usize, 1), r1.consumed);
    // `;`: every step runs, and the job's status is the last one's.
    const r2 = try chainParts(ar, a ++ "; " ++ b ++ "; " ++ c, &.{ true, false, false });
    try testing.expect(!r2.failed);
    try testing.expectEqual(@as(?usize, 2), r2.part[2]);
    // `a && b; c`: b is skipped, c runs; a newline is a `;`.
    const r3 = try chainParts(ar, a ++ " && " ++ b ++ "\n" ++ c, &.{ true, false });
    try testing.expect(r3.part[1] == null);
    try testing.expectEqual(@as(?usize, 1), r3.part[2]);
    // `a && b || c`: a fails, b is skipped, c runs.
    const r4 = try chainParts(ar, a ++ " && " ++ b ++ " || " ++ c, &.{ true, false });
    try testing.expect(r4.part[1] == null);
    try testing.expectEqual(@as(?usize, 1), r4.part[2]);
    // `&&` at the end of a line continues the list on the next.
    const r5 = try chainParts(ar, a ++ " &&\n" ++ b, &.{true});
    try testing.expect(r5.part[1] == null);
    // `set -e`: a failing step followed by `;` ends the job ...
    const r6 = try chainParts(ar, "set -eu\n" ++ a ++ "\n" ++ b, &.{true});
    try testing.expect(r6.failed and r6.part[1] == null);
    // ... but not a step inside an `&&` list that is not its last.
    const r7 = try chainParts(ar, "set -e\n" ++ a ++ " && echo ok\n" ++ b, &.{ true, false });
    try testing.expectEqual(@as(?usize, 1), r7.part[1]);
    const r8 = try chainParts(ar, "set -o errexit\nset +e\n" ++ a ++ "\n" ++ b, &.{ true, false });
    try testing.expectEqual(@as(?usize, 1), r8.part[1]);
    // The log has fewer sections than the chain ran: incomplete.
    const r9 = try chainParts(ar, a ++ "; " ++ b, &.{true});
    try testing.expect(!r9.complete);
}

const fixture_flaky_and = @embedFile("merge_gate_fixtures/flk605-gate-linux-flaky-and-a75bd75f0.log");
const fixture_flaky_and_mid = @embedFile("merge_gate_fixtures/seq1-gate-macos-flaky-and-95e257a3a.log");
const fixture_flaky_semicolon = @embedFile("merge_gate_fixtures/idle2-gate-macos-flaky-semicolon-624940b1a.log");

fn itemOf(items: []const Item, kind: NativeKind) ?Item {
    for (items) |it| if (it.kind == kind) return it;
    return null;
}

test "fixture, flk605's real `&&` Linux gate that stopped at a FLAKY in its first step (GitHub #614): the test step names the flake and has no problem of its own; the four steps it skipped never ran" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const log = parseRemoteLog(fixture_flaky_and).?;
    try testing.expectEqual(@as(?u8, 1), log.exit);
    const items = try nativeItems(ar, "gate-linux.log", log);
    try testing.expectEqual(@as(usize, 5), items.len);
    const t = itemOf(items, .test_all).?;
    if (t.problem) |p| std.debug.print("test: {s}\n", .{p});
    try testing.expect(t.problem == null and t.shape == null);
    try testing.expectEqual(@as(usize, 1), t.flaky.len);
    try testing.expectEqualStrings("tests-devtools", t.flaky[0].suite);
    try testing.expectEqualStrings("fw2_navigate_holds_commands_test.test.a session's held commands are dropped, unanswered, when it detaches", t.flaky[0].name);
    for ([_]NativeKind{ .test_browser, .wpt_runner, .verify_plain, .verify_tsan }) |k| {
        const it = itemOf(items, k).?;
        try testing.expect(mem.indexOf(u8, it.problem.?, "the job never ran it: the chain stopped after the `test` step, which failed only by FLAKY or ORDER-DEPENDENT verdicts") != null);
        try testing.expect(mem.indexOf(u8, it.problem.?, "Build Summary: 1374/1376 steps succeeded (1 failed)") != null);
        // Never the gate of its kind: an older run of it may stand.
        try testing.expect(it.shape != null);
    }
}

test "fixture, seq1's real `&&` macOS gate that stopped at a FLAKY in its second step (GitHub #614): the step before it passed, the flaky step names its flake, the step after it never ran" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const items = try nativeItems(ar, "gate-macos.log", parseRemoteLog(fixture_flaky_and_mid).?);
    try testing.expectEqual(@as(usize, 3), items.len);
    const w = itemOf(items, .wpt_runner).?;
    try testing.expect(w.problem == null and w.shape == null);
    const t = itemOf(items, .test_all).?;
    try testing.expect(t.problem == null);
    try testing.expectEqual(@as(usize, 1), t.flaky.len);
    try testing.expectEqualStrings("tests-html", t.flaky[0].suite);
    try testing.expectEqualStrings("idle1_idle_memory_release_test.test.a process that exits while a release runs, and never ends the process, exits cleanly", t.flaky[0].name);
    const b = itemOf(items, .test_browser).?;
    try testing.expect(mem.indexOf(u8, b.problem.?, "the job never ran it") != null);
    try testing.expect(b.shape != null);
}

test "fixture, idle2's real `;` macOS gate whose last step failed by one FLAKY and exited 1 (GitHub #614): every step ran, and the flaky one names its flake" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const items = try nativeItems(ar, "gate-macos.log", parseRemoteLog(fixture_flaky_semicolon).?);
    try testing.expectEqual(@as(usize, 3), items.len);
    for (items) |it| {
        if (it.problem) |p| std.debug.print("{t}: {s}\n", .{ it.kind, p });
        try testing.expect(it.problem == null and it.shape == null);
    }
    const b = itemOf(items, .test_browser).?;
    try testing.expectEqual(@as(usize, 1), b.flaky.len);
    try testing.expectEqualStrings("tests-browser", b.flaky[0].suite);
    try testing.expectEqualStrings("idle2_end_pages_test.test.endPages ends a page with hundreds of busy tasks queued: none of them starts after it", b.flaky[0].name);
    try testing.expectEqual(@as(usize, 0), itemOf(items, .test_all).?.flaky.len);
}

test "a job that exited 1 for anything but a flaky test step is refused as before: a FAIL, a compound command, a job cut short (GitHub #614)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const t = "tree " ++ sha_a ++ " clean";
    const and_cmd = "zig build test -Dlaunch-seed=random --summary line && zig build test-browser --summary line";
    // A real FAIL beside the FLAKY.
    const fail_body = comptime flakyTestBody("PASS 479 SKIP 1 FAIL 1 ORDER-DEPENDENT 0 FLAKY 1 NOT-RUN 0 LAUNCHER-ERROR 0", "FLAKY", "", "Build Summary: 1217/1219 steps succeeded (1 failed); 19112/19150 tests passed (36 skipped, 2 failed)");
    const fail = try nativeItems(ar, "g.log", parseRemoteLog(remoteLog(t, "linux", and_cmd, fail_body, "1")).?);
    for (fail) |it| try testing.expectEqualStrings("the job exited 1", it.problem.?);
    // The flaky step inside an `if`: its status is not the job's.
    const guarded = try nativeItems(ar, "g.log", parseRemoteLog(remoteLog(t, "linux", "if zig build test -Dlaunch-seed=random --summary line; then echo ok; fi; false", flaky_body, "1")).?);
    for (guarded) |it| try testing.expectEqualStrings("the job exited 1", it.problem.?);
    // A `;` chain that printed one Build Summary for two steps: killed, not explained.
    const cut_short = try nativeItems(ar, "g.log", parseRemoteLog(remoteLog(t, "linux", "zig build test -Dlaunch-seed=random --summary line; zig build test-browser --summary line", flaky_body, "1")).?);
    for (cut_short) |it| try testing.expectEqualStrings("the job exited 1", it.problem.?);
    // Exit 124 (the wall limit) is never zig build's failure.
    const wall = try nativeItems(ar, "g.log", parseRemoteLog(remoteLog(t, "linux", and_cmd, flaky_body, "124")).?);
    for (wall) |it| try testing.expectEqualStrings("the job exited 124", it.problem.?);
}

/// The standard evidence with the Linux gate chained by `&&` and stopped
/// at its first step's FLAKY (flk605's shape), and `extra` beside it.
fn flakyAndEvidence(ar: Allocator, rulings: []const u8, extra: []const EvidenceFile) !Evidence {
    const t = "tree " ++ sha_a ++ " clean";
    const cmd = "zig build test -Dlaunch-seed=random --summary line && zig build test-browser --summary line && zig build wpt-runner --summary line && zig build test-verify -Dverify-files=tests/dom/a_test.zig --summary line && zig build test-verify -Dverify-files=tests/dom/a_test.zig -Dsanitize-thread --summary line";
    var all: std.ArrayList(EvidenceFile) = .empty;
    for (try evidenceFiles(ar, sha_a)) |f| {
        if (mem.eql(u8, f.path, "gate-linux.log")) continue;
        try all.append(ar, f);
    }
    try all.append(ar, .{ .path = "gate-linux.log", .text = remoteLog(t, "linux", cmd, flaky_body, "1") });
    try all.appendSlice(ar, extra);
    try all.append(ar, .{ .path = "rulings.txt", .text = try std.fmt.allocPrint(ar, "{s}{s}", .{ rulings_text, rulings }) });
    return readEvidence(ar, all.items);
}

test "the check: a ruled FLAKY clears in an `&&`-chained gate, and the steps the chain skipped are missing until they run (GitHub #614)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "ls-tree -r --name-only -z " ++ sha_b, "src/dom/a.zig\x00tests/dom/a_test.zig\x00tests/devtools/cdpt2_target_lifecycle_test.zig\x00src/css/m.zig\x00");
    var fi: FakeIssues = .{ .open = &.{199} };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .issues = fi.issues() };
    const ruling = "lane1-5\tflaky\ttests-devtools\t" ++ flaky_name ++ "\t#199\t" ++ sha_m[0..10] ++ "\n";
    const held5 = held_text ++ "- 1:21 PM ET main: [ruling lane1-5] flaky: devtools G7, the known #199 crash, present at main\n";

    // 1. No ruling: the test step says what it needs, not "the job exited 1".
    const r1 = try check(ar, g.git(), opts, try flakyAndEvidence(ar, "", &.{}), held5, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r1, "MISSING zig build test on linux", "no `flaky` ruling"));
    try testing.expect(!reportHas(&r1, "MISSING zig build test on linux", "the job exited 1"));

    // 2. main's ruling clears the test step; the four steps the chain skipped
    // are missing, each saying where the chain stopped.
    const r2 = try check(ar, g.git(), opts, try flakyAndEvidence(ar, ruling, &.{}), held5, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r2, "OK zig build test on linux", ""));
    try testing.expect(reportHas(&r2, "OK   FLAKY tests-devtools " ++ flaky_name[0..40], "[ruling lane1-5]"));
    try testing.expect(reportHas(&r2, "MISSING zig build test-browser on linux", "the job never ran it: the chain stopped after the `test` step"));
    try testing.expect(reportHas(&r2, "MISSING zig build wpt-runner on linux", "the job never ran it"));
    try testing.expect(reportHas(&r2, "MISSING test-verify (plain) on linux", "the job never ran it"));
    try testing.expect(reportHas(&r2, "MISSING test-verify (-Dsanitize-thread) on linux", "the job never ran it"));
    try testing.expect(!reportHas(&r2, "NOTE rulings.txt", "matched no finding"));
    try testing.expectEqual(@as(u32, 4), r2.problems);

    // 3. The skipped steps run in a job of their own: every gate counts.
    const rest_cmd = "zig build test-browser --summary line && zig build wpt-runner --summary line && zig build test-verify -Dverify-files=tests/dom/a_test.zig --summary line && zig build test-verify -Dverify-files=tests/dom/a_test.zig -Dsanitize-thread --summary line";
    const rest_body = "Build Summary: 9/9 steps succeeded\nBuild Summary: 97/97 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 21 processes\nBuild Summary: 60/60 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 1 processes\nBuild Summary: 62/62 steps succeeded\n";
    const rest = [_]EvidenceFile{.{ .path = "gate-linux-rest.log", .text = remoteLog("tree " ++ sha_a ++ " clean", "linux", rest_cmd, rest_body, "0") }};
    const r3 = try check(ar, g.git(), opts, try flakyAndEvidence(ar, ruling, &rest), held5, .{ .hot = "src/dom/**\twhy\n" });
    printProblems(&r3);
    try testing.expectEqual(@as(u32, 0), r3.problems);
    try testing.expect(reportHas(&r3, "OK zig build test-browser on linux", "gate-linux-rest.log"));
}

// ---------------------------------------------------------------------------
// An evidence-stands ruling names the kinds of evidence it covers (lane
// mgtool3, GitHub #602).

test "rulings: an `evidence-stands` line may end in a kinds column; a line without it covers every kind (GitHub #602)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var bad: std.ArrayList([]const u8) = .empty;
    const r = try parseRulings(ar, "x-1\tevidence-stands\tsrc/a.zig\tabc1234\ta pure refactor\tab, cost-memory\n" ++
        "x-2\tevidence-stands\tsrc/a.zig\tabc1234\ta pure refactor\n" ++
        "x-3\tevidence-stands\tsrc/a.zig\tabc1234\ta pure refactor\tcost\n" ++
        "x-4\tevidence-stands\tsrc/a.zig\tabc1234\ta pure refactor\t\n" ++
        "x-5\tevidence-stands\tsrc/a.zig\tabc1234\tab,native,smoke,cost-instructions,cost-memory\n", &bad);
    // x-5's last column is its reason: a line needs a reason before its kinds.
    try testing.expectEqual(@as(usize, 3), r.len);
    const one = EvidenceStands.parse(r[0].key).?;
    try testing.expectEqualStrings("a pure refactor", one.reason);
    try testing.expect(one.kinds.?.contains(.ab) and one.kinds.?.contains(.@"cost-memory"));
    try testing.expectEqual(@as(usize, 2), one.kinds.?.count());
    try testing.expect(EvidenceStands.parse(r[1].key).?.kinds == null);
    try testing.expect(EvidenceStands.parse(r[2].key).?.kinds == null);
    try testing.expectEqual(@as(usize, 2), bad.items.len);
    try testing.expect(mem.indexOf(u8, bad.items[0], "rulings.txt:3: evidence-stands wants") != null);
    try testing.expect(mem.indexOf(u8, bad.items[0], "cost-instructions, cost-memory") != null);
    try testing.expect(mem.indexOf(u8, bad.items[1], "rulings.txt:4: evidence-stands wants") != null);
}

test "the check: an `evidence-stands` ruling that names the A/B, the native gates, the smoke and the memory window lets those stand and refuses the instruction window at the same tree (clk574-10's case, GitHub #602)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "merge-base --is-ancestor " ++ sha_n ++ " main", "");
    try g.put(ar, "merge-base --is-ancestor " ++ sha_a ++ " " ++ sha_b, "");
    // The lane changed src/dom/a.zig after its evidence at sha_a: a refactor
    // on a per-call path (clk574's hasPendingWork split).
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "src/dom/a.zig\x00src/css/m.zig\x00docs/lessons/l.md\x00");
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "", .linux_verdicts = .accepted };
    const by_path: CostPolicy = .{ .rows = costfast_rows, .memory = "src/dom/**\tnodes\n", .suite = costfast_suite };
    const held2 = held_text ++ "- 11:00 AM ET main: [ruling lane1-2] evidence-stands: src/dom/a.zig at aaaaaaaaaa for the A/B, the gates, the smoke and the memory window; NOT the instruction pair (a per-call path)\n";
    const kinds_line = "lane1-2\tevidence-stands\tsrc/dom/a.zig\t" ++ sha_a[0..10] ++ "\ta pure refactor on a per-call path\tab,native,smoke,cost-memory\n";
    const at_a = comptime (linuxPart("cost-l", sha_a, "1111111111", need6, instr_within) ++ macMemoryPart("cost-m", sha_a, "1111111111", need6));

    // 1. Only the windows at sha_a: the memory window stands, the instruction
    // window does not, and the pair is missing, saying why.
    const r1 = try check(ar, g.git(), opts, try evidenceWithCostRulings(ar, sha_a, &at_a, rulings_text ++ kinds_line), held2, by_path);
    try testing.expect(reportHas(&r1, "MISSING cost pair", "cost-l: at aaaaaaaaaa, which differs from the tip in src/dom/a.zig"));
    try testing.expect(reportHas(&r1, "MISSING cost pair", "[ruling lane1-2] lets src/dom/a.zig stand at aaaaaaaaaa for ab, native, smoke, cost-memory only, not for cost-instructions"));
    try testing.expect(reportHas(&r1, "OK A/B", "src/dom/a.zig stands by [ruling lane1-2] for ab, native, smoke, cost-memory"));
    try testing.expect(reportHas(&r1, "OK zig build test on linux", "stands by [ruling lane1-2]"));
    try testing.expectEqual(@as(u32, 1), r1.problems);

    // 2. The instruction window re-run at the tip: the split pair stands -
    // instructions at the tip, the memory window at sha_a by the ruling.
    const rerun = comptime (at_a ++ linuxPart("cost-l2", sha_b, "2222222222", need6, instr_within));
    const r2 = try check(ar, g.git(), opts, try evidenceWithCostRulings(ar, sha_a, &rerun, rulings_text ++ kinds_line), held2, by_path);
    printProblems(&r2);
    try testing.expectEqual(@as(u32, 0), r2.problems);
    try testing.expect(reportHas(&r2, "OK cost pair", "cost-l2, tip"));
    try testing.expect(reportHas(&r2, "OK cost: the memory pass ran", "memory on chat3 (cost-m) at aaaaaaaaaa, instructions at bbbbbbbbbb"));
    try testing.expect(reportHas(&r2, "OK cost: the memory pass ran", "stands by [ruling lane1-2] for ab, native, smoke, cost-memory"));

    // 3. The same ruling without the kinds column keeps today's meaning: it
    // lets the instruction window at sha_a stand too.
    const all_line = "lane1-2\tevidence-stands\tsrc/dom/a.zig\t" ++ sha_a[0..10] ++ "\ta pure refactor on a per-call path\n";
    const r3 = try check(ar, g.git(), opts, try evidenceWithCostRulings(ar, sha_a, &at_a, rulings_text ++ all_line), held2, by_path);
    printProblems(&r3);
    try testing.expectEqual(@as(u32, 0), r3.problems);
    try testing.expect(reportHas(&r3, "OK cost pair", "cost-l, tip"));

    // 4. A ruling for the instruction side only leaves the memory window
    // refused, and the memory pass missing.
    const instr_line = "lane1-2\tevidence-stands\tsrc/dom/a.zig\t" ++ sha_a[0..10] ++ "\ta pure refactor on a per-call path\tab,native,smoke,cost-instructions\n";
    const r4 = try check(ar, g.git(), opts, try evidenceWithCostRulings(ar, sha_a, &at_a, rulings_text ++ instr_line), held2, by_path);
    try testing.expect(reportHas(&r4, "OK cost pair", "cost-l, tip"));
    try testing.expect(reportHas(&r4, "REFUSED cost: the memory pass is required", "not for cost-memory"));
    try testing.expectEqual(@as(u32, 1), r4.problems);
}

test "the check: a Mac pair that stands for its instruction verdict by a ruling naming only that kind does not stand for its own memory pass (GitHub #602)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "src/dom/a.zig\x00src/css/m.zig\x00docs/lessons/l.md\x00");
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const by_path: CostPolicy = .{ .rows = costfast_rows, .memory = "src/dom/**\tnodes\n", .suite = costfast_suite };
    const held2 = held_text ++ "- 11:00 AM ET main: [ruling lane1-2] evidence-stands: src/dom/a.zig at aaaaaaaaaa\n";
    const pair = targetedWindow(sha_a, "D M C", need6);
    const instr_line = "lane1-2\tevidence-stands\tsrc/dom/a.zig\t" ++ sha_a[0..10] ++ "\ta refactor\tab,native,smoke,cost-instructions\n";
    const r1 = try check(ar, g.git(), opts, try evidenceWithCostRulings(ar, sha_a, &pair, rulings_text ++ instr_line), held2, by_path);
    try testing.expect(reportHas(&r1, "OK cost pair", "cost, tip"));
    try testing.expect(reportHas(&r1, "REFUSED cost: the memory pass is required", "not for cost-memory"));
    // Naming both halves, the pair's own memory pass counts.
    const both_line = "lane1-2\tevidence-stands\tsrc/dom/a.zig\t" ++ sha_a[0..10] ++ "\ta refactor\tab,native,smoke,cost-instructions,cost-memory\n";
    const r2 = try check(ar, g.git(), opts, try evidenceWithCostRulings(ar, sha_a, &pair, rulings_text ++ both_line), held2, by_path);
    printProblems(&r2);
    try testing.expectEqual(@as(u32, 0), r2.problems);
    try testing.expect(reportHas(&r2, "OK cost: the memory pass ran", "nodes"));
}

// ---------------------------------------------------------------------------
// Rows main added after a cost pair (lane mgtool3, GitHub #619, [ruling
// mgtool3-1]): a pair is held to the suite at its own tip (A), and a window
// over only the rows that tip lacked joins it (B).

/// checkCostRows alone, at `tip` (merge base `base`, the lane's `paths`).
fn costRowsReport(ar: Allocator, git: Git, tip: []const u8, base: []const u8, paths: []const []const u8, ev: Evidence, policy: CostPolicy) !Report {
    var ctx: Context = .{ .arena = ar, .git = git, .tip = tip, .main_ref = "main", .tip_base = base, .lane_at_tip = .empty, .rulings = ev.rulings, .held = "" };
    for (paths) |p| try ctx.lane_at_tip.put(ar, p, {});
    var report: Report = .{ .arena = ar };
    const opts: Options = .{ .lane = "lane1", .tip = tip, .evidence = ".", .held = "", .linux_verdicts = .accepted };
    try checkCostRows(ar, &ctx, git, opts, ev, "", base, tip, paths, policy, &report);
    return report;
}

const seq1_l_window = @embedFile("merge_gate_fixtures/seq1-linux-5f271cd27-WINDOW");
const seq1_l_log = @embedFile("merge_gate_fixtures/seq1-linux-5f271cd27-window.log");
const seq1_l_report = @embedFile("merge_gate_fixtures/seq1-linux-5f271cd27-cost-tip-vs-base.txt");
const seq1_suite_then = @embedFile("merge_gate_fixtures/seq1-suite-5f271cd27.json");
const seq1_suite_now = @embedFile("merge_gate_fixtures/seq1-suite-36d50e1ee.json");
const seq1_rows = @embedFile("merge_gate_fixtures/seq1-cost-rows-36d50e1ee.txt");

test "seq1's case: its whole-suite Linux pair at 5f271cd27 stands for its tip 544b96ce0 after a merge of main added the 4 dump.* rows, which the lane's diff does not name (GitHub #619, [rulings seq1-12, mgtool3-1])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    const tip = "544b96ce098646ec5a2649887a45d8eaf1bc8bc2";
    const merge_base = "36d50e1ee89ea846b0deb1a02e8acfbcf963c180";
    const pair_tip = "5f271cd276ebf1a40a096e5605bbdbf2d88ed118";
    const pair_base = "02ca7b0ca6a1a8b9cfd789d813b8aa3a774869cf";
    for ([_][]const u8{ tip, merge_base, pair_tip, pair_base, pair_base[0..10] }) |s| {
        const full = if (s.len == 10) pair_base else s;
        try g.put(ar, try std.fmt.allocPrint(ar, "rev-parse --verify --quiet {s}^{{commit}}", .{s}), full);
    }
    try g.put(ar, "merge-base " ++ pair_tip ++ " main", pair_base);
    try g.put(ar, "merge-base --is-ancestor " ++ pair_base ++ " main", "");
    // The lane's binding work (src/webidl/codegen: WIDE) at both ends; main's
    // merge brought mdperf1's dump rows between the pair and the tip.
    const lane = "src/webidl/codegen/ir.zig\x00src/runtime/conversions.zig\x00";
    try g.put(ar, "diff --name-only --no-renames -z " ++ pair_base ++ " " ++ pair_tip, lane);
    try g.put(ar, "diff --name-only --no-renames -z " ++ pair_tip ++ " " ++ tip, "tests/perf/suite.json\x00tests/perf/workloads/dump.html\x00src/html/document_dump/markdown.zig\x00tools/perf_bench/dump.zig\x00");
    try g.put(ar, "show " ++ pair_tip ++ ":tests/perf/suite.json", seq1_suite_then);
    const ev = try readEvidence(ar, &.{
        .{ .path = "linux-5f271cd27/WINDOW", .text = seq1_l_window },
        .{ .path = "linux-5f271cd27/window.log", .text = seq1_l_log },
        .{ .path = "linux-5f271cd27/cost-tip-vs-base.txt", .text = seq1_l_report },
    });
    const policy: CostPolicy = .{ .rows = seq1_rows, .memory = "", .suite = seq1_suite_now };
    const r = try costRowsReport(ar, g.git(), tip, merge_base, &.{ "src/webidl/codegen/ir.zig", "src/runtime/conversions.zig" }, ev, policy);
    printProblems(&r);
    try testing.expectEqual(@as(u32, 0), r.problems);
    try testing.expect(reportHas(&r, "OK cost pair", "linux-5f271cd27, tip 5f271cd276ebf1a40a096e5605bbdbf2d88ed118"));
    try testing.expect(reportHas(&r, "NOTE cost: 4 row(s) main added to the suite after the windows' tip 5f271cd276 are not required of them", "dump.markdown-docs, dump.markdown-docs-restyled, dump.markdown-fit-docs, dump.links-docs"));
    try testing.expect(reportHas(&r, "OK cost: the window ran the whole suite (216 workloads at its tip 5f271cd276; the diff needs 216 of them)", ""));
}

/// The suite before main added dom.new-row (at the lane's sha_a), and after
/// (at the tip's merge base).
const suite_before = costfast_suite;
const suite_after =
    \\{"format": "crane-perf-suite/1", "pages": [
    \\  {"page": "memory/idle.html", "kind": "idle", "workloads": ["memory.idle-page"]},
    \\  {"page": "workloads/overhead.html", "kind": "timed", "workloads": ["overhead.empty"]},
    \\  {"page": "workloads/tree.html", "kind": "timed", "workloads": ["dom.build-tree", "dom.clone-node"]},
    \\  {"page": "workloads/new.html", "kind": "timed", "workloads": ["dom.new-row"]},
    \\  {"page": "workloads/json.html", "kind": "timed", "workloads": ["json.parse"]},
    \\  {"page": "load/news.html", "kind": "chain", "workloads": ["load.news"]},
    \\  {"page": "memory/growth.html", "kind": "chain", "workloads": ["memory.page-growth"]}
    \\]}
;

/// The fake repository, with the pair's tree sha_a an ancestor of the tip
/// sha_b and the suite at sha_a before main's new row.
fn rowsRepo(ar: Allocator, g: *FakeGit) !void {
    try fakeRepo(ar, g);
    try g.put(ar, "merge-base --is-ancestor " ++ sha_n ++ " main", "");
    try g.put(ar, "merge-base --is-ancestor " ++ sha_a ++ " " ++ sha_b, "");
    try g.put(ar, "show " ++ sha_a ++ ":tests/perf/suite.json", suite_before);
}

fn rowsReport(ar: Allocator, g: *FakeGit, rows: []const u8, cost: []const EvidenceFile) !Report {
    const ev = try readEvidence(ar, cost);
    const policy: CostPolicy = .{ .rows = rows, .memory = "", .suite = suite_after };
    return costRowsReport(ar, g.git(), sha_b, sha_n, &.{ "src/dom/a.zig", "tests/dom/a_test.zig", "docs/lessons/l.md" }, ev, policy);
}

/// A whole-suite Linux instruction window at `tree`.
fn linuxWhole(comptime dir: []const u8, comptime tree: []const u8, comptime base: []const u8) [3]EvidenceFile {
    return .{
        .{ .path = dir ++ "/WINDOW", .text = "tip=/w/tip " ++ tree[0..10] ++ "\nbase=/w/base " ++ base ++ "\nsteps=D C\nonly=\nhost=server1\nos=linux\nverdict=instructions\n" },
        .{ .path = dir ++ "/window.log", .text = "WINDOW END 9:00 PM ET -> /w: exit 0 (within)\n" },
        .{ .path = dir ++ "/cost-tip-vs-base.txt", .text = instr_within ++ "\n" },
    };
}

test "A: a row main added after the pair is required when a row-map line of the lane's own diff names it, and not when only a WIDE line does (GitHub #619)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try rowsRepo(ar, &g);
    // The lane's src/dom line names dom.* - dom.new-row among them: the old
    // pair lacks it, and a window over it is required.
    const old = linuxPart("cost-old", sha_a, "1111111111", need6, instr_within);
    const named = try rowsReport(ar, &g, costfast_rows, &old);
    try testing.expect(reportHas(&named, "REFUSED cost: the window's rows do not cover 1 workload(s) the diff needs", "dom.new-row"));
    try testing.expect(!reportHas(&named, "NOTE cost: ", "row(s) main added"));
    // A WIDE line names no row in particular: the whole-suite pair at sha_a
    // stands for the suite it ran, and the new row is named in a NOTE.
    const whole = linuxWhole("cost-whole", sha_a, "1111111111");
    const wide = try rowsReport(ar, &g, "src/dom/**\t*\tthe whole suite\n", &whole);
    printProblems(&wide);
    try testing.expectEqual(@as(u32, 0), wide.problems);
    try testing.expect(reportHas(&wide, "NOTE cost: 1 row(s) main added to the suite after the windows' tip aaaaaaaaaa are not required of them", "dom.new-row"));
    try testing.expect(reportHas(&wide, "OK cost: the window ran the whole suite (7 workloads at its tip aaaaaaaaaa; the diff needs 7 of them)", ""));
    // The suite at the pair's tip cannot be read: every row is required, as before.
    var g2: FakeGit = .{};
    try fakeRepo(ar, &g2);
    try g2.put(ar, "merge-base --is-ancestor " ++ sha_n ++ " main", "");
    const unread = try rowsReport(ar, &g2, costfast_rows, &old);
    try testing.expect(reportHas(&unread, "REFUSED cost: the window's rows do not cover 1 workload(s) the diff needs", "dom.new-row"));
}

test "B: a window at a later tip over only the rows the older pair's tip lacked joins that pair, and the two cover the diff's rows (GitHub #619)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try rowsRepo(ar, &g);
    const both = comptime (linuxPart("cost-old", sha_a, "1111111111", need6, instr_within) ++
        linuxPart("cost-new", sha_b, "2222222222", "dom.new-row", instr_within));
    const r = try rowsReport(ar, &g, costfast_rows, &both);
    printProblems(&r);
    try testing.expectEqual(@as(u32, 0), r.problems);
    try testing.expect(reportHas(&r, "NOTE cost: cost-new at bbbbbbbbbb (base 2222222222) joins the pair at aaaaaaaaaa", "rows main added after that pair"));
    try testing.expect(reportHas(&r, "OK cost: the 2 windows' rows cover the 7 workloads the diff needs", "cost-old, cost-new"));
    try testing.expect(reportHas(&r, "OK cost pair", "cost-old, tip"));
    try testing.expect(reportHas(&r, "OK cost pair", "cost-new, tip"));
    // The joined window is judged by its own verdict.
    const over = comptime (linuxPart("cost-old", sha_a, "1111111111", need6, instr_within) ++
        linuxPart("cost-new", sha_b, "2222222222", "dom.new-row", "TIME AND INSTRUCTIONS OVER THE BAR (y)\n  dom.new-row  instructions: 1.100 (tip 1 M | base 1 M)\nVERDICT: OVER THE BAR on instructions; TIME REPORTED, NOT JUDGED; MEMORY NOT JUDGED (no memory pass)"));
    const r2 = try rowsReport(ar, &g, costfast_rows, &over);
    try testing.expect(reportHas(&r2, "REFUSED cost row over the bar without a ruling", "dom.new-row instructions"));
}

test "B: a later window that measures a row the older pair's tip already had joins nothing, and decides as the newest pair (GitHub #619)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try rowsRepo(ar, &g);
    const both = comptime (linuxPart("cost-old", sha_a, "1111111111", need6, instr_within) ++
        linuxPart("cost-new", sha_b, "2222222222", "dom.new-row,dom.build-tree", instr_within));
    const r = try rowsReport(ar, &g, costfast_rows, &both);
    try testing.expect(reportHas(&r, "NOTE cost: cost-new at bbbbbbbbbb joins no older pair: it measures dom.build-tree, which the suite at the older pair's tip aaaaaaaaaa already had", ""));
    try testing.expect(reportHas(&r, "OK cost pair", "cost-new, tip"));
    try testing.expect(!reportHas(&r, "OK cost pair", "cost-old, tip"));
    try testing.expect(reportHas(&r, "REFUSED cost: the window's rows do not cover 5 workload(s) the diff needs", "overhead.empty"));
}

// ---------------------------------------------------------------------------
// The A/B map (lane abfast1).

const ab_map_text = "src/dom/**\tdom/nodes\tnodes\n" ++ "src/css/**\tcss\tthe cascade\n" ++ "tests/wpt\t*\tthe served tree\n";
const ab_worklist_text = "# the worklist\ndom/nodes/a.html\ndom/nodes/b.html\nurl/c.html\nurl/d.html\nurl/e.html\n";

/// fakeRepo, with a worklist at every commit.
fn abRepo(ar: Allocator, g: *FakeGit) !void {
    try fakeRepo(ar, g);
    for ([_][]const u8{ sha_a, sha_b, sha_m, sha_n }) |s| try g.put(ar, try std.fmt.allocPrint(ar, "show {s}:tests/wpt_0_1_worklist.txt", .{s}), ab_worklist_text);
}

/// The fixture's evidence at `tree`, with `replace` swapped in by path and
/// `extra` added; paths under `drop` left out.
fn abEvidence(ar: Allocator, comptime tree: []const u8, replace: []const EvidenceFile, extra: []const EvidenceFile, drop: ?[]const u8) !Evidence {
    var all: std.ArrayList(EvidenceFile) = .empty;
    outer: for (try evidenceFiles(ar, tree)) |f| {
        if (drop) |d| if (mem.startsWith(u8, f.path, d)) continue;
        for (replace) |r| if (mem.eql(u8, r.path, f.path)) {
            try all.append(ar, r);
            continue :outer;
        };
        try all.append(ar, f);
    }
    try all.appendSlice(ar, extra);
    try all.append(ar, .{ .path = "rulings.txt", .text = rulings_text });
    return readEvidence(ar, all.items);
}

test "the A/B map: the diff's plan and the files it needs, from the map at the merge base and the tip's worklist; no map is the rule before it" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try abRepo(ar, &g);
    const d = try deriveAb(ar, g.git(), sha_n, sha_b, &.{ "src/dom/a.zig", "tests/dom/a_test.zig", "docs/lessons/l.md" }, .{ .ab_dirs = ab_map_text });
    try testing.expect(d == .need);
    // dom/nodes/ and the 1-in-4 sample (the first and the fifth line).
    try testing.expectEqual(@as(usize, 3), d.need.required.len);
    try testing.expectEqualStrings("dom/nodes/a.html", d.need.required[0]);
    try testing.expectEqualStrings("dom/nodes/b.html", d.need.required[1]);
    try testing.expectEqualStrings("url/e.html", d.need.required[2]);
    // Nothing the map names.
    try testing.expect((try deriveAb(ar, g.git(), sha_n, sha_b, &.{ "docs/lessons/l.md", "tests/dom/a_test.zig" }, .{ .ab_dirs = ab_map_text })) == .none);
    // No map at the merge base.
    try testing.expect((try deriveAb(ar, g.git(), sha_n, sha_b, &.{"src/dom/a.zig"}, .{})) == .unmapped);
    // A map that does not parse names its line.
    const bad = try deriveAb(ar, g.git(), sha_n, sha_b, &.{"src/dom/a.zig"}, .{ .ab_dirs = "src/dom/**\n" });
    try testing.expect(bad == .bad);
    try testing.expect(mem.indexOf(u8, bad.bad, "tools/merge_gate_ab_dirs.txt:1") != null);
}

test "the A/B map: a moved tests/wpt gitlink is read through the submodule; a move it cannot read is the map's tests/wpt line" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try abRepo(ar, &g);
    const wl = "crane/x1-a.html\ndom/nodes/a.html\ndom/nodes/b.html\nurl/c.html\nurl/d.html\nurl/e.html\n";
    try g.put(ar, "show " ++ sha_b ++ ":tests/wpt_0_1_worklist.txt", wl);
    try g.put(ar, "ls-tree " ++ sha_n ++ " tests/wpt", "160000 commit 4444444444444444444444444444444444444444\ttests/wpt\n");
    try g.put(ar, "ls-tree " ++ sha_b ++ " tests/wpt", "160000 commit 5555555555555555555555555555555555555555\ttests/wpt\n");
    try g.put(ar, "-C tests/wpt diff --name-only --no-renames 4444444444444444444444444444444444444444 5555555555555555555555555555555555555555", "crane/x1-a.html\n");
    const d = try deriveAb(ar, g.git(), sha_n, sha_b, &.{"tests/wpt"}, .{ .ab_dirs = ab_map_text });
    try testing.expect(d == .need);
    try testing.expect(!d.need.plan.wide);
    // The changed Crane test, and the sample (crane/x1-a.html, url/d.html).
    try testing.expectEqual(@as(usize, 2), d.need.required.len);
    try testing.expectEqualStrings("crane/x1-a.html", d.need.required[0]);
    // sha_m's gitlink is not known: the map's own tests/wpt line, the whole worklist.
    const w = try deriveAb(ar, g.git(), sha_m, sha_b, &.{"tests/wpt"}, .{ .ab_dirs = ab_map_text });
    try testing.expect(w == .need);
    try testing.expect(w.need.plan.wide);
    try testing.expectEqual(@as(usize, 6), w.need.required.len);
}

test "wpt_ab's list: the log's list.txt sha256, and the list.txt beside it read with its own" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const list_text = "dom/nodes/a.html\nurl/e.html\n";
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(list_text, &digest, .{});
    const hex = std.fmt.bytesToHex(digest, .lower);
    const ev = try readEvidence(ar, &[_]EvidenceFile{
        .{ .path = "ab/ab.log", .text = try std.fmt.allocPrint(ar, "list: 2 files, list.txt sha256 {s}\nA/B START 2:56 PM ET 2026-11-28: 2 files; steps ab bug; out /x\nA/B END 3:31 PM ET 2026-11-28 -> /x: exit 0 (clean)\n", .{&hex}) },
        .{ .path = "ab/ab-compare.txt", .text = ab_compare_text },
        .{ .path = "ab/list.txt", .text = list_text },
    });
    const run = ev.abs[0];
    try testing.expectEqual(@as(usize, 2), run.list.?.len);
    try testing.expectEqualStrings("ab/list.txt", run.list_file);
    try testing.expectEqualStrings(&hex, run.list_sha_logged.?);
    try testing.expectEqualStrings(&hex, run.list_sha_read.?);
}

test "the check: a targeted A/B's list must hold every file the A/B map needs; a list.txt the A/B did not run is refused" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try abRepo(ar, &g);
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n", .ab_dirs = ab_map_text };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };

    const short = try abEvidence(ar, sha_a, &.{}, &.{.{ .path = "ab/list.txt", .text = "dom/nodes/a.html\nurl/e.html\n" }}, null);
    const r1 = try check(ar, g.git(), opts, short, held_text, policy);
    try testing.expect(reportHas(&r1, "MISSING A/B", "ab/list.txt lacks 1 of the 3 files the diff needs (the first: dom/nodes/b.html)"));

    const full = try abEvidence(ar, sha_a, &.{}, &.{.{ .path = "ab/list.txt", .text = "dom/nodes/a.html\ndom/nodes/b.html\nurl/c.html\nurl/e.html\n" }}, null);
    const r2 = try check(ar, g.git(), opts, full, held_text, policy);
    try testing.expect(reportHas(&r2, "OK A/B list", "ab/list.txt holds the 3 files the diff needs (targeted: dom/nodes and the 1-in-4 sample)"));
    try testing.expect(!reportHas(&r2, "MISSING A/B", ""));
    try testing.expectEqual(@as(u32, 0), r2.problems);

    // No list.txt beside the log.
    const none = try abEvidence(ar, sha_a, &.{}, &.{}, null);
    const r3 = try check(ar, g.git(), opts, none, held_text, policy);
    try testing.expect(reportHas(&r3, "MISSING A/B", "no list.txt beside it"));

    // A list.txt that is not the list the A/B ran.
    const log = "list: 4 files, list.txt sha256 0000000000000000000000000000000000000000000000000000000000000000\nA/B START 2:56 PM ET 2026-11-28: 3 files; steps ab bug rerun timers verify; out /x\n-- verify END 3:30 PM ET rc=0 over 2 files: STABLE\nA/B END 3:31 PM ET 2026-11-28 -> /x: exit 1 (findings)\n";
    const swapped = try abEvidence(ar, sha_a, &.{.{ .path = "ab/ab.log", .text = log }}, &.{.{ .path = "ab/list.txt", .text = "dom/nodes/a.html\ndom/nodes/b.html\nurl/c.html\nurl/e.html\n" }}, null);
    const r4 = try check(ar, g.git(), opts, swapped, held_text, policy);
    try testing.expect(reportHas(&r4, "MISSING A/B", "is not the list the A/B ran"));
}

test "the check: a diff the A/B map does not name needs no A/B and no ruling" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try abRepo(ar, &g);
    const ev = try abEvidence(ar, sha_a, &.{}, &.{}, "ab/");
    const r = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n", .ab_dirs = "src/css/**\tcss\tthe cascade\n" });
    try testing.expect(reportHas(&r, "NOTE A/B: not required", "no path tools/merge_gate_ab_dirs.txt names changed"));
    try testing.expect(!reportHas(&r, "MISSING A/B", ""));
    // Before the map, the same evidence is MISSING its A/B.
    const before = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&before, "MISSING A/B", "no wpt_ab output"));
}

test "the check: an A/B's base is its tip's merge base with main, or differs from it only in docs" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n" };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    // Base sha_n against tip sha_a, whose merge base with main is sha_m.
    const header = "==== THE A/B 3:14 PM ET: base 2222222222 against tip " ++ sha_a[0..10] ++ "\n";
    const compare = header ++ ab_compare_text["==== THE A/B 3:14 PM ET: base 2894bf80f against tip 178b7dfaa\n".len..];
    const ev = try abEvidence(ar, sha_a, &.{.{ .path = "ab/ab-compare.txt", .text = compare }}, &.{}, null);
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_m, "src/css/m.zig\x00");
    const r = try check(ar, g.git(), opts, ev, held_text, policy);
    try testing.expect(reportHas(&r, "MISSING A/B", "base 2222222222 is not its tip's merge base with main (1111111111)"));
    // Only docs between them: the base stands for the merge base.
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_m, "docs/x.md\x00");
    const r2 = try check(ar, g.git(), opts, ev, held_text, policy);
    try testing.expect(reportHas(&r2, "OK A/B base", "2222222222 differs from its tip's merge base with main (1111111111) only in 1 docs path"));
    try testing.expect(!reportHas(&r2, "MISSING A/B", ""));
    // The fixture's own A/B: its base is its tip's merge base.
    const own = try evidenceFor(ar, sha_a, &.{.{ .path = "rulings.txt", .text = rulings_text }});
    const r3 = try check(ar, g.git(), opts, own, held_text, policy);
    try testing.expect(reportHas(&r3, "OK A/B base", "1111111111 is its tip's merge base with main"));
}

test "--ab-plan prints the wpt_ab list options the diff needs" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try abRepo(ar, &g);
    var out: Io.Writer.Allocating = .init(ar);
    try writeAbPlan(ar, &out.writer, g.git(), sha_b, "main", .{ .ab_dirs = ab_map_text });
    const t = out.written();
    try testing.expect(mem.indexOf(u8, t, "ab plan: tip bbbbbbbbbb, merge base 2222222222 with main: 3 paths changed") != null);
    try testing.expect(mem.indexOf(u8, t, "  src/dom/a.zig -> src/dom/** (line 1): dom/nodes") != null);
    try testing.expect(mem.indexOf(u8, t, "list: 3 files (targeted: dom/nodes and the 1-in-4 sample)") != null);
    try testing.expect(mem.indexOf(u8, t, "wpt_ab options: --dirs=dom/nodes --sample") != null);
    var out2: Io.Writer.Allocating = .init(ar);
    try writeAbPlan(ar, &out2.writer, g.git(), sha_b, "main", .{ .ab_dirs = "src/css/**\tcss\tx\n" });
    try testing.expect(mem.indexOf(u8, out2.written(), "no A/B required: no path the A/B map names changed") != null);
    var out3: Io.Writer.Allocating = .init(ar);
    try writeAbPlan(ar, &out3.writer, g.git(), sha_b, "main", .{ .ab_dirs = "src/**\t*\tall\n" });
    try testing.expect(mem.indexOf(u8, out3.written(), "wpt_ab options: --full") != null);
}

test "the command line: --ab-plan needs --tip" {
    var why: []const u8 = "";
    const o = parseArgs(&.{ "--ab-plan", "--tip=abc", "--ab-dirs=/m" }, &why).?;
    try testing.expect(o.ab_plan);
    try testing.expectEqualStrings("/m", o.ab_dirs.?);
    try testing.expect(parseArgs(&.{"--ab-plan"}, &why) == null);
    try testing.expectEqualStrings("--ab-plan needs --tip", why);
}

test "the command line: --check-message takes a file and needs nothing else" {
    var why: []const u8 = "";
    const o = parseArgs(&.{"--check-message=/tmp/msg"}, &why).?;
    try testing.expectEqualStrings("/tmp/msg", o.check_message.?);
    try testing.expect(parseArgs(&.{"--check-message="}, &why) == null);
    try testing.expectEqualStrings("--check-message needs a file", why);
}

test "--check-message: a message with its release note passes; one without is refused with the line to add" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var ok: Io.Writer.Allocating = .init(ar);
    const pass = try writeMessageCheck(ar, &ok.writer, "Merge lane/x abc (Fixes #1): a fix\n\nFixes #1\nRelease-note-category: Fixes\nRelease-note: **A fix** (#1): it works now.\n");
    try testing.expectEqual(Exit.pass, pass);
    try testing.expect(mem.indexOf(u8, ok.written(), "PASS the merge message carries its release note") != null);
    var internal: Io.Writer.Allocating = .init(ar);
    try testing.expectEqual(Exit.pass, try writeMessageCheck(ar, &internal.writer, "Merge lane/x abc: tooling\n\nRelease-note-category: Internal\n"));

    var none: Io.Writer.Allocating = .init(ar);
    try testing.expectEqual(Exit.refuse, try writeMessageCheck(ar, &none.writer, "Merge lane/x abc (Fixes #1): a fix\n\nFixes #1\n"));
    try testing.expect(mem.indexOf(u8, none.written(), "REFUSE the merge message: the message has no Release-note-category trailer") != null);
    try testing.expect(mem.indexOf(u8, none.written(), "add: Release-note-category: New|Breaking|Performance|Correctness|Fixes|Internal\nRelease-note: **<short bold lead>**") != null);

    var missing: Io.Writer.Allocating = .init(ar);
    try testing.expectEqual(Exit.refuse, try writeMessageCheck(ar, &missing.writer, "Merge lane/x abc: a fix\n\nRelease-note-category: Fixes\n"));
    try testing.expect(mem.indexOf(u8, missing.written(), "Release-note-category Fixes has no Release-note") != null);
    try testing.expect(mem.indexOf(u8, missing.written(), "add: Release-note: **<short bold lead>**") != null);

    // The public-text rule: the refusal names the word and never repeats the note.
    var leak: Io.Writer.Allocating = .init(ar);
    try testing.expectEqual(Exit.refuse, try writeMessageCheck(ar, &leak.writer, "Merge lane/x abc: a fix\n\nRelease-note-category: Fixes\nRelease-note: **A fix** (#1): measured on server2 by the lane.\n"));
    try testing.expect(mem.indexOf(u8, leak.written(), "names \"server2\"") != null);
    try testing.expect(mem.indexOf(u8, leak.written(), "measured on") == null);
}

test "the PASS block reminds main of the release note" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var report: Report = .{ .arena = ar };
    var out: Io.Writer.Allocating = .init(ar);
    try writeReport(&out.writer, &report, .{ .lane = "x", .tip = "t", .evidence = "", .held = "" }, "abc");
    try testing.expect(mem.indexOf(u8, out.written(), "merge-gate: PASS x abc") != null);
    try testing.expect(mem.indexOf(u8, out.written(), "Release-note-category: New|Breaking|Performance|Correctness|Fixes|Internal") != null);
    try testing.expect(mem.indexOf(u8, out.written(), "merge_gate --check-message=<file>") != null);
}

test "an `ab-base` ruling: the A/B's tip, its base and why, each commit by any abbreviation" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var bad: std.ArrayList([]const u8) = .empty;
    const rs = try parseRulings(ar, "x-3\tab-base\taaaaaaaaaa\t2222222\tmain's later paths are src/css/m.zig only, outside the lane's diff and its A/B's dom/ list\nx-4\tab-base\taaaaaaaaaa\t2222222\n", &bad);
    try testing.expectEqual(@as(usize, 1), rs.len);
    try testing.expectEqual(@as(usize, 1), bad.items.len);
    try testing.expect(mem.indexOf(u8, bad.items[0], "rulings.txt:2: ab-base wants") != null);
    const k = AbBaseKey.parse(rs[0].key).?;
    try testing.expectEqualStrings("aaaaaaaaaa", k.tip);
    try testing.expectEqualStrings("2222222", k.base);
    var run: AbRun = .{ .file = "ab/ab.log" };
    run.compare.tip = sha_a[0..10];
    run.compare.base = "2222222222";
    try testing.expect(k.names(run));
    run.compare.base = "1111111111";
    try testing.expect(!k.names(run));
}

test "the check: an A/B whose base is not its tip's merge base stands only by an `ab-base` ruling of main's naming that tip and that base" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_m, "src/css/m.zig\x00");
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n" };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const header = "==== THE A/B 3:14 PM ET: base 2222222222 against tip " ++ sha_a[0..10] ++ "\n";
    const compare = header ++ ab_compare_text["==== THE A/B 3:14 PM ET: base 2894bf80f against tip 178b7dfaa\n".len..];
    const held = held_text ++ "- 3:05 PM ET main: [ruling lane1-3] ab-base: main's later paths (src/css/m.zig) are outside the lane's diff and its A/B's list\n";
    const why = "main's later paths are src/css/m.zig only";
    const ruled_ev = try abEvidenceRulings(ar, compare, rulings_text ++ "lane1-3\tab-base\t" ++ sha_a[0..10] ++ "\t2222222222\t" ++ why ++ "\n");
    const r = try check(ar, g.git(), opts, ruled_ev, held, policy);
    try testing.expect(!reportHas(&r, "MISSING A/B", ""));
    try testing.expect(reportHas(&r, "OK A/B base", "2222222222 stands by [ruling lane1-3]: " ++ why));
    // A ruling for another base clears nothing.
    const other = try abEvidenceRulings(ar, compare, rulings_text ++ "lane1-3\tab-base\t" ++ sha_a[0..10] ++ "\t3333333333\t" ++ why ++ "\n");
    const r2 = try check(ar, g.git(), opts, other, held, policy);
    try testing.expect(reportHas(&r2, "MISSING A/B", "base 2222222222 is not its tip's merge base"));
    // A lane's own id (no `[ruling ...]` line from main) clears nothing.
    const self = try abEvidenceRulings(ar, compare, rulings_text ++ "lane1-9\tab-base\t" ++ sha_a[0..10] ++ "\t2222222222\t" ++ why ++ "\n");
    const r3 = try check(ar, g.git(), opts, self, held, policy);
    try testing.expect(reportHas(&r3, "MISSING A/B", "base 2222222222 is not its tip's merge base"));
}

/// The fixture's evidence at sha_a with its ab-compare.txt replaced and
/// `rulings` as rulings.txt.
fn abEvidenceRulings(ar: Allocator, compare: []const u8, rulings: []const u8) !Evidence {
    var all: std.ArrayList(EvidenceFile) = .empty;
    for (try evidenceFiles(ar, sha_a)) |f| try all.append(ar, if (mem.eql(u8, f.path, "ab/ab-compare.txt")) .{ .path = f.path, .text = compare } else f);
    try all.append(ar, .{ .path = "rulings.txt", .text = rulings });
    return readEvidence(ar, all.items);
}

test "the check: an A/B made before the A/B map (its tip's tree has no tools/merge_gate_ab_dirs.txt) is held to the old rules: its list and base are not checked" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try abRepo(ar, &g);
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_m, "src/css/m.zig\x00");
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n", .ab_dirs = ab_map_text };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    // An A/B against base sha_n, its tip sha_a's merge base sha_m, and no list.txt.
    const header = "==== THE A/B 3:14 PM ET: base 2222222222 against tip " ++ sha_a[0..10] ++ "\n";
    const compare = header ++ ab_compare_text["==== THE A/B 3:14 PM ET: base 2894bf80f against tip 178b7dfaa\n".len..];
    const ev = try abEvidence(ar, sha_a, &.{.{ .path = "ab/ab-compare.txt", .text = compare }}, &.{}, null);
    // Made from a tree with the map: both checks.
    const r1 = try check(ar, g.git(), opts, ev, held_text, policy);
    try testing.expect(reportHas(&r1, "MISSING A/B", ""));
    // Made from a tree without it: the rules it was made under.
    try testing.expect(g.answers.remove("show " ++ sha_a ++ ":tools/merge_gate_ab_dirs.txt"));
    const r2 = try check(ar, g.git(), opts, ev, held_text, policy);
    try testing.expect(!reportHas(&r2, "MISSING A/B", ""));
    try testing.expect(reportHas(&r2, "NOTE A/B: ab/ab.log predates the A/B map", "its tip " ++ sha_a[0..10] ++ " has no tools/merge_gate_ab_dirs.txt): its list and base are checked by hand"));
    try testing.expect(reportHas(&r2, "OK A/B: ab/ab.log", ""));
}

// ---------------------------------------------------------------------------
// Lane costbase1 ([ruling costbase1-1], 2026-12-10): a cost pair's base is the
// merge base of the tip the window timed, and the cost base of the day.

/// A whole cost window of the lane's tree `tree` against `base`, ended
/// after the cost-base check's cut-over.
fn baseWindow(comptime tree: []const u8, comptime base: []const u8) [3]EvidenceFile {
    return baseWindowEnded(tree, base, "9:00 PM ET 2027-01-04");
}

/// The same, its window.log's WINDOW END line stamped `ended`.
fn baseWindowEnded(comptime tree: []const u8, comptime base: []const u8, comptime ended: []const u8) [3]EvidenceFile {
    return .{
        .{ .path = "cost/WINDOW", .text = "tip=/w/tip " ++ tree[0..10] ++ "\nbase=/w/base " ++ base ++ "\nsteps=D M C\nonly=\nhost=chat3\n" },
        .{ .path = "cost/window.log", .text = "WINDOW START 8:00 PM ET 2027-01-04: tip /w/tip\nWINDOW END " ++ ended ++ " -> /w: exit 0 (within)\n" },
        .{ .path = "cost/cost-tip-vs-base.txt", .text = "TIME AND INSTRUCTIONS OVER THE BAR (x)\n  none\nVERDICT: within the bar\n" },
    };
}

const costbase_policy: CostPolicy = .{ .rows = "src/dom/**\t*\tnodes\n", .memory = "src/dom/**\tnodes\n", .suite = costfast_suite };

/// The lane's gate evidence at sha_a with `cost` as its cost window and
/// `extra` after the fixture's rulings.
fn costbaseEvidence(ar: Allocator, cost: []const EvidenceFile, extra: []const u8) !Evidence {
    var all: std.ArrayList(EvidenceFile) = .empty;
    for (try evidenceFiles(ar, sha_a)) |f| if (!mem.startsWith(u8, f.path, "cost/")) try all.append(ar, f);
    try all.append(ar, .{ .path = "rulings.txt", .text = try std.fmt.allocPrint(ar, "{s}{s}", .{ rulings_text, extra }) });
    try all.appendSlice(ar, cost);
    return readEvidence(ar, all.items);
}

test "a `cost-base` ruling: the window's tip, its base and why, each commit by any abbreviation" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var bad: std.ArrayList([]const u8) = .empty;
    const rs = try parseRulings(ar, "x-5\tcost-base\taaaaaaaaaa\t2222222\tmain's later path src/css/m.zig is outside every row the pair reads\nx-6\tcost-base\taaaaaaaaaa\t2222222\n", &bad);
    try testing.expectEqual(@as(usize, 1), rs.len);
    try testing.expectEqual(RulingKind.@"cost-base", rs[0].kind);
    try testing.expectEqual(@as(usize, 1), bad.items.len);
    try testing.expect(mem.indexOf(u8, bad.items[0], "rulings.txt:2: cost-base wants") != null);
    const held = "- 3:05 PM ET main: [ruling x-5] cost-base: the pair stands on 2222222\n";
    try testing.expect(costBaseRuling(rs, held, sha_a[0..10], "2222222222") != null);
    try testing.expect(costBaseRuling(rs, held, sha_a, sha_n) != null);
    try testing.expect(costBaseRuling(rs, held, sha_a[0..10], "1111111111") == null);
    try testing.expect(costBaseRuling(rs, held, sha_b[0..10], "2222222222") == null);
    // No `[ruling x-5]` line from main: nothing.
    try testing.expect(costBaseRuling(rs, "", sha_a[0..10], "2222222222") == null);
    // An `ab-base` ruling is the A/B's: it never stands for a cost pair.
    const ab = try parseRulings(ar, "x-5\tab-base\taaaaaaaaaa\t2222222\tthe A/B's\n", &bad);
    try testing.expect(costBaseRuling(ab, held, sha_a[0..10], "2222222222") == null);
}

test "the cost base of the day: the held-files line that announced a base, the latest one, by any abbreviation" {
    const held =
        \\- 4:24 AM ET wq chat3.local: cost base of the day 9e612343f1 (main 9e612343f15a729826b4a57cf0a7e8f926700950): first pin
        \\- 9:00 AM ET main: something else about 9e612343f1
        \\- 10:30 AM ET wq chat3.local: cost base of the day 4e4112bcb5 (main 4e4112bcb5aa): pinned by main
        \\- 11:00 AM ET wq chat3.local: cost base of the day 9e612343f1 (main 9e612343f15a729826b4a57cf0a7e8f926700950): pinned again
        \\
    ;
    try testing.expect(mem.indexOf(u8, costBaseOfTheDay(held, "9e612343f15a729826b4a57cf0a7e8f926700950").?, "pinned again") != null);
    try testing.expect(mem.indexOf(u8, costBaseOfTheDay(held, "4e4112b").?, "pinned by main") != null);
    try testing.expect(costBaseOfTheDay(held, "1111111111") == null);
    // Fewer than 7 digits name no commit.
    try testing.expect(costBaseOfTheDay(held, "9e612") == null);
    try testing.expect(costBaseOfTheDay("", "9e612343f1") == null);
}

test "the check: a cost pair's base is the merge base of the tip the window timed, or differs from it only in docs; any other base stands only by main's `cost-base` ruling" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "merge-base --is-ancestor " ++ sha_n ++ " main", "");
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    // The window's tip is sha_a (its merge base with main sha_m); its base is sha_n,
    // main's newer commit, which the tip never merged: the pair of a lane that named
    // a base it did not merge. The negative case.
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_m, "src/css/m.zig\x00");
    const other_base = try evidenceWithCost(ar, sha_a, &baseWindow(sha_a, "2222222222"));
    const r1 = try check(ar, g.git(), opts, other_base, held_text, costbase_policy);
    try testing.expect(reportHas(&r1, "MISSING cost pair", "base 2222222222 is not the merge base of its tip " ++ sha_a[0..10] ++ " with main (1111111111): 1 paths differ between them, src/css/m.zig among them - the pair would count main's changes as the lane's"));
    try testing.expectEqual(@as(u32, 1), r1.problems);
    // The window on the tip's own merge base: OK, and the report says so.
    const own = try evidenceWithCost(ar, sha_a, &baseWindow(sha_a, "1111111111"));
    const r2 = try check(ar, g.git(), opts, own, held_text, costbase_policy);
    for (r2.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r2.problems);
    try testing.expect(reportHas(&r2, "OK cost pair base", "1111111111 is the merge base of its tip " ++ sha_a[0..10] ++ " with main"));
    // Only docs between the base and the merge base: the base stands for it.
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_m, "docs/x.md\x00");
    const r3 = try check(ar, g.git(), opts, other_base, held_text, costbase_policy);
    try testing.expectEqual(@as(u32, 0), r3.problems);
    try testing.expect(reportHas(&r3, "OK cost pair base", "2222222222 differs from the merge base of its tip " ++ sha_a[0..10] ++ " with main (1111111111) only in 1 docs path"));
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_m, "src/css/m.zig\x00");
    // Main's `cost-base` ruling naming that tip and that base: the pair stands on it.
    const why = "main's later path src/css/m.zig is outside every row the pair reads";
    const held = held_text ++ "- 3:05 PM ET main: [ruling lane1-5] cost-base: " ++ why ++ "\n";
    const ruled_ev = try costbaseEvidence(ar, &baseWindow(sha_a, "2222222222"), "lane1-5\tcost-base\t" ++ sha_a[0..10] ++ "\t2222222222\t" ++ why ++ "\n");
    const r4 = try check(ar, g.git(), opts, ruled_ev, held, costbase_policy);
    for (r4.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r4.problems);
    try testing.expect(reportHas(&r4, "OK cost pair base", "2222222222 stands by [ruling lane1-5]: " ++ why ++ " (without it: base 2222222222 is not the merge base of its tip"));
    // A ruling for another base, or the lane's own id, clears nothing.
    const wrong = try costbaseEvidence(ar, &baseWindow(sha_a, "2222222222"), "lane1-5\tcost-base\t" ++ sha_a[0..10] ++ "\t3333333333\t" ++ why ++ "\n");
    const r5 = try check(ar, g.git(), opts, wrong, held, costbase_policy);
    try testing.expect(reportHas(&r5, "MISSING cost pair", "base 2222222222 is not the merge base of its tip"));
    const self = try costbaseEvidence(ar, &baseWindow(sha_a, "2222222222"), "lane1-9\tcost-base\t" ++ sha_a[0..10] ++ "\t2222222222\t" ++ why ++ "\n");
    const r6 = try check(ar, g.git(), opts, self, held, costbase_policy);
    try testing.expect(reportHas(&r6, "MISSING cost pair", "base 2222222222 is not the merge base of its tip"));
    // `cost-waived *` is another ruling: no pair was needed - not a pair on another base.
    const waived = try costbaseEvidence(ar, &baseWindow(sha_a, "2222222222"), "lane1-6\tcost-waived\t*\t" ++ sha_b[0..10] ++ "\n");
    const r7 = try check(ar, g.git(), opts, waived, held_text ++ "- 3:06 PM ET main: [ruling lane1-6] no pair needed\n", costbase_policy);
    try testing.expect(reportHas(&r7, "OK ruling lane1-6 (cost-waived *)", "no pair needed"));
    try testing.expect(!reportHas(&r7, "OK cost pair base", ""));
}

test "the check: a pair on the cost base of the day says so, and how far main has moved since; when main's merge voids it, the refusal names the day's base" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    // sha_m is the day's base: the lane merged it (sha_a), timed its pair there, then
    // merged main's newer sha_n (the tip sha_b), 3 first-parent merges later.
    try g.put(ar, "rev-list --first-parent --count " ++ sha_m ++ ".." ++ sha_n, "3\n");
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const pin = "- 4:24 AM ET wq chat3.local: cost base of the day 1111111111 (main " ++ sha_m ++ "): pinned by daily-cost\n";
    const ev = try evidenceWithCost(ar, sha_a, &baseWindow(sha_a, "1111111111"));
    const r1 = try check(ar, g.git(), opts, ev, held_text ++ pin, costbase_policy);
    for (r1.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r1.problems);
    try testing.expect(reportHas(&r1, "OK cost pair base", "1111111111 is the merge base of its tip " ++ sha_a[0..10] ++ " with main - the cost base of the day 1111111111 (held-files: - 4:24 AM ET wq chat3.local: cost base of the day 1111111111"));
    try testing.expect(reportHas(&r1, "OK cost pair base", "; the tip's merge base with main is now 2222222222, 3 first-parent merges of main later"));
    // No pin line: the same pair, no day's base named.
    const r2 = try check(ar, g.git(), opts, ev, held_text, costbase_policy);
    try testing.expect(!reportHas(&r2, "OK cost pair base", "cost base of the day"));
    try testing.expect(reportHas(&r2, "OK cost pair base", "the tip's merge base with main is now 2222222222, 3 first-parent merges of main later"));
    // Main's merge changed a file the lane changes: the pair no longer stands, and
    // the refusal names the day's base so main can rule on it.
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "src/dom/a.zig\x00");
    const r3 = try check(ar, g.git(), opts, ev, held_text ++ pin, costbase_policy);
    try testing.expect(reportHas(&r3, "MISSING cost pair", "cost: a pair on the cost base of the day 1111111111, 3 first-parent merges of main before the tip's merge base 2222222222: at " ++ sha_a[0..10] ++ ", which differs from the tip in src/dom/a.zig"));
    try testing.expect(reportHas(&r3, "MISSING cost pair", "main's `evidence-stands` ruling for that file at " ++ sha_a[0..10] ++ ", or a new pair"));
}

test "the cost-base check's cut-over: a window's own WINDOW END stamp, read as a US Eastern minute" {
    try testing.expectEqual(@as(?u64, 202612100844), windowEndStamp("WINDOW END 8:44 AM ET 2026-12-10 -> /w: exit 1 (over)"));
    try testing.expectEqual(@as(?u64, 202612101300), windowEndStamp("WINDOW END 1:00 PM ET 2026-12-10 -> /w: exit 0 (within)"));
    try testing.expectEqual(@as(?u64, 202612100005), windowEndStamp("WINDOW END 12:05 AM ET 2026-12-10 -> /w: exit 0 (within)"));
    try testing.expectEqual(@as(?u64, 202612101230), windowEndStamp("WINDOW END 12:30 PM ET 2026-12-10 -> /w: exit 0 (within)"));
    // No date (a fixture, or a log cut short): no stamp.
    try testing.expectEqual(@as(?u64, null), windowEndStamp("WINDOW END 9:00 PM ET -> /w: exit 0 (within)"));
    try testing.expectEqual(@as(?u64, null), windowEndStamp("WINDOW END 13:00 PM ET 2026-12-10 -> /w"));
    try testing.expectEqual(@as(?u64, null), windowEndStamp("WINDOW END soon"));
    // The constant is itself such a stamp, and so is the time its comment names.
    try testing.expect(cost_base_check_from > 202612100000 and cost_base_check_from < 202701010000);
}

test "the check: a window that ended before the cost-base check's cut-over is read as before - no base check, and the OK line says so; from the cut-over on, every window is checked" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "merge-base --is-ancestor " ++ sha_n ++ " main", "");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_m, "src/css/m.zig\x00");
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    // Before the cut-over: a base that is not the tip's merge base passes, as it did.
    const before = try evidenceWithCost(ar, sha_a, &baseWindowEnded(sha_a, "2222222222", "9:00 PM ET 2026-12-01"));
    const r1 = try check(ar, g.git(), opts, before, held_text, costbase_policy);
    for (r1.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r1.problems);
    try testing.expect(reportHas(&r1, "OK cost pair base", "before the cost-base check: the window ended 9:00 PM ET 2026-12-01"));
    // After it: the same window is refused.
    const after = try evidenceWithCost(ar, sha_a, &baseWindowEnded(sha_a, "2222222222", "9:00 PM ET 2027-01-04"));
    const r2 = try check(ar, g.git(), opts, after, held_text, costbase_policy);
    try testing.expect(reportHas(&r2, "MISSING cost pair", "base 2222222222 is not the merge base of its tip"));
    // A window whose END line has no date cannot show it came before: it is checked.
    const undated = try evidenceWithCost(ar, sha_a, &.{
        .{ .path = "cost/WINDOW", .text = "tip=/w/tip " ++ sha_a[0..10] ++ "\nbase=/w/base 2222222222\nsteps=D M C\nonly=\nhost=chat3\n" },
        .{ .path = "cost/window.log", .text = "WINDOW END 9:00 PM ET -> /w: exit 0 (within)\n" },
        .{ .path = "cost/cost-tip-vs-base.txt", .text = "TIME AND INSTRUCTIONS OVER THE BAR (x)\n  none\nVERDICT: within the bar\n" },
    });
    const r3 = try check(ar, g.git(), opts, undated, held_text, costbase_policy);
    try testing.expect(reportHas(&r3, "MISSING cost pair", "base 2222222222 is not the merge base of its tip"));
}

// ---------------------------------------------------------------------------
// Queue 379 (lane costbase1, 2026-12-10): a suite whose tests moved into other
// suites. vendor1 moved webdriver_keys' 6 tests into src-webdriver (main
// d5f99b575); the per-suite floor, held to a reference from before the move,
// refused every lane for a suite that no longer exists, and main merged by
// hand ([rulings vendor1-4, costbase1-4]).

/// The reference before a move: tests-css with 1872 tests.
const moved_reference_body =
    \\test_launcher: tests-dom: seed 0x9, batch 10: PASS 984 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
    \\test_launcher: tests-css: seed 0x9, batch 10: PASS 1870 SKIP 2 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
    \\test_launcher: tests-sheet: seed 0x9, batch 10: PASS 10 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
    \\global state: 219 variables, none above the baseline (214).
    \\  by rule: H by type 151, process-wide 62, per-thread 6, unmarked 0, misplaced 0
    \\engine boundary: 0 references in 0 files, none above the baseline.
    \\Build Summary: 1056/1056 steps succeeded; 2866/2868 tests passed (2 skipped)
    \\
;

/// A run after the move: tests-css is gone; its tests are in tests-style
/// (`style`) and tests-sheet (`sheet`, which also kept its own 10).
fn movedRunBody(comptime style: []const u8, comptime sheet: []const u8) []const u8 {
    return "test_launcher: tests-dom: seed 0x9, batch 10: PASS 984 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s\n" ++
        "test_launcher: tests-style: seed 0x9, batch 10: PASS " ++ style ++ " SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s\n" ++
        "test_launcher: tests-sheet: seed 0x9, batch 10: PASS " ++ sheet ++ " SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s\n" ++
        "global state: 219 variables, none above the baseline (214).\n" ++
        "  by rule: H by type 151, process-wide 62, per-thread 6, unmarked 0, misplaced 0\n" ++
        "engine boundary: 0 references in 0 files, none above the baseline.\n" ++
        "Build Summary: 1056/1056 steps succeeded; 2866/2866 tests passed\n";
}

/// randomEvidence with `extra` after the fixture's rulings.
fn movedEvidence(ar: Allocator, comptime body: []const u8, extra: []const u8) !Evidence {
    var ev = try randomEvidence(ar, body);
    var bad: std.ArrayList([]const u8) = .empty;
    ev.rulings = try parseRulings(ar, try std.fmt.allocPrint(ar, "{s}{s}", .{ rulings_text, extra }), &bad);
    ev.bad_rulings = bad.items;
    ev.floor = try floorFiles(ar, sha_m, moved_reference_body);
    return ev;
}

test "a `floor-moved` ruling: the suite and the suites its tests moved to" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var bad: std.ArrayList([]const u8) = .empty;
    const rs = try parseRulings(ar, "x-1\tfloor-moved\twpt_runner-webdriver_keys\tsrc-webdriver\nx-2\tfloor-moved\ttests-css\ttests-style,tests-sheet\nx-3\tfloor-moved\ttests-css\nx-4\tfloor-moved\ttests-css\ttests-style,\n", &bad);
    try testing.expectEqual(@as(usize, 2), rs.len);
    try testing.expectEqual(@as(usize, 2), bad.items.len);
    try testing.expect(mem.indexOf(u8, bad.items[0], "rulings.txt:3: floor-moved wants") != null);
    try testing.expect(mem.indexOf(u8, bad.items[1], "rulings.txt:4: floor-moved wants") != null);
    const k = (try FloorMoved.parse(ar, rs[1].key)).?;
    try testing.expectEqualStrings("tests-css", k.from);
    try testing.expectEqual(@as(usize, 2), k.to.len);
    try testing.expectEqualStrings("tests-style", k.to[0]);
    try testing.expectEqualStrings("tests-sheet", k.to[1]);
    // A suite cannot move into itself.
    try testing.expect((try FloorMoved.parse(ar, "tests-css\ttests-css")) == null);
}

test "the check: a suite whose tests moved stands by main's `floor-moved` ruling when the run's count across it and the suites it names reaches the reference's (queue 379)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try floorRepo(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const held = held_text ++ "- 1:00 PM ET main: [ruling lane1-7] floor-moved: tests-css's tests moved to tests-style and tests-sheet\n";
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n" };
    const moved = "lane1-7\tfloor-moved\ttests-css\ttests-style,tests-sheet\n";

    // Without a ruling: the suite that moved did not run, and is refused as before.
    const r0 = try check(ar, g.git(), opts, try movedEvidence(ar, movedRunBody("1500", "382"), ""), held, policy);
    try testing.expect(reportHas(&r0, "MISSING zig build test on linux", "suite tests-css did not run"));

    // With it: 1500 + 382 here against 1872 + 10 in the reference - every test is still run.
    const r1 = try check(ar, g.git(), opts, try movedEvidence(ar, movedRunBody("1500", "382"), moved), held, policy);
    for (r1.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r1.problems);
    try testing.expect(reportHas(&r1, "OK   per-suite floor", "tests-css moved to tests-style, tests-sheet by [ruling lane1-7]: the reference ran 1882 tests across them, this run 1882"));
    try testing.expect(!reportHas(&r1, "NOTE rulings.txt", "lane1-7"));

    // The moved tests did not all arrive: refused, with both counts.
    const r2 = try check(ar, g.git(), opts, try movedEvidence(ar, movedRunBody("1500", "100"), moved), held, policy);
    try testing.expect(reportHas(&r2, "MISSING zig build test on linux", "tests-css moved to tests-style, tests-sheet by [ruling lane1-7], but the reference ran 1882 tests across them and this run 1600"));

    // Within the floor's slack (max(3, 5%) of 1882 = 94): 1790 passes, 1787 does not.
    const r3 = try check(ar, g.git(), opts, try movedEvidence(ar, movedRunBody("1408", "382"), moved), held, policy);
    try testing.expectEqual(@as(u32, 0), r3.problems);
    const r4 = try check(ar, g.git(), opts, try movedEvidence(ar, movedRunBody("1405", "382"), moved), held, policy);
    try testing.expect(reportHas(&r4, "MISSING zig build test on linux", "this run 1787"));

    // The lane's own id (no `[ruling ...]` line from main) moves nothing.
    const self = "lane1-9\tfloor-moved\ttests-css\ttests-style,tests-sheet\n";
    const r5 = try check(ar, g.git(), opts, try movedEvidence(ar, movedRunBody("1500", "382"), self), held, policy);
    try testing.expect(reportHas(&r5, "MISSING zig build test on linux", "suite tests-css did not run"));

    // A ruling for another suite moves nothing.
    const other = "lane1-7\tfloor-moved\ttests-dom\ttests-style\n";
    const r6 = try check(ar, g.git(), opts, try movedEvidence(ar, movedRunBody("1500", "382"), other), held, policy);
    try testing.expect(reportHas(&r6, "MISSING zig build test on linux", "suite tests-css did not run"));

    // A destination suite is still held to its own count: tests-sheet had 10 in the
    // reference, and 1882 in tests-style alone covers the move but not tests-sheet's own.
    const r7 = try check(ar, g.git(), opts, try movedEvidence(ar, movedRunBody("1882", "0"), moved), held, policy);
    try testing.expect(reportHas(&r7, "MISSING zig build test on linux", "tests-sheet ran 0 tests, the reference 10"));
}

// ---------------------------------------------------------------------------
// Lane mgfix1 ([ruling mgfix1-1]): a ruling id two lanes reused, waivers bound
// to the tree they were ruled for (post-audit 406), a suite that left the
// build (post-audit 407), and the gate log among red runs.

test "rulings: an id two lanes reused is read from main's newest line that carries it (mgfix1)" {
    // 2026-12-12: drain1's batch 4 ruling drain1-9 was matched to the 12-09
    // drain1 lane's drain1-9 - the first held-files line with the id.
    const held =
        \\- 9:00 PM ET main: [ruling drain1-9] the 12-09 lane's text
        \\- 7:00 AM ET drain1: asked about [ruling drain1-9]
        \\- 7:01 AM ET main: [ruling drain1-9] ab-waived * and cost-waived * for drain1 batch 4 at 3a2c741ab
        \\
    ;
    var buf: [64]u8 = undefined;
    try testing.expect(mem.indexOf(u8, rulingSource(held, "drain1-9", &buf).?, "batch 4 at 3a2c741ab") != null);
    // A lane's own line after main's is still no source.
    const later = held ++ "- 8:00 AM ET drain1: [ruling drain1-9] done\n";
    try testing.expect(mem.indexOf(u8, rulingSource(later, "drain1-9", &buf).?, "batch 4 at 3a2c741ab") != null);
}

/// An older tree of the lane's, sha_w (its batch 1 tip): the lane changed
/// src/dom/a.zig again after it, so neither evidence nor a waiver at sha_w
/// stands for the tip sha_b.
const sha_w = "4444444444444444444444444444444444444444";

fn addOlderLaneTree(ar: Allocator, g: *FakeGit) !void {
    try g.put(ar, "rev-parse --verify --quiet " ++ sha_w ++ "^{commit}", sha_w);
    try g.put(ar, "rev-parse --verify --quiet " ++ sha_w[0..10] ++ "^{commit}", sha_w);
    try g.put(ar, "merge-base " ++ sha_w ++ " main", sha_m);
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_m ++ " " ++ sha_w, "src/dom/a.zig\x00");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_w ++ " " ++ sha_b, "src/dom/a.zig\x00src/css/m.zig\x00docs/lessons/l.md\x00");
}

/// The lane's evidence at sha_a without the files under each prefix of
/// `drop`, with `replace` in place of the files of the same path, and
/// `rulings` as its rulings.txt.
fn waiverEvidence(ar: Allocator, drop: []const []const u8, replace: []const EvidenceFile, rulings: []const u8) !Evidence {
    var all: std.ArrayList(EvidenceFile) = .empty;
    outer: for (try evidenceFiles(ar, sha_a)) |f| {
        for (drop) |d| if (mem.startsWith(u8, f.path, d)) continue :outer;
        for (replace) |r| if (mem.eql(u8, r.path, f.path)) {
            try all.append(ar, r);
            continue :outer;
        };
        try all.append(ar, f);
    }
    try all.append(ar, .{ .path = "rulings.txt", .text = rulings });
    return readEvidence(ar, all.items);
}

const waiver_held = "- 1:00 AM ET main: [ruling lane1-5] ab-waived * and cost-waived * for lane1 batch 1 at " ++ sha_w[0..10] ++ "\n" ++
    "- 2:00 AM ET main: [ruling lane1-6] ab-waived * and cost-waived * for lane1 batch 2 at " ++ sha_a[0..10] ++ "\n" ++
    "- 3:00 AM ET main: [ruling lane1-7] ab-waived *, cost-waived *, bug-gate * and cost * for lane1: tools only\n" ++
    held_text;

test "a waiver binds to the tree it was ruled for: its rulings.txt column, or a commit main's ruling names (post-audit 406)" {
    // drain1, 2026-12-12: batch 2's `ab-waived *` and `cost-waived *` lines
    // stayed in the evidence folder and passed batch 3, whose diff no ruling
    // had read.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try addOlderLaneTree(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n" };
    const no_ab: []const []const u8 = &.{"ab/"};

    // No tree in the line, and main's ruling names no commit: it binds to nothing.
    const r1 = try check(ar, g.git(), opts, try waiverEvidence(ar, no_ab, &.{}, "lane1-7\tab-waived\t*\n"), waiver_held, policy);
    try testing.expect(reportHas(&r1, "REFUSED ruling lane1-7 (ab-waived *)", "binds to no tree"));
    try testing.expect(!reportHas(&r1, "OK ruling lane1-7", ""));

    // Main's ruling names batch 1's tip, and the lane changed src/dom/a.zig since.
    const r2 = try check(ar, g.git(), opts, try waiverEvidence(ar, no_ab, &.{}, "lane1-5\tab-waived\t*\n"), waiver_held, policy);
    try testing.expect(reportHas(&r2, "REFUSED ruling lane1-5 (ab-waived *)", "src/dom/a.zig"));

    // Main's ruling names a tree that stands for the tip: main's file and a lesson since.
    const r3 = try check(ar, g.git(), opts, try waiverEvidence(ar, no_ab, &.{}, "lane1-6\tab-waived\t*\n"), waiver_held, policy);
    for (r3.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r3.problems);
    try testing.expect(reportHas(&r3, "OK ruling lane1-6 (ab-waived *)", sha_a[0..10]));

    // The line's own tree column binds it, as main's text would.
    const r4 = try check(ar, g.git(), opts, try waiverEvidence(ar, no_ab, &.{}, "lane1-7\tab-waived\t*\t" ++ sha_a[0..10] ++ "\n"), waiver_held, policy);
    for (r4.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r4.problems);
    try testing.expect(reportHas(&r4, "OK ruling lane1-7 (ab-waived *)", sha_a[0..10]));
    const r5 = try check(ar, g.git(), opts, try waiverEvidence(ar, no_ab, &.{}, "lane1-7\tab-waived\t*\t" ++ sha_w[0..10] ++ "\n"), waiver_held, policy);
    try testing.expect(reportHas(&r5, "REFUSED ruling lane1-7 (ab-waived *)", "src/dom/a.zig"));

    // Batch 1's line left in the folder beside batch 2's: the one that binds counts.
    const r6 = try check(ar, g.git(), opts, try waiverEvidence(ar, no_ab, &.{}, "lane1-5\tab-waived\t*\nlane1-6\tab-waived\t*\n"), waiver_held, policy);
    try testing.expectEqual(@as(u32, 0), r6.problems);

    // A column that names no commit is no ruling line.
    const r7 = try check(ar, g.git(), opts, try waiverEvidence(ar, no_ab, &.{}, "lane1-7\tab-waived\t*\tnot-a-commit\n"), waiver_held, policy);
    try testing.expect(reportHas(&r7, "REFUSED rulings.txt:1", "commit"));
}

test "cost waivers bind as the A/B's do; `bug-gate *` and `cost *` bind to their own A/B's and window's tip (post-audit 406)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try addOlderLaneTree(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n" };
    const no_ab_cost: []const []const u8 = &.{ "ab/", "cost/" };

    const c1 = try check(ar, g.git(), opts, try waiverEvidence(ar, no_ab_cost, &.{}, "lane1-6\tab-waived\t*\nlane1-5\tcost-waived\t*\n"), waiver_held, policy);
    try testing.expect(reportHas(&c1, "REFUSED ruling lane1-5 (cost-waived *)", "src/dom/a.zig"));
    const c2 = try check(ar, g.git(), opts, try waiverEvidence(ar, no_ab_cost, &.{}, "lane1-6\tab-waived\t*\nlane1-6\tcost-waived\t*\n"), waiver_held, policy);
    try testing.expectEqual(@as(u32, 0), c2.problems);
    const c3 = try check(ar, g.git(), opts, try waiverEvidence(ar, no_ab_cost, &.{}, "lane1-6\tab-waived\t*\nlane1-7\tcost-waived\t*\t" ++ sha_a[0..10] ++ "\n"), waiver_held, policy);
    for (c3.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), c3.problems);

    // `bug-gate *`: the A/B at sha_a whose bug-finding gate failed with no keyed entry.
    const failed_bug: EvidenceFile = .{ .path = "ab/bug-compare.txt", .text =
        \\build compare: production 3 files, bug-finding 3 files
        \\bug-finding gate: FAIL - crashes 0, ownership violations 0, leaks 0, bad frees 0, panics 0, poison reads 0, refcount 0, heap leaks 1, unexpected rungs 0, handle leaks 0 (and 0 node(s) swept at Browser ends, not counted)
        \\  handle gate: checked 3 of the bug-finding run's 3 OK file(s) (1 runner process summaries), 0 handle leak(s) over the baseline (first: -); baseline x
        \\differences: 0 (0 known, 0 NEW, 0 STALE)
        \\build compare: FAIL
        \\
    };
    const b1 = try check(ar, g.git(), opts, try waiverEvidence(ar, &.{}, &.{failed_bug}, rulings_text ++ "lane1-7\tbug-gate\t*\t" ++ sha_a[0..10] ++ "\n"), waiver_held, policy);
    for (b1.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), b1.problems);
    const b2 = try check(ar, g.git(), opts, try waiverEvidence(ar, &.{}, &.{failed_bug}, rulings_text ++ "lane1-7\tbug-gate\t*\t" ++ sha_w[0..10] ++ "\n"), waiver_held, policy);
    try testing.expect(reportHas(&b2, "REFUSED ruling lane1-7 (bug-gate *)", sha_w[0..10]));
    const b3 = try check(ar, g.git(), opts, try waiverEvidence(ar, &.{}, &.{failed_bug}, rulings_text ++ "lane1-7\tbug-gate\t*\n"), waiver_held, policy);
    try testing.expect(reportHas(&b3, "REFUSED ruling lane1-7 (bug-gate *)", "binds to no tree"));

    // `cost *`: the window at sha_a over the bar with no row named.
    const over: EvidenceFile = .{ .path = "cost/cost-tip-vs-base.txt", .text = "TIME AND INSTRUCTIONS OVER THE BAR (x)\n  none\nVERDICT: OVER THE BAR\n" };
    const w1 = try check(ar, g.git(), opts, try waiverEvidence(ar, &.{}, &.{over}, rulings_text ++ "lane1-7\tcost\t*\t" ++ sha_a[0..10] ++ "\n"), waiver_held, policy);
    for (w1.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), w1.problems);
    const w2 = try check(ar, g.git(), opts, try waiverEvidence(ar, &.{}, &.{over}, rulings_text ++ "lane1-7\tcost\t*\t" ++ sha_w[0..10] ++ "\n"), waiver_held, policy);
    try testing.expect(reportHas(&w2, "REFUSED ruling lane1-7 (cost *)", sha_w[0..10]));
}

/// A reference from before a suite's deletion (sha_o): tests-dom and
/// tests-gone, whose tool a later commit deleted.
const gone_reference_body =
    \\test_launcher: tests-dom: seed 0x9, batch 10: PASS 984 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
    \\test_launcher: tests-gone: seed 0x9, batch 10: PASS 4 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
    \\global state: 219 variables, none above the baseline (214).
    \\  by rule: H by type 151, process-wide 62, per-thread 6, unmarked 0, misplaced 0
    \\engine boundary: 0 references in 0 files, none above the baseline.
    \\Build Summary: 1056/1056 steps succeeded; 988/988 tests passed
    \\
;

const build_naming_gone = "    test_step.dependOn(&addSuiteRun(b, launch, gone_tests, \"tests-gone\", null).step);\n";
const build_without_gone = "    test_step.dependOn(&addSuiteRun(b, launch, dom_tests, \"tests-dom\", null).step);\n";

/// floorRepo with the build.zig of the reference's tree (sha_o), the run's
/// merge base (sha_m), the run's tree (sha_a) and the tip (sha_b), each
/// naming tests-gone or not.
fn goneRepo(ar: Allocator, g: *FakeGit, at_ref: bool, at_base: bool, at_run: bool, at_tip: bool) !void {
    try floorRepo(ar, g);
    const trees = [_][]const u8{ sha_o, sha_m, sha_a, sha_b };
    const named = [_]bool{ at_ref, at_base, at_run, at_tip };
    for (trees, named) |t, n| try g.put(ar, try std.fmt.allocPrint(ar, "show {s}:build.zig", .{t}), if (n) build_naming_gone else build_without_gone);
}

/// The lane's run of tests-dom alone, the reference at sha_o, and `extra`
/// after the fixture's rulings.
fn goneEvidence(ar: Allocator, extra: []const u8) !Evidence {
    var ev = try randomEvidence(ar, test_body);
    var bad: std.ArrayList([]const u8) = .empty;
    ev.rulings = try parseRulings(ar, try std.fmt.allocPrint(ar, "{s}{s}", .{ rulings_text, extra }), &bad);
    ev.bad_rulings = bad.items;
    ev.floor = try floorFiles(ar, sha_o, gone_reference_body);
    return ev;
}

test "a `floor-removed` ruling: the suite alone (post-audit 407)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var bad: std.ArrayList([]const u8) = .empty;
    const rs = try parseRulings(ar, "x-1\tfloor-removed\ttools-scope_leak_baseline\nx-2\tfloor-removed\ttests gone\nx-3\tfloor-removed\ttests-gone\ttests-dom\n", &bad);
    try testing.expectEqual(@as(usize, 1), rs.len);
    try testing.expectEqualStrings("tools-scope_leak_baseline", rs[0].key);
    try testing.expectEqual(@as(usize, 2), bad.items.len);
    try testing.expect(mem.indexOf(u8, bad.items[0], "rulings.txt:2: floor-removed wants") != null);
    try testing.expect(mem.indexOf(u8, bad.items[1], "rulings.txt:3: floor-removed wants") != null);
}

test "the per-suite floor: a suite main removed from the build is not expected; one the branch removed needs main's `floor-removed`; one still built is never excused (post-audit 407)" {
    // 2026-12-12: drain1 (#409) deleted tools-scope_leak_baseline with its
    // tool. The floor kept taking its reference from nyt1's gate at
    // 2ecfdebfe (merged before the deletion, newer by commit time than any
    // reference that has it) and refused sweep414 and every lane after it.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n" };
    const held = held_text ++ "- 1:00 PM ET main: [ruling lane1-11] floor-removed: the branch deletes tests-gone with its tool\n";
    const removed = "lane1-11\tfloor-removed\ttests-gone\n";

    // (a) Main removed it: build.zig named it at the reference's tree (here
    // through a file build.zig imports), and no build file does at the run's
    // merge base, the run's tree or the tip. No ruling needed.
    {
        var g: FakeGit = .{};
        try floorRepo(ar, &g);
        try g.put(ar, "show " ++ sha_o ++ ":build.zig", "const suites = @import(\"tools/suites.zig\");\n");
        try g.put(ar, "show " ++ sha_o ++ ":tools/suites.zig", build_naming_gone);
        for ([_][]const u8{ sha_m, sha_a, sha_b }) |t| {
            try g.put(ar, try std.fmt.allocPrint(ar, "show {s}:build.zig", .{t}), "const suites = @import(\"tools/suites.zig\");\n");
            try g.put(ar, try std.fmt.allocPrint(ar, "show {s}:tools/suites.zig", .{t}), build_without_gone);
        }
        const r = try check(ar, g.git(), opts, try goneEvidence(ar, ""), held_text, policy);
        for (r.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
        try testing.expectEqual(@as(u32, 0), r.problems);
        try testing.expect(reportHas(&r, "OK   per-suite floor", "tests-gone left the build on main"));
    }
    // (b) The branch removed it: named at the run's merge base, not at the
    // run's tree or the tip. Main's `floor-removed` ruling drops it.
    {
        var g: FakeGit = .{};
        try goneRepo(ar, &g, true, true, false, false);
        const r0 = try check(ar, g.git(), opts, try goneEvidence(ar, ""), held, policy);
        try testing.expect(reportHas(&r0, "MISSING zig build test on linux", "the branch removed it from the build"));
        const r1 = try check(ar, g.git(), opts, try goneEvidence(ar, removed), held, policy);
        for (r1.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
        try testing.expectEqual(@as(u32, 0), r1.problems);
        try testing.expect(reportHas(&r1, "OK   per-suite floor", "tests-gone removed by the branch by [ruling lane1-11]"));
        // The lane's own id moves nothing.
        const r2 = try check(ar, g.git(), opts, try goneEvidence(ar, "lane1-12\tfloor-removed\ttests-gone\n"), held, policy);
        try testing.expect(reportHas(&r2, "MISSING zig build test on linux", "the branch removed it from the build"));
    }
    // (c) Still built - at the run's tree, or at the tip: a suite that did not
    // run though the build has it. No ruling excuses it.
    for ([_][2]bool{ .{ true, false }, .{ false, true } }) |at| {
        var g: FakeGit = .{};
        try goneRepo(ar, &g, true, true, at[0], at[1]);
        const r = try check(ar, g.git(), opts, try goneEvidence(ar, removed), held, policy);
        try testing.expect(reportHas(&r, "MISSING zig build test on linux", "cannot excuse it"));
    }
    // (d) A computed name - no build file of the reference's tree names it:
    // its removal cannot be read from the build files, so the floor holds.
    {
        var g: FakeGit = .{};
        try goneRepo(ar, &g, false, false, false, false);
        const r0 = try check(ar, g.git(), opts, try goneEvidence(ar, ""), held, policy);
        try testing.expect(reportHas(&r0, "MISSING zig build test on linux", "suite tests-gone did not run"));
        const r1 = try check(ar, g.git(), opts, try goneEvidence(ar, removed), held, policy);
        try testing.expect(reportHas(&r1, "MISSING zig build test on linux", "cannot be checked"));
    }
}

// Lane mgfix2, fix 1: a `floor-retired` ruling. rename3 (#519, 2026-12-16)
// deleted four source files with their 26 test blocks; the src-platform suite
// ran 13 tests against a reference of 39. `floor-moved` needs a destination
// suite and `floor-removed` refuses a suite the build still names, so main
// merged it by hand ([ruling rename3-8]).

const retired_reference_body =
    \\test_launcher: tests-dom: seed 0x9, batch 10: PASS 984 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
    \\test_launcher: src-platform: seed 0x9, batch 10: PASS 39 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s
    \\global state: 219 variables, none above the baseline (214).
    \\  by rule: H by type 151, process-wide 62, per-thread 6, unmarked 0, misplaced 0
    \\engine boundary: 0 references in 0 files, none above the baseline.
    \\Build Summary: 1056/1056 steps succeeded; 1023/1023 tests passed
    \\
;

fn retiredRunBody(comptime platform: []const u8) []const u8 {
    return "test_launcher: tests-dom: seed 0x9, batch 10: PASS 984 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s\n" ++
        "test_launcher: src-platform: seed 0x9, batch 10: PASS " ++ platform ++ " SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s\n" ++
        "global state: 219 variables, none above the baseline (214).\n" ++
        "  by rule: H by type 151, process-wide 62, per-thread 6, unmarked 0, misplaced 0\n" ++
        "engine boundary: 0 references in 0 files, none above the baseline.\n" ++
        "Build Summary: 1056/1056 steps succeeded; 997/997 tests passed\n";
}

/// A Zig file with `n` top-level test blocks, and lines that are no test
/// block: an indented `test "` (inside a struct), a comment and a decl name.
fn zigWithTests(ar: Allocator, n: usize) ![]const u8 {
    var text: std.ArrayList(u8) = .empty;
    try text.appendSlice(ar, "const std = @import(\"std\");\n// test \"commented out\" {}\nconst S = struct {\n    test \"inside a struct\" {}\n};\nfn testing_helper() void {}\n");
    for (0..n) |i| try text.print(ar, "test \"case {d}\" {{\n    try std.testing.expect(true);\n}}\n", .{i});
    return text.items;
}

const retired_files = [_]struct { path: []const u8, blocks: usize }{
    .{ .path = "src/platform/clock.zig", .blocks = 5 },
    .{ .path = "src/platform/files.zig", .blocks = 5 },
    .{ .path = "src/platform/net.zig", .blocks = 2 },
    .{ .path = "src/platform/timers.zig", .blocks = 14 },
};
const retired_key = "src-platform\tsrc/platform/clock.zig,src/platform/files.zig,src/platform/net.zig,src/platform/timers.zig\n";

/// floorRepo, the four files at the run's merge base (sha_m) with their
/// test blocks, and absent at the tip (sha_b) unless `at_tip` names one.
fn retiredRepo(ar: Allocator, g: *FakeGit, at_tip: ?usize) !void {
    try floorRepo(ar, g);
    for (retired_files, 0..) |f, i| {
        try g.put(ar, try std.fmt.allocPrint(ar, "show {s}:{s}", .{ sha_m, f.path }), try zigWithTests(ar, f.blocks));
        if (at_tip != null and at_tip.? == i) try g.put(ar, try std.fmt.allocPrint(ar, "show {s}:{s}", .{ sha_b, f.path }), try zigWithTests(ar, f.blocks));
    }
}

fn retiredEvidence(ar: Allocator, comptime body: []const u8, extra: []const u8) !Evidence {
    var ev = try randomEvidence(ar, body);
    var bad: std.ArrayList([]const u8) = .empty;
    ev.rulings = try parseRulings(ar, try std.fmt.allocPrint(ar, "{s}{s}", .{ rulings_text, extra }), &bad);
    ev.bad_rulings = bad.items;
    ev.floor = try floorFiles(ar, sha_m, retired_reference_body);
    return ev;
}

test "a `floor-retired` ruling: the suite and the files, repo-relative" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var bad: std.ArrayList([]const u8) = .empty;
    const rs = try parseRulings(ar, "x-1\tfloor-retired\t" ++ retired_key ++ "x-2\tfloor-retired\tsrc-platform\nx-3\tfloor-retired\tsrc-platform\t\nx-4\tfloor-retired\tsrc-platform\t/abs/a.zig\nx-5\tfloor-retired\tsrc-platform\t../a.zig\nx-6\tfloor-retired\tsrc-platform\ta.zig,\nx-7\tfloor-retired\ttwo words\ta.zig\nx-8\tfloor-retired\tsrc-platform\ta.zig\tb.zig\n", &bad);
    try testing.expectEqual(@as(usize, 1), rs.len);
    try testing.expectEqual(@as(usize, 7), bad.items.len);
    try testing.expect(mem.indexOf(u8, bad.items[0], "rulings.txt:2: floor-retired wants") != null);
    const k = (try FloorRetired.parse(ar, rs[0].key)).?;
    try testing.expectEqualStrings("src-platform", k.suite);
    try testing.expectEqual(@as(usize, 4), k.files.len);
    try testing.expectEqualStrings("src/platform/timers.zig", k.files[3]);
}

test "the per-suite floor: tests that left with files the branch deleted stand by main's `floor-retired` ruling (mgfix2; rename3's case)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n" };
    const held = held_text ++ "- 1:00 PM ET main: [ruling lane1-21] floor-retired: the branch deletes four src/platform files with their 26 test blocks\n";
    const retired = "lane1-21\tfloor-retired\t" ++ retired_key;

    // The reference ran 39 tests of src-platform, this run 13: without the
    // ruling no kind covers it, and the floor refuses.
    {
        var g: FakeGit = .{};
        try retiredRepo(ar, &g, null);
        const r0 = try check(ar, g.git(), opts, try retiredEvidence(ar, retiredRunBody("13"), ""), held, policy);
        try testing.expect(reportHas(&r0, "MISSING zig build test on linux", "per-suite floor: src-platform ran 13 tests, the reference 39"));

        // With it: 5 + 5 + 2 + 14 = 26 test blocks leave the reference (39 -> 13).
        const r1 = try check(ar, g.git(), opts, try retiredEvidence(ar, retiredRunBody("13"), retired), held, policy);
        for (r1.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
        try testing.expectEqual(@as(u32, 0), r1.problems);
        try testing.expect(reportHas(&r1, "OK   per-suite floor", "src-platform retired 26 test blocks of 4 files by [ruling lane1-21]"));
        try testing.expect(reportHas(&r1, "OK   per-suite floor", "src/platform/timers.zig"));
        try testing.expect(reportHas(&r1, "OK   per-suite floor", "the reference ran 39 tests, 13 after"));

        // The lane's own id moves nothing.
        const r2 = try check(ar, g.git(), opts, try retiredEvidence(ar, retiredRunBody("13"), "lane1-22\tfloor-retired\t" ++ retired_key), held, policy);
        try testing.expect(reportHas(&r2, "MISSING zig build test on linux", "src-platform ran 13 tests, the reference 39"));

        // Then the usual slack: 13 - 3 passes, 9 does not.
        const r3 = try check(ar, g.git(), opts, try retiredEvidence(ar, retiredRunBody("10"), retired), held, policy);
        try testing.expectEqual(@as(u32, 0), r3.problems);
        const r4 = try check(ar, g.git(), opts, try retiredEvidence(ar, retiredRunBody("9"), retired), held, policy);
        try testing.expect(reportHas(&r4, "MISSING zig build test on linux", "src-platform ran 9 tests"));
        try testing.expect(reportHas(&r4, "MISSING zig build test on linux", "13 after [ruling lane1-21] retired 26"));
    }
    // A file still at the tip is no retired file.
    {
        var g: FakeGit = .{};
        try retiredRepo(ar, &g, 2);
        const r = try check(ar, g.git(), opts, try retiredEvidence(ar, retiredRunBody("13"), retired), held, policy);
        try testing.expect(reportHas(&r, "MISSING zig build test on linux", "src/platform/net.zig is still present at the tip"));
    }
    // A file the merge base never had, and a file with no test block.
    {
        var g: FakeGit = .{};
        try retiredRepo(ar, &g, null);
        try g.put(ar, "show " ++ sha_m ++ ":src/platform/files.zig", "const x = 1;\n");
        const r = try check(ar, g.git(), opts, try retiredEvidence(ar, retiredRunBody("13"), retired), held, policy);
        try testing.expect(reportHas(&r, "MISSING zig build test on linux", "src/platform/files.zig has no test block at the merge base"));
        var g2: FakeGit = .{};
        try retiredRepo(ar, &g2, null);
        _ = g2.answers.remove("show " ++ sha_m ++ ":src/platform/clock.zig");
        const r2 = try check(ar, g2.git(), opts, try retiredEvidence(ar, retiredRunBody("13"), retired), held, policy);
        try testing.expect(reportHas(&r2, "MISSING zig build test on linux", "src/platform/clock.zig does not exist at the merge base"));
    }
    // A suite the reference did not run, and more blocks than the reference ran.
    {
        var g: FakeGit = .{};
        try retiredRepo(ar, &g, null);
        const r = try check(ar, g.git(), opts, try retiredEvidence(ar, retiredRunBody("13"), "lane1-21\tfloor-retired\tsrc-nowhere\tsrc/platform/net.zig\n"), held, policy);
        try testing.expect(reportHas(&r, "MISSING zig build test on linux", "src-nowhere"));
        try g.put(ar, "show " ++ sha_m ++ ":src/platform/net.zig", try zigWithTests(ar, 60));
        const r2 = try check(ar, g.git(), opts, try retiredEvidence(ar, retiredRunBody("13"), "lane1-21\tfloor-retired\tsrc-platform\tsrc/platform/net.zig\n"), held, policy);
        try testing.expect(reportHas(&r2, "MISSING zig build test on linux", "more test blocks (60) than the reference ran (39)"));
    }
}

// Lane mgfix2, fix 2: Markdown under src/ that no build step reads is docs.
// cdp2a (2026-12-16) added prose to src/devtools/README.md after its gates;
// merge_gate counted the file as a lane file and voided every gate, and main
// needed two evidence-stands lines ([ruling cdp2a-7]).

test "embedFileTargets: each @embedFile path resolved against the file's directory, comments skipped" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const text =
        \\const a = @embedFile("README.md");
        \\const b = @embedFile("../docs/NOTES.md");
        \\    // const c = @embedFile("old.md");
        \\const d = @embedFile("sub/x.md") ++ @embedFile("./y.md");
        \\
    ;
    const got = try embedFileTargets(ar, "src/devtools/panel.zig", text);
    try testing.expectEqual(@as(usize, 4), got.len);
    try testing.expectEqualStrings("src/devtools/README.md", got[0]);
    try testing.expectEqualStrings("src/docs/NOTES.md", got[1]);
    try testing.expectEqualStrings("src/devtools/sub/x.md", got[2]);
    try testing.expectEqualStrings("src/devtools/y.md", got[3]);
    // A file at the repository's root, and a path that climbs out of it.
    const root = try embedFileTargets(ar, "build.zig", "const a = @embedFile(\"x.md\");\nconst b = @embedFile(\"../../out.md\");\n");
    try testing.expectEqual(@as(usize, 1), root.len);
    try testing.expectEqualStrings("x.md", root[0]);
}

test "the check: Markdown under src/ is docs unless a .zig file embeds it or build.zig names it (mgfix2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const readme = "src/devtools/README.md";
    const Case = enum { unread, embedded, in_build, embedded_at_evidence_only };
    for ([_]Case{ .unread, .embedded, .in_build, .embedded_at_evidence_only }) |case| {
        var g: FakeGit = .{};
        try fakeRepo(ar, &g);
        // The lane changed the README after its gates (the tip adds it to the
        // lane's own diff, and to the diff between the evidence and the tip).
        try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_b, "src/dom/a.zig\x00tests/dom/a_test.zig\x00docs/lessons/l.md\x00" ++ readme ++ "\x00");
        try g.put(ar, "diff --name-only --no-renames -z --diff-filter=AMR " ++ sha_n ++ " " ++ sha_b, "src/dom/a.zig\x00tests/dom/a_test.zig\x00docs/lessons/l.md\x00" ++ readme ++ "\x00");
        try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "src/css/m.zig\x00docs/lessons/l.md\x00" ++ readme ++ "\x00");
        for ([_][]const u8{ sha_a, sha_b }) |t| try g.put(ar, try std.fmt.allocPrint(ar, "show {s}:build.zig", .{t}), if (case == .in_build) "const docs = \"src/devtools/README.md\";\n" else "const std = @import(\"std\");\n");
        const embed = "const t = @embedFile(\"README.md\");\n";
        if (case == .embedded or case == .embedded_at_evidence_only) {
            try g.put(ar, "grep -l --no-color -F -e @embedFile " ++ sha_a ++ " -- *.zig", sha_a ++ ":src/devtools/panel.zig\n");
            try g.put(ar, "show " ++ sha_a ++ ":src/devtools/panel.zig", embed);
        }
        if (case == .embedded) {
            try g.put(ar, "grep -l --no-color -F -e @embedFile " ++ sha_b ++ " -- *.zig", sha_b ++ ":src/devtools/panel.zig\n");
            try g.put(ar, "show " ++ sha_b ++ ":src/devtools/panel.zig", embed);
        }
        const ev = try evidenceFor(ar, sha_a, &.{.{ .path = "rulings.txt", .text = rulings_text }});
        const r = try check(ar, g.git(), .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" }, ev, held_text, .{ .hot = "src/dom/**\twhy\n" });
        if (case == .unread) {
            for (r.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
            try testing.expectEqual(@as(u32, 0), r.problems);
            try testing.expect(reportHas(&r, "OK zig build test on linux", "2 docs, 0 test files, 0 gate data files and 1 files of main's"));
        } else {
            try testing.expect(reportHas(&r, "MISSING zig build test on linux", readme ++ " (a file the lane changes"));
            try testing.expect(reportHas(&r, "MISSING release smoke on macos", readme ++ " (a file the lane changes"));
        }
    }
}

// [ruling mgfix2-1]: tests main deleted with their files. rename3 deleted
// tests/platform/platform_backend_test.zig, and every lane after it ran
// tests-platform 295 tests against a reference of 327.

fn mainGoneBody(comptime suite: []const u8, comptime platform: []const u8) []const u8 {
    return "test_launcher: tests-dom: seed 0x9, batch 10: PASS 984 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s\n" ++
        "test_launcher: " ++ suite ++ ": seed 0x9, batch 10: PASS " ++ platform ++ " SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s\n" ++
        "global state: 219 variables, none above the baseline (214).\n" ++
        "  by rule: H by type 151, process-wide 62, per-thread 6, unmarked 0, misplaced 0\n" ++
        "engine boundary: 0 references in 0 files, none above the baseline.\n" ++
        "Build Summary: 1056/1056 steps succeeded; 1279/1279 tests passed\n";
}

fn mainGoneRunBody(comptime platform: []const u8) []const u8 {
    return mainGoneBody("tests-platform", platform);
}

const gone_file = "tests/platform/platform_backend_test.zig";
const gone_dir_listing = gone_file ++ "\x00tests/platform/keep_test.zig\x00tests/platform/helper.zig\x00tests/platform/notes.md\x00";

/// floorRepo with the reference's tree (sha_m, which is also the run's
/// merge base here: the reference is read at it) holding the deleted file
/// with 32 test blocks. `at_base`, `at_run`, `at_tip` say where else it
/// exists. The reference is sha_o, older than the run's merge base sha_m.
fn mainGoneRepo(ar: Allocator, g: *FakeGit, at_base: bool, at_run: bool, at_tip: bool) !void {
    try floorRepo(ar, g);
    try g.put(ar, "ls-tree -r --name-only -z " ++ sha_o ++ " -- tests/platform/", gone_dir_listing);
    try g.put(ar, "show " ++ sha_o ++ ":" ++ gone_file, try zigWithTests(ar, 32));
    try g.put(ar, "show " ++ sha_o ++ ":tests/platform/keep_test.zig", try zigWithTests(ar, 3));
    try g.put(ar, "show " ++ sha_o ++ ":tests/platform/helper.zig", try zigWithTests(ar, 9));
    // keep_test.zig and helper.zig exist everywhere: never counted.
    for ([_][]const u8{ sha_m, sha_a, sha_b }) |t| {
        try g.put(ar, try std.fmt.allocPrint(ar, "show {s}:tests/platform/keep_test.zig", .{t}), try zigWithTests(ar, 3));
        try g.put(ar, try std.fmt.allocPrint(ar, "show {s}:tests/platform/helper.zig", .{t}), try zigWithTests(ar, 9));
    }
    const where = [_]struct { t: []const u8, here: bool }{ .{ .t = sha_m, .here = at_base }, .{ .t = sha_a, .here = at_run }, .{ .t = sha_b, .here = at_tip } };
    for (where) |w| if (w.here) try g.put(ar, try std.fmt.allocPrint(ar, "show {s}:{s}", .{ w.t, gone_file }), try zigWithTests(ar, 32));
}

fn mainGoneEvidence(ar: Allocator, comptime body: []const u8, extra: []const u8) !Evidence {
    return mainGoneEvidenceFor(ar, body, extra, mainGoneBody("tests-platform", "327"));
}

fn mainGoneEvidenceFor(ar: Allocator, comptime body: []const u8, extra: []const u8, comptime reference: []const u8) !Evidence {
    var ev = try randomEvidence(ar, body);
    var bad: std.ArrayList([]const u8) = .empty;
    ev.rulings = try parseRulings(ar, try std.fmt.allocPrint(ar, "{s}{s}", .{ rulings_text, extra }), &bad);
    ev.bad_rulings = bad.items;
    ev.floor = try floorFiles(ar, sha_o, reference);
    return ev;
}

test "suiteDir: tests-<dir> and src-<x> name their directories; other suites name none" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const t = suiteDir(ar, "tests-platform").?;
    try testing.expectEqualStrings("tests/platform/", t.prefix);
    try testing.expect(t.only_test_files);
    const s = suiteDir(ar, "src-platform").?;
    try testing.expectEqualStrings("src/platform/", s.prefix);
    try testing.expect(!s.only_test_files);
    try testing.expect(suiteDir(ar, "tests-") == null);
    try testing.expect(suiteDir(ar, "wpt_runner-url") == null);
    try testing.expect(suiteDir(ar, "tools-merge_gate") == null);
    try testing.expect(suiteDir(ar, "tests") == null);
}

test "the per-suite floor: tests of a file main deleted lower the reference without a ruling; a branch's deletion, or a file at the merge base, does not ([ruling mgfix2-1])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n" };

    // rename3's case: 327 in the reference, 295 here, platform_backend_test.zig
    // (32 test blocks) at the reference's tree and at none of the three others.
    {
        var g: FakeGit = .{};
        try mainGoneRepo(ar, &g, false, false, false);
        const r = try check(ar, g.git(), opts, try mainGoneEvidence(ar, mainGoneRunBody("295"), ""), held_text, policy);
        for (r.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
        try testing.expectEqual(@as(u32, 0), r.problems);
        try testing.expect(reportHas(&r, "OK   per-suite floor", "tests-platform lost 32 test blocks of 1 files main deleted (" ++ gone_file));
        // The usual slack still applies to what is left: 295 holds 5% (14) slack, so 281 passes and 280 does not.
        const r2 = try check(ar, g.git(), opts, try mainGoneEvidence(ar, mainGoneRunBody("281"), ""), held_text, policy);
        try testing.expectEqual(@as(u32, 0), r2.problems);
        const r3 = try check(ar, g.git(), opts, try mainGoneEvidence(ar, mainGoneRunBody("280"), ""), held_text, policy);
        try testing.expect(reportHas(&r3, "MISSING zig build test on linux", "tests-platform ran 280 tests, the reference 327"));
        try testing.expect(reportHas(&r3, "MISSING zig build test on linux", "295 after main's deletion of 32 test blocks"));
    }
    // The branch deleted it: the file exists at the merge base, so it is not
    // main's to retire, and without `floor-retired` the floor refuses.
    {
        var g: FakeGit = .{};
        try mainGoneRepo(ar, &g, true, false, false);
        const r = try check(ar, g.git(), opts, try mainGoneEvidence(ar, mainGoneRunBody("295"), ""), held_text, policy);
        try testing.expect(reportHas(&r, "MISSING zig build test on linux", "tests-platform ran 295 tests, the reference 327"));
        try testing.expect(!reportHas(&r, "OK   per-suite floor", "main deleted"));
    }
    // Present at the run's tree or at the tip: a file the build still has.
    for ([_][2]bool{ .{ true, false }, .{ false, true } }) |at| {
        var g: FakeGit = .{};
        try mainGoneRepo(ar, &g, false, at[0], at[1]);
        const r = try check(ar, g.git(), opts, try mainGoneEvidence(ar, mainGoneRunBody("295"), ""), held_text, policy);
        try testing.expect(reportHas(&r, "MISSING zig build test on linux", "tests-platform ran 295 tests, the reference 327"));
    }
    // A suite whose files cannot be derived from its name: the floor holds,
    // and the line says so.
    {
        var g: FakeGit = .{};
        try mainGoneRepo(ar, &g, false, false, false);
        const ev = try mainGoneEvidenceFor(ar, mainGoneBody("wpt_runner-platform", "295"), "", mainGoneBody("wpt_runner-platform", "327"));
        const r = try check(ar, g.git(), opts, ev, held_text, policy);
        try testing.expect(reportHas(&r, "MISSING zig build test on linux", "cannot be derived from its name"));
    }
    // A file deleted by both: a floor-retired ruling for the branch's file and main's.
    {
        var g: FakeGit = .{};
        try mainGoneRepo(ar, &g, false, false, false);
        try g.put(ar, "show " ++ sha_m ++ ":tests/platform/branch_gone_test.zig", try zigWithTests(ar, 10));
        const held = held_text ++ "- 1:00 PM ET main: [ruling lane1-31] floor-retired: the branch deletes tests/platform/branch_gone_test.zig\n";
        const r = try check(ar, g.git(), opts, try mainGoneEvidence(ar, mainGoneRunBody("285"), "lane1-31\tfloor-retired\ttests-platform\ttests/platform/branch_gone_test.zig\n"), held, policy);
        for (r.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
        try testing.expectEqual(@as(u32, 0), r.problems);
        try testing.expect(reportHas(&r, "OK   per-suite floor", "and main deleted 32 test blocks of " ++ gone_file));
    }
}

/// remoteLog with the job's own stamp: crane-remote's job id starts with the
/// UTC time the job was placed (`job 20261212T140221-97823-359`).
fn remoteLogAt(comptime stamp: []const u8, comptime tree: []const u8, comptime os: []const u8, comptime command: []const u8, comptime body: []const u8, comptime exit: []const u8) []const u8 {
    return "crane-remote: mgfix1-l placed on server2 (build slot 1; waited 1s)\n" ++
        "crane-remote: " ++ tree ++ "\n" ++
        "crane-remote: host server2 os " ++ os ++ " mirror mgfix1-l job " ++ stamp ++ "-1-1 at 9:02 AM ET 2026-12-01\n" ++
        "crane-remote: command: " ++ command ++ "\n" ++ body ++
        (if (exit.len > 0) "crane-remote: exit " ++ exit ++ " at 9:30 AM ET 2026-12-01\n" else "");
}

const gate_cmd = "zig build test -Dlaunch-seed=random --summary line && zig build test-browser --summary line && zig build wpt-runner --summary line && zig build test-verify -Dverify-files=tests/dom/a_test.zig --summary line && zig build test-verify -Dverify-files=tests/dom/a_test.zig -Dsanitize-thread --summary line";
const gate_rest = "Build Summary: 97/97 steps succeeded\nBuild Summary: 9/9 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 21 processes\nBuild Summary: 60/60 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 1 processes\nBuild Summary: 62/62 steps succeeded\n";
const gate_failed = "error: 'dom.a_test.test.x' failed:\ntest_launcher: tests-dom: seed 0x1, batch 10: PASS 983 SKIP 0 FAIL 1 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1.0 s\nBuild Summary: 1055/1056 steps succeeded (1 failed); 15310/15345 tests passed (34 skipped, 1 failed)\n";

/// The lane's evidence at sha_a with `logs` in place of its two gate logs.
fn gateEvidence(ar: Allocator, logs: []const EvidenceFile) !Evidence {
    var all: std.ArrayList(EvidenceFile) = .empty;
    for (try evidenceFiles(ar, sha_a)) |f| {
        if (mem.startsWith(u8, f.path, "gate-")) continue;
        try all.append(ar, f);
    }
    try all.appendSlice(ar, logs);
    try all.append(ar, .{ .path = "rulings.txt", .text = rulings_text });
    return readEvidence(ar, all.items);
}

test "the gate log: a red run is never the gate, and the newest gate-shaped run whose tree stands decides (mgfix1)" {
    // sweep414, 2026-12-12: merge_gate gave red-414-linux-d78d90d42.log - a
    // narrowed `zig build test` kept as the red's evidence, failing as it
    // should - as the Linux test gate's reason, and so hid the real gate
    // log's refusal (the deleted suite's floor).
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try floorRepo(ar, &g);
    try addOlderLaneTree(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n" };
    const t = "tree " ++ sha_a ++ " clean";
    const red: EvidenceFile = .{ .path = "red-x-linux.log", .text = remoteLogAt("20261201T090200", "tree " ++ sha_w ++ " clean", "linux", "zig build test -j2 -Dspec=dom -Dtest-filter='x_*' -Dlaunch-seed=random --summary line", "error: 'x_test.test.a red' failed:\nBuild Summary: 532/534 steps succeeded (1 failed); 103/107 tests passed (2 skipped, 2 failed)\n", "1") };
    const mac: EvidenceFile = .{ .path = "gate-mac.log", .text = remoteLogAt("20261201T100000", t, "macos", gate_cmd, test_body ++ gate_rest, "0") };
    const linux: EvidenceFile = .{ .path = "gate-linux.log", .text = remoteLogAt("20261201T093000", t, "linux", gate_cmd, test_body ++ gate_rest, "0") };

    // The gate refused by the floor, the red first in the folder: the
    // refusal names the gate log, never the red.
    var ev = try gateEvidence(ar, &.{ red, mac, linux });
    ev.floor = try floorFiles(ar, sha_m, floor_body);
    const r1 = try check(ar, g.git(), opts, ev, held_text, policy);
    try testing.expect(reportHas(&r1, "MISSING zig build test on linux", "gate-linux.log: per-suite floor: suite tests-css did not run"));
    try testing.expect(!reportHas(&r1, "MISSING zig build test on linux", "red-x-linux.log"));

    // No floor: the gate passes, the red beside it.
    const r2 = try check(ar, g.git(), opts, try gateEvidence(ar, &.{ red, mac, linux }), held_text, policy);
    for (r2.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r2.problems);

    // An older passing run does not hide a newer failure: the newest decides.
    const newer_failed: EvidenceFile = .{ .path = "gate-linux-2.log", .text = remoteLogAt("20261201T110000", t, "linux", gate_cmd, gate_failed, "1") };
    const r3 = try check(ar, g.git(), opts, try gateEvidence(ar, &.{ mac, linux, newer_failed }), held_text, policy);
    try testing.expect(reportHas(&r3, "MISSING zig build test on linux", "gate-linux-2.log: the job exited 1"));
    try testing.expect(reportHas(&r3, "MISSING zig build test on linux", "the newest decides"));

    // A newer passing run after an older failure: the newer decides, and passes.
    const older_failed: EvidenceFile = .{ .path = "gate-linux-0.log", .text = remoteLogAt("20261201T080000", t, "linux", gate_cmd, gate_failed, "1") };
    const r4 = try check(ar, g.git(), opts, try gateEvidence(ar, &.{ mac, older_failed, linux }), held_text, policy);
    for (r4.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r4.problems);

    // Newer runs that are no gate of their kind do not displace one: a
    // narrowed test run at the tip, a console built for a cost pair that
    // never runs the smoke page.
    const narrowed: EvidenceFile = .{ .path = "probe-linux.log", .text = remoteLogAt("20261201T120000", t, "linux", "zig build test -j2 -Dtest-filter='x_*' -Dlaunch-seed=random --summary line", "Build Summary: 5/5 steps succeeded; 3/3 tests passed\n", "0") };
    const freeze: EvidenceFile = .{ .path = "console-freeze.log", .text = remoteLogAt("20261201T120000", t, "macos", "zig build crane-release -j2 -Dcpu=apple_m1 --summary line", "Build Summary: 5/5 steps succeeded\n", "0") };
    const r5 = try check(ar, g.git(), opts, try gateEvidence(ar, &.{ mac, linux, narrowed, freeze }), held_text, policy);
    for (r5.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
    try testing.expectEqual(@as(u32, 0), r5.problems);
    try testing.expect(reportHas(&r5, "OK zig build test on linux", "gate-linux.log"));
    try testing.expect(reportHas(&r5, "OK release smoke on macos", "smoke.log"));
}

// ---------------------------------------------------------------------------
// Lane gate2: ThreadSanitizer verify on macOS only for a macOS-specific diff
// (the user's decision of 2026-12-14 2:23 PM ET, "4 yes"; [ruling gate2-1]).

const macos_list_text = "# The macOS list (a test's).\n" ++
    "src/platform/adapters/darwin/**\tthe macOS platform adapter\n" ++
    "src/platform/memory.zig\tmach task_info, the darwin malloc_logger\n" ++
    "@isDarwin\tan OS branch\n" ++
    "@os.tag\tan OS branch\n";

test "the macOS list: path patterns and tokens; a line that is neither is refused (lane gate2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var problem: cost_rows.Problem = .{};
    const list = try parseMacosList(ar, macos_list_text, &problem);
    try testing.expectEqual(@as(usize, 2), list.patterns.len);
    try testing.expectEqual(@as(usize, 2), list.tokens.len);
    try testing.expectEqualStrings("src/platform/adapters/darwin/**", list.patterns[0].text);
    try testing.expectEqualStrings("the macOS platform adapter", list.patterns[0].why);
    try testing.expectEqualStrings("isDarwin", list.tokens[0].text);
    try testing.expectEqualStrings("os.tag", list.tokens[1].text);
    try testing.expectEqual(@as(usize, 5), list.tokens[1].line_no);
    try testing.expectError(error.BadLine, parseMacosList(ar, "src/a.zig\twhy\n@\tan empty token\n", &problem));
    try testing.expectEqual(@as(usize, 2), problem.line_no);
    try testing.expectError(error.BadLine, parseMacosList(ar, "\twhy\n", &problem));
    try testing.expectEqual(@as(usize, 1), problem.line_no);
}

test "the macOS list's token rule: an added or removed code line of a source file that names a token; never a comment, a doc, a WPT file or a header line (lane gate2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var problem: cost_rows.Problem = .{};
    const list = try parseMacosList(ar, macos_list_text, &problem);
    try testing.expect(tokenRuleReads("src/platform/kit/posix/root.zig"));
    try testing.expect(tokenRuleReads("src/runtime/engines/v8/v8_wrapper.cpp"));
    try testing.expect(tokenRuleReads("tools/crash_handler.zig"));
    try testing.expect(tokenRuleReads("tests/v8/worker_thread_state_test.zig"));
    try testing.expect(!tokenRuleReads("tests/wpt/crane/a.zig"));
    try testing.expect(!tokenRuleReads("docs/lessons/a.md"));
    try testing.expect(!tokenRuleReads("tools/merge_gate_macos_paths.txt"));
    // Same directory as root.zig, and no token in its code: nothing (a
    // comment naming one does not count).
    const quiet = "diff --git a/src/platform/kit/posix/meminfo.zig b/src/platform/kit/posix/meminfo.zig\n" ++
        "index 1111111..2222222 100644\n" ++
        "--- a/src/platform/kit/posix/meminfo.zig\n" ++
        "+++ b/src/platform/kit/posix/meminfo.zig\n" ++
        "@@ -10 +10 @@ fn read() void {\n" ++
        "-    const x = 1; // not on os.tag\n" ++
        "+    const x = 2; // nor isDarwin\n" ++
        "diff --git a/docs/notes.md b/docs/notes.md\n" ++
        "--- a/docs/notes.md\n" ++
        "+++ b/docs/notes.md\n" ++
        "@@ -1 +1 @@\n" ++
        "+isDarwin in a document\n" ++
        "diff --git a/tests/wpt/crane/x.zig b/tests/wpt/crane/x.zig\n" ++
        "--- a/tests/wpt/crane/x.zig\n" ++
        "+++ b/tests/wpt/crane/x.zig\n" ++
        "@@ -1 +1 @@\n" ++
        "+const y = builtin.os.tag;\n";
    try testing.expect(tokenInDiff(list, quiet) == null);
    // A removed branch counts as much as an added one.
    const removed = quiet ++ "diff --git a/src/hr_time/clock.zig b/src/hr_time/clock.zig\n" ++
        "--- a/src/hr_time/clock.zig\n" ++
        "+++ b/src/hr_time/clock.zig\n" ++
        "@@ -122,3 +121,0 @@\n" ++
        "-    switch (builtin.os.tag) {\n";
    const hit = tokenInDiff(list, removed).?;
    try testing.expectEqualStrings("src/hr_time/clock.zig", hit.path);
    try testing.expectEqualStrings("os.tag", hit.entry.text);
    try testing.expectEqualStrings("-    switch (builtin.os.tag) {", hit.line);
    // A deleted file: its path is the `---` line's.
    const deleted = "diff --git a/src/platform/x.zig b/src/platform/x.zig\n" ++
        "deleted file mode 100644\n" ++
        "--- a/src/platform/x.zig\n" ++
        "+++ /dev/null\n" ++
        "@@ -1 +0,0 @@\n" ++
        "-const d = builtin.target.isDarwin();\n";
    const del = tokenInDiff(list, deleted).?;
    try testing.expectEqualStrings("src/platform/x.zig", del.path);
    try testing.expectEqualStrings("isDarwin", del.entry.text);
    // A removed line that reads like a header stays a line of its file.
    const lookalike = "diff --git a/docs/a.md b/docs/a.md\n" ++
        "--- a/docs/a.md\n" ++
        "+++ b/docs/a.md\n" ++
        "@@ -1,2 +0,0 @@\n" ++
        "--- a/src/z.zig\n" ++
        "-isDarwin\n";
    try testing.expect(tokenInDiff(list, lookalike) == null);
}

/// git's -U0 diff of the fake lane (fakeRepo: merge base sha_n, tip sha_b).
const gate2_diff_key = "diff -U0 --no-color --no-ext-diff --no-renames --src-prefix=a/ --dst-prefix=b/ " ++ sha_n ++ " " ++ sha_b;
const gate2_neutral_diff = "diff --git a/src/dom/a.zig b/src/dom/a.zig\n--- a/src/dom/a.zig\n+++ b/src/dom/a.zig\n@@ -1 +1 @@\n-const a = 1;\n+const a = 2;\n";
const gate2_branch_diff = "diff --git a/src/dom/a.zig b/src/dom/a.zig\n--- a/src/dom/a.zig\n+++ b/src/dom/a.zig\n@@ -1 +1,2 @@\n-const a = 1;\n+const a = 2;\n+const native = builtin.os.tag == .macos;\n";

/// A native gate that runs test-verify plain only, at `tree` on `os`.
fn plainVerifyGate(comptime tree: []const u8, comptime os: []const u8, comptime files: []const u8) []const u8 {
    return remoteLog("tree " ++ tree ++ " clean", os, "zig build test -Dlaunch-seed=random --summary line && zig build test-browser --summary line && zig build wpt-runner --summary line && zig build test-verify -Dverify-files=" ++ files ++ " --summary line", test_body ++ "Build Summary: 97/97 steps succeeded\nBuild Summary: 9/9 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 21 processes\nBuild Summary: 60/60 steps succeeded\n", "0");
}

/// `files` without the one at `path`, and with `text` there when not null.
fn withFile(ar: Allocator, files: []const EvidenceFile, path: []const u8, text: ?[]const u8) ![]const EvidenceFile {
    var out: std.ArrayList(EvidenceFile) = .empty;
    for (files) |f| if (!mem.eql(u8, f.path, path)) try out.append(ar, f);
    if (text) |t| try out.append(ar, .{ .path = path, .text = t });
    return out.items;
}

fn reportPrint(r: *const Report) void {
    for (r.lines.items) |l| if (mem.startsWith(u8, l, "MISSING") or mem.startsWith(u8, l, "REFUSED")) std.debug.print("{s}\n", .{l});
}

test "the check: TSan verify on macOS only when the diff touches the macOS list, else Linux's TSan run satisfies it (the user, 2026-12-14; lane gate2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    // The evidence at the lane's last tree before a docs commit and main's
    // merge (fakeRepo): it stands for the tip.
    var files = try evidenceFiles(ar, sha_a);
    files = try withFile(ar, files, "gate-mac.log", plainVerifyGate(sha_a, "macos", "tests/dom/a_test.zig"));
    files = try withFile(ar, files, "rulings.txt", rulings_text);
    const listed: CostPolicy = .{ .hot = "src/dom/**\twhy\n", .macos = macos_list_text };

    // No path on the list, no token in a changed line: macOS runs verify
    // plain only, Linux both.
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, gate2_diff_key, gate2_neutral_diff);
    const r1 = try check(ar, g.git(), opts, try readEvidence(ar, files), held_text, listed);
    reportPrint(&r1);
    try testing.expectEqual(@as(u32, 0), r1.problems);
    try testing.expect(reportHas(&r1, "NOTE verify: TSan on macOS not required", "tools/merge_gate_macos_paths.txt"));
    try testing.expect(reportHas(&r1, "OK test-verify (-Dsanitize-thread) on linux", "gate-linux.log"));
    try testing.expect(reportHas(&r1, "OK test-verify (plain) on macos", "gate-mac.log"));
    try testing.expect(!reportHas(&r1, "", "test-verify (-Dsanitize-thread) on macos"));

    // Linux's TSan run is still required.
    const no_linux_tsan = try withFile(ar, files, "gate-linux.log", plainVerifyGate(sha_a, "linux", "tests/dom/a_test.zig"));
    const r2 = try check(ar, g.git(), opts, try readEvidence(ar, no_linux_tsan), held_text, listed);
    try testing.expect(reportHas(&r2, "MISSING test-verify (-Dsanitize-thread) on linux", "no log of it"));
    try testing.expectEqual(@as(u32, 1), r2.problems);

    // No list at the merge base: both OSes, as before the decision.
    const r3 = try check(ar, g.git(), opts, try readEvidence(ar, files), held_text, .{ .hot = "src/dom/**\twhy\n" });
    try testing.expect(reportHas(&r3, "NOTE verify: TSan on macOS required", "tools/merge_gate_macos_paths.txt is not at the merge base"));
    try testing.expect(reportHas(&r3, "MISSING test-verify (-Dsanitize-thread) on macos", "no log of it"));
    try testing.expectEqual(@as(u32, 1), r3.problems);

    // A path on the list: the branch also changes the macOS adapter.
    var g4: FakeGit = .{};
    try fakeRepo(ar, &g4);
    const adapter = "src/dom/a.zig\x00tests/dom/a_test.zig\x00docs/lessons/l.md\x00src/platform/adapters/darwin/fonts.zig\x00";
    try g4.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_b, adapter);
    try g4.put(ar, "diff --name-only --no-renames -z --diff-filter=AMR " ++ sha_n ++ " " ++ sha_b, adapter);
    try g4.put(ar, gate2_diff_key, gate2_neutral_diff);
    const r4 = try check(ar, g4.git(), opts, try readEvidence(ar, files), held_text, listed);
    try testing.expect(reportHas(&r4, "NOTE verify: TSan on macOS required", "src/platform/adapters/darwin/fonts.zig (src/platform/adapters/darwin/**: the macOS platform adapter)"));
    try testing.expect(reportHas(&r4, "MISSING test-verify (-Dsanitize-thread) on macos", "no log of it"));

    // A token in a changed line of a file the list does not name: an OS
    // branch added where there was none.
    var g5: FakeGit = .{};
    try fakeRepo(ar, &g5);
    try g5.put(ar, gate2_diff_key, gate2_branch_diff);
    const r5 = try check(ar, g5.git(), opts, try readEvidence(ar, files), held_text, listed);
    try testing.expect(reportHas(&r5, "NOTE verify: TSan on macOS required", "src/dom/a.zig names os.tag (an OS branch): +const native = builtin.os.tag == .macos;"));
    try testing.expect(reportHas(&r5, "MISSING test-verify (-Dsanitize-thread) on macos", "no log of it"));

    // The diff cannot be read: required (the safe answer).
    var g6: FakeGit = .{};
    try fakeRepo(ar, &g6);
    const r6 = try check(ar, g6.git(), opts, try readEvidence(ar, files), held_text, listed);
    try testing.expect(reportHas(&r6, "NOTE verify: TSan on macOS required", "the branch's diff cannot be read"));

    // A list that does not read is refused, and macOS TSan is required.
    const r7 = try check(ar, g.git(), opts, try readEvidence(ar, files), held_text, .{ .hot = "src/dom/**\twhy\n", .macos = "@\twhy\n" });
    try testing.expect(reportHas(&r7, "REFUSED verify: the macOS list at the merge base does not read", "tools/merge_gate_macos_paths.txt:1"));
    try testing.expect(reportHas(&r7, "MISSING test-verify (-Dsanitize-thread) on macos", "no log of it"));
}

test "--verify-plan: the files test-verify must name, and whether macOS needs its ThreadSanitizer run (lane gate2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, gate2_diff_key, gate2_neutral_diff);
    var out: Io.Writer.Allocating = .init(ar);
    try writeVerifyPlan(ar, &out.writer, g.git(), sha_b, "main", .{ .macos = macos_list_text });
    const plan = out.written();
    try testing.expect(mem.indexOf(u8, plan, "verify plan: tip bbbbbbbbbb, merge base 2222222222 with main: 3 paths changed\n") != null);
    try testing.expect(mem.indexOf(u8, plan, "test-verify (plain): linux and macos\n") != null);
    try testing.expect(mem.indexOf(u8, plan, "test-verify -Dsanitize-thread: linux; macos not required (the diff touches no macOS-specific code") != null);
    try testing.expect(mem.indexOf(u8, plan, "options: -Dverify-files=tests/dom/a_test.zig\n") != null);

    var g2: FakeGit = .{};
    try fakeRepo(ar, &g2);
    try g2.put(ar, gate2_diff_key, gate2_branch_diff);
    var out2: Io.Writer.Allocating = .init(ar);
    try writeVerifyPlan(ar, &out2.writer, g2.git(), sha_b, "main", .{ .macos = macos_list_text });
    try testing.expect(mem.indexOf(u8, out2.written(), "test-verify -Dsanitize-thread: linux and macos (macos required - src/dom/a.zig names os.tag") != null);

    // No test file changed: nothing to verify.
    var g3: FakeGit = .{};
    try fakeRepo(ar, &g3);
    try g3.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_b, "src/dom/a.zig\x00");
    try g3.put(ar, "diff --name-only --no-renames -z --diff-filter=AMR " ++ sha_n ++ " " ++ sha_b, "src/dom/a.zig\x00");
    var out3: Io.Writer.Allocating = .init(ar);
    try writeVerifyPlan(ar, &out3.writer, g3.git(), sha_b, "main", .{ .macos = macos_list_text });
    try testing.expect(mem.indexOf(u8, out3.written(), "verify: not required (the branch adds or changes no test file") != null);

    var why: []const u8 = "";
    try testing.expect(parseArgs(&.{"--verify-plan"}, &why) == null);
    try testing.expectEqualStrings("--verify-plan needs --tip", why);
    const o = parseArgs(&.{ "--verify-plan", "--tip=abc", "--macos-paths=x.txt" }, &why).?;
    try testing.expect(o.verify_plan);
    try testing.expectEqualStrings("x.txt", o.macos_paths.?);
}

test "the committed macOS list parses, and names the macOS adapter and the OS-branch tokens (lane gate2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var problem: cost_rows.Problem = .{};
    const list = try parseMacosList(ar, @embedFile("merge_gate_macos_paths.txt"), &problem);
    const adapter = for (list.patterns) |e| {
        if (mem.eql(u8, e.text, "src/platform/adapters/darwin/**")) break true;
    } else false;
    try testing.expect(adapter);
    for ([_][]const u8{ "isDarwin", "os.tag", "__APPLE__", "linkFramework" }) |want| {
        const has = for (list.tokens) |e| {
            if (mem.eql(u8, e.text, want)) break true;
        } else false;
        try testing.expect(has);
    }
    // Every line says why.
    for (list.patterns) |e| try testing.expect(e.why.len > 0);
    for (list.tokens) |e| try testing.expect(e.why.len > 0);
    // A file of the adapter needs macOS's run; the Mach-O file parsers do
    // not ([ruling gate2-1]).
    const hit = for (list.patterns) |e| {
        if (globMatch(e.text, "src/platform/adapters/darwin/fonts.zig")) break true;
    } else false;
    try testing.expect(hit);
    for ([_][]const u8{ "tools/release/linkage.zig", "tools/thread_local_size.zig", "src/platform/kit/posix/meminfo.zig", "src/fetch/internal/user_agent.zig" }) |p| {
        for (list.patterns) |e| try testing.expect(!globMatch(e.text, p));
    }
}

// ---------------------------------------------------------------------------
// Lane gate2: the merge train (the user's decision of 2026-12-14 2:23 PM ET,
// "1 yes"; [ruling gate2-1]).

const sha_c = "cccccccccccccccccccccccccccccccccccccccc";
const sha_t = "3333333333333333333333333333333333333333";
const train_paths = "docs/lessons/l.md\x00src/css/c.zig\x00src/dom/a.zig\x00tests/css/c_test.zig\x00tests/dom/a_test.zig\x00";

/// fakeRepo with a second lane and a train: lane2's tip sha_c (merge base
/// sha_n) changes src/css/c.zig and tests/css/c_test.zig; the train tree
/// sha_t is main (sha_n) with lane1's sha_b and lane2's sha_c merged.
fn trainRepo(ar: Allocator, g: *FakeGit) !void {
    try fakeRepo(ar, g);
    for ([_][]const u8{ sha_c, sha_t }) |s| {
        try g.put(ar, try std.fmt.allocPrint(ar, "rev-parse --verify --quiet {s}^{{commit}}", .{s}), s);
        try g.put(ar, try std.fmt.allocPrint(ar, "rev-parse --verify --quiet {s}^{{commit}}", .{s[0..10]}), s);
    }
    try g.put(ar, "merge-base " ++ sha_c ++ " main", sha_n);
    try g.put(ar, "merge-base " ++ sha_t ++ " main", sha_n);
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_c, "src/css/c.zig\x00tests/css/c_test.zig\x00");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_t, train_paths);
    try g.put(ar, "merge-base --is-ancestor " ++ sha_b ++ " " ++ sha_t, "");
    try g.put(ar, "merge-base --is-ancestor " ++ sha_c ++ " " ++ sha_t, "");
    try g.put(ar, "merge-base --is-ancestor main " ++ sha_t, "");
    try g.put(ar, "diff --name-only --no-renames -z main " ++ sha_t, train_paths);
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_b ++ " " ++ sha_t, "src/css/c.zig\x00tests/css/c_test.zig\x00");
    // A run at the train tree read as the lane's own evidence (no train
    // stands for it): what differs from the tip is lane2's.
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_t ++ " " ++ sha_b, "src/css/c.zig\x00tests/css/c_test.zig\x00");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_c ++ " " ++ sha_t, "docs/lessons/l.md\x00src/dom/a.zig\x00tests/dom/a_test.zig\x00");
    try g.put(ar, "show " ++ sha_c ++ ":tests/wpt_0_1_worklist.txt", "");
    try g.put(ar, gate2_diff_key, gate2_neutral_diff);
}

const train_text = "# A merge train (a test's)\ntrain " ++ sha_t ++ "\nmember lane1 " ++ sha_b ++ "\nmember lane2 " ++ sha_c ++ "\n";
const train_smoke = remoteLog("tree " ++ sha_t ++ " clean", "macos", smoke_cmd, smoke_body, "0");
const train_policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n", .macos = macos_list_text };
const train_opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };

/// lane1's evidence in a train: its own Linux gate, A/B and cost (at sha_a,
/// as evidenceFiles makes them), and the train's macOS gate with the
/// members' plain verify and the smoke at the train tree, `train` its
/// train.txt; `extra` replaces or adds files by path.
fn trainEvidence(ar: Allocator, train: []const u8, extra: []const EvidenceFile) !Evidence {
    var files = try evidenceFiles(ar, sha_a);
    files = try withFile(ar, files, "smoke.log", null);
    files = try withFile(ar, files, "gate-mac.log", null);
    files = try withFile(ar, files, "rulings.txt", rulings_text);
    files = try withFile(ar, files, "train-3333333333/train.txt", train);
    files = try withFile(ar, files, "train-3333333333/gate-mac.log", plainVerifyGate(sha_t, "macos", "tests/dom/a_test.zig,tests/css/c_test.zig"));
    files = try withFile(ar, files, "train-3333333333/smoke.log", train_smoke);
    for (extra) |e| files = try withFile(ar, files, e.path, e.text);
    return readEvidence(ar, files);
}

test "a train file: the train tree and its members, each a full commit; anything else is refused (lane gate2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    switch (try parseTrain(ar, train_text)) {
        .ok => |t| {
            try testing.expectEqualStrings(sha_t, t.tree);
            try testing.expectEqual(@as(usize, 2), t.members.len);
            try testing.expectEqualStrings("lane1", t.members[0].lane);
            try testing.expectEqualStrings(sha_b, t.members[0].tip);
            try testing.expectEqualStrings("lane2", t.members[1].lane);
            try testing.expectEqualStrings(sha_c, t.members[1].tip);
        },
        .bad => |why| {
            std.debug.print("{s}\n", .{why});
            return error.TestUnexpectedResult;
        },
    }
    const Bad = struct { text: []const u8, needle: []const u8 };
    for ([_]Bad{
        .{ .text = "train abc\nmember lane1 " ++ sha_b ++ "\n", .needle = "line 1: `train <tree>`" },
        .{ .text = "member lane1 " ++ sha_b ++ "\n", .needle = "no `train <tree>` line" },
        .{ .text = "train " ++ sha_t ++ "\n", .needle = "no `member <lane> <tip>` line" },
        .{ .text = "train " ++ sha_t ++ "\nmember lane1\n", .needle = "line 2: `member <lane> <tip>`" },
        .{ .text = "train " ++ sha_t ++ "\nmember lane1 " ++ sha_b[0..10] ++ "\n", .needle = "line 2: `member <lane> <tip>`" },
        .{ .text = "train " ++ sha_t ++ "\nwagon x\n", .needle = "line 2: neither" },
        .{ .text = "train " ++ sha_t ++ "\ntrain " ++ sha_t ++ "\nmember lane1 " ++ sha_b ++ "\n", .needle = "line 2: a second `train` line" },
        .{ .text = "train " ++ sha_t ++ "\nmember lane1 " ++ sha_b ++ "\nmember lane1 " ++ sha_c ++ "\n", .needle = "line 3: lane1 is a member twice" },
    }) |b| switch (try parseTrain(ar, b.text)) {
        .ok => return error.TestUnexpectedResult,
        .bad => |why| if (mem.indexOf(u8, why, b.needle) == null) {
            std.debug.print("{s}\n  wanted: {s}\n", .{ why, b.needle });
            return error.TestUnexpectedResult;
        },
    };
}

test "the check: a member's macOS native gate, its macOS plain verify and the smoke stand at its train's tree; its Linux gates, A/B and cost stay its own (the user, 2026-12-14; lane gate2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try trainRepo(ar, &g);
    const r = try check(ar, g.git(), train_opts, try trainEvidence(ar, train_text, &.{}), held_text, train_policy);
    reportPrint(&r);
    try testing.expectEqual(@as(u32, 0), r.problems);
    const how = "the train 3333333333 (members lane1 bbbbbbbbbb, lane2 cccccccccc): the tree that merges";
    try testing.expect(reportHas(&r, "OK zig build test on macos: train-3333333333/gate-mac.log", how));
    try testing.expect(reportHas(&r, "OK zig build test-browser on macos: train-3333333333/gate-mac.log", how));
    try testing.expect(reportHas(&r, "OK zig build wpt-runner on macos: train-3333333333/gate-mac.log", how));
    try testing.expect(reportHas(&r, "OK test-verify (plain) on macos: train-3333333333/gate-mac.log", how));
    try testing.expect(reportHas(&r, "OK release smoke on macos: train-3333333333/smoke.log", how));
    try testing.expect(reportHas(&r, "NOTE train 3333333333", "stands for lane1's macOS native gate, its macOS plain test-verify and the release smoke"));
    try testing.expect(reportHas(&r, "NOTE train 3333333333", "no A/B map at the merge base: WPT areas not compared"));
    try testing.expect(reportHas(&r, "OK zig build test on linux: gate-linux.log", ""));

    // A Linux gate at the train tree is the lane's own kind of evidence:
    // it never stands from a train.
    const linux_at_train = try trainEvidence(ar, train_text, &.{.{ .path = "gate-linux.log", .text = plainVerifyGate(sha_t, "linux", "tests/dom/a_test.zig,tests/css/c_test.zig") }});
    const r2 = try check(ar, g.git(), train_opts, linux_at_train, held_text, train_policy);
    try testing.expect(reportHas(&r2, "MISSING zig build test on linux", "at the train tree 3333333333: a train stands for a member's macOS native gate, macOS plain test-verify and release smoke only"));

    // The train's verify must name the member's own changed tests.
    const lane2_only = try trainEvidence(ar, train_text, &.{.{ .path = "train-3333333333/gate-mac.log", .text = plainVerifyGate(sha_t, "macos", "tests/css/c_test.zig") }});
    const r3 = try check(ar, g.git(), train_opts, lane2_only, held_text, train_policy);
    try testing.expect(reportHas(&r3, "MISSING test-verify (plain) on macos", "does not name tests/dom/a_test.zig"));
    try testing.expect(reportHas(&r3, "OK zig build test on macos", how));

    // A diff that needs TSan on macOS: the member runs it itself.
    var g4: FakeGit = .{};
    try trainRepo(ar, &g4);
    try g4.put(ar, gate2_diff_key, gate2_branch_diff);
    const tsan_at_train = try trainEvidence(ar, train_text, &.{.{ .path = "train-3333333333/tsan-mac.log", .text = remoteLog("tree " ++ sha_t ++ " clean", "macos", "zig build test-verify -Dverify-files=tests/dom/a_test.zig -Dsanitize-thread --summary line", "test_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 1 processes\nBuild Summary: 62/62 steps succeeded\n", "0") }});
    const r4 = try check(ar, g4.git(), train_opts, tsan_at_train, held_text, train_policy);
    try testing.expect(reportHas(&r4, "MISSING test-verify (-Dsanitize-thread) on macos", "at the train tree 3333333333: a train stands for"));

    // A red train run is the newest run of its kind: it decides for every
    // member until it is moved out of the evidence.
    const red_train = try trainEvidence(ar, train_text, &.{.{ .path = "train-3333333333/smoke.log", .text = remoteLog("tree " ++ sha_t ++ " clean", "macos", smoke_cmd, "Build Summary: 4/5 steps succeeded (1 failed)\n", "1") }});
    const r5 = try check(ar, g.git(), train_opts, red_train, held_text, train_policy);
    try testing.expect(reportHas(&r5, "MISSING release smoke on macos", "train-3333333333/smoke.log: the job exited 1"));
}

test "the check: a train counts for a member only when git shows it is main plus exactly its members, disjoint, a pair at most, holding this tip (lane gate2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const Case = struct { train: []const u8 = train_text, put: []const [2][]const u8 = &.{}, drop: ?[]const u8 = null, needle: []const u8 };
    const cases = [_]Case{
        .{ .train = "train " ++ sha_t ++ "\nmember lane2 " ++ sha_c ++ "\n", .needle = "lane1 is not a member" },
        .{ .train = "train " ++ sha_t ++ "\nmember lane1 " ++ sha_a ++ "\nmember lane2 " ++ sha_c ++ "\n", .needle = "names aaaaaaaaaa for lane1, not the tip bbbbbbbbbb" },
        .{ .train = train_text ++ "member lane3 " ++ sha_m ++ "\n", .needle = "3 members: a train holds at most 2" },
        .{ .drop = "merge-base --is-ancestor main " ++ sha_t, .needle = "main is not an ancestor of the train tree" },
        .{ .drop = "merge-base --is-ancestor " ++ sha_c ++ " " ++ sha_t, .needle = "lane2's tip cccccccccc is not in the train tree" },
        .{ .put = &.{.{ "diff --name-only --no-renames -z main " ++ sha_t, train_paths ++ "src/x/evil.zig\x00" }}, .needle = "src/x/evil.zig differs between main and the train tree, and no member changes it" },
        .{ .put = &.{.{ "diff --name-only --no-renames -z " ++ sha_b ++ " " ++ sha_t, "src/css/c.zig\x00src/dom/a.zig\x00tests/css/c_test.zig\x00" }}, .needle = "src/dom/a.zig, a file lane1 changes, differs between its tip and the train tree" },
        .{ .put = &.{.{ "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_c, "src/css/c.zig\x00src/dom/a.zig\x00tests/css/c_test.zig\x00" }}, .needle = "src/dom/a.zig is changed by both lane1 and lane2" },
    };
    for (cases) |cs| {
        var g: FakeGit = .{};
        try trainRepo(ar, &g);
        for (cs.put) |kv| try g.put(ar, kv[0], kv[1]);
        if (cs.drop) |k| _ = g.answers.remove(k);
        const r = try check(ar, g.git(), train_opts, try trainEvidence(ar, cs.train, &.{}), held_text, train_policy);
        if (!reportHas(&r, "MISSING zig build test on macos", cs.needle) or !reportHas(&r, "MISSING release smoke on macos", cs.needle) or !reportHas(&r, "NOTE train 3333333333", "counts for no gate of lane1")) {
            reportPrint(&r);
            std.debug.print("case: {s}\n", .{cs.needle});
            return error.TestUnexpectedResult;
        }
    }
    // A train file that does not read is refused.
    var g: FakeGit = .{};
    try trainRepo(ar, &g);
    const r = try check(ar, g.git(), train_opts, try trainEvidence(ar, "train x\n", &.{}), held_text, train_policy);
    try testing.expect(reportHas(&r, "REFUSED train file train-3333333333/train.txt", "line 1"));
    // Its runs are then read as the lane's own, and lane2's files refuse them.
    try testing.expect(reportHas(&r, "MISSING zig build test on macos", "src/css/c.zig (a file the lane changes"));
}

test "WPT areas: two members' A/B plans overlap when either is WIDE, a directory nests in the other's, or they share a Crane test; a sample-only plan has no area of its own (lane gate2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const P = ab_dirs.Plan;
    const H = ab_dirs.Hit;
    const dirs_hit: H = .{ .path = "src/x.zig", .line_no = 1, .pattern = "src/**", .reach = .{ .dirs = &.{"dom"} } };
    const sample_hit: H = .{ .path = "src/y.zig", .line_no = 2, .pattern = "src/y.zig", .reach = .sample };
    const wide_hit: H = .{ .path = "build.zig", .line_no = 3, .pattern = "build.zig", .reach = .wide };
    const none_hit: H = .{ .path = "tools/z.zig", .line_no = 4, .pattern = "tools/**", .reach = .none };
    const dom: P = .{ .hits = &.{dirs_hit}, .wide = false, .dirs = &.{"dom"}, .crane = &.{} };
    const dom_nodes: P = .{ .hits = &.{dirs_hit}, .wide = false, .dirs = &.{"dom/nodes"}, .crane = &.{} };
    const css: P = .{ .hits = &.{dirs_hit}, .wide = false, .dirs = &.{"css/css-cascade"}, .crane = &.{} };
    const domparsing: P = .{ .hits = &.{dirs_hit}, .wide = false, .dirs = &.{"domparsing"}, .crane = &.{} };
    const wide: P = .{ .hits = &.{wide_hit}, .wide = true, .dirs = &.{}, .crane = &.{} };
    const sample: P = .{ .hits = &.{sample_hit}, .wide = false, .dirs = &.{}, .crane = &.{} };
    const none: P = .{ .hits = &.{none_hit}, .wide = false, .dirs = &.{}, .crane = &.{} };
    const crane_a: P = .{ .hits = &.{}, .wide = false, .dirs = &.{}, .crane = &.{"crane/a.html"} };
    const crane_b: P = .{ .hits = &.{}, .wide = false, .dirs = &.{}, .crane = &.{"crane/b.html"} };
    const crane_dir: P = .{ .hits = &.{dirs_hit}, .wide = false, .dirs = &.{"crane"}, .crane = &.{} };
    // Disjoint.
    try testing.expect(try abAreasOverlap(ar, "a", dom, "b", css) == null);
    try testing.expect(try abAreasOverlap(ar, "a", dom, "b", domparsing) == null); // "dom" does not take "domparsing/"
    try testing.expect(try abAreasOverlap(ar, "a", sample, "b", sample) == null);
    try testing.expect(try abAreasOverlap(ar, "a", wide, "b", none) == null);
    try testing.expect(try abAreasOverlap(ar, "a", sample, "b", dom) == null);
    try testing.expect(try abAreasOverlap(ar, "a", crane_a, "b", crane_b) == null);
    try testing.expect(try abAreasOverlap(ar, "a", crane_a, "b", dom) == null);
    // Overlapping.
    const nested = (try abAreasOverlap(ar, "a", dom, "b", dom_nodes)).?;
    try testing.expect(mem.indexOf(u8, nested, "a's dom and b's dom/nodes") != null);
    try testing.expect(mem.indexOf(u8, (try abAreasOverlap(ar, "a", dom_nodes, "b", dom)).?, "a's dom/nodes and b's dom") != null);
    try testing.expect(mem.indexOf(u8, (try abAreasOverlap(ar, "a", wide, "b", sample)).?, "a's A/B is the whole worklist") != null);
    try testing.expect(mem.indexOf(u8, (try abAreasOverlap(ar, "a", css, "b", wide)).?, "b's A/B is the whole worklist") != null);
    try testing.expect(try abAreasOverlap(ar, "a", crane_a, "b", crane_a) != null);
    try testing.expect(try abAreasOverlap(ar, "a", crane_a, "b", crane_dir) != null);
    try testing.expect(try abAreasOverlap(ar, "a", dom, "b", dom) != null);
}

test "the check: a train whose members' WPT areas overlap counts for neither; the A/B map at the merge base decides (lane gate2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try trainRepo(ar, &g);
    var overlapping = train_policy;
    overlapping.ab_dirs = "src/dom/**\tdom\twhy\nsrc/css/**\tdom/nodes\twhy\n";
    const r = try check(ar, g.git(), train_opts, try trainEvidence(ar, train_text, &.{}), held_text, overlapping);
    try testing.expect(reportHas(&r, "MISSING zig build test on macos", "the members' WPT areas overlap: lane1's dom and lane2's dom/nodes"));
    var disjoint = train_policy;
    disjoint.ab_dirs = "src/dom/**\tdom\twhy\nsrc/css/**\tcss\twhy\n";
    const r2 = try check(ar, g.git(), train_opts, try trainEvidence(ar, train_text, &.{}), held_text, disjoint);
    try testing.expect(reportHas(&r2, "OK zig build test on macos: train-3333333333/gate-mac.log", "the tree that merges"));
    try testing.expect(reportHas(&r2, "NOTE train 3333333333", "WPT areas disjoint"));
}

test "the check: a FLAKY in a train's run clears only when no member of the train changes the test's file (lane gate2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var fi: FakeIssues = .{ .open = &.{199} };
    var opts = train_opts;
    opts.issues = fi.issues();
    const ruling = "lane1-5\tflaky\ttests-devtools\t" ++ flaky_name ++ "\t#199\t" ++ sha_m[0..10] ++ "\n";
    const held5 = held_text ++ "- 1:21 PM ET main: [ruling lane1-5] flaky: devtools G7, the known #199 crash, present at main\n";
    const flaky_train = remoteLog("tree " ++ sha_t ++ " clean", "macos", "zig build test -Dlaunch-seed=random --summary line; zig build test-browser --summary line; zig build wpt-runner --summary line; zig build test-verify -Dverify-files=tests/dom/a_test.zig,tests/css/c_test.zig --summary line;", flaky_body ++ "Build Summary: 97/97 steps succeeded\nBuild Summary: 9/9 steps succeeded\ntest_launcher: tests-dom: verify: 4 of 4 tests PASS, 0 FAIL; 21 processes\nBuild Summary: 60/60 steps succeeded\n", "0");
    const extra = [_]EvidenceFile{
        .{ .path = "train-3333333333/gate-mac.log", .text = flaky_train },
        .{ .path = "rulings.txt", .text = rulings_text ++ ruling },
    };
    const devtools = "tests/devtools/cdpt2_target_lifecycle_test.zig";
    // The test's file is no member's: main's ruling clears it.
    var g: FakeGit = .{};
    try trainRepo(ar, &g);
    try g.put(ar, "ls-tree -r --name-only -z " ++ sha_b, "src/dom/a.zig\x00tests/dom/a_test.zig\x00" ++ devtools ++ "\x00");
    const r = try check(ar, g.git(), opts, try trainEvidence(ar, train_text, &extra), held5, train_policy);
    reportPrint(&r);
    try testing.expect(reportHas(&r, "OK zig build test on macos: train-3333333333/gate-mac.log", "the tree that merges"));
    // lane2 changes it: the flake may be the train's.
    var g2: FakeGit = .{};
    try trainRepo(ar, &g2);
    try g2.put(ar, "ls-tree -r --name-only -z " ++ sha_b, "src/dom/a.zig\x00tests/dom/a_test.zig\x00" ++ devtools ++ "\x00");
    try g2.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_c, "src/css/c.zig\x00tests/css/c_test.zig\x00" ++ devtools ++ "\x00");
    try g2.put(ar, "diff --name-only --no-renames -z main " ++ sha_t, train_paths ++ devtools ++ "\x00");
    try g2.put(ar, "diff --name-only --no-renames -z " ++ sha_b ++ " " ++ sha_t, "src/css/c.zig\x00tests/css/c_test.zig\x00" ++ devtools ++ "\x00");
    const r2 = try check(ar, g2.git(), opts, try trainEvidence(ar, train_text, &extra), held5, train_policy);
    try testing.expect(reportHas(&r2, "MISSING zig build test on macos", "the train changes " ++ devtools));
}

test "the check: a train's docs are no gate's: the lessons index lines its merge commits add, and a doc both members change, leave it standing; code still may not (lane gate2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    // The integrator adds each member's lessons index line in its merge
    // commit (10 of main's last 12 merges did, 2026-12-14): a path that
    // differs between main and the train and no member changes.
    var g: FakeGit = .{};
    try trainRepo(ar, &g);
    try g.put(ar, "diff --name-only --no-renames -z main " ++ sha_t, train_paths ++ "docs/lessons/README.md\x00");
    const r = try check(ar, g.git(), train_opts, try trainEvidence(ar, train_text, &.{}), held_text, train_policy);
    reportPrint(&r);
    try testing.expect(reportHas(&r, "OK zig build test on macos: train-3333333333/gate-mac.log", "the tree that merges"));
    try testing.expect(reportHas(&r, "NOTE train 3333333333", "docs, which no gate reads, aside: 1 docs path(s) no member changes"));

    // Both members change one doc (an AGENTS.md section each), and the
    // train's merge joins them: the doc differs from each tip.
    var g2: FakeGit = .{};
    try trainRepo(ar, &g2);
    const lane1 = "src/dom/a.zig\x00tests/dom/a_test.zig\x00docs/lessons/l.md\x00tests/AGENTS.md\x00";
    try g2.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_b, lane1);
    try g2.put(ar, "diff --name-only --no-renames -z --diff-filter=AMR " ++ sha_n ++ " " ++ sha_b, lane1);
    try g2.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ sha_c, "src/css/c.zig\x00tests/css/c_test.zig\x00tests/AGENTS.md\x00");
    try g2.put(ar, "diff --name-only --no-renames -z main " ++ sha_t, train_paths ++ "tests/AGENTS.md\x00");
    try g2.put(ar, "diff --name-only --no-renames -z " ++ sha_b ++ " " ++ sha_t, "src/css/c.zig\x00tests/css/c_test.zig\x00tests/AGENTS.md\x00");
    try g2.put(ar, "diff --name-only --no-renames -z " ++ sha_c ++ " " ++ sha_t, "docs/lessons/l.md\x00src/dom/a.zig\x00tests/dom/a_test.zig\x00tests/AGENTS.md\x00");
    const r2 = try check(ar, g2.git(), train_opts, try trainEvidence(ar, train_text, &.{}), held_text, train_policy);
    reportPrint(&r2);
    try testing.expect(reportHas(&r2, "OK zig build test on macos: train-3333333333/gate-mac.log", "the tree that merges"));
    try testing.expect(reportHas(&r2, "OK release smoke on macos: train-3333333333/smoke.log", "the tree that merges"));

    // A file a build reads that no member changes is still refused.
    var g3: FakeGit = .{};
    try trainRepo(ar, &g3);
    try g3.put(ar, "diff --name-only --no-renames -z main " ++ sha_t, train_paths ++ "docs/lessons/README.md\x00src/x/evil.zig\x00");
    const r3 = try check(ar, g3.git(), train_opts, try trainEvidence(ar, train_text, &.{}), held_text, train_policy);
    try testing.expect(reportHas(&r3, "MISSING zig build test on macos", "src/x/evil.zig differs between main and the train tree, and no member changes it"));
}

// ---------------------------------------------------------------------------
// Lane gate3: the release smoke from the console store (main's rulings
// macwork1-3, gate3-1 and gate3-2; tmp/remote/console-store.sh `smoke`).

/// sha_b's git tree, the train sha_t's, and a tree that is neither.
const tree_b = "b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0";
const tree_t = "3030303030303030303030303030303030303030";
const tree_x = "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee";

const store_cmd_b = "bash $HOME/crane-console-store.sh smoke " ++ tree_b;
const store_modes = "console-store: smoke: crane.modes optimize=root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap, libc malloc\n" ++
    "console-store: smoke: crane.modes target_cpu=apple_m1-fuse_aes\n";
const store_sums = "console-store: smoke: SHA256SUMS 5f1c5c1fd4a0f4a7c6f8e0e1d2c3b4a5968778695a4b3c2d1e0f1a2b3c4d5e6f  crane\n" ++
    "console-store: smoke: SHA256SUMS 0a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f9  crane.modes\n";
const store_checks = "console-store: smoke: check crane: OK\nconsole-store: smoke: check crane.modes: OK\n";
/// What the stored crane prints for the smoke page.
const crane_out = "<html><head></head><body>42</body></html>\n";

/// A store smoke's output, as the verb prints it; each part replaceable.
const StoreBody = struct {
    tree: []const u8 = tree_b,
    /// Null: a whole BUILD_INFO line naming `tree`.
    build_info: ?[]const u8 = null,
    sums: []const u8 = store_sums,
    checks: []const u8 = store_checks,
    modes: []const u8 = store_modes,
    /// Null: the run of the copy on the smoke page.
    run: ?[]const u8 = null,
    out: []const u8 = crane_out,
    exited: []const u8 = "console-store: smoke: the crane exited 0\n",
};

fn storeBody(ar: Allocator, b: StoreBody) ![]const u8 {
    const head = try std.fmt.allocPrint(ar, "console-store: smoke: tree {s} on chat3.local: ~/crane-consoles/{s}/console (kept by mirror w8-m's job on chat3.local at 7:10 PM ET 2026-12-14, commit {s})\n", .{ b.tree, b.tree, sha_b });
    const info = b.build_info orelse try std.fmt.allocPrint(ar, "console-store: smoke: BUILD_INFO host=chat3.local built_on=chat3.local v8=15.7.112.43 commit={s} tree={s} recipe=crane-release-apple_m1 zig=0.17.1-dev+77c319a0f0 built=2026-12-15T00:10:00Z\n", .{ sha_b, b.tree });
    const run = b.run orelse try std.fmt.allocPrint(ar, "console-store: smoke: run /Users/bcardarella/crane-consoles/.smoke-{s}-4242/crane --dump-dom '{s}'\n", .{ b.tree[0..12], smoke_url });
    return mem.concat(ar, u8, &.{ head, info, b.sums, b.checks, b.modes, run, b.out, b.exited });
}

/// A crane-remote job log made at run time (remoteLogAt's form): the job's
/// stamp, its tree line, OS and command, the body, the exit (none: killed).
fn storeLog(ar: Allocator, stamp: []const u8, tree_line: []const u8, os: []const u8, command: []const u8, body: []const u8, exit: []const u8) ![]const u8 {
    const trailer = if (exit.len > 0) try std.fmt.allocPrint(ar, "crane-remote: exit {s} at 8:11 PM ET 2026-12-14\n", .{exit}) else "";
    return std.fmt.allocPrint(ar, "crane-remote: w8-m placed on chat3.local (build slot 1; waited 1s)\ncrane-remote: {s}\ncrane-remote: host chat3.local os {s} mirror w8-m job {s}-1-1 at 8:10 PM ET 2026-12-14\ncrane-remote: command: {s}\n{s}{s}", .{ tree_line, os, stamp, command, body, trailer });
}

/// A store smoke of tree_b run by a job at sha_a (any commit: the console's
/// tree decides, never the job's), placed at `stamp`.
fn storeSmokeLog(ar: Allocator, stamp: []const u8, b: StoreBody, exit: []const u8) ![]const u8 {
    return storeLog(ar, stamp, "tree " ++ sha_a ++ " clean", "macos", try std.fmt.allocPrint(ar, "bash $HOME/crane-console-store.sh smoke {s}", .{b.tree}), try storeBody(ar, b), exit);
}

fn shownHas(it: Item, needle: []const u8) bool {
    for (it.shown) |s| if (mem.indexOf(u8, s, needle) != null) return true;
    return false;
}

test "a store smoke: the verb alone runs a release crane from the store - BUILD_INFO's tree= and zig=, a SHA256SUMS check that holds, crane.modes as published, the smoke page's one line after the run (lanes gate3, norepl1)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const good = try itemsOf(ar, try storeSmokeLog(ar, "20261215T011000", .{}, "0"));
    try testing.expectEqual(@as(usize, 1), good.len);
    const it = good[0];
    try testing.expectEqual(NativeKind.smoke, it.kind);
    if (it.problem) |p| std.debug.print("store smoke: {s}\n", .{p});
    try testing.expect(it.problem == null);
    try testing.expect(it.shape == null);
    try testing.expect(it.store);
    try testing.expectEqualStrings(tree_b, it.console_tree.?);
    // The job's own commit is the header's; the console's tree decides.
    try testing.expectEqualStrings(sha_a, it.tree);
    try testing.expectEqual(Os.macos, it.os.?);
    // What the merge report quotes: the identity, the check, the modes, the line.
    try testing.expect(shownHas(it, "BUILD_INFO host=chat3.local"));
    try testing.expect(shownHas(it, "tree=" ++ tree_b));
    try testing.expect(shownHas(it, "check crane: OK"));
    try testing.expect(shownHas(it, "check crane.modes: OK"));
    try testing.expect(shownHas(it, "target_cpu=apple_m1"));
    try testing.expect(mem.endsWith(u8, it.shown[it.shown.len - 1], ": <html><head></head><body>42</body></html>"));

    // The installed script, however the command names it.
    for ([_][]const u8{ "bash ~/crane-console-store.sh smoke ", "bash ${HOME}/crane-console-store.sh smoke ", "/bin/bash /Users/bcardarella/crane-console-store.sh smoke ", "$HOME/crane-console-store.sh smoke " }) |pre| {
        const cmd = try std.fmt.allocPrint(ar, "{s}{s}", .{ pre, tree_b });
        const items = try itemsOf(ar, try storeLog(ar, "20261215T011000", "tree " ++ sha_a ++ " clean", "macos", cmd, try storeBody(ar, .{}), "0"));
        if (items.len != 1 or items[0].problem != null) {
            std.debug.print("{s}: {d} items, {s}\n", .{ cmd, items.len, if (items.len > 0) items[0].problem orelse "" else "" });
            return error.TestUnexpectedResult;
        }
    }
    // A toolchain= line (an entry built with perf-bench) and a copy's
    // copied_to= line are printed and change nothing ([ruling gate3-2]).
    const with_tc = try itemsOf(ar, try storeSmokeLog(ar, "20261215T011000", .{ .build_info = "console-store: smoke: BUILD_INFO host=chat3.local built_on=chat3.local v8=15.7.112.43 commit=" ++ sha_b ++ " tree=" ++ tree_b ++ " recipe=crane-release-apple_m1 zig=0.17.1-dev+77c319a0f0 built=2026-12-15T00:10:00Z toolchain=fdd3fac971c07e6b zig_sha=b5e0cf979f1e v8_root=15.7.112.43-icu tools_cpu=apple_m1\nconsole-store: smoke: BUILD_INFO copied_to=chat.local from=chat3.local at 2026-12-15T00:20:00Z\n" }, "0"));
    try testing.expect(with_tc[0].problem == null);
    try testing.expect(shownHas(with_tc[0], "toolchain=fdd3fac971c07e6b"));
}

test "a store smoke is refused: BUILD_INFO without tree= or zig=, or naming another tree; a SHA256SUMS check missing, failing or not reconciled; crane.modes not ReleaseSafe + apple_m1; not the smoke page's one line after the run; a start without the snapshot; the retired console's entry (lanes gate3, norepl1)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const info_head = "console-store: smoke: BUILD_INFO host=chat3.local built_on=chat3.local v8=15.7.112.43 commit=" ++ sha_b;
    const Case = struct { body: StoreBody, exit: []const u8 = "0", needle: []const u8 };
    const cases = [_]Case{
        // Its identity: tree= and zig= ([ruling gate3-2]).
        .{ .body = .{ .build_info = info_head ++ " recipe=crane-release-apple_m1 zig=0.17.1-dev+77c319a0f0 built=2026-12-15T00:10:00Z\n" }, .needle = "no tree=" },
        .{ .body = .{ .build_info = info_head ++ " tree=" ++ tree_b ++ " recipe=crane-release-apple_m1 built=2026-12-15T00:10:00Z\n" }, .needle = "no zig=" },
        .{ .body = .{ .build_info = info_head ++ " tree=" ++ tree_b ++ " recipe=crane-release-apple_m1 zig=- built=2026-12-15T00:10:00Z\n" }, .needle = "no zig=" },
        .{ .body = .{ .build_info = info_head ++ " tree=" ++ tree_x ++ " recipe=crane-release-apple_m1 zig=0.17.1-dev+77c319a0f0 built=2026-12-15T00:10:00Z\n" }, .needle = "not the tree the verb was asked for" },
        .{ .body = .{ .build_info = info_head ++ " tree=" ++ tree_b ++ " zig=0.17.1-dev+77c319a0f0\nconsole-store: smoke: BUILD_INFO tree=" ++ tree_x ++ "\n" }, .needle = "two trees" },
        // The SHA256SUMS check.
        .{ .body = .{ .checks = "" }, .needle = "no SHA256SUMS check" },
        .{ .body = .{ .checks = "console-store: smoke: check crane: FAILED\nconsole-store: smoke: check crane.modes: OK\nconsole-store: smoke: check shasum: WARNING: 1 computed checksum did NOT match\n" }, .needle = "a failing SHA256SUMS check" },
        .{ .body = .{ .sums = store_sums ++ "console-store: smoke: SHA256SUMS 77777777777777777777777777777777777777777777777777777777777777777  perf_bench\n" }, .needle = "NOT RECONCILED" },
        .{ .body = .{ .sums = "", .checks = store_checks }, .needle = "NOT RECONCILED" },
        .{ .body = .{ .sums = store_sums[0 .. mem.indexOfScalar(u8, store_sums, '\n').? + 1], .checks = "console-store: smoke: check crane: OK\n" }, .needle = "does not cover crane.modes" },
        // crane.modes: the release crane as published.
        .{ .body = .{ .modes = "console-store: smoke: crane.modes optimize=root Debug, Crane modules Debug\nconsole-store: smoke: crane.modes target_cpu=apple_m1\n" }, .needle = "ReleaseSafe" },
        .{ .body = .{ .modes = "console-store: smoke: crane.modes optimize=root ReleaseFast, Crane modules ReleaseFast\nconsole-store: smoke: crane.modes target_cpu=apple_m1\n" }, .needle = "ReleaseSafe" },
        .{ .body = .{ .modes = "console-store: smoke: crane.modes optimize=root ReleaseSafe, Crane modules ReleaseSafe\nconsole-store: smoke: crane.modes target_cpu=apple_m4\n" }, .needle = "apple_m1" },
        .{ .body = .{ .modes = "console-store: smoke: crane.modes optimize=root ReleaseSafe, Crane modules ReleaseSafe\n" }, .needle = "apple_m1" },
        // The run: --dump-dom of the smoke page, its one line after it, the crane's exit.
        .{ .body = .{ .out = "crane: data:text/html,...: net::ERR_INVALID_URL\n" }, .needle = "<html><head></head><body>42</body></html>" },
        .{ .body = .{ .out = "<body>42</body>\n" }, .needle = "<html><head></head><body>42</body></html>" },
        .{ .body = .{ .run = "", .out = crane_out }, .needle = "never ran the release crane" },
        .{ .body = .{ .run = "console-store: smoke: run /x/crane --dump-dom 'data:text/html,x'\n" }, .needle = "smoke page" },
        .{ .body = .{ .run = "console-store: smoke: run /x/crane '" ++ smoke_url ++ "'\n" }, .needle = "--dump-dom" },
        .{ .body = .{ .modes = store_modes ++ crane_out, .out = "" }, .needle = "<html><head></head><body>42</body></html>" },
        .{ .body = .{ .out = "warning(process): starting without a snapshot: none built in\n" ++ crane_out }, .needle = "starting without a snapshot" },
        .{ .body = .{ .exited = "" }, .needle = "the crane exited" },
        .{ .body = .{ .out = "", .exited = "console-store: smoke: the crane exited 134\n" }, .exit = "134", .needle = "exited 134" },
        // The retired console's entry: repl and repl.modes, `ran 42` (the
        // user, 2026-12-16: "completely get rid of the repl").
        .{ .body = .{
            .sums = "console-store: smoke: SHA256SUMS 5f1c5c1fd4a0f4a7c6f8e0e1d2c3b4a5968778695a4b3c2d1e0f1a2b3c4d5e6f  repl\nconsole-store: smoke: SHA256SUMS 0a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f9  repl.modes\n",
            .checks = "console-store: smoke: check repl: OK\nconsole-store: smoke: check repl.modes: OK\n",
            .modes = "console-store: smoke: repl.modes optimize=root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap, libc malloc\nconsole-store: smoke: repl.modes target_cpu=apple_m1\n",
            .run = "console-store: smoke: run /x/repl 'data:text/html,<script>console.log(\"ran\", 6*7)</script>'\n",
            .out = "ran 42\n> \n",
            .exited = "console-store: smoke: the repl exited 0\n",
        }, .needle = "does not cover crane" },
        // The verb's own refusal.
        .{ .body = .{ .run = "", .out = "", .exited = "console-store: smoke: REFUSED: the SHA256SUMS check failed (shasum exit 1)\n" }, .exit = "1", .needle = "the job exited 1" },
    };
    for (cases) |cs| {
        const items = try itemsOf(ar, try storeSmokeLog(ar, "20261215T011000", cs.body, cs.exit));
        const p: []const u8 = if (items.len == 1) items[0].problem orelse "" else "";
        if (items.len != 1 or mem.indexOf(u8, p, cs.needle) == null or !items[0].store or items[0].shape != null) {
            std.debug.print("case: {s}\n  {d} items; problem: {s}\n", .{ cs.needle, items.len, p });
            return error.TestUnexpectedResult;
        }
    }
}

test "a store smoke that is no gate: another command beside the verb, a prefix, a script that is not the installed one, a pipe, Linux, a DIRTY tree, a MISS (lane gate3)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const body = try storeBody(ar, .{});
    const clean = "tree " ++ sha_a ++ " clean";
    const Case = struct { tree_line: []const u8 = clean, os: []const u8 = "macos", cmd: []const u8 = store_cmd_b, body: ?[]const u8 = null, exit: []const u8 = "0", needle: []const u8 };
    const cases = [_]Case{
        .{ .cmd = store_cmd_b ++ "; echo 'console-store: smoke: check crane: OK'", .needle = "the verb alone" },
        .{ .cmd = "cd /tmp && " ++ store_cmd_b, .needle = "the verb alone" },
        .{ .cmd = "HOME=/tmp/fake " ++ store_cmd_b, .needle = "the verb alone" },
        .{ .cmd = "bash tmp/crane-console-store.sh smoke " ++ tree_b, .needle = "installed" },
        .{ .cmd = "bash /Users/bcardarella/crane-work/w8-m/crane-console-store.sh smoke " ++ tree_b, .needle = "installed" },
        .{ .cmd = store_cmd_b ++ " | tail -20", .needle = "the verb alone" },
        .{ .cmd = "bash $HOME/crane-console-store.sh smoke b0b0b0b0b0", .needle = "40-hex" },
        .{ .cmd = store_cmd_b ++ " " ++ tree_x, .needle = "the verb alone" },
        .{ .os = "linux", .needle = "macOS" },
        .{ .tree_line = "tree " ++ sha_a ++ " DIRTY (1 paths; first: src/a.zig)", .needle = "not clean" },
        .{ .body = "console-store: smoke: MISS b0b0b0b0b0b0 on chat3.local: no console of this tree in this host's store\n", .exit = "1", .needle = "MISS" },
    };
    for (cases) |cs| {
        const items = try itemsOf(ar, try storeLog(ar, "20261215T011000", cs.tree_line, cs.os, cs.cmd, cs.body orelse body, cs.exit));
        const store = for (items) |it| {
            if (it.store) break it;
        } else null;
        const shape: []const u8 = if (store) |s| s.shape orelse "" else "";
        if (store == null or mem.indexOf(u8, shape, cs.needle) == null or store.?.problem == null) {
            std.debug.print("case: {s}\n  {d} items; shape: {s}\n", .{ cs.needle, items.len, shape });
            return error.TestUnexpectedResult;
        }
    }
    // A log that only names the script in passing is no store smoke.
    const other = try itemsOf(ar, try storeLog(ar, "20261215T011000", clean, "macos", "cat $HOME/crane-console-store.sh", "", "0"));
    try testing.expectEqual(@as(usize, 0), other.len);
}

/// fakeRepo with the git trees of the tip (sha_b) and of sha_a.
fn storeRepo(ar: Allocator, g: *FakeGit) !void {
    try fakeRepo(ar, g);
    try g.put(ar, "rev-parse --verify --quiet " ++ sha_b ++ "^{tree}", tree_b ++ "\n");
    try g.put(ar, "rev-parse --verify --quiet " ++ sha_a ++ "^{tree}", "a0a0a0a0a0a0a0a0a0a0a0a0a0a0a0a0a0a0a0a0\n");
}

/// The lane's evidence at sha_a (evidenceFiles) with `smoke` in place of its
/// built smoke (null: none), and `extra` added.
fn storeEvidence(ar: Allocator, smoke: ?[]const u8, extra: []const EvidenceFile) !Evidence {
    var files = try evidenceFiles(ar, sha_a);
    files = try withFile(ar, files, "rulings.txt", rulings_text);
    if (smoke) |s| {
        files = try withFile(ar, files, "smoke.log", null);
        files = try withFile(ar, files, "store-smoke.log", s);
    }
    for (extra) |e| files = try withFile(ar, files, e.path, e.text);
    return readEvidence(ar, files);
}

test "the check: a store smoke stands only at exactly the tree that merges - the tip's git tree; another tree is refused, and the built smoke stands as before (lane gate3)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try storeRepo(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n" };

    // Accepted: BUILD_INFO's tree= is the tip's own git tree.
    const r = try check(ar, g.git(), opts, try storeEvidence(ar, try storeSmokeLog(ar, "20261215T011000", .{}, "0"), &.{}), held_text, policy);
    reportPrint(&r);
    try testing.expectEqual(@as(u32, 0), r.problems);
    try testing.expect(reportHas(&r, "OK release smoke on macos: store-smoke.log", "the tip's own git tree " ++ tree_b[0..12]));
    try testing.expect(reportHas(&r, "OK   store-smoke.log", ": <html><head></head><body>42</body></html>"));
    try testing.expect(reportHas(&r, "OK   store-smoke.log", "tree=" ++ tree_b));

    // Refused: a console of another tree, even one whose job ran at the tip.
    const other = try storeLog(ar, "20261215T011000", "tree " ++ sha_b ++ " clean", "macos", "bash $HOME/crane-console-store.sh smoke " ++ tree_x, try storeBody(ar, .{ .tree = tree_x }), "0");
    const r2 = try check(ar, g.git(), opts, try storeEvidence(ar, other, &.{}), held_text, policy);
    try testing.expect(reportHas(&r2, "MISSING release smoke on macos", "store-smoke.log: the store console's tree " ++ tree_x[0..12] ++ " is not the tree that merges"));
    try testing.expect(reportHas(&r2, "MISSING release smoke on macos", "the tip's git tree is " ++ tree_b[0..12]));

    // The tip's tree cannot be read: refused, never assumed.
    var g3: FakeGit = .{};
    try fakeRepo(ar, &g3);
    const r3 = try check(ar, g3.git(), opts, try storeEvidence(ar, try storeSmokeLog(ar, "20261215T011000", .{}, "0"), &.{}), held_text, policy);
    try testing.expect(reportHas(&r3, "MISSING release smoke on macos", "cannot be read"));

    // Unchanged: the smoke that built the console stands as before.
    const r4 = try check(ar, g.git(), opts, try storeEvidence(ar, null, &.{}), held_text, policy);
    reportPrint(&r4);
    try testing.expectEqual(@as(u32, 0), r4.problems);
    try testing.expect(reportHas(&r4, "OK release smoke on macos: smoke.log", "1 docs"));
}

test "the check: of a built smoke and a store smoke, the newest whose tree stands decides; a MISS and a console of another tree displace nothing (lane gate3)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try storeRepo(ar, &g);
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n" };
    // The built smoke (smoke.log, 2026-11-28) and a newer store smoke at the
    // tip's tree whose check failed: the newer decides, and refuses.
    const failed = try storeSmokeLog(ar, "20261215T011000", .{ .checks = "console-store: smoke: check crane: FAILED\nconsole-store: smoke: check crane.modes: OK\n" }, "0");
    const r = try check(ar, g.git(), opts, try storeEvidence(ar, null, &.{.{ .path = "store-smoke.log", .text = failed }}), held_text, policy);
    try testing.expect(reportHas(&r, "MISSING release smoke on macos", "store-smoke.log: a failing SHA256SUMS check"));
    try testing.expect(reportHas(&r, "MISSING release smoke on macos", "the newest decides"));
    // A newer MISS ran no console: the built smoke stands.
    const miss = try storeLog(ar, "20261215T011000", "tree " ++ sha_a ++ " clean", "macos", store_cmd_b, "console-store: smoke: MISS b0b0b0b0b0b0 on chat3.local: no console of this tree in this host's store\n", "1");
    const r2 = try check(ar, g.git(), opts, try storeEvidence(ar, null, &.{.{ .path = "store-smoke.log", .text = miss }}), held_text, policy);
    reportPrint(&r2);
    try testing.expect(reportHas(&r2, "OK release smoke on macos: smoke.log", ""));
    // A newer store smoke of another tree does not stand: the built one decides.
    const other = try storeLog(ar, "20261215T011000", "tree " ++ sha_a ++ " clean", "macos", "bash $HOME/crane-console-store.sh smoke " ++ tree_x, try storeBody(ar, .{ .tree = tree_x }), "0");
    const r3 = try check(ar, g.git(), opts, try storeEvidence(ar, null, &.{.{ .path = "store-smoke.log", .text = other }}), held_text, policy);
    try testing.expect(reportHas(&r3, "OK release smoke on macos: smoke.log", ""));
    // A store smoke newer than a failed built smoke: it decides, and passes.
    const red_built = remoteLog("tree " ++ sha_a ++ " clean", "macos", smoke_cmd, "Build Summary: 4/5 steps succeeded (1 failed)\n", "1");
    const r4 = try check(ar, g.git(), opts, try storeEvidence(ar, try storeSmokeLog(ar, "20261215T011000", .{}, "0"), &.{.{ .path = "smoke.log", .text = red_built }}), held_text, policy);
    reportPrint(&r4);
    try testing.expect(reportHas(&r4, "OK release smoke on macos: store-smoke.log", "the tip's own git tree"));
}

test "the check: a store smoke at a train's git tree stands for a member as the train's smoke does; a train that counts for no gate, or no train, refuses it (lane gate3)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try trainRepo(ar, &g);
    try g.put(ar, "rev-parse --verify --quiet " ++ sha_b ++ "^{tree}", tree_b ++ "\n");
    try g.put(ar, "rev-parse --verify --quiet " ++ sha_t ++ "^{tree}", tree_t ++ "\n");
    const at_train = try storeLog(ar, "20261215T011000", "tree " ++ sha_n ++ " clean", "macos", "bash $HOME/crane-console-store.sh smoke " ++ tree_t, try storeBody(ar, .{ .tree = tree_t }), "0");
    const extra = [_]EvidenceFile{.{ .path = "train-3333333333/smoke.log", .text = at_train }};
    const r = try check(ar, g.git(), train_opts, try trainEvidence(ar, train_text, &extra), held_text, train_policy);
    reportPrint(&r);
    try testing.expectEqual(@as(u32, 0), r.problems);
    try testing.expect(reportHas(&r, "OK release smoke on macos: train-3333333333/smoke.log", "the train 3333333333 (members lane1 bbbbbbbbbb, lane2 cccccccccc): the tree that merges"));
    try testing.expect(reportHas(&r, "OK release smoke on macos: train-3333333333/smoke.log", "the train's git tree " ++ tree_t[0..12]));
    // The train counts for no gate of lane1: neither does its tree's console.
    const r2 = try check(ar, g.git(), train_opts, try trainEvidence(ar, "train " ++ sha_t ++ "\nmember lane2 " ++ sha_c ++ "\n", &extra), held_text, train_policy);
    try testing.expect(reportHas(&r2, "MISSING release smoke on macos", "lane1 is not a member"));
    // No train file: the train's tree is not the tree that merges.
    var files = try evidenceFiles(ar, sha_a);
    files = try withFile(ar, files, "smoke.log", at_train);
    files = try withFile(ar, files, "rulings.txt", rulings_text);
    const r3 = try check(ar, g.git(), train_opts, try readEvidence(ar, files), held_text, train_policy);
    try testing.expect(reportHas(&r3, "MISSING release smoke on macos", "is not the tree that merges"));
}

const fixture_store_smoke = @embedFile("merge_gate_fixtures/norepl1-store-smoke-69ece51fd-macos.log");
const fixture_store_tree = "ddf82cc363259ab18f6ddff1df17790f78ab5932";

test "fixture, the store's own smoke on a pool Mac: the release crane lane norepl1's smoke job kept, run by the installed verb, reads as a passing store smoke of its tree (lanes gate3, norepl1)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const items = try nativeItems(ar, "store-smoke.log", parseRemoteLog(fixture_store_smoke).?);
    try testing.expectEqual(@as(usize, 1), items.len);
    const it = items[0];
    if (it.problem) |p| std.debug.print("store smoke: {s}\n", .{p});
    try testing.expect(it.problem == null);
    try testing.expect(it.shape == null);
    try testing.expect(it.store);
    try testing.expectEqualStrings(fixture_store_tree, it.console_tree.?);
    try testing.expect(shownHas(it, "recipe=crane-release-apple_m1"));
    try testing.expect(shownHas(it, "check crane: OK"));
    try testing.expect(shownHas(it, "check crane.modes: OK"));
    try testing.expect(shownHas(it, "target_cpu=apple_m1"));
    try testing.expect(mem.endsWith(u8, it.shown[it.shown.len - 1], ": <html><head></head><body>42</body></html>"));
    // It stands for a tip whose git tree is that tree, and for no other.
    var g: FakeGit = .{};
    try fakeRepo(ar, &g);
    try g.put(ar, "rev-parse --verify --quiet " ++ sha_b ++ "^{tree}", fixture_store_tree ++ "\n");
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n" };
    const r = try check(ar, g.git(), opts, try storeEvidence(ar, fixture_store_smoke, &.{}), held_text, policy);
    reportPrint(&r);
    try testing.expectEqual(@as(u32, 0), r.problems);
    try testing.expect(reportHas(&r, "OK release smoke on macos: store-smoke.log", "the tip's own git tree ddf82cc36325"));
    var g2: FakeGit = .{};
    try storeRepo(ar, &g2);
    const r2 = try check(ar, g2.git(), opts, try storeEvidence(ar, fixture_store_smoke, &.{}), held_text, policy);
    try testing.expect(reportHas(&r2, "MISSING release smoke on macos", "the store console's tree ddf82cc36325 is not the tree that merges"));
}

// ---------------------------------------------------------------------------
// The red (lane mgred1, GitHub #594): real red and green logs from this
// week's lanes (tools/merge_gate_fixtures/README.md says where each is from).

const fixture_red = @embedFile("merge_gate_fixtures/flk502-red-395-linux-1c0b64f21.log");
const fixture_green = @embedFile("merge_gate_fixtures/flk502-green-395-linux-bcd235e62.log");
const fixture_red_dirty = @embedFile("merge_gate_fixtures/flk564-red-dirty-linux-4fd72ab34.log");
const fixture_red_verify = @embedFile("merge_gate_fixtures/flakes4-red-verify-linux-58df25d66.log");

const red_tip = "bcd235e62a22ad4e28d029c0d8243e91dd177e15";
const red_at = "1c0b64f2104e17040330bc4360e6fa3d87787b08";
const red_dirty_at = "4fd72ab34442e6b151f2cbbe51fab792d818698f";
const red_verify_at = "25cb6b1fd591c1ef9b841f8cfa95e205e839f020";
const red_test_1 = "internal.state_machine.test.State - setClient keeps every field of the client it does not copy: the document's preloads, the cross-site ancestor bit and the SRI and COEP reporters (GH #395)";
const red_test_2 = "algorithms.fetch_integration.test.createRequest - the request reaches its Window client's document's preloads (Fetch step 11, GH #395)";
const red_verify_test = "discovery.test.named files and directories together discover the union, each file once";
const red_policy = "src/**\tproduct code\ntools/**\ttools and gates\ntests/wpt_runner/*.zig\tthe WPT runner's modules\n!tools/**.txt\tgate and lint data\n";

test "the red's logs: failing tests by name under their suite, a dirty tree, verify mode's repeat counts, a filtered green" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const red = (try testRun(ar, "red.log", parseRemoteLog(fixture_red).?)).?;
    try testing.expect(red.clean);
    try testing.expectEqualStrings(red_at, red.tree);
    try testing.expectEqual(@as(usize, 2), red.failing.len);
    try testing.expectEqualStrings("src-xhr", red.failing[0].suite);
    try testing.expectEqualStrings(red_test_1, red.failing[0].name);
    try testing.expectEqualStrings(red_test_2, red.failing[1].name);
    try testing.expectEqual(FailKind.fail, red.failing[0].kind);
    // Its batch line: filtered, 2 selected, both failed.
    var xhr: ?Batch = null;
    for (red.batches) |b| if (mem.eql(u8, b.suite, "src-xhr")) {
        xhr = b;
    };
    try testing.expect(!xhr.?.allPassed());

    const green = (try testRun(ar, "green.log", parseRemoteLog(fixture_green).?)).?;
    try testing.expectEqual(@as(usize, 0), green.failing.len);
    try testing.expectEqual(@as(usize, 1), green.batches.len);
    const gb = green.batches[0];
    try testing.expectEqualStrings("src-xhr", gb.suite);
    try testing.expectEqualStrings("*GH #395*", gb.filter.?);
    try testing.expectEqual(@as(?u64, 2), gb.selected);
    try testing.expect(gb.allPassed());
    try testing.expect(gb.selects(red_test_1) and gb.selects(red_test_2));
    try testing.expect(!gb.selects("internal.state_machine.test.another test"));

    const dirty = (try testRun(ar, "dirty.log", parseRemoteLog(fixture_red_dirty).?)).?;
    try testing.expect(!dirty.clean);
    try testing.expectEqual(@as(usize, 2), dirty.failing.len);
    try testing.expectEqualStrings("tests-devtools", dirty.failing[0].suite);

    const v = (try testRun(ar, "verify.log", parseRemoteLog(fixture_red_verify).?)).?;
    try testing.expectEqual(@as(usize, 1), v.failing.len);
    try testing.expectEqual(FailKind.verify, v.failing[0].kind);
    try testing.expectEqualStrings(red_verify_test, v.failing[0].name);
    try testing.expectEqualStrings("wpt_runner-discovery", v.failing[0].suite);
    try testing.expectEqual(@as(u32, 15), v.failing[0].failures);
    try testing.expectEqual(@as(u32, 15), v.failing[0].runs);
    try testing.expectEqual(@as(usize, 1), v.verify_pass.len);

    // A batch line that skipped a test shows none of its tests by name; an
    // unfiltered one selects every test of its suite.
    const skipped = parseBatchLine("test_launcher: src-xhr: seed 0x1, batch 10: PASS 139 SKIP 1 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1 s", "").?;
    try testing.expect(skipped.filter == null and skipped.selects(red_test_1));
    try testing.expect(!skipped.allPassed());
    // A filter that is a whole test name, ": " inside it.
    const whole = parseBatchLine("test_launcher: src-xhr: filter " ++ red_test_1 ++ ": 1 of 140 tests; seed 0x1, batch 10: PASS 1 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1 s", "").?;
    try testing.expectEqualStrings(red_test_1, whole.filter.?);
    try testing.expect(whole.allPassed() and whole.selects(red_test_1) and !whole.selects(red_test_2));
    try testing.expect(parseBatchLine("test_launcher: tools-mcp_diff: filter *GH #395*: no test of 17 matches, nothing run", "") == null);
}

test "the red's names: the declaration a test name came from, as Zig source writes it; the policy's lines" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    try testing.expectEqualStrings("createRequest - the request reaches its Window client's document's preloads (Fetch step 11, GH #395)", testDecl(red_test_2).?);
    try testing.expect(testDecl("no_test_part") == null);
    try testing.expectEqualStrings("test \"a \\\"quoted\\\" \\\\ name\"", try testDeclSource(ar, "a \"quoted\" \\ name"));
    var problem: cost_rows.Problem = .{};
    const list = try parseRedList(ar, red_policy, &problem);
    try testing.expect(list.needs("src/xhr/internal/state_machine.zig") != null);
    try testing.expect(list.needs("tools/merge_gate.zig") != null);
    try testing.expect(list.needs("tools/wpt_build_differences.txt") == null);
    try testing.expect(list.needs("tests/wpt_runner/ab.zig") != null);
    try testing.expect(list.needs("docs/x.md") == null);
    try testing.expectError(error.BadLine, parseRedList(ar, "src/**\n", &problem));
    try testing.expectEqual(@as(usize, 1), problem.line_no);
    try testing.expectError(error.BadLine, parseRedList(ar, "src/**\tok\n!\tnothing\n", &problem));
    try testing.expectEqual(@as(usize, 2), problem.line_no);
}

/// A lane at `red_tip` (main sha_n merged at its base) that changed two
/// src/xhr files (the fix and its tests) and a lesson; the red ran at
/// `red_at` (the tests, not the fix); `sha_a` is a commit after the fix
/// (only the lesson follows it).
fn redRepo(ar: Allocator, g: *FakeGit) !void {
    for ([_][]const u8{ red_tip, red_at, red_dirty_at, red_verify_at, sha_a, sha_n, sha_w }) |s| {
        try g.put(ar, try std.fmt.allocPrint(ar, "rev-parse --verify --quiet {s}^{{commit}}", .{s}), s);
        try g.put(ar, try std.fmt.allocPrint(ar, "rev-parse --verify --quiet {s}^{{commit}}", .{s[0..10]}), s);
    }
    try g.put(ar, "merge-base " ++ red_tip ++ " main", sha_n);
    const lane = "src/xhr/internal/state_machine.zig\x00src/xhr/algorithms/fetch_integration.zig\x00docs/lessons/l.md\x00";
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ red_tip, lane);
    try g.put(ar, "diff --name-only --no-renames -z --diff-filter=AMR " ++ sha_n ++ " " ++ red_tip, lane);
    for ([_][]const u8{ red_at, red_verify_at, sha_a, sha_w }) |s| {
        try g.put(ar, try std.fmt.allocPrint(ar, "merge-base --is-ancestor {s} {s}", .{ s, red_tip }), "");
        try g.put(ar, try std.fmt.allocPrint(ar, "merge-base {s} main", .{s}), sha_n);
        try g.put(ar, try std.fmt.allocPrint(ar, "diff --name-only --no-renames -z {s} {s}", .{ sha_n, s }), "src/xhr/internal/state_machine.zig\x00");
    }
    try g.put(ar, "diff --name-only --no-renames -z " ++ red_at ++ " " ++ red_tip, "src/xhr/internal/state_machine.zig\x00src/xhr/algorithms/fetch_integration.zig\x00docs/lessons/l.md\x00");
    try g.put(ar, "diff --name-only --no-renames -z " ++ red_verify_at ++ " " ++ red_tip, "src/xhr/internal/state_machine.zig\x00");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ red_tip, "docs/lessons/l.md\x00");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_w ++ " " ++ red_tip, "src/xhr/internal/state_machine.zig\x00");
    // The red tests' declarations are in the tip.
    for ([_][]const u8{ red_test_1, red_test_2 }) |t| {
        try g.put(ar, try std.fmt.allocPrint(ar, "grep -l --no-color -F -e {s} {s} --", .{ try testDeclSource(ar, testDecl(t).?), red_tip }), red_tip ++ ":src/xhr/x.zig\n");
    }
}

fn redOpts() Options {
    return .{ .lane = "flk502", .tip = red_tip, .evidence = ".", .held = "" };
}

fn redEvidence(ar: Allocator, logs: []const EvidenceFile, rulings: []const u8) !Evidence {
    var all: std.ArrayList(EvidenceFile) = .empty;
    try all.appendSlice(ar, logs);
    try all.append(ar, .{ .path = "rulings.txt", .text = rulings });
    return readEvidence(ar, all.items);
}

fn reportQuoted(r: *const Report, needle: []const u8) bool {
    for (r.quoted.items) |q| if (mem.indexOf(u8, q, needle) != null) return true;
    return false;
}

test "the red: a clean red at an ancestor without the fix, its test passing at the tip by name, is accepted and quoted" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try redRepo(ar, &g);
    const ev = try redEvidence(ar, &.{ .{ .path = "red-395.log", .text = fixture_red }, .{ .path = "green-395.log", .text = fixture_green } }, "");
    const r = try check(ar, g.git(), redOpts(), ev, held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&r, "NOTE red needed", "2 code path(s) (src/xhr/internal/state_machine.zig, src/xhr/algorithms/fetch_integration.zig)"));
    try testing.expect(reportHas(&r, "OK red: red-395.log", "at 1c0b64f210 (clean), before the fix"));
    try testing.expect(reportHas(&r, "OK   passes at the tip", "filter that selects its name"));
    try testing.expect(reportHas(&r, "OK   passes at the tip", "green-395.log:"));
    try testing.expect(!reportHas(&r, "REFUSED red", ""));
    try testing.expect(!reportHas(&r, "MISSING red", ""));
    try testing.expect(reportQuoted(&r, "red at 1c0b64f210 (fails): red-395.log:"));
    try testing.expect(reportQuoted(&r, "red's test passes at the tip: green-395.log:"));
    // The red alone: nothing shows its tests passing at the tip.
    const alone = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{.{ .path = "red-395.log", .text = fixture_red }}, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&alone, "REFUSED red: red-395.log", "none of the 2 test(s) it shows failing passes at the tip"));
}

test "the red: a dirty tree is refused with the remedy; a red with no red log; at the tip itself" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try redRepo(ar, &g);
    const dirty = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{ .{ .path = "red-dirty.log", .text = fixture_red_dirty }, .{ .path = "green-395.log", .text = fixture_green } }, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&dirty, "REFUSED red: red-dirty.log", "the red ran on a tree with uncommitted changes (crane-remote: tree 4fd72ab34442e6b151f2cbbe51fab792d818698f DIRTY (1 paths; first: tests/devtools/flk564_computed_style_order_test.zig)); re-run it clean at 4fd72ab344"));
    // A dirty red beside a clean one that holds: noted, not counted.
    const both = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{ .{ .path = "red-395.log", .text = fixture_red }, .{ .path = "red-dirty.log", .text = fixture_red_dirty }, .{ .path = "green-395.log", .text = fixture_green } }, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&both, "OK red: red-395.log", ""));
    try testing.expect(reportHas(&both, "NOTE red: not counted: red-dirty.log", "uncommitted changes"));
    try testing.expect(!reportHas(&both, "REFUSED red", ""));

    const none = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{.{ .path = "green-395.log", .text = fixture_green }}, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&none, "MISSING red: the branch changes code and the evidence holds no red", "copy the whole log into evidence/, or ask main for a `red-waived` ruling"));

    // A failing run at the tip is no red.
    const at_tip = try std.mem.replaceOwned(u8, ar, fixture_red, red_at, red_tip);
    const t = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{ .{ .path = "red-tip.log", .text = at_tip }, .{ .path = "green-395.log", .text = fixture_green } }, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&t, "REFUSED red: red-tip.log", "it ran at the tip itself"));
}

test "the red: a red at a commit that already holds the fix, or not on the branch, is refused" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try redRepo(ar, &g);
    const after = try std.mem.replaceOwned(u8, ar, fixture_red, red_at, sha_a);
    const r = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{ .{ .path = "red-after.log", .text = after }, .{ .path = "green-395.log", .text = fixture_green } }, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&r, "REFUSED red: red-after.log", "its commit aaaaaaaaaa already holds every code change of the branch"));
    const elsewhere = try std.mem.replaceOwned(u8, ar, fixture_red, red_at, sha_m);
    try g.put(ar, "rev-parse --verify --quiet " ++ sha_m ++ "^{commit}", sha_m);
    const e = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{ .{ .path = "red-elsewhere.log", .text = elsewhere }, .{ .path = "green-395.log", .text = fixture_green } }, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&e, "REFUSED red: red-elsewhere.log", "is not an ancestor of the tip"));

    // On main's history before the merge base: an earlier change's red when
    // it reached main through a merge (a lane's earlier batch, whose test
    // its own fix made pass), a red of main's own when it is on main's
    // first-parent line (a flake shown on main before the branch).
    try g.put(ar, "merge-base --is-ancestor " ++ sha_m ++ " " ++ red_tip, "");
    try g.put(ar, "merge-base --is-ancestor " ++ sha_m ++ " " ++ sha_n, "");
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_m ++ " " ++ red_tip, "src/xhr/internal/state_machine.zig\x00");
    const earlier = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{ .{ .path = "red-earlier.log", .text = elsewhere }, .{ .path = "green-395.log", .text = fixture_green } }, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&earlier, "REFUSED red: red-earlier.log", "reached main through a merge"));
    try g.put(ar, "rev-list --first-parent " ++ sha_n, sha_n ++ "\n" ++ sha_m ++ "\n");
    const mains = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{ .{ .path = "red-main.log", .text = elsewhere }, .{ .path = "green-395.log", .text = fixture_green } }, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&mains, "OK red: red-main.log", "at 1111111111 (clean)"));
}

test "the red: a test gone from the tip, a green whose tree does not stand, a skipped test - none shows the pass" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try redRepo(ar, &g);
    // Renamed at the tip: the declarations are in no file of it.
    for ([_][]const u8{ red_test_1, red_test_2 }) |t| _ = g.answers.remove(try std.fmt.allocPrint(ar, "grep -l --no-color -F -e {s} {s} --", .{ try testDeclSource(ar, testDecl(t).?), red_tip }));
    const gone = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{ .{ .path = "red-395.log", .text = fixture_red }, .{ .path = "green-395.log", .text = fixture_green } }, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&gone, "REFUSED red: red-395.log", "is in no file of the tip: the test was renamed or removed"));

    var g2: FakeGit = .{};
    try redRepo(ar, &g2);
    // A green at sha_w, before a later change to the lane's code.
    const stale = try std.mem.replaceOwned(u8, ar, fixture_green, red_tip, sha_w);
    const st = try check(ar, g2.git(), redOpts(), try redEvidence(ar, &.{ .{ .path = "red-395.log", .text = fixture_red }, .{ .path = "green-old.log", .text = stale } }, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&st, "REFUSED red: red-395.log", "green-old.log shows it passing, at 4444444444"));
    // A whole-suite green that skipped a test shows none of them by name.
    const skip_body = "test_launcher: src-xhr: seed 0x1, batch 10: PASS 139 SKIP 1 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1 s\nBuild Summary: 3/3 steps succeeded; 139/140 tests passed (1 skipped)\n";
    const skip_log = try remoteLogRt(ar, "tree " ++ red_tip ++ " clean", "linux", "zig build test -Dspec=xhr -Dlaunch-seed=random --summary line", skip_body, "0");
    const sk = try check(ar, g2.git(), redOpts(), try redEvidence(ar, &.{ .{ .path = "red-395.log", .text = fixture_red }, .{ .path = "green-skip.log", .text = skip_log } }, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&sk, "REFUSED red: red-395.log", "no clean log at a tree that stands for the tip shows it passing by name"));
    // The same line with nothing skipped shows it.
    const whole_log = try remoteLogRt(ar, "tree " ++ red_tip ++ " clean", "linux", "zig build test -Dspec=xhr -Dlaunch-seed=random --summary line", "test_launcher: src-xhr: seed 0x1, batch 10: PASS 140 SKIP 0 FAIL 0 ORDER-DEPENDENT 0 FLAKY 0 NOT-RUN 0 LAUNCHER-ERROR 0; wall 1 s\nBuild Summary: 3/3 steps succeeded; 140/140 tests passed\n", "0");
    const wh = try check(ar, g2.git(), redOpts(), try redEvidence(ar, &.{ .{ .path = "red-395.log", .text = fixture_red }, .{ .path = "green-whole.log", .text = whole_log } }, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&wh, "OK   passes at the tip", "its suite src-xhr ran it whole"));
}

test "the red: a flake's red is verify mode's repeat count, passed at the tip by its VERIFY PASS line" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try redRepo(ar, &g);
    const pass_body = "VERIFY PASS " ++ red_verify_test ++ ": batched 10/10 in one process, alone 5/5\ntest_launcher: wpt_runner-discovery: verify: 12 of 12 tests PASS, 0 FAIL; 61 processes\nBuild Summary: 5/5 steps succeeded\n";
    const green = try remoteLogRt(ar, "tree " ++ red_tip ++ " clean", "linux", "zig build test-verify -Dverify-files=tests/wpt_runner/discovery.zig --summary line", pass_body, "0");
    const r = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{ .{ .path = "red-verify.log", .text = fixture_red_verify }, .{ .path = "verify.log", .text = green } }, ""), held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&r, "OK red: red-verify.log", "at 25cb6b1fd5 (clean)"));
    try testing.expect(reportHas(&r, "OK   " ++ red_verify_test, "fails 15 of 15 repeat runs (verify mode)"));
    try testing.expect(reportHas(&r, "OK   passes at the tip, verify mode passed it by name", "verify.log:"));
    try testing.expect(reportQuoted(&r, "red at 25cb6b1fd5 (fails 15 of 15 repeat runs (verify mode))"));
}

test "the red: test-only and docs-only branches need none; a merge base without the policy reads no rule" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try redRepo(ar, &g);
    const no_red = try redEvidence(ar, &.{}, "");
    const base = try check(ar, g.git(), redOpts(), no_red, held_text, .{});
    try testing.expect(reportHas(&base, "NOTE red: tools/merge_gate_red_paths.txt is not at the merge base", "checked by hand"));
    try testing.expect(!reportHas(&base, "MISSING red", ""));

    const tests_only = "tests/xhr/x_test.zig\x00docs/lessons/l.md\x00tools/wpt_gate_exemptions.txt\x00tools/engine_boundary_baseline.txt\x00";
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ red_tip, tests_only);
    try g.put(ar, "diff --name-only --no-renames -z --diff-filter=AMR " ++ sha_n ++ " " ++ red_tip, tests_only);
    const t = try check(ar, g.git(), redOpts(), no_red, held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&t, "NOTE red: not required", "its tests are the change"));
    try testing.expect(!reportHas(&t, "MISSING red", ""));
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_n ++ " " ++ red_tip, "docs/lessons/l.md\x00AGENTS.md\x00");
    try g.put(ar, "diff --name-only --no-renames -z --diff-filter=AMR " ++ sha_n ++ " " ++ red_tip, "docs/lessons/l.md\x00AGENTS.md\x00");
    const d = try check(ar, g.git(), redOpts(), no_red, held_text, .{ .red = red_policy });
    try testing.expect(reportHas(&d, "NOTE red: not required", ""));
    // A policy line without its why is refused where it is read.
    const bad = try check(ar, g.git(), redOpts(), no_red, held_text, .{ .red = "src/**\n" });
    try testing.expect(reportHas(&bad, "REFUSED red: tools/merge_gate_red_paths.txt:1 at the merge base", "not <path pattern> TAB why"));
}

test "the red: main's red-waived ruling stands for the tree it was ruled for, and names why" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try redRepo(ar, &g);
    const held = held_text ++ "- 9:40 PM ET main: [ruling flk502-9] red-waived: a pure refactor, no behaviour changes\n";
    const why = "a pure refactor: the two functions moved, no behaviour changed";
    const ok_ev = try redEvidence(ar, &.{}, "flk502-9\tred-waived\t" ++ why ++ "\t" ++ red_tip[0..10] ++ "\n");
    const r = try check(ar, g.git(), redOpts(), ok_ev, held, .{ .red = red_policy });
    try testing.expect(reportHas(&r, "OK red: waived by ruling flk502-9 (red-waived: " ++ why ++ ") for " ++ red_tip[0..10], "the tip itself"));
    try testing.expect(reportQuoted(&r, "red: waived by [ruling flk502-9]: " ++ why));
    try testing.expect(!reportHas(&r, "MISSING red", ""));
    // Ruled for an older tree, before a later change to the lane's code.
    const old = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{}, "flk502-9\tred-waived\t" ++ why ++ "\t" ++ sha_w[0..10] ++ "\n"), held, .{ .red = red_policy });
    try testing.expect(reportHas(&old, "REFUSED ruling flk502-9 (red-waived " ++ why ++ ")", "binds to no tree"));
    // A lane's own id: no held-files line from main.
    const own = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{}, "flk502-10\tred-waived\t" ++ why ++ "\t" ++ red_tip[0..10] ++ "\n"), held, .{ .red = red_policy });
    try testing.expect(reportHas(&own, "REFUSED ruling flk502-10", "no `[ruling flk502-10]` line"));
    // No reason: refused as a line.
    const star = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{}, "flk502-9\tred-waived\t*\t" ++ red_tip[0..10] ++ "\n"), held, .{ .red = red_policy });
    try testing.expect(reportHas(&star, "REFUSED rulings.txt:1: red-waived wants", "why the change needs no red"));
    try testing.expect(reportHas(&star, "MISSING red", ""));
    // A red that holds leaves the waiver unused.
    const both = try check(ar, g.git(), redOpts(), try redEvidence(ar, &.{ .{ .path = "red-395.log", .text = fixture_red }, .{ .path = "green-395.log", .text = fixture_green } }, "flk502-9\tred-waived\t" ++ why ++ "\t" ++ red_tip[0..10] ++ "\n"), held, .{ .red = red_policy });
    try testing.expect(reportHas(&both, "OK red: red-395.log", ""));
    try testing.expect(reportHas(&both, "NOTE rulings.txt:1: flk502-9 (red-waived", "matched no finding"));
}

/// abEvidence with `extra_rulings` after the shared ones.
fn abEvidenceWith(ar: Allocator, list: []const u8, extra_rulings: []const u8) !Evidence {
    var all: std.ArrayList(EvidenceFile) = .empty;
    try all.appendSlice(ar, try evidenceFiles(ar, sha_a));
    try all.append(ar, .{ .path = "ab/list.txt", .text = list });
    try all.append(ar, .{ .path = "rulings.txt", .text = try std.mem.concat(ar, u8, &.{ rulings_text, extra_rulings }) });
    return readEvidence(ar, all.items);
}

test "the check: an A/B list may lack the files main's per-file ab-waived rulings name, and only those" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try abRepo(ar, &g);
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n", .ab_dirs = ab_map_text };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const held = held_text ++ "- 4:14 PM ET main: [ruling lane1-8] dom/nodes/b.html joined the worklist after the lane's A/B\n";
    const short = "dom/nodes/a.html\nurl/e.html\n";

    const r1 = try check(ar, g.git(), opts, try abEvidenceWith(ar, short, "lane1-8\tab-waived\tdom/nodes/b.html\t" ++ sha_b[0..10] ++ "\n"), held, policy);
    try testing.expect(reportHas(&r1, "OK A/B list: dom/nodes/b.html is not in ab/list.txt, waived by ruling lane1-8", "joined the worklist"));
    try testing.expect(reportHas(&r1, "OK A/B list: ab/list.txt holds 2 of the 3 files the diff needs", "1 waived file by file above"));
    try testing.expect(reportQuoted(&r1, "A/B list: dom/nodes/b.html waived by [ruling lane1-8]"));
    try testing.expectEqual(@as(u32, 0), r1.problems);

    // A waiver for another file leaves the lack refused.
    const r2 = try check(ar, g.git(), opts, try abEvidenceWith(ar, short, "lane1-8\tab-waived\turl/zzz.html\t" ++ sha_b[0..10] ++ "\n"), held, policy);
    try testing.expect(reportHas(&r2, "MISSING A/B", "ab/list.txt lacks 1 of the 3 files the diff needs (the first: dom/nodes/b.html)"));
    try testing.expect(reportHas(&r2, "NOTE rulings.txt:", "lane1-8 (ab-waived url/zzz.html) matched no finding"));

    // Ruled for a tree that does not stand for the tip: refused, and the lack with it.
    try g.put(ar, "rev-parse --verify --quiet " ++ sha_m ++ "^{commit}", sha_m);
    try g.put(ar, "rev-parse --verify --quiet " ++ sha_m[0..10] ++ "^{commit}", sha_m);
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_m ++ " " ++ sha_b, "src/dom/a.zig\x00");
    const r3 = try check(ar, g.git(), opts, try abEvidenceWith(ar, short, "lane1-8\tab-waived\tdom/nodes/b.html\t" ++ sha_m[0..10] ++ "\n"), held, policy);
    try testing.expect(reportHas(&r3, "REFUSED ruling lane1-8 (ab-waived dom/nodes/b.html)", "binds to no tree"));
    try testing.expect(reportHas(&r3, "MISSING A/B", "lacks 1 of the 3 files"));

    // A list that holds everything leaves the waiver unused; nothing else changes.
    const r4 = try check(ar, g.git(), opts, try abEvidenceWith(ar, "dom/nodes/a.html\ndom/nodes/b.html\nurl/c.html\nurl/e.html\n", "lane1-8\tab-waived\tdom/nodes/b.html\t" ++ sha_b[0..10] ++ "\n"), held, policy);
    try testing.expect(reportHas(&r4, "OK A/B list", "ab/list.txt holds the 3 files the diff needs"));
    try testing.expect(reportHas(&r4, "NOTE rulings.txt:", "lane1-8 (ab-waived dom/nodes/b.html) matched no finding"));
    try testing.expectEqual(@as(u32, 0), r4.problems);
}

// ---------------------------------------------------------------------------
// The sample at the A/B's own tip (lane mgpair1, GitHub #600; [ruling
// mgpair1-1]): main's worklist insertions after an A/B shift the 1-in-4
// sample by line number, and a file main added after the A/B is main's,
// gated by its own lane's A/B.

/// abRepo, with main's worklist `later` at sha_n and the tip sha_b (main
/// added lines after the lane's A/B at sha_a), and the worklist among the
/// paths that differ between sha_a and the tip: main's own change.
fn abShiftRepo(ar: Allocator, g: *FakeGit, later: []const u8) !void {
    try abRepo(ar, g);
    try g.put(ar, "show " ++ sha_n ++ ":tests/wpt_0_1_worklist.txt", later);
    try g.put(ar, "show " ++ sha_b ++ ":tests/wpt_0_1_worklist.txt", later);
    try g.put(ar, "diff --name-only --no-renames -z " ++ sha_a ++ " " ++ sha_b, "src/css/m.zig\x00docs/lessons/l.md\x00tests/wpt_0_1_worklist.txt\x00");
}

test "the A/B list: a sample main's worklist insertions shifted is read at the A/B's own tip, and accepted (GitHub #600)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    // Main inserted a11y/new.html at the top: the tip's sample is a11y/new.html and url/d.html, the A/B's
    // (at sha_a) dom/nodes/a.html and url/e.html.
    try abShiftRepo(ar, &g, "# the worklist\na11y/new.html\ndom/nodes/a.html\ndom/nodes/b.html\nurl/c.html\nurl/d.html\nurl/e.html\n");
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n", .ab_dirs = ab_map_text };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const ev = try abEvidence(ar, sha_a, &.{}, &.{.{ .path = "ab/list.txt", .text = "dom/nodes/a.html\ndom/nodes/b.html\nurl/e.html\n" }}, null);
    const r = try check(ar, g.git(), opts, ev, held_text, policy);
    printProblems(&r);
    try testing.expectEqual(@as(u32, 0), r.problems);
    try testing.expect(reportHas(&r, "OK A/B list", "ab/list.txt holds the 3 files the diff needs (targeted: dom/nodes and the 1-in-4 sample of the worklist at the A/B's tip aaaaaaaaaa)"));
    try testing.expect(reportHas(&r, "NOTE A/B list: 1 worklist file main added after the A/B's tip aaaaaaaaaa", "a11y/new.html"));
}

test "the A/B list: a file main added after the A/B in the lane's own mapped directories is still required (GitHub #600)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var g: FakeGit = .{};
    try abShiftRepo(ar, &g, "# the worklist\ndom/nodes/a.html\ndom/nodes/b.html\ndom/nodes/c.html\nurl/c.html\nurl/d.html\nurl/e.html\n");
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n", .ab_dirs = ab_map_text };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const ev = try abEvidence(ar, sha_a, &.{}, &.{.{ .path = "ab/list.txt", .text = "dom/nodes/a.html\ndom/nodes/b.html\nurl/e.html\n" }}, null);
    const r = try check(ar, g.git(), opts, ev, held_text, policy);
    try testing.expect(reportHas(&r, "MISSING A/B", "ab/list.txt lacks 1 of the 4 files the diff needs (the first: dom/nodes/c.html)"));
}

test "the A/B list: a full A/B needs no file main added later outside the lane's areas, and still needs one inside them ([ruling mgpair1-1])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    // src/dom/a.zig is WIDE; the lane's test file maps to dom/nodes, its own area.
    const wide_map = "src/dom/**\t*\tunknown reach\ntests/dom/**\tdom/nodes\tthe lane's area\n";
    const policy: CostPolicy = .{ .hot = "src/dom/**\twhy\n", .ab_dirs = wide_map };
    const opts: Options = .{ .lane = "lane1", .tip = sha_b, .evidence = ".", .held = "" };
    const full_list = "dom/nodes/a.html\ndom/nodes/b.html\nurl/c.html\nurl/d.html\nurl/e.html\n";
    // Main added a Crane test of another lane's, outside the lane's areas (clk574-13, bfh1-21, geo6-11).
    var g1: FakeGit = .{};
    try abShiftRepo(ar, &g1, "# the worklist\ndom/nodes/a.html\ndom/nodes/b.html\ncrane/hc2-other-lane.html\nurl/c.html\nurl/d.html\nurl/e.html\n");
    const ev = try abEvidence(ar, sha_a, &.{}, &.{.{ .path = "ab/list.txt", .text = full_list }}, null);
    const r1 = try check(ar, g1.git(), opts, ev, held_text, policy);
    printProblems(&r1);
    try testing.expectEqual(@as(u32, 0), r1.problems);
    try testing.expect(reportHas(&r1, "OK A/B list", "ab/list.txt holds the 5 files the diff needs (the whole worklist at the A/B's tip aaaaaaaaaa)"));
    try testing.expect(reportHas(&r1, "NOTE A/B list: 1 worklist file main added after the A/B's tip aaaaaaaaaa", "crane/hc2-other-lane.html"));
    // A file main added inside the lane's mapped directory dom/nodes: required.
    var g2: FakeGit = .{};
    try abShiftRepo(ar, &g2, "# the worklist\ndom/nodes/a.html\ndom/nodes/b.html\ndom/nodes/c.html\nurl/c.html\nurl/d.html\nurl/e.html\n");
    const r2 = try check(ar, g2.git(), opts, ev, held_text, policy);
    try testing.expect(reportHas(&r2, "MISSING A/B", "ab/list.txt lacks 1 of the 6 files the diff needs (the first: dom/nodes/c.html)"));
}

test "the red policy main reads: the committed tools/merge_gate_red_paths.txt parses and names code, not data" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    var problem: cost_rows.Problem = .{};
    const list = try parseRedList(ar, @embedFile("merge_gate_red_paths.txt"), &problem);
    for ([_][]const u8{ "src/dom/node.zig", "src/runtime/engines/v8/v8_wrapper.cpp", "tools/merge_gate.zig", "tools/perf_bench/window.zig", "tests/wpt_runner/ab.zig", "build.zig", "build.zig.zon", "include/crane.h" }) |p|
        try testing.expect(list.needs(p) != null);
    for ([_][]const u8{ "tools/global_state_baseline.txt", "tools/merge_gate_red_paths.txt", "tools/merge_gate_fixtures/flk502-red-395-linux-1c0b64f21.log", "tests/html/x_test.zig", "tests/support/give_up.zig", "docs/lessons/x.md", "specs/whatwg/dom.md" }) |p|
        try testing.expect(list.needs(p) == null);
}
