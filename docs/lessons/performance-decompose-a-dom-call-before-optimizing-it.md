# Performance: Split a DOM call into its parts before optimizing it

**Date**: 2026-12-16
**Lesson**: `document.getElementById(id)` is three costs: reading the global `document`, reading the `getElementById` property, and the call. Measure each part on its own before deciding where the time goes.

**Why**: A flat profile of the whole expression mixes V8's global load, a named interceptor on Document, the binding and the lookup into one list of symbols. Sampling call graphs (`perf record -g`, DWARF or frame pointers) cannot open events on the pool's Linux hosts. So the flat list is all the profiler gives, and it points at whichever symbol is biggest.

**What Happened**: GitHub #551 measured getElementById at 12-19x Chrome. A micro page (tmp/qperf1/micro/micro.html) ran each part in its own loop, and a two-point count (`perf stat -e instructions:u` at two iteration counts) gave each part's instructions per operation on Linux:

| Case | Instructions per op |
|---|---|
| `document` alone | 3,907 |
| `d.getElementById` (the property read alone) | 2,177 |
| `d.body` (the interceptor plus a getter) | 3,965 |
| the call alone, `f.call(d, id)` | about 2,400 |
| the whole expression | 8,553 |

The call, which the issue was about, was under a third of the cost. Window's [LegacyUnforgeable] `document` is an API getter on the global object. V8 15.7 never caches that kind of getter in an inline cache (ic.cc LoadIC::ComputeHandler: an API getter on a holder without fast properties takes LoadIC_SlowStub), and Crane's Window-receiver rule then makes and disposes several Global handles on every read. Blink caches the getter as a private property that optimized code loads (CachedAccessor; LocalWindowProxy::UpdateDocumentProperty), and Gecko keeps it in a slot (StoreInSlot). Document's [LegacyOverrideBuiltIns] named interceptor runs before EVERY `document.X` read. Blink has no such interceptor: it installs each named item as an own property of the document wrapper when the item is added and removes it when the item goes (local_window_proxy.cc NamedItemAdded/NamedItemRemoved; crbug.com/614559). Both became issues of their own (#556 and the named-interceptor issue). The call's own share, the argument string's heap copy, was fixed in the lane.

**Fix**: Give a micro page one case per part, and count each with two iteration counts. The difference between the two counts, divided by the difference in operations, removes the page's setup. Use macOS `/usr/bin/time -l` ("instructions retired") where Linux is busy. A flat `perf record -e instructions:u` of each case then attributes that part's symbols.

**Takeaway**: **Before optimizing a DOM call, measure the global read, the property read and the call separately. The expensive part is often not the call.**
