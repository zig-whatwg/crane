# Workflow: A signature change's red and green cover only the files you ran

**Date**: 2026-12-07
**Lesson**: When a change gives a public function a new parameter, grep src/, tests/ and tools/ for every caller of it before the first gate, and compile the test steps those callers are in (`zig build test -Dspec=<dir> -Dtest-file=<file>`): a red/green run of your own test files compiles only the executables they are in.

**Why**: Each tests/ directory is one executable, and `-Dtest-file` builds a file alone. A green run of the new test files proves they pass; it says nothing about another file in the same directory that calls the changed function. Only the full gate compiles every executable, and a compile error there costs a whole gate run on a congested pool.

**What Happened**: Lane pages2 (GitHub #119) gave dom.style.engine.fontStyleForText a first parameter, the rendering step's shared selection (`?*ResourceSelection`). Reds and greens of its two new files passed on both OSes. The macOS gate then failed to compile tests/html: style_resource_lifetime_test.zig called `fontStyleForText(node)` at two sites. Renaming the new variant instead (fontStyleForTextIn) would have kept the old callers compiling, but tools/lint_held_style.zig checks calls by their exact names (fontStyleForText, fontStyleForControl), so the font pass's call would have left the lint.

**Fix**:
1. List what the change's signatures touch: `git diff main -- src | grep '^[-+]pub fn'`, and every private function whose parameters changed.
2. For each name, `grep -rn '\bname(' src tests tools` - include string-fed lint tests, which compile nothing but name the function.
3. Update every caller in the same commit (ask for the files you do not hold), and compile the steps that contain them before queuing a gate.
4. Before renaming to dodge callers, check the lints that match functions by name (lint_held_style's `hold_functions`).

**Takeaway**: **A red and a green of your own files are not a compile of the tree: grep every caller of each changed signature and build their test steps before the first gate.**
