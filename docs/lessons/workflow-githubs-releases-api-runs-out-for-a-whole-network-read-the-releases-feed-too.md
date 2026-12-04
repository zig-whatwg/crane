# Workflow: GitHub's releases API runs out for a whole network; read the releases feed too

**Date**: 2026-12-03
**Lesson**: A script that finds a release through `api.github.com` without a token fails for everyone behind the same address once 60 requests an hour are spent; `https://github.com/<owner>/<repo>/releases.atom` lists the same tags (pre-releases included) and is not counted against that limit.

**Why**: GitHub limits unauthenticated REST calls per IP address, not per user. An office, a CI pool or a build farm behind one NAT shares the 60 requests, and other tools on the network (`gh` without auth, package managers, other installers) spend them too. The API's `releases/latest` also skips pre-releases, so a nightly needs the list.

**What Happened**: Designing the one-line nightly installer (`install`, lane nightly1), the first `curl https://api.github.com/repos/zig-whatwg/crane/releases` from this Mac answered 403 `API rate limit exceeded` with `x-ratelimit-remaining: 0` - the Mac had never called it in that hour; other traffic from the same address had. `releases.atom` answered at once with every tag (`nightly-2026-12-01..03`, the toolchain and V8 pre-releases).

**Fix**: Ask the API first (it is the documented interface, and a `GITHUB_TOKEN` raises the limit - pass it through a header file, `curl -H @file`, never on the command line), and when it fails or names no tag, read the tags from the feed's `releases/tag/<tag>` links. The installer's tests point both at fixtures and cover the fallback (tests/release/install_test.zig, "GitHub's API unavailable").

**Takeaway**: **Never depend on unauthenticated api.github.com alone in something users run: its limit is per network, and it is often already spent.**
