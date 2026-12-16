# Workflow: A Markdown file under src/ is a lane file to merge_gate, not docs

**Status** (2026-12-16, lane mgfix2): superseded. merge_gate counts Markdown under src/ as docs unless a build step reads it (workflow-markdown-under-src-is-docs-to-merge-gate-unless-a-build-step-reads-it.md).

**Date**: 2026-12-16
**Lesson**: merge_gate's DOCS class is `docs/**`, `.claude/rules/**` and any `*.md` OUTSIDE `specs/`, `src/` and `tests/wpt*` (tools/merge_gate.zig, "When evidence at tree E counts for tip T"). A README under `src/` (src/devtools/README.md, src/AGENTS.md) is a lane file: a commit that touches it after the gates voids every piece of evidence taken before it, exactly as a code change would.

**Why**: The rule keeps prose that agents read as rules (src/**/AGENTS.md) and design notes next to code in the lane's own diff, so a merge of main that changes them is seen. The price is that a "docs-only" edit there is not docs-only to the gate.

**What Happened**: Lane cdp2a had every gate green at 0c7c3441e (both native gates, verify, the A/B and both cost windows standing by an evidence-stands ruling), then added a requested design note to src/devtools/README.md as a "docs-only" commit and merged main's docs. merge_gate refused all of it: "differs from the tip in src/devtools/README.md (a file the lane changes, changed again after the evidence)".

**Fix**: Put late design notes in docs/ (a lesson or a docs/ page) when the gates are already run, or add them to the src/ README before the gate round; otherwise ask main for an `evidence-stands` line per evidence tree, or revert the hunk.

**Takeaway**: **After the gates, only files under docs/ (and *.md outside src/, specs/, tests/wpt) are free to change; a README under src/ voids the evidence like code.**
