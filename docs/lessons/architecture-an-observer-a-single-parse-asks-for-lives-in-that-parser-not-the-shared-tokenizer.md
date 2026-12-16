# Architecture: An observer a single parse asks for lives in that parser, not the shared tokenizer

**Date**: 2026-12-15
**Lesson**: State that only one kind of parse needs (a DevTools source-range or comment log) goes on that parse's own parser struct, never on `css.tokenizer.Tokenizer`: every property-value parse embeds a Tokenizer (`css.properties.Stream`), so one pointer there is 8 bytes on every value parse and trips the Stream's size guard.

**Why**: The tokenizer is the hot, shared layer under the rules parser, the value parser and every selector or descriptor read; `tests/css/om1_native_input_layout_test.zig` bounds `@sizeOf(css.properties.Stream)` at its NativeInput cost exactly so a feature does not tax all of them. Blink keeps its CSSParserObserver on the parser: CSSParserImpl holds `observer_`, and only when it has one does ConsumeBlockContents ask its token stream for each comment (`ConsumeCommentOrNothing`, then `ObserveComment`; css_parser_impl.cc at Chrome 157.0.8103.78). WebKit's inspector parses with an observer the same way (InspectorStyleSheet.cpp `StyleSheetHandler : CSSParserObserver`); Gecko keeps only a rule's line and column on the rule and re-lexes the text in its DevTools JavaScript (parsing-utils.js parseDeclarations) - in none of the three does the shared tokenizer carry inspector state.

**What Happened**: Lane cdp2a first recorded comments from `Tokenizer.consumeComments` through a new `comments: ?*CommentLog` field. The lane ran the devtools and source-range tests only; the Linux native gate failed tests-css at the Stream size guard (152 allowed, 160 measured).

**Fix**: The tokenizer is unchanged; the rules Parser holds `comments: ?*CommentLog` and its one token fetch (`Parser.consumeToken`) records the comments between the tokenizer's position before and after `next()` - "consume a token" consumes comments first, so they are the `/*...*/` runs starting at the old position.

**Takeaway**: **Put a one-caller observer on that caller's struct; and before the native gate, run the whole test directory of every source directory you touched (`zig build test -Dspec=<dir>`), not just your feature's.**
