# Workflow: A version bump is one edit only if nothing names the next version

**Date**: 2026-12-15
**Lesson**: lint-version-literals is red at the bump whenever any file already spells the NEW version, whether in Crane's own example comment or in another program's version string that happens to match. A tag-equals-zon check also accepts a `-dev` tree released under its own `-dev` tag.

**Why**: The lint looks for the CURRENT version's core (`X.Y.Z`) and token (`Crane/X.Y`), which change at every bump. A literal that is harmless at 0.1.0 becomes a failure at 0.2.0-dev. An allowlist entry for another program's `0.2.0` is the opposite trap: it is used while Crane is 0.2.0-dev or 0.2.0, and goes stale (an entry that allows nothing fails the lint) at the bump after that. Either way the bump stops being the one edit docs/releasing.md promises. Separately, `releaseVersion` only checked that the tag named build.zig.zon's version. `v0.2.0-dev` on a 0.2.0-dev tree is a valid release tag (`channelOf` accepts any `v<semver>`) and matches exactly, so `crane_release release v0.2.0-dev` would have published main's development tree.

**What Happened**: ver02 moved main to 0.2.0-dev after v0.1.0. Two literals were already in the tree. One was rel01's own comment in tools/release/targets.zig, which quoted `"0.2.0-dev"` as its example of a development version. The other was `web-test-runner-jasmine 0.2.0` in a tools/fw_matrix comment. The rel01 tests that pin the version-derived strings (UA token, UA-CH, CDP product, MCP, WebDriver, libcrane, the CLI's version line, the WPT runner's browser_version) all derive from `build_options`, and none needed a change.

**Fix**:
1. Examples and fixtures use the fixture version (9.8.7, 9.9.0-dev), never Crane's next one.
2. Another program's version that collides with Crane's is reworded so it does not spell the core (`web-test-runner-jasmine (0.2.x)`), not allowlisted: an allowlist line keyed to the current version is a failure waiting at the following bump ([ruling ver02-2]).
3. `targets.releaseVersion` refuses a version whose pre-release starts with `dev` (`error.DevelopmentVersion`), even when the tag names it exactly; a release candidate (`-rc.1`) stays releasable.

**Takeaway**: **Before writing a version in a comment or fixture, ask whether it is the version Crane will be at the next bump: if it is, the bump is two edits. Use 9.8.7, or a spelling that is not the core.** A release check must refuse the development marker itself, not only a mismatch with the tag.
