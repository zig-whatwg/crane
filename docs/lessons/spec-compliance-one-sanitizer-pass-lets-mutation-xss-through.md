# Spec compliance: One sanitizer pass lets mutation XSS through

**Date**: 2026-12-05
**Lesson**: A sanitizer that parses, strips and serializes markup once can hand back markup that parses into a different tree the next time. The Async Clipboard API's text/html read has to loop until the markup stops changing, the way Blink does (at most 16 iterations, and empty if it never settles). Never invent a bound of your own or a "safe default" fallback.

**Why**: Serializing a parsed tree does not round-trip. `<form><math><mtext></form><form><mglyph><xmp></math><img src=invalid onerror=fail()></xmp>` parses with the img as text inside xmp, so a pass finds no img and no handler to remove. The serialization of that tree parses again with a real `<img onerror>`, and the page parses the clipboard's markup one more time when it uses it. So "sanitized once" says nothing about the tree the page builds. Only a fixpoint does: when a pass leaves the markup unchanged, the markup the page parses is a tree some pass already sanitized.

**What Happened**: Lane clip1 (GitHub #125) first sanitized text/html with the HTML Sanitizer's safe default. That dropped img, so async-navigator-clipboard-read-resource-load failed. Switching to one remove-unsafe pass over an allow-all configuration kept the images, but then async-navigator-clipboard-read-sanitize failed: the mutation-XSS markup came back with its onerror. The next draft looped 4 times and then fell back to the safe default. The integrator rejected it as an invented path in security code and asked what the browsers do:
- Blink: serialization.cc `CreateStrictlyProcessedMarkupWithContext` loops at most `kMaxSanitizationIterations` (16) and returns the empty string when the markup never stabilizes. Each pass is a parse with `kDisallowScriptingAndPluginContent` (no script, object, applet or embed; on* attributes, javascript: URLs and srcdoc stripped), then `StripBaseLinkAndMetaElements` and `StripSvgUseNonLocalHrefs`.
- Gecko: one nsTreeSanitizer pass.
- WebKit: one sanitizeMarkup pass.

The three differ mechanism by mechanism with no majority behaviour, and Blink's loop is the only mechanism that settles mutation XSS ([ruling clip1-6]).

**Fix**:
1. src/html/async_clipboard.zig `strictlyProcessedMarkup` reproduces Blink's loop and constant, and returns "" when the markup does not settle.
2. `strictlyProcessedPass` reproduces Blink's per-pass removals: a Sanitizer config for the elements and javascript: URLs, and a DOM walk for on* attributes, srcdoc and non-local SVG use.
3. Native tests pin both cases: the mutation-XSS markup reads back with no handler, and with a bound of one iteration it gives back "".

**Takeaway**: **Before writing any sanitizer, read how the browsers bound it. A single parse-strip-serialize pass is not safe against mutation XSS: loop to a fixpoint with the browser's own bound, and give back nothing when the markup never settles.**
