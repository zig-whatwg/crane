# Workflow: A store's key is only as true as the caller that writes it

**Date**: 2026-12-15
**Lesson**: A store keyed by an identity (the pool Macs' console store, keyed by the git tree) records whatever key its write verb is handed, so that verb must refuse every caller whose key is not derived from the thing itself.

**Why**: merge_gate counts a release smoke run from the store only where the console's BUILD_INFO `tree=` is exactly the git tree that merges (lane gate3). That `tree=` was written by `console-store.sh put <tree40> <commit40>`, which kept zig-out/bin's console under any tree its caller named. Its two intended callers derive the key: `auto` gets the clean job's own tree from crane-remote's helper, and `ensure` gets git's tree of a main commit it builds in a worktree of that commit. Any other job command could have run `put` with a tree it only claimed to have built, and the store - and merge_gate after it - would have believed it.

**What Happened**: Lane gate3 (2026-12-14) made the store's `tree=` an input to merge_gate and queued the hole as a follow-up; lane hyg1 closed it. Two smaller traps turned up on the way:
- The script's help was `sed -n '2,49p' "$0"`, a fixed line range: the header had grown past line 49, so the help already omitted `count`'s description, `install` and the self-test line. Any line added to the header made it worse.
- `ensure` created its worktree in a hard-coded `main_root` (the main checkout's absolute path) while it resolved commits in `CONSOLE_STORE_REPO`, so the dry self-test could never run ensure's build path (the scratch commit is not in the real repo) - and had it been, the test would have touched the real repo's worktrees.

**Fix**:
1. The put code became an internal function (`keep_console`) that `auto` calls in-process; the `put` verb refuses (exit 2, `not kept: put ...`) unless the environment says `CONSOLE_STORE_PUT_FROM=ensure`, which only ensure's build job sets in its crane-remote command. The help says so.
2. The help prints the whole leading comment block (`awk 'NR > 1 && !/^#/ { exit } NR > 1' "$0"`).
3. `main_root=$REPO`, and the self-test runs `ensure` end to end on a dry Mac with a store mirror and a dry crane-remote.sh. A mutation check (ensure's command without the marker) fails exactly those checks; a grep for the marker in the script would have passed it.

**Takeaway**: **When a record's identity is what a gate trusts, the verb that writes it takes that identity only from callers that derive it, never from whoever runs the verb; test the trusted caller's whole path, not the text of its command.** The same holds one level up: `auto` still takes its tree from argv, so it is trustworthy only because crane-remote's helper is its one caller.
