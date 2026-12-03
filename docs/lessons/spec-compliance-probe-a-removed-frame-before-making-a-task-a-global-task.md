# Spec Compliance: Probe a removed frame before making a task a global task

**Date**: 2026-12-03
**Lesson**: Naming a task's global (HTML "queue a global task") makes a removed frame's task drop and a cached page's wait; that is what browsers do for most tasks, but not for a step a browser runs synchronously, so a three-browser probe of the removed-frame case comes before each conversion.

**Why**: HTML 8.1.7.1 says a task whose document is not fully active never runs, and "destroy a document" step 5 removes it. A spec algorithm that "resolves the promise in parallel", read through HTML 2.1.1, is such a task. But a browser that does the work at once settles the promise before the frame can go, so its result is the opposite of the spec text's literal reading.

**What Happened**: Lane queuetask1 converted CSSStyleSheet.replace()'s way back to a global task given the sheet's relevant global, as HTML 2.1.1 reads. Its removed-frame test then expected the promise never to settle. A probe (Chrome 157, Firefox 161, Safari 27.0; one page, each case removed and kept) settled a removed frame's replace() in all three: Blink resolves at once (css_style_sheet.cc `CSSStyleSheet::replace`, `ToResolvedPromise`). The same probe showed that no browser fires the load event of `document.close()` in a frame that has already loaded, even when the frame is kept: that test case tested nothing. The other cases matched the conversion: unhandledrejection, import() and an inline module script are dropped in all three, and the empty-src script error event and the securitypolicyviolation of a blocked inline script by Chrome and Safari (Firefox fires both). A first CSP case, eval() called from the parent, was useless: Safari fires nothing for it even in a kept frame, and Crane fires nothing either.

**Fix**: replace() keeps its document-less task, with the probe cited (golden rule 2: the browsers agree, no newer spec). Its test pins the browsers' answer. The load case was removed.

**Takeaway**: **Before a site's task names its global, run the removed-frame case in Chrome, Firefox and Safari, with a kept-frame control: a browser that does the step synchronously keeps it out of the event loop, and a control that no browser passes means the case itself is wrong.**
