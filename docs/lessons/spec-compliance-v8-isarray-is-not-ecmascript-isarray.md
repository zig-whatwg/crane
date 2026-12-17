# Spec Compliance: V8's Value::IsArray is not ECMAScript IsArray, and an engine's own serializer is not the spec

**Date**: 2026-12-16
**Lesson**: V8's `Value::IsArray` answers the Array exotic object alone; ECMAScript IsArray looks through proxies (and throws for a revoked one), so a spec step that says IsArray needs the proxy walk, and an engine's built-in serializer that uses `IsArray` is evidence of what Chrome does, not of what the spec says.

**Why**: Spec algorithms that pick a branch by "IsArray(value)" (WebDriver BiDi "serialize as a remote value" step 6, structured cloning, JSON.stringify) mean the abstract operation. V8's API predicates are internal-slot checks: `IsArray` is JSArray, `IsNativeError` is [[ErrorData]], `IsGeneratorObject` covers async generators too.

**What Happened**: Lane rv1 (GitHub #536) made the host API's evaluate results every BiDi RemoteValue production. Chrome's deep serializer (V8 src/inspector/v8-deep-serializer.cc) tests `v8::Value::IsArray` before `IsProxy`, so a Proxy of an Array is `{"type":"proxy"}` in Chrome, while the spec's IsArray makes it an array - and Vue's reactive arrays are exactly such proxies. The spec's IsArray also throws for a revoked proxy, which the spec did not account for (w3c/webdriver-bidi#1238), nor for toISOString throwing on an invalid Date (#1237).

**Fix**: engine.objectKind computes IsArray in the adapter (`v8_Value_ObjectKind`: walk `Proxy::GetTarget` while the proxy is not revoked, then `IsArray`), and a revoked proxy is reported as a proxy; both departures are recorded in docs/deviations.md.

**Takeaway**: **When a spec says IsArray, walk proxies yourself; when a browser's serializer disagrees with the spec, read which predicate it calls before calling its answer the browsers' behaviour.**
