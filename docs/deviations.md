# Where Crane departs from the spec

Golden rule 2 (AGENTS.md, since 2026-12-16): where the spec leaves a choice, where Chrome, Firefox and Safari differ, or where the spec or every browser is worse than another way, Crane chooses the best solution on its merits, never by a browser vote. Every departure from the spec is listed here, and its code carries a comment citing the spec step, what each browser does and why Crane's choice is better. The integrator rules on each one.

| Area | Spec step | Crane does | Chrome / Firefox / Safari | Why it is better | WPT subtests it changes | Ruling |
|---|---|---|---|---|---|---|
| CSSOM View offsetTop/offsetLeft (kit/html_layout/fragments.zig `metrics`) | 7, offsetTop step 3 / offsetLeft step 3: subtract the offsetParent's padding edge | A static `<body>` offsetParent: the offsets are measured from the root, as if the body's own position were not subtracted | Chrome (Blink LayoutBoxModelObject::AdjustedPositionRelativeTo adds a non-positioned body offsetParent's location back), Firefox and Safari all measure from the root | Pages have relied on document-relative offsetTop under a static body for decades; step 3 as written moves every such element by the body's margins (open spec issue w3c/csswg-drafts#10549) | Measured by #511's FULL A/B (css/cssom-view offset*), listed in its evidence | [ruling geo2-6] |
