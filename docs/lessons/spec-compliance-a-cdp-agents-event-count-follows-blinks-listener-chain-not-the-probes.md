# Spec Compliance: A CDP agent's event count follows Blink's listener chain, not the probes

**Date**: 2026-12-15
**Lesson**: When Chrome sends an event more than once for one page change, find every path that reaches the agent - its own probes AND the other agents' listener notifications - before matching the count; never send duplicates to make a trace equal.

**Why**: Blink's InspectorCSSAgent hears an element's attribute changes two ways: its own probe (DidInvalidateStyleAttr) and the DOM agent's DOMListener notifications (NotifyDidModifyDOMAttr from InspectorDOMAgent::DidModifyDOMAttr, DidRemoveDOMAttr and the style-attribute revalidation task's StyleAttributeInvalidated) - each one a CSS.styleSheetChanged for the element's inline sheet. InspectorStyleSheetForInlineStyle::SetText adds its own OnStyleSheetTextChanged. Chrome 157 therefore sends 2 events for `el.style.color = x` and 4 for CSS.setEffectivePropertyValueForNode.

**What Happened**: Lane cdp2a's CSS differential first sent 1 and 3. The first guess - Blink's ~StyleAttributeMutationScope fires a second DidInvalidateStyleAttr - fit the CSSOM case but would have made setEffectivePropertyValueForNode 5; reading inspector_dom_agent.cc showed the listener chain, which fits both counts.

**Fix**: The CSS agent hears did_invalidate_style_attr from the probe sink (dom_events.zig) and the DOM agent's notify points from src/devtools/domains/dom.zig (didModifyDOMAttr before its attributeModified, styleAttributeInvalidated per element), as Blink's DOM agent calls its listeners; a client's own edit is suppressed as Blink's FrontendOperationScope does.

**Takeaway**: **Count Chrome's events from every path into the agent - probes and listeners - and reproduce the paths; a count matched by repeating a probe breaks the next case.**
