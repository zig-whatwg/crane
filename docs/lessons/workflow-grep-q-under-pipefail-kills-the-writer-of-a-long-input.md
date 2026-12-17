# Workflow: `grep -q` under pipefail kills the writer of a long input

**Date**: 2026-12-17
**Lesson**: In a script with `set -o pipefail`, `<writer> | grep -q <pattern>` fails when the input is larger than a pipe holds: grep stops reading at its match, the writer dies of SIGPIPE (status 141), and the pipeline reports the failure even though the pattern was there.

**Why**: `grep -q` exits as soon as it matches. A writer still sending - `git show` of a 588 KB file, `git rev-list` of a long history - then gets SIGPIPE on its next write. Without pipefail the pipeline's status is grep's (0, matched); with pipefail it is the last command to fail, the writer's 141. An input that fits in the pipe buffer (64 KB on macOS and Linux) is written whole before grep reads it, so a small test input never shows the bug.

**What Happened**: Lane norepl1 added `kind_of` to tmp/remote/console-store.sh (`set -uo pipefail`): `git show "$1:build.zig" | grep -q '"repl-exe"' && echo console || echo crane`. Crane's build.zig is 588 KB, its first `"repl-exe"` at line 5,196, so `git show` was still writing when grep matched; every tree read as the release crane's. On 12-17 at 12:36 AM ET the integrator's `console-store.sh ensure e20821daf macos-1.local` built crane-release instead of the release console and kept nothing. The same script already held the fix for the same bug a few lines lower (`ensure`'s `git rev-list --first-parent main | grep -x`, [ruling gate3-3], lane road1, 12-14), with a comment saying why - and the self-test's one-line build.zig passed. The integrator fixed it in place: `grep '"repl-exe"' > /dev/null`.

**Fix**:
- Under pipefail, never `| grep -q` (or `-qx`, `-qF`, `head`) after a writer whose output may be long: let grep read to the end, `| grep -e <pattern> > /dev/null`, or capture first (`out=$(<writer>)`, then `grep -q ... <<< "$out"`).
- Test with an input larger than a pipe buffer. tmp/remote/console-store-selftest.sh's section "get's kind under pipefail" gives two commits whose build.zig is too large for a pipe - Crane's own build.zig at e20821daf, and 600 KB whose first line names repl-exe - and fails against the `-q` form (4 checks) and passes against the fix.

**Takeaway**: **Under `set -o pipefail`, `| grep -q` is a bug whenever the writer can outrun the pipe: grep matches, the writer dies of SIGPIPE, and the match reads as a failure. Grep to the end, and test with an input larger than 64 KB.**
