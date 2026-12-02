# Codegen: A [Default] operation is the binding's - read each value through its getter

**Date**: 2026-12-01
**Lesson**: WebIDL's default toJSON steps were a generated struct that every impl filled by hand, so 38 impls kept copies of their getters (22 of them NotImplemented stubs), and ancestors without a [Default] toJSON leaked their attributes in.

**Why**: The steps are mechanical - pop the inheritance stack, keep only interfaces that DECLARE a [Default] toJSON, take each exposed JSON-typed attribute's getter steps - but the VALUE is not: a getter's conversion, ownership release, [SameObject] edge and isolated-world crossing all live in the binding's getter path. A struct the impl fills has none of them, so each copy drifts (PerformanceResourceTiming hard-coded workerRouterEvaluationStart = 0) and every JSValue member needs its own ownership rule.

**What Happened**: Queue 44 (lane codegen1). The impls returned XToJSON structs; collectToJSONAttributes walked every ancestor (DigitalCredential got Credential's id and type; Chrome's DigitalCredential::toJSON gives {protocol, data}); nothing checked exposure (performance.toJSON() in a worker kept the Window-only timing and navigation; all three browsers give only timeOrigin there).

**Fix**: As WebKit (CodeGeneratorJS.pm GenerateDefaultToJSONOperationDefinition) and Gecko (Codegen.py CGCollectJSONAttributesMethod) do: codegen writes `default_to_json`, the (identifier, owner interface, getter) list in the steps' order; the binding (interface.zig `defaultToJson`) checks each attribute's exposure in the object's realm, calls the owner's generated getter, converts and releases with the getter path's own functions (binding_plumbing.getterResultValue / releaseGetterResultValue / freeGetterResult - split out of finishGetter first, as a pure extraction), draws the [SameObject] edge, and CreateDataProperty's it, key made first. The impls' call_toJSON and the struct conversion went.

**Takeaway**: **When the spec defines an operation in terms of other members' getter steps, generate the list and let the binding run each member's own getter path; never have codegen or impls rebuild the values beside it.**
