# Workflow: A tool change voids an engine fix's gates - merge them as two batches

**Date**: 2026-12-17
**Lesson**: When one issue needs an engine fix and a change to a tool under `tools/`, gate and merge the engine fix as its own batch first, and land the tool change as a second batch: a `tools/*.zig` commit after the engine fix's gates voids every one of them.

**Why**: merge_gate counts evidence at another tree only when every path between that tree and the tip is docs, a test file the lane changed, main's own change to a file the lane does not touch, or a gate data file. A harness source file (`tools/geo_compare/collect.zig`) is none of these, so a single batch that ends with the harness change must run every native gate, verify, the A/B and the cost pair again at the final tip - or wait to start them until the harness is done.

**What Happened**: GitHub #575 had two causes. One was in the engine: Enter fired no `change` (#516), and the text "\r" was typed (#581). The other was the geometry harness's pacing. The harness change also had to wait for another lane (geo6) to merge, because geo6's gates read the harness. Lane flk575 split the work: batch 1, the engine fix, ran its gates at once (Linux and macOS gates, verify, the targeted A/B, the Linux instruction job) while geo6 finished. Batch 2, the harness change and nothing else in Crane, followed with only its own unit tests, the repeat runs under load and a new reference collection.

**Fix**:
1. While triaging, list each cause's files. If one cause is in `src/` and another in `tools/` (or another non-test, non-docs path), propose two batches to the integrator before any gate starts.
2. Gate batch 1 to READY. Draft batch 2 in a worktree of its own (main + batch 1 merged in), so batch 1's worktree stays clean while its queued jobs sync.
3. After batch 1 merges, merge main into batch 2, and run the gates batch 2's map asks for (often only the tool's own tests and its proof).

**Takeaway**: **A non-test, non-docs path after a gate voids it: split an engine fix from a tool change and merge the engine fix first.**
