//! The build side of kit/sqlite (src/platform/kit/kit_build.zig): SQLite,
//! compiled from the amalgamation of the release build.zig.zon pins
//! (`.sqlite`: sqlite.org's sqlite-autoconf tarball, whose SHA3-256 is the
//! one sqlite.org's download page publishes) and linked statically into
//! every graph that binds a platform with a profile directory.
//!
//! Why not the system's libsqlite3, which macOS and most Linux systems ship:
//! the user's definition of the shipped binary (2026-11-26), "Default build
//! of crane bin should include all external libs statically compiled into
//! crane". Linked from the system, the 2026-11-27 nightly loaded
//! libsqlite3.so.0 / /usr/lib/libsqlite3.dylib on all four targets, so it
//! needed a sysroot to link for linux-arm64 and a distribution's package to
//! start, and the profile store's SQLite was whichever version the machine
//! had. Chrome builds its own SQLite the same way (chromium/src
//! third_party/sqlite/BUILD.gn, `chromium_sqlite3`, at 1b3e08dd6212, read
//! 2026-11-27) - everywhere but iOS.
//!
//! The compile-time options are the few that change what kit/sqlite gets,
//! each Chromium's (sqlite_common_configuration_flags.gni and BUILD.gn at the
//! same revision) - not Chromium's whole set, some of which would change the
//! store's behaviour (SQLITE_DEFAULT_LOCKING_MODE=1 is exclusive locking,
//! which would shut out the readers kit/sqlite opens beside a writer):
//!   SQLITE_THREADSAFE=1            serialized: a store's connections are
//!                                  used from several threads (SQLite's
//!                                  default too)
//!   SQLITE_DEFAULT_FILE_PERMISSIONS=0600  a profile's databases are the
//!                                  user's alone
//!   SQLITE_OMIT_LOAD_EXTENSION     no run-time extension loading: nothing
//!                                  dlopen()s into a Browser's store
//!   SQLITE_OMIT_SHARED_CACHE       kit/sqlite opens private connections
//!   SQLITE_MAX_WORKER_THREADS=0    no helper threads of SQLite's own
//!   SQLITE_TEMP_STORE=3            temporary data in memory only (the store
//!                                  also asks for it: PRAGMA temp_store)
//!   HAVE_USLEEP=1, USE_PREAD=1     POSIX: a busy wait sleeps in microseconds,
//!                                  not whole seconds, and reads and writes
//!                                  go through pread/pwrite
//!
//! SQLite is in the public domain (sqlite.org/copyright.html); it is listed
//! in THIRD_PARTY_NOTICES.md with its version.
//!
//! Run by `zig build`'s configure step, not compiled into Crane: std and
//! build files only.
const std = @import("std");
const kit_build = @import("../kit_build.zig");

/// The words that name this part's library (kit_build.lint_words).
pub const words = [_][]const u8{"sqlite"};

/// The version build.zig.zon's `.sqlite` is; tests/linked_libraries asks the
/// linked library for it (sqlite3_libversion). Bump with the pin.
pub const version = "3.54.1";

/// Chromium's options that kit/sqlite's behaviour depends on (see above).
const defines = [_][2][]const u8{
    .{ "SQLITE_THREADSAFE", "1" },
    .{ "SQLITE_DEFAULT_FILE_PERMISSIONS", "0600" },
    .{ "SQLITE_OMIT_LOAD_EXTENSION", "1" },
    .{ "SQLITE_OMIT_SHARED_CACHE", "1" },
    .{ "SQLITE_MAX_WORKER_THREADS", "0" },
    .{ "SQLITE_TEMP_STORE", "3" },
    .{ "HAVE_USLEEP", "1" },
    .{ "USE_PREAD", "1" },
};

/// SQLite as a static library for `target`, in `optimize` with
/// `sanitize_c` (null: Zig's default for the mode), as every kit library is
/// built: one artifact per graph (curl/curl_build.zig copyCLibrary says why
/// they are never shared). Null until the lazy dependency is fetched.
pub fn buildSqlite(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode, sanitize_c: ?std.zig.SanitizeC, prepare: ?kit_build.PrepareC) ?*std.Build.Step.Compile {
    const upstream = b.lazyDependency("sqlite", .{}) orelse return null;
    const lib = b.addLibrary(.{
        .name = "sqlite3",
        .linkage = .static,
        .root_module = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true }),
    });
    if (sanitize_c) |sanitizer| lib.root_module.sanitize_c = sanitizer;
    for (defines) |define| lib.root_module.addCMacro(define[0], define[1]);
    // The tarball's one top-level directory (sqlite-autoconf-3540100/) is
    // stripped when the package is unpacked: the amalgamation is at its root.
    lib.root_module.addCSourceFiles(.{
        .root = upstream.path("."),
        .files = &.{"sqlite3.c"},
        .flags = &.{"-std=c99"},
    });
    lib.installHeader(upstream.path("sqlite3.h"), "sqlite3.h");
    if (prepare) |p| p.module(lib.root_module);
    return lib;
}

test "the options are Chromium's that the store depends on, and never its exclusive locking" {
    for (defines) |define| {
        try std.testing.expect(!std.mem.eql(u8, define[0], "SQLITE_DEFAULT_LOCKING_MODE"));
    }
    try std.testing.expectEqualStrings("SQLITE_THREADSAFE", defines[0][0]);
    try std.testing.expectEqualStrings("1", defines[0][1]);
}

test "the pinned version is the one build.zig.zon's tarball holds" {
    // sqlite-autoconf-3540100.tar.gz: 3.54.1 in sqlite.org's file naming
    // (X, YY, ZZ, 00).
    try std.testing.expectEqualStrings("3.54.1", version);
}
