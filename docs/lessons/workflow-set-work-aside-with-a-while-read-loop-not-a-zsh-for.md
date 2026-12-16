# Workflow: Set work aside for a red commit with a while-read loop over a file, never a zsh `for` over a variable

**Date**: 2026-12-16
**Lesson**: To commit failing tests ahead of an implementation already in the working tree (no `git stash`), write the changed paths to a file, copy each with `while IFS= read -r f`, check every copy with `cmp`, and only then `git checkout` the paths.

**Why**: The Bash tool runs zsh, and zsh does not word-split an unquoted parameter: `FILES=$(git status ...); for f in $FILES` runs once, with `f` holding every path and its newlines. A command substitution IS split, though, so `mkdir -p tmp/aside/$(dirname $f)` received one argument per line: some named files that already exist, and one created a stray directory.

**What Happened**: Lane md1 set its batch-3 implementation aside to commit a second set of red tests. The first attempt's `for f in $FILES` loop failed at `mkdir`, and because the steps were joined with `&&` nothing was checked out and no work was lost; it left `tmp/md1/impl-b3/README.md/` as a directory. The second attempt read the list from a file with `while IFS= read -r f`, compared each saved copy with `cmp -s` before `xargs git checkout --`, and restored the files once the red job had been placed (its sync done).

**Fix**:
```bash
git status --short | awk '$1=="M"{print $2}' > tmp/aside.txt
while IFS= read -r f; do mkdir -p "tmp/aside/$(dirname "$f")" && cp "$f" "tmp/aside/$f" || exit 1; done < tmp/aside.txt
while IFS= read -r f; do cmp -s "$f" "tmp/aside/$f" || exit 1; done < tmp/aside.txt && xargs git checkout -- < tmp/aside.txt
# commit the tests; start the red job; once it is placed, copy back the same way
```

**Takeaway**: **In zsh, `for f in $LIST` is one iteration: loop over a file with `while IFS= read -r`, chain with `&&`, and `cmp` every saved copy before anything checks the originals out.**
