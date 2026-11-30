# Workflow: A gate that requires evidence is proved against the step that makes it, on the day the requirement lands

**Date**: 2026-11-29
**Lesson**: When a gate starts requiring a kind of evidence for a class of files, the step that produces that evidence has to take every file in that class. Check it by running the step on a sample of the files the new rule names, in the same batch. Otherwise each lane that touches such a file meets a requirement nothing can meet, and every merge needs an override by hand.

**Why**: lane gatefix1 (11-29) made merge_gate require `test-verify` for every changed tools/*.zig or tests/wpt_runner/*.zig that declares a test. The rule was right: those modules hold their tests in the file itself. But build.zig's test-verify took only the files that seven by-hand `addTestVerify` calls named. For every other file it refused with "is no test file of a suite this build makes". merge_gate's own tests passed against fake logs, and the rule was never run against the build step that had to satisfy it.

**What Happened**: In one day three lanes, bindfix2, hardfix2 and cost1, each needed a ruling or a by-hand verify script:
- cost1's .cost1/verify.sh found the launcher and the perf_bench test executable in its cache by grepping, and ran a TSan build by hand;
- hardfix2's verify of tests/wpt_runner/main.zig was refused because no suite compiles that file.

Lane gatefix2 (queue 76) closed the gap from the build side. Every test executable rooted in tools/ or tests/wpt_runner/ is now recorded. test-verify takes a named file from the executable rooted at that file, or else from the one executable rooted in the deepest directory above it. The check is strict: a directory with several roots, none of them the file, refuses and says to give the file a suite of its own.

The step was then run on the rule's files: lint_callback_invocations 5/5, perf_bench's cost.zig 15/15, stdout_stream, test_harness and window_common. That run found the one class it still cannot take: tools/test_launcher/, because the launcher's own tests run outside the launcher. That class became a printed exemption ([ruling gatefix2-3]) instead of a requirement nobody could meet.

**Fix**:
1. When you add a gate rule, list the files it now names (`git ls-files` with the rule's pattern, filtered the way the rule filters them, here by "declares a test").
2. In the same batch, run the producing step on a sample from each kind of path the rule names: each directory, a root file, a helper file. Quote what the step answers.
3. Where the step cannot take a class of files, change the step, or exempt that class in the gate with a printed reason. Never leave a requirement that cannot be met.
4. Pin the agreement both ways. The gate's test names a path of each kind, and the step's refusal message says what to do.

**Takeaway**: **A gate rule and the step that satisfies it are one change. Run the step on the rule's files before the rule merges, or every lane after it pays with an override.**
