# Workflow: A gate's test total on a reused mirror counts only the suites that ran

**Date**: 2026-12-03
**Lesson**: `zig build test`'s "N/M tests passed" counts only the suites whose launcher step ran in that build. A suite that is cached is left out of the total, so two gates of one lane on the same mirror can show different totals with no test lost.

**Why**: Each suite's test_launcher run is a build step that Zig caches like any other (tests/AGENTS.md, "Some tests, from the cached binaries"). Take a suite whose binary and inputs are unchanged since its last run on that mirror's cache (`~/crane-caches/<mirror>`). Its run step does nothing and prints no `test_launcher:` line. The Build Summary then adds up only the suites that printed one.

**What Happened**: Lane svgtyped1 (#96) gated batch B on mirror w7-m with "16302/16341 tests passed". Batch C's gate on the same mirror read "15126/15165", about 1,176 fewer. It looked like lost tests. Before the C gate, a regeneration job on w7-m had already run `zig build test -Dspec=v8 -Dtest-file=...`. That job ran every `wpt_runner-*` suite (the runner's tests come with the v8 spec build). The gate's full `zig build test` then found those run steps cached. A diff of the two gate logs' `test_launcher: <suite>: ... PASS n` lines showed every suite present in both, with equal or higher counts. The only exceptions were the `wpt_runner-*` suites, which were missing from C's log. Those suites had passed in the regeneration job's log.

**Fix**: To compare two gates, compare suites, not the total:

```bash
for f in old-gate.log new-gate.log; do
  grep -oE "^test_launcher: [a-z0-9_-]+: seed [^:]*: PASS [0-9]+" $f | sed -E 's/: seed [^:]*: PASS / /' | sort > $f.suites
done
diff old-gate.log.suites new-gate.log.suites
```

A suite missing from the new log is cached: find the earlier job on that mirror that ran it, and quote that job's line. A suite whose count fell is a real loss. If the gate must show every suite, add `-Dlaunch-seed=random`, which reruns every run step.

**Takeaway**: **A Build Summary total is the sum over the suites that ran, so check that every suite appears and that none fell; never read a drop in the total as lost tests, or a steady total as proof that none were lost.**
