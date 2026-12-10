# Spec compliance: A gate that skips a feature says so, and names the way in

**Date**: 2026-12-10
**Lesson**: When a script quietly skips a feature because the terminal, size or environment fails a check, the person sees nothing and blames themselves or the script; print one plain line with the failed check and how to get the feature, and keep the minimum the feature needs measured, not guessed.

**Why**: The installer's menu needed a terminal of at least 60x20. With no option it said so and exited, but with an option that chooses no parts (the release notes' `--version`) it installed the program without a word. A person in a small window got no menu and no message and spent time finding the window size was the cause. The 60x20 limit was also larger than the choices need: the same four rows and keys fit in 40x12 once the mark and the dim lines are left out.

**Fix**:
1. Every skip path prints one stderr line: the check that failed (with the measured and required sizes), how to pass it, and what happens instead. No escape codes when the reason is that the terminal cannot draw.
2. Measure what the smaller layout really needs, then test its minimum, one below it, and a size between the layouts.
3. A test per skip reason, with and without the option that chooses no parts.

**Takeaway**: **A feature a check can skip needs a line that names the check; a minimum size is a measurement of the smallest layout, not the largest.**
