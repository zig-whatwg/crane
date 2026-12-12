# Debugging: A nesting bound is every scanner on the path

**Date**: 2026-12-11
**Lesson**: When a nesting limit is ruled for a parser, every fixed-size stack the same input passes through first must use the same constant. A smaller ad hoc stack upstream rejects the input before the ruled bound is ever reached.

**Why**: Crane scans blocks in several places before the parser that owns the bound sees them: the @supports condition scanner, the declaration-value checker and if()'s argument splitter. Each scanner was written with a private stack (`closers: [64]` or `[128]`) to stay allocation-free. A bound ruled for one parser does not move those stacks with it, and nothing ties them together.

**What Happened**: In lane crash1 (2026-11-08), the user ruled Firefox's bound of 75 nested blocks for selectors (`selector.parser.max_nested_blocks`, and `css.rules.max_nested_blocks` for rules). selector() was set to count its own block: the support check starts the selector parser one block deep. Yet crash1-selector-depth.html's "selector() counts its own block" still failed in Crane: `CSS.supports("selector(" + 74 nested :is() + ...)` was false where Firefox 161 says true. The selector parser was never asked. supports.zig's `block()` scans the function's arguments first, and its 64-entry closer stack returned null at the 65th open block.

**Fix**: In lane conf3, `block()`'s stack became `[rules.max_nested_blocks]`, which puts the bound on the same constant the rule parser and the selector parser keep. A unit test hands the scanner a selector check that accepts everything, so the scanner alone answers. It is true at 74 nested :is() inside selector() and false at 75.

**Takeaway**: **A ruled bound is a constant, not a number: grep the path for every fixed-size stack (`closers: [`) that the same text crosses, and make each one read the constant.**
