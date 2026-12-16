# Workflow: A prefix rename of a C header can turn its include guard into another header's

**Date**: 2026-12-15
**Lesson**: Renaming a C API by swapping its prefix (`WHATWG_` to `CRANE_`) renames its include guards too, and a guard can land on a name another header already owns - then whichever header comes second compiles to nothing; give each renamed header a guard from its new file name, and test the headers included together in one translation unit.

**Why**: An include guard is an ordinary macro. `#ifndef WHATWG_H` / `#define WHATWG_H` in include/whatwg.h became `CRANE_H` under the prefix swap - include/crane.h's own guard. Both headers in one file and the second one's declarations silently vanish: the compile error names a missing function or type, far from the guard that hid it. Nothing about the renamed header is wrong on its own, so a test that includes only it passes.

**What Happened**: Lane rename3 (GitHub #519) renamed the platform backend's headers include/whatwg.h, whatwg_backend.h and whatwg_types.h to include/crane_platform*.h with sed: first the guards it named (`WHATWG_TYPES_H`, `WHATWG_BACKEND_H` to `CRANE_PLATFORM_*_H`), then `\bWHATWG_H\b`, then every `WHATWG_` to `CRANE_`. macOS's sed has no `\b`, so the guard rule matched nothing, and the general one made whatwg.h's `WHATWG_H` into `CRANE_H` - include/crane.h's guard. The lane's C test (tests/c_abi/crane_platform.c) includes crane.h and crane_platform.h in one translation unit on purpose; the guard was caught reading the renamed header before the first build. (Later in the same lane the user retired that platform API altogether, headers included; the trap stands for any renamed header.)

**Fix**: Name each renamed header's guard after its new file (`CRANE_PLATFORM_H`, `CRANE_PLATFORM_BACKEND_H`, `CRANE_PLATFORM_TYPES_H`), then grep every header of the API for its `#ifndef`/`#define` pair and check no two share one. Keep a C test that includes every public header of the product together (here crane.h beside crane_platform.h), so a collision fails as a missing declaration in CI rather than in an embedder's build.

**Takeaway**: **A mechanical rename renames guards too: derive each guard from the new file name, and compile all of a product's headers in one translation unit.**
