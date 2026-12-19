# Testing: A selector that counts siblings counts the changed element too

**Date**: 2026-12-18
**Lesson**: `:nth-child(An+B of S)` counts the element's inclusive siblings that match S. When its compound sits left of a combinator, a change to a name in S changes the changed element's own match. That reaches the elements under it, not only its siblings and their subtrees. An exactness oracle whose changes land on ancestors finds this; per-relation tests that each change only a sibling do not.

**Why**: invalidation.zig noted the names in S with a sibling relation only (`any_siblings`, plus `sibling_subtree` when the compound is not the subject). The element that changed is invalidated as a subject. It keeps its serial when its own style comes out equal, so its subtree kept its cached styles, including those whose rules now matched or stopped matching through it.

**What Happened**: Lane inv1's ancestor oracle (tests/html/inv1_read_context_test.zig) toggled classes on a section, its cards, spans, hosts and slotted elements. Each round was followed by a geometry read, and every element's computed values were compared with a full recompute. At main 9177faac7 it found a stale `outline-color` under `.zn > .card:nth-last-child(2n of .active) .meta` at step 43 of one seed and step 59 of another. The card that took `.active` kept its serial, and its `.meta` kept the old value. stylerecalc1's seeded oracle already had `div:nth-child(odd of .c) i`, but it never caught the gap: another rule's relation to the same class covered that fixture (lesson testing-a-drop-one-probe-passes-when-another-invalidation-class-covers-the-same-fixture.md). This is GitHub #623.

**Fix**: In an ancestor position, the names in S also take the compound's own relation (`ancestor`). Their descendant set then holds the rule's subject, so the walk reaches exactly the elements under the changed one that the rule can style. Blink invalidates the whole subtree there, with a TODO to narrow it to the compound's features (rule_invalidation_data_visitor.cc).

**Takeaway**: **Any selector that counts or compares siblings - `:nth-child(of S)`, `:nth-last-child(of S)` - includes the element itself: a name in it reaches that element's own subtree when the compound is left of a combinator. Test it with changes on the element itself, under rules no other relation covers.**
