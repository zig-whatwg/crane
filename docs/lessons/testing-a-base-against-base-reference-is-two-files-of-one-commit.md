# Testing: A base-against-base reference is two files of one commit, never one file against itself

**Date**: 2026-12-01
**Lesson**: Measure a cost pair's noise floor with two copies of one console - two files - in the same window. One file against itself read about a third of the memory spread a real pair shows, and a design judged against it fails for noise it does not add.

**Why**: A real cost pair compares two binaries, two files, two sets of pages. A launch's memory reading moves with things a single file never varies: which level a bimodal row settles on, the reclaim state its file's pages meet. One file timed against itself shares all of that between the two sides. That is not the same experiment as a pair, so its spread is not a pair's noise floor.

**What Happened**: Lane tools3 pre-registered the shared cost window's proof (queue 102) against W1, gatefix2's base-vs-base window. W1 ran one console directory as both tip and base: memory-pass steady mean |r-1| .0012, p90 .003. The proof ran three copies of one console (cp -Rp, one sha256) as base and two tips. Its two base pairs read steady mean .0044 and .0038, p90 .008 each: a "fail" by the pre-registered bar.
- Per-launch analysis showed no position or carryover effect above about 0.2%.
- The integrator ordered a control ([ruling tools3-7]), pre-registered before it ran: a plain pair window of two of those copies, at W1's counts. It read steady mean .0043 (p90 .0090) and peak .0029 (.0050), as wide as the shared pairs, and wider on time.
- The shared design was adopted. The bar's reference became a two-file same-commit pair.

**Fix**:
1. A base-vs-base proof or noise floor runs two copies of the console (`cp -Rp` into two directories) with `--same-commit`, never one directory twice.
2. Pre-register the pass bar AND the control that would tell "the design adds noise" from "the reference was too quiet", before either runs.
3. Score whole tables (every row's |ratio - 1|), not a few rows. Report the rows marked two-level apart, because a median of 9 launches flips level by chance.

**Takeaway**: **One file against itself is quieter than any real pair: a noise floor, and a bar built on it, comes from two copies of one commit.**
