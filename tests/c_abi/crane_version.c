/*
 * libcrane's version call, from C (GitHub #492): this translation unit is
 * compiled by a C compiler against the header a libcrane release ships,
 * include/crane.h, and linked against the library's own export, so a
 * declaration with no export behind it (include/whatwg.h's
 * whatwg_version_string() had none) fails the link, and a mismatched one
 * fails the compile. src/lib_exports.zig's test calls it and holds the
 * answer to build.zig.zon's .version (the lib-exports suite).
 */
#include "crane.h"

const char *crane_c_abi_version(void) { return crane_version(); }
