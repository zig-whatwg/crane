# Spec Compliance: The URL parser takes a scalar value string - convert a DOMString at its entry, not in the parser

**Date**: 2026-12-15
**Lesson**: Crane holds DOMStrings as WTF-8, so a lone surrogate reaches the URL parser as ED A0..BF xx bytes, which it percent-encodes as they are; HTML's encoding-parse must convert its string to a scalar value string (U+FFFD) first - but the basic parser itself must not, because it also parses byte strings.

**Why**: URL 4.4: "The basic URL parser takes a scalar value string input." A binding's USVString argument arrives converted (new URL(), the URL setters), but an attribute's value (a.href, a reflected URL) is a DOMString. Fetch's Location header is a byte sequence the parser escapes byte by byte (`top.txt?\xff` -> `%FF`, redirect-location-escape.tentative.any.js), so converting inside the parser would turn a header's ED A0 80 into U+FFFD.

**What Happened**: Lane conf2 (GH #483): lone-surrogates.sub.html?encoding=utf8 read `?%ED%A0%80` where all three browsers give `?%EF%BF%BD`; the windows-1252 variant already passed, because percentEncodeAfterEncoding converts first for a legacy encoder while the UTF-8 fast path did not.

**Fix**: src/url/parser/api_url_parser.zig `encodingParseAndSerializeAgainstRecord` (every encoding-parse goes through it) copies the input and runs `infra.string.replaceLoneSurrogatesWtf8` when it holds an 0xED byte; the basic parser is unchanged.

**Takeaway**: **Convert to a scalar value string where a DOMString becomes URL input (HTML's encoding-parse), never in the byte-level parser that also parses headers.**
