# Debugging: A Browser-end leak belongs to every file since that runner's last restart

**Date**: 2026-11-30
**Lesson**: In the WPT runner, a `heap leak: ... alive at the Browser's end` line is printed when a runner's Browser ends. A Browser lives across files and is restarted only after a TIMEOUT or ERROR file, a file that leaves a service worker registration, or at the runner's end. So the leak belongs to any file that Browser ran, not to the file named next to it.

**Why**: `tests/wpt_runner/main.zig` keeps one Browser for a runner process and deinits it only when `tally.status.restartsBrowser(...)`. The leak report is written to stderr unbuffered at that deinit, and the runner's own lines are buffered and flushed per file. In a 16-runner log the warning therefore lands right after the progress lines of the TIMEOUT/ERROR file that triggered the restart. The neighbouring `handle checked:` line is another process's.

**What Happened**: Lane icon2's first agent read the leak as currentSrc.html's, the `handle checked:` line that follows it, and ran that file alone ten times with no leak. The warning directly follows `[234/4618] ⏰ .../currentTime.html (10004ms)`, a TIMEOUT that restarted shard 3's Browser. That Browser had run shard 3's files 1-188 with no earlier restart (journal.shard3.jsonl, in completion order). Among them, #163 fetch/fetch-later/activate-after.https.window.js is the only one that puts a page in the back/forward cache. That cache is the mechanism a native test then reproduced deterministically, with the same leak lines (architecture-a-traversal-aborts-nothing-so-a-kept-page-is-aborted-when-it-is-destroyed.md).

**Fix**: To attribute a Browser-end leak:
1. Find the TIMEOUT/ERROR progress line right before the warning.
2. Find that file's shard journal (`grep -l <file> <out>/journal.shard*.jsonl`).
3. List the shard's records from its previous restart to that file: those are the candidates.
4. Narrow them by what the leaked block is (its `made at` site through addr2line on the frozen runner), then write a deterministic native test for the mechanism, rather than rerunning single files until the leak recurs.

**Takeaway**: **The file next to a Browser-end warning is not the leaking file. The candidates are every file that Browser ran since its last restart, and the shard journal lists them.**
