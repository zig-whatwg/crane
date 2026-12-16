//! tools/release/notices.zig: THIRD_PARTY_NOTICES.md covers everything a
//! release links. Every program and library asset ships LICENSE and
//! THIRD_PARTY_NOTICES.md beside what it carries (tools/release/package.zig
//! `assetEntries`), so the notices file is how a binary meets each bundled
//! library's terms: its copyright lines and its license's full text, since
//! nothing else of the library's tree ships (the user's 0.1 release,
//! 2026-12-15; a file "kept beside" a source file in this repository reaches
//! no one who downloads a release).
//!
//! `linked` is the list: each library, data set and runtime part a 0.1
//! build compiles in or links - build.zig.zon's packages, V8 and what its
//! static archive bundles (read from the archive's own link inputs and its
//! source tree's README.chromium / README.v8 metadata), the Rust standard
//! library and the crates librust_v8.a carries, the Zig runtime parts, and
//! the data Crane embeds - with the license texts its entry must point to.
//! `check` holds THIRD_PARTY_NOTICES.md to it:
//!   - every package build.zig.zon names is in `linked` or in `not_linked`
//!     with its reason, so a new dependency fails until it is listed;
//!   - every `linked` entry has a `### <name>` section under
//!     "## Compiled into Crane" that names each of its licenses' titles;
//!   - every license it names has a `### <letter>. <title>` section under
//!     "## License texts" holding that license's own words (`marker`).
//! tests/release/notices_test.zig runs it on the real files. std only.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// A license text the notices carry: the title its `### <letter>. <title>`
/// heading ends with, and a phrase only that license's own text has.
pub const License = struct {
    title: []const u8,
    marker: []const u8,
};

/// One library, runtime part or data set a release compiles in or links.
pub const Dependency = struct {
    /// Its `### <name>` heading under "## Compiled into Crane".
    name: []const u8,
    /// Its name in build.zig.zon's `.dependencies`, when it comes from there.
    zon: ?[]const u8 = null,
    licenses: []const License,
    /// The components of V8's license manifest (tools/release/engine_licenses.txt)
    /// this entry covers, by their `component` directory.
    v8: []const []const u8 = &.{},
};

/// A build.zig.zon package no release compiles in, and why.
pub const NotLinked = struct {
    zon: []const u8,
    why: []const u8,
};

pub const licenses = struct {
    const mit_marker = "Permission is hereby granted, free of charge";
    const bsd_marker = "Redistribution and use in source and binary forms";
    const zlib_marker = "This software is provided 'as-is'";

    pub const apache = License{ .title = "Apache License 2.0", .marker = "TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION" };
    pub const llvm = License{ .title = "LLVM's LICENSE.TXT: Apache License 2.0 with LLVM Exceptions", .marker = "---- LLVM Exceptions to the Apache 2.0 License ----" };
    pub const unicode = License{ .title = "Unicode License V3: ICU's LICENSE", .marker = "UNICODE LICENSE V3" };
    pub const mpl = License{ .title = "Mozilla Public License 2.0", .marker = "Mozilla Public License Version 2.0" };
    pub const cc0 = License{ .title = "CC0 1.0 Universal: SipHash's LICENSE", .marker = "CC0 1.0 Universal" };
    pub const boost = License{ .title = "Boost Software License 1.0: Dragonbox's LICENSE-Boost", .marker = "Boost Software License - Version 1.0" };
    pub const unlicense = License{ .title = "The Unlicense: memchr's UNLICENSE", .marker = "This is free and unencumbered software released into the public domain" };
    pub const curl = License{ .title = "curl's COPYING", .marker = "COPYRIGHT AND PERMISSION NOTICE" };
    pub const ijg = License{ .title = "The IJG License: libjpeg-turbo's README.ijg", .marker = "The authors make NO WARRANTY or representation" };
    pub const libjpeg_turbo = License{ .title = "libjpeg-turbo's LICENSE.md", .marker = "The Modified (3-clause) BSD License" };
    pub const zlib = License{ .title = "zlib's LICENSE", .marker = zlib_marker };
    pub const chromium = License{ .title = "BSD-3-Clause (The Chromium Authors), Chromium's `LICENSE`", .marker = bsd_marker };
    pub const nanosvg = License{ .title = "NanoSVG's LICENSE.txt", .marker = zlib_marker };
    pub const brotli = License{ .title = "Brotli's LICENSE", .marker = mit_marker };
    pub const expat = License{ .title = "Expat's COPYING", .marker = mit_marker };
    pub const nghttp2 = License{ .title = "nghttp2's COPYING", .marker = mit_marker };
    pub const fp16 = License{ .title = "FP16's LICENSE", .marker = mit_marker };
    pub const fast_float = License{ .title = "fast_float's LICENSE-MIT", .marker = mit_marker };
    pub const simdutf = License{ .title = "simdutf's LICENSE", .marker = mit_marker };
    pub const utf8_decoder = License{ .title = "The UTF-8 decoder's LICENSE", .marker = mit_marker };
    pub const core_maths = License{ .title = "core_maths' LICENSE", .marker = mit_marker };
    pub const libm = License{ .title = "libm's LICENSE.txt", .marker = mit_marker };
    pub const zig = License{ .title = "Zig's LICENSE", .marker = mit_marker };
    pub const musl = License{ .title = "musl's COPYRIGHT", .marker = "musl as a whole is licensed under the following standard MIT license" };
    pub const glibc_start = License{ .title = "The GNU C Library's start files: their notice", .marker = "permission to link the compiled version of this file" };
    pub const inspector_protocol = License{ .title = "inspector_protocol's LICENSE", .marker = bsd_marker };
    pub const devtools_protocol = License{ .title = "The DevTools protocol definitions' LICENSE", .marker = bsd_marker };
    pub const engine = License{ .title = "V8's LICENSE", .marker = "This license applies to all parts of V8 that are not externally" };
    pub const engine_bsd = License{ .title = "V8's LICENSE.v8", .marker = bsd_marker };
    pub const engine_strongtalk = License{ .title = "V8's LICENSE.strongtalk", .marker = bsd_marker };
    pub const engine_fdlibm = License{ .title = "V8's LICENSE.fdlibm", .marker = "Developed at SunSoft, a Sun Microsystems, Inc. business." };
    pub const valgrind = License{ .title = "Valgrind's LICENSE (valgrind.h)", .marker = bsd_marker };
    pub const rapidhash = License{ .title = "rapidhash's LICENSE", .marker = bsd_marker };
    pub const whatwg = License{ .title = "BSD-3-Clause and CC BY 4.0: the WHATWG standards", .marker = bsd_marker };
    pub const sqlite = License{ .title = "SQLite's blessing", .marker = "The author disclaims copyright to this source code" };
    pub const python = License{ .title = "Python's LICENSE: the PSF License Agreement", .marker = "PYTHON SOFTWARE FOUNDATION LICENSE VERSION 2" };
    pub const llvm_libc_legacy = License{ .title = "LLVM libc's LICENSE.TXT: its legacy University of Illinois/NCSA part", .marker = "University of Illinois/NCSA" };
};

const l = licenses;

/// Everything a 0.1 release compiles in or links, in the order of
/// THIRD_PARTY_NOTICES.md's "## Compiled into Crane". An entry's `.v8` names
/// the components of the engine's license manifest it covers (`checkV8`).
pub const linked = [_]Dependency{
    // build.zig.zon's packages, compiled from source by the kit's build files.
    .{ .name = "Brotli", .zon = "brotli", .licenses = &.{l.brotli} },
    .{ .name = "libjpeg-turbo", .zon = "jpeg", .licenses = &.{ l.libjpeg_turbo, l.ijg } },
    .{ .name = "NanoSVG", .zon = "nanosvg", .licenses = &.{l.nanosvg} },
    .{ .name = "Expat", .zon = "expat", .licenses = &.{l.expat} },
    .{ .name = "curl", .zon = "curl", .licenses = &.{l.curl} },
    .{ .name = "nghttp2", .zon = "nghttp2", .licenses = &.{l.nghttp2} },
    .{ .name = "Mbed TLS", .zon = "mbedtls", .licenses = &.{l.apache} },
    .{ .name = "BoringSSL", .zon = "boringssl", .licenses = &.{l.apache} },
    .{ .name = "SQLite", .zon = "sqlite", .licenses = &.{l.sqlite} },
    .{ .name = "zlib", .zon = "zlib", .licenses = &.{l.zlib} },
    // V8's static archives and what they bundle: tools/release/engine_licenses.txt.
    .{ .name = "V8", .licenses = &.{ l.engine, l.engine_bsd, l.engine_strongtalk, l.engine_fdlibm, l.valgrind }, .v8 = &.{ ".", "third_party/valgrind" } },
    .{ .name = "ICU", .licenses = &.{l.unicode}, .v8 = &.{"third_party/icu"} },
    .{ .name = "Abseil", .licenses = &.{l.apache}, .v8 = &.{"third_party/abseil-cpp"} },
    .{ .name = "Highway", .licenses = &.{l.apache}, .v8 = &.{"third_party/highway"} },
    .{ .name = "simdutf", .licenses = &.{l.simdutf}, .v8 = &.{"third_party/simdutf"} },
    .{ .name = "Chromium's zlib", .licenses = &.{ l.zlib, l.chromium }, .v8 = &.{"third_party/zlib"} },
    .{ .name = "inspector_protocol", .licenses = &.{l.inspector_protocol}, .v8 = &.{"third_party/inspector_protocol"} },
    .{ .name = "SipHash", .licenses = &.{l.cc0}, .v8 = &.{"third_party/siphash"} },
    .{ .name = "FP16", .licenses = &.{l.fp16}, .v8 = &.{ "third_party/fp16", "third_party/v8/codegen" } },
    .{ .name = "fast_float", .licenses = &.{l.fast_float}, .v8 = &.{"third_party/fast_float"} },
    .{ .name = "Dragonbox", .licenses = &.{l.boost}, .v8 = &.{"third_party/dragonbox"} },
    .{ .name = "rapidhash", .licenses = &.{l.rapidhash}, .v8 = &.{"third_party/rapidhash-v8"} },
    .{ .name = "The UTF-8 decoder", .licenses = &.{l.utf8_decoder}, .v8 = &.{"third_party/utf8-decoder"} },
    .{ .name = "LLVM libc's math", .licenses = &.{ l.llvm, l.llvm_libc_legacy }, .v8 = &.{"third_party/llvm-libc"} },
    .{ .name = "CPython's list sort", .licenses = &.{l.python}, .v8 = &.{"third_party/v8/builtins"} },
    .{ .name = "libc++ and libc++abi", .licenses = &.{l.llvm}, .v8 = &.{ "third_party/libc++", "third_party/libc++abi" } },
    // librust_v8.a: Temporal's Rust, ICU4X and Rust's standard library.
    .{ .name = "Temporal", .licenses = &.{l.apache}, .v8 = &.{ "third_party/rust/temporal_rs/v0_2", "third_party/rust/temporal_capi/v0_2", "third_party/rust/timezone_provider/v0_2" } },
    .{ .name = "ICU4X", .licenses = &.{ l.unicode, l.apache }, .v8 = &.{
        "third_party/rust/icu_calendar/v2",               "third_party/rust/icu_calendar_data/v2", "third_party/rust/icu_collections/v2",
        "third_party/rust/icu_locale/v2",                 "third_party/rust/icu_locale_core/v2",   "third_party/rust/icu_locale_data/v2",
        "third_party/rust/icu_provider/v2",               "third_party/rust/ixdtf/v0_6",           "third_party/rust/litemap/v0_8",
        "third_party/rust/potential_utf/v0_1",            "third_party/rust/resb/v0_1",            "third_party/rust/tinystr/v0_8",
        "third_party/rust/writeable/v0_6",                "third_party/rust/yoke/v0_8",            "third_party/rust/zerofrom/v0_1",
        "third_party/rust/zerotrie/v0_2",                 "third_party/rust/zerovec/v0_11",        "third_party/rust/zoneinfo64/v0_3",
        "third_party/rust/calendrical_calculations/v0_2",
    } },
    .{ .name = "Rust crates Temporal uses", .licenses = &.{ l.apache, l.core_maths, l.libm }, .v8 = &.{
        "third_party/rust/diplomat_runtime/v0_15", "third_party/rust/either/v1",       "third_party/rust/num_traits/v0_2",
        "third_party/rust/serde/v1",               "third_party/rust/serde_core/v1",   "third_party/rust/stable_deref_trait/v1",
        "third_party/rust/utf8_iter/v1",           "third_party/rust/core_maths/v0_1", "third_party/rust/libm/v0_2",
    } },
    .{ .name = "The Rust standard library", .licenses = &.{ l.apache, l.llvm, l.unicode, l.unlicense, l.chromium }, .v8 = &.{
        "rust-std/std",         "rust-std/core",      "rust-std/alloc",                    "rust-std/panic_abort",
        "rust-std/std_detect",  "rust-std/unwind",    "rust-std/profiler_builtins",        "rust-std/compiler_builtins",
        "rust-std/cfg_if",      "rust-std/hashbrown", "rust-std/libc",                     "rust-std/rustc_demangle",
        "rust-std/gimli",       "rust-std/addr2line", "rust-std/object",                   "rust-std/miniz_oxide",
        "rust-std/adler2",      "rust-std/memchr",    "rust-std/rustc_std_workspace_core", "rust-std/rustc_std_workspace_alloc",
        "build/rust/allocator",
    } },
    // What the Zig toolchain links into every program.
    .{ .name = "The Zig runtime", .licenses = &.{ l.zig, l.musl, l.llvm, l.glibc_start } },
    // Data compiled in.
    .{ .name = "The Chrome DevTools Protocol definitions", .licenses = &.{l.devtools_protocol} },
    .{ .name = "The Public Suffix List", .licenses = &.{l.mpl} },
    .{ .name = "Unicode data", .licenses = &.{l.unicode} },
    .{ .name = "The WHATWG standards", .licenses = &.{l.whatwg} },
};

/// build.zig.zon packages no release compiles in. None today: every package
/// it names is linked. A package fetched only for its build scripts, or for
/// tests, goes here with its reason.
pub const not_linked = [_]NotLinked{};

/// The package names under build.zig.zon's `.dependencies`, in order: each
/// `.<name> = .{` one level inside it. Caller frees the list (the names
/// point into `zon`).
pub fn zonDependencies(gpa: Allocator, zon: []const u8) Allocator.Error!std.ArrayList([]const u8) {
    var names: std.ArrayList([]const u8) = .empty;
    errdefer names.deinit(gpa);
    const start = std.mem.indexOf(u8, zon, ".dependencies = .{") orelse return names;
    var lines = std.mem.splitScalar(u8, zon[start..], '\n');
    _ = lines.next();
    var depth: usize = 1;
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (std.mem.startsWith(u8, line, "//")) continue;
        if (depth == 1 and line.len > 1 and line[0] == '.') {
            if (std.mem.indexOf(u8, line, " = .{")) |eq| try names.append(gpa, line[1..eq]);
        }
        depth += std.mem.count(u8, line, "{");
        const closes = std.mem.count(u8, line, "}");
        if (closes >= depth) break;
        depth -= closes;
    }
    return names;
}

/// The text of the `## <title>` section (up to the next `## ` heading), or
/// null.
pub fn section(text: []const u8, title: []const u8) ?[]const u8 {
    var pos: usize = 0;
    while (pos < text.len) {
        const end = std.mem.indexOfScalarPos(u8, text, pos, '\n') orelse text.len;
        const line = std.mem.trimEnd(u8, text[pos..end], " \r");
        if (std.mem.startsWith(u8, line, "## ") and std.mem.eql(u8, line[3..], title)) {
            const body = @min(end + 1, text.len);
            if (std.mem.indexOfPos(u8, text, body, "\n## ")) |next| return text[body .. next + 1];
            if (std.mem.startsWith(u8, text[body..], "## ")) return text[body..body];
            return text[body..];
        }
        pos = end + 1;
    }
    return null;
}

/// The body of the `### ` subsection of `part` whose heading (after `### `)
/// `matches` `name` - up to the next `### ` or `## ` heading - or null.
fn subsection(part: []const u8, name: []const u8, comptime matches: fn ([]const u8, []const u8) bool) ?[]const u8 {
    var pos: usize = 0;
    var body_start: ?usize = null;
    while (pos < part.len) {
        const end = std.mem.indexOfScalarPos(u8, part, pos, '\n') orelse part.len;
        const line = part[pos..end];
        const is_heading = std.mem.startsWith(u8, line, "### ") or std.mem.startsWith(u8, line, "## ");
        if (body_start) |s| {
            if (is_heading) return part[s..pos];
        } else if (std.mem.startsWith(u8, line, "### ") and matches(name, std.mem.trimEnd(u8, line[4..], " \r"))) {
            body_start = @min(end + 1, part.len);
        }
        pos = end + 1;
    }
    if (body_start) |s| return part[s..];
    return null;
}

fn headingIs(name: []const u8, heading: []const u8) bool {
    return std.mem.eql(u8, heading, name);
}

/// `### <letter>. <title>`: a letter or two, a dot, a space, the title.
fn headingEndsWithTitle(title: []const u8, heading: []const u8) bool {
    if (!std.mem.endsWith(u8, heading, title)) return false;
    const prefix = heading[0 .. heading.len - title.len];
    if (prefix.len < 3 or !std.mem.endsWith(u8, prefix, ". ")) return false;
    for (prefix[0 .. prefix.len - 2]) |c| if (!std.ascii.isUpper(c)) return false;
    return true;
}

/// Hold `notices` (THIRD_PARTY_NOTICES.md) to `deps` and `zon`'s packages
/// to `deps` and `not`; print each problem to `out`. The number of problems.
pub fn checkWith(gpa: Allocator, zon: []const u8, notices: []const u8, deps: []const Dependency, not: []const NotLinked, out: *std.Io.Writer) !usize {
    var problems: usize = 0;

    var names = try zonDependencies(gpa, zon);
    defer names.deinit(gpa);
    if (names.items.len == 0) {
        try out.print("build.zig.zon: no `.dependencies` packages found\n", .{});
        problems += 1;
    }
    for (names.items) |name| {
        var listed = false;
        for (deps) |d| if (d.zon) |z| {
            if (std.mem.eql(u8, z, name)) listed = true;
        };
        for (not) |n| if (std.mem.eql(u8, n.zon, name)) {
            listed = true;
        };
        if (!listed) {
            try out.print("build.zig.zon: package `{s}` is in neither notices.linked nor notices.not_linked (tools/release/notices.zig)\n", .{name});
            problems += 1;
        }
    }
    for (deps) |d| if (d.zon) |z| {
        var found = false;
        for (names.items) |name| if (std.mem.eql(u8, name, z)) {
            found = true;
        };
        if (!found) {
            try out.print("notices.linked: {s} names build.zig.zon package `{s}`, which build.zig.zon does not have\n", .{ d.name, z });
            problems += 1;
        }
    };

    const compiled = section(notices, "Compiled into Crane") orelse {
        try out.print("THIRD_PARTY_NOTICES.md: no \"## Compiled into Crane\" section\n", .{});
        return problems + 1;
    };
    const texts = section(notices, "License texts") orelse {
        try out.print("THIRD_PARTY_NOTICES.md: no \"## License texts\" section\n", .{});
        return problems + 1;
    };
    for (deps) |d| {
        const entry = subsection(compiled, d.name, headingIs) orelse {
            try out.print("THIRD_PARTY_NOTICES.md: no \"### {s}\" entry under \"## Compiled into Crane\"\n", .{d.name});
            problems += 1;
            continue;
        };
        for (d.licenses) |license| {
            if (std.mem.indexOf(u8, entry, license.title) == null) {
                try out.print("THIRD_PARTY_NOTICES.md: the \"### {s}\" entry names no \"{s}\"\n", .{ d.name, license.title });
                problems += 1;
            }
            const text = subsection(texts, license.title, headingEndsWithTitle) orelse {
                try out.print("THIRD_PARTY_NOTICES.md: no \"### <letter>. {s}\" text under \"## License texts\" ({s})\n", .{ license.title, d.name });
                problems += 1;
                continue;
            };
            if (std.mem.indexOf(u8, text, license.marker) == null) {
                try out.print("THIRD_PARTY_NOTICES.md: the \"{s}\" text lacks its own words (\"{s}\")\n", .{ license.title, license.marker });
                problems += 1;
            }
        }
    }
    return problems;
}

/// `checkWith` over `linked` and `not_linked`.
pub fn check(gpa: Allocator, zon: []const u8, notices: []const u8, out: *std.Io.Writer) !usize {
    return checkWith(gpa, zon, notices, &linked, &not_linked, out);
}

// ---- V8's license manifest (GitHub #493) ----
//
// What V8's static archives bundle was listed here by hand. The V8 build
// script's `licenses` step (scripts/build-v8-15.7.sh, its "LICENSES" header)
// now writes it - each component, its version, its license and the full text
// of its license files - and Crane commits it as tools/release/engine_licenses.txt.
// `checkV8` holds THIRD_PARTY_NOTICES.md to it: every component is claimed by
// exactly one `linked` entry (`Dependency.v8`), whose `### <name>` section
// states its version and names a license whose words its license files carry;
// and no entry claims a component the manifest does not list. So a V8 update
// that adds a component, or changes one's version or license, fails
// tests/release/notices_test.zig until the notices say so.
//
// The manifest's lines: `v8 <tag> <commit>`; `graph ...` and `link ...` (what
// it was read from); a record per component - `component <dir>` ("." is V8
// itself), `name`, `version` ("-": V8's own tree), `license`, `how` (linked,
// gn-source, gn-dep), `license-file <path> <sha256>` (or `-`) per license
// file - and each distinct license text once, `text <sha256> <path>`, its
// lines as `| <line>` (`|` alone for an empty one), then `end`.

pub const V8Component = struct {
    dir: []const u8,
    name: []const u8 = "",
    version: []const u8 = "-",
    license: []const u8 = "-",
    how: []const u8 = "",
    /// The sha256 of each of its license files' texts.
    texts: []const []const u8 = &.{},
};

pub const V8Text = struct {
    sha256: []const u8,
    path: []const u8,
    body: []const u8,
};

pub const V8Manifest = struct {
    /// The V8 tag and commit it describes.
    version: []const u8 = "",
    commit: []const u8 = "",
    components: []const V8Component = &.{},
    texts: []const V8Text = &.{},

    /// The license text whose sha256 is `sha256`, or null.
    pub fn text(m: V8Manifest, sha256: []const u8) ?[]const u8 {
        for (m.texts) |t| if (std.mem.eql(u8, t.sha256, sha256)) return t.body;
        return null;
    }
};

fn isSha256(s: []const u8) bool {
    if (s.len != 64) return false;
    for (s) |c| if (!std.ascii.isHex(c)) return false;
    return true;
}

/// tools/release/engine_licenses.txt, read; error.V8Manifest for a file that is
/// not one (no `v8` line, a line it does not know, a license file with no
/// text, a text with no `end`). Everything points into `text` or `a`.
pub fn parseV8Manifest(a: Allocator, text: []const u8) error{ V8Manifest, OutOfMemory }!V8Manifest {
    var m: V8Manifest = .{};
    var components: std.ArrayList(V8Component) = .empty;
    var texts: std.ArrayList(V8Text) = .empty;
    var files: std.ArrayList([]const u8) = .empty;
    var current: ?V8Component = null;
    var body: std.ArrayList(u8) = .empty;
    var open_text: ?V8Text = null;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        if (open_text) |*t| {
            if (std.mem.eql(u8, line, "end")) {
                t.body = try body.toOwnedSlice(a);
                try texts.append(a, t.*);
                open_text = null;
            } else if (std.mem.eql(u8, line, "|")) {
                try body.append(a, '\n');
            } else if (std.mem.startsWith(u8, line, "| ")) {
                try body.appendSlice(a, line[2..]);
                try body.append(a, '\n');
            } else return error.V8Manifest;
            continue;
        }
        if (line.len == 0 or line[0] == '#') continue;
        const space = std.mem.indexOfScalar(u8, line, ' ') orelse return error.V8Manifest;
        const key = line[0..space];
        const value = line[space + 1 ..];
        if (std.mem.eql(u8, key, "v8")) {
            const gap = std.mem.indexOfScalar(u8, value, ' ') orelse return error.V8Manifest;
            m.version = value[0..gap];
            m.commit = value[gap + 1 ..];
        } else if (std.mem.eql(u8, key, "graph") or std.mem.eql(u8, key, "link")) {
            // What the manifest was read from: for its reader.
        } else if (std.mem.eql(u8, key, "component")) {
            if (current) |*c| {
                c.texts = try files.toOwnedSlice(a);
                try components.append(a, c.*);
            }
            current = .{ .dir = value };
        } else if (std.mem.eql(u8, key, "text")) {
            const gap = std.mem.indexOfScalar(u8, value, ' ') orelse return error.V8Manifest;
            if (!isSha256(value[0..gap])) return error.V8Manifest;
            open_text = .{ .sha256 = value[0..gap], .path = value[gap + 1 ..], .body = "" };
        } else {
            const c = if (current) |*cur| cur else return error.V8Manifest;
            if (std.mem.eql(u8, key, "name")) {
                c.name = value;
            } else if (std.mem.eql(u8, key, "version")) {
                c.version = value;
            } else if (std.mem.eql(u8, key, "license")) {
                c.license = value;
            } else if (std.mem.eql(u8, key, "how")) {
                c.how = value;
            } else if (std.mem.eql(u8, key, "license-file")) {
                if (std.mem.eql(u8, value, "-")) continue;
                const gap = std.mem.lastIndexOfScalar(u8, value, ' ') orelse return error.V8Manifest;
                if (!isSha256(value[gap + 1 ..])) return error.V8Manifest;
                try files.append(a, value[gap + 1 ..]);
            } else return error.V8Manifest;
        }
    }
    if (open_text != null) return error.V8Manifest;
    if (current) |*c| {
        c.texts = try files.toOwnedSlice(a);
        try components.append(a, c.*);
    }
    if (m.version.len == 0 or m.commit.len == 0) return error.V8Manifest;
    m.components = components.items;
    m.texts = texts.items;
    for (m.components) |c| for (c.texts) |sha| {
        if (m.text(sha) == null) return error.V8Manifest;
    };
    return m;
}

/// Hold `notices` (THIRD_PARTY_NOTICES.md) to `manifest` (V8's license
/// manifest) through `deps`' `.v8` claims; print each problem to `out`. The
/// number of problems.
pub fn checkV8With(gpa: Allocator, notices: []const u8, manifest: []const u8, deps: []const Dependency, out: *std.Io.Writer) !usize {
    var arena: std.heap.ArenaAllocator = .init(gpa);
    defer arena.deinit();
    const m = parseV8Manifest(arena.allocator(), manifest) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.V8Manifest => {
            try out.print("tools/release/engine_licenses.txt: not a V8 license manifest (scripts/build-v8-15.7.sh licenses writes one)\n", .{});
            return 1;
        },
    };
    const compiled = section(notices, "Compiled into Crane") orelse {
        try out.print("THIRD_PARTY_NOTICES.md: no \"## Compiled into Crane\" section\n", .{});
        return 1;
    };
    var problems: usize = 0;
    if (subsection(compiled, "V8", headingIs)) |entry| {
        if (std.mem.indexOf(u8, entry, m.commit) == null) {
            try out.print("THIRD_PARTY_NOTICES.md: the \"### V8\" entry does not state V8's commit {s} (tools/release/engine_licenses.txt's)\n", .{m.commit});
            problems += 1;
        }
    } else {
        try out.print("THIRD_PARTY_NOTICES.md: no \"### V8\" entry under \"## Compiled into Crane\"\n", .{});
        problems += 1;
    }
    for (m.components) |c| {
        var claimer: ?Dependency = null;
        for (deps) |d| for (d.v8) |dir| {
            if (!std.mem.eql(u8, dir, c.dir)) continue;
            if (claimer) |first| {
                try out.print("notices.linked: V8 component {s} is claimed by both {s} and {s}\n", .{ c.dir, first.name, d.name });
                problems += 1;
            } else claimer = d;
        };
        const d = claimer orelse {
            try out.print("THIRD_PARTY_NOTICES.md: V8 bundles {s} ({s} {s}, {s}), which no notices.linked entry claims (its .v8 list in tools/release/notices.zig)\n", .{ c.dir, c.name, c.version, c.license });
            problems += 1;
            continue;
        };
        const entry = subsection(compiled, d.name, headingIs) orelse {
            try out.print("THIRD_PARTY_NOTICES.md: no \"### {s}\" entry under \"## Compiled into Crane\" (it claims V8 component {s})\n", .{ d.name, c.dir });
            problems += 1;
            continue;
        };
        if (!std.mem.eql(u8, c.version, "-")) {
            var words = std.mem.tokenizeScalar(u8, c.version, ' ');
            while (words.next()) |word| if (std.mem.indexOf(u8, entry, word) == null) {
                try out.print("THIRD_PARTY_NOTICES.md: the \"### {s}\" entry does not state {s}'s version ({s})\n", .{ d.name, c.dir, c.version });
                problems += 1;
                break;
            };
        }
        if (c.texts.len > 0) {
            var carried = false;
            for (c.texts) |sha| for (d.licenses) |license| {
                if (std.mem.indexOf(u8, m.text(sha).?, license.marker) != null) carried = true;
            };
            if (!carried) {
                try out.print("THIRD_PARTY_NOTICES.md: {s}'s license files ({s}) carry the words of none of the \"### {s}\" entry's licenses\n", .{ c.dir, c.license, d.name });
                problems += 1;
            }
        }
    }
    for (deps) |d| for (d.v8) |dir| {
        var listed = false;
        for (m.components) |c| {
            if (std.mem.eql(u8, c.dir, dir)) listed = true;
        }
        if (!listed) {
            try out.print("notices.linked: {s} claims V8 component {s}, which tools/release/engine_licenses.txt does not list\n", .{ d.name, dir });
            problems += 1;
        }
    };
    return problems;
}

/// `checkV8With` over `linked`.
pub fn checkV8(gpa: Allocator, notices: []const u8, manifest: []const u8, out: *std.Io.Writer) !usize {
    return checkV8With(gpa, notices, manifest, &linked, out);
}
