# Workflow: The pool scripts' working copy is the live pool - stage every edit and rename it in

**Date**: 2026-12-14
**Lesson**: tmp/remote is not a source tree that gets deployed later. Every lane's next `crane-remote.sh` and `crane-pool.sh` runs the file as it stands now, so an in-place edit lands under jobs that are already running. Edit a staging copy and rename it over the original.

**Why**: bash reads a script by byte offset as it runs. Rewriting the same inode (a python `open(p, 'w')`, `>` redirection, an editor that truncates) shifts every byte after the edit under each running instance. When that instance's current command returns, it resumes at its old offset in the new text. A sourced file (`pool-lib.sh`, `pool-wq.sh`) is read whole when it is sourced. A file piped to a host on stdin (`pool-probe.sh`) is read fresh each time. Only a file bash *executes* (`crane-remote.sh`, `crane-pool.sh`) has this hazard, but those are the files that run for hours.

**What Happened**: Lane sched1 added one 116-byte line before `pool_place_build` in `crane-remote.sh` with an in-place python rewrite at 1:07 PM ET. Six lane jobs were inside the long `ssh ... <<'REMOTE'` command at that moment. On their return they would have resumed inside the heredoc's tail: `-name ... -delete 2>/dev/null` (command not found, silenced), then `exit "$rc"`. That skips `copy_after`, so a `--copy-to` copy would silently not happen with exit 0. It also skips the ssh-255 reattach. The same edits also made the new placement code live for every lane on the Mac about an hour before its planned rollout.

**Fix**:
1. Edit in `tmp/<lane>/stage/<file>` (or a temp file in the same directory), run `bash -n`, then `mv -f` it over the original. A running instance keeps the old inode it opened. BSD `sed -i ''` also writes a new file and renames it, but a python rewrite does not.
2. If the damage is done, `mv` cannot reach the running instances, because they hold the damaged inode. Repair that inode in place: restore the original bytes up to the furthest point any running instance has read (`pgrep -P` tells you which command each one is in). Then add padding (a comment line exactly as long as the shift) at the resume point, so the old offsets and the new offsets both land on whole lines of the original code.
3. Give a new behaviour its kill switch (a file, e.g. `pool/noscore`) before the code goes in, so that "live early" can be switched off in one step.

**Takeaway**: **In tmp/remote, saving IS deploying: stage, `bash -n`, rename - never rewrite a script in place while anything runs it.**
