# Spec Compliance: WebDriver's Find starts at the document, not the document element

**Date**: 2026-12-09
**Lesson**: Find Element(s) is specified to start from "the current browsing context's document element", but chromedriver and Firefox start from the document. That changes what a selector can match.

**Why**: The step calls `querySelectorAll()` on the start node. On the document element, `:scope` is that element, and an element is never its own descendant, so `:scope` and `html` match nothing. On the document, `:scope` matches the root element.
- testdriver-extra.js sends `[":scope"]` for an element with no id whose root is not its document (a detached element). So every browser's WPT run of html/dom/aria-element-reflection-labelledby.html resolves that selector to the document's root element (docs/lessons/testing-wpt-testdriver-selectors-can-test-the-wrong-node.md).

**What Happened**: Lane vendor1 moved test_driver's commands into Crane's shipped remote end (src/webdriver), so the runner's element lookup became WebDriver's Find Elements (GH #283). Following the text would have made that `:scope` lookup fail in Crane alone. Before choosing, the lane read the drivers:
- chromedriver (chromium/src chrome/test/chromedriver/element_util.cc FindElementCommon) passes no root to Selenium's find atom. That atom roots at `bot.getDocument()` (SeleniumHQ/selenium javascript/atoms/locators/locators.js: `var root = opt_root || bot.getDocument();`). Safari's WebDriver runs the same atoms.
- Firefox's remote/shared/DOM.sys.mjs `find_` sets `rootNode = container.frame.document`, and `startNode = rootNode` when none is given.

**Fix**: src/webdriver/remote_end.zig `find` starts Find Element(s) at the active document, with the evidence in a comment (golden rule 2: the browsers, not the text). Find From Element and Find From Shadow Root keep the element and the shadow root as their start nodes.

**Takeaway**: **When a WebDriver step names a start node, read the drivers' code before you implement it: chromedriver and Firefox both search from the document, and a test that passes in every browser can depend on that.**
