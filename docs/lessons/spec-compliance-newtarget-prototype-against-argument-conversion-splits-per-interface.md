# Spec Compliance: When NewTarget.prototype is read against argument conversion, browsers split per interface

**Date**: 2026-12-11
**Lesson**: Whether a constructor reads NewTarget.prototype before or after it converts its arguments is decided by each browser per interface, not once per engine, so probe every interface a test pins before one order is written down for all of them.

**Why**: WebIDL's interface object steps convert the arguments first (step 7, overload resolution, which runs dictionary getters and sequence iterators) and only then internally create the object (step 8, `Get(NewTarget, "prototype")`). Engines that build a constructor natively often take the derived map or structure first, and they do not do it the same way for every interface. A test written against one engine's order, or a design that applies one order to a family of constructors, pins that engine, not the browsers.

**What Happened**: Crane's WebAssembly construct adapter (v8_wrapper.cpp WasmConstructorConstruct, Codex row 116) read NewTarget.prototype before calling V8's constructor for Module, Instance, Memory, Table, Global and Exception alike, and crane/wj1-exception-order.html and the native wj1 test pinned "prototype, traceStack" for Exception: V8's order, with no browser evidence recorded. Lane conf4 (GH #246) probed Reflect.construct with a Proxy NewTarget that logs its `prototype` Get, against descriptor getters and a payload iterator:
- Exception: Firefox 161 payload, traceStack, prototype; Safari payload, prototype (no traceStack); Chrome 157 prototype first.
- Memory, Table, Global: Chrome 157 and Safari prototype first; Firefox 161 the descriptor first.
- Tag: Firefox and Safari the descriptor first; Chrome prototype first, and it ignores the custom prototype.

So golden rule 2's majority is the spec for Exception and Tag but not for Memory, Table and Global. One rule for the family would have broken one side.

**Fix**: For Exception only, the adapter now calls the native constructor (V8 converts the payload and options) and captures the stack first, then makes the one `prototype` Get ([ruling conf4-2], 70b4a2311). Memory, Table and Global keep prototype first. The tests pin each interface's order with the probe cited.

**Takeaway**: **Probe the NewTarget.prototype order per interface (a Proxy NewTarget logging its Get, plus a getter in every converted argument) in all three browsers. A family of constructors can split, and a test that pins one order for the family pins one engine.**
