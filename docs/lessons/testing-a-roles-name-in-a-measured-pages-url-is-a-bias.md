# Testing: A role's name in a measured page's URL is a bias

**Date**: 2026-12-03
**Lesson**: Anything a benchmark harness shows the measured engine (the page URL, profile path, argv, working directory, environment) must be the same length for the tip and the base; the engine's role name in any of them is a systematic bias, not noise.

**Why**: perf_bench put the engine's name in each launch's token, which is in the page's URL (`?perf=crane.3.0` against `?perf=crane_base.3.0`). The base's document URL was therefore 5 bytes longer in every launch of every cost pair. Some of Crane's operations cost time that depends on the document URL. For example, an `<a>`'s `search` read: 5,000 reads take 15.0 ms with a short URL and 20.1 ms with the longer one. A row built on such an operation reads a constant tip/base gap that no code change made.

**What Happened**: Lane perfmove1 ran a base-vs-base pair (two `cp -Rp` copies of one console) to prove its new rows stable. `dom.dialog-modal` read 1.045 and `url.anchor-search-get` read 1.242, both with the two sides' launches apart. The first hypothesis was that the file copy mattered (physical placement). Swapping the copies between the two roles disproved it: the gap stayed with the role, not the file. The second hypothesis was the token in the URL. The same pages, each also run as a copy that calls `history.replaceState` to a fixed-length URL first, read 1.046 against 0.993 and 0.985 against 1.004. That confirmed it.

**Fix**: runner.zig `launchNames` builds the token and the profile directory from the pin's index (`e00`, `e01`), and starts a Crane console through `<profile root>/bin/e<NN>`, a link to its directory, so argv[0] and the working directory are one length too. The engine's name stays in the journal and the logs. A test asserts that a tip's and a base's URLs, profile paths, argv and working directory are byte-length-equal on every page kind and pass.

**Takeaway**: **When an A/A gap survives swapping the two binaries, look at what the harness hands each role, and give the engine nothing that names its role, not even by its length.**
