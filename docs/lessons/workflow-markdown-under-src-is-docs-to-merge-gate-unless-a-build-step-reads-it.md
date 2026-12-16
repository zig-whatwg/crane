# Workflow: Markdown under src/ is docs to merge_gate unless a build step reads it

**Date**: 2026-12-16
**Lesson**: merge_gate counts a `*.md` path under `src/` as DOCS - it voids no evidence - unless some `.zig` file at the evidence's tree or the tip names it in an `@embedFile("...")` (resolved against that file's directory) or build.zig (or a file it imports by path) names it by path. Then it is a lane file again, as code is.

**Why**: The old rule (`*.md` outside specs/, src/ and tests/wpt*) treated every Markdown file under src/ as code because src/ may embed one. That was right for the few files a build reads and wrong for the rest: READMEs and AGENTS.md files that only people and agents read.

**What Happened**: cdp2a had every gate green, then added a design note to src/devtools/README.md as a "docs-only" commit. merge_gate called the README a lane file changed after the evidence and refused every piece of it; main needed two `evidence-stands` lines ([ruling cdp2a-7]). The first lesson on it (workflow-a-markdown-file-under-src-is-a-lane-file-to-merge-gate-not-docs.md) told lanes to put late notes in docs/ instead.

**Fix**: lane mgfix2 made the read the test: `mdReadsAt` finds every `@embedFile` target at a tree with `git grep -l`, plus build.zig's text, and `Context.isDocs` asks it at both the evidence's tree and the tip. Read at either end keeps the file a lane file. The A/B and cost base checks (`docsOnlyBetween`) and a train's disjointness still use the path-only rule, which counts every src/ file as code: stricter, and no lane has needed them looser.

**Takeaway**: **A Markdown file under src/ is free to change after the gates unless a `.zig` file embeds it or build.zig names it; embedding a README is what makes it code, so do not embed one you mean to keep editing.**
