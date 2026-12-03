# Workflow: The latest wpt.fyi experimental run may lack your file - walk back to the newest run that has it

**Date**: 2026-12-03
**Lesson**: Experimental and canary wpt.fyi runs are often partial (a few directories); a run's results directory then answers NoSuchKey for a test that a slightly older run holds.

**Why**: Item 156 asked whether Chrome now passes a `<video>`'s aria-label subtests. The three newest Chrome 161 experimental runs and every Firefox 163 / Safari 257 experimental run of 12-03 had no html-aam files, so the first answer read as "no data".

**Fix**: List `https://wpt.fyi/api/runs?product=<b>&label=experimental&max-count=30` (or `label=master`), fetch `<results_url minus -summary_v2.json.gz>/<test path>` for each in turn, and use the newest one that answers; name its run id and date beside the result. Chrome 160.0.8195.0 (run 5166914964553728, 12-01) was the newest full one: video passed there, still failed in stable 158.

**Takeaway**: **Report the newest run that actually holds the test, with its id and date, and never read a missing file as a failure.**
