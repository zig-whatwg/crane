# Performance: A std.json.Value parse costs over a hundred instructions a byte

**Date**: 2026-12-18
**Lesson**: Parsing a large JSON message into `std.json.Value` costs about 120-125 instructions a byte in a ReleaseSafe build: every string is copied, every object is a hash map, and everything the reader never looks at is built too. Read a large message the caller knows the shape of in one pass with `std.json.Scanner`, keeping only the fields it reads and skipping the rest.

**Why**: `Value.jsonParse` asks the scanner for `.alloc_always` whatever the options say, so no string points into the input; each object is a `StringArrayHashMap` with a Wyhash of every key; and in ReleaseSafe every allocation is also filled (`undefined` is written as 0xAA). A projecting reader pays the scanner's tokenizing alone - about 42 instructions a byte here - and leaves strings without escapes in the text (`.alloc_if_needed`).

**What Happened**: Crane's MCP take_snapshot is a CDP client of the page: it asks for Accessibility.getFullAXTree, whose answer is 7.1 MB on the documentation page and 23 MB on a saved Wikipedia article, every named node carrying name `sources` Puppeteer's AXNode never reads. The client parsed every message into `std.json.Value`; that parse was 887 M instructions of the 1,197 M the snapshot paid over the tree (lane snap2, GitHub #618). `Client.callText` keeps the answer's text and `ax_tree.readAnswer` reads it into Puppeteer's AXNode fields: take_snapshot went from 2,780 to 2,208 M instructions a warm call, with the same text byte for byte.

**Fix**:
1. Keep the message's text (here: an answer known by the id Crane's encoders write first, `SessionLink.responseId`, the full parse kept as the fallback for any other form).
2. Read it with `std.json.Scanner` and `nextAllocMax(.alloc_if_needed)`: the keys you need, `skipValue` for the rest; parse a nested value you need whole with `std.json.Value.jsonParse` on the same scanner.
3. Keep the text alive as long as anything read from it, and copy out what outlives it (lesson debugging-a-leaky-json-parse-aliases-its-input-unless-it-allocates-always.md); test it under a poisoning allocator.
4. Read a wrong type as the original reader did (JavaScript's undefined, for Puppeteer), and pin every string escape against std.json's own decoding.

**Takeaway**: **Never build JSON values of a megabyte message to read a few fields of it: scan it once for those fields, skip the rest, and leave the strings in the text.**
