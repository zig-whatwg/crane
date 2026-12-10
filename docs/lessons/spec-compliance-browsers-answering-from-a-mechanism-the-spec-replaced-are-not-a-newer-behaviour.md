# Spec Compliance: Browsers answering from a mechanism the spec replaced are not a newer behaviour

**Date**: 2026-12-10
**Lesson**: When Chrome and Safari agree against the spec, read the spec's history before following them. Here their answer came from an older mechanism that the spec deliberately replaced, and that settled golden rule 2 for the spec.

**Why**: Golden rule 2 follows the browsers when they simply differ from the spec text. Crane keeps the spec when it already follows it and nothing shows that all three browsers reject it (the 2026-12-02 bullet). Two engines agreeing looks like the first case. The history says which case it is.

**What Happened**:
- crane/og-origin-opaque-blob.html (GitHub #251) expected Origin.from(new URL(blobURL)) to be the opaque creator's origin.
- A background probe showed what Chrome 157 and Safari 27 do (Firefox ships no Origin):
  - Origin.from of a live blob URL gives the creator's origin, for a string, a URL object and a link alike.
  - After the URL is revoked, all three give a new opaque origin.
  - So they look the URL up in a store when the origin is extracted. Blink's BlobURLNullOriginMap is a per-thread map built for access checks.
- The spec works differently:
  - Only the URL parser sets a URL's blob URL entry, and the origin is that entry's environment's origin.
  - A link's url comes from the URL parser, so it keeps the creator's origin, even after a revoke.
  - new URL() and Origin.from(string) basic-parse, so they get a new opaque origin.
- The history:
  - whatwg/url#127 (2016) described the store lookup.
  - whatwg/url#371 (2019), by a Chrome engineer, replaced it with the entry model.
  - Mozilla bug 1282504, to return to the store, was closed INVALID.
  - The Origin PRs (whatwg/html#11846, whatwg/url#892, 2025-26) chose basic parsing.
  - No upstream WPT pinned either answer.
- [ruling reach1-2] kept the spec, and the link now keeps its captured origin in the element's rare block until its href changes or it is torn down.

**Fix**:
1. When the browsers agree against the spec, find the PR that introduced the spec text and the issue it fixed. Then check whether the browsers' behaviour is what that PR replaced.
2. Search the engines' trackers and standards positions for a rejection (WontFix, a negative position, an objection). With none, and with Crane already on the spec, keep the spec, and say so at the code with the PRs, the bugs and the probe.
3. Check what each upstream WPT file asserts, mechanism by mechanism. Here none tested a live store URL, so the browsers' scores said nothing either way.

**Takeaway**: **Two browsers agreeing is not a newer behaviour when their answer is the mechanism the spec deliberately replaced: read the spec PR's history before choosing.**
