# Architecture: [LegacyOverrideBuiltIns] without a masking interceptor

**Date**: 2026-12-17
**Lesson**: A masking named interceptor costs every property read of its holder - V8 takes the read to the runtime for the interceptor and, when it passes, finishes the read on its generic path with no inline cache - so on a hot object keep [LegacyOverrideBuiltIns] with a NON-masking interceptor for names the prototype chain lacks plus an own property for each supported name the chain has.

**Why**: V8's LookupIterator visits a holder's interceptor before its own properties unless it is kNonMasking (src/objects/lookup.cc SkipInterceptor); a masking one makes the load IC a LoadInterceptor handler (src/ic/ic.cc ComputeHandler), which calls the runtime on every read and never caches what lies past it. V8 has no guard that could skip the interceptor while no named item exists - Gecko's ICs guard a per-document generation (DOMJSProxyHandler.cpp DOMProxyShadows, CacheIR LoadDOMExpandoValueGuardGeneration) and JSC's a per-name watchpoint (HTMLDocument::addDocumentNamedItem -> VM::addImpureProperty). Blink, on V8 too, gives Document no interceptor at all and installs an own native data property per named item (LocalWindowProxy::NamedItemAdded / NamedItemRemoved, crbug.com/614559). A non-masking interceptor is consulted only after the holder and its whole prototype chain miss, so the prototype's accessors are cached as usual.

**What Happened**: GitHub #559: Document's masking interceptor ran before `document.body` (3,106 instructions a read on Linux) and `d.getElementById` (3,010), most of it V8's runtime round trip and generic lookup, not Crane's per-name query, which already answered "no names" from the maps. Lane docfast1 made it non-masking and shadowed only the supported names that Document's prototype chain has (a comptime set from the bindings' member lists), installed and removed on the document's maps' named-name transitions (engine.documentNamedPropertyChanged) and on a wrapper made later; the counter test read 0 interceptor calls for 400 built-in reads, where it read 400.

**Fix**:
1. Make the interceptor non-masking; its getter then needs only WebIDL 3.9.7 step 1 (V8 already asked the own properties and the chain).
2. For each supported name the prototype chain has, an own native data property on every wrapper of the object (every world's), installed when the name becomes supported, removed when it stops, skipped where a real own property exists (step 2), installed on a wrapper made later. Its getter falls back to the chain's value when stale.
3. Delete/define/[[Writable]] on those shadows differ from WebIDL's: state each as a deviation, and keep every other name on the interceptor, where the spec is exact.
4. Count the interceptor's calls in Debug builds and assert 0 for built-in reads and >0 for a miss and a named item, so the fast path is proven to engage.

**Takeaway**: **On V8, [LegacyOverrideBuiltIns] on a hot object is a non-masking interceptor plus own properties for the supported names the prototype chain has - never a masking interceptor, which costs every read of the object.**
