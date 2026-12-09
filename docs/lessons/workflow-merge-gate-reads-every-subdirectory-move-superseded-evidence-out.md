# Workflow: merge_gate reads every subdirectory of the evidence directory - move superseded runs out of it

**Date**: 2026-12-08
**Lesson**: merge_gate scans the evidence directory recursively. A run set aside in `evidence/superseded/` is still evidence to it, and an `evidence-stands` ruling meant for one run can carry an older run that was never meant to count. Superseded runs go outside the evidence directory, e.g. `wpt-results/lanes/<lane>/superseded-<batch>/`.

**Why**: merge_gate takes, for each gate, the evidence that stands for the tip. An `evidence-stands` ruling (`<path>\t<tree>\t<why>`) lets one file differ from a run taken at that tree, and it applies to every kind of evidence at that tree, not only the kind main ruled on. A subdirectory name means nothing to the tool. "superseded/" is a note to people.

**What Happened**: In lane net2's queue 248-H2, the FULL A/B at f89ed037e found a real loss. The fix moved the tip to 5b0acdc79. Main granted [ruling net2-18]: the loopback cost pair at f89ed037e stands for the new tip across build.zig.zon, curl_build.zig, nghttp2.zig and a test server file.

The lane had moved the old gate logs, cross-links and the FULL A/B into `evidence/superseded/`. The next merge_gate preview then reported:
- "OK A/B: superseded/full-ab-f89ed037e/..." - the A/B with the unfixed loss.
- "OK zig build check-cross-links ...: superseded/xlinks-...-f89ed037e.log".

Both were carried by net2-18, though main had ruled for the cost pair only.

It also chose `superseded/full-cost-5b1569805` for the cost item, ahead of the loopback pair the ruling named, until that pair was moved out too.

Moving every superseded run to `wpt-results/lanes/net2/superseded-248h2/` left merge_gate with only the tip's own runs. It then asked for exactly what the tip still needed: the targeted A/B, the four cross-links and the smoke.

**Fix**:
1. When a gate's run is replaced, move the old run out of `evidence/`. Moving it to a subdirectory inside `evidence/` is not enough.
2. After every `evidence-stands` ruling, preview merge_gate and read each OK line's file path. Every run it names should be one you mean to stand.
3. Keep the moved runs next to the evidence directory, for the merge report and the integrator to read.

**Takeaway**: **The evidence directory is what merge_gate believes, all of it, recursively: anything you would not show as evidence for the tip does not belong anywhere under it - and an evidence-stands ruling stands for every kind of run at its tree.**
