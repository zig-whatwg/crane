# Spec Compliance: Probe what a canceled event stops, not only that it fires

**Date**: 2026-12-17
**Lesson**: When engines agree that an event fires, also probe the case where a listener cancels it. Engines can fire the same event and disagree on what canceling it stops, and that disagreement is the decision the lane has to make.

**Why**: A cancelable event's cancellation is part of the contract a page relies on. The spec names one default action, but an engine can hang more work behind the same dispatch. Probing only the uncanceled path finds where the event goes in the order, and says nothing about what the event controls.

**What Happened**: GitHub #593 said Chrome fires beforeinput "insertLineBreak" on Enter in an `<input>`, and Crane fired none. The lane's probe page logged every event, ran each case once as is and once with a listener that canceled the beforeinput, and drove each browser headless with trusted keys (Chrome through CDP Input.dispatchKeyEvent, Firefox through WebDriver BiDi input.performActions, Safari through safaridriver on a pool Mac):
- Chrome 159 and Firefox 161 fire the event in the same place: after keypress, before change and the implicit submission, with no input event.
- Canceled, they split. In Chrome, Enter stops there: no change and no submission. Blink's key-binding command dispatches beforeinput first and returns "handled" when it is canceled, so the textInput "\n" that leads to HTMLInputElement::DefaultEventHandler's change and SubmitImplicitly never comes. In Firefox, change and the submission happen anyway. TextEditor::HandleKeyPressEvent dispatches beforeinput inside InsertLineBreakAsAction but leaves the keypress un-prevented, so HTMLInputElement::PostHandleEvent submits.

A fix written from the issue text alone would have picked one of these by accident. With the canceled case in hand, the ruling (bin1-1) chose Chrome's model on the merits. Pages that cancel the event expecting Enter to do nothing work in it, and pages written for Firefox stop a submission through keydown or submit, which it honours too.

**Fix**:
1. In a probe page, give every cancelable event under study a second run whose listener calls preventDefault() on it.
2. After the canceled run, also log what a later step does (here, the blur), so you see whether the canceled action was dropped or left pending.
3. Read each engine at the point where it dispatches the event and follow what runs when the dispatch reports canceled.

**Takeaway**: **"Every engine fires it" is half the answer: probe the canceled case too, since what a cancel stops is where engines differ and what pages depend on.**
