# Architecture: A revived tab is not on its initial empty document - restore its history, and clear the flag the placeholder carries

**Date**: 2026-12-14
**Lesson**: When a crashed tab is brought back with the session history the browser kept, the new traversable shows its initial about:blank as a placeholder, and that document must stop counting as "initial about:blank". Otherwise HTML's "navigate" step 13 turns the first navigation into a replace of the restored current entry. Restore the entries in full, ids included. Only the entry being reloaded starts afresh.

**Why**: Chrome keeps a tab's NavigationController past its renderer. After a crash it still has every entry: the same ids, each entry's PageState with its classic state and navigation API key, and the last committed one. It also keeps the frame's "is on initial empty document" as false. Crane's revived tab is a new top-level traversable: it gets a new initial about:blank document and a new initial entry. Restoring the entries into it is half the job. The other half is the placeholder's flag. While the flag is set, Page.navigate replaces the restored current entry, where Chrome pushes after it. The Chrome 157 probes give the exact behaviour (wpt-results/lanes/crash420/evidence/probe/):
- **result2-chrome-navnav.txt**: one, two, three, back to two, crash, Page.navigate four gives one, two, four at index 2 with activation "push". Back to two then has its state and key.
- **result2-chrome-keys.txt**: Page.reload gives the reloaded entry a new navigation API key and a null history.state. Its getNavigationHistory id is kept and its transition becomes "reload". The other entries keep their keys.
- **result2-chrome-navhistory.txt**: navigateToHistoryEntry is a back_forward traversal.
- **result2-chrome-navcurrent.txt**: navigateToHistoryEntry to the current entry is answered {} and does not revive the tab.

**What Happened**: Lane crash420 B3 (GH #420; [rulings crash420-7, -8]). B1 revived a tab by loading its URL anew, so the tab came back with a history of one entry. B3 added these pieces:
- `JointHistory.saveTopLevel` runs on the crashed Browser's thread and is kept in `CrashKeep.Tab.history`.
- `JointHistory.restore` runs in the new tab before any navigation. It keeps ids, steps, records and keys, and gives new document-state ids.
- `RestoreCurrent.afresh` is used for the reload.
- `document_lifecycle.clearInitialAboutBlank` is installed by Document and called only from Browser.createTab's restore path.

The reload's navigation timing type came out as "reload" with no change to the timing code: HTMLIFrameElement's `navigationTimingTypeOf` calls a population whose target is the entry it leaves a reload. That is Chrome's answer. The spec's "apply the history step" 12.8.1 would say back_forward for an entry with no document, and the spec does not model a crash. One state cannot be carried: a history state with an attachments sidecar. Its file handles end with the crashed Browser's platform state, so it is saved as null, the same as Chrome's blob-less PageState. Only the traversable's own entries are saved: joint_history drops a child's entries along with its parent's document. Chrome keeps them; that work and Page.backForwardCacheNotUsed are 0.2, with the bfcache work.

A second trap: the first version started the reload inside the tab's creation, held, as B1 held its URL navigation. But "a traversal's or reload's population is never held" before its fetch (HTMLIFrameElement startFetchUnlessHeld: the apply running it waits for it). So the request could go out before the sessions' page halves attached, and the B2 state test, which expects Network.requestWillBeSent, went FLAKY in a full run. The tab is now created with the history only, and the revive's own task (ReviveReloadTask) reloads it after the attaches, as Page.reload reloads a live tab.

**Fix**: tests/devtools/crash420_reload_after_crash_test.zig "B3" (three tests, pinned to the probes) and tests/html/navigation/crash420_saved_history_test.zig (save, restore in full, afresh, prune).

**Takeaway**: **A revived tab is a new traversable but not a new tab: restore the kept history in full, ids included, and clear the placeholder's "initial about:blank" so the first navigation pushes. Take each detail (which entry starts afresh, what is answered while still crashed) from a probe, not from the spec, which has no crashes. And start what revives the tab after its sessions attach: a reload or traversal cannot be held before its fetch.**
