# Testing: A srcdoc frame's initial about:blank is already complete - wait for the frame's load event

**Date**: 2026-12-04
**Lesson**: A test that waits for `iframe.contentDocument.readyState === 'complete' && body` can stop waiting while the frame still shows its INITIAL about:blank, and the steps it then runs in that document are thrown away when the srcdoc document replaces it.

**Why**: An iframe is created with an initial about:blank document, which is complete and has a body at once. Its srcdoc (or src) document arrives later and replaces it in the same Window. A wait on the document's state cannot tell the two apart: `contentDocument.URL` is still "about:blank", and the iframe has fired no load event yet.

**What Happened**: Lane queuetask1's removed-frame tests (tests/html/qt1_scripting_tasks_test.zig, and three frame tests of qt1_global_task_test.zig) waited that way. Two kept-frame controls failed for that reason alone. import() never evaluated, because the graph started in about:blank was dropped with it. A CSP violation never fired, because about:blank has no `<meta>` policy. Both were reported as Crane divergences and their cases dropped, before lane docclose1 found the wait (its diag4: URL "about:blank", 0 load events when the wait ended). With the load-event wait, both controls passed at main.

**Fix**: Wait as a page waits for its frame. Add a `load` listener in the same script that inserts the iframe (a srcdoc iframe fires no synchronous load for its initial about:blank, so it cannot miss the first load), then wait for `frameLoaded && f.contentDocument.URL === 'about:srcdoc'`.

**Takeaway**: **Before a test runs steps in a frame, wait for the iframe's load event and check the frame's URL: a complete document with a body may be the initial about:blank, and a control that fails there is a wrong test, not a browser divergence.**
