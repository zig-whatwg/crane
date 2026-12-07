# Workflow: A module every file imports must reach every compile, not only the graph

**Date**: 2026-12-07
**Lesson**: When every Crane file starts importing a new module, add the import to every module object that compiles those files, not only to the modules addCraneModules returns. Test executables, platform conformance bindings, kit test parts and retained legacy roots each build their own module objects from the same src/ files. Zig 0.17 also rejects two habits that compiled under older versions: `_ = err;` on an error value, and comparing an optimize mode with `.ReleaseSafe`.

**Why**: Zig resolves `@import("name")` against the module that compiles the file, so one file has as many import tables as the modules that include it. In Crane those include:
- each graph's own modules;
- `platform_build.binding` per conformance platform, and the kit parts' own test executables;
- the retained old-platform test's `src/platform/root.zig` and `src/fetch/retained_network_root.zig`;
- fixtures built in their own optimize mode.

A walk over the import tables reachable from `whatwg` misses every module no root imports (webdriver, devtools) and every module made outside addCraneModules.

**What Happened**:
- **The walk.** Lane assert1 (#180) added `invariant` (src/base/invariant.zig) and walked the graph from whatwg, the engine adapter and the impls. The production runner and the release console built.
- **The first test gate.** At 136db3fda, `zig build test` failed in 19 steps: "no module named 'invariant' available within module 'webdriver'", and the same error in 'kit_posix', 'kit_sfnt', 'kit_sqlite' and 'kit_inflate' (and in their own test roots, as 'root'). These were the conformance bindings and kit test parts, made outside addCraneModules.
- **The fix.** The walk now starts from every field of addCraneModules' result. The conformance loop walks each binding's facade and kit test parts with the testing graph's module, and batch 2 gave the retained old-platform root the same.
- **Zig 0.17, error values.** `inline fn unexpectedFast(err: anyerror, ...) noreturn { _ = err; unreachable; }` failed with "error set is discarded". Naming the parameter `_` is the form that compiles.
- **Zig 0.17, optimize modes.** `std.builtin.OptimizeMode` is `std.lang.Optimize`, whose fields are `.debug`, `.safe`, `.fast` and `.small`; `ReleaseSafe` is only a deprecated declaration. `.optimize = .ReleaseSafe` still works as a declaration literal, but `mode == .ReleaseSafe` fails: "no field named 'ReleaseSafe' in enum 'lang.Optimize'".

**Fix**:
1. For a module every file will import, add it to every module object of every compile, not to a hand list. build.zig `importInEveryModule(b, roots, name, module)` walks import tables from the roots it is given and skips modules not rooted under src/. Give it every graph field, every binding build.zig makes for tests, and every legacy root.
2. Before converting files, list the compiles that include each file. A file reached by path from a root outside the graph (src/platform/root.zig's 61 files) waits until that root has the import.
3. Prove it with a whole `zig build test`, not with the console or the runner. Those two compile only the graph.
4. In Zig 0.17, name an unused error parameter `_`, and compare optimize modes with `.safe` and `.fast`.

**Takeaway**: **A file is compiled by every module that includes it; an import added to the graph alone breaks the compiles the graph does not own. Only the whole test build shows them.**
