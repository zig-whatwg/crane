#!/usr/bin/env python3
"""Generate the Crane 0.1 WPT worklist from the upstream manifest.

THE GOAL IS WEB SPEC CONFORMANCE, NOT COMPATIBILITY WITH ANY ONE FRAMEWORK.

Crane is a general-purpose browser engine. The target is everything a headless
browser engine can run, with rendering and layout as the single deliberate
exclusion. A framework's test suite - React's, or anything else's - is a way to
VERIFY that, never a way to scope it. "Framework X does not use this" is not a
reason to leave something out, and was mistakenly used as one in an earlier
revision of this file.

The 0.1 target is a SLICE of several specs, not a set of whole directories, so
the in-scope allowlist in tests/wpt_runner/config.zig is too coarse to express
it. This emits a path worklist the runner consumes directly:

    python3 tools/wpt_subset.py
    zig build wpt -- --from-file=tests/wpt_0_1_worklist.txt

Every entry below carries the reason it is in or out. When something is added,
add the reason too - a bare path list rots into folklore within a month.

Who changes it (the user, 2026-11-01): the integrator adds any file that meets
the scope line - in a merged or ratified spec, shipped by at least one browser,
not tentative, and asserting no geometry - and removes any listed file that turns
out not to meet it, without asking first, reporting the headline change. Files
that do not fit the line cleanly go to the user.

Scope decisions this encodes (updated 2026-10-22):
  * Headless. No iOS build. WPT compliance gates the iOS move.
  * A file blocks when its harness is not OK or its nonempty subtest set has
    no passes (tools/wpt_progress.py gate_status).
  * Style parsing, cascade, computed values and CSSOM are in scope. Layout,
    paint and hardware APIs are out. Geometry-only files are excluded below.
  * Custom elements fully supported.
  * iframe per spec, minus rendering.
  * All networking through libcurl, cookie store included.
"""
import argparse
import json
import collections
import os
import subprocess
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST = os.path.join(REPO, 'tests', 'wpt', 'MANIFEST.json')
WORKLIST = os.path.join(REPO, 'tests', 'wpt_0_1_worklist.txt')
CRASHTEST_WORKLIST = os.path.join(REPO, 'tests', 'wpt_0_1_crashtests.txt')

# Prefix -> why it is in. Checked in order; first match wins.
INCLUDE = [
    # Tentative-named files inside approved groups d, f and e: NOT included
    # (the user, 2026-10-22: tentative tests wait until a spec settles or a
    # browser ships the feature, like group a). The two blanket tentative
    # exclusions below apply to them.

    # --- Core DOM. ---------------------------------------------------------
    ('dom/nodes/',            'node tree, attributes, createElement'),
    ('dom/events/',           'event dispatch: capture, bubble, propagation, listener options'),
    ('dom/ranges/',           'Range and selection'),
    ('dom/collections/',      'HTMLCollection'),
    ('dom/lists/',            'DOMTokenList / classList'),
    ('dom/abort/',            'AbortController, required by fetch'),
    ('dom/traversal/',        'NodeIterator / TreeWalker'),
    ('dom/idlharness',        'interface shape conformance'),
    ('dom/interface-objects', 'interface shape conformance'),

    # --- Custom elements, full support. ------------------------------------
    ('custom-elements/',      'full support; registry, reactions, upgrades, is='),

    # --- HTML DOM and parsing. ---------------------------------------------
    ('html/dom/',             'Document/Element interfaces, attribute reflection'),
    ('html/syntax/',          'HTML parsing'),
    ('html/the-xhtml-syntax/', 'XHTML parsing and named character references; XML-format sources await runner support'),
    ('html/interaction/focus/', 'logical focus, autofocus and sequential DOM navigation; geometry exceptions below'),
    ('html/semantics/interactive-elements/', 'dialog, details and summary DOM behavior, excluding geometry'),

    # --- Accessibility and MathML DOM (rows 111/112, 2026-10-21). ------------
    ('accname/',              'accessible-name computation from DOM and style'),
    ('html-aam/',             'HTML accessible names and semantic roles'),
    ('wai-aria/',             'ARIA reflection, roles and accessibility tree properties'),
    # Lane a11y1's survey (the integrator, 2026-11-24 7:27 AM ET: "add ALL 12"): the computed role and
    # label files outside these three directories, by the scope line (merged spec, at least one browser
    # ships, not tentative, no geometry). wpt.fyi Chrome 158.0.8127.36 / Firefox 160.0.1 / Safari 27.2,
    # Crane main 187de50e1 at its WPT pin: core-aam roles-contextual 7/8 8/8 8/8, Crane 8/8; dpub-aam
    # roles 39/39 39/39 0/39, Crane 37/39; graphics-aria 3/3 0/3 3/3, Crane 3/3; svg-aam
    # comp_host_language_label 18/18 x3, Crane 10/18; comp_label 4/4 x3, Crane 4/4; comp_labelledby 9/9 x3,
    # Crane 8/9; roles 4/4 x3, Crane 0/4; roles-generic 9/9 x3, Crane 9/9; css-display
    # display-contents-role-and-label 112/112 x3, Crane 111/112; popover-minimum-role 2/2 2/2 0/2, Crane 0/2.
    # Crane's 18 failures there (and html-aam/table-roles.html el-th-in-row) are the red list of the
    # role-unification batch (roadmap); the accname alt_counter files are follows-majority
    # (tools/wpt_gate_exemptions.txt).
    ('core-aam/role/roles-contextual.html', 'computed roles in context (Core-AAM)'),
    ('dpub-aam/role/roles.html', 'DPUB-ARIA computed roles'),
    ('graphics-aria/graphics-roles.html', 'WAI-ARIA Graphics computed roles'),
    ('svg-aam/name/', 'SVG accessible names (SVG-AAM): comp_host_language_label, comp_label, comp_labelledby'),
    ('svg-aam/role/', 'SVG computed roles (SVG-AAM): roles, roles-generic'),
    ('css/css-display/accessibility/display-contents-role-and-label.html',
     'display: contents keeps an element\'s role and label (computed role and label, no box)'),
    ('html/semantics/popovers/popover-minimum-role.html',
     'a popover\'s minimum role (HTML-AAM): computed role only; the rest of html/semantics/popovers/ stays out'),
    ('mathml/relations/html5-tree/', 'MathML DOM integration, focus, hyperlinks and attributes; no MathML layout'),
    ('svg/struct/scripted/autofocus-attribute.svg', 'SVG autofocus candidate from row 111; XML-format runner pending row 113'),

    # --- Style system, not box construction (the user, 2026-10-20). ---------
    ('css/css-syntax/',       'CSS tokenization and declaration/rule parsing'),
    ('css/cssom/',            'CSSOM rules, stylesheets and resolved style; geometry exceptions below'),
    ('css/selectors/',        'selector syntax, matching and style invalidation; geometry exceptions below'),
    ('css/compositing/parsing/', 'compositing property syntax and computed values, not compositing pixels'),
    ('css/css-align/parsing/', 'alignment property syntax and computed values, not alignment layout'),
    ('css/css-anchor-position/parsing/', 'anchor property syntax and computed values, not anchor geometry'),
    ('css/css-animations/parsing/', 'animation property syntax and computed values'),
    ('css/css-backgrounds/parsing/', 'background property syntax and computed values, not painting'),
    ('css/css-box/parsing/', 'box property syntax and computed values'),
    ('css/css-break/parsing/', 'fragmentation property syntax and computed values, not pagination'),
    ('css/css-cascade/parsing/', 'cascade property syntax'),
    ('css/css-color-adjust/parsing/', 'color adjustment property syntax and computed values'),
    ('css/css-color-adjust/inheritance.html', 'color adjustment property inheritance (lane forcedcolors1)'),
    ('css/css-color-adjust/animation/', 'color adjustment non-interpolable animation behavior (lane forcedcolors1)'),
    ('css/css-color/parsing/', 'color parsing, computation and serialization'),
    ('css/css-contain/content-visibility/parsing/', 'content-visibility property syntax and computed values'),
    ('css/css-contain/parsing/', 'containment property syntax and computed values, not layout'),
    ('css/css-content/parsing/', 'generated-content property syntax and computed values'),
    ('css/css-display/parsing/', 'display property syntax and computed values, not box generation'),
    ('css/css-flexbox/parsing/', 'flex property syntax and computed values, not flex layout'),
    ('css/css-flexbox/getcomputedstyle/', 'flex computed keywords, factors and percentages without laying out flex items'),
    ('css/css-fonts/parsing/', 'font property syntax and computed values, not glyph metrics'),
    ('css/css-forced-color-adjust/parsing/', 'forced color property syntax and computed values'),
    ('css/css-forced-color-adjust/inheritance.html', 'forced-color-adjust inheritance (lane forcedcolors1)'),
    # Lane icon2 (main's ruling icon2-1, 2026-11-29): CSS Color Adjustment 1 section 3's forced colors
    # mode, getComputedStyle/computedStyleMap only (the 15 testharness files; the rest of the directory
    # is reftests). Chrome and Firefox ship forced colors. WPT's CI never turns forced colors on, so
    # every browser fails the files that assume it (wpt.fyi stable 2026-11-28: 12 files 0 passing in
    # all three); Crane runs WPT the same way (production configuration only).
    ('forced-colors-mode/', 'CSS Color Adjustment 1 forced colors mode, computed and resolved values (lane icon2)'),
    ('css/css-forms/parsing/', 'form appearance property syntax and computed values'),
    ('css/css-gaps/parsing/', 'gap property syntax and computed values, not layout'),
    ('css/css-grid/parsing/', 'grid property syntax and computed values, not grid layout'),
    ('css/css-images/parsing/', 'image value syntax and serialization, not decoding or painting'),
    ('css/css-inline/parsing/', 'inline property syntax and computed values, not line boxes'),
    ('css/css-inline/text-box-trim/parsing/', 'text-box property syntax and computed values, not font metrics'),
    ('css/css-lists/parsing/', 'list property syntax and computed values, not marker painting'),
    ('css/css-logical/parsing/', 'logical property syntax and computed values'),
    ('css/css-masking/parsing/', 'mask property syntax and computed values, not masking pixels'),
    ('css/css-multicol/parsing/', 'column property syntax and computed values, not multicolumn layout'),
    ('css/css-overflow/parsing/', 'overflow property syntax and computed values, not scrolling'),
    ('css/css-overscroll-behavior/parsing/', 'overscroll property syntax and computed values'),
    ('css/css-page/parsing/', 'page descriptor syntax and computed values, not printing'),
    ('css/css-paint-api/parsing/', 'paint() value parsing, not paint worklet execution'),
    ('css/css-position/parsing/', 'position property syntax and computed values, not box coordinates'),
    ('css/css-pseudo/parsing/', 'pseudo-element property syntax and computed values'),
    ('css/css-rhythm/parsing/', 'rhythm property syntax and computed values, not line layout'),
    ('css/css-ruby/parsing/', 'ruby property syntax and computed values, not ruby layout'),
    ('css/css-scroll-anchoring/parsing/', 'scroll anchoring property syntax and computed values'),
    ('css/css-scroll-snap/parsing/', 'scroll snap property syntax and computed values, not scroll behavior'),
    ('css/css-scroll-snap/scroll-initial-target/parsing/', 'scroll-initial-target property syntax and computed values'),
    ('css/css-shapes/parsing/', 'shape value syntax and computed values, not shape geometry'),
    ('css/css-size-adjust/parsing/', 'text size adjustment property syntax and computed values'),
    ('css/css-sizing/aspect-ratio/parsing/', 'aspect-ratio property syntax and computed values, not sizing'),
    ('css/css-sizing/contain-intrinsic-size/parsing/', 'intrinsic-size property syntax and computed values'),
    ('css/css-sizing/parsing/', 'sizing property syntax and computed values'),
    ('css/css-sizing/responsive-iframe/parsing/', 'responsive-iframe property syntax and computed values'),
    ('css/css-tables/parsing/', 'table property syntax and computed values, not table layout'),
    ('css/css-text-decor/parsing/', 'text decoration property syntax and computed values'),
    ('css/css-text-decor/text-shadow/parsing/', 'text-shadow syntax and computed values'),
    ('css/css-text/parsing/', 'text property syntax and computed values, not shaping'),
    ('css/css-transforms/parsing/', 'transform property syntax and computed values'),
    ('css/css-transitions/parsing/', 'transition property syntax and computed values'),
    # CSS Transitions 2 @starting-style (the integrator, 2026-11-14, lane sel1
    # batch 1, with the feature): all three browsers ship it (wpt.fyi 2358bd4835:
    # Chrome 157, Firefox 160 and Safari 27.2 pass these files, Safari 0/2 on the
    # revert-layer one and 1/6 on after-change-style-inherited). Not
    # starting-style-size-container.html (its @starting-style sits in a size
    # @container query: the container's laid-out width, geometry) and not
    # starting-style-first-letter-crash.html (a crashtest, no subtests). The rest
    # of css/css-transitions/ is queued as a worklist expansion of the animation
    # area.
    ('css/css-transitions/starting-style-adjustment.html', 'CSS Transitions 2 @starting-style; all three browsers ship it; added by lane sel1 with the feature'),
    ('css/css-transitions/starting-style-cascade.html', 'CSS Transitions 2 @starting-style; all three browsers ship it; added by lane sel1 with the feature'),
    ('css/css-transitions/starting-style-name-defining-rules.html', 'CSS Transitions 2 @starting-style; all three browsers ship it; added by lane sel1 with the feature'),
    ('css/css-transitions/starting-style-revert-layer-cascade.html', 'CSS Transitions 2 @starting-style; all three browsers ship it; added by lane sel1 with the feature'),
    ('css/css-transitions/starting-style-rule-basic.html', 'CSS Transitions 2 @starting-style; all three browsers ship it; added by lane sel1 with the feature'),
    ('css/css-transitions/starting-style-rule-none.html', 'CSS Transitions 2 @starting-style; all three browsers ship it; added by lane sel1 with the feature'),
    ('css/css-transitions/starting-style-rule-pseudo-elements.html', 'CSS Transitions 2 @starting-style; all three browsers ship it; added by lane sel1 with the feature'),
    ('css/css-transitions/idlharness-2.html', 'CSS Transitions 2 @starting-style (CSSStartingStyleRule, CSSTransition IDL); all three browsers ship it; added by lane sel1 with the feature'),
    ('css/css-transitions/after-change-style-inherited.html', 'CSS Transitions 2 @starting-style (it stays out of the after-change style); all three browsers ship it; added by lane sel1 with the feature'),
    ('css/css-cascade/scope-starting-style.html', 'CSS Transitions 2 @starting-style inside @scope; all three browsers ship it; added by lane sel1 with the feature'),
    ('css/css-typed-om/the-stylepropertymap/computed/', 'typed computed style values, not box geometry'),
    ('css/css-ui/parsing/', 'UI property syntax and computed values, not native widgets'),
    ('css/css-view-transitions/parsing/', 'view transition property syntax and computed values, not screenshots'),
    ('css/css-viewport/zoom/parsing/', 'zoom property syntax and computed values, not zoomed geometry'),
    ('css/css-will-change/parsing/', 'will-change property syntax and computed values'),
    ('css/css-writing-modes/parsing/', 'writing mode property syntax and computed values, not text layout'),
    ('css/cssom-view/parsing/', 'CSSOM View property syntax and computed values, not geometry APIs'),
    ('css/filter-effects/parsing/', 'filter value syntax and computed values, not pixel filters'),
    ('css/motion/parsing/', 'motion path syntax and computed values, not motion geometry'),
    ('css/css-color/computed-color.html', 'computed color serialization'),
    ('css/css-easing/timing-functions-syntax-computed.html', 'computed easing function syntax'),
    ('css/css-images/cross-fade-computed-value.html', 'computed cross-fade image serialization'),
    ('css/css-images/image-set/image-set-computed.sub.html', 'computed image-set URLs and resolution serialization'),
    ('css/css-images/image-orientation/image-orientation-from-image-computed-style.html', 'image-orientation computed keyword'),
    ('css/css-images/image-orientation/image-orientation-none-computed-style.html', 'image-orientation computed keyword'),
    # CSS Variables and the Properties and Values API, whole directories (the
    # user, 2026-10-25, lane vars1): every testharness file except the
    # geometry-dependent ones excluded below. Animation and transition files
    # are in: their offset* reads are bare style flushes, not assertions.
    ('css/css-variables/', 'custom properties, var() substitution, cycles and CSSOM serialization'),
    ('css/css-properties-values-api/', 'registered custom properties: @property, registerProperty, typed computation'),
    # The user, 2026-10-29 ("yes add web-animations to 0.1"): Web Animations Level 1
    # (CSS WG Working Draft 2023-06-05, shipped by Chrome, Firefox and Safari) - the
    # Animation/KeyframeEffect API, the timing model, keyframe and effect combination,
    # responsive animations. Its tentative files (animation-trigger/, scroll-timeline)
    # stay out by the blanket tentative rule; viewport-resize geometry is excluded below.
    ('web-animations/', 'Web Animations: the animation API, timing model and effect values'),
    # The user, 2026-10-25: typed attr() files for Codex row 122's attr() work.
    # Not attr-invalidation-after-view-transition.html or the four
    # attr-security-animation/transition files: they need view transitions
    # or an animation engine, which the user deferred.
    ('css/css-values/attr-IACVT.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-all-types.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-argument-grammar.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-container-style-query.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-css-wide-keywords.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-cycle.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-invalidation-after-stylesheet-change.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-invalidation.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-length-specified.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-null-namespace.xhtml', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-pseudo-elem-invalidation-2.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-pseudo-elem-invalidation.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-pseudo-element-originating.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-revert-rule.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-security-if.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-security.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    ('css/css-values/attr-universal-selector.html', 'typed attr() substitution, its taint and invalidation (row 122)'),
    # The user, 2026-10-25: if() files for Codex row 123's if() work. Not
    # if-media-invalidation.html (it resizes an iframe: geometry) or
    # if-range-with-attr-crash.html (a crashtest with no subtests).
    ('css/css-values/if-conditionals.html', 'if() conditional substitution, its cycles and invalidation (row 123)'),
    ('css/css-values/if-cycle.html', 'if() conditional substitution, its cycles and invalidation (row 123)'),
    ('css/css-values/if-function-revert-rule.html', 'if() conditional substitution, its cycles and invalidation (row 123)'),
    ('css/css-values/if-initial-unregistered.html', 'if() conditional substitution, its cycles and invalidation (row 123)'),
    ('css/css-values/if-invalidation.html', 'if() conditional substitution, its cycles and invalidation (row 123)'),
    ('css/css-values/if-style-invalidation.html', 'if() conditional substitution, its cycles and invalidation (row 123)'),
    ('css/css-values/if-supports-quirks.html', 'if() conditional substitution, its cycles and invalidation (row 123)'),
    ('css/css-values/acos-asin-atan-atan2-computed.html', 'inverse trigonometric CSS value computation'),
    ('css/css-values/calc-infinity-nan-computed.html', 'CSS numeric infinity and NaN computation'),
    ('css/css-values/clamp-color-computed.html', 'clamping computed color channels'),
    ('css/css-values/clamp-integer-computed.html', 'clamping computed integer values'),
    ('css/css-values/clamp-length-computed.html', 'computed length math before percentage resolution'),
    ('css/css-values/hypot-pow-sqrt-computed.html', 'CSS numeric math function computation'),
    ('css/css-values/ident-function-computed.html', 'computed custom identifier construction'),
    ('css/css-values/minmax-angle-computed.html', 'computed min/max angles'),
    ('css/css-values/minmax-integer-computed.html', 'computed min/max integers'),
    ('css/css-values/minmax-length-computed.html', 'computed min/max absolute and font-relative lengths'),
    ('css/css-values/minmax-number-computed.html', 'computed min/max numbers'),
    ('css/css-values/minmax-time-computed.html', 'computed min/max time values'),
    ('css/css-values/progress-computed.html', 'computed numeric progress ratios'),
    ('css/css-values/random-item-computed.html', 'computed random item substitution and value-sharing semantics'),
    ('css/css-values/round-mod-rem-computed.html', 'computed rounding, modulus and remainder'),
    ('css/css-values/signs-abs-computed.html', 'computed signs and absolute values'),
    ('css/css-values/sin-cos-tan-computed.html', 'computed trigonometric functions'),
    ('css/css-values/calc-size/interpolate-size-computed.html', 'computed interpolate-size keyword'),
    ('css/css-values/urls/url-request-modifiers-computed.sub.html', 'computed URL request modifier serialization'),
    # minmax-percentage-computed and minmax-length-percent-computed use
    # test_math_used's margin-left and require containing-block width. They
    # are deliberately outside these computation-only file entries.

    # --- CSS outside parsing directories (proposal group f, row 114 Q10). --
    # Reviewed by assertions and helpers, not inferred from file names.
    # Mixed files retain functional assertions; geometry cases are listed
    # separately in the proposal evidence. No layout worklets or pixels.
    ('css/CSS2/floats/computed-float-position-absolute.html', 'CSS2 computed style and inheritance; no rendered box assertions'),
    ('css/compositing/mix-blend-mode/mix-blend-mode-parsing.html', 'compositing syntax and value parsing outside the parsing directory'),
    ('css/css-align/content-distribution/parse-align-content-001.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/content-distribution/parse-align-content-002.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/content-distribution/parse-align-content-003.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/content-distribution/parse-align-content-004.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/content-distribution/parse-align-content-005.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/content-distribution/parse-justify-content-001.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/content-distribution/parse-justify-content-002.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/content-distribution/parse-justify-content-003.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/content-distribution/parse-justify-content-004.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/content-distribution/parse-justify-content-005.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/default-alignment/parse-align-items-001.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/default-alignment/parse-align-items-002.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/default-alignment/parse-align-items-003.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/default-alignment/parse-align-items-004.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/default-alignment/parse-align-items-005.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/default-alignment/parse-justify-items-001.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/default-alignment/parse-justify-items-002.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/default-alignment/parse-justify-items-003.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/default-alignment/parse-justify-items-004.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/default-alignment/parse-justify-items-005.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/default-alignment/parse-justify-items-006.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/default-alignment/shorthand-serialization-001.html', 'align value or rule serialization; no rendered boxes'),
    ('css/css-align/flow-start-and-end-serialization.html', 'align value or rule serialization; no rendered boxes'),
    ('css/css-align/gaps/column-gap-parsing-001.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/gaps/gap-normal-computed-001.html', 'align computed style and inheritance; no rendered box assertions'),
    ('css/css-align/gaps/gap-parsing-001.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/gaps/gap-parsing-002.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/gaps/grid-column-gap-parsing-001.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/gaps/grid-gap-parsing-001.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/gaps/grid-row-gap-parsing-001.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/gaps/row-gap-parsing-001.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/self-alignment/parse-align-self-001.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/self-alignment/parse-align-self-002.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/self-alignment/parse-align-self-003.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/self-alignment/parse-align-self-004.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/self-alignment/parse-align-self-005.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/self-alignment/parse-justify-self-001.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/self-alignment/parse-justify-self-002.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/self-alignment/parse-justify-self-003.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/self-alignment/parse-justify-self-004.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-align/self-alignment/parse-justify-self-005.html', 'align syntax and value parsing outside the parsing directory'),
    ('css/css-anchor-position/anchor-parse-invalid.html', 'anchor position syntax and value parsing outside the parsing directory'),
    ('css/css-anchor-position/anchor-parse-valid.html', 'anchor position syntax and value parsing outside the parsing directory'),
    ('css/css-anchor-position/anchor-size-parse-invalid.html', 'anchor position syntax and value parsing outside the parsing directory'),
    ('css/css-anchor-position/anchor-size-parse-valid.html', 'anchor position syntax and value parsing outside the parsing directory'),
    ('css/css-anchor-position/at-position-try-parse.html', 'anchor position style value object and CSSOM behavior'),
    ('css/css-anchor-position/container-queries/at-container-anchored-parsing-any.html', 'anchor position syntax and value parsing outside the parsing directory'),
    ('css/css-anchor-position/container-queries/at-container-anchored-parsing.html', 'anchor position syntax and value parsing outside the parsing directory'),
    ('css/css-anchor-position/container-queries/at-container-anchored-serialization.html', 'anchor position value or rule serialization; no rendered boxes'),
    ('css/css-anchor-position/container-queries/container-type-anchored-computed.html', 'anchor position computed style and inheritance; no rendered box assertions'),
    ('css/css-anchor-position/container-queries/container-type-anchored-parsing.html', 'anchor position syntax and value parsing outside the parsing directory'),
    ('css/css-anchor-position/position-area-computed-insets.html', 'anchor position computed style and inheritance; no rendered box assertions'),
    ('css/css-anchor-position/position-area-computed.html', 'anchor position computed style and inheritance; no rendered box assertions'),
    ('css/css-anchor-position/position-area-parsing.html', 'anchor position syntax and value parsing outside the parsing directory'),
    ('css/css-animations/computed-style-animation-parsing.html', 'animations syntax and value parsing outside the parsing directory'),
    ('css/css-animations/style-animation-parsing.html', 'animations syntax and value parsing outside the parsing directory'),
    ('css/css-backgrounds/border-width-computed.html', 'backgrounds computed style and inheritance; no rendered box assertions'),
    ('css/css-borders/border-shape/border-shape-ignore-radius-computed.html', 'borders computed style and inheritance; no rendered box assertions'),
    ('css/css-borders/corner-shape/corner-block-start-computed.html', 'borders computed style and inheritance; no rendered box assertions'),
    ('css/css-borders/corner-shape/corner-computed.html', 'borders computed style and inheritance; no rendered box assertions'),
    ('css/css-borders/corner-shape/corner-shape-computed.html', 'borders computed style and inheritance; no rendered box assertions'),
    ('css/css-borders/corner-shape/corner-top-computed.html', 'borders computed style and inheritance; no rendered box assertions'),
    ('css/css-borders/corner-shape/corner-top-left-computed.html', 'borders computed style and inheritance; no rendered box assertions'),
    ('css/css-box/margin-trim/margin-trim-computed-value.html', 'margin resolved values with mixed measured trimming assertions'),
    ('css/css-cascade/at-scope-parsing.html', 'cascade syntax and value parsing outside the parsing directory'),
    ('css/css-color/color-mix-currentcolor-visited-getcomputedstyle.html', 'color computed style and inheritance; no rendered box assertions'),
    ('css/css-color/relative-currentcolor-visited-getcomputedstyle.html', 'color computed style and inheritance; no rendered box assertions'),
    ('css/css-color-hdr/computed.html', 'color hdr computed style and inheritance; no rendered box assertions'),
    ('css/css-color-hdr/parsing.html', 'color hdr syntax and value parsing outside the parsing directory'),
    ('css/css-conditional/at-supports-at-rule-serialization.html', 'conditional value or rule serialization; no rendered boxes'),
    ('css/css-conditional/container-queries/at-container-parsing.html', 'conditional syntax and value parsing outside the parsing directory'),
    ('css/css-conditional/container-queries/at-container-serialization.html', 'conditional value or rule serialization; no rendered boxes'),
    ('css/css-conditional/container-queries/at-container-style-parsing.html', 'conditional syntax and value parsing outside the parsing directory'),
    ('css/css-conditional/container-queries/at-container-style-serialization.html', 'conditional value or rule serialization; no rendered boxes'),
    ('css/css-conditional/container-queries/container-computed.html', 'conditional computed style and inheritance; no rendered box assertions'),
    ('css/css-conditional/container-queries/container-name-computed.html', 'conditional computed style and inheritance; no rendered box assertions'),
    ('css/css-conditional/container-queries/container-name-parsing.html', 'conditional syntax and value parsing outside the parsing directory'),
    ('css/css-conditional/container-queries/container-parsing.html', 'conditional syntax and value parsing outside the parsing directory'),
    ('css/css-conditional/container-queries/container-type-computed.html', 'conditional computed style and inheritance; no rendered box assertions'),
    ('css/css-conditional/container-queries/container-type-parsing.html', 'conditional syntax and value parsing outside the parsing directory'),
    ('css/css-conditional/container-queries/scroll-state/at-container-scrollable-parsing.html', 'conditional syntax and value parsing outside the parsing directory'),
    ('css/css-conditional/container-queries/scroll-state/at-container-scrollable-serialization.html', 'conditional value or rule serialization; no rendered boxes'),
    ('css/css-conditional/container-queries/scroll-state/at-container-scrolled-parsing.html', 'conditional syntax and value parsing outside the parsing directory'),
    ('css/css-conditional/container-queries/scroll-state/at-container-scrolled-serialization.html', 'conditional value or rule serialization; no rendered boxes'),
    ('css/css-conditional/container-queries/scroll-state/at-container-snapped-parsing.html', 'conditional syntax and value parsing outside the parsing directory'),
    ('css/css-conditional/container-queries/scroll-state/at-container-snapped-serialization.html', 'conditional value or rule serialization; no rendered boxes'),
    ('css/css-conditional/container-queries/scroll-state/at-container-stuck-parsing.html', 'conditional syntax and value parsing outside the parsing directory'),
    ('css/css-conditional/container-queries/scroll-state/at-container-stuck-serialization.html', 'conditional value or rule serialization; no rendered boxes'),
    ('css/css-conditional/container-queries/scroll-state/container-type-scroll-state-computed.html', 'conditional computed style and inheritance; no rendered box assertions'),
    ('css/css-conditional/container-queries/scroll-state/container-type-scroll-state-parsing.html', 'conditional syntax and value parsing outside the parsing directory'),
    ('css/css-conditional/js/CSS-supports-details-content-pseudo-parsing.html', 'conditional syntax and value parsing outside the parsing directory'),
    ('css/css-contain/content-visibility/document-element-computed-style.html', 'contain computed style and inheritance; no rendered box assertions'),
    ('css/css-content/computed-value.html', 'content computed style and inheritance; no rendered box assertions'),
    ('css/css-display/display-contents-computed-style.html', 'display computed style and inheritance; no rendered box assertions'),
    ('css/css-display/display-contents-parsing-001.html', 'display syntax and value parsing outside the parsing directory'),
    ('css/css-env/env-parsing.html', 'env syntax and value parsing outside the parsing directory'),
    # The user, 2026-10-25 (lane vars1 Q5): env() substitution files, not
    # tentative and no rendered boxes.
    ('css/css-env/env-fallback-substitution.html', 'env() fallback substitution in custom properties; computed values only'),
    ('css/css-env/env-revert-rule.html', 'env() fallback CSS-wide keyword after substitution; computed values only'),
    ('css/css-flexbox/balance/flex-line-count-computed.html', 'flexbox computed style and inheritance; no rendered box assertions'),
    ('css/css-flexbox/balance/flex-wrap-computed.html', 'flexbox computed style and inheritance; no rendered box assertions'),
    ('css/css-fonts/font-feature-settings-serialization-001.html', 'fonts value or rule serialization; no rendered boxes'),
    ('css/css-fonts/font-shorthand-serialization-001.html', 'fonts value or rule serialization; no rendered boxes'),
    ('css/css-fonts/font-shorthand-serialization-font-stretch.html', 'fonts value or rule serialization; no rendered boxes'),
    ('css/css-fonts/font-shorthand-serialization-prevention.html', 'fonts value or rule serialization; no rendered boxes'),
    ('css/css-fonts/font-size-computed-keyword.html', 'fonts computed style and inheritance; no rendered box assertions'),
    ('css/css-fonts/font-size-computed-no-child.html', 'fonts computed style and inheritance; no rendered box assertions'),
    ('css/css-fonts/font-size-computed.html', 'font-size computation and inheritance, with one mixed used percentage-width case'),
    ('css/css-fonts/font-variant-alternates-parsing.html', 'fonts syntax and value parsing outside the parsing directory'),
    ('css/css-fonts/font-variation-settings-serialization-001.html', 'fonts value or rule serialization; no rendered boxes'),
    ('css/css-fonts/font-variation-settings-serialization-002.html', 'fonts value or rule serialization; no rendered boxes'),
    ('css/css-fonts/test_font_family_parsing.html', 'fonts syntax and value parsing outside the parsing directory'),
    ('css/css-fonts/test_font_feature_values_parsing.html', 'fonts syntax and value parsing outside the parsing directory'),
    ('css/css-fonts/variations/font-parse-numeric-stretch-style-weight.html', 'fonts syntax and value parsing outside the parsing directory'),
    ('css/css-fonts/variations/font-style-parsing.html', 'fonts syntax and value parsing outside the parsing directory'),
    ('css/css-fonts/variations/font-weight-parsing.html', 'fonts syntax and value parsing outside the parsing directory'),
    ('css/css-forms/input-file-base-appearance-computed.html', 'forms computed style and inheritance; no rendered box assertions'),
    ('css/css-forms/input-text-base-appearance-computed-style.html', 'forms computed style and inheritance; no rendered box assertions'),
    ('css/css-grid/computed-grid-column.html', 'grid computed style and inheritance; no rendered box assertions'),
    ('css/css-grid/grid-lanes/grid-lanes-grid-template-columns-computed-withcontent.html', 'grid-lanes track serialization with mixed used-track geometry assertions'),
    ('css/css-grid/grid-model/grid-computed-value-display-floated-items-001.html', 'grid computed style and inheritance; no rendered box assertions'),
    ('css/css-grid/subgrid/grid-template-computed-invalid-subgrid.html', 'grid computed style and inheritance; no rendered box assertions'),
    ('css/css-grid/subgrid/grid-template-computed-nogrid.html', 'grid computed style and inheritance; no rendered box assertions'),
    ('css/css-highlight-api/highlight-pseudo-computed.html', 'highlight api computed style and inheritance; no rendered box assertions'),
    ('css/css-highlight-api/highlight-pseudo-from-font-computed.html', 'highlight api computed style and inheritance; no rendered box assertions'),
    ('css/css-highlight-api/highlight-pseudo-parsing.html', 'highlight api syntax and value parsing outside the parsing directory'),
    ('css/css-images/gradient/color-stops-parsing.html', 'images syntax and value parsing outside the parsing directory'),
    ('css/css-images/image-set/image-set-parsing.html', 'images syntax and value parsing outside the parsing directory'),
    ('css/css-images/object-view-box-parsing.html', 'images syntax and value parsing outside the parsing directory'),
    ('css/css-inline/baseline-source/baseline-source-computed.html', 'inline computed style and inheritance; no rendered box assertions'),
    ('css/css-inline/initial-letter/initial-letter-computed.html', 'inline computed style and inheritance; no rendered box assertions'),
    ('css/css-layout-api/computed-style-layout-function.https.html', 'layout() display value parsing and serialization; no layout worklet executes'),
    ('css/css-link-params/link-parameters-computed.html', 'link params computed style and inheritance; no rendered box assertions'),
    ('css/css-lists/li-counter-increment-computed-style.html', 'lists computed style and inheritance; no rendered box assertions'),
    ('css/css-mixins/functions/at-function-parsing.html', 'mixins syntax and value parsing outside the parsing directory'),
    ('css/css-mixins/functions/dashed-function-parsing.html', 'mixins syntax and value parsing outside the parsing directory'),
    # css/css-mixins/mixins/mixin-parsing.html left (the integrator, 2026-11-12 03:21 UTC; the 11-01 scope
    # line): @mixin/@apply (CSS Mixins 1 draft) ships in no browser - wpt.fyi stable Chrome 0/29, Firefox
    # 0/29, Safari 0/29, Chrome behind a flag only. Revisit when an engine ships @mixin.
    ('css/css-multicol/zero-column-width-computed-style.html', 'multicol computed style and inheritance; no rendered box assertions'),
    ('css/css-nesting/parsing.html', 'nesting syntax and value parsing outside the parsing directory'),
    ('css/css-overflow/column-creates-computed-style.html', 'overflow computed style and inheritance; no rendered box assertions'),
    ('css/css-overflow/column-updates-computed-style.html', 'overflow computed style and inheritance; no rendered box assertions'),
    ('css/css-parser-api/idlharness.html', 'CSS Parser API IDL shape; WICG draft and shipping status flagged for approval'),
    ('css/css-position/backdrop-inherit-computed.html', 'position computed style and inheritance; no rendered box assertions'),
    ('css/css-position/overlay/overlay-computed.html', 'position computed style and inheritance; no rendered box assertions'),
    ('css/css-position/sticky/position-sticky-parsing.html', 'position syntax and value parsing outside the parsing directory'),
    ('css/css-pseudo/highlight-cascade/highlight-currentcolor-computed-inheritance.html', 'pseudo computed style and inheritance; no rendered box assertions'),
    ('css/css-pseudo/highlight-cascade/highlight-currentcolor-computed-visited.html', 'pseudo computed style and inheritance; no rendered box assertions'),
    ('css/css-pseudo/highlight-cascade/highlight-currentcolor-computed.html', 'pseudo computed style and inheritance; no rendered box assertions'),
    ('css/css-pseudo/highlight-cascade/highlight-pseudos-computed.html', 'pseudo computed style and inheritance; no rendered box assertions'),
    ('css/css-pseudo/highlight-cascade/highlight-pseudos-inheritance-computed-001.html', 'pseudo computed style and inheritance; no rendered box assertions'),
    ('css/css-pseudo/highlight-cascade/highlight-pseudos-visited-computed-001.html', 'pseudo computed style and inheritance; no rendered box assertions'),
    ('css/css-pseudo/marker-computed-content.html', 'pseudo computed style and inheritance; no rendered box assertions'),
    ('css/css-pseudo/marker-display-computed.html', 'pseudo computed style and inheritance; no rendered box assertions'),
    ('css/css-pseudo/marker-variable-computed-style.html', 'pseudo computed style and inheritance; no rendered box assertions'),
    ('css/css-scrollbars/scrollbar-color-parsing.html', 'scrollbars syntax and value parsing outside the parsing directory'),
    ('css/css-scrollbars/scrollbar-width-parsing.html', 'scrollbars syntax and value parsing outside the parsing directory'),
    ('css/css-shadow/host-context-parsing.html', 'shadow syntax and value parsing outside the parsing directory'),
    ('css/css-shadow/host-parsing.html', 'shadow syntax and value parsing outside the parsing directory'),
    ('css/css-shadow/part/serialization.html', 'shadow value or rule serialization; no rendered boxes'),
    # The user, 2026-10-25: ::part() forwarding through exportparts for Codex row 122
    # (computed colors only; not invalidation-part-pseudo.html, which needs pointer hit-testing).
    ('css/css-shadow/part/simple-forward.html', '::part() forwarding through exportparts and its invalidation (row 122)'),
    ('css/css-shadow/part/simple-forward-shorthand.html', '::part() forwarding through exportparts and its invalidation (row 122)'),
    ('css/css-shadow/part/double-forward.html', '::part() forwarding through exportparts and its invalidation (row 122)'),
    ('css/css-shadow/part/exportparts-multiple.html', '::part() forwarding through exportparts and its invalidation (row 122)'),
    ('css/css-shadow/part/both-part-and-exportparts.html', '::part() forwarding through exportparts and its invalidation (row 122)'),
    ('css/css-shadow/part/precedence-part-vs-part.html', '::part() forwarding through exportparts and its invalidation (row 122)'),
    ('css/css-shadow/part/invalidation-change-exportparts-forward.html', '::part() forwarding through exportparts and its invalidation (row 122)'),
    ('css/css-shadow/part/invalidation-change-part-name-forward.html', '::part() forwarding through exportparts and its invalidation (row 122)'),
    ('css/css-shadow/part/invalidation-complex-selector-forward.html', '::part() forwarding through exportparts and its invalidation (row 122)'),
    ('css/css-shadow/slotted-parsing.html', 'shadow syntax and value parsing outside the parsing directory'),
    ('css/css-shapes/basic-shape-circle-ellipse-serialization.html', 'shapes value or rule serialization; no rendered boxes'),
    ('css/css-shapes/shape-functions/circle-function-computed.html', 'shapes computed style and inheritance; no rendered box assertions'),
    ('css/css-shapes/shape-functions/ellipse-function-computed.html', 'shapes computed style and inheritance; no rendered box assertions'),
    ('css/css-shapes/shape-functions/inset-function-computed.html', 'shapes computed style and inheritance; no rendered box assertions'),
    ('css/css-shapes/shape-functions/path-function-computed-collision.html', 'shapes computed style and inheritance; no rendered box assertions'),
    ('css/css-shapes/shape-functions/path-function-computed.html', 'shapes computed style and inheritance; no rendered box assertions'),
    ('css/css-shapes/shape-functions/polygon-function-computed.html', 'shapes computed style and inheritance; no rendered box assertions'),
    ('css/css-shapes/shape-functions/polygon-function-round-computed.html', 'shapes computed style and inheritance; no rendered box assertions'),
    ('css/css-shapes/shape-functions/rect-function-computed.html', 'shapes computed style and inheritance; no rendered box assertions'),
    ('css/css-shapes/shape-functions/shape-function-computed.html', 'shapes computed style and inheritance; no rendered box assertions'),
    ('css/css-shapes/shape-functions/xywh-function-computed.html', 'shapes computed style and inheritance; no rendered box assertions'),
    ('css/css-shapes/shape-outside/values/shape-outside-computed-shape-000.html', 'shapes computed style and inheritance; no rendered box assertions'),
    ('css/css-shapes/shape-outside/values/shape-outside-computed-shape-001.html', 'shapes computed style and inheritance; no rendered box assertions'),
    ('css/css-shapes/shape-outside/values/shape-outside-gradient-computed.html', 'shapes computed style and inheritance; no rendered box assertions'),
    ('css/css-sizing/stretch/parsing.html', 'sizing syntax and value parsing outside the parsing directory'),
    ('css/css-tables/table-cell-writing-mode-computed.html', 'tables computed style and inheritance; no rendered box assertions'),
    ('css/css-tables/table-position-sticky-computed.html', 'tables computed style and inheritance; no rendered box assertions'),
    ('css/css-text/tab-size/tab-size-computed-value-001.html', 'text computed style and inheritance; no rendered box assertions'),
    ('css/css-text/word-spacing/word-spacing-computed-001.html', 'text computed style and inheritance; no rendered box assertions'),
    ('css/css-text-decor/text-decoration-thickness-computed.html', 'text decor computed style and inheritance; no rendered box assertions'),
    ('css/css-text-decor/text-underline-offset-computed.html', 'text decor computed style and inheritance; no rendered box assertions'),
    ('css/css-transforms/animation/transform-interpolation-computed-value.html', 'transforms computed style and inheritance; no rendered box assertions'),
    ('css/css-transforms/transform-and-individual-transform-properties-computed-style.html', 'transforms computed style and inheritance; no rendered box assertions'),
    ('css/css-typed-om/parse-calc-expressions.html', 'typed om syntax and value parsing outside the parsing directory'),
    ('css/css-typed-om/stylevalue-objects/parse-invalid.html', 'typed om syntax and value parsing outside the parsing directory'),
    ('css/css-typed-om/stylevalue-objects/parse.html', 'typed om syntax and value parsing outside the parsing directory'),
    ('css/css-typed-om/stylevalue-objects/parseAll-invalid.html', 'typed om syntax and value parsing outside the parsing directory'),
    ('css/css-typed-om/stylevalue-objects/parseAll.html', 'typed om syntax and value parsing outside the parsing directory'),
    ('css/css-typed-om/stylevalue-serialization/cssImageValue.html', 'typed om value or rule serialization; no rendered boxes'),
    ('css/css-typed-om/stylevalue-serialization/cssStyleValue-cssom.html', 'typed om value or rule serialization; no rendered boxes'),
    ('css/css-typed-om/stylevalue-serialization/cssStyleValue-string.html', 'typed om value or rule serialization; no rendered boxes'),
    ('css/css-typed-om/stylevalue-serialization/cssUnparsedValue.html', 'typed om value or rule serialization; no rendered boxes'),
    ('css/css-typed-om/stylevalue-subclasses/cssUnparsedValue-empty.any.js', 'typed om style value object and CSSOM behavior'),
    ('css/css-typed-om/stylevalue-subclasses/cssUnparsedValue-indexed-getter-setter.html', 'typed om style value object and CSSOM behavior'),
    ('css/css-typed-om/stylevalue-subclasses/cssUnparsedValue-iterable.html', 'typed om style value object and CSSOM behavior'),
    ('css/css-typed-om/stylevalue-subclasses/cssUnparsedValue-length.html', 'typed om style value object and CSSOM behavior'),
    ('css/css-typed-om/stylevalue-subclasses/cssUnparsedValue.html', 'typed om style value object and CSSOM behavior'),
    ('css/css-ui/accent-color-computed.html', 'ui computed style and inheritance; no rendered box assertions'),
    ('css/css-ui/accent-color-parsing.html', 'ui syntax and value parsing outside the parsing directory'),
    ('css/css-ui/animation/caret-animation-parsing.html', 'ui syntax and value parsing outside the parsing directory'),
    ('css/css-ui/appearance-parsing.html', 'ui syntax and value parsing outside the parsing directory'),
    ('css/css-ui/appearance-serialization.html', 'ui value or rule serialization; no rendered boxes'),
    ('css/css-ui/caret-shape-parsing.html', 'ui syntax and value parsing outside the parsing directory'),
    ('css/css-ui/webkit-appearance-parsing.html', 'ui syntax and value parsing outside the parsing directory'),
    ('css/css-ui/webkit-appearance-serialization.html', 'ui value or rule serialization; no rendered boxes'),
    ('css/css-values/attr-parse-url.html', 'values syntax and value parsing outside the parsing directory'),
    ('css/css-values/attr-serialization.html', 'values value or rule serialization; no rendered boxes'),
    ('css/css-values/calc-dimension-serialization-order.html', 'values value or rule serialization; no rendered boxes'),
    ('css/css-values/calc-invalid-parsing.html', 'values syntax and value parsing outside the parsing directory'),
    ('css/css-values/calc-serialization-002.html', 'values value or rule serialization; no rendered boxes'),
    ('css/css-values/calc-serialization.html', 'values value or rule serialization; no rendered boxes'),
    ('css/css-values/calc-size/calc-size-parsing.html', 'values syntax and value parsing outside the parsing directory'),
    ('css/css-values/calc-size/interpolate-size-parsing.html', 'values syntax and value parsing outside the parsing directory'),
    ('css/css-values/ident-function-parsing.html', 'values syntax and value parsing outside the parsing directory'),
    ('css/css-values/inherit-function-parsing.html', 'values syntax and value parsing outside the parsing directory'),
    ('css/css-values/tree-counting/calc-sibling-function-parsing.html', 'values syntax and value parsing outside the parsing directory'),
    ('css/css-values/urls/url-request-modifiers-font-face-parsing.html', 'values syntax and value parsing outside the parsing directory'),
    ('css/css-values/urls/url-request-modifiers-import-parsing.sub.html', 'values syntax and value parsing outside the parsing directory'),
    ('css/css-values/viewport-units-parsing.html', 'values syntax and value parsing outside the parsing directory'),
    ('css/css-view-transitions/computed-style-no-active-transition.html', 'view transitions computed style and inheritance; no rendered box assertions'),
    ('css/css-view-transitions/navigation/with-types/at-rule-with-types-parsing.html', 'view transitions syntax and value parsing outside the parsing directory'),
    ('css/css-view-transitions/pseudo-computed-style-stays-in-sync-with-new-element.html', 'view transitions computed style and inheritance; no rendered box assertions'),
    ('css/css-view-transitions/pseudo-get-computed-style-clean-style.html', 'view transitions computed style and inheritance; no rendered box assertions'),
    ('css/css-view-transitions/pseudo-get-computed-style-escaped-star.html', 'view transitions computed style and inheritance; no rendered box assertions'),
    ('css/css-view-transitions/pseudo-get-computed-style.html', 'view transitions computed style and inheritance; no rendered box assertions'),
    ('css/css-viewport/computedStyle-zoom.html', 'viewport computed style and inheritance; no rendered box assertions'),
    ('css/css-viewport/zoom/computed-border-width-keywords.html', 'viewport computed style and inheritance; no rendered box assertions'),
    ('css/css-viewport/zoom/computed-column-rule-width-keywords.html', 'viewport computed style and inheritance; no rendered box assertions'),
    ('css/css-viewport/zoom/computed-initial.html', 'viewport computed style and inheritance; no rendered box assertions'),
    ('css/css-viewport/zoom/computed-outline-width-keywords.html', 'viewport computed style and inheritance; no rendered box assertions'),
    ('css/css-viewport/zoom/line-height-computed.html', 'viewport computed style and inheritance; no rendered box assertions'),
    ('css/css-viewport/zoom/matrix-zoom-anim-computed.html', 'viewport computed style and inheritance; no rendered box assertions'),
    ('css/css-viewport/zoom/svg-computed-style.html', 'viewport computed style and inheritance; no rendered box assertions'),
    ('css/css-viewport/zoom/text-indent-computed.html', 'viewport computed style and inheritance; no rendered box assertions'),
    ('css/css-viewport/zoom/translate-matrix-zoom-anim-accumulated-computed.html', 'transform animation accumulation with mixed percentage-translation geometry'),
    ('css/css-viewport/zoom/word-spacing-inherited-computed.html', 'viewport computed style and inheritance; no rendered box assertions'),
    ('css/css-writing-modes/text-combine-upright-parsing-digits-001.html', 'writing modes syntax and value parsing outside the parsing directory'),
    ('css/css-writing-modes/text-combine-upright-parsing-digits-002.html', 'writing modes syntax and value parsing outside the parsing directory'),
    ('css/css-writing-modes/text-combine-upright-parsing-invalid-001.html', 'writing modes syntax and value parsing outside the parsing directory'),
    ('css/css-writing-modes/text-combine-upright-parsing-invalid-002.html', 'writing modes syntax and value parsing outside the parsing directory'),
    ('css/css-writing-modes/text-combine-upright-parsing-valid-001.html', 'writing modes syntax and value parsing outside the parsing directory'),
    ('css/css-writing-modes/text-orientation-parsing-001.html', 'writing modes syntax and value parsing outside the parsing directory'),
    ('css/css-writing-modes/text-orientation-parsing-sideways-right-001.html', 'writing modes syntax and value parsing outside the parsing directory'),
    ('css/css-writing-modes/unicode-bidi-parsing-001.html', 'writing modes syntax and value parsing outside the parsing directory'),
    ('css/css-writing-modes/unicode-bidi-parsing-002.html', 'writing modes syntax and value parsing outside the parsing directory'),
    ('css/css-writing-modes/wm-propagation-body-computed-direction-001.html', 'writing modes computed style and inheritance; no rendered box assertions'),
    ('css/css-writing-modes/wm-propagation-body-computed-direction-002.html', 'writing modes computed style and inheritance; no rendered box assertions'),
    ('css/css-writing-modes/wm-propagation-body-computed-root.html', 'writing modes computed style and inheritance; no rendered box assertions'),
    ('css/css-writing-modes/wm-propagation-body-computed-writing-mode.html', 'writing modes computed style and inheritance; no rendered box assertions'),
    ('css/css-writing-modes/writing-mode-parsing-001.html', 'writing modes syntax and value parsing outside the parsing directory'),
    ('css/css-writing-modes/writing-mode-parsing-sideways-lr-001.html', 'writing modes syntax and value parsing outside the parsing directory'),
    ('css/css-writing-modes/writing-mode-parsing-sideways-rl-001.html', 'writing modes syntax and value parsing outside the parsing directory'),
    ('css/css-writing-modes/writing-mode-parsing-svg1-001.html', 'writing modes syntax and value parsing outside the parsing directory'),
    ('css/fill-stroke/webkit-text-stroke-computed.html', 'fill stroke computed style and inheritance; no rendered box assertions'),
    # Geometry Interfaces Module Level 1 (lane smalls4, queue 117, main's ruling smalls4-1, 2026-12-01):
    # DOMPoint, DOMRect, DOMQuad and DOMMatrix value objects, their arithmetic, parsing and
    # serialization. A ratified-track CSS WG spec all three browsers ship (DOMMatrix, DOMPoint,
    # DOMQuad, DOMRect, WebKitCSSMatrix), not tentative, no layout: the files compute on numbers.
    # DOMRectList.html alone is out (it reads getClientRects() of a laid-out element and expects
    # one box; an exclusion below).
    ('css/geometry/', 'Geometry Interfaces 1: DOMPoint, DOMRect, DOMQuad and DOMMatrix value objects, their arithmetic, parsing and serialization; no layout'),
    ('css/mediaqueries/aspect-ratio-serialization.html', 'mediaqueries value or rule serialization; no rendered boxes'),
    ('css/mediaqueries/at-custom-media-parsing.html', 'mediaqueries syntax and value parsing outside the parsing directory'),
    ('css/mediaqueries/match-media-parsing.html', 'mediaqueries syntax and value parsing outside the parsing directory'),
    ('css/mediaqueries/mq-escaped-serialization.html', 'mediaqueries value or rule serialization; no rendered boxes'),
    # Lane icon2 (main's ruling icon2-1, 2026-11-29): Media Queries 5's user-preference and
    # display features, matchMedia only, no geometry. Shipped (wpt.fyi stable 2026-11-28, Chrome /
    # Firefox / Safari): prefers-color-scheme 18/18/18, prefers-contrast 26/26/26,
    # prefers-reduced-motion 16/16/16, forced-colors 16/16/16, dynamic-range 18/21/18 of 23,
    # prefers-reduced-transparency (Chrome alone ships it) 17/13/13 of 17, inverted-colors (Safari
    # alone) 11/11/15 of 15. Not prefers-reduced-data.html: no browser ships it (13/17 in all three),
    # so it stays out by the scope line (the user's ruling icon2-7, 2026-11-29); the feature itself is
    # implemented by the user's ruling icon2-5 and pinned by src/css/media_queries.zig's tests.
    ('css/mediaqueries/prefers-color-scheme.html', 'MQ5 12.5 prefers-color-scheme through matchMedia (lane icon2)'),
    ('css/mediaqueries/prefers-contrast.html', 'MQ5 12.3 prefers-contrast through matchMedia (lane icon2)'),
    ('css/mediaqueries/prefers-reduced-motion.html', 'MQ5 12.1 prefers-reduced-motion through matchMedia (lane icon2)'),
    ('css/mediaqueries/prefers-reduced-transparency.html', 'MQ5 12.2 prefers-reduced-transparency through matchMedia; Chrome ships it (lane icon2)'),
    ('css/mediaqueries/forced-colors.html', 'MQ5 12.4 forced-colors through matchMedia (lane icon2)'),
    ('css/mediaqueries/inverted-colors.html', 'MQ5 6.6 inverted-colors through matchMedia; Safari ships it (lane icon2)'),
    ('css/mediaqueries/dynamic-range.html', 'MQ5 6.5 dynamic-range through matchMedia (lane icon2)'),

    # --- Editing and syntax quirks, without caret/box geometry. ------------
    ('editing/',              'editing commands, DOM mutations and input events; geometry exceptions below'),
    ('quirks/classname-query-after-sibling-adoption.html', 'quirks-mode class-name matching after adoption'),
    ('quirks/hashless-hex-color/', 'quirks-mode CSS color parsing'),
    ('quirks/unitless-length/', 'quirks-mode CSS length parsing'),
    ('quirks/supports.html',   'quirks-mode CSS.supports and conditional declaration parsing'),

    # --- Scripting and the event loop. -------------------------------------
    ('html/webappapis/timers/',                   'setTimeout/setInterval and their clamping'),
    ('html/webappapis/microtask-queuing/',        'queueMicrotask and microtask ordering'),
    ('html/webappapis/structured-clone/',         'postMessage payloads'),
    # HTML Infrastructure (surveyed and approved 2026-11-26 4:14 AM ET, lane sab1):
    # 69 testharness files in MANIFEST (1 reftest excluded by testharness-only rule;
    # 1 .xhtml file excluded by blanket XML-format rule; 5 query-encoding geometry+decoder
    # files and 3 WebCodecs/MSE transfer files excluded below -> 60 files in 0.1).
    ('html/infrastructure/',
     'HTML infrastructure: common DOM collections, structured clone / SharedArrayBuffer, URL resolution and base URLs (geometry/decoder/WebCodecs/MSE exclusions below)'),
    ('html/webappapis/scripting/',                'onX handlers, error reporting'),
    ('html/webappapis/atob/',                     'base64'),
    ('html/webappapis/dynamic-markup-insertion/', 'innerHTML, document.write'),

    # --- Element interfaces. -----------------------------------------------
    ('html/semantics/forms/',              'form controls: value, checkedness, validation, submission'),
    ('html/semantics/scripting-1/',        '<script> loading and execution'),
    ('html/semantics/document-metadata/',  'title, link, style, meta, base'),
    ('html/semantics/selectors/',          'querySelector / matches'),
    ('html/semantics/tabular-data/',       'table element parsing quirks'),
    ('html/semantics/the-button-element/', 'button'),
    ('html/semantics/links/',              'a, href'),
    ('html/semantics/embedded-content/the-iframe-element/', 'iframe, full spec minus rendering'),
    # Media elements and text tracks (the integrator, 2026-11-23, lane vtt1's survey: 312 testharness
    # sources, 7 tentative out by the blanket rule; reftests and crashtests are not testharness). A file that
    # only waits on a video or non-WAV audio decoder is needs-decoder in tools/wpt_gate_exemptions.txt.
    ('html/semantics/embedded-content/media-elements/',
     'audio/video: resource selection, loading, the media timeline, and text tracks (TextTrack, TextTrackCue, VTTCue, <track>)'),
    # Surveyed and approved by the integrator (2026-11-25 4:46 PM ET, lane media1): 39 testharness files
    # across both directories (reftests and crashtests are not testharness); 20 viewport/IntersectionObserver
    # lazy-loading files are excluded below as geometry; 1 needs-renderer and 5 needs-decoder in exemptions.
    ('html/semantics/embedded-content/the-audio-element/',
     'audio element: Audio() constructor and eager/deferred loading'),
    ('html/semantics/embedded-content/the-video-element/',
     'video element: tabindex, empty src, dimensions, eager/deferred loading'),
    ('webvtt/api/',     'WebVTT 9: VTTCue and VTTRegion'),
    ('webvtt/parsing/', 'WebVTT 6: file parsing through <track>, cue text parsing through getCueAsHTML; webvtt/rendering/ is reftests only (geometry)'),
    # Lane ifr1 b1 (the integrator, 2026-11-14): Fullscreen is a WHATWG Living
    # Standard all three browsers ship; Crane keeps its state functional (the
    # fullscreen flag, the fullscreen element, its events, :fullscreen), nothing
    # drawn. Geometry, screen-size and reftest-only files are excluded below.
    ('fullscreen/', 'Fullscreen API: requestFullscreen/exitFullscreen, the fullscreen element and events, :fullscreen; geometry exceptions below'),
    # Lane tpw (the integrator, 2026-11-22 12:50 AM ET, under the scope line): Page Visibility is HTML's
    # (6.2, all three browsers ship it); Screen Orientation is the W3C Screen Orientation API, whose
    # ScreenOrientation (type, angle, onchange, lock/unlock) Chrome and Firefox ship and whose reading half
    # Safari ships. Crane implements both (system visibility from the platform; lock() rejects with
    # NotSupportedError, as desktop Chrome). Manual and tentative files are out by the blanket rules; the
    # screen-orientation files that need a device able to lock the orientation are excluded below.
    ('page-visibility/', 'Page Visibility (HTML 6.2): visibilityState, hidden, visibilitychange, through minimize/restore and unload'),
    ('screen-orientation/', 'Screen Orientation API: ScreenOrientation reading, change events, lock/unlock argument and state checks; device-lock files excluded below'),
    # Lane tpw (the integrator, 2026-11-22 2:56 AM ET): Resize Observer 1 (W3C, all three browsers ship it); Crane
    # implements it (lane tpf 227027b88: the gather/broadcast steps at the rendering steps, sizes from the renderer
    # protocol, 0x0 with none). The first observation fires at 0x0 too (lastReportedSizes starts (-1,-1)), so
    # callback, observe/unobserve/disconnect, error and IDL files are in; files whose every subtest needs a box
    # size or a size change are excluded below (measured on a runner of lane/tpf d68a3ec18).
    ('resize-observer/', 'Resize Observer: observe/unobserve/disconnect, the first observation, callbacks, errors, IDL; geometry files excluded below'),

    # --- iframe needs real browsing contexts; navigation needs the rest. ----
    ('html/browsers/windows/',           'nested browsing contexts, contentWindow'),
    ('html/browsers/the-window-object/', 'window, cross-document postMessage'),
    ('html/browsers/origin/',            'same-origin checks for iframe'),
    ('html/browsers/history/',           'session history'),
    ('html/browsers/browsing-the-web/navigating-across-documents/',
                                         'navigate to a URL and load a document'),
    ('html/browsers/browsing-the-web/history-traversal/',  'back / forward'),
    ('html/browsers/browsing-the-web/unloading-documents/', 'beforeunload, unload'),
    ('html/browsers/browsing-the-web/back-forward-cache/', 'history document preservation and restoration; geometry exceptions below'),
    ('html/browsers/browsing-the-web/overlapping-navigations-and-traversals/', 'ordering and cancellation of concurrent navigations'),
    ('html/cross-origin-', 'cross-origin policies, isolation and navigation; COOP/COEP implementation is separately queued'),

    # --- Networking. All of it through libcurl. ----------------------------
    ('fetch/api/',     'Fetch API; already reaches LibcurlBackend'),
    ('fetch/metadata/', 'Sec-Fetch request metadata and redirect behavior'),
    ('fetch/content-encoding/zstd/', 'HTTP Zstandard content decoding'),
    ('fetch/fetch-later/', 'deferred Fetch API; merged Fetch spec, approved by the user 2026-10-22'),
    ('fetch/data-urls/', 'the data: URL processor and forgiving-base64 (Fetch); all three browsers pass every subtest (wpt.fyi stable, 2026-11-24); approved by the integrator 2026-11-24, lane core1'),
    ('xhr/',           'XMLHttpRequest; today calls simulateFetch, must route to fetch'),
    ('websockets/',    'WebSocket API; WebSocketStream remains deferred below'),
    ('cookiestore/',   "CookieStore; must unify onto curl's cookie engine"),

    # --- Already in the runner's scope and largely working. ----------------
    ('navigation-api/', 'Navigation API - in scope: a headless engine navigates'),
    ('url/', 'URL'), ('urlpattern/', 'URLPattern'), ('encoding/', 'Encoding'),
    ('console/', 'Console'), ('mimesniff/', 'MIME Sniffing'), ('streams/', 'Streams'),
    ('webidl/', 'WebIDL'),
    # Lane tpw (the integrator, 2026-11-22 10:51 AM ET, under the scope line): ECMA-402 leaves a locale's
    # formatted output implementation-defined, and this file pins what web compatibility requires of it
    # (U+0020 before AM/PM in en and en-US, yyyy-mm-dd for en-CA and sv-SE; Chromium 1414292 and 1418727,
    # Mozilla 1864612). ECMA-402 is a ratified Ecma standard, the file is not tentative and reads no
    # geometry, and all three browsers ship it (wpt.fyi aligned runs at a3830cd8f7: Chrome 158, Firefox 160,
    # Safari 27.2 4/4 each). Crane answers through V8's ICU (lane icu1): 3/4 on generation 236, 4/4 with ICU.
    ('ecmascript/locale-compat.html', 'ECMA-402 web-compat requirements on implementation-defined locale formatting (all three browsers ship them)'),
    # Lane tpw (the integrator, 2026-11-22 10:57 AM ET, the same scope line): RegExp lookbehind assertions
    # (ECMA-262 since ES2018, ratified; V8's port of test262's built-ins/RegExp/lookBehind cases), not
    # tentative, no geometry; all three browsers ship it (wpt.fyi aligned runs at a3830cd8f7: Chrome 158,
    # Firefox 160, Safari 27.2 17/17 each).
    ('ecmascript/regexp-lookbehind.html', 'ECMA-262 RegExp lookbehind assertions (ES2018; all three browsers ship them)'),

    # --- Tier 1: core headless APIs real apps and agents use (the user, 2026-10-01). ---
    ('shadow-dom/',    'DOM Standard shadow trees, slots, retargeting'),
    ('IndexedDB/',     'IndexedDB'),
    ('WebCryptoAPI/',  'Web Crypto (crypto.subtle, getRandomValues)'),
    # Lane webauthn1 (the integrator, 2026-11-28 3:24 AM ET: "worklist 54 files approved"): Web
    # Authentication Level 3 against virtual authenticators (testdriver's WebAuthn WebDriver extension
    # commands); the two .tentative files stay out by the blanket tentative exclusion.
    ('webauthn/',      'Web Authentication L3: navigator.credentials, PublicKeyCredential, virtual authenticators'),
    ('webstorage/',    'localStorage / sessionStorage and storage events'),
    ('domxpath/',      'document.evaluate / XPath'),
    ('domparsing/',    'DOMParser, XMLSerializer, innerHTML/outerHTML, insertAdjacentHTML'),
    ('selection/',     'Selection API'),
    ('cookies/',       'HTTP cookie semantics through libcurl'),
    ('wasm/core/',     'WebAssembly core conformance'),
    ('wasm/jsapi/',    'WebAssembly JavaScript API'),
    ('wasm/webapi/',   'WebAssembly Web API integration'),
    ('wasm/serialization/', 'WebAssembly module serialization'),
    ('wasm/create_multiple_memory.worker.js', 'WebAssembly memory creation in workers'),
    # Wide arithmetic is the explicit approved tentative entry above.
    # Other WebAssembly proposals remain outside these core/API prefixes.
    ('FileAPI/',       'Blob, File, FileReader, blob URLs'),
    ('workers/',       'dedicated and shared workers'),

    # --- Tier 2: security, performance timing, service workers (the user, 2026-10-01). ---
    ('referrer-policy/',           'Referrer Policy'),
    ('content-security-policy/',   'Content Security Policy'),
    # HTML 7.7 X-Frame-Options (the integrator, 2026-11-25 7:41 PM ET, lane xfo1):
    # all 6 files are testharness, 0 geometry, merged HTML spec, shipped by all
    # three browsers (wpt.fyi c197984917: Chrome 160 / Firefox 163 / Safari 257).
    ('x-frame-options/',           'X-Frame-Options framing control (HTML 7.7)'),
    ('mixed-content/',             'Mixed Content'),
    ('cors/',                      'CORS'),
    ('subresource-integrity/',     'Subresource Integrity'),
    ('trusted-types/',             'Trusted Types'),
    ('sanitizer-api/',             'HTML Sanitizer API'),
    ('upgrade-insecure-requests/', 'Upgrade Insecure Requests'),
    ('service-workers/',           'Service Workers and the Cache API'),
    ('user-timing/',               'User Timing'),
    ('resource-timing/',           'Resource Timing'),
    ('navigation-timing/',         'Navigation Timing'),
    ('performance-timeline/',      'Performance Timeline'),
    # Lane loaf1 (the integrator's approval, 11:12 AM ET 2026-11-28): Long
    # Animation Frames, which Chrome ships (wpt.fyi stable 2026-11-28 at WPT
    # 67903cd58b: Chrome 158 129/158; Firefox 161 and Safari 27.2 ship none -
    # mozilla/standards-positions#929 positive, bug 1348405 in progress). The
    # 13 tentative files stay out by the blanket rule: the conditional-*
    # (Edge's Conditional Tracing explainer), congested-moment-worker,
    # script-count, performance-bind, stream-source-location and
    # promise-import (spec PR #46 open) - none in the Editor's Draft.
    ('long-animation-frame/',      'Long Animation Frames'),
    # Lane bindfix2 batch 2 ([ruling bindfix2-3], the integrator's approval,
    # 2026-11-29): Event Timing's counts and interactions, which all three
    # ship (wpt.fyi stable 2026-11-28 at WPT 67903cd58b: event-counts-zero,
    # event-click-counts, event-counts-maplike-validate-iterators and
    # interaction-count-click/-press-key/-tap 1/1 in Chrome 158, Firefox 161
    # and Safari 27.2; idlharness.window 33/34 in each). Only these files: the
    # rest of event-timing/ asserts durations measured to the next paint and
    # pointer geometry, which wait for a renderer.
    ('event-timing/event-counts-', 'Event Timing: performance.eventCounts'),
    ('event-timing/event-click-counts.html', 'Event Timing: eventCounts after clicks'),
    ('event-timing/interaction-count-', 'Event Timing: performance.interactionCount'),
    ('event-timing/idlharness', 'Event Timing: interface shape conformance'),
    ('hr-time/',                   'High Resolution Time'),
    ('beacon/',                    'Beacon'),
    ('eventsource/',               'Server-Sent Events'),
    ('webmessaging/',              'MessageChannel, BroadcastChannel, postMessage'),
    ('web-locks/',                 'Web Locks'),
    ('compression/',               'Compression Streams'),
    ('permissions/',               'Permissions API'),
    # Lane clip1 (GitHub #125, [ruling clip1-1], the integrator 2026-12-05): the
    # Clipboard API and events - navigator.clipboard, Clipboard, ClipboardItem
    # and the copy/cut/paste events. A W3C Working Draft all three browsers ship
    # (wpt.fyi stable runs at 76f161bdd1, 2026-12-04: Chrome 158 237/253,
    # Firefox 161 201/253, Safari 27.2 184/246 subtests over clipboard-apis/).
    # Its .tentative. files stay out by the blanket rule; the -manual files are
    # not testharness.
    ('clipboard-apis/',            'Async Clipboard API, ClipboardItem and clipboard events'),
    # Lane geo1 (2026-11-26): W3C Geolocation API (CR 26 March 2026) + §12
    # emulation + CDP Emulation.setGeolocationOverride. All 24 testharness files
    # pass with 0 blockers: Crane 130/134 subtests (generation 240,
    # sweep-8701bfc69) against Chrome 157 127/134, Firefox 160 107/134 and
    # Safari 27.2 94/133 on wpt.fyi's aligned stable runs at 2358bd4835
    # (2026-11-13; runs 4786307730243584, 4877168468033536, 6479119966273536;
    # legacy_status over these 24 files, re-read by lane smalls3 2026-12-01).
    # Crane fails 4: the two accuracyMode "approximate" subtests (getCurrent-
    # and watchPosition-accuracyMode) - accuracyMode is in no merged spec
    # (w3c/geolocation PR #195 closed unmerged, PR #233 open; absent from the
    # 2026-11-18 Editor's Draft) and no browser passes them on wpt.fyi, whose
    # runs are desktop builds - and two subtests of non-fully-active.https.html
    # whose error path ends in assert_false(result.success) with `success`
    # undefined. The three accuracyMode files stay (ruling smalls3-9): Chrome
    # ships accuracyMode on Android since 153 (chromestatus 5143609755828224,
    # desktop planned for 165; Chromium 85c0fa332560
    # components/content_settings/core/common/features.cc
    # kApproximateGeolocationPermission enabled by default on Android, and
    # runtime_enabled_features.json5 ApproximateGeolocationWebVisibleAPI
    # "stable" there), while Gecko and WebKit have no accuracyMode in
    # PositionOptions (Firefox's standards position: negative; WebKit's:
    # support). Same results at fe0710b861 (2026-11-30).
    ('geolocation/',               'W3C Geolocation API (CR 2026-03-26) and §12 emulation'),
    # Lane rc9 Part C survey (2026-11-26): the 6 non-geometry IntersectionObserver
    # API testharness files (35/35 PASS, 0 blockers on server1; the other 144 files
    # assert layout/scroll/box geometry and stay out until a 0.2 renderer exists).
    ('intersection-observer/observer-attributes.html', 'IntersectionObserver constructor defaults and attribute getters (no geometry)'),
    ('intersection-observer/observer-exceptions.html', 'IntersectionObserver constructor and observe() validation (no geometry)'),
    ('intersection-observer/observer-callback-arguments.html', 'IntersectionObserver callback this and arguments (no geometry)'),
    ('intersection-observer/callback-cross-realm-report-exception.html', 'IntersectionObserver cross-realm exception reporting (no geometry)'),
    ('intersection-observer/thresholds-frozen-array.html', 'IntersectionObserver.thresholds FrozenArray (no geometry)'),
    ('intersection-observer/root-margin-scroll-margin-units.html', 'IntersectionObserver rootMargin/scrollMargin unit serialization (no geometry)'),
    # Lane smalls2 io2 (2026-11-28, main's approval 12:10 AM ET 11-29): run the
    # update intersection observations steps 5-6 (another document; outside the
    # root's containing block chain, read from computed style) are geometry-free
    # since smalls2; all three browsers ship IntersectionObserver. Tip 10/10
    # STABLE, base 0/10 (server1, repeat series, pair smalls2-io).
    ('intersection-observer/explicit-root-different-document.html', 'IntersectionObserver step 5: a target in another document is not intersecting (no geometry since smalls2)'),
    ('intersection-observer/not-in-containing-block-chain.html', 'IntersectionObserver step 6: a target outside the root\'s containing block chain is not intersecting (no geometry since smalls2)'),
    # Codex row 131's candidates (2026-11-01): files its CSS property-family work
    # changed outside the parsing directories, screened against the scope line
    # (merged or ratified spec, shipped by at least one browser, not tentative, no
    # geometry). 58 of its 68 qualify; the other ten read laid-out sizes or are
    # tentative. Measured per file in tmp/analysis/archive/codex-cssfam-row131/.
    ('css/css-break/animation/break-no-interpolation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/css-break/animation/orphans-interpolation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/css-break/animation/widows-interpolation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/css-break/page-break-important.html', 'property syntax, cascade or computed value outside the parsing directory'),
    ('css/css-break/page-break-legacy-shorthands.html', 'property syntax, cascade or computed value outside the parsing directory'),
    ('css/css-font-loading/empty-family-load.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/font-face-reject.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontface-css-connected-descriptors.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontface-font-variation-settings-persisted-js-api.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontface-fonts-loading.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontface-invalid-arraybuffer.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontface-loadingevent.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontface-override-descriptor-getter-setter.sub.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontface-width.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontfaceset-clear-css-connected.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontfaceset-delete-css-connected.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontfaceset-has.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontfaceset-load-css-connected.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontfaceset-load-css-wide-keywords.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontfaceset-load-var.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontfaceset-update-after-stylesheet-change.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/fontfacesetloadevent-constructor.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/historical.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/idlharness.https.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-font-loading/nonexistent-file-url.html', 'CSS Font Loading API: FontFace and FontFaceSet'),
    ('css/css-fonts/animations/font-palette-animation-not-specified-endpoints.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/css-fonts/animations/font-palette-interpolation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/css-fonts/animations/multiple-elements-font-palette-animation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/css-fonts/font-palette-vs-shorthand.html', 'property syntax, cascade or computed value outside the parsing directory'),
    ('css/css-images/animation/object-view-box-interpolation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/css-lists/animations/list-style-image-interpolation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/css-lists/counter-important.html', 'property syntax, cascade or computed value outside the parsing directory'),
    ('css/css-lists/list-style-type-transition-tree-scope-custom-ident.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/css-lists/list-style-type-transition-tree-scope-keyword.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/css-lists/nested-list-with-list-style-type-none.html', 'property syntax, cascade or computed value outside the parsing directory'),
    ('css/css-tables/animations/border-spacing-interpolation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-anchor-composition.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-anchor-interpolation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-distance-composition.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-distance-interpolation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-interpolation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-path-composition.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-path-coord-box-interpolation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-path-interpolation-001.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-path-interpolation-002.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-path-interpolation-003.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-path-interpolation-004.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-path-interpolation-005.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-path-interpolation-006.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-path-interpolation-007.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-path-interpolation-008.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-path-interpolation-009.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-position-composition.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-position-interpolation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-rotate-composition.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-rotate-interpolation-math-functions.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/animation/offset-rotate-interpolation.html', 'computed values sampled from animations and transitions (no geometry)'),
    ('css/motion/offset-supports-calc.html', 'property syntax, cascade or computed value outside the parsing directory'),

    # HTML 13.2.8 "Speculative HTML parsing" (lane pscan1, 2026-11-21; main's GO 5:46 AM ET, ASK A): the
    # speculative parser a waiting HTML parser runs, a section of the HTML Standard all three browsers ship
    # (aligned stable runs at 2358bd4835: of these 126 files 89 pass in Chrome 157, Firefox 160 and Safari
    # 27.2, 30 in two of them). The generated files keep their .tentative names because the section leaves
    # the mechanism open; each is listed here, exactly, to waive only the tentative exclusion below.
    ('html/syntax/speculative-parsing/generated/document-write/base-href-script-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/base-in-dsd.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/base-nonexistent.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/image-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/img-data-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/img-src-crossorigin.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/img-src-loading-lazy.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/img-src-referrerpolicy-no-referrer.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/img-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/img-srcset.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-no-rel.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-rel-alternate-stylesheet.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-rel-preload-as-font-crossorigin.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-rel-preload-as-image.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-rel-preload-as-script.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-rel-preload-as-style.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-rel-stylesheet-crossorigin.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-rel-stylesheet-disabled.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-rel-stylesheet-integrity.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-rel-stylesheet-nomatch-media.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-rel-stylesheet-referrerpolicy-no-referrer.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-rel-stylesheet-type-text-css.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-rel-stylesheet-unsupported-type.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/link-rel-stylesheet.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/math-font-face-script-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/math-font-script-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/math-script-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/meta-charset-script-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/meta-csp-img-src-asterisk.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/meta-csp-img-src-in-dsd.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/meta-csp-img-src-none.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/meta-referrer-no-referrer-img-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/meta-viewport-link-stylesheet-media.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/nested-template-shadowrootmode-1.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/nested-template-shadowrootmode-2.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/picture-source-br-img.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/picture-source-no-img.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/picture-source-nomatch-media.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/picture-source-unsupported-type.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/script-src-async.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/script-src-crossorigin.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/script-src-defer.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/script-src-integrity.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/script-src-module.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/script-src-nomodule.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/script-src-referrerpolicy-no-referrer.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/script-src-type-application-ecmascript.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/script-src-unsupported-type.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/script-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/svg-image-href.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/svg-image-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/svg-image-xlinkhref.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/svg-script-href.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/svg-script-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/svg-script-xlinkhref.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/template-img-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/template-link-stylesheet.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/template-script-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/template-shadowrootmode-img-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/template-shadowrootmode-link-stylesheet.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/template-shadowrootmode-script-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/video-poster.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/document-write/xmp-script-src.tentative.sub.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/base-href-script-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/base-in-dsd.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/base-nonexistent.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/image-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/img-data-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/img-src-crossorigin.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/img-src-loading-lazy.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/img-src-referrerpolicy-no-referrer.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/img-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/img-srcset.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-no-rel.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-rel-alternate-stylesheet.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-rel-preload-as-font-crossorigin.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-rel-preload-as-image.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-rel-preload-as-script.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-rel-preload-as-style.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-rel-stylesheet-crossorigin.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-rel-stylesheet-disabled.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-rel-stylesheet-integrity.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-rel-stylesheet-nomatch-media.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-rel-stylesheet-referrerpolicy-no-referrer.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-rel-stylesheet-type-text-css.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-rel-stylesheet-unsupported-type.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/link-rel-stylesheet.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/math-font-face-script-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/math-font-script-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/math-script-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/meta-charset-script-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/meta-csp-img-src-asterisk.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/meta-csp-img-src-in-dsd.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/meta-csp-img-src-none.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/meta-referrer-no-referrer-img-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/meta-viewport-link-stylesheet-media.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/nested-template-shadowrootmode-1.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/nested-template-shadowrootmode-2.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/picture-source-br-img.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/picture-source-no-img.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/picture-source-nomatch-media.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/picture-source-unsupported-type.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/script-src-async.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/script-src-crossorigin.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/script-src-defer.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/script-src-integrity.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/script-src-module.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/script-src-nomodule.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/script-src-referrerpolicy-no-referrer.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/script-src-type-application-ecmascript.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/script-src-unsupported-type.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/script-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/svg-image-href.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/svg-image-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/svg-image-xlinkhref.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/svg-script-href.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/svg-script-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/svg-script-xlinkhref.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/template-img-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/template-link-stylesheet.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/template-script-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/template-shadowrootmode-img-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/template-shadowrootmode-link-stylesheet.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/template-shadowrootmode-script-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/video-poster.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
    ('html/syntax/speculative-parsing/generated/page-load/xmp-script-src.tentative.html', 'HTML 13.2.8 speculative HTML parsing (shipped by all three browsers)'),
]

# Substring or prefix -> why it is out. Only the two tentative rules below
# allow an exact-path INCLUDE exception; every other exclusion wins.
EXCLUDE = [
    # DOMRectList.html: getClientRects() of a <div> must answer one DOMRect, a layout box (needs-renderer;
    # the other css/geometry/ files compute on numbers) - lane smalls4, queue 117.
    ('css/geometry/DOMRectList.html', 'asserts getClientRects() answers one laid-out box: geometry, needs a renderer'),
    # DOMMatrix2DInit-validate-fixup.html: every subtest drives CanvasRenderingContext2D (setTransform and
    # addPath with a DOMMatrix2DInit) and canvas is 0.2 (the user's 2026-11-21 ruling, canvas pixels and
    # layout in 0.2; main's ruling smalls4-2). The DOMMatrix2DInit validate-and-fixup itself is pinned
    # through DOMMatrix by DOMMatrixInit-validate-fixup.html, which stays in.
    ('css/geometry/DOMMatrix2DInit-validate-fixup.html', 'every subtest calls CanvasRenderingContext2D setTransform/addPath: canvas is 0.2'),
    # Permissions-Policy clipboard-read / clipboard-write: Chrome alone gates the
    # Clipboard API on them (clipboard_promise.cc ValidatePreconditions), every
    # file here is tentative - six spell it "-tentative." and escape the blanket
    # pattern below - and the feature waits for queue 230 ([ruling clip1-1]).
    ('clipboard-apis/permissions-policy/', 'tentative Permissions-Policy clipboard features (Chrome only); queue 230'),
    # Group a remains deferred. Exact-path INCLUDE entries above record the
    # user's approved exceptions; they bypass only these tentative patterns.
    ('/tentative/', 'tentative features await individual scope approval'),
    ('.tentative.', 'tentative features await individual scope approval'),
    # Group e decisions, 2026-10-22: drafts/unmerged proposals are not yet in
    # the 0.1 worklist, even when one browser ships them.
    ('dom/observable/', 'WICG draft; deferred by the user 2026-10-22'),
    ('html/anonymous-iframe/', 'WICG draft; deferred by the user 2026-10-22'),
    ('html/document-isolation-policy/', 'WICG draft; deferred by the user 2026-10-22'),
    ('fetch/orb/', 'unmerged Fetch proposal; deferred by the user 2026-10-22'),
    # The integrator's ruling (2026-11-12 08:45 UTC, lane nav2 b10's finding) under the same line: HTML's
    # speculation rules section calls prerender rules "not-yet-accepted extensions" from WICG's
    # Prerendering Revamped (a UA may treat "prerender" as "prefetch"). Only Chrome ships them
    # (wpt.fyi stable 24ddf405a0: Chrome 157 passes, Firefox 160 ERROR "speculationrules must be
    # supported", Safari 27.2 TIMEOUT). The other pagereveal/ files stay. Revisit when prerendering
    # is merged into HTML.
    ('html/browsers/browsing-the-web/history-traversal/pagereveal/order-in-prerender-activation.https.html',
     'pagereveal at prerender activation: speculation-rules prerendering is a WICG draft only Chrome ships'),
    # The integrator's ruling (2026-11-12 10:30 UTC, lane sw2 b1's finding) under the same line: the file
    # freezes a frame with test_driver.freeze() and asserts Client.lifecycleState ("frozen"/"active"), both
    # from WICG Page Lifecycle (specs/idl/page-lifecycle.idl's partial interface Client), a Community Group
    # draft no browser ships (Chromium keeps lifecycleState behind a runtime flag). wpt.fyi stable
    # 24ddf405a0: Chrome 157, Firefox 160 and Safari 27.2 all TIMEOUT at "Test Clients.matchAll()", as
    # Crane does. Revisit when Page Lifecycle is ratified or ships.
    ('service-workers/service-worker/clients-matchall-frozen.https.html',
     'Client.lifecycleState + test_driver.freeze: WICG Page Lifecycle, shipped by no browser'),
    # The integrator's ruling (2026-11-12 10:43 UTC, lane sw2 b1's finding) under the same line (WICG drafts
    # wait even when Chrome ships them): navigator.storageBuckets is WICG Storage Buckets, a Community Group
    # draft (mozilla/standards-positions#475 positive, WebKit/standards-positions#181 open). wpt.fyi stable
    # 24ddf405a0: Chrome 157 passes (shipped since 122), Firefox 160 and Safari 27.2 0/2. Both worklist files
    # that read navigator.storageBuckets leave; Storage Buckets is a feature-queue item after 0.1.
    ('IndexedDB/storage-buckets.https.any.js', 'navigator.storageBuckets: WICG Storage Buckets, only Chrome ships'),
    ('service-workers/cache-storage/cache-storage-buckets.https.any.js',
     'navigator.storageBuckets: WICG Storage Buckets, only Chrome ships'),
    ('websockets/stream/', 'unmerged WebSocketStream proposal; deferred by the user 2026-10-22'),

    # Anything that needs layout or paint. Crane is the web platform; the host
    # supplies pixels.
    ('html/rendering/',                         'rendering'),
    ('/canvas/',                                'graphics'),
    ('dom/events/scrolling/',                   'needs layout'),
    ('dom/events/non-cancelable-when-passive/', 'scroll/touch, needs layout'),
    ('html/browsers/browsing-the-web/scroll-to-fragid/', 'needs layout'),

    # 2026-10-21 proposal: exclude measured boxes and coordinate hit-testing,
    # not style reads used only to flush. Mixed files retain their functional
    # subtests; the proposal evidence names their layout-only subtests.
    # The accname alt_counter files are in since 2026-11-24 (lane a11y1, the integrator): Crane's result
    # equals Firefox 160's and Safari 27.2's subtest by subtest (follows-majority in
    # tools/wpt_gate_exemptions.txt); only Chrome names an alt counter.
    ('css/cssom/caretPositionFromPoint', 'asserts caret offsets from hit-tested viewport coordinates'),
    # css/css-properties-values-api/animation/ is back in (2026-11-01): it was out
    # from 2026-10-25 only until an animation engine was planned, and the user
    # put web-animations/ in 0.1 on 2026-10-29. Its files animate registered
    # custom properties with element.animate() and read getComputedStyle - no
    # geometry. Its tentative files stay out by the blanket rule.
    ('css/css-variables/variable-reference-perspective-origin.html', 'every case asserts perspective-origin percentages resolved against the used 200px box'),
    ('css/css-variables/variable-animation-guaranteed-invalid.html', 'check-layout-th asserts each animated box offsetWidth (the invalid case stretches to its container)'),
    ('web-animations/responsive/fill-forwards-viewport-units.html', 'every assertion resolves vw against an iframe viewport resized through its laid-out width'),
    ('css/css-properties-values-api/at-property-viewport-units.html', 'asserts viewport units against the laid-out 400x200 iframe viewport'),
    ('css/css-properties-values-api/at-property-viewport-units-dynamic.html', 'asserts viewport units after resizing the laid-out iframe viewport'),
    ('css/cssom/caretRangeFromPoint', 'asserts caret ranges from hit-tested viewport coordinates'),
    ('css/cssom/computed-style-002.html', 'asserts percentage width resolved against iframe width'),
    ('css/cssom/computed-style-003.html', 'asserts percentage width after iframe display/layout changes'),
    ('css/cssom/computed-style-004.html', 'asserts percentage width after nested iframe resizing'),
    ('css/cssom/getComputedStyle-layout-dependent-', 'asserts used percentage width after inline/block box reconstruction'),
    ('css/cssom/getComputedStyle-insets-relpos-inline.html', 'asserts inset pixels resolved against inline containing-block width'),
    ('css/cssom/getComputedStyle-insets-grid.html', 'asserts auto inset pixels resolved against grid-area edges'),
    ('css/cssom/getComputedStyle-sticky-pos-percent.html', 'asserts sticky top resolves to 250px from container height'),
    ('css/cssom/getComputedStyle-dynamic-subdoc.html', 'asserts media-query color after changing the laid-out iframe viewport width'),
    ('fetch/metadata/generated/element-video-poster.', 'every case waits for rendered video clientWidth to equal the poster width'),
    ('fetch/metadata/generated/element-img-environment-change.', 'every case waits for srcset selection after changing the laid-out iframe viewport width'),
    ('css/selectors/i18n/css3-selectors-lang-', 'selector matches are asserted solely through measured offsetWidth'),
    ('css/css-grid/parsing/grid-template-columns-computed-implicit-track.html', 'all resolved track lists assert a leading implicit track sized from grid item width'),
    ('css/css-grid/parsing/grid-template-rows-computed-implicit-track.html', 'all resolved track lists assert a leading implicit track sized from grid item height'),
    ('css/css-grid/parsing/grid-template-repeat-auto-computed-withcontent-', 'all resolved track lists assert auto-fit track collapse and auto-fill counts from grid placement and size'),
    ('css/css-grid/parsing/grid-template-columns-intrinsic-auto-repeat-computed.tentative.html', 'all resolved track sizes require intrinsic grid-lanes layout'),
    ('css/css-grid/parsing/grid-template-columns-intrinsic-auto-repeat-computed-withcontent.tentative.html', 'all resolved track counts/sizes require intrinsic grid-lanes layout'),
    ('css/css-grid/parsing/grid-template-columns-intrinsic-auto-repeat-computed-implicit-track.tentative.html', 'all resolved track lists assert a leading implicit track sized from grid item width'),
    ('css/css-grid/parsing/grid-template-rows-intrinsic-auto-repeat-computed.tentative.html', 'all resolved track sizes require intrinsic grid-lanes layout'),
    ('css/css-grid/parsing/grid-template-rows-intrinsic-auto-repeat-computed-withcontent.tentative.html', 'all resolved track counts/sizes require intrinsic grid-lanes layout'),
    ('css/css-grid/parsing/grid-template-rows-intrinsic-auto-repeat-computed-implicit-track.tentative.html', 'all resolved track lists assert a leading implicit track sized from grid item height'),
    # Computed-looking files reviewed with group (f), but asserting boxes.
    ('css/css-box/margin-trim/computed-margin-values/', 'checkLayout asserts used trimmed margins and laid-out container sizes'),
    ('css/css-grid/placement/grid-auto-flow-sparse-001.html', 'checkLayout asserts sparse grid item offsets and sizes'),
    ('css/css-pseudo/marker-computed-size.html', 'asserts resolved marker width/height from generated text and image boxes'),
    ('css/css-rhythm/computedstyle/block-level-replaced-elements-affected-by-block-step-size.html', 'checkLayout asserts replaced-element used margins and container heights'),
    ('css/css-rhythm/computedstyle/inline-level-replaced-elements-not-affected-by-block-step-size.html', 'checkLayout asserts replaced-element used margins and container heights'),
    ('css/css-values/minmax-length-percent-computed.html', 'test_math_used resolves percentage margins against the containing block width'),
    ('css/css-values/minmax-percentage-computed.html', 'test_math_used resolves percentage margins against the containing block width'),
    ('css/css-viewport/zoom/translate-zoom-anim-computed.html', 'asserted transform matrices resolve percentage translations against used element height'),
    ('css/css-writing-modes/forms/button-appearance-native-computed-style.html', 'asserts nonzero native widget used block/inline sizes and physical dimensions'),
    ('css/css-writing-modes/forms/checkbox-switch-input-computed-style.tentative.html', 'asserts nonzero native widget used block/inline sizes and physical dimensions'),
    ('css/css-writing-modes/forms/color-input-appearance-native-computed-style.html', 'asserts nonzero native widget used block/inline sizes and physical dimensions'),
    ('css/css-writing-modes/forms/date-input-appearance-native-computed-style.html', 'asserts nonzero native widget used block/inline sizes and physical dimensions'),
    ('css/css-writing-modes/forms/file-input-computed-style.html', 'asserts nonzero native widget used block/inline sizes and physical dimensions'),
    ('css/css-writing-modes/forms/meter-appearance-native-computed-style.optional.html', 'asserts nonzero native widget used block/inline sizes and physical dimensions'),
    ('css/css-writing-modes/forms/progress-appearance-native-computed-style.optional.html', 'asserts nonzero native widget used block/inline sizes and physical dimensions'),
    ('css/css-writing-modes/forms/select-appearance-native-computed-style.html', 'asserts nonzero native widget used block/inline sizes and physical dimensions'),

    ('mathml/relations/html5-tree/attribute-overflow.html', 'asserts MathML child getBoundingClientRect coordinates'),
    ('mathml/relations/html5-tree/canvas-visited-privacy.html', 'asserts rendered canvas getImageData pixels'),
    ('mathml/relations/html5-tree/content-editable.html', 'asserts fraction numerator/denominator getBoundingClientRect sizes'),
    ('mathml/relations/html5-tree/display-1.html', 'asserts MathML block/inline getBoundingClientRect positions'),
    ('mathml/relations/html5-tree/dynamic-childlist-', 'asserts MathML layout feature detection and getBoundingClientRect sizes'),
    ('mathml/relations/html5-tree/integration-point-4.html', 'asserts MathML fraction getBoundingClientRect sizes and alignment'),
    ('mathml/relations/html5-tree/integration-point-5.html', 'asserts MathML fraction getBoundingClientRect sizes and alignment'),
    # The integrator's ruling (2026-11-12 08:36 UTC) under the 11-01 scope line (a file stays only when a
    # browser ships its feature): rel/relList on MathMLAnchorElement are in no spec - MathML Core's IDL (the
    # editor's draft of 2026-11-12) has href, target and HyperlinkElementUtils only - and ship in no stable
    # browser (wpt.fyi stable 24ddf405a0: Chrome 157, Firefox 160 and Safari 27.2 all 0/1); only Chromium's
    # unshipped patch has them (wpt 20a7bd3ff3, Chromium bug 510487697). Revisit when MathML Core adds them
    # or an engine ships them.
    ('mathml/relations/html5-tree/a-rel-getter-setter.html', 'rel/relList IDL on MathMLAnchorElement: in no spec, shipped by no browser'),

    ('html/interaction/focus/processing-model/preventScroll', 'asserts scroll positions before/after focus'),
    ('html/interaction/focus/processing-model/textarea-scroll-selection.html', 'asserts textarea scrollTop after selection changes'),
    ('html/interaction/focus/the-autofocus-attribute/update-the-rendering.html', 'asserts a scroll event caused by focusing an input beyond the laid-out viewport (row 111 Q14)'),
    # Keep non-table.html and css-table-not-focusgroup.html: they assert that
    # directional keys do not create focusgroup behavior, without box metrics.
    ('html/interaction/focus/focusgroup/tentative/grid-navigation/col-', 'keyboard focus target depends on rendered table column geometry'),
    ('html/interaction/focus/focusgroup/tentative/grid-navigation/colspan.html', 'keyboard focus target depends on spanning table-cell geometry'),
    ('html/interaction/focus/focusgroup/tentative/grid-navigation/css-table.html', 'keyboard focus target depends on CSS table layout'),
    ('html/interaction/focus/focusgroup/tentative/grid-navigation/does-not-wrap-or-flow.html', 'keyboard focus target depends on table row/column geometry'),
    ('html/interaction/focus/focusgroup/tentative/grid-navigation/empty-spaces.html', 'keyboard focus target depends on empty table-cell geometry'),
    ('html/interaction/focus/focusgroup/tentative/grid-navigation/flows-in-both-axes.html', 'keyboard focus target depends on table row/column geometry'),
    ('html/interaction/focus/focusgroup/tentative/grid-navigation/moves-across-table-sections.html', 'keyboard focus target depends on table section layout'),
    ('html/interaction/focus/focusgroup/tentative/grid-navigation/relayout-before-navigation.html', 'keyboard focus target depends on updated table layout'),
    ('html/interaction/focus/focusgroup/tentative/grid-navigation/row-', 'keyboard focus target depends on rendered table row geometry'),
    ('html/interaction/focus/focusgroup/tentative/grid-navigation/rowspan.html', 'keyboard focus target depends on spanning table-cell geometry'),
    ('html/interaction/focus/focusgroup/tentative/grid-navigation/simple-case', 'keyboard focus target depends on table row/column geometry'),
    ('html/interaction/focus/focusgroup/tentative/grid-navigation/wraps-in-both-axes.html', 'keyboard focus target depends on table row/column geometry'),
    # Keep fallback-to-dom-order.html: its expected order is the DOM order.
    ('html/interaction/focus/focusgroup/tentative/reading-flow-navigation/explicit-visual-reordering.html', 'keyboard focus target depends on visual flex layout order'),
    ('html/interaction/focus/focusgroup/tentative/reading-flow-navigation/flex-visual-order-basic.html', 'keyboard focus target depends on visual flex layout order'),
    ('html/interaction/focus/focusgroup/tentative/reading-flow-navigation/nested-containers.html', 'keyboard focus target depends on nested visual layout order'),
    ('html/interaction/focus/focusgroup/tentative/reading-flow-navigation/partial-reordering.html', 'keyboard focus target depends on visual layout order'),
    ('html/interaction/focus/focusgroup/tentative/reading-flow-navigation/simple-mixed.html', 'keyboard focus target depends on visual flex layout order'),
    # Upstream moved these out of tentative/ (WPT 2358bd4835, the 2026-11-14 update): the same files.
    ('shadow-dom/focus-navigation/reading-flow/grid-', 'keyboard focus target depends on grid visual layout order'),
    ('shadow-dom/focus-navigation/reading-flow/flex-', 'keyboard focus target depends on flex visual layout order'),
    ('shadow-dom/focus-navigation/reading-flow/carousel-grid-order.html', 'keyboard focus target depends on grid/carousel visual layout order'),
    ('shadow-dom/focus-navigation/tentative/focus-navigation-scroller-', 'focus target depends on a scrollable box'),
    ('shadow-dom/focus-navigation/tentative/focus-scroller-layout-update.html', 'focus target changes when layout creates a scrollable box'),
    ('shadow-dom/focus/focus-scroll-under-delegatesFocus.html', 'waits for and asserts scrolling caused by focus'),
    ('shadow-dom/focus/text-selection-with-delegatesFocus', 'pointer drag places a text selection using hit-testing'),

    ('html/semantics/interactive-elements/the-details-element/closed-details-layout-apis.tentative.html', 'asserts closed-details getBoundingClientRect geometry'),
    ('html/semantics/interactive-elements/the-dialog-element/abspos-dialog-layout.html', 'asserts dialog getBoundingClientRect and viewport dimensions'),
    ('html/semantics/interactive-elements/the-dialog-element/centering.html', 'asserts dialog getBoundingClientRect centering'),
    ('html/semantics/interactive-elements/the-dialog-element/multiple-centered-dialogs.html', 'asserts centered getBoundingClientRect positions against clientHeight'),
    ('html/semantics/interactive-elements/the-dialog-element/non-modal-dialog-layout.html', 'asserts non-modal dialog getBoundingClientRect positions'),
    ('html/semantics/interactive-elements/the-dialog-element/modal-dialog-scroll-height.html', 'asserts modal dialog scrollHeight'),
    ('html/semantics/interactive-elements/the-dialog-element/modal-dialog-selection.html', 'pointer drag places a text selection using hit-testing'),
    ('html/semantics/interactive-elements/the-dialog-element/inert-svg-hittest.html', 'asserts pointer hit-testing on SVG geometry'),
    ('html/semantics/interactive-elements/the-dialog-element/dialog-inert.html', 'asserts dialog elementFromPoint hit-testing at viewport coordinates'),
    ('html/semantics/interactive-elements/the-dialog-element/backdrop-receives-element-events.html', 'asserts dialog backdrop hit-testing at viewport pointer coordinates'),
    ('html/semantics/interactive-elements/the-dialog-element/dialog-closedby-bounds-clicking.html', 'asserts light-dismiss inside/outside rendered bounds at viewport pointer coordinates'),
    ('html/semantics/interactive-elements/the-dialog-element/dialog-light-dismiss-pointer-capture.html', 'asserts light-dismiss by hit-testing viewport pointer coordinates'),
    ('html/semantics/interactive-elements/the-dialog-element/dialog-light-dismiss-touch.html', 'asserts touch light-dismiss by hit-testing viewport pointer coordinates'),
    ('html/semantics/interactive-elements/the-dialog-element/closed-dialog-does-not-block-mouse-events.html', 'targets viewport pointer clicks using offsetLeft/Top/Width/Height'),
    ('html/semantics/interactive-elements/the-dialog-element/inert-inlines.html', 'asserts inert inline hit-testing using measured offset coordinates'),
    ('html/semantics/interactive-elements/the-dialog-element/inert-label-focus.html', 'targets an inert label by measured offset coordinates'),
    ('html/semantics/interactive-elements/the-dialog-element/inert-node-is-uneditable.html', 'targets editable text by measured offset coordinates'),
    ('html/semantics/interactive-elements/the-dialog-element/modal-dialog-ancestor-is-inert.html', 'asserts pointer targets at measured getBoundingClientRect centers'),
    ('html/semantics/interactive-elements/the-dialog-element/modal-dialog-blocks-mouse-events.html', 'asserts pointer targets at measured getBoundingClientRect centers'),
    ('html/semantics/interactive-elements/the-dialog-element/popover-dialog-does-not-block-mouse-events.html', 'targets viewport pointer clicks using measured offset coordinates'),

    ('fullscreen/api/element-request-fullscreen-screen-size.https.html', 'asserts screen and window sizes during fullscreen'),
    ('fullscreen/api/fullscreen-reordering.html', 'asserts the topmost element through elementFromPoint hit-testing'),
    ('fullscreen/rendering/fullscreen-root-block-scroll.html', 'asserts the fullscreen root\'s scrollTop over laid-out overflow'),
    ('fullscreen/rendering/fullscreen-root-block-size.html', 'asserts the fullscreen root\'s laid-out block size'),
    # Screen Orientation files whose every subtest needs lock() to succeed - a device that can lock the screen
    # orientation (hardware): on wpt.fyi's aligned stable run a3830cd8f7, Chrome 158 and Firefox 160 reject
    # lock() with NotSupportedError ("not available on this device") and Safari 27.2 has no lock(), so all
    # three pass none of them (lane tpw, 2026-11-22).
    ('screen-orientation/active-lock.html', 'needs a device that can lock the orientation: 0/3 in all three browsers'),
    ('screen-orientation/event-before-promise.html', 'needs a device that can lock the orientation: 0/1 in all three browsers'),
    ('screen-orientation/lock-unlock-check.html', 'needs a device that can lock the orientation: 0/2 in all three browsers'),
    ('screen-orientation/nested-documents.html', 'needs a device that can lock the orientation: 0/2 in all three browsers'),
    ('screen-orientation/onchange-event-subframe.html', 'needs a device that can lock the orientation: 0/2 in all three browsers'),
    ('screen-orientation/onchange-event.html', 'needs a device that can lock the orientation: 0/2 in all three browsers'),
    # Both subtests need lock() past step 3: the first locks in fullscreen (0/2 in all three), the second wants
    # SecurityError from an iframe's lock() where the current spec rejects NotSupportedError at step 3 on a UA
    # without lock support and NotAllowedError at step 4's pre-lock check. Crane = the spec + Chrome 158 (both
    # NotSupportedError); only Firefox 160 passes the iframe subtest; Safari 27.2 has no lock(). On a UA that
    # cannot lock it tests nothing reachable (the integrator, 2026-11-22 1:08 AM ET).
    ('screen-orientation/fullscreen-interactions.html', 'needs a device that can lock the orientation: its iframe subtest asserts a pre-spec SecurityError'),
    # Resize Observer files whose every subtest asserts a laid-out box size or waits for a notification that only
    # a size change brings (0/N on a production runner of lane/tpf d68a3ec18 with no renderer, 2026-11-22; all
    # three browsers pass them) - lane tpw.
    ('resize-observer/change-layout-in-error.html', 'needs a box size change to reach the loop limit: TIMEOUT 0/1 with 0x0 boxes'),
    ('resize-observer/fragments.html', 'asserts laid-out fragment inline/block sizes: 0/5'),
    ('resize-observer/observe-001.html', 'asserts the observed box size ("target width expected 5 but got 0")'),
    ('resize-observer/observe-006.html', 'waits for the img box size the decoded image gives'),
    ('resize-observer/observe-009.html', 'asserts content-box sizes ("target width expected 100 but got 0")'),
    ('resize-observer/observe-010.html', 'asserts content-box sizes ("target width expected 100 but got 0")'),
    ('resize-observer/observe-011.html', 'asserts border-box sizes ("target width expected 100 but got 0")'),
    ('resize-observer/observe-012.html', 'asserts vertical writing-mode box sizes ("target width expected 50 but got 0")'),
    ('resize-observer/observe-013.html', 'asserts box sizes across a writing-mode change ("target width expected 50 but got 0")'),
    ('resize-observer/observe-014.html', 'asserts box sizes across a writing-mode change ("target width expected 50 but got 0")'),
    ('resize-observer/observe-015.html', 'asserts box sizes per observed box ("target width expected 100 but got 0")'),
    ('resize-observer/observe-016.html', 'asserts a laid-out size before display changes ("target width expected 50 but got 0")'),
    ('resize-observer/observe-018.html', 'asserts box-sizing sizes ("target width expected 40 but got 0")'),
    ('resize-observer/observe-019.html', 'asserts device-pixel-content-box sizes ("target width expected 50 but got 0")'),
    ('resize-observer/observe-020.html', 'waits for device-pixel-content-box size changes'),
    ('resize-observer/observer-in-cross-origin-frame.sub.html', 'asserts the frame\'s laid-out size ("expected 200 but got 0")'),
    ('resize-observer/scrollbars.html', 'asserts content-box sizes minus scrollbar widths'),
    ('resize-observer/scrollbars-2.html', 'asserts a scroll container\'s content-box size beside its scrollbars ("expected 120 but got 0")'),
    ('resize-observer/zoom.html', 'asserts zoom-scaled content rects ("content-rect top should be scaled by zoom expected 5 but got 0")'),

    ('editing/other/double-click-range-selection-in-', 'double-click selection requires text-position hit-testing'),
    ('editing/other/password-bidi-dblclick.html', 'double-click selection requires bidi text-position hit-testing'),
    ('editing/run/caret-navigation-around-line-break.html', 'asserts caret navigation after offsetWidth-based pointer placement'),
    ('dom/nodes/moveBefore/child-style-preserve.html', 'asserts moved child getBoundingClientRect width'),
    ('dom/nodes/moveBefore/moveBefore-from-light-to-shadow.html', 'asserts moved/slotted getBoundingClientRect width'),
    ('dom/nodes/moveBefore/moveBefore-shadow-inside.html', 'asserts shadow descendant getBoundingClientRect width after a move'),
    ('dom/nodes/moveBefore/moveBefore-size-query.html', 'asserts color selected by a query on laid-out container width'),
    ('dom/nodes/moveBefore/selection-preserve.html', 'pointer drag sets a visual text selection using clientWidth/clientHeight coordinates'),
    ('dom/nodes/moveBefore/continue-css-transition-left.html', 'asserts transition progress solely through getBoundingClientRect().x'),
    ('dom/nodes/moveBefore/css-transition-cross-shadow.html', 'asserts transition progress solely through getBoundingClientRect().x'),
    ('dom/nodes/moveBefore/css-transition-trigger.html', 'asserts transition progress solely through getBoundingClientRect().x'),
    ('dom/ranges/tentative/OpaqueRange-geometry-', 'asserts text range getClientRects/getBoundingClientRect geometry'),
    ('dom/ranges/tentative/OpaqueRange-highlightsFromPoint.html', 'asserts range hit-testing using getBoundingClientRect coordinates'),
    ('shadow-dom/Document-caretPositionFromPoint.tentative.html', 'asserts caretPositionFromPoint from measured coordinates'),
    ('html/semantics/forms/the-select-element/select-popover-position-with-zoom.tentative.html', 'asserts picker getBoundingClientRect positions under zoom'),
    ('html/semantics/forms/the-select-element/select-many-options.tentative.html', 'asserts picker getBoundingClientRect edges against viewport height'),
    ('html/semantics/the-button-element/command-and-commandfor/on-scroll-behavior.tentative.html', 'asserts scrollTop/scrollLeft positions and scroll-event behavior'),
    ('selection/select-end-of-line-image.tentative.html', 'pointer hit-testing selects the visual end of a rendered line'),
    ('selection/selection-direction-on-double-click.tentative.html', 'double-click selection requires text-position hit-testing'),
    ('selection/selection-direction-on-triple-click.tentative.html', 'triple-click selection requires text-position hit-testing'),

    # Proposals and things not shipping.
    ('dom/parts/',             'DOM Parts proposal'),
    ('dom/xslt/',              'XSLT'),
    # Tentative filenames are reviewed by behavior, not excluded wholesale.
    # moveBefore is in the DOM Standard and ships in Chrome and Firefox;
    # its DOM/state-preservation tests belong here (geometry exceptions above).
    ('html/semantics/popovers/',           'not in 0.1'),
    ('html/semantics/permission-element/', 'not in 0.1'),
    ('html/semantics/interestfor/',        'not in 0.1'),
    ('html/browsers/browsing-the-web/read-media/', 'media'),

    # Networking corners.
    # The WebSocketInit option bag (and its targetAddressSpace member) is
    # whatwg/websockets#76, still open; no stable browser ships it (wpt.fyi
    # 2026-10-17: Chrome 155, Firefox 158 and Safari 27 pass 0 of 2 and 0 of 6
    # in every variant; only Chrome 158 dev's experimental run passes).
    # Re-include when the PR merges or a stable browser ships it.
    ('websockets/constructor/option-bag.any.js',           'WebSocketInit, unmerged whatwg/websockets#76'),
    ('websockets/constructor/target-address-space.any.js', 'WebSocketInit, unmerged whatwg/websockets#76'),
    # The editable combobox (<input list> with appearance:base) exists only in
    # Open UI's explainer (the file's only rel=help is
    # open-ui.org/components/combobox.explainer); HTML has no text for it, and
    # its siblings exercise the same explainer-only feature. No browser passes
    # option-attributes (wpt.fyi 23b0b89b1a, 2026-10-18: Chrome, Firefox and Safari fail
    # "Datalist should open after focusing input"; Edge 0 of 1). Codex row 72
    # Q7. Re-include when HTML specifies it or a stable browser ships it.
    ('html/semantics/forms/customizable-combobox/',
     'editable combobox, Open UI explainer only'),
    # Restoring a <select multiple>'s selectedcontent after a history
    # traversal: HTML's "update a select's descendant selectedcontent
    # elements" step 1 returns when the select has multiple, and the file says
    # itself that form control restoration is not specified (rel=help
    # whatwg/html#9799). No browser passes its first assertion (Chrome, Firefox
    # and Safari, 2026-10-18). Codex row 72 Q8. Re-include when HTML specifies
    # selectedcontent for multiple selects.
    ('html/semantics/forms/the-select-element/customizable-select-multiple-popup/selectedcontent-multiple-restore.optional.html',
     'selectedcontent for select multiple, unspecified'),
    # Two .optional customizable-select files (WPT's .optional: behaviour the spec allows but does not
    # require) that lane sel1 batch 1 did not implement: the picker's event sequence and its dialog-mode
    # focus. The user, 2026-11-14 6:00 PM ET ("1 skip"): not part of the 0.1 gate. Re-include when the
    # customizable select's picker work takes them up.
    ('html/semantics/forms/the-select-element/customizable-select/select-events.optional.html',
     'optional picker event sequence, not in the 0.1 gate (the user, 2026-11-14)'),
    ('html/semantics/forms/the-select-element/customizable-select/select-dialog-mode-focus.optional.html',
     'optional picker dialog-mode focus, not in the 0.1 gate (the user, 2026-11-14)'),
    # Needs Gecko's test preference dom.serviceWorkers.testUpdateOverOneDay
    # ("treat all registrations as older than 24 hours", the file's opening
    # comment); there is no WebDriver or testdriver way to set it, and Chrome,
    # Firefox and Safari all time out on wpt.fyi (2026-10-18). Lane sw1-b8.
    # Re-include if a testdriver hook for the update clock appears.
    ('service-workers/service-worker/update-after-oneday.https.html',
     'needs a Gecko-only test preference'),

    # XML-serialised documents: .xhtml, .svg, .xml.
    #
    # The engine has XML parsing, but the frozen 7c9db2e3a6 runner does not
    # execute XML-format test documents. Row 113 adds that runner path.
    # These are pending candidates, not measured Crane failures. Re-include
    # after its runner change is gated and the worklist proposal is approved.
    ('.xhtml',  'XML-format runner pending row 113'),
    ('.xht',    'XML-format runner pending row 113'),
    ('.svg',    'XML-format runner pending row 113'),
    ('.xml',    'XML-format runner pending row 113'),

    # Tests no engine can pass as written: they time out in Chrome, Firefox and
    # Safari (wpt.fyi 2026-09-30) because of the test, not a missing feature.
    # Each has an upstream issue; re-include when it is fixed and the WPT
    # snapshot has the fix.
    ('html/browsers/history/the-history-interface/traverse_the_history_1.html',
     'never completes: start_test_wait() has no caller in the automated test - wpt#63098'),
    ('html/browsers/history/the-history-interface/traverse_the_history_write_after_load_1.html',
     'never completes (start_test_wait), and expects document.open() to add a history entry, removed by whatwg/html#3946 - wpt#63098'),
    ('html/browsers/history/the-history-interface/joint_session_history/002.html',
     'expects document.open() to add a history entry and fire pageshow, removed by whatwg/html#3946 - wpt#63099'),
    ('html/browsers/history/the-location-interface/location_replace_session_history.html',
     'only completes if an iframe document is restored from session history without reloading (optional bfcache; times out in Servo too) - wpt#63100'),
    # Broken upstream: a missing comma after [0x203f, 0x2040] in its range table
    # makes the script throw before most cases run, so Chrome, Firefox and
    # Safari all ERROR (wpt.fyi 15/15 E; still on WPT master 2026-10-27). The
    # user dropped it (2026-10-27); Codex row 127's corrected copy,
    # tests/wpt/crane/cp1-non-ascii-codepoints.html, is the real test.
    ('css/css-syntax/non-ascii-codepoints.html',
     'broken upstream (missing comma in its code point range table; all three browsers ERROR) - the corrected copy is crane/cp1-non-ascii-codepoints.html'),
    # Selection placed by the pointer: every assertion follows a pointer press or
    # drag whose caret/selection position comes from hit-testing a point into
    # laid-out text (Ahem metrics or a coordinate move). Crane has no layout, so
    # these are geometry (the user's 2026-10-16 rule, confirmed 2026-10-27 after
    # the per-file evidence in Codex row 129's D9). Clicks that name an element
    # stay in scope and are supported.
    ('selection/anonymous/details-ancestor.html',
     'drag from a point inside <details> to (50,50): the selection anchor comes from hit testing'),
    ('selection/textcontrols/focus.html',
     'drag across Ahem text to (50,50): the caret and selection extension come from hit testing laid-out text'),
    ('selection/selection-direction-on-single-click.html',
     'click at a text node\'s start: the caret offset comes from hit testing laid-out text'),
    ('selection/user-select-on-input-and-contenteditable.html',
     'click at each field\'s centre must move the caret to the clicked character: needs text layout'),
    # The used size of an <img> with no width/height: each file first asserts
    # getComputedStyle(img).width/height = 100px/50px, the layout size taken from
    # the decoded image's EXIF-rotated dimensions, before its image-orientation
    # check. Crane has no layout, so these are geometry (the user's 2026-10-16
    # rule, confirmed 2026-11-01 after Codex row 131's Q74 evidence; Crane returns
    # `auto`, all three browsers pass 1/1). image-orientation parsing and computed
    # values stay in scope (css/css-images/parsing/image-orientation-*).
    ('css/css-images/image-orientation/image-orientation-from-image-computed-style.html',
     'asserts the img used width/height from the EXIF-rotated natural size: needs layout'),
    ('css/css-images/image-orientation/image-orientation-none-computed-style.html',
     'asserts the img used width/height from the natural size: needs layout'),
    # Two more (the user's ruling 2026-10-27, after Codex row 129's Q25/Q26).
    ('selection/fire-selectionchange-event-on-pressing-backspace.html',
     'click at the centre of a one-glyph <i>: wor|ld vs worl|d comes from which half of the laid-out glyph is hit'),
    ('selection/caret-position-should-be-correct-while-moveup-movedown.html',
     'Selection.modify by line/paragraph must keep the caret\'s inline position across laid-out lines (horizontal and vertical writing modes)'),
    # Box geometry (the user's ruling 2026-10-27, after Codex row 127's Q52).
    ('css/selectors/has-focus-display-change.html',
     'asserts a nonzero getBoundingClientRect().height before Tab: box geometry'),
    # Outside the user's 0.1 line (a ratified spec and >= 1 shipping browser): it
    # asserts document.permissionsPolicy.features(), which no browser ships
    # (wpt.fyi 0/1 in Chrome, Firefox and Safari; Chrome exposes only the old
    # document.featurePolicy). The spec is deciding between renaming the API
    # back to featurePolicy (webappsec-permissions-policy#582) and removing it
    # (#600). Dropped by the user 2026-10-27; revisit when that resolves.
    ('fetch/fetch-later/permissions-policy/deferred-fetch-supported-by-permissions-policy.window.js',
     'needs document.permissionsPolicy, which no browser ships (spec PRs #582/#600 pending)'),
    # Needs the background-sync permission (test_driver.set_permission fails
    # before fetchLater runs). Background Synchronization is a WICG draft that
    # only Chrome ships - outside the 0.1 line (ratified spec + one shipping
    # browser). Dropped by the user 2026-10-28 (Codex row 126 Q70).
    ('fetch/fetch-later/send-on-deactivate-with-background-sync.https.window.js',
     'needs Background Sync, a WICG draft only Chrome ships; dropped by the user 2026-10-28'),
    # Its abort-reason case waits for the service worker to see the page's
    # abort while its respondWith() promise is pending, and that promise
    # resolves only in the abort listener. ServiceWorker "Handle Fetch" waits
    # for respondWith (step 16) before it signals abort (step 20), so the case
    # deadlocks by the spec itself: Chrome, Firefox and Safari all time out
    # (wpt.fyi df642c4142; Firefox's meta marks it expected TIMEOUT). The
    # ordering is open upstream as w3c/ServiceWorker#1544 (since 2020). The
    # user's call for 0.1 (2026-10-17): exclude; re-include when #1544 is
    # resolved and the test follows it.
    ('fetch/api/abort/serviceworker-intercepted.https.html',
     'abort reason during a pending respondWith: deadlocks by the spec step order in every browser - w3c/ServiceWorker#1544'),

    # Inside the tier 1 and tier 2 suites: what needs layout, a feature excluded
    # elsewhere, or a human.
    ('selection/caret/',             'caret position needs layout'),
    ('selection/bidi/',              'bidi selection needs layout'),
    ('content-security-policy/webrtc/', 'WebRTC is out of scope'),
    ('content-security-policy/xslt/',   'XSLT is out of scope (as dom/xslt/)'),
    ('content-security-policy/plugin-types/', 'plugins do not exist'),
    # The integrator's rulings on lane csp1's 0.1-blocker triage (2026-11-18, 2:56 PM ET). CSP files whose
    # subject is a feature the worklist leaves out, as webrtc/ above:
    # - WebTransport: webtransport/ is not in the worklist, and a real WebTransport needs HTTP/3; each file
    #   needs `new WebTransport(...)` with working ready/closed promises (Crane's interface is a generated
    #   stub). Chrome 157, Firefox 160 and Safari 27.2 pass 2/3, 2/2, 2/3.
    ('content-security-policy/connect-src/connect-src-webtransport-allowed.sub.https.html',
     'WebTransport is out of scope (webtransport/ is not in the worklist; the integrator, 2026-11-18)'),
    ('content-security-policy/connect-src/connect-src-webtransport-blocked.sub.https.html',
     'WebTransport is out of scope (webtransport/ is not in the worklist; the integrator, 2026-11-18)'),
    ('content-security-policy/connect-src/connect-src-webtransport-hashes.sub.https.html',
     'WebTransport is out of scope (webtransport/ is not in the worklist; the integrator, 2026-11-18)'),
    # - Web Audio: webaudio/ is not in the worklist; these two need an AudioWorkletNode whose port talks to
    #   its processor's (Crane's AudioWorkletNode is a generated stub). The worklet's own CSP checks are
    #   covered elsewhere in content-security-policy/ (worklet imports, AudioWorklet addModule).
    ('content-security-policy/script-src/audioworklet-eval-blocked.https.html',
     'needs AudioWorkletNode and its port: Web Audio is out of scope (the integrator, 2026-11-18)'),
    ('content-security-policy/script-src/audioworklet-trusted-types-eval-blocked.https.html',
     'needs AudioWorkletNode and its port: Web Audio is out of scope (the integrator, 2026-11-18)'),
    # The integrator's ruling on lane net2's triage (2026-11-18, 5:22 PM ET), as the two above: transferring a
    # stream to an AudioWorkletProcessor needs an AudioWorkletNode whose port talks to its processor's (Chrome 158
    # and Firefox 160 pass 3/3, Safari 27.2 0/3); the transferable-streams files that need no Web Audio stay.
    ('streams/transferable/audioworklet.https.html',
     'needs AudioWorkletNode and its port: Web Audio is out of scope (the integrator, 2026-11-18)'),
    # The integrator's rulings on lane blk5's 0.1-gate triage (2026-11-20, 1:10 PM ET), each under the scope
    # line. Web Audio moved to 0.2 (the user, 2026-11-20): the AudioWorklet files and a service worker file
    # whose subject is an <audio> element fed through AudioContext.createMediaElementSource into a
    # ScriptProcessorNode (Chrome 157 and Firefox 160 pass 1/1, Safari 27.2 times out).
    ('fetch/metadata/generated/audioworklet.https.sub.html',
     'AudioWorklet: Web Audio is 0.2 (the user, 2026-11-20; the integrator, lane blk5)'),
    ('hr-time/audioworklet.https.html',
     'AudioWorklet: Web Audio is 0.2 (the user, 2026-11-20; the integrator, lane blk5)'),
    ('webidl/ecmascript-binding/es-exceptions/DOMException-audioworklet.https.html',
     'AudioWorklet: Web Audio is 0.2 (the user, 2026-11-20; the integrator, lane blk5)'),
    ('service-workers/service-worker/fetch-audio-tainting.https.html',
     'AudioContext.createMediaElementSource + ScriptProcessorNode: Web Audio is 0.2 (the integrator, lane blk5)'),
    # - MediaSource Extensions, 0.2 media: a blob: URL made from a MediaSource.
    ('fetch/api/basic/mediasource.window.js',
     'needs a MediaSource (MSE): 0.2 media (the integrator, 2026-11-20, lane blk5)'),
    # - XSLT is out of scope (as dom/xslt/): an <?xml-stylesheet?> transform's base URL.
    ('service-workers/service-worker/xsl-base-url.https.html',
     'XSLT is out of scope (as dom/xslt/; the integrator, 2026-11-20, lane blk5)'),
    # - Compression Dictionary Transport (fetch/compression-dictionary/ is not in the worklist; only Chrome
    #   ships it: Chrome 157 2/2, Firefox 160 and Safari 27.2 0/2).
    ('resource-timing/encoded-body-size-cached.https.html',
     'Compression Dictionary Transport: its directory is outside the worklist, 0.2 (the integrator, 2026-11-20, lane blk5)'),
    # - Media Capture: canvas.captureStream() and a MediaStreamTrack transferred to a service worker
    #   (transferable tracks are mediacapture-extensions, Safari only; Chrome 157 and Firefox 160 throw
    #   DataCloneError). mediacapture-* is not in the worklist.
    ('service-workers/service-worker/ServiceWorkerGlobalScope/error-message-event.https.html',
     'needs canvas.captureStream() and a transferable MediaStreamTrack: Media Capture is 0.2 (the integrator, 2026-11-20, lane blk5)'),
    # - CSS Forms 1's appearance: base for <input> ships in no stable browser (Chrome only behind a flag:
    #   Chrome 157, Firefox 160 and Safari 27.2 fail both at the first base-appearance assertion), and the
    #   expectations differ from the ED's Appendix A (lane css2's upstream draft).
    ('css/css-forms/input-file-base-appearance-computed.html',
     'appearance: base for <input>: shipped by no stable browser (the integrator, 2026-11-20, lane blk5)'),
    ('css/css-forms/input-text-base-appearance-computed-style.html',
     'appearance: base for <input>: shipped by no stable browser (the integrator, 2026-11-20, lane blk5)'),
    # - Behaviour removed from HTML in 2018: document.open() no longer unloads the document (whatwg/html's
    #   document.open() simplification), and every browser dropped it, so no conforming engine reaches the
    #   expected "ABCDEFGHIJKLMN" (Chrome 157 "ABGLMN", Firefox 160 "ABGHIJKLMN" = Crane, Safari 27.2 TIMEOUT).
    ('html/browsers/browsing-the-web/unloading-documents/004.html',
     'tests document.open() unloading the document, removed from HTML in 2018 (the integrator, 2026-11-20, lane blk5)'),
    # - filesystem: URLs: the File API: Directories and System, a W3C Working Group Note (2014) that was
    #   never ratified; only Chrome ships webkitRequestFileSystem (Firefox 160 and Safari 27.2 fail both
    #   files as Crane does).
    ('content-security-policy/generic/filesystem-urls-do-not-match-self.sub.html',
     'filesystem: URLs are an abandoned W3C Note, not ratified (the integrator, 2026-11-18)'),
    ('content-security-policy/generic/filesystem-urls-match-filesystem.sub.html',
     'filesystem: URLs are an abandoned W3C Note, not ratified (the integrator, 2026-11-18)'),
    ('workers/non-automated/',       'requires a human'),

    # Geometry (the user, 2026-10-16): Crane builds a style system - cascade and
    # computed style - and no layout, so a file that can pass only with boxes is
    # out: it reads a scroll position, measures a box (offset*), hit-tests a
    # point or drags a pointer across text, or loads lazily by viewport. Listed
    # file by file, each confirmed from its FAILING subtests (generation 148's
    # failure messages and the assertions they come from), not from the file
    # merely mentioning scrollY. A file that fails for a functional reason stays,
    # even when it also reads geometry: where every box is 0 its geometry
    # assertions compare equal (the customizable-select Home/End and arrow-key
    # files), or its subject is not a box (ShadowRoot elementFromPoint with
    # negative coordinates; autofocus before the resize steps).
    ('FileAPI/url/url-in-tags.window.js',
     'reads a scroll position, needs layout'),
    ('html/browsers/browsing-the-web/history-traversal/persisted-user-state-restoration/scroll-restoration-fragment-scrolling-cross-origin.html',
     'reads a scroll position, needs layout'),
    ('html/browsers/browsing-the-web/history-traversal/persisted-user-state-restoration/scroll-restoration-fragment-scrolling-samedoc.html',
     'reads a scroll position, needs layout'),
    ('html/browsers/browsing-the-web/history-traversal/persisted-user-state-restoration/scroll-restoration-navigation-samedoc.html',
     'reads a scroll position, needs layout'),
    ('html/browsers/browsing-the-web/history-traversal/scroll-restoration-order.html',
     'reads a scroll position, needs layout'),
    ('html/browsers/history/the-location-interface/same-hash.html',
     'reads a scroll position, needs layout'),
    ('html/semantics/forms/the-input-element/radio-focused-and-scrolled-into-view.html',
     'reads a scroll position, needs layout'),
    ('html/semantics/forms/the-select-element/select-multiple-resize-does-not-autoscroll.html',
     'reads a scroll position, needs layout'),
    ('html/webappapis/scripting/event-loops/new-scroll-event-dispatched-at-next-updating-rendering-time.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/after-transition-basic.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/after-transition-change-history-scroll-restoration-during-promise.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/after-transition-explicit-scroll.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/after-transition-push.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/after-transition-reject.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/after-transition-reload-no-scroll-anchoring.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/after-transition-reload.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/after-transition-replace.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/after-transition-skips-restore-when-scrolled.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/after-transition-timing.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/manual-basic.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/manual-immediate-scroll.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/manual-scroll-after-dispatch.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/manual-scroll-after-resolve.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/manual-scroll-fragment-does-not-exist.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/manual-scroll-in-precommit-handler.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/manual-scroll-push.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/manual-scroll-reload-no-scroll-anchoring.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/manual-scroll-reload.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/manual-scroll-repeated.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/manual-scroll-replace.html',
     'reads a scroll position, needs layout'),
    ('navigation-api/scroll-behavior/manual-scroll-resets-when-no-fragment.html',
     'reads a scroll position, needs layout'),
    ('shadow-dom/scroll-restore-shadow.html',
     'reads a scroll position, needs layout'),
    ('html/dom/elements/global-attributes/the-lang-attribute-001.html',
     'measures a box (offset*), needs layout'),
    ('html/dom/elements/global-attributes/the-lang-attribute-002.html',
     'measures a box (offset*), needs layout'),
    ('html/dom/elements/global-attributes/the-lang-attribute-003.html',
     'measures a box (offset*), needs layout'),
    ('html/dom/elements/global-attributes/the-lang-attribute-004.html',
     'measures a box (offset*), needs layout'),
    ('html/dom/elements/global-attributes/the-lang-attribute-005.html',
     'measures a box (offset*), needs layout'),
    ('html/dom/elements/global-attributes/the-lang-attribute-006.html',
     'measures a box (offset*), needs layout'),
    ('html/dom/elements/global-attributes/the-lang-attribute-007.html',
     'measures a box (offset*), needs layout'),
    ('html/dom/elements/global-attributes/the-lang-attribute-008.html',
     'measures a box (offset*), needs layout'),
    ('html/dom/elements/global-attributes/the-lang-attribute-009.html',
     'measures a box (offset*), needs layout'),
    ('html/dom/elements/global-attributes/the-lang-attribute-010.html',
     'measures a box (offset*), needs layout'),
    ('html/dom/elements/global-attributes/the-lang-attribute-011.html',
     'measures a box (offset*), needs layout'),
    ('html/semantics/document-metadata/the-meta-element/the-lang-attribute-012.html',
     'measures a box (offset*), needs layout'),
    ('html/semantics/forms/the-fieldset-element/fieldset-intrinsic-size.html',
     'measures a box (offset*), needs layout'),
    ('html/semantics/forms/the-select-element/customizable-select/select-accessibility-minimum-target-size.html',
     'measures a box (offset*), needs layout'),
    ('html/syntax/parsing-html-fragments/the-input-byte-stream-001.html',
     'measures a box (offset*), needs layout'),
    ('html/syntax/parsing-html-fragments/the-input-byte-stream-007.html',
     'measures a box (offset*), needs layout'),
    ('html/syntax/parsing-html-fragments/the-input-byte-stream-009.html',
     'measures a box (offset*), needs layout'),
    ('html/syntax/parsing-html-fragments/the-input-byte-stream-016.html',
     'measures a box (offset*), needs layout'),
    ('html/syntax/parsing-html-fragments/the-input-byte-stream-018.html',
     'measures a box (offset*), needs layout'),
    ('html/syntax/parsing-html-fragments/the-input-byte-stream-030.html',
     'measures a box (offset*), needs layout'),
    ('html/syntax/parsing-html-fragments/the-input-byte-stream-034.html',
     'measures a box (offset*), needs layout'),
    ('html/syntax/parsing-html-fragments/the-input-byte-stream-037.html',
     'measures a box (offset*), needs layout'),
    ('html/syntax/parsing-html-fragments/the-input-byte-stream-038.html',
     'measures a box (offset*), needs layout'),
    ('shadow-dom/imperative-slot-initial-fallback.html',
     'measures a box (offset*), needs layout'),
    ('shadow-dom/offsetTop-offsetLeft-across-shadow-boundaries.html',
     'measures a box (offset*), needs layout'),
    ('shadow-dom/untriaged/styles/test-001.html',
     'measures a box (offset*), needs layout'),
    ('shadow-dom/untriaged/styles/test-005.html',
     'measures a box (offset*), needs layout'),
    ('shadow-dom/untriaged/styles/test-008.html',
     'measures a box (offset*), needs layout'),
    ('html/semantics/forms/the-select-element/customizable-select/selectedcontent-list-box-pick.html',
     'hit-tests a point or drags a pointer across text, needs layout'),
    ('selection/anchor-removal.html',
     'hit-tests a point or drags a pointer across text, needs layout'),
    ('selection/canvas-drag.html',
     'hit-tests a point or drags a pointer across text, needs layout'),
    ('selection/drag-disabled-textarea-shadow-dom.html',
     'hit-tests a point or drags a pointer across text, needs layout'),
    ('selection/drag-out-of-floated-content.html',
     'hit-tests a point or drags a pointer across text, needs layout'),
    ('selection/drag-selection-contenteditable-to-out-of-flow-user-select-none.html',
     'hit-tests a point or drags a pointer across text, needs layout'),
    ('selection/drag-selection-extend-to-user-select-none.html',
     'hit-tests a point or drags a pointer across text, needs layout'),
    ('selection/extend-selection-in-shadow-tree.html',
     'hit-tests a point or drags a pointer across text, needs layout'),
    ('shadow-dom/DocumentOrShadowRoot-prototype-elementFromPoint.html',
     'hit-tests a point or drags a pointer across text, needs layout'),
    ('shadow-dom/MouseEvent-prototype-offsetX-offsetY.html',
     'hit-tests a point or drags a pointer across text, needs layout'),
    ('shadow-dom/execcommand-insertList-in-shadow.html',
     'hit-tests a point or drags a pointer across text, needs layout'),
    ('shadow-dom/wheel-event-related-target.html',
     'hit-tests a point or drags a pointer across text, needs layout'),
    ('xhr/formdata/constructor-submitter-coordinate.html',
     'hit-tests a point or drags a pointer across text, needs layout'),
    ('html/semantics/embedded-content/the-iframe-element/cross-site/iframe-loading-lazy-multiple-queued-navigations-cross-site.sub.html',
     'lazy loading by viewport, needs layout'),
    ('html/semantics/embedded-content/the-iframe-element/iframe-loading-lazy-base-url-2.html',
     'lazy loading by viewport, needs layout'),
    ('html/semantics/embedded-content/the-iframe-element/iframe-loading-lazy-base-url.html',
     'lazy loading by viewport, needs layout'),
    ('html/semantics/embedded-content/the-iframe-element/iframe-loading-lazy-multiple-queued-navigations.html',
     'lazy loading by viewport, needs layout'),
    ('html/semantics/embedded-content/the-iframe-element/iframe-loading-lazy-multiple-times.html',
     'lazy loading by viewport, needs layout'),

    # Found after the geometry pass (Codex row 62, 2026-10-17): every one of its
    # 330 subtests (six variants x 55) fails with "unsupported operation:
    # Crane has no layout: a pointer moves onto an element origin only" - the
    # test drives clicks by viewport point (test_driver Actions), which needs
    # boxes. Chrome, Firefox and Safari pass each variant 55/55.
    ('html/semantics/the-button-element/command-and-commandfor/invalid-element-types.html',
     'hit-tests a point (pointer actions at viewport coordinates), needs layout'),
    # Geometry (the user's 0.1 scope line: no layout; lane anim1 batch 4's gap analysis, 2026-11-07): its one
    # subtest compares the resolved transform matrix of translateX(100%) against translateX(100px) on a
    # 100px-wide div, which needs the transform reference box (the element's border box) from layout.
    ('web-animations/animation-model/combining-effects/applying-interpolated-transform.html',
     'resolves translateX(100%) against the transform reference box (the border box), needs layout'),
    # Geometry (the user's 0.1 scope line and the 2026-10-27 pointer ruling; lane forms1 batch 1's gap
    # analysis, tmp/plans/forms1-design.md C11, 2026-11-07). None had a passing subtest in generation 208.
    # Every subtest clicks through popover-utils' clickOn: the centre of getBoundingClientRect, then a
    # viewport pointerMove - the runner's no-layout hit test answers <html>, so the select never opens.
    ('html/semantics/forms/the-select-element/customizable-select/select-inside-top-layer.html',
     'clicks at a getBoundingClientRect centre by viewport point, needs layout'),
    # A pointer drag from one <span>'s centre to another: the selection's anchor must land in the Text
    # node under the point (Ahem font) - hit-testing into laid-out text, as the excluded
    # selection/selection-direction-on-single-click.html.
    ('html/semantics/forms/the-input-element/selection-pointer.html',
     'hit-tests into laid-out text under a pointer drag, needs layout'),
    # PageUp/PageDown move to the "last visible option"; the test checks scrollTop and
    # getBoundingClientRect (8 calls) - viewport geometry.
    ('html/semantics/forms/the-select-element/customizable-select-listbox/select-listbox-home-end-pagedown-pageup.optional.html',
     'PageUp/PageDown by the visible options, checks scrollTop and getBoundingClientRect, needs layout'),
    # Geometry (the user's 0.1 scope line; lane move1 batch 1's gap analysis, tmp/plans/move1-design.md, 2026-11-07):
    # after the moved element's transform transition continues, its one subtest checks
    # getBoundingClientRect().x == 200 - the transformed box's position, from layout. Its siblings that check
    # only the transition events (continue-css-transition-left, -transform-pseudo) stay.
    ('dom/nodes/moveBefore/continue-css-transition-transform.html',
     'checks getBoundingClientRect().x of the transformed box after a move, needs layout'),
    # COOP access reports that need the Report-To header (the integrator's ruling, 2026-11-05, lane coi2):
    # each file reaches its reports only through Report-To (reportToHeaders, resources/test-access-property.js:28
    # for the property-* files). The Reporting spec replaced Report-To with Reporting-Endpoints for documents
    # and Safari ships only Reporting-Endpoints (golden rule 2: the newer spec), so Crane does not implement
    # Report-To. None had a passing subtest in the e7101e588f sweep. Leaves the worklist at coi2's merge.
    ('html/cross-origin-opener-policy/reporting/access-reporting/access-from-coop-page-to-openee_coop-ro.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/access-from-coop-page-to-openee_coop-ro_cross-origin.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/access-from-coop-page-to-opener_coop-ro.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/access-from-coop-page-to-opener_coop-ro_cross-origin.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/access-from-coop-page-to-other_coop-ro.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/access-from-coop-page-to-other_coop-ro_cross-origin.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/access-to-coop-page-from-openee_coop-ro.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/access-to-coop-page-from-openee_coop-ro_cross-origin.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/access-to-coop-page-from-opener_coop-ro.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/access-to-coop-page-from-opener_coop-ro_cross-origin.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/access-to-coop-page-from-other_coop-ro.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/access-to-coop-page-from-other_coop-ro_cross-origin.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-blur.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-close.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-closed.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-focus.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-frames.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-length.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-location-get.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-location-set.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-opener-get.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-postmessage-1.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-postmessage-2.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-self.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-top.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/property-window.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    ('html/cross-origin-opener-policy/reporting/access-reporting/report-to-both_coop-ro.https.html',
     'reports only through the Report-To header, which the Reporting spec replaced with Reporting-Endpoints'),
    # All three browsers fail it 0/5 (wpt.fyi aligned stable, 2026-11-05): wpt 72ffadcb put Reporting-Endpoints on
    # the page but the COEP report-to on its iframe, so no report reaches the endpoint (lane coi2).
    ('html/cross-origin-embedder-policy/reporting-to-endpoint.https.html',
     'fails 0/5 in Chrome, Firefox and Safari: the endpoint header and the COEP report-to are on different documents'),
    # CSS features no browser ships (lane cssprop1, 2026-11-11; the 11-01 scope
    # line: shipped by at least one browser). Each file fails every subtest in
    # Chrome 157, Firefox 160 and Safari 27.2 (wpt.fyi stable runs 4918833408901120,
    # 4888858429489152, 5440535234609152 at wpt 24ddf405a0, 2026-11-11). The
    # files for the same features that pass everywhere (their -invalid siblings)
    # stay: they assert only that the grammar is rejected.
    ('css/css-borders/corner-shape/corner-block-start-computed.html',
     'the corner-* shorthands (border radius + corner shape): 0/7 in all three; the corner-*-shape longhands ship in Chrome'),
    ('css/css-borders/corner-shape/corner-computed.html',
     'the corner shorthand: 0/17 in all three'),
    ('css/css-borders/corner-shape/corner-top-computed.html',
     'the corner-top shorthand: 0/8 in all three'),
    ('css/css-borders/corner-shape/corner-top-left-computed.html',
     'the corner-top-left shorthand: 0/10 in all three'),
    ('css/css-color/parsing/color-valid-color-layers-function.html',
     'color-layers() (CSS Color 6): 0/170 in all three'),
    ('css/css-link-params/link-parameters-computed.html',
     'link-parameters (Link Parameters draft): 0/12 in all three'),
    ('css/css-properties-values-api/registered-property-ident-function.html',
     'ident() (CSS Values 5): 0/1 in all three'),
    ('css/css-ruby/parsing/ruby-merge-valid.html',
     'ruby-merge: 0/3 in all three (ruby-align, ruby-overhang and ruby-position ship)'),
    ('css/css-scroll-snap/parsing/scroll-snap-stop-before.html',
     'scroll-snap-stop: before: 0/1 in all three'),
    ('css/css-sizing/parsing/size-shorthand.html',
     'size as a width/height shorthand (CSS Sizing 4): 0/12 in all three'),
    # The integrator, 2026-11-12 03:05 UTC: size-valid tests the same Sizing 4
    # shorthand. Chrome's 9/10 is Blink parsing its @page `size` descriptor in
    # element style (no width or height is set), not the shorthand shipping.
    ('css/css-sizing/parsing/size-valid.html',
     'size as a width/height shorthand (CSS Sizing 4): Chrome 9/10 only through its @page size descriptor, Firefox 0/10, Safari 0/10'),
    ('css/css-text/parsing/text-align-all-valid.html',
     'text-align-all: 0/7 in all three'),
    ('css/css-values/ident-function-computed.html',
     'ident() (CSS Values 5): 0/14 in all three'),
    ('css/css-writing-modes/text-combine-upright-parsing-digits-001.html',
     'text-combine-upright: digits <integer>: 0/10 in all three'),
    ('css/css-writing-modes/text-combine-upright-parsing-digits-002.html',
     'text-combine-upright: digits <integer>: 0/12 in all three'),
    # The WPT update to 2358bd4835 (lane wptup1, 2026-11-14; the integrator's rulings under the
    # scope line, 04:5x UTC). Evidence: wpt.fyi aligned stable runs at 2358bd4835 - Chrome
    # 157.0.8103.78 (4786307730243584), Firefox 160.0 (4877168468033536), Safari 27.2
    # (6479119966273536).
    # Not ratified: upstream moved these out of .tentative names into their own directories.
    # None tests only Ed25519/X25519 (those are in Web Cryptography and stay, by their own paths).
    ('WebCryptoAPI/modern-algos/',
     'not ratified: WICG Modern Algorithms draft; re-check when it enters the Web Cryptography spec'),
    ('WebCryptoAPI/secure-curves/',
     'not ratified: WICG Secure Curves draft (X448/Ed448); re-check when it enters the Web Cryptography spec'),
    # Focus order from layout (the reading-flow geometry entries above); its siblings
    # normal.html and source-order-{valid,invalid}.html need no layout and stay.
    ('shadow-dom/focus-navigation/reading-flow/simplified-layout.html',
     'keyboard focus target depends on visual layout order: 0/1 in all three'),
    # MathML Core 3.6 (w3c/mathml-core#307, #330, #335) gives <a> the referrerpolicy content
    # attribute but no referrerPolicy IDL attribute (MathMLAnchorElement has href, target and
    # HyperlinkElementUtils only), so the getter/setter has no spec text. The navigation tests
    # (referrer-policy/gen/**/mathml-a-tag.http.html) stay.
    ('mathml/relations/html5-tree/a-referrerpolicy-getter-setter.html',
     'MathMLAnchorElement.referrerPolicy is in no spec IDL: 0/1 in all three'),
    # Tentative in fact: no spec change behind it (HTML "close the dialog" moves focus only to a
    # previously focused element; with none, the focus fixup at the next rendering update resets
    # it, not close() itself). Chromium-only behaviour, crbug.com/41284677 (2026-10-25); no
    # whatwg/html PR or issue. 0/1 in all three.
    ('html/semantics/interactive-elements/the-dialog-element/dialog-close-focus-no-previous.html',
     'tentative in fact: expects body focused at close() with no previously focused element; no spec change (crbug 41284677 only)'),
    # CSS features no browser ships (the cssprop1 rule above); their -invalid siblings stay.
    ('css/css-sizing/parsing/max-size-shorthand.html',
     'max-size shorthand (CSS Sizing 4): 0/15 in all three (run 2358bd4835)'),
    ('css/css-sizing/parsing/max-size-valid.html',
     'max-size shorthand (CSS Sizing 4): 0/14 in all three (run 2358bd4835)'),
    ('css/css-sizing/parsing/min-size-shorthand.html',
     'min-size shorthand (CSS Sizing 4): 0/15 in all three (run 2358bd4835)'),
    ('css/css-sizing/parsing/min-size-valid.html',
     'min-size shorthand (CSS Sizing 4): 0/14 in all three (run 2358bd4835)'),
    ('css/css-text/parsing/text-autospace-size-computed.html',
     'text-autospace-size: 0/5 in all three (run 2358bd4835)'),
    ('css/css-text/parsing/text-autospace-size-valid.html',
     'text-autospace-size: 0/4 in all three (run 2358bd4835)'),
    ('css/css-text/parsing/white-space-shorthand-longhands.html',
     'the white-space shorthand setting white-space-trim with its other longhands: 0/19 in all three (run 2358bd4835)'),
    ('css/css-text/parsing/white-space-trim-computed.html',
     'white-space-trim: 0/7 in all three (run 2358bd4835)'),
    ('css/css-text/parsing/white-space-trim-valid.html',
     'white-space-trim: 0/11 in all three (run 2358bd4835)'),
    # Harness infrastructure, not tests.
    ('/support/',                      'support files'),
    # Lane media1 (2026-11-25): media loading="lazy" files whose EVERY subtest
    # needs geometry - a box below the viewport (class below-viewport, a 1000vh
    # spacer), scrollIntoView, offsetWidth - which no renderer answers; Crane's
    # layout-less answer is that a rendered element intersects the viewport
    # (src/dom/lazy_load_observer.zig). Lane gate2 (2026-11-27, audit report-D
    # H6) restored the 8 media1 excluded whose subtests need none: disconnected
    # (never intersects), not-rendered (no controls / hidden / display:none:
    # the style engine's answer), in-viewport and in-scroller (they assert only
    # that the load finishes, after the window's load event) - files fail there
    # for other reasons (an engine queue item, or needs-decoder), never geometry.
    ('html/semantics/embedded-content/the-audio-element/audio-loading-autoplay-deferred.html',
     'viewport visibility geometry for loading=lazy autoplay deferral'),
    ('html/semantics/embedded-content/the-audio-element/audio-loading-lazy-autoplay-when-visible.html',
     'viewport visibility geometry for loading=lazy autoplay'),
    ('html/semantics/embedded-content/the-audio-element/audio-loading-lazy-source-deferred.html',
     'offscreen viewport geometry for loading=lazy audio <source>'),
    ('html/semantics/embedded-content/the-audio-element/audio-loading-lazy-to-eager.html',
     'offscreen viewport geometry for loading=lazy to eager audio'),
    ('html/semantics/embedded-content/the-video-element/video-loading-autoplay-deferred.html',
     'viewport visibility geometry for loading=lazy autoplay deferral'),
    ('html/semantics/embedded-content/the-video-element/video-loading-lazy-autoplay-when-visible.html',
     'viewport visibility geometry for loading=lazy autoplay'),
    ('html/semantics/embedded-content/the-video-element/video-loading-lazy-load-when-visible.html',
     'viewport visibility geometry and video box width for loading=lazy video'),
    ('html/semantics/embedded-content/the-video-element/video-loading-lazy-poster-when-visible.html',
     'viewport visibility geometry for loading=lazy video poster'),
    ('html/semantics/embedded-content/the-video-element/video-loading-lazy-resume-on-loading-attribute-change.html',
     'offscreen viewport geometry for loading=lazy video attribute change'),
    ('html/semantics/embedded-content/the-video-element/video-loading-lazy-source-poster-deferred.html',
     'offscreen viewport geometry for loading=lazy video <source> poster'),
    ('html/semantics/embedded-content/the-video-element/video-loading-lazy-to-eager.html',
     'offscreen viewport geometry for loading=lazy to eager video'),
    ('html/semantics/embedded-content/the-video-element/video-loading-poster-deferred.html',
     'offscreen viewport geometry for loading=lazy video poster deferral'),

    # html/infrastructure/ exclusions (surveyed 2026-11-26, lane sab1):
    # - 3 WebCodecs / MSE transfer tests (0.2 media/codecs; MediaSourceHandle is also Safari-only: C 0/1, F 0/1, S 1/1).
    ('html/infrastructure/safe-passing-of-structured-data/transfer-audiodata.html',
     'WebCodecs AudioData transfer: 0.2 media/codecs'),
    ('html/infrastructure/safe-passing-of-structured-data/transfer-videoframe.html',
     'WebCodecs VideoFrame transfer: 0.2 media/codecs'),
    ('html/infrastructure/safe-passing-of-structured-data/transfer-mediasourcehandle.html',
     'MediaSource Extensions ManagedMediaSource handle transfer: 0.2 media (matches fetch/api/basic/mediasource.window.js)'),
    # - NOT excluded (lane gate2, 2026-11-27, audit report-D H6): the 5 query-encoding
    #   files (utf-8, utf-16be, utf-16le, windows-1251, windows-1252). Lane sab1 excluded them
    #   whole as geometry, but only 3 of each file's 16 variants (?include=loading, svg, css)
    #   touch layout or painted images; nested-browsing, submit, base-href, workers,
    #   eventsource, window-open, hyperlink-search, history, xhr, websocket, xml, url and
    #   scheme need none. A file is excluded as geometry only when every subtest needs it.

    ('/resources/',                    'harness resources'),
    ('-manual.',                       'requires a human'),
    ('html/browsers/browsing-the-web/remote-context-helper', 'test infrastructure'),
]


# XML-format sources the user approved by name ahead of the general
# XML-format re-inclusion (the user, 2026-10-25: Codex row 122's attr() work).
XML_FORMAT_EXCEPTIONS = {
    'css/css-values/attr-null-namespace.xhtml',
}


def walk(node, prefix=()):
    """Yield (path, url_count) for every testharness entry in the manifest."""
    for key, value in node.items():
        path = prefix + (key,)
        if isinstance(value, dict):
            yield from walk(value, path)
        elif isinstance(value, list):
            # [hash, [url, extras], [url, extras], ...]: the first element is
            # the file's hash, not a URL.
            yield '/'.join(path), len(value) - 1


# Files a directory exclusion leaves out that are in by name, each with the one
# exclusion it is exempt from (lane a11y1, the integrator 2026-11-24).
EXCLUSION_EXCEPTIONS = {
    'html/semantics/popovers/popover-minimum-role.html': 'html/semantics/popovers/',
}


def excluded(path):
    for pattern, _ in EXCLUDE:
        if pattern in path or path.startswith(pattern.lstrip('/')):
            if EXCLUSION_EXCEPTIONS.get(path) == pattern:
                continue
            # Explicitly reviewed tentative files do not waive any other
            # exclusion (geometry, unsupported formats, hardware, etc.).
            if pattern in ('/tentative/', '.tentative.') and any(
                    path == prefix for prefix, _ in INCLUDE):
                continue
            # A named XML-format file the user approved bypasses only the
            # XML-format rules below ('.xht' is a substring of '.xhtml'; row
            # 113's runner path is on main).
            if pattern in ('.xhtml', '.xht') and path in XML_FORMAT_EXCEPTIONS:
                continue
            return True
    return False


# Additional prefixes included only for `--crashtests` (lane crashtest1 / infra-ci1):
# a11y testharness lives under accname/, html-aam/, wai-aria/, core-aam/, etc.,
# while WPT places accessibility crashtests under top-level accessibility/crashtests/.
CRASHTEST_INCLUDE_EXTRA = [
    ('accessibility/crashtests/', 'accessibility tree crashtests (outside testharness INCLUDE)'),
]

# Crashtests the worklist leaves out beyond the testharness exclusions: none (lane gate2,
# 2026-11-27, audit reports I M1 and F M3). Lanes crashtest1 (36c0adab7) and crashfix1
# (163e2fb2b) left out the 10 that timed out, and 53396ada9 an 11th, instead of letting the gate
# judge them: a crashtest that does not finish blocks like any other file, and one that fails
# only for a reason the gate exempts (needs-renderer, needs-decoder, follows-majority) is listed
# in tools/wpt_gate_exemptions.txt with its evidence, like every other file - never dropped
# from the list. Back in: dom/nodes/crashtests/multiple-append-mutated-in-unload.https.html,
# service-workers/cache-storage/crashtests/cache-response-clone.https.html,
# accessibility/crashtests/content-visibility-generated-content-removal.html,
# css/selectors/crashtests/chrome-bug-565742178.html,
# dom/nodes/moveBefore/moveBefore-range-iframe-crash.html,
# editing/crashtests/designMode-caret-change.html,
# editing/crashtests/inserthorizontalrule-in-textarea-in-editor-and-undo-on-error-events.html,
# editing/crashtests/insertimage-with-replacing-selection-in-picture-element.html,
# resize-observer/multiple-observers-with-mutation-crash.html,
# selection/crashtests/selectall-and-find-svg-text-on-selectstart.html,
# html/semantics/embedded-content/the-audio-element/audio-with-replaced-after-pseudo-crash.html.
CRASHTEST_EXCLUDE = []


# --- Crane's own tests (GH #240, the integrator's rulings cwl1-1, 2026-12-09). ---
# tests/wpt/crane/ is Crane's, not upstream WPT, so the scope tables above (INCLUDE,
# EXCLUDE) do not apply to it, and MANIFEST.json - regenerated only at a WPT update -
# does not know its newer files. A file under crane/ is in the worklist when WPT's own
# manifest code makes it a testharness test or a crashtest: tools/manifest/sourcefile.py
# SourceFile.manifest_items, the step `wpt manifest` runs for every file, run here on
# each COMMITTED file (the WPT submodule's HEAD, read with git) so that a lane's
# uncommitted test or probe in the checkout never enters the worklist. So a helper page
# (a popup or an iframe with no testharness.js, a resources/ or support/ file, a
# .headers file) stays out by WPT's rule, not by a list; a helper that loads
# testharness.js belongs in crane/resources/, where WPT puts such pages.
# tests/wpt_runner/config.zig holds the worklist to the same rule (its Crane worklist
# tests, through manifest.zig's port of the classification).
CRANE_DIR = 'crane/'
# Files WPT's rule makes tests that are not tests of Crane; config.zig
# crane_test_exclusions says the same.
CRANE_EXCLUDE = [
    ('crane/harness-overhead/',
     '200 copies of an empty test that measure what a runner costs per file, run on their '
     'own in Crane and a browser by the reference run (its README: never in the worklist)'),
]


def crane_tests(wpt_root):
    """{path: (manifest item type, test URL count)} for every committed file under crane/
    that WPT's manifest code makes a testharness test or a crashtest, outside CRANE_EXCLUDE."""
    tools = os.path.join(wpt_root, 'tools')
    if not os.path.exists(os.path.join(tools, 'manifest', 'sourcefile.py')):
        sys.exit(f"WPT's manifest code not found under {tools}: the tests/wpt submodule may not be checked out.")
    sys.path.insert(0, tools)
    import localpaths  # noqa: F401 - puts WPT's third_party (html5lib, ...) on sys.path
    from manifest.sourcefile import SourceFile

    def git(*args, **kw):
        return subprocess.run(['git', '-C', wpt_root] + list(args), check=True, capture_output=True, **kw).stdout

    head = git('rev-parse', 'HEAD', text=True).strip()
    paths = [p for p in git('ls-tree', '-r', '-z', '--name-only', 'HEAD', '--', CRANE_DIR).decode().split('\0') if p]
    # Each file's committed bytes, in one git process.
    batch = git('cat-file', '--batch', input=''.join(f'HEAD:{p}\n' for p in paths).encode())
    out = {}
    at = 0
    for path in paths:
        eol = batch.index(b'\n', at)
        header = batch[at:eol].split()
        size = int(header[2])
        contents = batch[eol + 1:eol + 1 + size]
        at = eol + 1 + size + 1
        if any(path.startswith(prefix) for prefix, _ in CRANE_EXCLUDE):
            continue
        kind, items = SourceFile(wpt_root, path, '/', contents=contents).manifest_items()
        if kind in ('testharness', 'crashtest'):
            out[path] = (kind, len(items))
    return head, len(paths), out


def crashtest_excluded(path):
    if excluded(path):
        return True
    for pattern, _ in CRASHTEST_EXCLUDE:
        if path == pattern:
            return True
    return False


def choose(manifest_items, kind):
    """The worklist's sources of one manifest item kind, each with the prefix
    that took it in: (chosen, sources per prefix, urls per prefix, corpus size)."""
    items = list(walk(manifest_items.get(kind, {})))
    include_table = (INCLUDE + CRASHTEST_INCLUDE_EXTRA) if kind == 'crashtest' else INCLUDE
    is_excluded = crashtest_excluded if kind == 'crashtest' else excluded
    chosen = {}
    sources = collections.Counter()
    urls = collections.Counter()
    for path, url_count in items:
        if is_excluded(path):
            continue
        for prefix, why in include_table:
            if path.startswith(prefix):
                chosen[path] = url_count
                sources[prefix] += 1
                urls[prefix] += url_count
                break
    return chosen, sources, urls, len(items)


def main():
    # Both default to this checkout. --manifest lets the worklist be generated
    # against a WPT tree that is not tests/wpt yet (a rebuilt snapshot before
    # its cut-over); --worklist and --crashtest-index write somewhere other
    # than the checked-in files.
    #
    # ONE worklist (lane gate2, the integrator's approval 2026-11-27 5:18 PM ET):
    # the testharness files AND the crashtests (MANIFEST.json items.crashtest),
    # so every reader of the worklist - the generation sweep, wpt_ab --full,
    # the bug-finding run and wpt_build_compare, tools/wpt_progress.py and the
    # site - runs and counts the crashtests too, with no second list to drift
    # (generations 238 and 240 swept none). The runner runs each path by its
    # manifest type (manifest.zig isCrashtest). tests/wpt_0_1_crashtests.txt
    # is written beside it as the worklist's crashtest INDEX: which of its
    # files the gate judges by the crashtest rule (tools/wpt_progress.py
    # gate_status), never a list anything runs from.
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--manifest', default=MANIFEST,
                        help='MANIFEST.json to read (default: tests/wpt/MANIFEST.json)')
    parser.add_argument('--worklist', default=WORKLIST,
                        help='worklist to write (default: tests/wpt_0_1_worklist.txt)')
    parser.add_argument('--crashtest-index', default=CRASHTEST_WORKLIST,
                        help="the worklist's crashtests to write (default: tests/wpt_0_1_crashtests.txt)")
    parser.add_argument('--wpt-root', default=None,
                        help="the WPT checkout whose committed crane/ is read (default: the manifest's directory)")
    args = parser.parse_args()
    manifest = args.manifest

    if not os.path.exists(manifest):
        sys.exit(f"manifest not found: {manifest}\n"
                 "The tests/wpt submodule may not be checked out.")

    manifest_items = json.load(open(manifest))['items']
    harness, h_sources, h_urls, h_corpus = choose(manifest_items, 'testharness')
    crash, c_sources, c_urls, c_corpus = choose(manifest_items, 'crashtest')
    # Crane's own tests: from the committed tree, never from the manifest's copy of crane/.
    for table in (harness, crash):
        for path in [p for p in table if p.startswith(CRANE_DIR)]:
            del table[path]
    wpt_root = args.wpt_root or os.path.dirname(os.path.abspath(manifest))
    crane_head, crane_files, crane = crane_tests(wpt_root)
    crane_by_kind = collections.Counter()
    for path, (kind, n_urls) in crane.items():
        (harness if kind == 'testharness' else crash)[path] = n_urls
        crane_by_kind[kind] += 1
    both = set(harness) & set(crash)
    if both:
        sys.exit(f"a path is both a testharness test and a crashtest in the manifest: {sorted(both)[:5]}")
    chosen = dict(harness)
    chosen.update(crash)
    n_urls = sum(chosen.values())

    with open(args.worklist, 'w') as f:
        f.write("# Crane 0.1 WPT worklist - GENERATED by tools/wpt_subset.py\n")
        f.write("# Do not hand-edit. Change the INCLUDE/EXCLUDE tables in that\n")
        f.write("# script, which carry the reason for every decision, and re-run it.\n")
        f.write(f"# {len(chosen)} sources ({len(harness)} testharness, {len(crash)} crashtests: "
                f"tests/wpt_0_1_crashtests.txt), {n_urls} test URLs\n")
        f.write(f"# of which {len(crane)} are Crane's own tests (crane/, the WPT fork at {crane_head[:10]}): "
                f"{sum(n for _, n in crane.values())} test URLs\n")
        for path in sorted(chosen):
            f.write(path + '\n')

    with open(args.crashtest_index, 'w') as f:
        f.write("# The crashtests of tests/wpt_0_1_worklist.txt - GENERATED by tools/wpt_subset.py\n")
        f.write("# Do not hand-edit, and do not run from it: the worklist holds these files too.\n")
        f.write("# It is the gate's index of which worklist files are crashtests (MANIFEST.json\n")
        f.write("# items.crashtest), judged by the crashtest rule (tools/wpt_progress.py gate_status).\n")
        f.write(f"# {len(crash)} sources, {sum(crash.values())} test URLs\n")
        for path in sorted(crash):
            f.write(path + '\n')

    print(f"{len(chosen)} sources, {n_urls} test URLs: {len(harness)} testharness "
          f"(corpus {h_corpus}), {len(crash)} crashtests (corpus {c_corpus})\n")
    for title, sources, urls, table in (('testharness', h_sources, h_urls, INCLUDE),
                                        ('crashtest', c_sources, c_urls, INCLUDE + CRASHTEST_INCLUDE_EXTRA)):
        print(f"{title}:")
        print(f"{'sources':>8} {'urls':>7}  area")
        print('-' * 76)
        for prefix, why in table:
            if sources[prefix]:
                print(f"{sources[prefix]:8d} {urls[prefix]:7d}  {prefix:<50} {why}")
        print()
    print(f"crane (Crane's own tests, the WPT fork at {crane_head[:10]}): {len(crane)} of {crane_files} "
          f"committed files under crane/ ({crane_by_kind['testharness']} testharness, "
          f"{crane_by_kind['crashtest']} crashtests; {sum(n for _, n in crane.values())} test URLs)\n")
    print(f"written: {os.path.relpath(args.worklist, REPO)}, {os.path.relpath(args.crashtest_index, REPO)}")


if __name__ == '__main__':
    main()
