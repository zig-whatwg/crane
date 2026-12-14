# Workflow: Evidence from a shared tree is believed only as far as git shows the tree

**Date**: 2026-12-14
**Lesson**: When one run is meant to count for several lanes (a merge train) or for fewer OSes (TSan verify on Linux alone), the gate has to show from git that the run's tree, or the diff it excuses, is what the rule says. A file that only names the members, or a list that only names the paths, is not enough.

**Why**: Both rules relax a gate, and a relaxed gate fails quietly. When a run counts where it should not, nothing goes red: a lane merges with macOS evidence from a tree that is not the one landing, or with no macOS TSan run for code only macOS executes. The gate must hold what it accepts to the same standard as the per-lane evidence it replaces. Every piece of evidence names its tree, and the reader proves that tree's place in history.

**What Happened** (lane gate2, the user's decisions of 2026-12-14 2:23 PM ET, "1 yes" and "4 yes"; [ruling gate2-1]):
- **The train.** A `train.txt` names a tree and its members. Taken at its word, it would let any tree stand for any member. merge_gate believes it only as far as git shows (`checkTrain`). The gated lane must be a member with exactly its tip. Every member's tip must be in the tree. Main must be the tree's ancestor, so main fast-forwards to it and it is the tree that merges. Every path that differs between main and the tree must be a member's, and none of a member's paths may differ between its tip and the tree. That is "main plus exactly its members", and it catches an evil merge, an extra commit, and a member whose file main also changed. The members' files must be disjoint, and so must their A/B-map WPT areas. A run stands from a train only at exactly its tree, and only for the kinds the decision names. Any other kind at that tree is refused as the lane's own. Two traps came up while writing it. An invalid `train.txt` leaves its runs to be read as the lane's own, and the other member's files then refuse them. A FLAKY in a train's run must be checked against every member's files, not the gated lane's alone.
- **The macOS list.** A list of macOS-only paths goes stale the day someone adds an OS branch to a file it does not name. So the list has a second rule: an added or removed code line in any source file that names an OS-branch token (`os.tag`, `isDarwin`, `__APPLE__`, `linkFramework`, a Mach call) needs the macOS run too. The list is read at the merge base, so a lane cannot narrow it in its own branch. With no list there, or a diff that cannot be read, the run is required: the safe answer.

**Fix** (tools/merge_gate.zig; tools/merge_gate_macos_paths.txt; docs/agents/working-on-crane.md "The merge train"):
1. For any record that says "this run counts for X", check each claim against git, and print what git showed in the NOTE line.
2. Scope the relaxation to exactly the kinds the decision names (`inTrainScope`). Refuse every other kind at that tree with a message that says why.
3. Pair a path list with a rule on changed lines, so new instances of the pattern are caught before anyone adds them to the list.
4. Default to the stricter rule when the policy or the diff cannot be read.

**Takeaway**: **A relaxed gate fails silently, so prove from git what the relaxation assumes - the tree is main plus exactly its members, the diff touches no listed path and adds no OS branch - and fall back to the strict rule when git cannot say.**
