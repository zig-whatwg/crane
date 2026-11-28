# Spec Compliance: A majority that fails the control file follows a shortcut, not the step under test

**Date**: 2026-11-28
**Lesson**: Before following a two-browser majority on one file, run its siblings - above all the control test - and read the engines' code: a majority that fails the control too is following a mechanism of its own, and adopting it moves every sibling.

**Why**: A file's failing assertion names the first step that differs, not the mechanism behind it. Two browsers can fail a specific test for a reason that has nothing to do with what the test varies, and the sibling files that hold everything else constant show it.

**What Happened**: resource-selection-pointer-insert-source.html and -remove-source.html blocked: Crane failed at x1, like Firefox; Chrome and Safari failed earlier, at "error events on c". The brief read the majority as "no error event on x1". The control file - no insertion or removal at all - showed Chrome and Safari failing at c too, and so did four more siblings Crane and Firefox passed. Blink's and WebKit's HTMLMediaElement explained it: after a fetched <source> fails, HavePotentialSourceChild() looks ahead without firing events, and finding no usable source goes straight to waiting, so trailing src-less sources never get an error event. On x1 itself all three browsers do what Crane does (a task, not the spec's microtask). Golden rule 2 still picked the Chrome + Safari mechanism, but at a cost of 5 passing subtests (control, insert-br, insert-text, remove-source-after, remove-text) - a net-negative trade that went to the user, who accepted it.

**Fix**: For a split on one file: (1) list the sibling files and every browser's result on each; (2) find the control; (3) read the engines' code for the mechanism that makes the majority fail; (4) count the passing subtests that mechanism would flip, and send a net-negative trade to the user before implementing it.

**Takeaway**: **The control file tells you whether the majority is answering the question the test asks - check it, and the engine code, before you implement "what the majority does".**
