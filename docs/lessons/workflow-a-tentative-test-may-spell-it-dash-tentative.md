# Workflow: A tentative test may spell it "-tentative." and slip past the blanket rule

**Date**: 2026-12-05
**Lesson**: tools/wpt_subset.py's blanket exclusion matches `.tentative.` and `/tentative/` only, so a test named `...-tentative.https.sub.html` joins the worklist with a new directory unless you read the generated list.

**Why**: WPT's convention is `.tentative.` in the file name or a `tentative/` directory, but upstream does not enforce it; a file whose name ends `-tentative.https.sub.html` is tentative by its author's intent and by its content, and the blanket pattern does not see it.

**What Happened**: Lane clip1 added `clipboard-apis/` to the 0.1 worklist (GitHub #125). The regenerated list carried 38 files; six were `clipboard-apis/permissions-policy/clipboard-{read,write}/...-tentative.https.sub.html`, testing the Chrome-only Permissions-Policy clipboard features whose `.tentative.` siblings the rule had dropped. Reading the diff of tests/wpt_0_1_worklist.txt line by line caught them before the commit.

**Fix**: An EXCLUDE row for the directory (or the exact files) with its reason - here `('clipboard-apis/permissions-policy/', 'tentative Permissions-Policy clipboard features (Chrome only); queue 230')` - and regenerate. Then grep the new entries: `git diff tests/wpt_0_1_worklist.txt | grep -i tentative`.

**Takeaway**: **After a worklist regeneration that adds a directory, grep its new lines for "tentative": the blanket rule only sees the dotted spelling.**
