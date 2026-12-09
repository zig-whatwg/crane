# Codegen: An exposed stub is worse than an absent member

**Date**: 2026-12-08
**Lesson**: A member Crane does not implement is not exposed: an impl function whose whole body is `return error.NotImplemented;` counts as absent, so feature detection answers what a call would do.

**Why**: Every browser leaves a member it does not implement off the object (Blink [RuntimeEnabled], Gecko [Pref], WebKit [EnabledBySetting]). Pages feature-detect: `if ('getBattery' in navigator)`, `typeof ctx.translate === 'function'`. A member that is present but throws "This feature is not yet implemented" (or a getter that reads undefined) makes the page take the "supported" branch and then fail - worse than both working and being absent. On 2026-12-08 every error Airbnb, vercel.com and the YouTube and NYT players logged in Crane was one of these, and 3,033 impl functions were such stubs.

**What Happened**: The impl template codegen writes for a new interface (impls_tmp/) gives every member a NotImplemented body, and the bindings bound every function the impl declared, so each template member a lane copied in was exposed on day one. "Mock it with a TODO" (golden rule 5) had been applied to members script can see.

**Fix** (GH #216, lane expose1):
1. Every generated module declares `implemented`: per member function, `@hasDecl(XImpl, "get_x")`, `true` for steps the generated file writes itself (event handlers, reflection, [PutForwards]/[Replaceable]/[LegacyLenientSetter] setters), the mixin module's answer for an included member.
2. Codegen reads the hand-written impls (src/webidl/codegen/stubs.zig, std.zig.Ast) and writes `false, // XImpl.get_x is a NotImplemented stub` for a whole-body stub. A writable attribute with a stub half is hidden whole; a stub overload throws the no-match TypeError; a stub constructor makes the interface "Illegal constructor"; an event handler or reflected attribute whose impl accessor is a stub runs HTML's own steps.
3. Every Meta table goes through `webidl.exposure` (src/webidl/exposure.zig), so the template installation, the snapshot's external references and the namespace binding all read one filtered table.
4. The stubs stay in the source. Implementing one = write its body, `zig build codegen -- --dest-root src/webidl/`, commit both; `zig build codegen-check` (part of `zig build test`) refuses a commit that forgets the regeneration (tests/codegen/expose1_backfill_test.zig pins it).

**Takeaway**: **Not implemented means not exposed. Never give script a member whose only behaviour is to throw "not implemented"; a TODO is for internal dependencies, and an unimplemented member is one with no implementation - which codegen reads, so backfilling it is writing the body and regenerating.**
