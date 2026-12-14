# Debugging: A full walk counted by its input names the input; trace who moved the input before you blame the hooks you expect

**Date**: 2026-12-13
**Lesson**: Counting each full-document style walk by which cached-style input moved tells you which input moved. It does not tell you which code moved it. Log every writer of that input before choosing a fix. Also check whether the update's own path reads its inputs after everything that can move them, or a walk counted as local will resolve the whole document.

**Why**: A style key input such as the tree version or the generation has many writers. The invalidation hooks you expect to see firing are only some of them. A precheck that brings one input up to date (the sheets version) but not a sibling (a sheet's contents version) leaves a lazy rebuild to happen inside the walk. The update reads unchanged inputs and takes the local branch. Its first resolution then rebuilds and moves the generation, so the walk is a full one, and it is counted as local.

**What Happened**: Lane walk2 (GitHub #427) counted nytimes.com's full walks by cause. Three to four per load were `tree`: the DOM tree version, less the changes the invalidation handled, had moved. A scratch census logged every attribute, child-list and text change the invalidation left document-wide. The windows of most `tree` walks held none of them. A second census logged the other writers of the tree version (refcount's form association, DOM move, adoption). Each of those windows held exactly one adopted element and one adopted comment: `nodeDocumentChanged` moves both documents' tree versions for every adopted node, and no style hook marked the move handled. An adopted node is always out of the tree, so the fix counts those moves as handled (Blink restyles nothing on adoption either).

The same census showed "marked" updates of 330-350 ms, each with a generation move 0.5 ms after it started, then a short "full" one. Insertions into a document sheet with insertRule had moved its contents version but not the sheets version, which was the only version recalculateStyles checked before reading its inputs. The first resolution in the walk rebuilt the sheets. Moving the sheets version on every sheet change put the rebuild first. That is Blink's order too: UpdateActiveStyle runs before the recalc.

**Fix**:
1. Count every full walk by the input that moved, in every build (update_counts.zig). Check that no input can move without a recorded cause: a source scan pins that the generation moves in exactly one place.
2. When a cause looks wrong, log every writer of that input with a timestamp, not just the hooks you expect. A census that finds nothing in a window has found that the writer is elsewhere.
3. Check that every input the walk keys on is brought up to date before the update reads its inputs. A "local" update whose duration matches a full walk means something moved the key under the walk.

**Takeaway**: **The cause counter names the input; the trace of its writers names the code. And an update that reads its inputs before everything that can move them walks the whole document while its count calls it local.**
