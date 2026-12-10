# Testing: A hold a test asserts is checked against each engine's field and a collected control

**Date**: 2026-12-10
**Lesson**: Before a test asserts that one object keeps another alive across a collection, read the holding field's type in all three engines. Then probe each browser with a control: a removed object that nothing holds, collected in the same run. A result where the control survives says nothing about the hold.

**Why**:
- A spec says "has a previously focused element" and nothing about strength. The engines decide, and their decision is the field's type: Member or WeakMember in Blink, RefPtr or WeakPtr in WebKit, nsCOMPtr or nsWeakPtr in Gecko.
- A browser's "pass" on a GC test only means something if a collection actually ran and freed what it could free. TestUtils.gc() is a promise in Firefox, and a test that does not await it never collects there.
- Firefox did not even collect an awaited control in a minute.

**What Happened**:
- crane/dl1-dialog-focus.html (Codex row 85, 2026-10-19) asserted that a dialog's saved previous focus survives after script drops every reference.
- Lane rc7b made Crane's hold weak on 11-17, following WebKit's WeakPtr. The test then failed on main, and after Crane's tests joined the worklist it was a 0.1 gate failure (GitHub #251).
- Lane reach1 read the three headers:
  - Blink: `WeakMember<Element> previously_focused_element_`.
  - WebKit: `WeakPtr<Element> m_previouslyFocusedElement`.
  - Gecko: `nsWeakPtr mPreviouslyFocusedElement`.
- A background probe removed the saved element beside a never-focused control (tmp/reach1/probe).
  - Chrome 157 with --expose-gc and Safari 27 under allocation pressure freed both in the first round.
  - Firefox 161, with TestUtils.gc() awaited for 120 rounds over 60 s, freed neither. That is why its 4/4 on the file as written proved nothing about the hold.
- The test was wrong, and was rewritten:
  - close() restores focus to the saved element after it is removed and reinserted.
  - Once the control is collected, the dialog's saved element is collected too.

**Fix**:
1. For every hold a lifetime test asserts, cite each engine's field type in the test's comment.
2. In a browser probe, remove a control that nothing holds beside the held object. Collect until the control is gone, and only then read the held one. If the control never goes, report the browser as inconclusive, not as passing.
3. Await TestUtils.gc() and read WeakRefs from a later task: WeakRef creation keeps its target for the current job.

**Takeaway**: **A GC test's pass in a browser is evidence only if a control that nothing holds was collected in the same run; the hold itself is read from each engine's field type.**
