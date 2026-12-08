# Workflow: A known flake clears a gate only as its only failure, still owned, and not the branch's

**Date**: 2026-12-08
**Lesson**: merge_gate's `flaky` ruling (GitHub #210) clears a native test run only when every failure in it is a launcher FLAKY verdict named exactly by a ruling of main's, whose issue is still open, whose commit is main's, and whose test file the branch does not change.

**Why**: The launcher's FLAKY verdict means the test failed once and passed when it ran again (tools/test_launcher/scheduler.zig). Crane's rule is "a flake once, then a bug with an owner", so a FLAKY still fails `zig build test`, and merge_gate refused the step. On 2026-12-07 a lane's Linux gate hit a crash that GitHub #199 already owned and that also happened on main. That run's only failure was the FLAKY of an unrelated DevTools test. There was no ruling kind for that case, so main cleared it by hand, and the only other option was to rerun the whole suite and hope. A ruling that clears too much is worse than none, because it hides a failure the branch caused.

**What Happened**: The ruling's key is `<suite>\t<test name>\t#<issue>\t<main commit>`, and each field closes off one way the ruling could hide a real failure:
- **The exact suite and test.** A ruling for another test in the same suite clears nothing.
- **The only failure.** merge_gate checks four things in the step's own section of the log:
  - every `error: '<name>' failed:` line is followed by `FLAKY <name> (...)`;
  - every batch line shows zero for FAIL, ORDER-DEPENDENT, NOT-RUN and LAUNCHER-ERROR, and its FLAKY count equals the number of verdicts under it;
  - the Build Summary's failed tests are those verdicts, and its failed steps are their suites;
  - nothing in the summary crashed or timed out.

  A FAIL of the same test is never cleared, and neither is a FLAKY beside any other failure.
- **An open owner.** The issue's state comes from `gh api` through a seam. A state merge_gate cannot read refuses the ruling, the same as a closed issue.
- **Main's commit.** The ruling's commit must be an ancestor of main. That shows the flake happened on main, not only on the branch.
- **Not the branch's.** Each file named by the test name's file part (`cdpt2_target_lifecycle_test.test.G7` means cdpt2_target_lifecycle_test.zig, wherever it is) must be unchanged by the branch.
- **Never a floor reference.** A run with a FLAKY is never used as a per-suite floor reference, whether it is ruled or not.

**Fix**: Write `<id>\tflaky\t<suite>\t<the test's name as FLAKY prints it>\t#<issue>\t<main commit>` in rulings.txt, and add main's `[ruling <id>]` line to held-files. Copy the name from the `error: '...' failed:` line: it must match exactly. The report prints each cleared test with its ruling, its issue, its commit and its files.

**Takeaway**: **A ruling that clears a failure is bound to exactly that failure. It must prove that the failure is the run's only one, that it still has an owner, and that the branch could not have caused it. Anything merge_gate cannot read is a refusal.**
