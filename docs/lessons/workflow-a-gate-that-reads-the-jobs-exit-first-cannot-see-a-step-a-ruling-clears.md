# Workflow: A gate that reads the job's exit first cannot see a step a ruling clears

**Date**: 2026-12-18
**Lesson**: Read a chained job step by step: what ran, what each step's own output says, and only then what the job's exit means. A check that refuses on the exit before it reads the steps makes every per-step ruling unreachable, and it reports the steps the chain never ran as if they had failed.

**Why**: merge_gate refused every step of a job that exited non-zero ("the job exited 1") before it looked for FLAKY verdicts. A `flaky` ruling clears a step only from that step's own output. So in a gate chained with `&&` the ruling matched nothing, and lanes were told to chain with `&&` at the same time. The same shape showed up twice more in the lane:
- an `evidence-stands` ruling applied to every kind of evidence at its tree, because the check asked only "does this file stand" and never "for which evidence";
- a whole-suite cost window was read as covering every row of today's suite, including rows that did not exist at its tip.

In all three, the check answered a narrower question than the evidence could, and main settled the difference by hand.

**What Happened** (lane mgtool3, GitHub #614, #602, #619; 2026-12-18):
- flk605's Linux gate stopped at a FLAKY that [ruling flk605-1] clears, and seq1's macOS gate stopped at the FLAKY #615 owns. Both lanes re-ran their gates in the `;` form, and nrr1 re-ran its whole macOS gate ([ruling nrr1-6]).
- clk574-10 let `src/browser/event_loop.zig` stand at d6a070775 "for the A/B and the memory window, NOT the instruction pair". merge_gate could not hold that "NOT". The retro shows the old gate accepting the d6a070775 instruction window that main had ruled out.
- seq1-12 asked for a whole-suite re-run for mdperf1's four dump rows. merge_gate's own preview then passed the old pair, because it read "ran the whole suite" as every row ([ruling seq1-14] withdrew seq1-12). A targeted pair, by contrast, would have been refused for the same four rows, even though its diff never reached them.

**Fix** (tools/merge_gate.zig):
1. `chainRun` / `flakyStop`: run the command's chain as the shell runs it (`&&`, `||`, `;`, newlines, `set -e`) over the log's own Build Summaries. When every section is accounted for and the step the job exited with failed only by FLAKY / ORDER-DEPENDENT verdicts, judge each step that ran by its own summary. A skipped step is no run: MISSING, with where the chain stopped.
2. `EvidenceKinds`: every standing check names the kind of evidence it reads, and an `evidence-stands` ruling with a kinds column covers only those kinds.
3. `groupNeed`, `measuredRows`, `joinTarget`: a pair is held to the suite at its own tip. A row main added later is required only when the lane's own row-map line names it, and a window over only such rows joins the older pair.

**Takeaway**: **Decide from the most specific evidence first - each step's own output, each kind of evidence, each row as it existed - and let the coarse signal (the job's exit, "the file stands", "the whole suite") only confirm it. A check that starts from the coarse signal cannot express the rulings made about the parts.**
