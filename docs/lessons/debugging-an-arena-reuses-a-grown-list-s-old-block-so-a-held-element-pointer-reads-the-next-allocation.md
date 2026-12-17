# Debugging: An arena reuses a grown list's old block, so a pointer into it reads the next allocation

**Date**: 2026-12-16
**Lesson**: A `*T` into an ArrayList dangles after an append. Under an ArenaAllocator the old block is reused as soon as the list was the arena's last allocation, so the stale pointer reads whatever was allocated next: no crash in most runs, and garbage in a few.

**Why**: html_layout's box tree keeps its boxes in one `std.ArrayList(Box)` on the document's layout arena. `Builder.wrapInlineRuns` took `const parent = tree.get(index)` and then appended anonymous wrapper boxes in a loop. Each wrapper's style was `anonymousStyle(parent.style)`. Growth copies the list to a new block and frees the old one. An arena's free is a no-op except for its last allocation. When the box list was the last allocation, the old block went back into the arena, the next `arena.create(LayoutStyle)` landed on it, and `parent.style` read a field of that LayoutStyle as a pointer.

**What Happened**: The unit tests and almost every page passed. The full test's stylerecalc1_forced_read "seeds 5-8" fuzz (random insertions, so a block container gained a block among many inline runs) crashed with a general protection fault in `anonymousStyle`, reading `parent.visibility`. The launcher's report showed only the tail of the stack. Running the launcher's replay line with `--out=<file>` wrote the whole failure output to `<file>.log`, which named box_tree.zig:477.

**Fix**:
1. Copy what the loop needs (`parent_style`, `parent_element`) before the first append, and reach the parent through `tree.get(index)` for each write.
2. Audit the other builders for a `*Box` held across `append` (none in block or inline layout: they append fragments, never boxes).

**Takeaway**: **Never hold a pointer into a list across an append to that list. In an arena the stale read usually succeeds, so a test passes until an unlucky allocation order turns it into garbage. A fuzz test that inserts at random finds it.**
