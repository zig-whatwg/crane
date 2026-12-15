# Workflow: A gitlink is set from a resolved id, never a typed one

**Date**: 2026-12-15
**Lesson**: `git update-index --cacheinfo 160000,<id>,tests/wpt` takes any 40 hex characters and checks nothing: a mistyped id becomes a gitlink to a commit that does not exist, and every fresh clone's `git submodule update` fails at that main. Set a gitlink only from `$(git -C tests/wpt rev-parse <ref>^{commit})`, confirm `git -C tests/wpt cat-file -t` says `commit`, and compare it with the lane tip's own gitlink (`git ls-tree <tip> tests/wpt`) before committing the merge.

**Why**: The integrator resolves the WPT submodule conflict by hand at each merge that carries Crane tests (each lane commits them on a fork branch, and fork main moves under it). update-index is plumbing: it records the id it is given, so a typo is only caught by the next person who checks out that commit.

**What Happened**: Merging lane ss473 (2026-12-15, main 91a0099f4), the integrator typed the WPT fork commit's full id after its 9-character prefix, cfd3f3795. The typed id matched only in its first nine characters and named no object. Lane ss473 noticed within minutes by comparing main's gitlink with its tip's and fork main's; main fd03a45c7 set it to the resolved cfd3f3795089a6f1ccc3bd92b152be8d91519cf4. The two earlier gitlinks that night (937d6f07e, 43cda4f98) had been copied from rev-parse output and were checked afterwards: both exist.

**Fix**:
1. `R=$(git -C tests/wpt rev-parse <fork ref or short id>^{commit})`; `git -C tests/wpt cat-file -t "$R"` must print `commit`.
2. When the merged tip already points at the right fork commit, `[ "$R" = "$(git ls-tree <tip> tests/wpt | awk '{print $3}')" ]`.
3. Only then `git update-index --cacheinfo 160000,$R,tests/wpt`; after the merge commit, `git ls-tree main tests/wpt` and `cat-file -t` once more before pushing.

**Takeaway**: **A gitlink is whatever 40 characters you give update-index - resolve it with rev-parse and check it is a commit, never type it.**
