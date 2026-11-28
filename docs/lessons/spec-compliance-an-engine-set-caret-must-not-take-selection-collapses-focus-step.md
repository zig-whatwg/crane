# Spec Compliance: An engine-set caret must not take Selection.collapse()'s focus step

**Date**: 2026-11-28
**Lesson**: When engine code places a caret as a browser does on its own, do not call the Selection API's collapse(). It runs the browsers' editable-focus step, and that focus is something no browser does there.

**Why**: Crane's Selection.collapse() ends with the step Blink calls FrameSelection::SetFocusedNodeIfNeeded (html/selection_focus.zig, focusPosition): a script-set caret in editable content focuses its root editable element. That step is right when script calls collapse(). It is wrong when the engine itself puts a caret down, as Gecko's editor does when designMode makes a document editable (HTMLEditor::InitEditorContentAndSelection): Gecko collapses its own selection, and nothing gains focus.

**What Happened**: Lane blk9 gave a document turned to designMode its initial caret through interfaces.Selection.call_collapse(). That made designMode-caret-change.html pass. The A/B then showed editing/crashtests/designMode-document-will-be-blurred-by-focus-event-listener.html newly blocking (OK -> TIMEOUT; all three browsers pass it). The caret had focused the frame's body, so the test's later iframe.contentWindow.focus() fired no focus event, and test-wait never ended.

**Fix**: Set the range without the focus step: make a Range at the point, collapse it, and Selection.addRange() it. addRange() has no editable-focus step; selectionchange is still scheduled, and the selection keeps the range it takes. Release the range only if the selection did not take it.

**Takeaway**: **Selection.collapse() is script's operation and brings script's focus side effect: an engine-placed caret (an editor's initialization, a find) sets the range through a path with no focus step, as the browsers' editors do.**
