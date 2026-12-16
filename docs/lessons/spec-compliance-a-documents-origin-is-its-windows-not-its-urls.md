# Spec Compliance: A document's origin is its Window's, not its URL's

**Date**: 2026-12-15
**Lesson**: To compare a link with the document it is in, take the document's origin from its Window (the relevant settings object's origin), never by parsing the document's URL: an `about:srcdoc` or `about:blank` frame inherits its creator's origin, and its URL's origin is opaque.

**Why**: HTML gives a srcdoc document, and an initial or `about:blank` one, the origin of the document that made it ("determining the origin"); the URL `about:srcdoc` has an opaque origin of its own. A comparison through the URL calls every link in such a frame cross-origin, and every one of its sites different.

**What Happened**: Lane md1's link dump (--html-dump=links, GitHub #465) first serialized the origin of `document.URL` for `same_origin` and `same_site`. Its `--html-with-frames` test put a link to `https://md.test/in-frame` in a srcdoc frame of an `https://md.test` page and expected `same_origin: true`; the record said false, because `about:srcdoc` parsed to the opaque origin `null`.

**Fix**: `links.zig` `originOf`: the document's Window (`Document.defaultView`) and its `origin` getter (WindowOrWorkerGlobalScope), which answers the settings object's origin; the URL only for a document with no Window. The same holds for any check of "is this link the page's own": compare with the document's origin, as the browser's own security checks do.

**Takeaway**: **A document's URL names where it came from, not whose it is: for its origin ask its settings object, or srcdoc and about:blank frames turn same-origin links into cross-origin ones.**
