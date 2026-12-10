# Architecture: A depth cap on a recursive ownership walk is a leak for every recursive type

**Date**: 2026-12-09
**Lesson**: A comptime walk that gives "the safe answer" past a depth, to stop on a self-referential type, gives that answer for EVERY self-referential type whatever its members are - and where the safe answer is "keep the handle", every call taking such a type leaks one.

**Why**: The V8 binding keeps the current context's Global for the call when `interface.typeRetainsContext` says an argument type may make the engine keep it - an allowlist whose default is "retains", because the wrong answer the other way was a use-after-free twice. The walk recursed through dictionaries, and a depth cap of eight dictionaries stopped it on a dictionary that contains itself. A boxed member (a pointer to the dictionary itself, codegen's `boxed_members`) was not on the allowlist either: an unknown pointer.

**What Happened**: GitHub #194: every InstallEvent.addRoutes() leaked one 16-byte Global<Context> (leaks --atExit: 1, 2, 3 ROOT LEAKs for 1, 2, 3 service-worker installs on real sites). add_routes.zig looked guilty - it takes the current realm - but its `engine.currentRealm()` disposes. The argument type (RouterRule or sequence<RouterRule>) answered "retains" twice over: RouterCondition's `not: ?*const RouterCondition` was an unknown pointer, and its recursion (`or`, `not`) reached the cap. An existing pin asserted the cap's answer for nine inert nested dictionaries.

**Fix**: (1) A boxed dictionary is walked as its dictionary (conv.fromV8Value converts it as one, into a box). (2) The walk carries the dictionaries it is inside, and a dictionary met again answers "inert" at that point: whether a retaining type is reachable through the members is decided by simple paths, so the least fixed point is exact and the walk ends without a cap. The default stays "retains"; pins: the boxed/recursive shape and the real addRoutes argument inert, a recursive dictionary with an unknown member still retains, depth alone decides nothing (tests/v8/retention_predicate_test.zig).

**Takeaway**: **When a recursive predicate needs to stop on cycles, detect the cycle - never cap the depth with the "safe" answer: for a gate whose safe answer keeps a resource, the cap is a per-call leak for every recursive type, and the type that leaks is never the one you were thinking of.**
