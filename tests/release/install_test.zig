//! `install` (the repository's root), the one-line nightly installer:
//! `curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash`.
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
const give_up = @import("give_up");

/// How long an installer run on a terminal may take before the test calls it
/// a hang: the installer is waited for line by line and to its exit, and
/// this only turns a hang into a failure, far past any host stall (GH #452:
/// under a full Linux run the fixture's download reached 100% and the next
/// line came more than 30 s later, on a host whose disk was held in fsync).
/// The launcher's per-test limit (300 s) stays the outer one.
const terminal_give_up_ms = 120_000;

/// POSIX getpgrp(2): this process's group (libc's; std.c does not declare it).
extern "c" fn getpgrp() std.c.pid_t;

/// Waits for the installer's terminal to have output or end - for as long
/// as the run's give-up limit allows; error.TerminalTimedOut, with the
/// screen so far, once it passes.
fn waitForOutput(fd: std.c.fd_t, deadline: *const give_up.Deadline, step: usize, screen: []const u8) !void {
    while (true) {
        var fds = [_]std.c.pollfd{.{ .fd = fd, .events = std.c.POLL.IN, .revents = 0 }};
        // Each second, a look at the give-up limit: no wait here is a bound.
        if (std.c.poll(&fds, 1, 1_000) > 0) return;
        deadline.check("the installer's next screen line or its exit") catch {
            std.debug.print("terminal timed out at step {d}; the screen:\n{s}\n", .{ step, screen });
            return error.TerminalTimedOut;
        };
    }
}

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

/// What a fixture nightly publishes beside the program (Fixture.releaseWith).
const ReleaseOptions = struct {
    /// The archive's bin/ name (bin/crane in the archives before the
    /// channel rename).
    binary: []const u8 = "crane-nightly",
    /// The program's debug information: the CLI release's -symbols asset.
    symbols: bool = false,
    /// The C library's own release, libcrane-<tag>.
    library: bool = false,
    /// A real static library to ship as lib/libcrane.a (the pkg-config
    /// test's); a placeholder file otherwise.
    library_archive: ?[]const u8 = null,
    /// lib/crane-link.txt's line.
    link_line: []const u8 = "-lm",
};

/// A pseudo-terminal session (Fixture.runTerminal): its TERM (null: unset),
/// its size, and what is typed on it - each step's keys once its `wait`
/// text is on the terminal, after the previous step's.
const Terminal = struct {
    term: ?[]const u8 = "xterm-256color",
    rows: u16 = 24,
    cols: u16 = 80,
    steps: []const Step = &.{},
    /// Whether the mark settles (a second of frames - several on a pool
    /// Mac, whose sleeps stretch at a test's QoS); without, the
    /// installer's CRANE_NO_ANIMATION shows it at rest.
    animate: bool = false,
};

const Step = struct {
    wait: []const u8,
    keys: []const u8,
};

const TerminalRun = struct {
    /// The installer's exit status (255 when it never finished).
    code: u8,
    /// Everything written on the terminal.
    screen: []const u8,
    /// `stty -g` on the terminal before the installer ran, and after.
    before: []const u8,
    after: []const u8,
};

const Fixture = struct {
    a: std.mem.Allocator,
    tmp: testing.TmpDir,
    base: []const u8,
    /// Releases (vX.Y.Z) the listing marks pre-releases: withdrawn
    /// (docs/releasing.md, "Rolling back").
    withdrawn: []const []const u8 = &.{},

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
    /// archives before the channel rename). No symbols and no library, as
    /// the nightlies before 2026-12-08 were published.
    fn release(f: Fixture, tag: []const u8, targets: []const []const u8, binary: []const u8) !void {
        return f.releaseWith(tag, targets, .{ .binary = binary });
    }

    /// The nightly `tag` for `targets` as the release tool publishes it
    /// since 2026-12-08 (`o` says what): the CLI release - the program's
    /// archive and, with `symbols`, its -symbols asset beside it, one
    /// SHA256SUMS.txt for both - and, with `library`, the library's own
    /// release libcrane-<tag> with its own SHA256SUMS.txt.
    fn releaseWith(f: Fixture, tag: []const u8, targets: []const []const u8, o: ReleaseOptions) !void {
        const io = testing.io;
        const dir = try std.fmt.allocPrint(f.a, "releases/{s}", .{tag});
        try f.tmp.dir.createDirPath(io, dir);
        const lib_dir = try std.fmt.allocPrint(f.a, "releases/libcrane-{s}", .{tag});
        if (o.library) try f.tmp.dir.createDirPath(io, lib_dir);
        var sums: std.ArrayList(u8) = .empty;
        var lib_sums: std.ArrayList(u8) = .empty;
        for (targets) |target| {
            const name = try std.fmt.allocPrint(f.a, "crane-{s}-{s}", .{ tag, target });
            const src = try std.fmt.allocPrint(f.a, "src/{s}", .{name});
            try f.tmp.dir.createDirPath(io, src);
            const exe = try std.fmt.allocPrint(f.a, "{s}/{s}", .{ src, o.binary });
            try f.tmp.dir.writeFile(io, .{ .sub_path = exe, .data = try std.fmt.allocPrint(f.a,
                \\#!/bin/sh
                \\echo "{s} {s} (fixture {s})"
                \\
            , .{ o.binary, versionOfTag(tag), target }) });
            {
                var file = try f.tmp.dir.openFile(io, exe, .{});
                defer file.close(io);
                try file.setPermissions(io, .fromMode(0o755));
            }
            // The program carries its startup snapshot (GitHub #211): the
            // archive holds the binary alone, as the release tool packs it.
            const asset = try std.fmt.allocPrint(f.a, "{s}/{s}.tar.gz", .{ dir, name });
            _ = try package.write(testing.allocator, io, f.path(asset), name, &.{
                .{ .from = f.path(exe), .to = try std.fmt.allocPrint(f.a, "bin/{s}", .{o.binary}) },
            });
            try f.sum(&sums, asset);
            if (o.symbols) {
                // The release tool's: a macOS program's dSYM bundle, a Linux
                // program's .debug file, in the program's own top-level
                // directory so it unpacks beside it.
                const debug = if (std.mem.startsWith(u8, target, "macos"))
                    try std.fmt.allocPrint(f.a, "{s}.dSYM", .{o.binary})
                else
                    try std.fmt.allocPrint(f.a, "{s}.debug", .{o.binary});
                const debug_src = try std.fmt.allocPrint(f.a, "src/{s}-symbols/{s}", .{ name, debug });
                const contents = if (std.mem.startsWith(u8, target, "macos"))
                    try std.fmt.allocPrint(f.a, "{s}/Contents/Resources/DWARF/{s}", .{ debug_src, o.binary })
                else
                    debug_src;
                try f.tmp.dir.createDirPath(io, std.fs.path.dirname(contents).?);
                try f.tmp.dir.writeFile(io, .{ .sub_path = contents, .data = try std.fmt.allocPrint(f.a, "debug information of {s}", .{name}) });
                const symbols_asset = try std.fmt.allocPrint(f.a, "{s}/{s}-symbols.tar.gz", .{ dir, name });
                _ = try package.write(testing.allocator, io, f.path(symbols_asset), name, &.{
                    .{ .from = f.path(debug_src), .to = try std.fmt.allocPrint(f.a, "bin/{s}", .{debug}) },
                });
                try f.sum(&sums, symbols_asset);
            }
            if (o.library) {
                const lib_name = try std.fmt.allocPrint(f.a, "libcrane-{s}-{s}", .{ tag, target });
                const lib_src = try std.fmt.allocPrint(f.a, "src/{s}", .{lib_name});
                try f.tmp.dir.createDirPath(io, lib_src);
                const archive = try std.fmt.allocPrint(f.a, "{s}/libcrane.a", .{lib_src});
                if (o.library_archive) |real| {
                    try f.tmp.dir.writeFile(io, .{ .sub_path = archive, .data = try std.Io.Dir.cwd().readFileAlloc(io, real, f.a, .limited(16 << 20)) });
                } else try f.tmp.dir.writeFile(io, .{ .sub_path = archive, .data = try std.fmt.allocPrint(f.a, "libcrane of {s}", .{lib_name}) });
                const link_line = try std.fmt.allocPrint(f.a, "{s}/crane-link.txt", .{lib_src});
                try f.tmp.dir.writeFile(io, .{ .sub_path = link_line, .data = try std.fmt.allocPrint(f.a, "{s}\n", .{o.link_line}) });
                const header = try std.fmt.allocPrint(f.a, "{s}/crane.h", .{lib_src});
                try f.tmp.dir.writeFile(io, .{ .sub_path = header, .data = "/* fixture crane.h */\nconst char *crane_fixture_answer(void);\n" });
                const lib_asset = try std.fmt.allocPrint(f.a, "{s}/{s}.tar.gz", .{ lib_dir, lib_name });
                _ = try package.write(testing.allocator, io, f.path(lib_asset), lib_name, &.{
                    .{ .from = f.path(archive), .to = "lib/libcrane.a" },
                    .{ .from = f.path(link_line), .to = "lib/crane-link.txt" },
                    .{ .from = f.path(header), .to = "include/crane.h" },
                });
                try f.sum(&lib_sums, lib_asset);
            }
        }
        try f.tmp.dir.writeFile(io, .{ .sub_path = try std.fmt.allocPrint(f.a, "{s}/SHA256SUMS.txt", .{dir}), .data = sums.items });
        if (o.library) try f.tmp.dir.writeFile(io, .{ .sub_path = try std.fmt.allocPrint(f.a, "{s}/SHA256SUMS.txt", .{lib_dir}), .data = lib_sums.items });
    }

    fn isWithdrawn(f: Fixture, tag: []const u8) bool {
        for (f.withdrawn) |w| if (std.mem.eql(u8, w, tag)) return true;
        return false;
    }

    /// `asset`'s SHA256SUMS.txt line, appended to `sums`.
    fn sum(f: Fixture, sums: *std.ArrayList(u8), asset: []const u8) !void {
        const bytes = try f.tmp.dir.readFileAlloc(testing.io, asset, f.a, .limited(16 << 20));
        var digest: [32]u8 = undefined;
        std.crypto.hash.sha2.Sha256.hash(bytes, &digest, .{});
        try sums.print(f.a, "{x}  {s}\n", .{ &digest, std.fs.path.basename(asset) });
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
                \\    "url": "https://api.github.com/repos/crane-casa/crane/releases/{d}",
                \\    "tag_name": "{s}",
                \\    "name": "Crane ({s})",
                \\    "body": "tag_name: nightly-1999-01-01 is text, not a tag, nor is tag_name: v9.9.9",
                \\    "prerelease": {s}
                \\  }}{s}
                \\
            , .{ i, tag, tag, if (tag[0] == 'v' and std.ascii.isDigit(tag[1]) and !f.isWithdrawn(tag)) "false" else "true", if (i + 1 == all.items.len) "" else "," });
            try atom.print(f.a,
                \\  <entry>
                \\    <id>tag:github.com,2008:Repository/1/{s}</id>
                \\    <link rel="alternate" type="text/html" href="https://github.com/crane-casa/crane/releases/tag/{s}"/>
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

    /// The installer's environment: the test's HOME, the stubs first on
    /// PATH, the fixture's releases, no TERM (no terminal to draw on) and
    /// no CI, then `extra_env`.
    fn environ(f: Fixture, machine: Machine, extra_env: []const [2][]const u8) !std.process.Environ.Map {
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
        return env;
    }

    fn run(f: Fixture, machine: Machine, how: How, args: []const []const u8, extra_env: []const [2][]const u8) !Run {
        var env = try f.environ(machine, extra_env);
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
        const deadline: give_up.Deadline = .start(terminal_give_up_ms);
        while (true) {
            try waitForOutput(out_fd, &deadline, 0, out.items);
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

    /// Run the installer on a pseudo-terminal of its own - script(1), as
    /// `file_terminal` - with TERM, size and keys as `t` says. A wrapper on
    /// that terminal records `stty -g` before and after the installer and
    /// its exit status; the wrapper catches SIGINT, so a Ctrl-C typed on the
    /// terminal ends the installer but not the record. The keyboard stays
    /// open until the terminal closes (BSD script would type an end-of-file
    /// character when it closed).
    fn runTerminal(f: Fixture, machine: Machine, args: []const []const u8, extra_env: []const [2][]const u8, t: Terminal) !TerminalRun {
        const io = testing.io;
        try f.tmp.dir.writeFile(io, .{ .sub_path = "term.sh", .data =
            \\trap : INT
            \\# The terminal session's process group, which a give-up kills whole.
            \\ps -o pgid= -p $$ | tr -d ' ' >"$CRANE_TEST_DIR/term.pgid"
            \\stty rows "$CRANE_TEST_ROWS" cols "$CRANE_TEST_COLS"
            \\stty -g >"$CRANE_TEST_DIR/stty.before"
            \\rm -f "$CRANE_TEST_DIR/status" "$CRANE_TEST_DIR/stty.after"
            \\# CRANE_TEST_STTY_FAIL: an stty that fails, first on the installer's PATH only.
            \\stub=""
            \\if [ -n "${CRANE_TEST_STTY_FAIL:-}" ]; then
            \\    mkdir -p "$CRANE_TEST_DIR/stub"
            \\    printf '#!/bin/sh\nexit 1\n' >"$CRANE_TEST_DIR/stub/stty"
            \\    chmod +x "$CRANE_TEST_DIR/stub/stty"
            \\    stub="$CRANE_TEST_DIR/stub:"
            \\fi
            \\PATH="$stub$PATH" /bin/sh "$CRANE_TEST_SCRIPT" "$@"
            \\echo $? >"$CRANE_TEST_DIR/status"
            \\stty -g >"$CRANE_TEST_DIR/stty.after"
            \\
        });
        var env = try f.environ(machine, extra_env);
        if (t.term) |term| try env.put("TERM", term);
        if (!t.animate and env.get("CRANE_NO_ANIMATION") == null) try env.put("CRANE_NO_ANIMATION", "1");
        try env.put("CRANE_TEST_ROWS", try std.fmt.allocPrint(f.a, "{d}", .{t.rows}));
        try env.put("CRANE_TEST_COLS", try std.fmt.allocPrint(f.a, "{d}", .{t.cols}));
        try env.put("CRANE_TEST_DIR", f.base);
        try env.put("CRANE_TEST_SCRIPT", fixtures.install_script);
        var argv: std.ArrayList([]const u8) = .empty;
        if (builtin.os.tag.isDarwin()) {
            try argv.appendSlice(f.a, &.{ "script", "-q", "/dev/null", "/bin/sh", f.path("term.sh") });
            try argv.appendSlice(f.a, args);
        } else {
            var command: std.ArrayList(u8) = .empty;
            try command.print(f.a, "/bin/sh '{s}'", .{f.path("term.sh")});
            for (args) |arg| try command.print(f.a, " '{s}'", .{arg});
            try argv.appendSlice(f.a, &.{ "script", "-qec", command.items, "/dev/null" });
        }
        var child = try std.process.spawn(io, .{ .argv = argv.items, .environ_map = &env, .stdin = .pipe, .stdout = .pipe, .stderr = .ignore });
        defer child.kill(io);
        const out_fd = child.stdout.?.handle;
        var out: std.ArrayList(u8) = .empty;
        var chunk: [4096]u8 = undefined;
        var step: usize = 0;
        var from: usize = 0;
        const deadline: give_up.Deadline = .start(terminal_give_up_ms);
        while (true) {
            waitForOutput(out_fd, &deadline, step, out.items) catch |err| {
                // A hung installer outlives script(1)'s kill: end its
                // session's process group, so no test's leftovers run on.
                f.killTerminalGroup();
                return err;
            };
            const n = std.c.read(out_fd, &chunk, chunk.len);
            if (n <= 0) break;
            try out.appendSlice(f.a, chunk[0..@intCast(n)]);
            while (step < t.steps.len) {
                const at = std.mem.indexOfPos(u8, out.items, from, t.steps[step].wait) orelse break;
                from = at + t.steps[step].wait.len;
                var rest = t.steps[step].keys;
                while (rest.len > 0) {
                    const w = std.c.write(child.stdin.?.handle, rest.ptr, rest.len);
                    if (w <= 0) break;
                    rest = rest[@intCast(w)..];
                }
                step += 1;
            }
        }
        if (child.stdin) |in| {
            in.close(io);
            child.stdin = null;
        }
        child.stdout.?.close(io);
        child.stdout = null;
        _ = try child.wait(io);
        if (step < t.steps.len) {
            std.debug.print("the terminal closed before step {d} ({s}); the screen:\n{s}\n", .{ step, t.steps[step].wait, out.items });
            return error.StepNeverReached;
        }
        const status = f.tmp.dir.readFileAlloc(io, "status", f.a, .limited(64)) catch "255";
        return .{
            .code = std.fmt.parseInt(u8, std.mem.trim(u8, status, " \r\n"), 10) catch 255,
            .screen = out.items,
            .before = std.mem.trim(u8, f.tmp.dir.readFileAlloc(io, "stty.before", f.a, .limited(4096)) catch "", " \r\n"),
            .after = std.mem.trim(u8, f.tmp.dir.readFileAlloc(io, "stty.after", f.a, .limited(4096)) catch "", " \r\n"),
        };
    }

    /// SIGKILL to the process group runTerminal's wrapper recorded (term.pgid):
    /// the installer and everything it started. Nothing when there is none.
    fn killTerminalGroup(f: Fixture) void {
        const text = f.tmp.dir.readFileAlloc(testing.io, "term.pgid", f.a, .limited(64)) catch return;
        const pgid = std.fmt.parseInt(std.c.pid_t, std.mem.trim(u8, text, " \r\n"), 10) catch return;
        // Never this test's own group: script(1) gives the session its own.
        if (pgid <= 1 or pgid == getpgrp()) return;
        _ = std.c.kill(-pgid, .KILL);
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

/// What a fixture program prints as its version: a nightly's date, a
/// release's version (its tag without the v).
fn versionOfTag(tag: []const u8) []const u8 {
    if (std.mem.startsWith(u8, tag, "nightly-")) return tag["nightly-".len..];
    if (std.mem.startsWith(u8, tag, "v")) return tag[1..];
    return tag;
}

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

/// The terminal's settings after the installer are those it had before
/// (`stty -g`, field by field). One bit is not a setting: macOS's kernel
/// sets PENDIN (lflag 0x20000000, sys/termios.h: "retype pending input
/// (state)") whenever a terminal goes back to canonical mode, and clears it
/// at the next read - BSD's ttioctl, TIOCSETA - so it is masked there.
fn expectSameTerminal(r: TerminalRun) !void {
    if (r.before.len == 0 or r.after.len == 0) {
        std.debug.print("stty -g before: '{s}', after: '{s}'\n", .{ r.before, r.after });
        return error.TerminalNotRecorded;
    }
    var before = std.mem.splitScalar(u8, r.before, ':');
    var after = std.mem.splitScalar(u8, r.after, ':');
    while (true) {
        const b = before.next();
        const a = after.next();
        if (b == null and a == null) return;
        if (b == null or a == null) return error.TerminalChanged;
        if (std.mem.eql(u8, b.?, a.?)) continue;
        if (builtin.os.tag.isDarwin() and std.mem.startsWith(u8, b.?, "lflag=") and std.mem.startsWith(u8, a.?, "lflag=")) {
            const pendin: u64 = 0x20000000;
            const lb = try std.fmt.parseInt(u64, b.?["lflag=".len..], 16);
            const la = try std.fmt.parseInt(u64, a.?["lflag=".len..], 16);
            if (lb & ~pendin == la & ~pendin) continue;
        }
        std.debug.print("stty -g before: {s}\nstty -g after:  {s}\n", .{ r.before, r.after });
        return error.TerminalChanged;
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
        const r = try f.run(case.machine, .file, &.{"--cli"}, &.{});
        try expectOk(r);
        const want = try std.fmt.allocPrint(f.a, "crane-nightly 2026-12-03 (fixture {s})", .{case.target});
        try testing.expectEqualStrings(want, try f.launch("home/.local/bin/crane-nightly"));
        try testing.expectEqualStrings(f.path("home/.crane/nightly/current/bin/crane-nightly"), try f.linkTarget("home/.local/bin/crane-nightly"));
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
        try expectOk(try f.run(.{ .s = "Linux", .m = "x86_64" }, how, &.{"--cli"}, &.{}));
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
        const r = try f.run(case.machine, .file, &.{"--cli"}, &.{});
        try testing.expect(r.code != 0);
        try expectContains(r.stderr, case.detected);
        try expectContains(r.stderr, "https://github.com/crane-casa/crane#building-from-source");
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
    const r = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file, &.{"--cli"}, &.{});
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
    const bad = try f.run(.{ .s = "Darwin", .m = "arm64" }, .file, &.{ "--version", "9.8.7" }, &.{});
    try testing.expect(bad.code != 0);
    try expectContains(bad.stderr, "a release's tag is vX.Y.Z, a nightly's nightly-YYYY-MM-DD");
    // A release's tag that is not published.
    const absent = try f.run(.{ .s = "Darwin", .m = "arm64" }, .file, &.{ "--version", "v9.8.7" }, &.{});
    try testing.expect(absent.code != 0);
    try expectContains(absent.stderr, "v9.8.7: no such release");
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
    try expectOk(try f.run(linux, .file, &.{"--cli"}, &.{}));
    // 12-03 current, 12-02 kept to roll back to, 12-01 gone.
    try testing.expectEqualStrings("nightly-2026-12-03", try f.linkTarget("home/.crane/nightly/current"));
    try testing.expect(f.exists("home/.crane/nightly/nightly-2026-12-02"));
    try testing.expect(!f.exists("home/.crane/nightly/nightly-2026-12-01"));
    // The same nightly again: still installed, still current, its previous kept.
    try expectOk(try f.run(linux, .file, &.{"--cli"}, &.{}));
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
    try expectOk(try f.run(mac, .file, &.{"--cli"}, &.{}));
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
    try expectOk(try f.run(.{ .s = "Linux", .m = "x86_64" }, .file, &.{"--cli"}, &.{}));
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
    try expectOk(try f.run(.{ .s = "Linux", .m = "x86_64" }, .file, &.{"--cli"}, &.{.{ "CRANE_INSTALL_API", gone }}));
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
    // The line says what wrote it: the program and Crane's repository.
    try expectContains(rc, "# crane-nightly (https://github.com/crane-casa/crane)\n");
}

test "install: --help says what it does and touches nothing" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    const r = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file, &.{"--help"}, &.{});
    try expectOk(r);
    for ([_][]const u8{ "crane-nightly", "--version", "--uninstall", "--list", "--rollback", "--bin-dir", "--modify-path", "CRANE_INSTALL_DIR", "--components=<list>", crash_flag_note }) |word| try expectContains(r.stdout, word);
    // The one-line installer it names is the organization's (crane-casa since
    // 2026-12-17: github.com/zig-whatwg only redirects there).
    try expectContains(r.stdout, "curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash\n");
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
    const r = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file, &.{"--cli"}, &.{.{ "CRANE_TEST_CURL_LOG", f.path("curl.log") }});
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
    const r = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file, &.{"--cli"}, &.{ .{ "CRANE_TEST_CURL_LOG", f.path("curl.log") }, .{ "CRANE_TEST_CURL_FAIL_HEAD", "1" } });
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

test "install: with flags and no terminal (CI, a log) nothing is asked, crash reports stay off, and one line says so" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    _ = try oneNightly(&f);
    for ([_]How{ .file, .bash_stdin }) |how| {
        const r = try f.run(.{ .s = "Linux", .m = "x86_64" }, how, &.{"--cli"}, &.{});
        try expectOk(r);
        try testing.expect(std.mem.indexOf(u8, r.stderr, crash_question) == null);
        try testing.expect(std.mem.indexOf(u8, r.stdout, crash_question) == null);
        try expectContains(r.stdout, "crash reports: off (not asked: no terminal; --crash-reports=on|off sets it)\n");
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
        const r = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file_terminal, &.{"--cli"}, &.{.{ "CRANE_TEST_INPUT", case[0] }});
        try expectOk(r);
        try expectContains(r.stdout, crash_note_short);
        try expectContains(r.stdout, crash_question);
        try testing.expectEqualStrings(case[1], (try readSettings(f, "Linux")).?);
        // Asked once: the next install does not ask again, whatever is
        // typed, and names the saved answer instead (queue 323).
        const again = try f.run(.{ .s = "Linux", .m = "x86_64" }, .file_terminal, &.{"--cli"}, &.{.{ "CRANE_TEST_INPUT", "y\n" }});
        try expectOk(again);
        try testing.expect(std.mem.indexOf(u8, again.stdout, crash_question) == null);
        const saved = case[1]["crash-reports=".len .. case[1].len - 1];
        try expectContains(again.stdout, try std.fmt.allocPrint(f.a, "crash reports: {s} (your saved choice; crane-nightly crash-reports on|off changes it)", .{saved}));
        try testing.expectEqualStrings(case[1], (try readSettings(f, "Linux")).?);
    }
}

// ---- Components, the menu and the flags that replace it (GitHub #215) ----

/// What the installer prints when it cannot draw its menu and was given no
/// option: the flags, and examples of the one-liner with them.
const flag_words = [_][]const u8{ "--components=cli,lib,symbols", "--cli", "--lib", "--symbols", "--crash-reports=on|off", crash_flag_note, "| bash -s -- --cli" };

/// Where crash reports go and what they hold, wherever the choice is
/// offered ([ruling inst1-5]): the flags' line, the line before the y/N
/// question, and the menu's lines under its row beside the mark and alone.
const crash_flag_note = "(to Sentry; no personal data; default off)";
const crash_note_short = "Crash reports go to Sentry (sentry.io) and hold only the build, OS, crash kind and stack offsets - no URLs, pages, files or identifiers.";
const crash_note_beside = [_][]const u8{
    "Sent to the Crane developers' Sentry",
    "(sentry.io): build, OS, crash kind,",
    "stack offsets. Never URLs, pages,",
    "files, environment, location or IDs.",
    "See crane-nightly crash-reports show",
};
const crash_note_alone = [_][]const u8{
    "Sent to the Crane developers' Sentry (sentry.io): the",
    "build, OS, crash kind and stack offsets. Never URLs,",
    "pages, files, environment, location or IDs of you.",
    "See crane-nightly crash-reports show",
};

/// The menu's last line: once it is on the terminal, the menu reads keys.
const menu_ready = "q quits";

const linux_x86: Machine = .{ .s = "Linux", .m = "x86_64" };
const nightly_dir = "home/.crane/nightly/nightly-2026-12-03";

/// A fixture with the 12-03 nightly published as the release tool does
/// since 12-08: the program, its symbols and the library, every target.
fn fullNightly(f: *Fixture) !void {
    try f.listing(&.{"nightly-2026-12-03"});
    try f.releaseWith("nightly-2026-12-03", &all_targets, .{ .symbols = true, .library = true });
}

fn expectNothingInstalled(f: Fixture) !void {
    try testing.expect(!f.exists("home/.crane"));
    try testing.expect(!f.exists("home/.local/bin/crane-nightly"));
}

fn expectLibrary(f: Fixture, dir: []const u8) !void {
    for ([_][]const u8{ "lib/libcrane.a", "lib/crane-link.txt", "include/crane.h", "lib/pkgconfig/crane.pc" }) |rel| {
        const p = try std.fmt.allocPrint(f.a, "{s}/{s}", .{ dir, rel });
        if (!f.exists(p)) {
            std.debug.print("missing {s}\n", .{p});
            return error.LibraryNotInstalled;
        }
    }
}

test "install: with no option and no terminal it installs nothing and prints the flags to use, with examples (exit 2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    for ([_]How{ .file, .bash_stdin, .sh_stdin }) |how| {
        const r = try f.run(linux_x86, how, &.{}, &.{.{ "CRANE_TEST_CURL_LOG", f.path("curl.log") }});
        try testing.expectEqual(@as(u8, 2), r.code);
        // Unset; bash, macOS's sh, sets an unset TERM to dumb.
        if (std.mem.indexOf(u8, r.stderr, "TERM is not set") == null) try expectContains(r.stderr, "TERM is dumb");
        for (flag_words) |word| try expectContains(r.stderr, word);
        try expectNothingInstalled(f);
        // Nothing fetched either.
        try testing.expect(!f.exists("curl.log"));
        try f.expectNoTemp();
    }
}

test "install: a terminal that cannot draw the menu (TERM=dumb, CI set, a window under 40x12, no /dev/tty) gets the flags instead, and nothing is installed" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    const cases = [_]struct { t: Terminal, env: []const [2][]const u8, why: []const u8 }{
        .{ .t = .{ .term = "dumb" }, .env = &.{}, .why = "TERM is dumb" },
        .{ .t = .{}, .env = &.{.{ "CI", "true" }}, .why = "CI is set" },
        .{ .t = .{ .rows = 11, .cols = 40 }, .env = &.{}, .why = "40x11" },
        .{ .t = .{ .rows = 30, .cols = 39 }, .env = &.{}, .why = "39x30" },
    };
    for (cases) |case| {
        const r = try f.runTerminal(linux_x86, &.{}, case.env, case.t);
        try testing.expectEqual(@as(u8, 2), r.code);
        try expectContains(r.screen, case.why);
        for (flag_words) |word| try expectContains(r.screen, word);
        try testing.expect(std.mem.indexOf(u8, r.screen, menu_ready) == null);
        try expectNothingInstalled(f);
        try expectSameTerminal(r);
    }
    // No terminal at all (`docker run` without -t, ssh without one): a
    // session of its own has no /dev/tty. util-linux's setsid(1) makes one.
    if (builtin.os.tag != .linux) return;
    const env = try f.environ(linux_x86, &.{.{ "TERM", "xterm-256color" }});
    const result = std.process.run(f.a, testing.io, .{ .argv = &.{ "setsid", "-w", "/bin/sh", fixtures.install_script }, .environ_map = &env }) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    try testing.expectEqual(@as(u8, 2), switch (result.term) {
        .exited => |c| c,
        else => 255,
    });
    try expectContains(result.stderr, "/dev/tty");
    for (flag_words) |word| try expectContains(result.stderr, word);
    try expectNothingInstalled(f);
}

test "install: --lib installs the C library alone - libcrane.a, crane.h, the link line and a pkg-config file made from it - checked against the library's own SHA256SUMS.txt, and names its paths" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    const r = try f.run(linux_x86, .file, &.{"--lib"}, &.{.{ "CRANE_TEST_CURL_LOG", f.path("curl.log") }});
    try expectOk(r);
    try expectLibrary(f, nightly_dir);
    try testing.expect(!f.exists(nightly_dir ++ "/bin"));
    try testing.expect(!f.exists("home/.local/bin/crane-nightly"));
    try testing.expectEqualStrings("nightly-2026-12-03", try f.linkTarget("home/.crane/nightly/current"));
    const pc = try f.tmp.dir.readFileAlloc(testing.io, nightly_dir ++ "/lib/pkgconfig/crane.pc", f.a, .limited(1 << 16));
    try expectContains(pc, try std.fmt.allocPrint(f.a, "prefix={s}\n", .{f.path(nightly_dir)}));
    try expectContains(pc, "libdir=${prefix}/lib\n");
    try expectContains(pc, "includedir=${prefix}/include\n");
    try expectContains(pc, "Name: crane\n");
    try expectContains(pc, "URL: https://github.com/crane-casa/crane\n");
    try expectContains(pc, "Version: 2026.12.03\n");
    try expectContains(pc, "Cflags: -I${includedir}\n");
    try expectContains(pc, "Libs: -L${libdir} -lcrane -lm\n");
    try expectContains(r.stdout, try std.fmt.allocPrint(f.a, "export PKG_CONFIG_PATH=\"{s}:$PKG_CONFIG_PATH\"\n", .{f.path("home/.crane/nightly/current/lib/pkgconfig")}));
    try expectContains(r.stdout, f.path("home/.crane/nightly/current/lib/libcrane.a"));
    try expectContains(r.stdout, f.path("home/.crane/nightly/current/include/crane.h"));
    var checked = false;
    for (try f.curlCalls()) |call| {
        if (std.mem.indexOf(u8, call, "libcrane-nightly-2026-12-03/SHA256SUMS.txt") != null) checked = true;
    }
    try testing.expect(checked);
    try f.expectNoTemp();
}

test "install: --symbols puts the program's debug information beside it, where a crash's backtrace looks for it (a macOS dSYM, a Linux .debug)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const cases = [_]struct { machine: Machine, debug: []const u8 }{
        .{ .machine = .{ .s = "Darwin", .m = "arm64" }, .debug = "bin/crane-nightly.dSYM/Contents/Resources/DWARF/crane-nightly" },
        .{ .machine = linux_x86, .debug = "bin/crane-nightly.debug" },
    };
    for (cases) |case| {
        var f: Fixture = try .init(arena.allocator());
        defer f.deinit();
        try fullNightly(&f);
        try expectOk(try f.run(case.machine, .file, &.{ "--cli", "--symbols" }, &.{}));
        try testing.expect(f.exists(try std.fmt.allocPrint(f.a, "{s}/{s}", .{ nightly_dir, case.debug })));
        try testing.expect(f.exists(nightly_dir ++ "/bin/crane-nightly"));
        try testing.expect(f.exists("home/.local/bin/crane-nightly"));
        try testing.expect(!f.exists(nightly_dir ++ "/lib"));
    }
}

test "install: --components=cli,lib,symbols installs all three, as --cli --lib --symbols does; an unknown component is refused" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    for ([_][]const []const u8{ &.{"--components=cli,lib,symbols"}, &.{ "--components", "symbols,lib,cli" }, &.{ "--cli", "--lib", "--symbols" } }) |args| {
        var f: Fixture = try .init(arena.allocator());
        defer f.deinit();
        try fullNightly(&f);
        try expectOk(try f.run(linux_x86, .file, args, &.{}));
        try expectLibrary(f, nightly_dir);
        try testing.expect(f.exists(nightly_dir ++ "/bin/crane-nightly.debug"));
        try testing.expectEqualStrings("crane-nightly 2026-12-03 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
    }
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    const bad = try f.run(linux_x86, .file, &.{"--components=cli,frobs"}, &.{});
    try testing.expect(bad.code != 0);
    try expectContains(bad.stderr, "frobs");
    try expectNothingInstalled(f);
}

test "install: components add to their nightly's directory; a newer nightly holds only what is chosen, and without the program the crane-nightly link goes, with a line; --rollback brings it back" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{ "nightly-2026-12-02", "nightly-2026-12-03" });
    for ([_][]const u8{ "nightly-2026-12-02", "nightly-2026-12-03" }) |tag| try f.releaseWith(tag, &all_targets, .{ .symbols = true, .library = true });
    try expectOk(try f.run(linux_x86, .file, &.{ "--cli", "--version", "nightly-2026-12-02" }, &.{}));
    // The library for the same nightly joins its program.
    try expectOk(try f.run(linux_x86, .file, &.{ "--lib", "--version", "nightly-2026-12-02" }, &.{}));
    try expectLibrary(f, "home/.crane/nightly/nightly-2026-12-02");
    try testing.expectEqualStrings("crane-nightly 2026-12-02 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
    // A newer nightly, the library alone: no program there, so no link.
    const r = try f.run(linux_x86, .file, &.{"--lib"}, &.{});
    try expectOk(r);
    try expectLibrary(f, nightly_dir);
    try testing.expect(!f.exists(nightly_dir ++ "/bin"));
    try testing.expectEqualStrings("nightly-2026-12-03", try f.linkTarget("home/.crane/nightly/current"));
    try testing.expectEqualStrings("nightly-2026-12-02", try f.linkTarget("home/.crane/nightly/previous"));
    try testing.expect(!f.exists("home/.local/bin/crane-nightly"));
    try expectContains(r.stdout, try std.fmt.allocPrint(f.a, "removed {s}", .{f.path("home/.local/bin/crane-nightly")}));
    try expectContains(r.stdout, "--rollback");
    // --rollback: the nightly with the program again, linked.
    try expectOk(try f.run(linux_x86, .file, &.{"--rollback"}, &.{}));
    try testing.expectEqualStrings("crane-nightly 2026-12-02 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
}

test "install: a nightly published without a library or symbols (those before 2026-12-08) refuses the one asked for by name, and installs nothing" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{"nightly-2026-12-03"});
    try f.release("nightly-2026-12-03", &all_targets, "crane-nightly");
    const lib = try f.run(linux_x86, .file, &.{ "--cli", "--lib" }, &.{});
    try testing.expect(lib.code != 0);
    try expectContains(lib.stderr, "libcrane-nightly-2026-12-03");
    try expectNothingInstalled(f);
    const symbols = try f.run(linux_x86, .file, &.{ "--cli", "--symbols" }, &.{});
    try testing.expect(symbols.code != 0);
    try expectContains(symbols.stderr, "debug symbols");
    try expectNothingInstalled(f);
    try f.expectNoTemp();
}

test "install: a library whose SHA-256 is not its release's SHA256SUMS.txt's is refused, and nothing is installed" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    const asset = "releases/libcrane-nightly-2026-12-03/libcrane-nightly-2026-12-03-linux-x86_64.tar.gz";
    const bytes = try f.tmp.dir.readFileAlloc(testing.io, asset, f.a, .limited(1 << 20));
    bytes[bytes.len - 1] ^= 0xff;
    try f.tmp.dir.writeFile(testing.io, .{ .sub_path = asset, .data = bytes });
    const r = try f.run(linux_x86, .file, &.{ "--cli", "--lib" }, &.{});
    try testing.expect(r.code != 0);
    try expectContains(r.stderr, "SHA-256");
    try testing.expect(!f.exists(nightly_dir));
    try testing.expect(!f.exists("home/.local/bin/crane-nightly"));
    try f.expectNoTemp();
}

test "install: --list names what each nightly holds; --uninstall removes every component" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    try expectOk(try f.run(linux_x86, .file, &.{"--components=cli,lib,symbols"}, &.{}));
    const listed = try f.run(linux_x86, .file, &.{"--list"}, &.{});
    try expectOk(listed);
    try expectContains(listed.stdout, "nightly-2026-12-03 (current): program, library, debug symbols\n");
    try expectOk(try f.run(linux_x86, .file, &.{"--uninstall"}, &.{}));
    try expectNothingInstalled(f);
}

test "install: with flags, a saved crash-report choice is named in one line (queue 323)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    _ = try oneNightly(&f);
    const settings = settingsFile(f, "Linux");
    try std.Io.Dir.cwd().createDirPath(testing.io, std.fs.path.dirname(settings).?);
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = settings, .data = "crash-reports=on\n" });
    const r = try f.run(linux_x86, .file, &.{"--cli"}, &.{});
    try expectOk(r);
    try expectContains(r.stdout, "crash reports: on (your saved choice; crane-nightly crash-reports on|off changes it)\n");
    try testing.expectEqualStrings("crash-reports=on\n", (try readSettings(f, "Linux")).?);
}

test "install: a C program builds against the installed library with pkg-config alone, and runs (when cc, ar and pkg-config are installed)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    const io = testing.io;
    var tools: std.process.Environ.Map = .init(f.a);
    try tools.put("PATH", "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin");
    try tools.put("HOME", f.path("home"));
    const have = try std.process.run(f.a, io, .{ .argv = &.{ "/bin/sh", "-c", "command -v cc && command -v ar && command -v pkg-config" }, .environ_map = &tools });
    if (have.term != .exited or have.term.exited != 0) return error.SkipZigTest;
    // A static library standing in for libcrane.a: the one function the
    // fixture crane.h declares.
    try f.tmp.dir.createDirPath(io, "c");
    try f.tmp.dir.writeFile(io, .{ .sub_path = "c/crane.c", .data = "const char *crane_fixture_answer(void) { return \"ran 42\"; }\n" });
    try f.tmp.dir.writeFile(io, .{ .sub_path = "c/app.c", .data = "#include <stdio.h>\n#include \"crane.h\"\nint main(void) { puts(crane_fixture_answer()); return 0; }\n" });
    const build = try std.process.run(f.a, io, .{ .argv = &.{ "/bin/sh", "-c", "cd \"$1\" && cc -c crane.c -o crane.o && ar rcs libcrane.a crane.o", "sh", f.path("c") }, .environ_map = &tools });
    if (build.term != .exited or build.term.exited != 0) {
        std.debug.print("cc/ar:\n{s}{s}\n", .{ build.stdout, build.stderr });
        return error.FixtureLibraryFailed;
    }
    try f.listing(&.{"nightly-2026-12-03"});
    try f.releaseWith("nightly-2026-12-03", &.{"linux-x86_64"}, .{ .library = true, .library_archive = f.path("c/libcrane.a"), .link_line = "-lm" });
    const r = try f.run(linux_x86, .file, &.{"--lib"}, &.{});
    try expectOk(r);
    // The PKG_CONFIG_PATH line the installer printed, as a person pastes it.
    const start = (std.mem.indexOf(u8, r.stdout, "export PKG_CONFIG_PATH=") orelse return error.NoPkgConfigLine);
    const line = r.stdout[start .. std.mem.indexOfScalarPos(u8, r.stdout, start, '\n') orelse r.stdout.len];
    const compile = try std.process.run(f.a, io, .{
        .argv = &.{ "/bin/sh", "-c", try std.fmt.allocPrint(f.a, "{s} && cd \"$1\" && cc app.c $(pkg-config --cflags --libs crane) -o app && ./app", .{line}), "sh", f.path("c") },
        .environ_map = &tools,
    });
    if (compile.term != .exited or compile.term.exited != 0) {
        std.debug.print("compile:\n{s}{s}\n", .{ compile.stdout, compile.stderr });
        return error.ConsumerFailed;
    }
    try testing.expectEqualStrings("ran 42\n", compile.stdout);
}

test "install: on a terminal with no option, the menu - the logo, the nightly, the three components with their sizes, the crash-report row; Enter installs what is checked, the program by default" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    const r = try f.runTerminal(linux_x86, &.{}, &.{}, .{ .steps = &.{.{ .wait = menu_ready, .keys = "\r" }} });
    try testing.expectEqual(@as(u8, 0), r.code);
    for ([_][]const u8{ "C R A N E", "nightly-2026-12-03", "linux-x86_64", "> [x] Program", "  [ ] Library", "  [ ] Debug symbols", "  [ ] Crash reports", "not set" }) |word| try expectContains(r.screen, word);
    for ([_][]const u8{ "crane-nightly-2026-12-03-linux-x86_64.tar.gz", "crane-nightly-2026-12-03-linux-x86_64-symbols.tar.gz" }) |asset| {
        const st = try f.tmp.dir.statFile(testing.io, try std.fmt.allocPrint(f.a, "releases/nightly-2026-12-03/{s}", .{asset}), .{});
        try expectContains(r.screen, try f.sizeText(st.size));
    }
    try testing.expectEqualStrings("crane-nightly 2026-12-03 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
    try testing.expect(!f.exists(nightly_dir ++ "/lib"));
    // The row was shown: that is the one time it is asked; off unless checked.
    try testing.expectEqualStrings("crash-reports=off\n", (try readSettings(f, "Linux")).?);
    // Drawn on the alternate screen with the cursor hidden; both undone, and
    // the terminal's settings as they were.
    try expectContains(r.screen, "\x1b[?1049h\x1b[?25l");
    const hidden = std.mem.lastIndexOf(u8, r.screen, "\x1b[?25l").?;
    try testing.expect(std.mem.indexOfPos(u8, r.screen, hidden, "\x1b[?25h") != null);
    try testing.expect(std.mem.indexOfPos(u8, r.screen, hidden, "\x1b[?1049l") != null);
    try expectSameTerminal(r);
}

test "install: in the menu, Space and the arrow keys choose: the library without the program" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    const r = try f.runTerminal(linux_x86, &.{}, &.{}, .{ .steps = &.{
        .{ .wait = menu_ready, .keys = " " },
        .{ .wait = "> [ ] Program", .keys = "\x1b[B" },
        .{ .wait = "> [ ] Library", .keys = " " },
        .{ .wait = "> [x] Library", .keys = "\r" },
    } });
    try testing.expectEqual(@as(u8, 0), r.code);
    try expectLibrary(f, nightly_dir);
    try testing.expect(!f.exists(nightly_dir ++ "/bin"));
    try testing.expect(!f.exists("home/.local/bin/crane-nightly"));
    try expectSameTerminal(r);
}

test "install: in the menu j and k move too; q cancels with nothing installed (exit 1), the terminal restored" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    const r = try f.runTerminal(linux_x86, &.{}, &.{}, .{ .steps = &.{
        .{ .wait = menu_ready, .keys = "j" },
        .{ .wait = "> [ ] Library", .keys = "k" },
        .{ .wait = "> [x] Program", .keys = "q" },
    } });
    try testing.expectEqual(@as(u8, 1), r.code);
    try expectNothingInstalled(f);
    try testing.expectEqual(@as(?[]const u8, null), try readSettings(f, "Linux"));
    try expectSameTerminal(r);
    const hidden = std.mem.lastIndexOf(u8, r.screen, "\x1b[?25l").?;
    try testing.expect(std.mem.indexOfPos(u8, r.screen, hidden, "\x1b[?25h") != null);
    try f.expectNoTemp();
}

test "install: Ctrl-C in the menu installs nothing and restores the terminal (stty -g before == after)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    const r = try f.runTerminal(linux_x86, &.{}, &.{}, .{ .steps = &.{.{ .wait = menu_ready, .keys = "\x03" }} });
    try testing.expectEqual(@as(u8, 130), r.code);
    try expectNothingInstalled(f);
    try testing.expect(r.before.len > 0);
    try expectSameTerminal(r);
    const hidden = std.mem.lastIndexOf(u8, r.screen, "\x1b[?25l").?;
    try testing.expect(std.mem.indexOfPos(u8, r.screen, hidden, "\x1b[?25h") != null);
    try testing.expect(std.mem.indexOfPos(u8, r.screen, hidden, "\x1b[?1049l") != null);
    try f.expectNoTemp();
}

test "install: the menu checks what the current nightly holds, and its crash-report row saves what it shows" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    try expectOk(try f.run(linux_x86, .file, &.{"--components=cli,lib"}, &.{}));
    const r = try f.runTerminal(linux_x86, &.{}, &.{}, .{ .steps = &.{
        .{ .wait = "  [x] Library", .keys = "jjj" },
        .{ .wait = "> [ ] Crash reports", .keys = " " },
        .{ .wait = "> [x] Crash reports", .keys = "\r" },
    } });
    try testing.expectEqual(@as(u8, 0), r.code);
    try testing.expectEqualStrings("crash-reports=on\n", (try readSettings(f, "Linux")).?);
    try expectLibrary(f, nightly_dir);
    try testing.expect(f.exists("home/.local/bin/crane-nightly"));
    try testing.expect(!f.exists(nightly_dir ++ "/bin/crane-nightly.debug"));
}

test "install: on a capable terminal a selection flag skips the menu; --version alone shows it for that nightly" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{ "nightly-2026-12-02", "nightly-2026-12-03" });
    for ([_][]const u8{ "nightly-2026-12-02", "nightly-2026-12-03" }) |tag| try f.releaseWith(tag, &all_targets, .{ .symbols = true, .library = true });
    const flags = try f.runTerminal(linux_x86, &.{ "--cli", "--crash-reports=off" }, &.{}, .{});
    try testing.expectEqual(@as(u8, 0), flags.code);
    try testing.expect(std.mem.indexOf(u8, flags.screen, menu_ready) == null);
    try testing.expectEqualStrings("crane-nightly 2026-12-03 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
    const menu = try f.runTerminal(linux_x86, &.{ "--version", "nightly-2026-12-02" }, &.{}, .{ .steps = &.{.{ .wait = menu_ready, .keys = "\r" }} });
    try testing.expectEqual(@as(u8, 0), menu.code);
    try expectContains(menu.screen, "nightly-2026-12-02");
    try testing.expectEqualStrings("crane-nightly 2026-12-02 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
}

test "install: in the menu a component the nightly lacks says so and cannot be checked" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{"nightly-2026-12-03"});
    try f.release("nightly-2026-12-03", &all_targets, "crane-nightly");
    const r = try f.runTerminal(linux_x86, &.{}, &.{}, .{ .steps = &.{
        .{ .wait = menu_ready, .keys = "j" },
        .{ .wait = "> [ ] Library", .keys = " " },
        .{ .wait = "not published for nightly-2026-12-03", .keys = "\r" },
    } });
    try testing.expectEqual(@as(u8, 0), r.code);
    try testing.expect(!f.exists(nightly_dir ++ "/lib"));
    try testing.expectEqualStrings("crane-nightly 2026-12-03 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
}

/// The compact menu's last line; the full menu's "q quits" holds it too.
const compact_ready = "q quit";
const compact_note = [_][]const u8{
    "Sent to Sentry: build, OS, crash kind,",
    "stack offsets. No URLs, pages or IDs.",
};

/// Installing on a terminal without the menu asks about crash reports once.
const answer_crash_question: []const Step = &.{.{ .wait = "[y/N]", .keys = "n\r" }};

/// The one line the installer prints when the menu is skipped and no option
/// chose the parts: from "install: no menu:" to the end of the line.
fn noMenuLine(screen: []const u8) ![]const u8 {
    const key = "install: no menu: ";
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, screen, key));
    const at = std.mem.indexOf(u8, screen, key).?;
    const end = std.mem.indexOfAnyPos(u8, screen, at, "\r\n") orelse screen.len;
    const line = screen[at..end];
    // Plain text: no escape codes, as the terminal may not draw them.
    try testing.expect(std.mem.indexOfScalar(u8, line, 0x1b) == null);
    try expectContains(line, "--components=cli,lib,symbols");
    try expectContains(line, "installing the program");
    return line;
}

test "install: a skipped menu with options that choose no parts says why in one plain line, then installs the program" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    const cases = [_]struct { t: Terminal, env: []const [2][]const u8, why: []const []const u8, how: []const u8 }{
        .{ .t = .{ .term = "dumb" }, .env = &.{}, .why = &.{"TERM is dumb"}, .how = "interactive terminal" },
        .{ .t = .{ .term = null }, .env = &.{}, .why = &.{ "TERM is not set", "TERM is dumb" }, .how = "interactive terminal" },
        .{ .t = .{}, .env = &.{.{ "CI", "true" }}, .why = &.{"CI is set"}, .how = "interactive terminal" },
        .{ .t = .{}, .env = &.{.{ "CRANE_TEST_STTY_FAIL", "1" }}, .why = &.{"stty cannot read the terminal"}, .how = "interactive terminal" },
        .{ .t = .{ .rows = 10, .cols = 30 }, .env = &.{}, .why = &.{"this terminal is 30x10 and the menu needs 40x12"}, .how = "Enlarge the window" },
        .{ .t = .{ .rows = 11, .cols = 40 }, .env = &.{}, .why = &.{"this terminal is 40x11 and the menu needs 40x12"}, .how = "Enlarge the window" },
        .{ .t = .{ .rows = 30, .cols = 39 }, .env = &.{}, .why = &.{"this terminal is 39x30 and the menu needs 40x12"}, .how = "Enlarge the window" },
    };
    for (cases) |case| {
        for ([_][]const []const u8{ &.{ "--version", "nightly-2026-12-03" }, &.{"--modify-path"} }) |args| {
            var t = case.t;
            t.steps = answer_crash_question;
            const r = try f.runTerminal(linux_x86, args, case.env, t);
            try testing.expectEqual(@as(u8, 0), r.code);
            const line = try noMenuLine(r.screen);
            var found = false;
            for (case.why) |why| {
                if (std.mem.indexOf(u8, line, why) != null) found = true;
            }
            if (!found) {
                std.debug.print("no reason in: {s}\n", .{line});
                return error.TestUnexpectedResult;
            }
            try expectContains(line, case.how);
            try testing.expect(std.mem.indexOf(u8, r.screen, menu_ready) == null);
            try testing.expectEqualStrings("crane-nightly 2026-12-03 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
            try expectSameTerminal(r);
            try f.tmp.dir.deleteTree(testing.io, "home");
        }
    }
    // Options that choose parts say nothing: the flags are the answer.
    const flags = try f.runTerminal(linux_x86, &.{"--cli"}, &.{}, .{ .rows = 10, .cols = 30, .steps = answer_crash_question });
    try testing.expectEqual(@as(u8, 0), flags.code);
    try testing.expect(std.mem.indexOf(u8, flags.screen, "no menu") == null);
    // No /dev/tty: a session of its own has none (util-linux's setsid(1)).
    if (builtin.os.tag != .linux) return;
    const env = try f.environ(linux_x86, &.{.{ "TERM", "xterm-256color" }});
    const result = std.process.run(f.a, testing.io, .{ .argv = &.{ "setsid", "-w", "/bin/sh", fixtures.install_script, "--version", "nightly-2026-12-03" }, .environ_map = &env }) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    try testing.expectEqual(@as(u8, 0), switch (result.term) {
        .exited => |c| c,
        else => 255,
    });
    const line = try noMenuLine(result.stderr);
    try expectContains(line, "/dev/tty does not open");
}

test "install: from 40x12 to under 60x20 the compact menu: the same rows and keys, no mark, no tagline, two lines for the crash reports" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    const quit: []const Step = &.{.{ .wait = compact_ready, .keys = "q" }};
    for ([_]Terminal{
        .{ .rows = 12, .cols = 40, .steps = quit },
        .{ .rows = 19, .cols = 59, .steps = quit },
        .{ .rows = 20, .cols = 59, .steps = quit },
        .{ .rows = 19, .cols = 60, .steps = quit },
        .{ .rows = 12, .cols = 120, .steps = quit },
    }) |t| {
        const r = try f.runTerminal(linux_x86, &.{}, &.{}, t);
        try testing.expectEqual(@as(u8, 1), r.code);
        for ([_][]const u8{ "C R A N E", "nightly-2026-12-03", " for linux-x86_64", "> [x] Program", "  [ ] Library", "  [ ] Debug symbols", "  [ ] Crash reports", "not set (off)", "j/k move  space check  enter go  q quit" }) |word| try expectContains(r.screen, word);
        for (compact_note) |line| try expectContains(r.screen, line);
        try testing.expect(std.mem.indexOf(u8, r.screen, "-==-") == null);
        try testing.expect(std.mem.indexOf(u8, r.screen, "The browser, minus the pixels.") == null);
        try testing.expect(std.mem.indexOf(u8, r.screen, "no menu") == null);
        try expectNothingInstalled(f);
        try expectSameTerminal(r);
    }
}

test "install: in the compact menu the keys are the full menu's: j and k move, Space checks, Enter installs, a notice stands in two lines" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    const t: Terminal = .{ .rows = 12, .cols = 40, .steps = &.{.{ .wait = compact_ready, .keys = "j \r" }} };
    const r = try f.runTerminal(linux_x86, &.{}, &.{}, t);
    try testing.expectEqual(@as(u8, 0), r.code);
    try testing.expect(f.exists(nightly_dir ++ "/lib"));
    try testing.expectEqualStrings("crane-nightly 2026-12-03 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
    try expectSameTerminal(r);
    // Nothing checked: Enter says what to check first, in the notice's two lines.
    try f.tmp.dir.deleteTree(testing.io, "home");
    const none = try f.runTerminal(linux_x86, &.{}, &.{}, .{ .rows = 12, .cols = 40, .steps = &.{
        .{ .wait = compact_ready, .keys = " \r" },
        .{ .wait = "symbols first.", .keys = "q" },
    } });
    try testing.expectEqual(@as(u8, 1), none.code);
    try expectContains(none.screen, "Check the program, the library");
    try expectNothingInstalled(f);
    // Under the compact minimum a part-choosing flag still replaces it.
    try expectSameTerminal(none);
}

test "install: from 80x24 the mark settles beside the menu, once (CRANE_NO_ANIMATION: at rest); below 80x24 the menu has no mark" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    const quit: []const Step = &.{.{ .wait = menu_ready, .keys = "q" }};
    // Each of the settle's 30 frames is drawn from the top-left corner.
    const settled = try f.runTerminal(linux_x86, &.{}, &.{}, .{ .steps = quit, .animate = true });
    try testing.expectEqual(@as(u8, 1), settled.code);
    try testing.expectEqual(@as(usize, 30), std.mem.count(u8, settled.screen, "\x1b[1;1H"));
    try expectContains(settled.screen, "-==-");
    for ([_][]const u8{ "C R A N E", "The browser, minus the pixels.", "nightly-2026-12-03" }) |word| try expectContains(settled.screen, word);
    // Under the crash-report row, beside the mark: where reports go and
    // what they hold ([ruling inst1-5]), each line whole in the column.
    for (crash_note_beside) |line| try expectContains(settled.screen, line);
    const still = try f.runTerminal(linux_x86, &.{}, &.{.{ "CRANE_NO_ANIMATION", "1" }}, .{ .steps = quit });
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, still.screen, "\x1b[1;1H"));
    try expectContains(still.screen, "-==-");
    for ([_]Terminal{ .{ .rows = 24, .cols = 79, .steps = quit }, .{ .rows = 23, .cols = 80, .steps = quit }, .{ .rows = 20, .cols = 60, .steps = quit } }) |t| {
        const small = try f.runTerminal(linux_x86, &.{}, &.{}, t);
        try testing.expectEqual(@as(u8, 1), small.code);
        try testing.expect(std.mem.indexOf(u8, small.screen, "\x1b[1;1H") == null);
        try testing.expect(std.mem.indexOf(u8, small.screen, "-==-") == null);
        for ([_][]const u8{ "C R A N E", "> [x] Program", "  [ ] Crash reports" }) |word| try expectContains(small.screen, word);
        for (crash_note_alone) |line| try expectContains(small.screen, line);
        try expectSameTerminal(small);
    }
}

test "install: the menu's colours - 24-bit with COLORTERM=truecolor, the 256-colour ramp, the light ramp on a light background, none with NO_COLOR" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try fullNightly(&f);
    const cases = [_]struct { env: []const [2][]const u8, mark: ?[]const u8, selected: []const u8 }{
        .{ .env = &.{.{ "COLORTERM", "truecolor" }}, .mark = "38;2;232;230;224m@", .selected = "\x1b[38;2;143;184;240m> [x] Program" },
        .{ .env = &.{}, .mark = "38;5;254m@", .selected = "\x1b[38;5;111m> [x] Program" },
        .{ .env = &.{ .{ "COLORTERM", "truecolor" }, .{ "COLORFGBG", "0;15" } }, .mark = "38;2;26;27;30m@", .selected = "\x1b[7m> [x] Program" },
        .{ .env = &.{.{ "NO_COLOR", "1" }}, .mark = null, .selected = "\x1b[7m> [x] Program" },
    };
    for (cases) |case| {
        const r = try f.runTerminal(linux_x86, &.{}, case.env, .{ .steps = &.{.{ .wait = menu_ready, .keys = "q" }} });
        try testing.expectEqual(@as(u8, 1), r.code);
        try expectContains(r.screen, case.selected);
        if (case.mark) |sgr| try expectContains(r.screen, sgr) else try testing.expect(std.mem.indexOf(u8, r.screen, "38;") == null);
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

// ---- The release channel ([ruling rel01-2] R5: --channel release|nightly,
// --version vX.Y.Z, the release the default once one exists).

test "install: the default is the newest release, as crane in ~/.crane/release, beside a nightly's crane-nightly" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{ "nightly-2026-12-15", "v9.8.10", "v9.8.9", "v9.9.0-rc.1", "nightly-2026-12-14" });
    try f.release("v9.8.9", &all_targets, "crane");
    try f.release("v9.8.10", &all_targets, "crane");
    try f.release("nightly-2026-12-15", &all_targets, "crane-nightly");
    const linux: Machine = .{ .s = "Linux", .m = "x86_64" };
    // v9.8.10, not v9.8.9 (versions compare as numbers) nor the pre-release.
    const r = try f.run(linux, .file, &.{"--cli"}, &.{});
    try expectOk(r);
    try expectContains(r.stdout, "Crane v9.8.10 for linux-x86_64");
    try testing.expectEqualStrings("crane 9.8.10 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane"));
    try testing.expect(f.exists("home/.crane/release/v9.8.10/bin/crane"));
    try testing.expect(!f.exists("home/.crane/nightly"));
    // The nightly beside it, by --channel nightly: the release's crane untouched.
    try expectOk(try f.run(linux, .file, &.{ "--channel", "nightly", "--cli" }, &.{}));
    try testing.expectEqualStrings("crane-nightly 2026-12-15 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
    try testing.expectEqualStrings("crane 9.8.10 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane"));
    // --list names both channels' installs.
    const listed = try f.run(linux, .file, &.{"--list"}, &.{});
    try expectOk(listed);
    try expectContains(listed.stdout, "v9.8.10 (current): program");
    try expectContains(listed.stdout, "nightly-2026-12-15 (current): program");
    try f.expectNoTemp();
}

test "install: a release GitHub marks a pre-release (withdrawn) is never the default" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    f.withdrawn = &.{"v9.8.11"};
    try f.listing(&.{ "v9.8.11", "v9.8.10" });
    try f.release("v9.8.10", &all_targets, "crane");
    try f.release("v9.8.11", &all_targets, "crane");
    const linux: Machine = .{ .s = "Linux", .m = "x86_64" };
    try expectOk(try f.run(linux, .file, &.{"--cli"}, &.{}));
    try testing.expectEqualStrings("crane 9.8.10 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane"));
}

test "install: --version vX.Y.Z pins a release; a tag of the other channel than --channel is refused" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{ "v9.8.10", "v9.8.9" });
    try f.release("v9.8.9", &all_targets, "crane");
    try f.release("v9.8.10", &all_targets, "crane");
    const mac: Machine = .{ .s = "Darwin", .m = "arm64" };
    try expectOk(try f.run(mac, .file, &.{ "--version", "v9.8.9", "--cli" }, &.{}));
    try testing.expectEqualStrings("crane 9.8.9 (fixture macos-arm64)", try f.launch("home/.local/bin/crane"));
    const wrong = try f.run(mac, .file, &.{ "--channel", "nightly", "--version", "v9.8.9", "--cli" }, &.{});
    try testing.expect(wrong.code != 0);
    try expectContains(wrong.stderr, "--version v9.8.9 is a release's tag, not the nightly channel's");
    const bad_channel = try f.run(mac, .file, &.{ "--channel", "beta", "--cli" }, &.{});
    try testing.expect(bad_channel.code != 0);
    try expectContains(bad_channel.stderr, "--channel=beta: release or nightly");
}

test "install: with no release published the default installs the newest nightly and says so; --channel release refuses" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{"nightly-2026-12-15"});
    try f.release("nightly-2026-12-15", &all_targets, "crane-nightly");
    const linux: Machine = .{ .s = "Linux", .m = "x86_64" };
    const refused = try f.run(linux, .file, &.{ "--channel", "release", "--cli" }, &.{});
    try testing.expect(refused.code != 0);
    try expectContains(refused.stderr, "no Crane release is published yet");
    try expectContains(refused.stderr, "--channel nightly");
    const r = try f.run(linux, .file, &.{"--cli"}, &.{});
    try expectOk(r);
    try expectContains(r.stdout, "no Crane release is published yet: installing the newest nightly");
    try testing.expectEqualStrings("crane-nightly 2026-12-15 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
    try testing.expect(!f.exists("home/.local/bin/crane"));
}

test "install: a release's library and symbols, its pkg-config file naming the release's version" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{"v9.8.7"});
    try f.releaseWith("v9.8.7", &all_targets, .{ .binary = "crane", .symbols = true, .library = true });
    const linux: Machine = .{ .s = "Linux", .m = "x86_64" };
    const r = try f.run(linux, .file, &.{"--components=cli,lib,symbols"}, &.{});
    try expectOk(r);
    try testing.expect(f.exists("home/.crane/release/v9.8.7/bin/crane.debug"));
    try testing.expect(f.exists("home/.crane/release/v9.8.7/lib/libcrane.a"));
    try expectContains(r.stdout, "debug symbols: ");
    try expectContains(r.stdout, "/bin/crane.debug, beside the program");
    const pc = try f.tmp.dir.readFileAlloc(testing.io, "home/.crane/release/v9.8.7/lib/pkgconfig/crane.pc", f.a, .limited(1 << 16));
    try expectContains(pc, "Version: 9.8.7\n");
    try expectContains(pc, "(libcrane, v9.8.7)");
}

test "install: --rollback and --uninstall work on the release channel when a release is installed, and never touch the nightly's" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var f: Fixture = try .init(arena.allocator());
    defer f.deinit();
    try f.listing(&.{ "v9.8.10", "v9.8.9", "nightly-2026-12-15" });
    try f.release("v9.8.9", &all_targets, "crane");
    try f.release("v9.8.10", &all_targets, "crane");
    try f.release("nightly-2026-12-15", &all_targets, "crane-nightly");
    const linux: Machine = .{ .s = "Linux", .m = "x86_64" };
    try expectOk(try f.run(linux, .file, &.{ "--channel", "nightly", "--cli" }, &.{}));
    try expectOk(try f.run(linux, .file, &.{ "--version", "v9.8.9", "--cli" }, &.{}));
    try expectOk(try f.run(linux, .file, &.{"--cli"}, &.{}));
    try testing.expectEqualStrings("crane 9.8.10 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane"));
    const back = try f.run(linux, .file, &.{"--rollback"}, &.{});
    try expectOk(back);
    try expectContains(back.stdout, "v9.8.9 is current again (was v9.8.10)");
    try testing.expectEqualStrings("crane 9.8.9 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane"));
    try expectOk(try f.run(linux, .file, &.{"--uninstall"}, &.{}));
    try testing.expect(!f.exists("home/.local/bin/crane"));
    try testing.expect(!f.exists("home/.crane/release"));
    // The nightly is still installed and linked; a second --uninstall takes it.
    try testing.expectEqualStrings("crane-nightly 2026-12-15 (fixture linux-x86_64)", try f.launch("home/.local/bin/crane-nightly"));
    try expectOk(try f.run(linux, .file, &.{"--uninstall"}, &.{}));
    try testing.expect(!f.exists("home/.local/bin/crane-nightly"));
}
