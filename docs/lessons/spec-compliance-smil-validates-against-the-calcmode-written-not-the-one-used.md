# Spec Compliance: SMIL validates against the calcMode written, not the one used

**Date**: 2026-12-02
**Lesson**: Chrome, Firefox and Safari check an <animate>'s keyTimes and keySplines against its calcMode attribute as written, even for a string or keyword that is animated discretely whatever calcMode says; SMIL Animation 3.2.3's "the calcMode attribute is ignored" applies to sampling only.

**Why**: SMIL 3.2.3 reads as if a type with no interpolation behaves exactly like calcMode="discrete", which would make a keyTimes list that does not end at 1 legal. All three engines validate first, from the attribute (Blink SVGAnimationElement::CheckAnimationParameters and CalculateKeyTimesIndex, Gecko SMILAnimationFunction::CheckKeyTimes through GetCalcMode, WebKit SVGAnimationElement::startedActiveInterval), and only then fall back to discrete sampling.

**What Happened**: Lane smil2's first animation function forced calcMode to discrete for a string before validating, so `values="p;q;r" keyTimes="0;0.1;0.2"` with the default (linear) calcMode animated in Crane. Probes in headless Chrome and Firefox showed no effect. A second three-way split in the same batch (an illegal keyword in a values list: Chrome kept the last legal value, Safari showed the underlying value in that period, Firefox dropped the whole animation) was decided mechanism by mechanism and came out as Safari's behaviour (ruling smil2-6).

**Fix**: Keep two calcModes in dom.smil.animation_function.Function: `written_calc_mode` for keyTimes and keySplines validation (paced ignores keyTimes; linear and spline need a last key time of 1; spline needs keySplines), and `calc_mode` for sampling (discrete for a type without addition).

**Takeaway**: **When the spec says an attribute "is ignored" for some types, probe whether the browsers still VALIDATE against it: ignoring for sampling and ignoring for error checks are two mechanisms.**
