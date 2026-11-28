# Testing: A runner that scans markup as bytes misses a UTF-16 file's metadata

**Date**: 2026-11-28
**Lesson**: The WPT runner reads `<meta name=variant>` and `<meta name=timeout>` the way WPT's manifest does - after decoding the file - or a UTF-16 test runs unsplit at the default timeout and times out for a reason that is not Crane's.

**Why**: WPT's manifest (tools/manifest/sourcefile.py) parses an HTML test through html5lib, which decodes the bytes first; a byte order mark decides the encoding. Crane's runner scanned the raw bytes for `<meta`, and in a UTF-16 file every ASCII tag is interleaved with NUL bytes: no variant, no long timeout.

**What Happened**: Lane blk8 inherited html/infrastructure/urls/resolving-urls/query-encoding/utf-16le.html and utf-16be.html as TIMEOUT blockers. Their journal records ended at 9976 ms - the 10 s default, not the 60 s `timeout=long` the file declares - and their wptreport showed one unsplit run, while wpt.fyi ran 16 `?include=` variants each. The utf-8 and windows-125x copies of the same test timed out for a different reason (a geometry wait in one variant). The runner's XML path already decoded UTF-16 (parseXmlMetadata); parseHtml did not. Nine worklist HTML files carry a UTF-16 BOM.

**Fix**: parseHtml decodes a file that starts with FF FE or FE FF to UTF-8 (WTF-8, so a lone surrogate cannot fail it) before its scans; the content handed to the browser keeps its bytes. A unit test builds both byte orders. To prove such a runner change narrow, diff the parsed metadata of every worklist file before and after: only the BOM files may move.

**Takeaway**: **When a file's result is a timeout at exactly the runner's default, check that the runner saw the file's own timeout and variants before blaming the engine - and parse metadata as the manifest does, decoded.**
