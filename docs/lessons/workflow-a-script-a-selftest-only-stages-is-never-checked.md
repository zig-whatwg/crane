# Workflow: a script a selftest only stages is never checked

**Date**: 2026-12-09
**Lesson**: A selftest that stages a script, copies it into place and checks the copy, never runs it, so a script that does not parse passes. Give every script a selftest installs at least `bash -n`, and run it once for real before a window depends on it.

**Why**: The pool's selftest runs on dry hosts. It can test what `crane-pool.sh dryrun` does with a script: where it stages it, what command it queues, which host it picks. It cannot run the release build the script starts. So nothing in it ever parsed the script, and a syntax error passed every check.

**What Happened**: Lane drain1's `tmp/remote/release-dryrun.sh` printed `${CRANE_MAC_HOSTS:-(the tool's default)}` inside double quotes. bash reads the apostrophe in that parameter default as an unclosed single quote. The selftest's dryrun section was green: it checked that the staged copy equalled the source and that the queued command named it. The first real dry run, queued on server2 at about 2:20 PM ET on 2026-12-09, ended at once with "unexpected EOF while looking for matching `''". It cost a place in the queue and a second wait.

**Fix**: The default text lost its apostrophe. The selftest now checks `bash -n "$here/release-dryrun.sh"` beside the staging checks. That check was red against the broken script (198 passed, 1 failed) and green after (199/0).

**Takeaway**: **When a selftest only stages a script, it proves the staging, not the script: parse every installed script (`bash -n`), and avoid apostrophes in a `${var:-default}` inside double quotes.**
