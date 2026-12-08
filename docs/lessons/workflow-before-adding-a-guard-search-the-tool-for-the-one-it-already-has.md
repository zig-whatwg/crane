# Workflow: Before adding a guard, search the tool for the one it already has

**Date**: 2026-12-08
**Lesson**: Before building a check that a tool should refuse something, search that tool's source for the refusal; it may already exist under another name.

**Why**: A guard asked for in the middle of an incident sounds new. But the risk it names has often come up before, and the guard for it may already ship under a name that differs from how the incident describes it. A second guard then duplicates the first, drifts from it, and adds its own false refusals.

**What Happened**: An E2E crash report from a build made in a home directory showed `/Users/<name>/...` in every symbolicated Sentry frame. The request was to make the nightly refuse to publish a program or debug file holding `/home/` or `/Users/`. The lane measured the published nightly (no such path: it builds under `/opt/crane`), then wrote `package.homePath` / `fileHomePath`, tests, and a call in `buildTarget` before archiving. The dry run's own log then showed what was already there: `scan: <asset>: N files, none names this build machine (8 strings looked for)`, twelve times. `tools/release/scan.zig` (queue 242) has scanned every file of every asset since 12-01 for the builder's home, its user name and the pool's directory names, and `build-target` refuses an asset that holds one. That is a stricter check than the generic prefixes, and it has fewer false refusals. The new guard was reverted.

**Fix**:
1. Before designing a check, grep the tool for the thing it would refuse and for the words its log would print: `grep -rn "home\|user\|builder\|refuse" tools/release/`, and read the last real run's log for lines that already report it.
2. If a guard exists, the question is whether it covers the new case. Answer that with a measurement (this one: 0 home paths in the 12-08 nightly's 8 files; the dry run's 12 `scan:` lines). Extend the existing guard only if the measurement shows a gap.
3. Document the guard where readers look (here docs/releasing.md), so the next request finds it.

**Takeaway**: **The run's own log is the cheapest search: a guard that already runs prints a line every time.** Read the log and grep the tool before writing a second guard.
