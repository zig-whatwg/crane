# Spec Compliance: A reserialized token must come back with the same type flag

**Date**: 2026-12-14
**Lesson**: Text that Crane serializes and parses again (a rule's prelude, a pending-substitution value, selectorText's input) must round-trip token by token, type flags included: an "unrestricted" hash serialized as an identifier comes back as an "id" hash.

**Why**: CSS Syntax 3 §9 makes round-tripping the only requirement of serialization, and notes that "a <hash-token> with the "unrestricted" type flag may not need as much escaping as the same token with the "id" type flag". CSSOM's "serialize an identifier" escapes a leading digit (`1` as `\31 `), and an escape starts an ident sequence - so `#1` serialized that way is `#\31 `, an "id" hash. Selectors 4 accepts only an "id" hash as an <id-selector>.

**What Happened**: css/css-syntax/ident-three-code-points.html failed 2 of 8 at main: the style sheet's `#1 { red }` and `#-2 { red }` styled id="1" and id="-2". The selector parser rejected a non-"id" hash correctly; the rule never reached it as `#1`. src/css/rules.zig's Serializer, which turns every rule prelude back into text for the selector parser, wrote a hash as `'#' + identifier(name)`. The same serializer gave custom property values and @supports preludes their text, so script read `#\31 ` where the author wrote `#1`. A three-browser probe (Chrome 157, Firefox 161, Safari 27.0) answered `#1` for every script-visible string, and refused `#1` as a selector everywhere (lane blk10).

**Fix**: serialize a hash's name by its own type: an "id" name as an identifier (unchanged), an "unrestricted" name with only the escapes any name needs (`Serializer.name(raw, is_id)`). Before changing a shared serializer, list its callers and probe the script-visible ones in the three browsers.

**Takeaway**: **A token serializer is correct only if parsing its output gives back the same tokens - type flags included; when an invalid selector "works", look at the text between the tokenizer and the selector parser.**
