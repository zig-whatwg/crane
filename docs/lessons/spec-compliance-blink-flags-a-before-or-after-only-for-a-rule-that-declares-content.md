# Spec Compliance: Blink flags a ::before or ::after only for a rule that declares content

**Date**: 2026-12-05
**Lesson**: Recording "a rule can match this element's ::before/::after" during the element's own matching must count only rules that declare `content` (or `all`, or a var() left for computed-value time): `*, *::before, *::after { box-sizing: border-box }`, on most sites, otherwise flags both pseudo-elements on every element and the full style walk resolves them all again.

**Why**: CSS Pseudo 4: a ::before or ::after whose content computes to none makes no box, and `content: normal` computes to none on them. Blink's ElementRuleCollector::DidMatchRule sets HasPseudoElementStyle for kPseudoIdBefore/kPseudoIdAfter only when the matched rule's properties include kContent; Element::CanGeneratePseudoElement then makes a pseudo-element only where that bit is set. ::marker has no such condition (a list item always has one).

**What Happened**: Lane stylerecalc1 batch 2 (queue 212) first filed generated pseudo-element rules by subject key and recorded every matching ::before/::after rule. Writing the full-walk test against a real-site pattern showed a universal content-less rule would put every element back in the walk, which is the cost the batch existed to remove.

**Fix**: engine.generatedIn skips a ::before/::after rule whose block does not declare content (declaresContent: a typed `content`, or an unparsed `content` or `all`). A read of the pseudo-element still collects every rule (the keyed bucket holds them all), so getComputedStyle(e, '::before').boxSizing still answers. The test adds `.card::before { color }` and the universal box-sizing rule and requires both that no card gets a ::before in the walk and that a read still sees their values.

**Takeaway**: **"Can this pseudo-element exist" is decided by content, not by any matching rule: copy Blink's DidMatchRule filter, or a universal box-sizing rule undoes the optimization on most real pages.**
