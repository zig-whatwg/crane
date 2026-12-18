# Testing: A fuzz models the engine's reports only as far as a real-path test pins them

**Date**: 2026-12-18
**Lesson**: A fuzz that stands in for the engine's change reports, a fixture calling the layout's `invalidate`, must send exactly what the engine sends, no less and no more. Pin each report it models with a test through the engine's real path, and model nothing that test does not prove.

**Why**: A fixture that sends fewer reports than the engine is stricter than reality. It finds cases the engine can never produce, and each costs an analysis, a ruling, or a flaky gate. A fixture that sends more hides the case it was meant to find. Only a test through the DOM and the style invalidation shows which reports really go out.

**What Happened**: Lane geo7 (GitHub #584, #606) ran version-3 fuzz searches. Seed 0x870029610bb44bb on Linux and 0x65ef452a382ebdb5 on macOS failed with "a stale style". In one batch an element went display: contents to block with an `.inherited` report (the fuzz changed a child's font size with it), and the child moved to another parent. By the read the child was not the element's child any more, so nothing rechecked it. Real Crane cannot produce this: style/invalidation.zig childListInvalidation calls markInserted for every element inserted under a connected parent, and markInserted reports `.style` to the layout. The fixture's insertion sent only `.inserted`. Main ruled a fuzz version 4 with that report (geo7-8), on the condition that a DOM-side test first proves Crane sends it: tests/html/geo7_insertion_attach_test.zig, "an element inserted or moved under a connected parent is reported .style ...". That test covers an inserted subtree (its root reported, the elements under it not), a moved element, a child of a display: contents parent, and parents whose display changes in the same batch. Hours later net10's macOS gate on main failed the version-2 random fuzz with launcher seed 0x1c1c8063b9d1ef: round 45, seed 0x946b36fdf9752650, the same gap. Version 2 reports a move as `.tree` on both parents and nothing else. So every gate's kit suite carried a latent flake of the fixture's own making.

**Fix**:
1. Before trusting a fuzz failure, check that the engine can send its batch. Find each report the batch needs and the code that sends it, such as markInserted for an insertion's `.style`.
2. Write the real-path test that pins what the engine sends: which nodes, which reasons, and what it does not send (here: no `.style` of their own for the elements under an inserted one).
3. Model exactly that in the fixture, behind a version or a flag, so old replays keep their exact reports (`Fuzz.inserted_style`; version 4).
4. Move the random rounds of every version onto the faithful model. A random test on a stricter model is a flake in every gate.

**Takeaway**: **A fuzz's fixture is a claim about what the engine reports: prove each report through the engine's real path, model no more and no less, and move every random version onto the proven model.**
