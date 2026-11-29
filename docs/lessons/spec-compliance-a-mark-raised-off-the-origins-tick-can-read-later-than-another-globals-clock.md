# Spec Compliance: A mark raised off the origin's tick can read later than another global's clock

**Date**: 2026-11-29
**Lesson**: A conversion that raises a timestamp inside the time origin's tick to one tick (so 0 keeps meaning "never taken") keeps the order among the marks it raises, but not against a clock it does not raise: a later moment read from performance.now() in another global can come out one tick earlier than the raised mark.

**Why**: Lane tbfix1 adopted WebKit's networkLoadTimeToDOMHighResTimeStamp (306074@main; the integrator's design-A ruling, 2026-11-27): a fetch timestamp after the origin that coarsens to 0 reads one tick. Crane converts the service worker timing that way too, so workerStart and fetchStart (the fetch event dispatch time) stay ordered. But the service worker's handler reads performance.now() + timeOrigin, which is never raised. When the worker start, the dispatch and the handler all fall in the frame's origin tick, the entry says workerStart = fetchStart = 0.125 and the handler says 0. Inside that tick three requirements cannot all hold: workerStart > 0 for a controlled navigation (design A; service-workers/service-worker/navigation-timing.https.html), workerStart <= fetchStart, and fetchStart <= the handler's reading.

**What Happened**: crane/flakes2-sw-navigation-timing-order.https.html "navigations to an active worker" (20 iframe navigations per run) failed 2 of 3 runs in gatefix1's scan and 14 of 20 production, 10 of 20 bug-finding on server1 (lane flakes3), always as "fetchStart is marked before the fetch event handler runs: expected >= X.875 but got X.75". A probe printing each navigation's workerStart / fetchStart / handler minus origin found 2 inversions in 20, every one 0.125 / 0.125 / 0. The integrator ruled to keep the engine (ruling flakes3-1): only raising the worker's clock or a delay could keep the third order, and WebKit has the same corner, made rare there by its process hop.

**Fix**:
1. Print the raw marks before reading code: an inversion of exactly one tick with the earlier mark at the origin is the raise, not a race.
2. List the orders a raised value takes part in, including those against unraised clocks in other globals, and check whether all can hold inside the origin's tick.
3. Here the Crane test asserts what the ruled conversion keeps: the handler's reading is not before fetchStart, or not before the origin when fetchStart is the raised tick. It went STABLE x50 in both builds.

**Takeaway**: **Raising a coarse timestamp off zero is order-preserving only among the values that get the same raise; before adopting such a rule, list every comparison against an unraised clock (performance.now() in another global, event timeStamps) that the spec orders after it.**
