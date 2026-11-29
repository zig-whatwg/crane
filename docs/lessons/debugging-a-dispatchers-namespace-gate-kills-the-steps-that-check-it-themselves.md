# Debugging: A dispatcher's namespace gate kills the steps that check the namespace themselves

**Date**: 2026-11-28
**Lesson**: Element's attribute change steps returned at once for any namespaced attribute, so every per-attribute step that was written to take xlink:href never ran. svg_resources, SVGFEImageElement, SVGScriptElement and the SMIL animations each handled the XLink namespace correctly, and all of that code was dead.

**Why**: DOM's "handle attribute changes" runs the attribute change steps with the attribute's namespace, and each spec step checks the namespace itself ("if namespace is null and localName is ..."). A dispatcher that filters on the namespace first contradicts its consumers. The consumers' own tests pass through a different door (insertion, or the null-namespace href), so nothing turns red.

**What Happened**: lane smalls2 (queue 28, found by blk8). Setting xlink:href on a connected SVG `<image>`, `<use>` or `<feImage>` fetched nothing. Insertion read the reference through `svg_resources.href` (href, else xlink:href), so the first load worked and hid the gap. Blink's SVGURIReference::IsKnownAttribute, WebKit's SVGURIReference::isKnownAttribute and Gecko's SVGImageElement::AfterSetAttr all re-process the reference for href in either namespace, and ignore an xlink:href change when href is set.

**Fix**: `attributeChangeSteps` hands a namespaced attribute to the steps that take one: `runForAttribute`, and `runSvg` for SVG elements. The null-namespace-only steps (id, name, slot, event handlers, style, the HTML element types' `run`) still return before it. Each consumer that newly receives namespaced changes was audited for its own namespace check before the gate moved. Red test: tests/html/xlinkhref_svg_resource_test.zig.

**Takeaway**: **When a step checks the namespace itself, a namespace filter in its dispatcher is a second, contradicting copy of that check. Before writing a step that handles a case, make sure the dispatcher delivers that case, and test the change itself, not only the insertion path that reads the same attribute.**
