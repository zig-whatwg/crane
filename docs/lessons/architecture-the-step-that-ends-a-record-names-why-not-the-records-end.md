# Architecture: The step that ends a record names why, not the record's end

**Date**: 2026-12-16
**Lesson**: When a teardown reports why something ended, the step that ends it passes the reason, because the teardown can only read state its caller has not updated yet.

**Why**: HTML "set the ongoing navigation" ends the replaced navigation before its step 3 stores the new value. Crane's navigation record worked out its abort reason inside its own destroy, from `integration.ongoing_navigation`. At that moment the ongoing navigation was still the record's own ID, so the record concluded it had been stopped.

**What Happened**: The C API suite (GitHub #521) waited for NAVIGATION_ABORTED with the reasons the observer defines. A navigation that the page or the embedder replaced, one that a traversal replaced, and one whose tab closed were all reported `stopped` (GitHub #531). Nothing had ever emitted `superseded` or `navigable_gone` from those paths: `reportAborted` could tell them apart only after step 3 ran, and by then the record was gone.

**Fix**: `endNavigationFor(list, id, reason)` sets `record.abort_reason` before destroying the record, unless an earlier step already named a reason (a canceled beforeunload). Each caller passes what it knows:
- "set the ongoing navigation" passes `superseded` when the new value is a navigation or a traversal, and `stopped` when it is null;
- the abandon hook (the navigable going) passes `navigable_gone`;
- a traversal's direct "set to traversal" and a back/forward cache restore pass `superseded`.
The derivation inside `reportAborted` remains only as a fallback for records that end by themselves.

**Takeaway**: **A reason derived inside a destructor reads the world as it was before the change that caused the destruction; have the causing step pass the reason in.**
