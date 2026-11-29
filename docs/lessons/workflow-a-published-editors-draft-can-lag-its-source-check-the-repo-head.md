# Workflow: A published Editor's Draft can lag its source - check the repository head

**Date**: 2026-11-28
**Lesson**: Before relying on a cached spec, compare it with the spec's source at the repository's main head (index.bs, or the source file its build reads), not with the published page: the page is whatever the last successful deploy built.

**Why**: A W3C or WICG Editor's Draft at https://w3c.github.io/<spec>/ is served from the repository's gh-pages branch, which a CI deploy updates after each merge. When a deploy does not run, the page keeps an older build while the source moves on, and nothing on the page says so (its "Editor's Draft" date can even read as recent).

**What Happened**: Lane loaf1 compared specs/w3c/long-animation-frames.md (fetched 2026-11-26 with specs/get from the published page) with the published page again at the start of the batch: byte-identical, so it was taken as current. The integrator then found create script entry point step 6 already fixed in index.bs. The repository's gh-pages branch stopped at a20994d935 (the merge of PR #43); the merge of PR #44, b3beb0e056 - script initiated set only when true, record task end time's new reset step, the 5 ms threshold now inclusive, script entries made when the entry is queued - never deployed. The lane had implemented, and argued a deviation for, a bug the source had fixed five weeks earlier.

**Fix**:
1. Find the source and its head: `gh api repos/<org>/<spec>/commits?per_page=3` (main) and `gh api repos/<org>/<spec>/branches/gh-pages` (what is published). A gh-pages commit older than main's means the page lags.
2. Build the source: index.bs through the W3C spec generator (`curl https://www.w3.org/publications/spec-generator/ -F type=bikeshed-spec -F file=@index.bs`), then `specs/get file://<the built html> <dir>` - as the cache's own commit, naming the source commit.
3. Diff the old and new text algorithm by algorithm (a sentence-level diff: collapse whitespace, split at sentence ends) and check every implemented step against the new text.

**Takeaway**: **The published page is a build, not the spec: check gh-pages against main, and refresh the cache from the source at main's head.**
