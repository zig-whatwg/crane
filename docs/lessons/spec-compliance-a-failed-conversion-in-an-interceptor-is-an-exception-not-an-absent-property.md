# Spec Compliance: A failed conversion in an interceptor is an exception, not an absent property

**Date**: 2026-11-30
**Lesson**: A V8 property interceptor that answers "not intercepted" (`kNo`) when it cannot convert its value - a platform object whose wrapper could not be recorded - does not fail the lookup: V8 goes on to the ordinary lookup, and a supported index or name reads as `undefined`. A failed conversion must throw and answer `kYes`.

**Why**: WebIDL's legacy platform object algorithms (3.9.1 [[GetOwnProperty]], 3.9.2 [[Get]]) say a supported index's value is the indexed property getter's result converted to a JavaScript value; a conversion that throws is the operation's abrupt completion. `kNo` means "this interceptor has nothing to say about the property", not "error": V8 then reads the holder's own properties and its prototype chain, where an index or a named-element name is not found. The answer looks like a missing property - `rules.length` is 2 and `rules[0]` is `undefined` - so the failure is invisible to script and to tests that check only for exceptions. Blink converts under the getter's ExceptionState and returns its exception (bindings/scripts/bind_gen/interface.py, make_indexed_property_getter_callback).

**What Happened**: Lane traceerr1 (queue 90's wrong-value class) found three bindings that dropped a failed conversion: the indexed getter interceptor (`convertSpecialResult(...) catch return .kNo`, src/runtime/engines/v8/interface.zig), a collection entry's platform object (`collectionValueToV8`, which returned null as if absent) and the Window's named properties (window_properties.zig getNamed / describeNamed). tests/v8/traceerr1_wrong_value_test.zig made the realm cache's inserts fail and read a CSSRuleList index whose rule object was not wrapped yet: at the base, "rules[0], whose rule could not be wrapped, read as absent with rules.length 2". engine.sameValue had a cousin of the bug: it wrapped both platform objects to compare their handles, and a failed wrap answered false for an object compared with itself.

**Fix**:
1. In an interceptor, a conversion's failure throws its error (`throwSpecialOperationError` / `conv.throwWebIDLError` unless the exception is already pending) and returns `.kYes`: the property was intercepted, and its [[Get]] threw.
2. A helper that returns `?*v8.Value` for "no value" must not use null for "failed": throw and let its callers return with the exception pending, or return an error.
3. Compare two platform objects by instance (`a.instance == b.instance`), never by making wrappers to compare.

**Takeaway**: **In a V8 interceptor `kNo` means "not mine", never "failed": a failed conversion throws and answers `kYes`, or script reads a supported property as absent.**
