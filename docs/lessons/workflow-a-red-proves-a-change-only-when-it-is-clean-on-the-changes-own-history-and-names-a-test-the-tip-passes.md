# Workflow: A red proves a change only when it is clean, on the change's own history, and names a test the tip passes

**Date**: 2026-12-17
**Lesson**: A failing-first log proves the change only when four things hold. Its tree is clean. Its commit is on this change's own history and lacks the fix. It names the failing test. And the same test passes, by name, at a tree that stands for the tip.

**Why**: "Our tests failed before the fix" was a claim in merge reports, checked by reading the logs. A log can fail every one of those conditions and still look like a red.

**What Happened**: Lane mgred1 (GitHub #594) made merge_gate check the red, then ran the check over the week's merged lanes:
- flk510's #542 reds and flk564's first red ran on DIRTY trees. The new test was not committed when crane-remote copied the tree, so the log was no commit's.
- norepl1's batch 3a reds sat in a sibling directory, not in evidence/.
- flk502's batch-1 red was still in the evidence of its batch 4. That red's commit is an ancestor of the tip, and it still differs from the tip in code: the later batches' code. So "an ancestor that lacks the fix" accepted it, although its test had passed since batch 1's own fix merged.
- A launcher batch line prints its filter's patterns joined by ", ", and a whole test name used as the filter can hold ", " itself.

**Fix**:
- A DIRTY red is refused with "re-run it clean at <commit>". Run reds from a detached worktree pinned at the red commit (`git worktree add --detach <dir> <commit>`).
- A red whose commit reached main through a merge before the branch's merge base is refused as an earlier change's red. A commit on main's own first-parent line (a flake shown on main before the branch) still counts.
- The pass at the tip is read by name: a `VERIFY PASS <name>` line, or a batch line of the test's suite that selected it, with every selected test passing and none skipped. The test's `test "<decl>"` must still be in the tip. The whole filter text is tried as one pattern before it is split at ", ".
- A red for a new API that fails at link time names no test. Stub the API so that the test compiles and fails at run time, then implement it.

**Takeaway**: **Check a red as the gate checks a gate: its header's tree, its commit's place in history, and its output's own names - never the file's name or the lane's word.**
