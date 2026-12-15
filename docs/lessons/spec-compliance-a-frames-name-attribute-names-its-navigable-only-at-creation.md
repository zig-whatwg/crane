# Spec Compliance: A frame's name attribute names its navigable only at creation

**Date**: 2026-12-15
**Lesson**: Changing or removing an iframe's (or frame's, object's, embed's) `name` attribute after its content navigable exists changes nothing about the navigable. window.name, window.open targeting, `<a target>` and the parent's named access all keep the name the navigable was created with. Crane, the spec, Chrome and Safari agree on this; only Firefox propagates the change.

**Why**: HTML 4.8.5 says the `name` value "is used to name the element's content navigable if present when that is created". "Create a new child navigable" (7.3.1.3) steps 4-5 read the attribute once, into the document state's navigable target name, and there are no attribute-change steps for `name`. That text is a spec update: whatwg/html#4367, "Ignore changes to name attributes" (merged 2019-02-15), changed the spec to match Chrome and Safari. Its tests are wpt#15392, html/browsers/windows/nested-browsing-contexts/name-attribute.window.js. Firefox kept the older model, and Mozilla bug 1527923, "<iframe name> and <frame name> should only be used during creation", is still NEW (not WontFix): Firefox lags. Golden rule 2 says to follow the newer spec.

**What Happened**: Lane ss473 (12-14) set an iframe's name after inserting it, and then a sibling's window.open(url, newName) and `<a target=newName>` found no frame, and the frame's window.name kept its old value. That looked like a Crane gap. Lane ifname1 probed 19 cases: name set, changed or removed after insertion; set synchronously right after append(); set and then src changed; window.name set by the frame first; window.open from the parent and from a sibling with the old and the new name; `<a target>` with each; window[name]; remove and re-insert. It ran them in Chrome 157, Firefox 161 and Safari 27.0, and in Crane's release console (6bf5e9ac1).
- Chrome and Safari agree on all 19. The old name keeps targeting the frame, even after the attribute is removed, and the new name never does: Chrome opens a new window, and Safari returns null because its popup blocker returns null only when the name is not found. A re-inserted element gets a new navigable named by the attribute at that moment.
- Firefox differs on 17 of the 19.
- Crane matches Chrome case for case.

wpt.fyi stable, 2026-12-14 at c154e12b61, for name-attribute.window.js: Chrome 159 24/24, Firefox 162 12/24 (every frame and iframe subtest fails), Safari 27.2 24/24. Crane passes 24/24 (sweep-9e612343f1).

Engine source read:
- Blink, chromium/src 1a2d6f5b8: `HTMLFrameElementBase::ParseAttribute` in html_frame_element_base.cc only stores `frame_name_`, and `HTMLFrameOwnerElement::LoadOrRedirectSubframe` in html_frame_owner_element.cc passes it to `CreateFrame` only when there is no `ContentFrame()` yet.
- WebKit 57b235fb9: `HTMLFrameElementBase::attributeChanged` has no `name` branch, and `openURL` reads the name only to request the frame.
- Gecko 0a075ccfd: `nsGenericHTMLFrameElement::AfterSetAttr` calls `bc->SetName` on every name change.

**Fix**: None was needed. In Crane, `IFrameIntegration.setName` (src/html/window/iframe_integration.zig) is called only when the navigable is created: by the iframe post-connection steps, by HTMLFrameElement, and by embedded_content.zig for object and embed. `setName` also re-targets an existing browsing context, which is Firefox's model. It is harmless only because no attribute-change path calls it. Keep it that way: never call it from an attribute-changed hook.

**Takeaway**: **A test or a probe that names a frame must set `name` before inserting it. Setting it afterwards is spec-correct dead weight in Crane, Chrome and Safari, and a frame "not found" under a name set after insertion is not a bug. When only Firefox disagrees with a spec statement about this, check the spec's history (here whatwg/html#4367) before reading it as a split.**
