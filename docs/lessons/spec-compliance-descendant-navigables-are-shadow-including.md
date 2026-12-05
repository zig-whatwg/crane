# Spec Compliance: Descendant navigables are shadow-including - only window.length's list is not

**Date**: 2026-12-05
**Lesson**: Every walk over a document's frames that HTML specs as "child navigables" or "descendant navigables" (unload, destroy, the back/forward cache's keep, beforeunload, abort, find by name, waking a frame's parser) must reach the frames in shadow trees and every frame inside them; Crane's walk was the "document-tree child navigables" list, which only window.length, window[i] and named access mean.

**Why**: HTML has two lists. "Document-tree child navigables" takes the navigable containers among a document's *descendants*, in tree order - shadow trees left out - and serves window.length, window[i] and NotRestoredReasons' children. "Descendant navigables" takes "all *shadow-including* descendants of document that are navigable containers, in shadow-including tree order", and every teardown and visit of a page's frames is specced over it. A frame in a shadow tree is a child navigable of its container document's navigable like any other: its parent is the container's node navigable, so it is on `BrowsingContext.children`. The code that walked the navigable tree (destroyWindowDocuments, `discard()`'s `close()`) reached it; the code that walked the document (dom.navigables.inclusiveDescendantDocuments -> childNavigablesOf -> collectContainers, `node.children()` only) did not.

**What Happened**: GitHub #121: after navigating a tab from reddit.com to nytimes.com, reddit's devvit frames (nba-hub, nhl-goalpost, nba-scores...) kept running and logging. Lane unload1's first agent could not reproduce it locally: every frame stopped at the commit, so two hypotheses fell. It then found the gap by reading: frames in or under shadow trees heard no pagehide or unload, and their documents were never destroyed. They stopped only because destroyWindowDocuments clears every descendant's timers and aborts its fetches, and discard() closes them. The red tests showed more:
- The back/forward cache kept a page without its shadow-tree frames. Their timers were cleared at the store, so they came back dead.
- A removed iframe's shadow-tree frames heard no unload.
- No beforeunload reached a shadow-tree frame.
- A shadow-tree frame whose parser waited on its container document's script-blocking style sheet was never woken when the sheet loaded.
- An object element in a shadow tree read as showing its fallback, so an embed inside it loaded.

The live measurement (a scratch-traced release daemon, reddit.com then MCP navigate_page to nytimes.com) then showed two things:
- Every one of reddit's six devvit frames sits in a shadow tree.
- Why they "kept running": with the agent thread saturated by the reddit page (GitHub #131/#119), the nytimes navigation's response was processed 60-70 s after it started, and the commit came 83 s after the start in one run and not within 73 s in the other. Until a navigation commits, HTML keeps the old page and its frames running, and the frames ran about 290 tasks in that window. navigate_page gave up after 12 s, so the tab still showed reddit, and list_console_messages still returned reddit's messages.

After the commit nothing of reddit ran: its 9 leftover tasks were dropped as gone, and it made no fetch and logged nothing. The reported activity was the late commit, and HTML-correct.

**Fix**: `dom.navigables.childNavigablesInAllTreesOf` walks a document with tree_helpers.ShadowIncludingWalk. inclusiveDescendantDocuments, style_sheet_loading.blockingMayHaveEnded and embedded_content.showsNavigable use it. childNavigablesOf and documentTreeChildNavigables stay document-tree for window.length and window[i]: Chrome, Firefox and Safari all pass shadow-dom/leaktests/window-frames.html. Tests: tests/html/unload1_shadow_frames_test.zig (the cache, removal, beforeunload, destroyed documents, the style sheet wake, the object, a window.length guard), tests/html/unload1_navigated_away_frames_test.zig, and crane/unload1-shadow-tree-frames-unload.html.

**Takeaway**: **Before walking a document's frames, find which list the spec step names. "Document-tree child navigables" leaves shadow trees out. "Child navigables" and "descendant navigables" never do. A frame that "stops anyway" is not proof that a teardown reached it: count its unload. And before calling activity after a navigation a leak, find when the navigation committed: the old page legitimately runs until then.**
