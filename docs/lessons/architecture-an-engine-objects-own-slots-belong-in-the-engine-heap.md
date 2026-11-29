# Architecture: An engine object's own slots belong in the engine heap, not in strong handles beside it

**Date**: 2026-11-29
**Lesson**: When a spec gives a JavaScript object an internal slot that holds values (WebIDL's observable array handler's [[BackingList]], any [[Slot]] holding script values), keep those values where the collector traces them from the object: a private property, an array the object keeps. Never keep them as native strong engine handles in a side state that only the object's own collection frees.

**Why**: A strong handle is a root. A value made in a realm reaches that realm's native context through its map. If the object that owns the slot is reachable from the same realm, the realm cannot be collected while the handles live, and the handles are released only when the object is collected. That is a cycle through a root, so the realm stays until the agent ends. Weakening the object's own handle does not help, because what keeps it alive is the realm, and the realm is kept by the values. The spec's slot is part of the object, so its values live exactly as long as the object. Only an edge from the object gives the same lifetime.

**What Happened**: The bug-finding run's handle gate kept 20 files on its baseline:
- css/cssom/CSSStyleSheet-constructable*.html, adoptedstylesheets-*, StyleSheetList-constructable*;
- css/selectors/hash-collision-cssom.html;
- custom-elements/state/state-css-selector-shadow-dom.html;
- webidl/ecmascript-binding/observable-array-ownkeys.window.js;
- the four css-module scripts that adopt their sheet.

Each leaked one object global per adoptedStyleSheets array, and the wrapper cache entries did not grow (the realm had ended with its page, but its V8 context stayed in the heap).

Lane hleakcss1 ran each file, then a trailer, on a probe runner, with a heap snapshot at the trailer. Every root reaching each leaked native context was walked. Each context was reached ONLY by (Global handles) -> CSSStyleSheet, three hops: map, map, native_context. That was 2 roots for ownkeys (its two sheets), 4 for import-css-module-basic (its four adopted module sheets) and 11 for CSSStyleSheet-constructable, whose iframe's realm was reached only through the top realm's global.

The V8 adapter's observable_array.zig kept [[BackingList]] as a native list of strong Globals. The Proxy's own handle was weak, but the Proxy is kept by its owner's wrapper (the traced slot "adoptedStyleSheets"), which the realm reaches. The controls were adoptedstylesheets-cascade-order.html and -observablearray-removal.html: they adopt sheets but empty their arrays before the end, and leaked nothing.

The red native test read native contexts 2 -> 8 and popup records 1 -> 7 for 6 popups or frames whose document or shadow root adopted a sheet, with both close paths: window.close() and the host's Close Window (tests/html/hleakcss1_adopted_sheets_realm_test.zig).

**Fix**: The backing list's JavaScript values now live in a V8 Array that the Proxy's handler keeps under a private key, so the chain is Proxy -> handler -> Array -> values. This follows WebIDL, where [[BackingList]] is a slot of the [[ProxyHandler]], and Blink, where the target keeps the backing list object's wrapper under a private property (observable_array.cc, ObservableArrayExoticObject::Wrap). The state keeps a weak handle to the Array for its own reads. Only the handler reaches it, so the Array and the Proxy go in one collection.

The first cut read and wrote every value through that Array, and the lane's cost rows went 12-27% over the bar. Each value crossed the C++ seam as a fresh Global: each index read, each truncation's key and number, the changed hook's re-read of every value. On top of that, every array made its list at creation, even one that stays empty.

The fix-first kept the edge and cut the seam:
- The Array is made at the first value stored.
- For an ObservableArray<I>, the IDL values (the platform objects) are kept natively, as Blink keeps backing_list_ beside the wrappers. The hooks read them with no engine call, and a seeded random test holds the two halves equal after every trap path.
- A length write deletes, then shortens once (v8_Array_SetLength).
- The get trap answers straight from the Array into its return slot.

No detach step is needed: with no roots, the values live exactly as long as the array.

**Takeaway**: **A spec slot on a JavaScript object is part of the object: keep its values on the object (a private property, an array it keeps), where the collector traces them. Side-state strong handles freed by the object's own collection are a cycle through a root whenever the object's realm can reach the object. Keep the engine heap for the edge only: read what the host needs from native links, not through a Global per value.**
