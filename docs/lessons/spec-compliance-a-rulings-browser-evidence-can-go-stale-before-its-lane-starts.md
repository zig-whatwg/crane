# Spec Compliance: A ruling's browser evidence can go stale before its lane starts

**Date**: 2026-12-02
**Lesson**: Before implementing a golden-rule-2 ruling, re-read each engine it cites at its current head and re-run the probe: a browser can change the very behaviour the ruling rests on between the evidence and the lane.

**Why**: A ruling records what the browsers did when someone looked. Engines move fast on security-sensitive areas, often through hidden bugs whose only public trace is a WPT export or a commit message, so a queue item's "browser X does Y" can be weeks out of date by the time a lane picks it up - and the ruling's case (one browser ships the newer spec, or all three decline) can flip with it.

**What Happened**: Queue item 127 (ruling svguse1-3) said "Gecko SVGUseElement clones all" and scoped lane useclone1 to instance every valid SVG subtree, foreignObject included, with iframe, media, form-control and worker lifetime work to follow. Reading Gecko's SVGUseElement.cpp at its head (firefox 8f4b9076fe39) showed RemoveForbiddenNodes: since bug 2080652 (34184ccdb968, 2026-10-21, a hidden security bug; WPT export 73a91427c4, "Forbid foreignObject in <svg:use>. Even same-origin. ... Matches other engines.") Firefox leaves foreignObject and every non-SVG element out, keeps only graphics elements from another document, and wants a graphics element as the referenced element. A headless Firefox 161 probe confirmed each. With that, foreignObject became golden rule 2's all-three-intentional case instead of the spec-plus-one-shipper case, and the whole HTML-element lifetime half of the lane disappeared.

**Fix**: The lane's first message to the integrator carried the engine read at head, the WPT history of the tests that pin the behaviour (`gh api repos/web-platform-tests/wpt/commits?path=<dir>` lists the engines' exports with their bug numbers even when the bug is hidden) and a probe, and asked for the rulings again (useclone1-1..4). Only then was code written.

**Takeaway**: **A ruling is evidence at a date: re-read the cited engine at head, list the recent WPT exports for the tests involved, and re-probe before building on it - and say so to the integrator when the case changes.**
