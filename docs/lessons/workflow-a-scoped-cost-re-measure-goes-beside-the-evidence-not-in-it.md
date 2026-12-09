# Workflow: A scoped cost re-measure goes beside the evidence, not in it

**Date**: 2026-12-09
**Lesson**: merge_gate reads every `cost-tip-vs-base.txt` under a lane's evidence directory and takes the first valid cost run it finds; a run made with `--only` is refused unless a `cost-waived only` ruling covers it. A 15-launch re-measure of one page (the expose1-13 method, used to clear a noisy row of the whole-suite pair) is support for a `cost` ruling, not the pair itself: keep it outside `evidence/` (for instance `wpt-results/lanes/<lane>/support/`) and cite its path in the ruling line. In `evidence/` it displaces the whole-suite pair and turns a pass into "the window ran only ... (--only)".

**Why**: The gate asks for one whole-suite pair per tip, and for a ruling naming each row that pair puts over the bar. A re-measure answers the question the ruling asks; it does not replace the pair, and merge_gate cannot tell which of two cost runs the lane meant.

**What Happened**: Lane conc1 (2026-12-08 and 12-09), twice. In B1, a scoped run (`--only=storage,...`) sat beside the whole-suite run until it was moved aside. In B3, the 15-launch re-measure of `style-recalc` (support for [ruling conc1-27]) was fetched into `evidence/`; merge_gate then refused "cost: the window ran only style-recalc (--only)" and "no row is named: a `cost *` ruling" against it, until it moved to `support/` and the gate read the whole-suite pair again, with the two rows ruled.

**Fix**: Fetch a re-measure into `support/<costrow-...>/`; write the `cost` ruling lines for the pair's rows, citing it.

**Takeaway**: **The pair is the evidence; a re-measure that clears one of its rows is the ruling's support - keep it out of `evidence/`.**
