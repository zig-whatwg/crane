# Testing: A test-only type that still exists in a release build renumbers Zig's generic names and moves its loaded bytes

**Date**: 2026-12-14
**Lesson**: A probe gated on `builtin.is_test` can still change a release binary when the release build creates a type for it, even an empty one. Every new interned type shifts the `__func_N` numbers Zig gives generic instances. Those names appear in invariant messages in `.rodata`, so `.rodata`, `.data`, `.got` and `.text` all differ. Choose the probe's type inside the field (`if (builtin.is_test) T else void`) and make every call conditional on `comptime builtin.is_test`.

**Why**:
- **Where the names live.** `invariant.assert` embeds its site's `@src()` in a comptime message, and that includes `fn_name`. A generic instance's `fn_name` carries a number, as in `getterResultValue__func_55038`.
- **What moves the number.** Zig numbers instances in the order it interns things, so one more type interned anywhere before them renumbers them. The strings change, the pointers to them in `.data` and `.got` change, and so do the instructions that load them.
- **What does not show it.** The sizes and the program headers stay the same, so only a byte comparison finds it.

**What Happened**: Lane flk441 (GH #441) added a test-only counter to DeferredTeardown.enterAlgorithm, which runs on every binding call. Merging without an A/B and a cost pair required the release repl's and wpt_runner's loaded bytes to equal the base's ([ruling flk441-1], in the [ruling build435-8] form).
- **The first check failed.** Built in the same mirror, w7-l, at the same flags, .text, .rodata, .data, .data.rel.ro, .got and malloc_hook all differed, although no probe code was in them.
- **The cause, from the bytes.** A section diff showed the .rodata strings `... in getterResultValue__func_55038` against `__func_53706`. The .data and .got differences were pointers to such strings.
- **A first false lead.** Built in a different mirror, the base's binaries also differed by embedded paths (`crane-caches/<mirror>` 35 times). That is why both builds must come from one mirror ([ruling build435-6]). The path difference was not this cause, though: base builds from two mirrors had identical .text, .rodata and .data hashes.
- **The scratch program.** It was compiled on the pinned Zig (0.17.1-dev+77c319a0f0, ReleaseSafe) and prints two generic instances' `@src().fn_name`. Base: `gen__func_666 gen__func_667`.

  | Variant | Names |
  |---|---|
  | a used decl `P = if (is_test) struct {...} else struct {}` as a field's type | shift by 1 |
  | an `inline fn probe(comptime w: enum { asked, ended })` that is called | shift by 1 |
  | a field typed `if (@import("builtin").is_test) u64 else void` | no shift |
  | new unused decls and functions | no shift |
  | `const builtin = @import("builtin")`, with a `TeardownProbe = struct {...}` named only in the field's `is_test` branch | no shift |
  | a guard `comptime { if (!builtin.is_test) std.debug.assert(@sizeOf(@FieldType(S, "probe")) == 0); }` | no shift |
  | the same guard written with `@compileError` | no shift |
  | calls under `if (comptime builtin.is_test)` to a new function | no shift |

**Fix**:
1. The field: `probe: if (builtin.is_test) TeardownProbe else void = if (builtin.is_test) .{} else {},`. Do not write `Probe = if (is_test) struct {...} else struct {}`: an `else struct {}` is a new type in every release build.
2. The probe struct is a plain decl, named only in the field's test branch, so a release build never analyzes it.
3. No inline helper whose parameters make types (an anonymous enum, a struct) is called from release code. Call plain functions under `if (comptime builtin.is_test)`.
4. The size guard reads the field: `@sizeOf(@FieldType(Owner, "probe")) == 0`.
5. Do not move lines either. Keep each hunk line-neutral above any `@src()` site in the file, because the line number is in the message too.
6. Prove it on the binaries. Build the base and the tip in ONE mirror with the same flags, then compare every SHF_ALLOC section and the program headers (on Mach-O, every segment). A whole-file sha256 differs anyway, by debug sections and paths.

The existing task_sink.zig and native_timer.zig `Probe`s use the `else struct {}` form. They predate this check, so a release build interns one empty type for each.

**Takeaway**: **"Compiled out" is not "absent" for Zig: every type a release build interns renumbers the generic instance names in its messages. A test-only probe has to be invisible to release analysis (`if (builtin.is_test) T else void` in the field, calls under `comptime builtin.is_test`), and a byte comparison of loaded sections, base against tip from one mirror, is the proof.**
