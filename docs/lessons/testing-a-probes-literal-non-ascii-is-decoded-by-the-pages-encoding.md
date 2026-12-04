# Testing: A probe's literal non-ASCII is decoded by the page's encoding

**Date**: 2026-12-04
**Lesson**: Before reporting a string bug from a probe page, check the page's `document.characterSet`: a literal non-ASCII character in a page with no charset is decoded as windows-1252, not UTF-8.

**Why**: HTML's encoding sniffing falls back to windows-1252 when nothing declares an encoding: no BOM, no charset in the Content-Type, no `<meta charset>`. A `data:text/html;base64,...` URL has no charset unless one is written in it. So the UTF-8 bytes of "ÿ" (C3 BF) become two characters, "Ã¿". Every length and every round trip in the probe then measures the decoded string, not the one its author typed.

**What Happened**: Lane alloc2's leaks workload was a `data:text/html;base64` page with no charset. It measured `new Headers({"x-b": "ÿ".repeat(400)}).get("x-b").length` as 800 and reported "800 in Crane, 400 in browsers". The report became queue item 197 and GitHub #115, a ByteString conversion bug. No browser had run the page. Lane small9 traced the ByteString conversion in both directions and found it correct: fetch/api/headers/header-values.any.js already sent every byte 0x01..0xFF over the wire and back. It then ran the same page in Chrome 157 headless. Chrome also reports 800, `"ÿ".length` 2, and characterSet windows-1252. With `\u00ff` in the source, or `<meta charset=utf-8>`, Chrome and Crane both give 400. #115 was closed as not planned.

**Fix**:
1. In a probe, write non-ASCII as escapes (`"\u00ff"`), or declare `<meta charset=utf-8>`, and print `document.characterSet` beside the result.
2. Before calling a result "not what browsers do", run the same page in a browser: `"Google Chrome" --headless=new --dump-dom '<url>'` with the result written into the DOM.
3. Keep guards for the real contract anyway: tests/wpt/crane/small9-bytestring-latin1.any.js (escaped values through Headers, fetch() and XMLHttpRequest, 400 code units each way) and tests/v8/small9_byte_string_long_test.zig (the bytes on each side of the conversion).

**Takeaway**: **A probe tests the string the page decoded, not the one you typed: escape non-ASCII or declare UTF-8, print document.characterSet, and run the page in a browser before you file the difference.**
