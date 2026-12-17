# Workflow: release notes come from the merge commit, not from a rewrite at publish

**Date**: 2026-12-17
**Lesson**: The one person who knows what a merge means to a user is whoever writes its merge commit; the nightly's notes are that text, grouped, not a summary built afterwards from subjects.

**Why**: Merge subjects carry lane names, ruling ids and process words, so a tool that "cleans" them can only drop most of them ("Changes for #465", "Other: 3 changes"), and a model asked to summarize the leftovers drifted from the facts. On 2026-12-16 and 12-17 the notes were rewritten by hand into New, Breaking, Performance, Correctness and Fixes, each time after a flat list had been published.

**What Happened**: tools/release/changes.zig wrote "Merged changes" as one details list. The hand-written notes of 12-16 and 12-17 were the bar, and they took an hour each, written from the same merge messages the integrator had just read.

**Fix**: The merge commit carries `Release-note-category:` and `Release-note:` trailers in public text (docs/releasing.md, "The release notes"). `changes.render` groups them in category order, joins batches that share a lead, leaves `Internal` out, and sends a merge without a usable trailer to "Other changes" with a WARNING line in the nightly's log. The same guard that cleans subjects (`changes.leaks`) refuses a note that names a lane, a ruling, a host or a path, both at the merge (`merge_gate --check-message=<file>`) and at publish. A gate that reads a lane tip cannot check a message that does not exist yet: the check runs on the drafted message.

**Takeaway**: **Write the public text where the knowledge is, at merge time, and make a missing piece loud in the log; a summarizer that runs later can only lose information.**
