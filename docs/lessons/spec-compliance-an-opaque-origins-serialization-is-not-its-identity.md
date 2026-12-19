# Spec Compliance: An opaque origin's serialization is not its identity

**Date**: 2026-12-19
**Lesson**: Every opaque origin serializes to "null". A check that compares serializations therefore calls one opaque origin cross-origin with itself. A key that stores only a serialization does the opposite and makes every opaque origin one. Compare origin records instead (dom.origin_record.sameOrigin), and key by the record's opaque nonce (OriginRecord.opaqueNonce).

**Why**: HTML shares one opaque origin between documents in several places:
- an initial about:blank document and its creator ("create a new browsing context and document" steps 5.1 and 7);
- an about:blank iframe and the data: or sandboxed page that made it;
- the popup of a frame sandboxed with `allow-popups-to-escape-sandbox`.

HTML "same origin" step 1 ("the same opaque origin") holds for each such pair. Fetch's network partition key is also keyed by the opaque origin itself ("obtain a site" step 1 returns it). Neither comparison can be made from the string "null".

**What Happened**: Lane opq1 fixed two bugs with this one cause:
- **#628**: Crane gave a sandboxed frame's about:blank popup the frame's own OriginRecord, so `w.document` worked. "The document open steps" step 4, in `Document.zig` `sameOriginForOpen`, then compared the two documents' serializations. Both were "null", so `w.document.write()` threw SecurityError. A data: page writing into its about:blank iframe failed the same way. Chrome 159, Firefox 161 and Safari 27.3 allow both writes, and each engine compares opaque origins by identity at that step: Blink `SecurityOrigin::IsSameOriginWith`, WebKit `isSameOriginAs`, Gecko `BasePrincipal::FastEquals`.
- **#627**: the Window's top-level site was a serialization, so an opaque top-level origin had no network partition key. Every sandboxed or data: page then shared the null connection pool with every other one, and none of them used the HTTP cache.

The WPT file that found both, fetch/connection-pool/network-partition-key.html, stays at 7 of 9 after the fix. Its two failing subtests are test bugs:
- web-platform-tests/wpt#66946: `nocheck_partition` is never honoured, so "CSP sandbox" checks the popups' root-document requests, which share a key under the spec.
- web-platform-tests/wpt#66947: "about:blank from opaque origin iframe" fails on the iframes' own requests, which share a key, not on the popups' requests.

With the handler logging each request's connection, Chrome, Firefox and Safari each fail at the step these issues name.

**Fix**:
1. For "same origin", test the two records first: one record is one origin. Then call `origin_record.sameOrigin` with each record beside its serialization. That covers two records that carry one opaque nonce, and a pair of tuple origins.
2. For a key, write the opaque origin's identity into it: `request_client.writeOpaqueTopLevelSite` writes "null " followed by the 32-hex nonce. No tuple site has that form. Anything persisted under such a key outlives its origin, so keep it in memory only (the HTTP cache's `persistenceFor`).
3. When reviewing a check, grep it for `"null"`. A branch that returns false or null on "null" is where the identity was lost.

**Takeaway**: **Two "null"s are not one origin, and one "null" is not every opaque origin: compare origin records and key by the opaque nonce, never by the serialization.**
