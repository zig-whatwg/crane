# Debugging: A wrong value on the control element points at the UA sheet

**Date**: 2026-12-11
**Lesson**: When a test's control element has no attribute and no author style, and it still computes the wrong value, the cause is below the feature under test: look for the user agent rule that should give it that value.

**Why**: Presentation-attribute tests compare an element that carries the attribute with a control element that does not. The control's value comes from the UA style sheet alone. When the control is wrong, every attribute-side fix is beside the point, and it can look as though the attribute's mapping is the open work.

**What Happened**: ci1-svg-presentation.html's "An invalid overflow hint leaves the nested SVG UA declaration in effect" failed from 2026-10-23 on. It was filed under SVG presentation hints (GH #253). Its first assertion is about the control: a nested svg with no overflow attribute must compute overflow hidden. Crane gave visible because it had no SVG user agent rules at all. src/dom/style/ua_sheet.zig parsed only HTML's sheets. Row 117 was to add SVG 2 §6.8's sheet and never did. A three-browser diag of 34 SVG elements also showed that the browsers do not apply the spec sheet verbatim:
- all three add foreignObject to the overflow list;
- none applies the spec's `display: none !important` list;
- Chrome and Safari make text and foreignObject blocks.

**Fix**: Lane conf3 (ruling conf3-2) added src/dom/style/svg.css, made of the rules all three browsers apply and the Chrome + Safari majority rules. It is parsed after html.css into the same UA rule set. The rules the browsers leave out are listed in the file with the reason for each. A unit test checks that the SVG element names are filed in the UA rules under the SVG namespace.

**Takeaway**: **Read a failing presentation test from its control element first: if the element with no attribute is already wrong, the missing piece is the user agent rule, not the attribute mapping.**
