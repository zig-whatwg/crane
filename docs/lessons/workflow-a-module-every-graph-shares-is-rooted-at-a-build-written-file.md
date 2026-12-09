# Workflow: A module every graph shares is rooted at a file the build writes, never at one in src/

**Date**: 2026-12-08
**Lesson**: A module that build.zig hands to several module graphs at once (the products' startup data, which every products graph's browser module imports) cannot be rooted at a file under `src/`. Root it at a copy the build writes (`b.addWriteFiles().addCopyFile(...)`), as an options module is generated.

**Why**: `importInEveryModule` (build.zig, queue 273) walks every module a graph reaches and gives each one rooted at a file of this build under `src/` that graph's own `invariant` module. A module two graphs share is reached by both walks, and the second finds it already importing another `invariant`. It panics, because in a compile that reaches both graphs the one file would be two modules. Options modules, translate-c output and other generated roots are skipped.

**What Happened**: Lane snap1 (GitHub #211) built the engine's snapshot into every program through one module, `engine_build.ProductStartup`, rooted at `src/runtime/engine_startup_data.zig` and shared by the shared graph and both runner graphs. The first `zig build test` on chat2 ended in the configure, before anything compiled: `panic: importInEveryModule: src/runtime/engine_startup_data.zig already imports another "invariant" (a module shared between two graphs?)`, from `runnerGraph` -> `addCraneModules`.

**Fix**:
1. Keep the source a real file under `src/`, so it is read, formatted and linted like the rest.
2. Root the module at a copy: `const root = b.addWriteFiles().addCopyFile(b.path("src/runtime/engine_startup_data.zig"), "engine_startup_data.zig"); b.createModule(.{ .root_source_file = root })`. A generated root is not one of any graph's `src/` modules.
3. Give the shared module only imports that are the same in every graph (here its facts options module and the embedded blob). It may not import `invariant` or any other per-graph module.

**Takeaway**: **A module two graphs share is a generated module: copy its root, and let it import nothing that is per graph.**
