# Debugging: A census probe in the measured path inflates what it measures

**Date**: 2026-12-03
**Lesson**: A probe that classifies every record where the code it studies runs adds its own per-record cost to the time it reports. Gate the census off (or count by runs) in any run whose times you quote, and rerun the timing without it before you report durations.

**Why**: The census answers "what kind, and why does it wait". Answering that per record means a call into a classifier: a few cache misses per record. Two of the things it was timing were exactly per-record loops: the fresh look's judging and the bound's forced finish. Its cost landed in both.

**What Happened**: Lane finpile1's first probe (wpt-results/lanes/finpile1/scripts/probe_census.py) reported, for streams.enqueue-read:
- fresh looks judging ~570,000 records in 38-48 ms (70-84 ns each);
- forced finishes of 316,000-368,000 records in 74-87 ms.
The integrator relayed those figures, and the issue text used them. A second build that walked every entry to count forceable records added ~1 ms to every depth-zero slice: the slices then ran 8 records each, and the design variant looked useless. With the census gated off and counts taken from the list's runs, the same page read:
- judging 584,000 records in 13 ms (~23 ns each);
- the forced finish at 236,000 records in 52 ms;
- judging was ~15% of the in-script finalizer time, not half.
A correction went to the integrator, who amended the issue.

**Fix**:
1. Put expensive per-record census work behind an environment switch (FINPILE1_CENSUS), off in timing runs.
2. Count from the list's run-length structure (epoch, count), never by walking every entry inside a slice.
3. Repeat the measurement probe-free before writing a duration into a report.

**Takeaway**: **Separate the census run, which answers what and why, from the timing run, which answers how long, and quote durations only from the run with no per-record probe work in the path.**
