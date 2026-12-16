# Codegen: Naming a translated header's extern function at comptime links against it in a Debug build

**Date**: 2026-12-16
**Lesson**: Reflecting over a translate-c module's declarations - even `@TypeOf(@field(C, name))` to skip the functions - makes a Debug build's debug information reference every `extern fn` it touched, and the link then fails on each one nothing defines.

**Why**: GitHub #521's ABI check reads what include/crane.h declares from translate-c's output (`b.addTranslateC`), so no list of names is kept by hand. Classifying each declaration means looking at its type, and the translated header's functions are `pub extern fn crane_*`. Zig analyses the function to answer the type, and the self-hosted backend's debug information for that analysis names the symbol: `error: undefined symbol: crane_version ... referenced by c_abi_view.o:.debug_info`, twenty times, in a generator that never calls one.

**What Happened**: tools/c_abi_view.zig first iterated the translated module directly - in its generator (main) and in its comparison test. The generator does not link libcrane, and the comparison test must not (it is the cheap check in `zig build test`, compiling no engine). Both failed to link.

**Fix**:
1. The generator - the one place that must classify every declaration - is built with `.strip = true`: no debug information, nothing references the functions.
2. The generator writes, beside the C view, a Zig file of the names it holds by kind (`crane_abi_names.zig`: `layouts`, `scalars`, `constants`), and the comparison test iterates those lists, so it names only types and constants of the header (`@field(C, name)` on a struct or an integer is free).
3. A fake header in a unit test defines its function (`pub fn ... callconv(.c)`) rather than declaring it `extern`.

**Takeaway**: **Reflect over a translated C header only where nothing debug-built links the result, or hand the names on as data; a comptime glance at an `extern fn` is a link-time reference.**
