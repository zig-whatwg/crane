# Codegen: An options step imported twice is two modules - share one

**Date**: 2026-12-15
**Lesson**: Each `Module.addOptions(name, options)` makes a new module of the same generated file, and Zig refuses a compilation that reaches one file through two modules; give every importer the one module `options.createModule()` returned.

**Why**: `std.Build.Module.addOptions` is `addImport(name, options.createModule())`, and `Step.Options.createModule` creates a fresh module each call (lib/std/Build/Step/Options.zig in the pinned 0.17 toolchain). Two of them are two modules rooted at the same `options.zig`. As long as only one of them is ever analyzed in a compilation nothing happens; the moment two importers in one compilation both read it, the build fails with `options.zig:1:1: error: file exists in modules 'build_options0' and 'build_options'`.

**What Happened**: lane rel01 gave Crane's version to fetch, webdriver and libcrane by adding `addOptions("build_options", build_options)` to each, beside devtools' own `addOptions` and the engine adapter's (offered by name). Devtools had imported build_options for months without trouble because nothing else in a devtools compilation read the engine's copy; with fetch and devtools both reading their own copies, every compilation of the full graph (src-fetch, src-devtools, the CLI, lib-exports, the runners) failed with the error above, and the first red run showed compile errors where assertion failures were expected.

**Fix**: create the module once beside the options step (`const build_options_module = build_options.createModule();`), carry it in the graph's config (`ModuleConfig.build_options_module`), and `addImport("build_options", config.build_options_module)` everywhere - the engine adapter's offered imports included. Options added to the step after `createModule` are still in the file: it is written when the build runs.

**Takeaway**: **One options step, one module: call `createModule()` once and share it; never `addOptions` the same step into two modules that can meet in a compilation.**
