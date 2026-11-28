# Testing: A legacy-encoded Crane test spells non-ASCII as escapes

**Date**: 2026-11-28
**Lesson**: A Crane test whose document declares a legacy encoding (`<meta charset=windows-1252>`) must be pure ASCII on disk: write `'å'` in the script, never the character.

**Why**: The file-writing tools write UTF-8. A literal `å` becomes the bytes C3 A5, which a windows-1252 document decodes as `Ã¥` - and the test then measures the double encoding (`%C3%83%C2%A5`), not the behaviour it names. The Write tool even turned a typed `å` escape into the literal character.

**What Happened**: Lane blk8's red run of crane/blk8-query-encoding-open-history.html failed every case with `?q=%C3%83%C2%A5`, including the two UTF-8 cases that should already have passed - the clue that the input, not Crane, was wrong. Rewriting the file with the escapes (and checking it with `LC_ALL=C grep -c '[^ -~<TAB>]'`, which must print 0) gave the real red: `%C3%A5` where `%E5` was expected.

**Fix**: After writing a legacy-encoded test, convert every non-ASCII character to a `\uXXXX` escape (a two-line Python rewrite), and assert in the test that `document.characterSet` is the encoding it declares.

**Takeaway**: **In a test that declares a legacy encoding, a case that should pass but fails with mojibake means the test file's bytes are wrong - keep such files ASCII and escape the rest.**
