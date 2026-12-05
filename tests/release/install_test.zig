//! `install` (the repository's root), the one-line nightly installer:
//! `curl -fsSL https://raw.githubusercontent.com/zig-whatwg/crane/main/install | bash`.
//! Each test runs the script itself under sh (or bash, read from stdin as
//! `curl | bash` hands it over) against fixture releases: a GitHub API
//! answer, the releases Atom feed and assets written with the release
//! tool's own packager, reached through file:// URLs (the script's
//! test-only CRANE_INSTALL_API, CRANE_INSTALL_FEED and CRANE_INSTALL_BASE).
//! The machine is faked with `uname` and `sysctl` stubs first on PATH, so
//! the script's own detection runs; HOME is the test's. A `curl` stub there
//! too runs the real curl, after writing its arguments to
//! CRANE_TEST_CURL_LOG when that is set; with CRANE_TEST_CURL_FAIL_HEAD set
//! it fails every HEAD request, as a signed asset URL may.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const Io = std.Io;
const package = @import("release_package");
const fixtures = @import("release_fixtures");

const Machine = struct {
    s: []const u8,
    m: []const u8,
    /// sysctl.proc_translated: 1 for an x86_64 shell under Rosetta.
    translated: []const u8 = "0",
};

const Run = struct {
    code: u8,
    stdout: []const u8,
    stderr: []const u8,
};

const How = enum {
    /// sh install <args>
    file,
    /// curl ... | bash: the script on bash's stdin, its arguments after -s --
    bash_stdin,
    /// curl ... | sh
    sh_stdin,
    /// sh install <args>, its stdout and stderr a terminal: `script`
    /// runs it under a pseudo-terminal (its output: the terminal's). With
    /// CRANE_TEST_INPUT among the extra variables, its keyboard types that
    /// once the crash-report question is on the terminal (typed before it,
    /// BSD script would hand the shell its end-of-input first).
    file_terminal,
};

const Fixture = struct {
    a: std.mem.Allocator,
    tmp: testing.TmpDir,
    base: []const u8,

    fn init(a: std.mem.Allocator) !Fixture {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        const io = testing.io;
        for ([_][]const u8{ "home", "stubs", "releases", "t" }) |d| try tmp.dir.createDirPath(io, d);
        const base = try tmp.dir.realPathFileAlloc(io, ".", a);
        const f: Fixture = .{ .a = a, .tmp = tmp, .base = base };
        try f.stub("uname",
            \\#!/bin/sh
            \\case "$1" in -m) echo "$FAKE_M" ;; *) echo "$FAKE_S" ;; esac
            \\
        );
        try f.stub("sysctl",
            \\#!/bin/sh
            \\[ "$*" = "-n sysctl.proc_translated" ] && { echo "$FAKE_TRANSLATED"; exit 0; }
            \\exit 1
            \\
        );
        try f.stub("curl",
            \\#!/bin/sh
            \\if [ -n "${CRANE_TEST_CURL_LOG:-}" ]; then printf '%s\n' "$*" >>"$CRANE_TEST_CURL_LOG"; fi
            \\if [ -n "${CRANE_TEST_CURL_FAIL_HEAD:-}" ]; then
            \\  for a in "$@"; do
            \\    case $a in --head) exit 22 ;; --*) ;; -*I*) exit 22 ;; esac
            \\  done
            \\fi
            \\for c in /usr/bin/curl /bin/curl; do [ -x "$c" ] && exec "$c" "$@"; done
            \\echo "curl stub: no curl" >&2
            \\exit 127
            \\
        );
        return f;
    }

    fn deinit(f: *Fixture) void {
        f.tmp.cleanup();
    }

    fn path(f: Fixture, rel: []const u8) []const u8 {
        return std.fs.path.join(f.a, &.{ f.base, rel }) catch @panic("OOM");
    }

    fn stub(f: Fixture, name: []const u8, text: []const u8) !void {
        const io = testing.io;
        const sub = try std.fmt.allocPrint(f.a, "stubs/{s}", .{name});
        try f.tmp.dir.writeFile(io, .{ .sub_path = sub, .data = text });
        var file = try f.tmp.dir.openFile(io, sub, .{});
        defer file.close(io);
        try file.setPermissions(io, .fromMode(0o755));
    }

    /// The nightly `tag` for `targets`: each archive as the release tool
    /// writes it, whose binary prints which asset it came from; and its
    /// SHA256SUMS.txt. `binary` is the archive's bin/ name (bin/crane in the
    /// archives before the channel rename).
    fn release(f: Fixture, tag: []const u8, targets: []const []const u8, binary: []const u8) !void {
        const io = testing.io;
        const dir = try std.fmt.allocPrint(f.a, "releases/{s}", .{tag});
        try f.tmp.dir.createDirPath(io, dir);
        var sums: std.ArrayList(u8) = .empty;
        for (targets) |target| {
            const name = try std.fmt.allocPrint(f.a, "crane-{s}-{s}", .{ tag, target });
            const src = try std.fmt.allocPrint(f.a, "src/{s}", .{name});
            try f.tmp.dir.createDirPath(io, src);
            const exe = try std.fmt.allocPrint(f.a, "{s}/{s}", .{ src, binary });
            try f.tmp.dir.writeFile(io, .{ .sub_path = exe, .data = try std.fmt.allocPrint(f.a,
                \\#!/bin/sh
                \\echo "{s} {s} (fixture {s})"
                \\
            , .{ binary, tag["nightly-".len..], target }) });
            {
                var file = try f.tmp.dir.openFile(io, exe, .{});
                defer file.close(io);
                try file.setPermissions(io, .fromMode(0o755));
            }
            const snap = try std.fmt.allocPrint(f.a, "{s}/whatwg_snapshot.bin", .{src});
            try f.tmp.dir.writeFile(io, .{ .sub_path = snap, .data = "snapshot" });
            const asset = try std.fmt.allocPrint(f.a, "{s}/{s}.tar.gz", .{ dir, name });
            _ = try package.write(testing.allocator, io, f.path(asset), name, &.{
                .{ .from = f.path(exe), .to = try std.fmt.allocPrint(f.a, "bin/{s}", .{binary}) },
                .{ .from = f.path(snap), .to = "bin/whatwg_snapshot.bin" },
            });
            const bytes = try f.tmp.dir.readFileAlloc(io, asset, f.a, .limited(1 << 20));
            var digest: [32]u8 = undefined;
            std.crypto.hash.sha2.Sha256.hash(bytes, &digest, .{});
            try sums.print(f.a, "{x}  {s}.tar.gz\n", .{ &digest, name });
        }
        try f.tmp.dir.writeFile(io, .{ .sub_path = try std.fmt.allocPrint(f.a, "{s}/SHA256SUMS.txt", .{dir}), .data = sums.items });
    }

    /// GitHub's answers listing `tags` (newest first, as GitHub orders them
    /// by date - but not necessarily: the script sorts), with other
    /// pre-releases among them.
    fn listing(f: Fixture, tags: []const []const u8) !void {
        const io = testing.io;
        var json: std.ArrayList(u8) = .empty;
        var atom: std.ArrayList(u8) = .empty;
        try json.appendSlice(f.a, "[\n");
        try atom.appendSlice(f.a, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<feed xmlns=\"http://www.w3.org/2005/Atom\">\n");
        const others = [_][]const u8{ "toolchain-zig-0.17.1-dev.77c319a0f0", "v8-prebuilt-15.7.112.43" };
        var all: std.ArrayList([]const u8) = .empty;
        try all.appendSlice(f.a, tags);
        try all.appendSlice(f.a, &others);
        for (all.items, 0..) |tag, i| {
            try json.print(f.a,
                \\  {{
                \\    "url": "https://api.github.com/repos/zig-whatwg/crane/releases/{d}",
                \\    "tag_name": "{s}",
                \\    "name": "Crane Nightly ({s})",
                \\    "body": "tag_name: nightly-1999-01-01 is text, not a tag",
                \\    "prerelease": true
                \\  }}{s}
                \\
            , .{ i, tag, tag, if (i + 1 == all.items.len) "" else "," });
            try atom.print(f.a,
                \\  <entry>
                \\    <id>tag:github.com,2008:Repository/1/{s}</id>
                \\    <link rel="alternate" type="text/html" href="https://github.com/zig-whatwg/crane/releases/tag/{s}"/>
                \\    <title>{s}</title>
                \\  </entry>
                \\
            , .{ tag, tag, tag });
        }
        try json.appendSlice(f.a, "]\n");
        try atom.appendSlice(f.a, "</feed>\n");
        try f.tmp.dir.writeFile(io, .{ .sub_path = "api.json", .data = json.items });
        try f.tmp.dir.writeFile(io, .{ .sub_path = "releases.atom", .data = atom.items });
    }

    fn run(f: Fixture, machine: Machine, how: How, args: []const []const u8, extra_env: []const [2][]const u8) !Run {
        var env: std.process.Environ.Map = .init(f.a);
        try env.put("HOME", f.path("home"));
        try env.put("PATH", try std.fmt.allocPrint(f.a, "{s}:/usr/bin:/bin", .{f.path("stubs")}));
        try env.put("TMPDIR", f.path("t"));
        try env.put("FAKE_S", machine.s);
        try env.put("FAKE_M", machine.m);
        try env.put("FAKE_TRANSLATED", machine.translated);
        try env.put("CRANE_INSTALL_API", try std.fmt.allocPrint(f.a, "file://{s}", .{f.path("api.json")}));
        try env.put("CRANE_INSTALL_FEED", try std.fmt.allocPrint(f.a, "file://{s}", .{f.path("releases.atom")}));
        try env.put("CRANE_INSTALL_BASE", try std.fmt.allocPrint(f.a, "file://{s}", .{f.path("releases")}));
        try env.put("SHELL", "/bin/sh");
        for (extra_env) |kv| try env.put(kv[0], kv[1]);
        var argv: std.ArrayList([]const u8) = .empty;
        spawn: switch (how) {
            .file => try argv.appendSlice(f.a, &.{ "/bin/sh", fixtures.install_script }),
            // `curl ... | bash`: the script through a pipe on the shell's
            // stdin, its arguments after -s --.
            .bash_stdin, .sh_stdin => {
                try env.put("CRANE_TEST_SCRIPT", fixtures.install_script);
                try argv.appendSlice(f.a, &.{ "/bin/sh", "-c", if (how == .bash_stdin) "cat \"$CRANE_TEST_SCRIPT\" | bash -s -- \"$@\"" else "cat \"$CRANE_TEST_SCRIPT\" | sh -s -- \"$@\"", "sh" });
            },
            // script(1) differs by OS: BSD's takes the command after the
            // typescript file, util-linux's takes it as one -c string.
            .file_terminal => {
                if (builtin.os.tag.isDarwin()) {
                    try argv.appendSlice(f.a, &.{ "script", "-q", "/dev/null", "/bin/sh", fixtures.install_script });
                    try argv.appendSlice(f.a, args);
                } else {
                    var command: std.ArrayList(u8) = .empty;
                    try command.print(f.a, "/bin/sh '{s}'", .{fixtures.install_script});
                    for (args) |arg| try command.print(f.a, " '{s}'", .{arg});
                    try argv.appendSlice(f.a, &.{ "script", "-qec", command.items, "/dev/null" });
                }
                const typed = env.get("CRANE_TEST_INPUT") orelse break :spawn;
                return f.runTyping(argv.items, &env, typed);
            },
        }
        if (how != .file_terminal) try argv.appendSlice(f.a, args);
        const result = try std.process.run(f.a, testing.io, .{ .argv = argv.items, .environ_map = &env });
        const code: u8 = switch (result.term) {
            .exited => |c| c,
            else => 255,
        };
        return .{ .code = code, .stdout = result.stdout, .stderr = result.stderr };
    }

    /// Run `argv` (script(1) around the installer), typing `typed` on its
    /// terminal once the crash-report question appears there - or nothing,
    /// when it never does. The keyboard stays open until the answer has been
    /// taken ("crash reports: ..." is on the terminal): BSD script turns the
    /// end of its input into an end-of-file character on the terminal, which
    /// must not reach the shell before the answer does.
    fn runTyping(f: Fixture, argv: []const []const u8, env: *const std.process.Environ.Map, typed: []const u8) !Run {
        var child = try std.process.spawn(testing.io, .{ .argv = argv, .environ_map = env, .stdin = .pipe, .stdout = .pipe, .stderr = .ignore });
        const out_fd = child.stdout.?.handle;
        var out: std.ArrayList(u8) = .empty;
        var chunk: [4096]u8 = undefined;
        var asked = false;
        while (true) {
            var fds = [_]std.c.pollfd{.{ .fd = out_fd, .events = std.c.POLL.IN, .revents = 0 }};
            if (std.c.poll(&fds, 1, 30_000) <= 0) return error.TerminalTimedOut;
            const n = std.c.read(out_fd, &chunk, chunk.len);
            if (n <= 0) break;
            try out.appendSlice(f.a, chunk[0..@intCast(n)]);
            if (!asked and std.mem.indexOf(u8, out.items, crash_question) != null) {
                asked = true;
                var rest = typed;
                while (rest.len > 0) {
                    const w = std.c.write(child.stdin.?.handle, rest.ptr, rest.len);
                    if (w <= 0) break;
                    rest = rest[@intCast(w)..];
                }
            }
            if (asked and child.stdin != null and std.mem.indexOf(u8, out.items, "crash reports: ") != null) {
                child.stdin.?.close(testing.io);
                child.stdin = null;
            }
        }
        if (child.stdin) |in| {
            in.close(testing.io);
            child.stdin = null;
        }
        child.stdout.?.close(testing.io);
        child.stdout = null;
        const term = try child.wait(testing.io);
        return .{ .code = switch (term) {
            .exited => |c| c,
            else => 255,
        }, .stdout = out.items, .stderr = "" };
    }

    /// The curl calls the script made (CRANE_TEST_CURL_LOG), one line of
    /// arguments each.
    fn curlCalls(f: Fixture) ![]const []const u8 {
        const log = try f.tmp.dir.readFileAlloc(testing.io, "curl.log", f.a, .limited(1 << 20));
        var calls: std.ArrayList([]const u8) = .empty;
        var it = std.mem.splitScalar(u8, std.mem.trimEnd(u8, log, "\n"), '\n');
        while (it.next()) |line| try calls.append(f.a, line);
        return calls.items;
    }

    /// The curl call that downloaded `asset` into the script's temporary
    /// directory (not a HEAD request for it).
    fn downloadCall(f: Fixture, asset: []const u8) ![]const u8 {
        const out = try std.fmt.allocPrint(f.a, "/{s} ", .{asset});
        var found: ?[]const u8 = null;
        for (try f.curlCalls()) |call| {
            if (std.mem.indexOf(u8, call, " -o ") == null or std.mem.indexOf(u8, call, out) == null) continue;
            if (found != null) return error.TwoDownloads;
            found = call;
        }
        return found orelse error.NoDownload;
    }

    /// The size the installer names for a file of `bytes`.
    fn sizeText(f: Fixture, bytes: u64) ![]const u8 {
        if (bytes < 1 << 20) return std.fmt.allocPrint(f.a, "{d} KB", .{(bytes + 1023) / 1024});
        return error.FixtureTooLarge;
    }

    /// Run `bin` (a path under the fixture) and answer its first line.
    fn launch(f: Fixture, bin: []const u8) ![]const u8 {
        const result = try std.process.run(f.a, testing.io, .{ .argv = &.{f.path(bin)} });
        return std.mem.trimEnd(u8, result.stdout, "\n");
    }

    fn exists(f: Fixture, rel: []const u8) bool {
        f.tmp.dir.access(testing.io, rel, .{}) catch return false;
        return true;
    }

    fn linkTarget(f: Fixture, rel: []const u8) ![]const u8 {
        var buffer: [std.fs.max_path_bytes]u8 = undefined;
        const n = try f.tmp.dir.readLink(testing.io, rel, &buffer);
        return f.a.dupe(u8, buffer[0..n]);
    }

    /// The temporary directory the script made is gone.
    fn expectNoTemp(f: Fixture) !void {
        var dir = try f.tmp.dir.openDir(testing.io, "t", .{ .iterate = true });
        defer dir.close(testing.io);
        var it = dir.iterate();
        if (try it.next(testing.io)) |entry| {
            std.debug.print("left in TMPDIR: {s}\n", .{entry.name});
            return error.TempLeftBehind;
        }
    }
};

fn expectOk(r: Run) !void {
    if (r.code != 0) {
        std.debug.print("install exited {d}\nstdout:\n{s}\nstderr:\n{s}\n", .{ r.code, r.stdout, r.stderr });
        return error.InstallFailed;
    }
}

fn expectContains(haystack: []const u8, needle: []const u8) !void {
    if (std.mem.indexOf(u8, haystack, needle) == null) {
        std.debug.print("expected '{s}' in:\n{s}\n", .{ needle, haystack });
        return error.MissingText;
    }
}

const all_targets = [_][]const u8{ "linux-arm64", "linux-x86_64", "macos-arm64", "macos-x86_64" };

test "install: the newest nightly for each OS and architecture, linked as crane-nightly; Rosetta takes arm64" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const cases = [_]struct { machine: Machine, target: []const u8 }{
        .{ .machine = .{ .s = "Darwin", .m = "arm64" }, .target = "macos-arm64" },
        .{ .machine = .{ .s = "Darwin", .m = "x86_64" }, .target = "macos-x86_64" },
        // An x86_64 shell under Rosetta on Apple silicon: the native build.
        .{ .machine = .{ .s = "Darwin", .m = "x86_64", .translated = "1" }, .target = "macos-arm64" },
        .{ .machine = .{ .s = "Linux", .m = "x86_64" }, .target = "linux-x86_64" },
        .{ .machine = .{ .s = "Linux", .m = "aarch64" }, .target = "linux-arm64" },
        .{ .machine = .{ .s = "Linux", .m = "arm64" }, .target = "linux-arm64" },
    };
    for (cases) |case| {
        var f: Fixture = try .init(arena.allocator());
        defer f.deinit();
        try f.listing(&.{ "nightly-2026-12-02", "nightly-2026-12-03", "nightly-2026-12-01" });
        for ([_][]const u8{ "nightly-2026-12-01", "nightly-2026-12-02", "nightly-2026-12-03" }) |tag| try f.release(tag, &all_targets, "crane-nightly");
        const r = try f.run(case.machine, .file, &.{}, &.{});
        try expectOk(r);
        const want = try std.fmt.allocPrint(f.a, "crane-nightly 2026-12-03 (fixture {s})", .{case.target});
        try testing.expectEqualStrings(want, try f.launch("home/.local/bin/crane-nightly"));
        try testing.expectEqualStrings(f.path("home/.crane/nightly/current/bin/crane-nightly"), try f.linkTarget("home/.local/bin/crane-nightly"));
        try testing.expect(f.exists("home/.crane/nightly/nightly-2026-12-03/bin/whatwg_snapshot.bin"));
        try testing.expectEqualStrings("nightly-2026-12-03", try f.linkTarget("home/.crane/nightly/current"));
        try expectContains(r.stdout, "nightly-2026-12-03");
        try f.expectNoTemp();
    }
}

test "install: piped to bash or sh, as the one-liner runs it, with its arguments after -s --" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    for ([_]How{ .bash_stdin, .sh_stdin }) |how| {
        var f: Fixture = try .init(arena.allocator());
        defer f.deinit();
        try f.listing(&.{ "nightly-2026-12-03", "nightly-2026-12-02" });
        try f.release("nightly-2026-12-02", &all_targets, "crane-nightly");
        try f.release("nightly-2026-12-03", &all_targets, "crane-nightly");
        try expectOk(try f.run(.{ .s = "Linux", .m = "x86_64" }, how, &.{}, &.{}));
        try testing.expectEqualStrings("crane-nightly 2026-12-03 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
        try expectOk(try f.run(.{ .s = "Linux", .m = "x86_64" }, how, &.{ "--version", "nightly-2026-12-02" }, &.{}));
        try testing.expectEqualStrings("crane-nightly 2026-12-02 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
    }
}

test "install: no asset for this OS or architecture says what it detected and where to build from source, installs nothing" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const cases = [_]struct { machine: Machine, detected: []const u8, targets: []const []const u8 }{
        .{ .machine = .{ .s = "FreeBSD", .m = "amd64" }, .detected = "FreeBSD amd64", .targets = &all_targets },
        .{ .machine = .{ .s = "Linux", .m = "riscv64" }, .detected = "Linux riscv64", .targets = &all_targets },
        .{ .machine = .{ .s = "MINGW64_NT-10.0", .m = "x86_64" }, .detected = "MINGW64_NT-10.0 x86_64", .targets = &all_targets },
        // A supported machine whose asset this nightly lacks: never another
        // architecture's binary.
        .{ .machine = .{ .s = "Linux", .m = "aarch64" }, .detected = "Linux aarch64", .targets = &.{ "linux-x86_64", "macos-arm64", "macos-x86_64" } },
    };
    for (cases) |case| {
        var f: Fixture = try .init(arena.allocator());
        defer f.deinit();
        try f.listing(&.{"nightly-2026-12-03"});
        try f.release("nightly-2026-12-03", case.targets, "crane-nightly");
        const r = try f.run(case.machine, .file, &.{}, &.{});
        try testing.expect(r.code != 0);
        try expectContains(r.stderr, case.detected);
        try expectContains(r.stderr, "https://github.com/zig-whatwg/crane#building-from-source");
        try testing.expect(!f.exists("home/.crane"));
        try testing.expect(!f.exists("home/.local/bin/crane-nightly"));
        try f.expectNoTemp();
    }
}

test "install: an archive whose SHA-256 is not SHA256SUMS.txt's is refused, and nothing is installed" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{"nightly-2026-12-03"});
    try f.release("nightly-2026-12-03", &all_targets, "crane-nightly");
    // One byte of the asset changed after its checksum was taken.
    const asset = "releases/nightly-2026-12-03/crane-nightly-2026-12-03-linux-x86_64.tar.gz";
    const bytes = try f.tmp.dir.readFileAlloc(testing.io, asset, f.a, .limited(1 << 20));
    bytes[bytes.len - 1] ^= 0xff;
    try f.tmp.dir.writeFile(testing.io, .{ .sub_path = asset, .data = bytes });
    const r = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file, &.{}, &.{});
    try testing.expect(r.code != 0);
    try expectContains(r.stderr, "SHA-256");
    try testing.expect(!f.exists("home/.crane/nightly/nightly-2026-12-03"));
    try testing.expect(!f.exists("home/.local/bin/crane-nightly"));
    try f.expectNoTemp();
}

test "install: --version installs that nightly; a malformed or unpublished one is refused" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{ "nightly-2026-12-03", "nightly-2026-12-01" });
    try f.release("nightly-2026-12-01", &all_targets, "crane-nightly");
    try f.release("nightly-2026-12-03", &all_targets, "crane-nightly");
    try expectOk(try f.run(.{ .s = "Darwin", .m = "arm64" }, .file, &.{ "--version", "nightly-2026-12-01" }, &.{}));
    try testing.expectEqualStrings("crane-nightly 2026-12-01 (fixture macos-arm64)", try f.launch("home/.local/bin/crane-nightly"));
    const bad = try f.run(.{ .s = "Darwin", .m = "arm64" }, .file, &.{ "--version", "v0.1.0" }, &.{});
    try testing.expect(bad.code != 0);
    try expectContains(bad.stderr, "nightly-YYYY-MM-DD");
    const missing = try f.run(.{ .s = "Darwin", .m = "arm64" }, .file, &.{ "--version", "nightly-2026-11-01" }, &.{});
    try testing.expect(missing.code != 0);
    // The one installed is untouched.
    try testing.expectEqualStrings("crane-nightly 2026-12-01 (fixture macos-arm64)", try f.launch("home/.local/bin/crane-nightly"));
}

test "install: a re-install switches current and keeps one previous nightly; --list names them, --rollback returns to it" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    const tags = [_][]const u8{ "nightly-2026-12-01", "nightly-2026-12-02", "nightly-2026-12-03" };
    try f.listing(&tags);
    for (tags) |tag| try f.release(tag, &all_targets, "crane-nightly");
    const linux: Machine = .{ .s = "Linux", .m = "x86_64" };
    try expectOk(try f.run(linux, .file, &.{ "--version", "nightly-2026-12-01" }, &.{}));
    try expectOk(try f.run(linux, .file, &.{ "--version", "nightly-2026-12-02" }, &.{}));
    try testing.expect(f.exists("home/.crane/nightly/nightly-2026-12-01"));
    try expectOk(try f.run(linux, .file, &.{}, &.{}));
    // 12-03 current, 12-02 kept to roll back to, 12-01 gone.
    try testing.expectEqualStrings("nightly-2026-12-03", try f.linkTarget("home/.crane/nightly/current"));
    try testing.expect(f.exists("home/.crane/nightly/nightly-2026-12-02"));
    try testing.expect(!f.exists("home/.crane/nightly/nightly-2026-12-01"));
    // The same nightly again: still installed, still current, its previous kept.
    try expectOk(try f.run(linux, .file, &.{}, &.{}));
    try testing.expectEqualStrings("nightly-2026-12-03", try f.linkTarget("home/.crane/nightly/current"));
    try testing.expect(f.exists("home/.crane/nightly/nightly-2026-12-02"));
    try testing.expectEqualStrings("crane-nightly 2026-12-03 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
    const listed = try f.run(linux, .file, &.{"--list"}, &.{});
    try expectOk(listed);
    try expectContains(listed.stdout, "nightly-2026-12-02");
    try expectContains(listed.stdout, "nightly-2026-12-03 (current)");
    try testing.expect(std.mem.indexOf(u8, listed.stdout, "nightly-2026-12-01") == null);
    // --rollback: back to the one before, with no download; and forward again.
    try expectOk(try f.run(linux, .file, &.{"--rollback"}, &.{}));
    try testing.expectEqualStrings("crane-nightly 2026-12-02 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
    try testing.expectEqualStrings("nightly-2026-12-03", try f.linkTarget("home/.crane/nightly/previous"));
    try expectOk(try f.run(linux, .file, &.{"--rollback"}, &.{}));
    try testing.expectEqualStrings("crane-nightly 2026-12-03 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
}

test "install: --uninstall removes the nightlies and the crane-nightly link only; a release's crane is never touched" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{"nightly-2026-12-03"});
    try f.release("nightly-2026-12-03", &all_targets, "crane-nightly");
    // A release install's `crane` in the same bin directory.
    try f.tmp.dir.createDirPath(testing.io, "home/.local/bin");
    try f.tmp.dir.writeFile(testing.io, .{ .sub_path = "home/.local/bin/crane", .data = "#!/bin/sh\necho release\n" });
    // Something else of the person's in ~/.crane, which stays.
    try f.tmp.dir.createDirPath(testing.io, "home/.crane");
    try f.tmp.dir.writeFile(testing.io, .{ .sub_path = "home/.crane/keep", .data = "" });
    const mac: Machine = .{ .s = "Darwin", .m = "arm64" };
    try expectOk(try f.run(mac, .file, &.{}, &.{}));
    try testing.expectEqualStrings("#!/bin/sh\necho release\n", try f.tmp.dir.readFileAlloc(testing.io, "home/.local/bin/crane", f.a, .limited(1024)));
    try expectOk(try f.run(mac, .file, &.{"--uninstall"}, &.{}));
    try testing.expect(!f.exists("home/.crane/nightly"));
    try testing.expect(!f.exists("home/.local/bin/crane-nightly"));
    try testing.expect(f.exists("home/.crane/keep"));
    try testing.expectEqualStrings("#!/bin/sh\necho release\n", try f.tmp.dir.readFileAlloc(testing.io, "home/.local/bin/crane", f.a, .limited(1024)));
    // Nothing installed: --uninstall says so and succeeds.
    try expectOk(try f.run(mac, .file, &.{"--uninstall"}, &.{}));
}

test "install: an archive from before the rename (bin/crane) is still linked as crane-nightly" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{"nightly-2026-12-03"});
    try f.release("nightly-2026-12-03", &all_targets, "crane");
    try expectOk(try f.run(.{ .s = "Linux", .m = "x86_64" }, .file, &.{}, &.{}));
    try testing.expectEqualStrings("crane 2026-12-03 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
    try testing.expectEqualStrings(f.path("home/.crane/nightly/current/bin/crane"), try f.linkTarget("home/.local/bin/crane-nightly"));
    // No `crane` on PATH from the nightly.
    try testing.expect(!f.exists("home/.local/bin/crane"));
}

test "install: GitHub's API unavailable (rate limit), the releases feed names the newest nightly" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{ "nightly-2026-12-02", "nightly-2026-12-03" });
    try f.release("nightly-2026-12-03", &all_targets, "crane-nightly");
    const gone = try std.fmt.allocPrint(f.a, "file://{s}", .{f.path("no-such-api.json")});
    try expectOk(try f.run(.{ .s = "Linux", .m = "x86_64" }, .file, &.{}, &.{.{ "CRANE_INSTALL_API", gone }}));
    try testing.expectEqualStrings("crane-nightly 2026-12-03 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
}

test "install: CRANE_INSTALL_DIR and --bin-dir place it; a bin directory off PATH gets the line to add, and --modify-path adds it once" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{"nightly-2026-12-03"});
    try f.release("nightly-2026-12-03", &all_targets, "crane-nightly");
    const linux: Machine = .{ .s = "Linux", .m = "x86_64" };
    const env = [_][2][]const u8{ .{ "CRANE_INSTALL_DIR", f.path("opt/crane-nightly") }, .{ "SHELL", "/bin/zsh" } };
    const r = try f.run(linux, .file, &.{ "--bin-dir", f.path("tools/bin") }, &env);
    try expectOk(r);
    try testing.expectEqualStrings("crane-nightly 2026-12-03 (fixture linux-x86_64)", try f.launch("tools/bin/crane-nightly"));
    try testing.expect(f.exists("opt/crane-nightly/nightly-2026-12-03/bin/crane-nightly"));
    try testing.expect(!f.exists("home/.crane"));
    const line = try std.fmt.allocPrint(f.a, "export PATH=\"{s}:$PATH\"", .{f.path("tools/bin")});
    try expectContains(r.stdout, line);
    try testing.expect(!f.exists("home/.zshrc"));
    for (0..2) |_| try expectOk(try f.run(linux, .file, &.{ "--bin-dir", f.path("tools/bin"), "--modify-path" }, &env));
    const rc = try f.tmp.dir.readFileAlloc(testing.io, "home/.zshrc", f.a, .limited(4096));
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, rc, line));
}

test "install: --help says what it does and touches nothing" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    const r = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file, &.{"--help"}, &.{});
    try expectOk(r);
    for ([_][]const u8{ "crane-nightly", "--version", "--uninstall", "--list", "--rollback", "--bin-dir", "--modify-path", "CRANE_INSTALL_DIR" }) |word| try expectContains(r.stdout, word);
    try testing.expect(!f.exists("home/.crane"));
    const unknown = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file, &.{"--frobnicate"}, &.{});
    try testing.expect(unknown.code != 0);
}

/// A fixture with one nightly for linux-x86_64; answers its archive's name
/// and size.
fn oneNightly(f: *Fixture) !struct { asset: []const u8, bytes: u64 } {
    try f.listing(&.{"nightly-2026-12-03"});
    try f.release("nightly-2026-12-03", &.{"linux-x86_64"}, "crane-nightly");
    const asset = "crane-nightly-2026-12-03-linux-x86_64.tar.gz";
    const st = try f.tmp.dir.statFile(testing.io, "releases/nightly-2026-12-03/" ++ asset, .{});
    return .{ .asset = asset, .bytes = st.size };
}

test "install: the archive's download is named with its size first, and stays quiet when stderr is not a terminal" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    const nightly = try oneNightly(&f);
    const r = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file, &.{}, &.{.{ "CRANE_TEST_CURL_LOG", f.path("curl.log") }});
    try expectOk(r);
    try expectContains(r.stdout, try std.fmt.allocPrint(f.a, "Downloading {s} ({s})\n", .{ nightly.asset, try f.sizeText(nightly.bytes) }));
    // No progress bar: curl's meter would be on stderr.
    try testing.expect(std.mem.indexOfScalar(u8, r.stderr, '#') == null);
    try testing.expect(std.mem.indexOf(u8, r.stderr, "100.0%") == null);
    const call = try f.downloadCall(nightly.asset);
    try testing.expect(std.mem.indexOf(u8, call, "--progress-bar") == null);
    try expectContains(call, "-fsSL");
    try f.expectNoTemp();
}

test "install: with stderr a terminal (as under curl | bash) the archive's download shows curl's progress bar; the small fetches stay silent" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    const nightly = try oneNightly(&f);
    // The crash-report question answered by its switch.
    const r = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file_terminal, &.{"--crash-reports=off"}, &.{.{ "CRANE_TEST_CURL_LOG", f.path("curl.log") }});
    try expectOk(r);
    // The terminal's output: the script's stdout and stderr together.
    try expectContains(r.stdout, try std.fmt.allocPrint(f.a, "Downloading {s} ({s})", .{ nightly.asset, try f.sizeText(nightly.bytes) }));
    const call = try f.downloadCall(nightly.asset);
    try expectContains(call, "--progress-bar");
    try testing.expect(std.mem.indexOf(u8, call, "-fsSL") == null);
    // SHA256SUMS.txt and the release listing: silent as before.
    for (try f.curlCalls()) |other| {
        if (std.mem.eql(u8, other, call)) continue;
        try testing.expect(std.mem.indexOf(u8, other, "--progress-bar") == null);
        try expectContains(other, "-fsSL");
    }
    try testing.expect(f.exists("home/.crane/nightly/nightly-2026-12-03/bin/crane-nightly"));
}

test "install: a HEAD request that fails (a signed asset URL may refuse one) still installs; the line names the archive without a size" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    const nightly = try oneNightly(&f);
    const r = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file, &.{}, &.{ .{ "CRANE_TEST_CURL_LOG", f.path("curl.log") }, .{ "CRANE_TEST_CURL_FAIL_HEAD", "1" } });
    try expectOk(r);
    try expectContains(r.stdout, try std.fmt.allocPrint(f.a, "Downloading {s}\n", .{nightly.asset}));
    try testing.expectEqualStrings("crane-nightly 2026-12-03 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
    // The HEAD was asked, with a time limit, and failed.
    var heads: usize = 0;
    for (try f.curlCalls()) |call| {
        if (std.mem.indexOf(u8, call, "-o ") != null) continue;
        if (std.mem.indexOf(u8, call, nightly.asset) == null) continue;
        heads += 1;
        try expectContains(call, "--max-time");
    }
    try testing.expectEqual(@as(usize, 1), heads);
    try f.expectNoTemp();
}

/// The settings file the installer writes for the machine `s` (uname -s).
fn settingsFile(f: Fixture, s: []const u8) []const u8 {
    return if (std.mem.eql(u8, s, "Darwin")) f.path("home/Library/Application Support/Crane/settings") else f.path("home/.config/crane/settings");
}

fn readSettings(f: Fixture, s: []const u8) !?[]const u8 {
    return std.Io.Dir.cwd().readFileAlloc(testing.io, settingsFile(f, s), f.a, .limited(1 << 16)) catch |err| switch (err) {
        error.FileNotFound => return null,
        else => return err,
    };
}

const crash_question = "Send crash reports to the Crane developers? [y/N]";

test "install: --crash-reports=on|off sets crash reports without asking, in the settings file every channel reads; its other lines are kept" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    {
        var f: Fixture = try .init(arena.allocator());
        defer f.deinit();
        _ = try oneNightly(&f);
        const linux: Machine = .{ .s = "Linux", .m = "x86_64" };
        const on = try f.run(linux, .file, &.{"--crash-reports=on"}, &.{});
        try expectOk(on);
        try testing.expectEqualStrings("crash-reports=on\n", (try readSettings(f, "Linux")).?);
        try testing.expect(std.mem.indexOf(u8, on.stderr, crash_question) == null);
        try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = settingsFile(f, "Linux"), .data = "# mine\nother=1\ncrash-reports=on\n" });
        const off = try f.run(linux, .file, &.{ "--crash-reports", "off" }, &.{});
        try expectOk(off);
        try testing.expectEqualStrings("# mine\nother=1\ncrash-reports=off\n", (try readSettings(f, "Linux")).?);
        const st = try std.Io.Dir.cwd().statFile(testing.io, settingsFile(f, "Linux"), .{});
        try testing.expectEqual(@as(u32, 0o600), @as(u32, @intCast(st.permissions.toMode() & 0o777)));
    }
    // macOS keeps it in Application Support.
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{"nightly-2026-12-03"});
    try f.release("nightly-2026-12-03", &.{"macos-arm64"}, "crane-nightly");
    try expectOk(try f.run(.{ .s = "Darwin", .m = "arm64" }, .file, &.{"--crash-reports=off"}, &.{}));
    try testing.expectEqualStrings("crash-reports=off\n", (try readSettings(f, "Darwin")).?);
    const bad = try f.run(.{ .s = "Darwin", .m = "arm64" }, .file, &.{"--crash-reports=maybe"}, &.{});
    try testing.expect(bad.code != 0);
    try expectContains(bad.stderr, "on or off");
}

test "install: with no terminal (CI, a log) nothing is asked and crash reports stay off" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    _ = try oneNightly(&f);
    for ([_]How{ .file, .bash_stdin }) |how| {
        const r = try f.run(.{ .s = "Linux", .m = "x86_64" }, how, &.{}, &.{});
        try expectOk(r);
        try testing.expect(std.mem.indexOf(u8, r.stderr, crash_question) == null);
        try testing.expect(std.mem.indexOf(u8, r.stdout, crash_question) == null);
        try testing.expectEqual(@as(?[]const u8, null), try readSettings(f, "Linux"));
    }
}

test "install: on a terminal it asks once, on the terminal: y turns crash reports on; n and an empty answer leave them off" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const cases = [_]struct { []const u8, []const u8 }{
        .{ "y\n", "crash-reports=on\n" },
        .{ "yes\n", "crash-reports=on\n" },
        .{ "n\n", "crash-reports=off\n" },
        .{ "\n", "crash-reports=off\n" },
    };
    for (cases) |case| {
        var f: Fixture = try .init(arena.allocator());
        defer f.deinit();
        _ = try oneNightly(&f);
        const r = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file_terminal, &.{}, &.{.{ "CRANE_TEST_INPUT", case[0] }});
        try expectOk(r);
        try expectContains(r.stdout, crash_question);
        try testing.expectEqualStrings(case[1], (try readSettings(f, "Linux")).?);
        // Asked once: the next install does not ask again, whatever is typed.
        const again = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file_terminal, &.{}, &.{.{ "CRANE_TEST_INPUT", "y\n" }});
        try expectOk(again);
        try testing.expect(std.mem.indexOf(u8, again.stdout, crash_question) == null);
        try testing.expectEqualStrings(case[1], (try readSettings(f, "Linux")).?);
    }
}

test "install: shellcheck finds nothing (when shellcheck is installed)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const result = std.process.run(a, testing.io, .{ .argv = &.{ "shellcheck", "--shell=sh", "--severity=style", fixtures.install_script } }) catch |err| switch (err) {
        error.FileNotFound => return error.SkipZigTest,
        else => return err,
    };
    if (result.term != .exited or result.term.exited != 0) {
        std.debug.print("shellcheck:\n{s}{s}\n", .{ result.stdout, result.stderr });
        return error.ShellcheckFindings;
    }
}
