# Workflow: A log that does not name its tree is evidence for no commit

**Date**: 2026-11-28
**Lesson**: A gate's log counts for a tip only when the log itself names the commit it built, says the tree was clean, and has the job's exit status. Pool mirrors have no .git, so before 2026-11-28 no crane-remote log did any of the three.

**Why**: Merge reports pair a gate line with a SHA by hand. In the last three merges before this lesson, the A/B and the native gates ran at trees that differed from the merged tip in the lane's own files, or in a file the lane and main both changed. The reports did not say so, and nothing in the logs could show it.

**What Happened** (lane mergegate1, dry runs of tools/merge_gate.zig on reconstructed evidence):
- blk9: the A/B ran at 3e8258889. The tip 727b126c6 differs from it in src/dom/lazy_load_observer.zig, a later lane change.
- hleakoac1: the A/B (178b7dfaa) and the Linux gates (0e2f6b399) predate main's 2dff1e969. That commit also changed src/html/rejected_promises.zig, a file the lane changes.
- hleakoac1's real logs on the Mac had no line naming any tree.
- A release-console output that ends in the repl's prompt put the new trailer, `crane-remote: exit 0`, on the prompt's line (`> crane-remote: exit 0 ...`).

**Fix**:
1. tmp/remote/crane-remote.sh writes a header into every job log: `crane-remote: tree <sha> clean|DIRTY (...)`, `host <h> os <os> mirror <m> job <id> at <time>`, `command: <cmd>`. It ends the log with `crane-remote: exit <rc> at <time>` on a line of its own.
2. tools/merge_gate.zig accepts evidence from another tree only when every path that differs between it and the tip is docs, a test file (for product evidence) or main's own change to a file the lane does not touch.
3. A DIRTY tree, a missing trailer, or a chain whose summaries do not match its invocations is refused.

**Takeaway**: **Evidence names its own tree, or it is evidence for no commit. Make the producer stamp the tree, and make the reader refuse anything without the stamp.**
