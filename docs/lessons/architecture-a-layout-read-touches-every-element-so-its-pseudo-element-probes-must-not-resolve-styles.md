# Architecture: A layout read touches every element, so its pseudo-element probes must not resolve styles

**Date**: 2026-12-16
**Lesson**: Once geometry reads lay out the whole document, every per-element question the layout source asks costs as much as one style resolution per element per read. "Does this element have a ::before, ::after or ::marker box?" has to be answered from the bits the element's own matching already set, and only resolved where a rule can make one.

**Why**: `style.engine.generatedPseudos` answered by resolving the ::before and ::after styles of every element and the ::marker style of every list item. CDP and the accessibility tree called it for a few nodes. When html_layout's LayoutSource.children called it for every element on every relayout, a forced read after a one-element change resolved three styles per element: "an update of 1,002 elements resolved 3006 styles" (load119), and an :nth-child prepend resolved 602 styles where 400 was the bound (stylerecalc1). An outside ::marker takes no space in the list item's flow, so html_layout skipped it anyway, but only after resolving its style.

**What Happened**: The style-count tests of load119 and stylerecalc1 (20 tests) failed with the consumers switched on. Each count was the expected count plus two or three resolutions per element.

**Fix**:
1. `generatedPseudos` resolves ::before and ::after only where `Cached.generated` (set during the element's own matching: a rule with `content` can match that pseudo-element) says so. This is Blink's Element::CanGeneratePseudoElement check, and it was already the full style walk's rule.
2. `generatedPseudosForLayout` looks at a list item's ::marker only when the item's list-style-position is inside. An outside marker moves nothing in its item.

**Takeaway**: **A question the layout source asks per element is paid on every relayout: answer it from state the element's own style resolution left behind, and resolve only what can produce a box that moves something.**
