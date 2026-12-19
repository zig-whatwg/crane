# Debugging: std.json's Scanner.skipValue of a closing token is unreachable, and peekNextTokenType can name one

**Date**: 2026-12-19
**Lesson**: Between an array's items or after an object's value, `Scanner.peekNextTokenType` reports a `}`, a `]` or the end of the input as `.object_end`, `.array_end` or `.end_of_document` without checking that it closes what is open, and `Scanner.skipValue` on any of those is `unreachable` - a panic in a safe build - so code that peeks, finds no value it wants, and skips, crashes on malformed or truncated JSON.

**Why**: std.json's Scanner.zig `skipValue` switches on `peekNextTokenType()` and marks the three closing types "Attempt to skip a non-value token" as unreachable; in the `post_value` state the peek looks at the byte alone. Valid JSON never reaches the branch, so every test of well-formed input passes.

**What Happened**: Lane snap2 kept batch 1's scanner reader of getFullAXTree answers as the reference for a new structural reader, and fuzzed both with one byte flipped inside skipped values. The reference panicked in `skipValue` (Scanner.zig:291) from `readProperties` -> `enterObject`: `more()` had peeked a token that was not `]`, so the loop called `enterObject`, which skipped what it peeked - a closing token. The same peek-then-skip pattern reads a user-named `.heapsnapshot` file's `node_types` (heap_snapshot.zig `parseTypesArray`).

**Fix**: Before skipping, map `.object_end`, `.array_end` and `.end_of_document` from the peek to a parse error (ax_tree.zig `ScannerReader.valueType`); in an item loop, treat anything but `]` that cannot start a value as an error, never as an item.

**Takeaway**: **Never call `Scanner.skipValue` on a token you only peeked as "not what I wanted": check that it can start a value first. Fuzz a JSON reader with byte flips, not only with valid generated documents - only malformed input reaches the panic.**
