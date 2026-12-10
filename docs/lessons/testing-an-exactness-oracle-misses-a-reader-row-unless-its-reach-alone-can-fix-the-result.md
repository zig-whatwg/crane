# Testing: An exactness oracle misses a reader row unless the row's reach is the only thing that can fix the result

**Date**: 2026-12-09
**Recurrence** (2026-12-10, lane stylerecalc1 batch 7, the chain oracle): batch 7's oracle for the serial chain put children that inherit a non-inherited value explicitly (`border-top-color: inherit`) under every parent. That flag stops a parent from keeping its serial, so it was set on every parent and no parent ever kept one. Two readers that sameForChildren missed - a lone `legacy` justify-items, and an animation's `inherit` keyframe - could therefore never leave a stale child. The oracle passed at the old code, and the FULL A/B found both (17 subtests in 13 files). With half the parents free of explicit-inheritance children, it failed at the old code on the keyframe steps. A reader whose own path turns the optimisation off must not sit beside the readers it should check.
**Lesson**: An oracle that compares incremental styles with a full recompute after each attribute change checks a reader row only when the stale style is in a place nothing else re-resolves. Crane always re-resolves the changed element. When the element's own style changes, the serial chain also re-resolves its whole subtree. A whole-document fallback such as a generation bump covers everything. So each row needs a rule that lands outside all of those: a following sibling, a `:has()` anchor above the element, or the element itself as an anchor for a state its descendants take from it.

**Why**: A pseudo-class row ("`readonly` drives `:in-range`") is never needed for the element's own `:in-range` rules: the element is invalidated whatever the row says. The row matters only for a rule that reads the state from another element:
- `:in-range + span`, a sibling;
- `:has(> :in-range)`, the parent as an anchor;
- `#a:has(:heading(1)) ~ #x`, where the element is the anchor for its descendants' state.

A fixture made only of subject rules (`:in-range { ... }`) and descendant rules (`:link span`) passes with the row deleted. Two kinds of attribute need care:
- One that restyles its own element through the UA sheet (`href` via `:link`, `dir` via `[dir]:dir(rtl)`). The serial chain covers its subtree.
- One whose change also bumps the document's style generation (form controls' `notifyDynamicStateChanged`: checked, type, a fieldset's disabled). That covers every element.

**What Happened**: In lane stylerecalc1 batch 6 (#131, [ruling stylerecalc1-13]), the reader table replaced the whole-document fallback for attributes. The oracle set, changed and removed every attribute in HTML's attribute index on the elements the index names. Drop-one probes showed blind rows:
- **xml:lang**: caught once SVG rules read it.
- **link and dir**: passed until the fixture had `:link + map`, `:dir(rtl) + span` and a dir=auto ancestor.
- **table**: the cell hints are UA selectors that Features already model, and the cellpadding hint is #238.
- **slot**: Crane has no `:has-slotted`.
- **checked, type and fieldset disabled**: the generation bump covers them (cause C, batch 7).

The oracle then passed. The FULL A/B still lost 31 subtests in three files that put the state inside `:has()`:
- `heading-pseudo-class-in-has-with-headingoffset.html` and `heading-pseudo-class-in-has-with-slot-reassignment.html`: headingoffset had no row at all. Even with a row, `#ancestor:has(:heading(1)) ~ #x` needs the changed element treated as an anchor, because the walk started at its parent.
- `input-in-range-in-has-with-readonly.html`: readonly's row lacked `:in-range` (Blink HTMLInputElement::ParseAttribute -> InRangeChanged).

The oracle had no `:has()` rule and no `:heading()` rule. Its `input` cases also targeted only the first input, a text field that has no range.

Adding them named lang, xml:lang and headingoffset, but not readonly. readonly also drives `:read-write`. With `:has(> :read-write) + span` in the sheet, readonly's `:has()` walk re-resolved the input's fieldset and every control in it, whatever the row said about `:in-range`. `:read-only + b` reached the input's next sibling the same way. The oracle named readonly only after two changes: `:has(> :read-write)` was dropped, and `:in-range ~ i` was added to read past the next sibling.

**Fix**:
1. For each pseudo-class group, give the fixture rules that read it from somewhere else:
   - a sibling: `:x + span`;
   - the parent as a `:has()` anchor: `:has(> :x)`;
   - a sibling of that anchor: `:has(> :x) + span`. For a state the descendants inherit, the changed element is itself that anchor.
2. Target an element where the state applies (the number input for `:in-range`, a heading under the `*` targets for `headingoffset`). An attribute case on an element the state does not apply to tests nothing.
3. Make the oracle name every mismatch before failing. The full recompute after each step leaves styles current, so one missing row cannot hide another.
4. Name the anchor's type in each `:has()` rule (`div:has(...)`, `fieldset:has(...)`). An untyped `:has()` makes every element an anchor, the form among them. Its walk then re-resolved the form whatever the form-owner row said, and the drop-one probe a-form passed until the rules were typed.
5. Keep two groups that one attribute drives from sharing a reach: with a `:has()` rule or a `+` rule on each, one group's walk re-resolves what the other group's row should have reached.
6. When a drop-one probe still passes, find what covers the row. If it is a fallback that a later batch will narrow (the serial chain, the generation bump), write that down beside the row.

**Takeaway**: **A reader row is exercised only where its reach is the sole thing that can fix the result: a sibling, a `:has()` anchor, or the element as an anchor for its descendants' state. Put each pseudo-class in those positions in the oracle's sheet, on an element the state applies to, before trusting the oracle's pass.**
