# Spec Compliance: A Chrome pass can come from when its frame learns of focus

**Date**: 2026-11-28
**Lesson**: When Chrome passes a WPT file that waits on something no statement of the page makes, probe whether the pass depends on harness timing - here, when Chrome's renderer learns that its frame has focus.

**Why**: Blink and WebKit give an editable document its first caret only when the frame's focused/active state changes (FrameSelection::FocusedOrActiveStateChanged -> SetSelectionFromNone). Chrome's renderer learns of frame focus by IPC some time after the page starts, so a page that turns designMode on at DOMContentLoaded gets a caret (and a selectionchange) a task later; a page that turns it on after load, already focused, gets none. Crane's tabs have system focus from creation, so Blink's mechanism, reproduced exactly, never fires there.

**What Happened**: editing/crashtests/designMode-caret-change.html (Chrome PASS, Firefox PASS, Safari TIMEOUT) waits for a selectionchange after designMode = "on". The brief took it as a missing selectionchange. Two headless Chrome probes split it: designMode at DOMContentLoaded -> caret at BODY:0 a task later; designMode 500 ms after load (hasFocus() true) -> no caret, insertHTML returns false. Gecko places its caret when the editor initializes for the newly editable document (HTMLEditor::InitEditorContentAndSelection, then MaybeCollapseSelectionAtFirstEditableNode). The integrator ruled for Gecko's whole behaviour (the result majority, reached by a real shipping mechanism), and refused a hybrid of Gecko's trigger with Blink's caret position: getSelection().anchorNode tells them apart.

**Fix**: Probe the page in Chrome twice: as the test runs it, and with the step moved after the page is focused. If the result changes, the pass is timing, not a mechanism to copy. Find the browser whose mechanism reaches the result deterministically, and implement all of it - trigger and outcome from the same browser.

**Takeaway**: **A browser's pass can be harness timing: probe it with the timing moved before copying its mechanism, and never mix one browser's trigger with another's outcome.**
