# Codegen: A typedef'd sequence argument was bound as a variadic

**Date**: 2026-12-05
**Status** (2026-12-18, GitHub #505): superseded. A sequence argument, direct or through a typedef, is now `[]const T`, which the binding converts in its place in the argument list; codegen's `sequence_arguments` and `constructor_sequence_arguments` tables tell the binding which slice parameters are sequences, so the variadic reading this lesson worked around no longer applies and the takeaway's "must reach it as a JSValue" no longer holds. The trap that remains is a slice parameter missing from those tables (tests/codegen/seq1_sequence_arguments_test.zig, clip1_typedef_sequence_argument_test.zig).
**Lesson**: Codegen typed an operation argument of a typedef'd sequence (`write(ClipboardItems data)`, `typedef sequence<ClipboardItem> ClipboardItems`) as the typedef's Zig slice, and the V8 binding reads every slice parameter as a variadic, so every call rejected TypeError before the impl ran.

**Why**: A direct `sequence<T>` argument is emitted as `runtime.JSValue` and converted by the impl (`engine.convertToSequenceOfPlatformObjects`, as AbortSignal.any does), precisely because `engines/v8/interface.zig` `isVariadicParam` takes any slice type (but `[]const u8` and a record) for `T...`. A typedef resolved past that rule to `typedefs.ClipboardItems = []const *runtime.Instance`. The return side had the same hole and was fixed on 2026-10-04 (typedef_sequence_return_test.zig); the argument side was never looked at, because no implemented operation took one.

**What Happened**: Lane clip1 (GitHub #125) implemented navigator.clipboard. writeText and readText worked; `navigator.clipboard.write([item])` and even `write([])` rejected a bare "TypeError" - with or without user activation, where every other precondition rejected NotAllowedError. A `std.log.warn` at the top of `Clipboard.call_write` never printed: the binding's argument conversion threw. Reading the method callback showed the variadic branch: the Array was converted as ONE ClipboardItem.

**Fix**:
1. writer.zig `writeOperationDelegate`: a non-variadic argument whose typedef aliases a sequence, FrozenArray or ObservableArray (`TypeRegistry.aliases_array`) is `runtime.JSValue`, as the return side.
2. The impl converts it (`engine.convertToSequenceOfPlatformObjects`) and brand-checks each element through the owner's hook.
3. Regenerate, and check that only the intended interface changed (here one line of src/webidl/interfaces/Clipboard.zig; every other generated file's sha256 matched).
4. tests/codegen/clip1_typedef_sequence_argument_test.zig pins it.

**Takeaway**: **When a binding call fails before the impl with a bare TypeError, check how codegen typed the argument: a slice parameter is a variadic to the binding, so any sequence - direct or through a typedef - must reach it as a JSValue.**
