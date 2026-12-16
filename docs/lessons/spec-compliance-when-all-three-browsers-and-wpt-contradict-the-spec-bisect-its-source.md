# Spec Compliance: When all three browsers and the WPT contradict the spec, bisect the spec's source

**Date**: 2026-12-15
**Lesson**: A spec step every browser and its own WPT disagree with is often a regression in the spec text itself - a later rewrite that put back what an earlier PR removed - so read the spec's commit history before calling it a browser split.

**Why**: Spec rewrites move whole sections; a step an earlier PR deleted can come back with the moved text, and nobody notices while every browser keeps the fixed behaviour and the WPT keeps testing it. The cached copy in `specs/` can also be older than a revert upstream.

**What Happened**: Lane conf2 (GH #483). `location.search = "ÿ"` in a windows-1252 page: the HTML spec's Location search setter step 5.3 says "with ... the relevant Document's document's character encoding", Crane did that, and Chrome, Firefox and Safari all send UTF-8 (location.sub.html "location.search", 5/5 each). The WPT commit "Make location.search always expect UTF-8" pointed at whatwg/html#8309 (merged 2022-09-22, all three engines in favour), which had removed the encoding. Bisecting `source` over the 1,213 later commits (raw file at each midpoint, 11 fetches) found the 2022-10-31 "Navigation and session history rewrite" (0a97a81da7) put it back; filed as whatwg/html#13448. The same day, style-set-cssText.html contradicted the cached cssom.md ("parse a block's contents"): upstream had switched back to "parse a list of declarations" (w3c/csswg-drafts 5823c7a7c3, 2026-10-13), two weeks after the cache.

**Fix**: Before golden rule 2's "browsers differ from the spec" branch: (1) `gh api "repos/web-platform-tests/wpt/commits?path=<test>"` - the commit that set the expectation names the spec PR; (2) `gh api "repos/<spec repo>/commits?path=<source file>&since=<that PR's date>"` and bisect the raw source for the step's text; (3) refresh the cached spec when upstream moved (its own commit). Cite the PR, the regressing commit and the upstream issue in the code comment.

**Takeaway**: **A spec step that all three browsers and the WPT reject is a spec bug until the spec's own history says otherwise - find the PR that fixed it and the commit that undid it.**
