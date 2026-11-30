# Workflow: Probe an about:blank document by DOM insertion, not document.write

**Date**: 2026-11-29
**Lesson**: A probe of a popup's about:blank document must change that document with DOM calls such as createElement and appendChild. `document.write()` runs document.open(), which gives the document the opener's URL, so the probe ends up measuring an http: document.

**Why**: HTML's document.open() steps set the document's URL to the entry document's URL. Once the probe has written into `window.open('about:blank').document`, that document is no longer about:blank, and every scheme-dependent behaviour (icons, the default /favicon.ico, CSP inheritance) answers for the opener's scheme.

**What Happened**: Lane icon2's first probe wrote `<link rel=icon href=...>` into a popup's about:blank document with document.write. Firefox fetched the icon, and the report showed the popup's location as `http://127.0.0.1:47355/`, not `about:blank`. The re-run appended the link with `w.document.head.appendChild(l)`. The popup stayed about:blank, and both Chrome 158 and Firefox 161 still fetched its icon (tmp/plans/icon2-evidence/probe/chat2/, out-ff-47370/). The same first probe had a second bug: the blob: case put the blob document's HTML, including a `</script>`, inside an inline script. That ended the outer script, so the case never ran in any browser.

**Fix**: For a document whose URL decides the behaviour under test, report `location.href` together with the result, and change the document only through DOM calls. When an inline script carries HTML as a JS string, escape every `</` as `<\/`.

**Takeaway**: **A probe proves the state it reports: read back the document's URL beside every scheme-dependent result, and never use document.write on the document under test.**
