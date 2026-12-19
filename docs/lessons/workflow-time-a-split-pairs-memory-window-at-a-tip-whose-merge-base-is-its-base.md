# Workflow: Time a split pair's memory window at a tip whose merge base is its base

**Date**: 2026-12-18
**Lesson**: When the Linux instruction job and the Mac memory window of one cost pair run at different times, time the memory window at a tip whose merge base with main is still the pair's base. That means the Linux pair's tip, or a tip that merged no main commit since. Otherwise merge_gate refuses it.

**Why**: merge_gate checks that a cost window's base is the merge base of the tip that window timed ("base ... is not the merge base of its tip"). It accepts a memory window at the pair's tip or at an earlier one, but each window is checked against its own tip. Merging main between the two halves moves the later tip's merge base, so the later window's base no longer matches. The rule exists because main commits that sit on the tip side only can lower memory and hide a lane's own increase.

**What Happened**: Lane net10 ran its Linux D,C pair at 50f68b213 against its merge base ff5bd9ca7. It then merged main (geo7, gebn1) to clear a main-side fuzz failure, and timed the Mac M,C window at the merged tip 32640b77a against the same base ff5bd9ca7. The window read within the bar, but merge_gate refused it: 32640b77a's merge base was 8ff8dee0f. The lane needed a `cost-base` ruling. main gave it after checking that both extra merges' own memory passes read 1.00 steady.

**Fix**:
1. Plan the split pair as one unit: build both tip consoles from the same tree, before or after any main merge, never one on each side of it.
2. If main must be merged between the halves, time the memory window against the new tip's merge base, or ask main for a `cost-base` ruling with the extra merges' own memory figures.
3. Run `merge_gate` as soon as each window's out is in evidence/, before planning the next step.

**Takeaway**: **A split cost pair's two halves each need their own tip's merge base as their base: never merge main between them without re-basing the second half.**
