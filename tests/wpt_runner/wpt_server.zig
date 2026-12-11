//! WPT Server Manager
//!
//! This module manages the lifecycle of the `wpt serve` Python server.
//! Uses a lockfile to track the server PID and port.
//!
//! ## Usage
//!
//! ```zig
//! var server = try WptServer.init(allocator, "tests/wpt");
//! defer server.deinit();
//!
//! try server.start();
//! // Server is now running at http://localhost:8000
//! ```

const std = @import("std");
const Allocator = std.mem.Allocator;
const posix = std.posix;
const test_parser = @import("test_parser.zig");
const host = @import("host");
const clock = @import("clock");

/// Lockfile name stored in WPT root
const LOCKFILE_NAME = ".wpt_serve.lock";

// ============================================================================
// The runner's testharnessreport.js, served by `wpt serve`
// ============================================================================

/// The runner's report (resources/testharnessreport.js). `wpt serve` serves
/// it at `report_url_path` in place of the stock file, through a config alias
/// (`serveConfig`) - the page fetches it like any script, as a browser under
/// wptrunner fetches wptrunner's own report (tools/wptrunner/wptrunner/
/// environment.py, get_routes). It used to reach the page through an engine
/// hook only the runner installed (the user, 2026-11-09: no special cases).
pub const report_js = @embedFile("resources/testharnessreport.js");
/// The URL every testharness page includes the report at.
pub const report_url_path = "/resources/testharnessreport.js";
/// The report's headers (resources/testharnessreport.js.headers), which
/// wptserve sends with it (handlers.load_headers reads `<file>.headers`):
/// the stock report's own, so the page decodes it as UTF-8 whatever its own
/// encoding, as wptrunner's route serves its report "text/javascript;
/// charset=utf8".
pub const report_headers = @embedFile("resources/testharnessreport.js.headers");
/// What the runner's report carries and the stock file does not: a server
/// that answers the report URL without it was started without the runner's
/// alias (by an older runner, or by hand), and would give every page the
/// stock report - no results at all.
pub const report_marker = "crane-wpt-runner-report";

// ============================================================================
// The runner's testdriver-vendor.js, served by `wpt serve` the same way
// ============================================================================

/// The runner's testdriver vendor file (resources/testdriver-vendor.js):
/// wptrunner's own message-queue.js and testdriver-extra.js, which wptrunner
/// serves with testdriver.js (environment.py get_routes), served at
/// `vendor_url_path` - after testdriver.js on every page that includes it -
/// through the same alias directory as the report. The page fetches it like
/// any script; nothing answers it for the page (GH #283).
pub const vendor_js = @embedFile("resources/testdriver-vendor.js");
pub const vendor_url_path = "/resources/testdriver-vendor.js";
/// Its headers: the stock vendor file's own (UTF-8, cached).
pub const vendor_headers = @embedFile("resources/testdriver-vendor.js.headers");
/// What the runner's vendor file carries and the stock (empty) one does not.
pub const vendor_marker = "crane-wpt-runner-vendor";

/// The config `wpt serve` is started with: the WPT root's own config.json
/// (`base`, null when it has none), its other aliases kept, with the
/// runner's report mounted at `report_url_path` and its testdriver vendor
/// file at `vendor_url_path`, both from `report_dir` (an absolute path): the
/// DIRECTORY that holds files named testharnessreport.js and
/// testdriver-vendor.js. wptserve's file mount point (tools/serve/serve.py
/// `add_file_mount_point`, wptserve handlers.py `filesystem_path`) joins its
/// "local-dir" with the URL's last segment, so "local-dir" names the
/// directory, never the file. The pool hosts' persistent servers take the
/// same alias in their own config.json, at the runner's resources directory
/// in main's tree. OWNED.
pub fn serveConfig(allocator: Allocator, base: ?[]const u8, report_dir: []const u8) ![]u8 {
    var arena_state: std.heap.ArenaAllocator = .init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var root: std.json.ObjectMap = if (base) |text| switch (try std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{})) {
        .object => |o| o,
        else => return error.InvalidServeConfig,
    } else .empty;
    var aliases: std.json.Array = .init(arena);
    if (root.get("aliases")) |existing| switch (existing) {
        .array => |list| for (list.items) |alias| {
            const url = switch (alias) {
                .object => |o| if (o.get("url-path")) |u| switch (u) {
                    .string => |str| str,
                    else => "",
                } else "",
                else => "",
            };
            if (std.mem.eql(u8, url, report_url_path) or std.mem.eql(u8, url, vendor_url_path)) continue;
            try aliases.append(alias);
        },
        else => {},
    };
    for ([_][]const u8{ report_url_path, vendor_url_path }) |url_path| {
        var ours: std.json.ObjectMap = .empty;
        try ours.put(arena, "url-path", .{ .string = url_path });
        try ours.put(arena, "local-dir", .{ .string = report_dir });
        try aliases.append(.{ .object = ours });
    }
    try root.put(arena, "aliases", .{ .array = aliases });
    return std.json.Stringify.valueAlloc(allocator, std.json.Value{ .object = root }, .{});
}

/// The stem of the alias files' names: a hash of the report and of the
/// root's config, so two runner versions sharing one WPT root never
/// overwrite each other's files under a server that still serves them.
pub fn serveFileStem(base: []const u8) [16]u8 {
    var h = std.hash.Wyhash.init(0);
    h.update(report_js);
    h.update(report_headers);
    h.update(vendor_js);
    h.update(vendor_headers);
    h.update(base);
    var out: [16]u8 = undefined;
    _ = std.fmt.bufPrint(&out, "{x:0>16}", .{h.final()}) catch unreachable;
    return out;
}

/// Whether an HTTP response (status line, headers, body) is the runner's
/// report: a 200, served as UTF-8 (`report_headers`), whose body carries
/// `report_marker`.
pub fn servesRunnerReport(response: []const u8) bool {
    return servesMarked(response, report_marker);
}

/// Whether an HTTP response is the runner's testdriver vendor file: a 200,
/// served as UTF-8 (`vendor_headers`), whose body carries `vendor_marker`.
pub fn servesRunnerVendor(response: []const u8) bool {
    return servesMarked(response, vendor_marker);
}

fn servesMarked(response: []const u8, marker: []const u8) bool {
    const line_end = std.mem.indexOf(u8, response, "\r\n") orelse return false;
    const status_line = response[0..line_end];
    if (std.mem.indexOf(u8, status_line, " 200") == null) return false;
    const body_start = std.mem.indexOf(u8, response, "\r\n\r\n") orelse return false;
    var utf8 = false;
    // A response with no headers ends its status line at the blank line.
    const headers = if (body_start > line_end) response[line_end + 2 .. body_start] else "";
    var lines = std.mem.splitSequence(u8, headers, "\r\n");
    while (lines.next()) |line| {
        const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
        if (!std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " "), "content-type")) continue;
        if (std.ascii.findIgnoreCase(line[colon + 1 ..], "charset=utf-8") != null) utf8 = true;
    }
    return utf8 and std.mem.indexOf(u8, response[body_start..], marker) != null;
}

/// The host every test URL is built from.
///
/// Not `localhost`. WPT generates its own certificate authority under
/// `tools/certs/`, and the leaf certificate's subject alternative names cover
/// `web-platform.test` and its subdomains only — a TLS connection to
/// `localhost:8443` cannot verify against it at any price short of disabling
/// verification. Using the same host for plain HTTP keeps the document origin
/// equal to the origin the script loader already builds subresource URLs from.
///
/// WPT's own setup instructions have this in `/etc/hosts` pointing at 127.0.0.1.
pub const WPT_HOST = "web-platform.test";

/// Does this test have to be served over TLS?
///
/// The marker is a component of the *filename*, per WPT's naming convention:
/// `foo.https.html`, `foo.https.any.js`, `foo.https.window.js`. Matching against
/// the whole path would sweep in every test under a directory that happened to
/// contain the string.
pub fn isHttpsTest(test_path: []const u8) bool {
    return std.mem.indexOf(u8, std.fs.path.basename(test_path), ".https.") != null;
}

/// Does this test have to be served over HTTP/2?
///
/// `.h2.` in the filename, as `.https.` is for TLS: `foo.h2.any.js` and the
/// wrappers generated from it (`foo.h2.any.html`, `foo.h2.any.worker.html`).
/// wptrunner serves these from `wpt serve`'s HTTP/2 listener (its
/// `ports["h2"]`), and their resources are relative URLs whose handlers
/// (`*.h2.py`) answer only HTTP/2 - fetched from the plain listener, the test
/// cannot run at all.
pub fn isH2Test(test_path: []const u8) bool {
    return std.mem.indexOf(u8, std.fs.path.basename(test_path), ".h2.") != null;
}

/// Which of `wpt serve`'s listeners serves a test. `.h2.` is checked first:
/// the HTTP/2 listener is TLS too.
pub const Listener = enum {
    http,
    https,
    h2,

    pub fn of(test_path: []const u8) Listener {
        if (isH2Test(test_path)) return .h2;
        if (isHttpsTest(test_path)) return .https;
        return .http;
    }

    pub fn scheme(self: Listener) []const u8 {
        return if (self == .http) "http" else "https";
    }
};

/// WPT's manifest joins filename flags with the decoded `wpt_flags` query
/// values (tools/manifest/item.py, URLManifestItem._flags, .https and .h2):
/// whether `variant`'s query carries `wpt_flags=<flag>`.
fn hasQueryFlag(variant: []const u8, flag: []const u8) bool {
    const before_fragment = variant[0 .. std.mem.indexOfScalar(u8, variant, '#') orelse variant.len];
    const query_start = std.mem.indexOfScalar(u8, before_fragment, '?') orelse return false;
    var fields = std.mem.splitScalar(u8, before_fragment[query_start + 1 ..], '&');
    while (fields.next()) |field| {
        const equals = std.mem.indexOfScalar(u8, field, '=') orelse continue;
        var key_buffer: ["wpt_flags".len]u8 = undefined;
        const key = (std.Uri.Component{ .percent_encoded = field[0..equals] }).toRaw(&key_buffer) catch continue;
        if (!std.mem.eql(u8, key, "wpt_flags")) continue;
        // Big enough for every flag asked about; a longer value matches none.
        var value_buffer: ["https".len]u8 = undefined;
        const value = (std.Uri.Component{ .percent_encoded = field[equals + 1 ..] }).toRaw(&value_buffer) catch continue;
        // Form decoding also maps '+' to space; no flag contains a space, so
        // a '+' cannot match one even without that step.
        if (std.mem.eql(u8, value, flag)) return true;
    }
    return false;
}

/// The origin a test's document has, on `wpt serve`'s default ports: the
/// HTTP/2 listener's (9000), the TLS one's (8443) or the plain one's (8000).
/// Every place that builds a test's URL starts from this, so the three
/// cannot drift apart.
pub fn testOriginFor(test_path: []const u8) []const u8 {
    return switch (Listener.of(test_path)) {
        .h2 => "https://" ++ WPT_HOST ++ ":9000",
        .https => "https://" ++ WPT_HOST ++ ":8443",
        .http => "http://" ++ WPT_HOST ++ ":8000",
    };
}

/// The origin of an absolute URL: scheme, host and port, no trailing slash.
///
/// Same-origin checks for blob URLs and worker scripts compare against this
/// string, so a TLS test handed the plain-HTTP origin fails them for a reason
/// that has nothing to do with the code under test. A slice of the input, not a
/// copy; null for anything that is not an absolute URL.
pub fn originOfUrl(url: []const u8) ?[]const u8 {
    const sep = std.mem.indexOf(u8, url, "://") orelse return null;
    const after_scheme = sep + 3;
    // The authority ends at the first delimiter that can follow it.
    const rest = url[after_scheme..];
    const end = std.mem.indexOfAny(u8, rest, "/?#") orelse rest.len;
    return url[0 .. after_scheme + end];
}

/// WPT Server manager
pub const WptServer = struct {
    allocator: Allocator,
    /// WPT root directory
    wpt_root: []const u8,
    /// Server port (HTTP)
    port: u16 = 8000,
    /// Server port (TLS). `wpt serve` binds this alongside the HTTP one; it is
    /// not optional and not separately startable.
    https_port: u16 = 8443,
    /// Server port (HTTP/2, over TLS) - `ports["h2"]`, bound with the others.
    h2_port: u16 = 9000,
    /// PID of the server process (from lockfile or spawned)
    pid: ?posix.pid_t = null,
    /// Whether we spawned the server (vs found existing)
    we_spawned: bool = false,
    /// How long a port that does not answer is retried before nothing is
    /// said to serve it.
    probe_window_ms: u32 = 5000,
    /// How a server is started and watched (tests substitute one).
    launcher: Launcher = Launcher.wpt_serve,

    /// How `start` launches a server and learns that it died. The real one
    /// runs `python3 wpt.py serve`; the tests substitute launchers they
    /// control, so that no test starts a real `wpt serve` or depends on one.
    pub const Launcher = struct {
        context: ?*anyopaque = null,
        /// Start a server for `server.port` in `server.wpt_root`: its pid.
        spawn: *const fn (context: ?*anyopaque, server: *WptServer) anyerror!posix.pid_t,
        /// Whether the process `spawn` returned has exited; it is reaped if so.
        exited: *const fn (context: ?*anyopaque, pid: posix.pid_t) bool,

        pub const wpt_serve: Launcher = .{ .spawn = spawnWptServe, .exited = reapIfExited };
    };

    /// Initialize the WPT server manager
    pub fn init(allocator: Allocator, wpt_root: []const u8) !*WptServer {
        const server = try allocator.create(WptServer);
        server.* = WptServer{
            .allocator = allocator,
            .wpt_root = try allocator.dupe(u8, wpt_root),
        };
        return server;
    }

    /// Cleanup - kills server if we spawned it
    pub fn deinit(self: *WptServer) void {
        if (self.we_spawned and self.pid != null) {
            self.stop();
        }
        self.allocator.free(self.wpt_root);
        self.allocator.destroy(self);
    }

    /// Get lockfile path
    fn getLockfilePath(self: *WptServer) ![]u8 {
        return std.fs.path.join(self.allocator, &.{ self.wpt_root, LOCKFILE_NAME });
    }

    /// Start the WPT server, or adopt the one that is running.
    ///
    /// A runner shares one `wpt serve` per WPT root with every other runner on
    /// the machine (a sweep starts 8 at once; several lanes share a host), so
    /// the rules below decide who owns it. On 2026-10-28 one failed connect
    /// under load made a runner delete the shared server's lockfile and spawn
    /// a second server, whose child died at bind having already written its
    /// pid; at exit the runner removed the lockfile as its own, and from then
    /// on every runner that started found no lockfile, spawned, and removed it
    /// again - one rewrite per chunk start, even at low load.
    ///
    /// 1. A port that does not answer is retried for `probe_window_ms` before
    ///    nothing is said to serve it.
    /// 2. A spawned child that exits before the port answers started no
    ///    server: if the port answers, the server is someone else's, and it
    ///    is adopted (`we_spawned` stays false, the lockfile is not written).
    /// 3. The lockfile is removed only while it names our own server's pid.
    /// 4. A server is never spawned while a listener answers the port,
    ///    whether or not a lockfile names it - and only one runner per WPT
    ///    root decides to spawn at a time (`SpawnLock`).
    pub fn start(self: *WptServer) !void {
        // Rules 1 and 4: whatever answers the port is adopted, lockfile or not.
        if (try self.checkExistingServer()) return;

        // Nothing answered for the whole window. Two runners that both got
        // here would both spawn: one at a time decides.
        const spawn_lock = try SpawnLock.acquire(self.wpt_root);
        defer spawn_lock.release();
        // A runner that held the lock while we waited for it has started a
        // server, so look again for as long as for any other; with no one
        // ahead of us, one look covers the moment since our own window ended.
        if (try self.adoptExisting(if (spawn_lock.waited) self.probe_window_ms else 0)) return;

        try self.spawnServer();
    }

    /// Adopt the server that answers the port, if one does (rules 1 and 4).
    fn checkExistingServer(self: *WptServer) !bool {
        return self.adoptExisting(self.probe_window_ms);
    }

    /// Adopt whatever answers the port within `window_ms`: the lockfile's
    /// port when there is a readable lockfile, `self.port` otherwise. A
    /// lockfile whose port does not answer is stale and is deleted, unless
    /// another runner has rewritten it meanwhile.
    fn adoptExisting(self: *WptServer, window_ms: u32) !bool {
        const lock = self.readLockfile();
        if (lock) |l| self.port = l.port;

        // Adopt by probing the PORT, not the pid.
        //
        // The old probe was `kill(pid, 0)`, and a ZOMBIE answers that. On
        // 2026-09-22 a runner spawned `wpt serve` while another server already
        // held :8000; the child died at bind, its parent never reaped it, and it
        // had already written this lockfile. Every runner since then "adopted"
        // a defunct pid. That is harmless only while some OTHER process happens
        // to be serving the port; the moment it is not, every run reports
        // "Page load error: error.NetworkError" at 0ms, with no curl diagnostic,
        // because there was never anything to connect to. A TCP connect answers
        // the question this code actually asks.
        if (self.portAnswers(window_ms)) {
            // Something serves the port. Remember the lockfile's pid only if it
            // is a live process; otherwise adopt with no pid, which `stop()`
            // already treats as "not ours to signal".
            self.pid = if (lock) |l| (if (std.c.kill(l.pid, @fromBackingInt(@intCast(0))) == 0) l.pid else null) else null;
            self.we_spawned = false;
            return true;
        }
        // Nothing serves the port: the lockfile is stale whatever its pid says.
        if (lock) |l| self.deleteLockfileNaming(l);
        return false;
    }

    /// Whether the port answers a connect within `window_ms` - at least one
    /// attempt, then one every `probe_interval_ms`. A single failed connect is
    /// not an answer: a busy server's full accept queue fails one too.
    fn portAnswers(self: *WptServer, window_ms: u32) bool {
        const timer = clock.Timer.start();
        while (true) {
            if (self.isServerReady()) return true;
            if (timer.read() >= @as(u64, window_ms) * std.time.ns_per_ms) return false;
            clock.sleep(probe_interval_ms * std.time.ns_per_ms);
        }
    }

    const probe_interval_ms = 100;
    /// How long a spawned server has to answer its port.
    const ready_timeout_ms = 10_000;

    /// Spawn a server and wait until it answers the port. The lockfile is
    /// written only then, and only while our own child is alive: a child
    /// that has exited started no server, and a port that answers anyway is
    /// someone else's (rule 2). A child still starting when another server
    /// begins to answer would be taken for ours; rule 4 and `SpawnLock` leave
    /// that only to a server started outside the runners, and rule 3 keeps a
    /// lockfile written that way from outliving us.
    fn spawnServer(self: *WptServer) !void {
        const pid = try self.launcher.spawn(self.launcher.context, self);
        const timer = clock.Timer.start();
        while (timer.read() < ready_timeout_ms * std.time.ns_per_ms) {
            if (self.launcher.exited(self.launcher.context, pid)) {
                if (try self.adoptExisting(self.probe_window_ms)) return;
                return error.ServerExited;
            }
            if (self.isServerReady()) {
                self.pid = pid;
                self.we_spawned = true;
                try self.writeLockfile();
                return;
            }
            clock.sleep(probe_interval_ms * std.time.ns_per_ms);
        }
        // It never answered: it is not a server, and it is not left running.
        signalAndWait(pid);
        return error.ServerStartTimeout;
    }

    /// `Launcher.wpt_serve`'s spawn: `python3 wpt.py serve` in the WPT root,
    /// with the root's config.json and the runner's report aliased over the
    /// stock one (`writeServeFiles`).
    fn spawnWptServe(context: ?*anyopaque, self: *WptServer) anyerror!posix.pid_t {
        _ = context;
        const config_name = try self.writeServeFiles();
        defer self.allocator.free(config_name);
        const argv = [_][]const u8{
            "python3",
            "wpt.py",
            "serve",
            "--config",
            config_name,
        };

        // 0.16 replaced Child.init + child.spawn() with std.process.spawn(io, options):
        // the stdio behaviours and cwd moved into the options struct, cwd became a
        // tagged union, and the child no longer owns an allocator.
        const child = try std.process.spawn(host.io(), .{
            .argv = &argv,
            .cwd = .{ .path = self.wpt_root },
            // Ignore output to avoid noise
            .stdout = .ignore,
            .stderr = .ignore,
        });
        return child.id orelse error.ServerSpawnFailed;
    }

    /// The files `wpt serve` is started with, in the WPT root beside its
    /// lockfile: the runner's report, `.crane-wpt-serve-<stem>/
    /// testharnessreport.js`, and the config that aliases it,
    /// `.crane-wpt-serve-<stem>.json` (`serveConfig`). Written once per content (`serveFileStem`): a server
    /// another runner started from them may still be reading them. The
    /// config's name, relative to the root (OWNED).
    fn writeServeFiles(self: *WptServer) ![]u8 {
        const io = host.io();
        const base_path = try std.fs.path.join(self.allocator, &.{ self.wpt_root, "config.json" });
        defer self.allocator.free(base_path);
        const base: ?[]u8 = host.cwd().readFileAlloc(io, base_path, self.allocator, .limited(1024 * 1024)) catch |err| switch (err) {
            error.FileNotFound => null,
            else => return err,
        };
        defer if (base) |b| self.allocator.free(b);
        const stem = serveFileStem(base orelse "");
        const root_abs = try host.cwd().realPathFileAlloc(io, self.wpt_root, self.allocator);
        defer self.allocator.free(root_abs);
        const dir_name = try std.fmt.allocPrint(self.allocator, ".crane-wpt-serve-{s}", .{&stem});
        defer self.allocator.free(dir_name);
        const report_dir = try std.fs.path.join(self.allocator, &.{ root_abs, dir_name });
        defer self.allocator.free(report_dir);
        host.cwd().createDirPath(io, report_dir) catch |err| switch (err) {
            error.PathAlreadyExists => {},
            else => return err,
        };
        const report_abs = try std.fs.path.join(self.allocator, &.{ report_dir, "testharnessreport.js" });
        defer self.allocator.free(report_abs);
        try writeFileAll(report_abs, report_js);
        const headers_abs = try std.fs.path.join(self.allocator, &.{ report_dir, "testharnessreport.js.headers" });
        defer self.allocator.free(headers_abs);
        try writeFileAll(headers_abs, report_headers);
        const vendor_abs = try std.fs.path.join(self.allocator, &.{ report_dir, "testdriver-vendor.js" });
        defer self.allocator.free(vendor_abs);
        try writeFileAll(vendor_abs, vendor_js);
        const vendor_headers_abs = try std.fs.path.join(self.allocator, &.{ report_dir, "testdriver-vendor.js.headers" });
        defer self.allocator.free(vendor_headers_abs);
        try writeFileAll(vendor_headers_abs, vendor_headers);
        const config_text = try serveConfig(self.allocator, base, report_dir);
        defer self.allocator.free(config_text);
        const config_name = try std.fmt.allocPrint(self.allocator, ".crane-wpt-serve-{s}.json", .{&stem});
        errdefer self.allocator.free(config_name);
        const config_abs = try std.fs.path.join(self.allocator, &.{ root_abs, config_name });
        defer self.allocator.free(config_abs);
        try writeFileAll(config_abs, config_text);
        return config_name;
    }

    fn writeFileAll(path: []const u8, bytes: []const u8) !void {
        const io = host.io();
        const file = try host.cwd().createFile(io, path, .{ .truncate = true });
        defer file.close(io);
        try file.writeStreamingAll(io, bytes);
    }

    /// Refuse a server that does not serve the runner's report (`report_marker`)
    /// and its testdriver vendor file (`vendor_marker`): every page would get
    /// the stock testharnessreport.js and no runner hook, so every file would
    /// time out with no result - or the stock (empty) vendor file and no
    /// testdriver client half, so every test_driver call would reject. Such a
    /// server was started by an older runner, or by hand; it serves those
    /// runners as before, and this one after it is restarted (any runner that
    /// finds the port free starts one with the aliases).
    pub fn requireRunnerReport(self: *WptServer) !void {
        try self.requireServed(report_url_path, report_marker, "testharnessreport.js.headers", servesRunnerReport);
        try self.requireServed(vendor_url_path, vendor_marker, "testdriver-vendor.js.headers", servesRunnerVendor);
    }

    fn requireServed(self: *WptServer, path: []const u8, marker: []const u8, headers_file: []const u8, comptime serves: fn ([]const u8) bool) !void {
        var buf: [64 * 1024]u8 = undefined;
        const response = self.fetchPath(path, &buf) catch |err| {
            std.log.err("wpt serve on :{d}: could not fetch {s} ({}): is it a WPT server?", .{ self.port, path, err });
            return error.ServerWithoutRunnerReport;
        };
        if (serves(response)) return;
        std.log.err(
            "wpt serve on :{d}{s} serves the STOCK {s}, or the runner's without its UTF-8 headers (no \"{s}\" as charset=utf-8): it was started by an older runner or by hand, or its alias directory lacks {s}. " ++
                "Stop it once no run uses it (its lockfile is {s}/{s}); the next runner starts one that serves the runner's files.",
            .{ self.port, if (self.pid) |pid| blk: {
                var pid_buf: [32]u8 = undefined;
                break :blk std.fmt.bufPrint(&pid_buf, " (pid {d})", .{pid}) catch "";
            } else "", path, marker, headers_file, self.wpt_root, LOCKFILE_NAME },
        );
        return error.ServerWithoutRunnerReport;
    }

    /// GET `path` from the server, as a browser would ask web-platform.test
    /// for it: the raw HTTP response, in `buf`.
    fn fetchPath(self: *WptServer, path: []const u8, buf: []u8) ![]const u8 {
        const io = host.io();
        const address = try std.Io.net.IpAddress.parseIp4("127.0.0.1", self.port);
        const stream = try address.connect(io, .{ .mode = .stream });
        defer stream.close(io);
        var request_buf: [256]u8 = undefined;
        const request = try std.fmt.bufPrint(&request_buf, "GET {s} HTTP/1.0\r\nHost: {s}:{d}\r\nConnection: close\r\n\r\n", .{ path, WPT_HOST, self.port });
        var write_buf: [256]u8 = undefined;
        var writer = stream.writer(io, &write_buf);
        try writer.interface.writeAll(request);
        try writer.interface.flush();
        var read_buf: [4096]u8 = undefined;
        var reader = stream.reader(io, &read_buf);
        const n = try reader.interface.readSliceShort(buf);
        return buf[0..n];
    }

    /// `Launcher.wpt_serve`'s exited: a non-blocking `waitpid`, which also
    /// reaps the child, so a server that died at bind is not left <defunct>.
    /// A pid that is not (or no longer) our child has exited as far as we
    /// can tell.
    fn reapIfExited(context: ?*anyopaque, pid: posix.pid_t) bool {
        _ = context;
        var status: c_int = 0;
        const rc = std.c.waitpid(pid, &status, std.c.W.NOHANG);
        return rc != 0;
    }

    /// Write the lockfile with PID and port
    fn writeLockfile(self: *WptServer) !void {
        const lockfile_path = try self.getLockfilePath();
        defer self.allocator.free(lockfile_path);

        const io = host.io();
        const file = try host.cwd().createFile(io, lockfile_path, .{});
        defer file.close(io);

        const content = try std.fmt.allocPrint(self.allocator, "{d}:{d}\n", .{ self.pid.?, self.port });
        defer self.allocator.free(content);
        try file.writeStreamingAll(io, content);
    }

    /// What a lockfile says: "pid:port".
    const Lock = struct {
        pid: posix.pid_t,
        port: u16,

        fn parse(content: []const u8) ?Lock {
            var iter = std.mem.splitScalar(u8, content, ':');
            const pid_str = iter.next() orelse return null;
            const port_str = iter.next() orelse return null;
            return .{
                .pid = std.fmt.parseInt(posix.pid_t, std.mem.trim(u8, pid_str, &std.ascii.whitespace), 10) catch return null,
                .port = std.fmt.parseInt(u16, std.mem.trim(u8, port_str, &std.ascii.whitespace), 10) catch return null,
            };
        }
    };

    /// The lockfile's content, or null when there is none or it does not
    /// parse (a lockfile being written reads empty for a moment). Neither is
    /// a reason to spawn: the port decides.
    fn readLockfile(self: *WptServer) ?Lock {
        const lockfile_path = self.getLockfilePath() catch return null;
        defer self.allocator.free(lockfile_path);
        var buf: [64]u8 = undefined;
        const content = host.cwd().readFile(host.io(), lockfile_path, &buf) catch return null;
        return Lock.parse(content);
    }

    /// Delete the lockfile only while it still says `lock` - never one another
    /// runner has written since we read it (rule 3).
    fn deleteLockfileNaming(self: *WptServer, lock: Lock) void {
        const now = self.readLockfile() orelse return;
        if (now.pid != lock.pid or now.port != lock.port) return;
        const lockfile_path = self.getLockfilePath() catch return;
        defer self.allocator.free(lockfile_path);
        host.cwd().deleteFile(host.io(), lockfile_path) catch {};
    }

    /// SIGTERM, a moment to shut down, then SIGKILL if it is still there.
    fn signalAndWait(pid: posix.pid_t) void {
        posix.kill(pid, posix.SIG.TERM) catch {};
        clock.sleep(100 * std.time.ns_per_ms);
        // Signal 0 is the existence probe; a zombie answers it, and SIGKILL
        // to one is harmless.
        if (std.c.kill(pid, @fromBackingInt(@intCast(0))) == 0) {
            posix.kill(pid, posix.SIG.KILL) catch {};
        }
    }

    /// Check if server is ready by attempting TCP connect
    fn isServerReady(self: *WptServer) bool {
        // 0.16: std.net is gone. IpAddress.parse takes no Io; connect and close do,
        // and ConnectOptions.mode has no default.
        const io = host.io();
        const address = std.Io.net.IpAddress.parseIp4("127.0.0.1", self.port) catch return false;
        const stream = address.connect(io, .{ .mode = .stream }) catch return false;
        stream.close(io);
        return true;
    }

    /// Stop the WPT server - but ONLY one we spawned ourselves.
    ///
    /// `start()` ADOPTS an already-running server when the lockfile names a
    /// live pid, and sets `we_spawned = false` for exactly that case. Killing
    /// an adopted server is not just impolite, it corrupts the next run:
    /// `wpt serve` is a multiprocessing parent whose children survive SIGTERM
    /// to the parent and keep holding :8000, so the next `start()` finds the
    /// port occupied, adopts the CORPSE, and every navigation then fails with a
    /// constant ~730ms NetworkError. One agent's baseline had 33 of 35 "ERROR"
    /// files laundered into noise by exactly this, which reads as an engine
    /// defect rather than a harness one.
    ///
    /// `deinit` already guards on `we_spawned`; `stop` did not, so calling it
    /// directly killed a server this process had merely borrowed.
    pub fn stop(self: *WptServer) void {
        if (!self.we_spawned) {
            // Not ours. Leave it running and just drop our reference.
            self.pid = null;
            return;
        }
        if (self.pid) |pid| {
            signalAndWait(pid);
            // The lockfile goes with our server - but only while it still
            // names it (rule 3). A runner whose child died at bind once took
            // the shared server's lockfile with it at exit, and with no
            // lockfile every later runner spawned and did the same.
            self.deleteLockfileNaming(.{ .pid = pid, .port = self.port });
        }

        self.pid = null;
        self.we_spawned = false;
    }

    /// Get the plain-HTTP base URL for the server, for display.
    ///
    /// Test URLs come from `buildTestUrl`, which picks the scheme per test.
    pub fn getBaseUrl(self: *WptServer, allocator: Allocator) ![]u8 {
        return std.fmt.allocPrint(allocator, "http://{s}:{d}", .{ WPT_HOST, self.port });
    }

    /// The origin a given test's document will have once fetched.
    ///
    /// Same-origin checks for blob URLs and worker scripts compare against this,
    /// so it has to track the scheme and port the document actually came from.
    pub fn originFor(self: *WptServer, allocator: Allocator, test_path: []const u8) ![]u8 {
        const listener = Listener.of(test_path);
        return std.fmt.allocPrint(allocator, "{s}://{s}:{d}", .{ listener.scheme(), WPT_HOST, self.portOf(listener) });
    }

    /// This server's port for `listener`.
    fn portOf(self: *const WptServer, listener: Listener) u16 {
        return switch (listener) {
            .http => self.port,
            .https => self.https_port,
            .h2 => self.h2_port,
        };
    }

    /// Build a test URL from a test path, context type and variant.
    ///
    /// For .any.js tests, the WPT server generates different HTML wrappers:
    /// - Window context: test.any.html (runs test directly in window)
    /// - Worker context: test.any.worker.html (uses fetch_tests_from_worker)
    ///
    /// A `.https.` filename or `wpt_flags=https` query selects the TLS listener.
    ///
    /// `variant` is one of the file's `<meta name="variant">` values, appended
    /// verbatim after the wrapper suffix because it already carries its own `?`
    /// or `#`. Empty means the file declares no variants, which is the common
    /// case and leaves the URL exactly as it was before variants existed.
    pub fn buildTestUrl(
        self: *WptServer,
        allocator: Allocator,
        test_path: []const u8,
        context: test_parser.GlobalType,
        variant: []const u8,
    ) ![]u8 {
        var url_path = test_path;
        var suffix: []const u8 = "";

        if (std.mem.endsWith(u8, test_path, ".any.js")) {
            url_path = test_path[0 .. test_path.len - 7];
            // Generate context-specific URL
            suffix = switch (context) {
                .worker => ".any.worker.html",
                .sharedworker => ".any.sharedworker.html",
                .serviceworker => ".any.serviceworker.html",
                .worker_module => ".any.worker-module.html",
                .sharedworker_module => ".any.sharedworker-module.html",
                .serviceworker_module => ".any.serviceworker-module.html",
                else => ".any.html", // window and other contexts
            };
        } else if (std.mem.endsWith(u8, test_path, ".window.js")) {
            url_path = test_path[0 .. test_path.len - 10];
            suffix = ".window.html";
        } else if (std.mem.endsWith(u8, test_path, ".worker.js")) {
            url_path = test_path[0 .. test_path.len - 10];
            suffix = ".worker.html";
        }

        // A service worker variant is loaded over TLS whatever the file's
        // name says (WPT's manifest: its URL's "serviceworker" flag makes
        // it https, tools/manifest/item.py) - a service worker needs a
        // secure context.
        var listener: Listener = switch (context) {
            .serviceworker, .serviceworker_module => if (Listener.of(test_path) == .h2) .h2 else .https,
            else => Listener.of(test_path),
        };
        // wptrunner's server_protocol (tools/wptrunner/wptrunner/wpttest.py)
        // asks the manifest's h2 flag before its https flag, and a variant's
        // `wpt_flags=h2` sets the h2 flag as `.h2.` in the filename does:
        // websockets/*.any.js's h2 variants are served by the HTTP/2
        // listener, and their WebSockets go to its port.
        if (listener != .h2 and hasQueryFlag(variant, "h2")) {
            listener = .h2;
        } else if (listener == .http and hasQueryFlag(variant, "https")) listener = .https;
        return std.fmt.allocPrint(allocator, "{s}://{s}:{d}/{s}{s}{s}", .{
            listener.scheme(),
            WPT_HOST,
            self.portOf(listener),
            url_path,
            suffix,
            variant,
        });
    }
};

/// Held while one runner decides whether to spawn a server for a WPT root
/// (rule 4): an exclusive `flock` on the root directory itself, so no file is
/// added to the tree, and the kernel releases it when its holder exits,
/// however it exits. Two runners that both found nothing on the port would
/// otherwise both spawn, and the loser's child would die at bind.
const SpawnLock = struct {
    dir: std.Io.Dir,
    /// Whether another runner held it first - and so may have started a
    /// server meanwhile.
    waited: bool,

    fn acquire(wpt_root: []const u8) !SpawnLock {
        const io = host.io();
        // A descriptor flock(2) takes: Zig 0.17 opens a directory it is not
        // asked to iterate with O_PATH on Linux (std/Io/Threaded.zig: `if
        // (@hasField(posix.O, "PATH") and !options.iterate) flags.PATH =
        // true`), and flock on an O_PATH descriptor is EBADF - both runners
        // of "two runners starting together" panicked there on x86-64 Linux
        // (lane linux1). Opened for iteration it is O_RDONLY|O_DIRECTORY,
        // which flock locks on Linux and macOS alike; nothing is added to
        // the tree.
        const dir = try host.cwd().openDir(io, wpt_root, .{ .iterate = true });
        errdefer dir.close(io);
        // flock takes any descriptor; File.lock is how std spells it.
        const file: std.Io.File = .{ .handle = dir.handle, .flags = .{ .nonblocking = false } };
        if (try file.tryLock(io, .exclusive)) return .{ .dir = dir, .waited = false };
        try file.lock(io, .exclusive);
        return .{ .dir = dir, .waited = true };
    }

    /// Closing the descriptor releases the lock.
    fn release(self: SpawnLock) void {
        self.dir.close(host.io());
    }
};

/// Write a lockfile naming `pid` into a scratch WPT root.
fn writeTestLockfile(io: std.Io, dir: std.Io.Dir, pid: posix.pid_t, port: u16) !void {
    var file = try dir.createFile(io, LOCKFILE_NAME, .{});
    defer file.close(io);
    var buf: [64]u8 = undefined;
    try file.writeStreamingAll(io, try std.fmt.bufPrint(&buf, "{d}:{d}\n", .{ pid, port }));
}

/// Adoption is decided by whether the PORT answers, not by the pid, so a test
/// has to own its port: listen on one nothing else uses for the adopt case,
/// and name one nothing listens on for the stale case. Writing :8000 as these
/// tests once did made their outcome depend on whether a real `wpt serve`
/// happened to be running on the machine - and a fixed port of their own on
/// whether another checkout's tests were running on it at the same time (the
/// pool runs several gates per host): the kernel picks each port.
fn listenAnywhere() !std.Io.net.Server {
    const address = try std.Io.net.IpAddress.parseIp4("127.0.0.1", 0);
    return address.listen(std.testing.io, .{ .mode = .stream });
}

/// A port nothing listens on: one the kernel picked and has been given back.
fn freePort() !u16 {
    var listener = try listenAnywhere();
    defer listener.deinit(std.testing.io);
    return listener.socket.address.getPort();
}

test "a live lockfile is adopted, not owned" {
    // Under --supervise the parent starts the server and every child finds it
    // this way. A child that thought it owned the server would SIGTERM it on
    // exit and leave the rest of the run with nothing to talk to.
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const root = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(root);

    // A real listener on the port, so the probe has something to answer it.
    var listener = try listenAnywhere();
    defer listener.deinit(std.testing.io);
    const port = listener.socket.address.getPort();

    try writeTestLockfile(std.testing.io, tmp.dir, std.c.getpid(), port);

    const server = try WptServer.init(allocator, root);
    defer server.deinit();

    try std.testing.expect(try server.checkExistingServer());
    try std.testing.expectEqual(std.c.getpid(), server.pid.?);
    try std.testing.expectEqual(port, server.port);
    try std.testing.expect(!server.we_spawned);

    // Still there: adopting must not consume the lockfile the owner wrote.
    try tmp.dir.access(std.testing.io, LOCKFILE_NAME, .{});
}

test "a lockfile naming a dead process is cleared" {
    // A crashed run can leave its lockfile behind. Trusting it would point the
    // next run at a port nothing is listening on, and every test would fail
    // for a reason that has nothing to do with the browser.
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const root = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(root);

    // Above any pid_max, so kill() cannot find it and cannot ever be reused.
    try writeTestLockfile(std.testing.io, tmp.dir, 2147483646, try freePort());

    const server = try WptServer.init(allocator, root);
    defer server.deinit();
    server.probe_window_ms = 300;

    try std.testing.expect(!try server.checkExistingServer());
    try std.testing.expect(server.pid == null);
    try std.testing.expectError(error.FileNotFound, tmp.dir.access(std.testing.io, LOCKFILE_NAME, .{}));
}

test "no lockfile and nothing on the port means no server to adopt" {
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const root = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(root);

    const server = try WptServer.init(allocator, root);
    defer server.deinit();
    // The port is probed with or without a lockfile, so it must be one
    // nothing listens on - not :8000, where a real `wpt serve` may run.
    server.port = try freePort();
    server.probe_window_ms = 300;

    try std.testing.expect(!try server.checkExistingServer());
    try std.testing.expect(server.pid == null);
}

/// Pids that cannot exist (above any pid_max): the test launchers below start
/// no process, and a `stop()` that signals one of these signals nothing.
const no_such_pid: posix.pid_t = 2147483640;

/// A launcher for the tests that starts no process: `spawn` binds the
/// server's port in this process, as `wpt serve` binds its ports. When the
/// port is free the "server" is up until `deinit`; when something already
/// holds it, the "server" has died at bind - what a real `wpt serve` does
/// beside the shared one.
const BindingLauncher = struct {
    pid: posix.pid_t,
    spawns: u32 = 0,
    listener: ?std.Io.net.Server = null,

    fn launcher(self: *BindingLauncher) WptServer.Launcher {
        return .{ .context = self, .spawn = spawn, .exited = exited };
    }

    fn spawn(context: ?*anyopaque, server: *WptServer) anyerror!posix.pid_t {
        const self: *BindingLauncher = @ptrCast(@alignCast(context.?));
        self.spawns += 1;
        const address = try std.Io.net.IpAddress.parseIp4("127.0.0.1", server.port);
        self.listener = address.listen(std.testing.io, .{ .mode = .stream }) catch null;
        return self.pid;
    }

    fn exited(context: ?*anyopaque, pid: posix.pid_t) bool {
        const self: *BindingLauncher = @ptrCast(@alignCast(context.?));
        std.debug.assert(pid == self.pid);
        return self.listener == null;
    }

    fn deinit(self: *BindingLauncher) void {
        if (self.listener) |*l| l.deinit(std.testing.io);
    }
};

/// A listener that starts listening only after a delay, on its own thread:
/// a served port whose first connects fail, as a busy shared server's do.
const LateListener = struct {
    port: u16,
    delay_ms: u64,
    listener: ?std.Io.net.Server = null,

    fn run(self: *LateListener) void {
        clock.sleep(self.delay_ms * std.time.ns_per_ms);
        const address = std.Io.net.IpAddress.parseIp4("127.0.0.1", self.port) catch return;
        self.listener = address.listen(std.testing.io, .{ .mode = .stream }) catch null;
    }

    fn deinit(self: *LateListener) void {
        if (self.listener) |*l| l.deinit(std.testing.io);
    }
};

fn expectLockfile(dir: std.Io.Dir, expected: []const u8) !void {
    var buf: [64]u8 = undefined;
    try std.testing.expectEqualStrings(expected, try dir.readFile(std.testing.io, LOCKFILE_NAME, &buf));
}

test "a lockfile naming a dead pid is adopted, and left as it is, while its port is served" {
    // The shared server's lock can name a pid that is gone (a runner that
    // spawned, died at bind and wrote its pid anyway). The port is what
    // answers the question, and adopting rewrites nothing.
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(root);

    var listener = try listenAnywhere();
    defer listener.deinit(std.testing.io);
    const port = listener.socket.address.getPort();
    try writeTestLockfile(std.testing.io, tmp.dir, no_such_pid, port);

    var launcher: BindingLauncher = .{ .pid = no_such_pid - 1 };
    defer launcher.deinit();
    const server = try WptServer.init(allocator, root);
    defer server.deinit();
    server.launcher = launcher.launcher();
    server.probe_window_ms = 300;

    try server.start();
    try std.testing.expectEqual(@as(u32, 0), launcher.spawns);
    try std.testing.expect(!server.we_spawned);
    try std.testing.expect(server.pid == null);
    try std.testing.expectEqual(port, server.port);
    var expected: [64]u8 = undefined;
    try expectLockfile(tmp.dir, try std.fmt.bufPrint(&expected, "{d}:{d}\n", .{ no_such_pid, port }));
}

test "a missing lockfile is no reason to spawn while the port is served" {
    // 2026-10-28 on chat.local: once the shared server's lock was gone,
    // every runner that started spawned its own `wpt serve`, which died at
    // bind, and then deleted the lock again at exit.
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(root);

    var listener = try listenAnywhere();
    defer listener.deinit(std.testing.io);
    const port = listener.socket.address.getPort();

    var launcher: BindingLauncher = .{ .pid = no_such_pid };
    defer launcher.deinit();
    const server = try WptServer.init(allocator, root);
    defer server.deinit();
    server.launcher = launcher.launcher();
    server.probe_window_ms = 300;
    server.port = port;

    try server.start();
    try std.testing.expectEqual(@as(u32, 0), launcher.spawns);
    try std.testing.expect(!server.we_spawned);
    try std.testing.expect(server.pid == null);
    try std.testing.expectError(error.FileNotFound, tmp.dir.access(std.testing.io, LOCKFILE_NAME, .{}));
}

test "an unreadable lockfile is no reason to spawn while the port is served" {
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(root);

    var listener = try listenAnywhere();
    defer listener.deinit(std.testing.io);
    const port = listener.socket.address.getPort();
    {
        var file = try tmp.dir.createFile(std.testing.io, LOCKFILE_NAME, .{});
        defer file.close(std.testing.io);
        try file.writeStreamingAll(std.testing.io, "not a lock");
    }

    var launcher: BindingLauncher = .{ .pid = no_such_pid };
    defer launcher.deinit();
    const server = try WptServer.init(allocator, root);
    defer server.deinit();
    server.launcher = launcher.launcher();
    server.probe_window_ms = 300;
    server.port = port;

    try server.start();
    try std.testing.expectEqual(@as(u32, 0), launcher.spawns);
    try std.testing.expect(!server.we_spawned);
    try expectLockfile(tmp.dir, "not a lock");
}

test "a port whose first connects fail is retried before its lockfile is called stale" {
    // One failed connect - a busy shared server's accept queue - used to be
    // enough to delete its lock and spawn a second server.
    const allocator = std.testing.allocator;
    const port = try freePort();

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(root);

    try writeTestLockfile(std.testing.io, tmp.dir, std.c.getpid(), port);
    var late: LateListener = .{ .port = port, .delay_ms = 300 };
    defer late.deinit();
    const thread = try std.Thread.spawn(.{}, LateListener.run, .{&late});

    var launcher: BindingLauncher = .{ .pid = no_such_pid };
    defer launcher.deinit();
    const server = try WptServer.init(allocator, root);
    defer server.deinit();
    server.launcher = launcher.launcher();
    server.probe_window_ms = 3000;

    const started = server.start();
    thread.join();
    try started;
    try std.testing.expectEqual(@as(u32, 0), launcher.spawns);
    try std.testing.expect(!server.we_spawned);
    try std.testing.expectEqual(std.c.getpid(), server.pid.?);
    var expected: [64]u8 = undefined;
    try expectLockfile(tmp.dir, try std.fmt.bufPrint(&expected, "{d}:{d}\n", .{ std.c.getpid(), port }));
}

test "a spawned server that dies at bind while the port answers is adopted, and nothing is rewritten" {
    // What `start` does once it has decided to spawn. The port turns out to
    // be served by someone else: our child dies at bind, and the lock must
    // still name the server that answers, not the corpse.
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(root);

    var listener = try listenAnywhere();
    defer listener.deinit(std.testing.io);
    const port = listener.socket.address.getPort();
    try writeTestLockfile(std.testing.io, tmp.dir, std.c.getpid(), port);

    var launcher: BindingLauncher = .{ .pid = no_such_pid };
    defer launcher.deinit();
    const server = try WptServer.init(allocator, root);
    defer server.deinit();
    server.launcher = launcher.launcher();
    server.probe_window_ms = 300;
    server.port = port;

    try server.spawnServer();
    try std.testing.expectEqual(@as(u32, 1), launcher.spawns);
    try std.testing.expect(launcher.listener == null);
    try std.testing.expect(!server.we_spawned);
    try std.testing.expectEqual(std.c.getpid(), server.pid.?);
    var expected: [64]u8 = undefined;
    try expectLockfile(tmp.dir, try std.fmt.bufPrint(&expected, "{d}:{d}\n", .{ std.c.getpid(), port }));
}

test "stop removes the lockfile only while it names our own pid" {
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(root);

    const server = try WptServer.init(allocator, root);
    defer server.deinit();
    const port = try freePort();
    server.port = port;

    // Another runner's server has the lock now: ours is not to remove.
    try writeTestLockfile(std.testing.io, tmp.dir, std.c.getpid(), port);
    server.pid = no_such_pid;
    server.we_spawned = true;
    server.stop();
    var expected: [64]u8 = undefined;
    try expectLockfile(tmp.dir, try std.fmt.bufPrint(&expected, "{d}:{d}\n", .{ std.c.getpid(), port }));

    // Our own lock goes with our server.
    try writeTestLockfile(std.testing.io, tmp.dir, no_such_pid, port);
    server.pid = no_such_pid;
    server.we_spawned = true;
    server.stop();
    try std.testing.expectError(error.FileNotFound, tmp.dir.access(std.testing.io, LOCKFILE_NAME, .{}));
}

/// One runner of the race below: starts when `go` is set.
const RacingRunner = struct {
    server: *WptServer,
    launcher: BindingLauncher,
    go: *std.atomic.Value(bool),
    result: anyerror!void = {},

    fn run(self: *RacingRunner) void {
        while (!self.go.load(.acquire)) std.atomic.spinLoopHint();
        self.result = self.server.start();
    }
};

test "two runners starting together spawn one server between them" {
    // A sweep starts its runners at once. With no server up, each probes,
    // finds nothing and would spawn; one at a time decides, and the second
    // adopts what the first started.
    const allocator = std.testing.allocator;
    const port = try freePort();

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(root);

    var go = std.atomic.Value(bool).init(false);
    var runners: [2]RacingRunner = undefined;
    for (&runners, 0..) |*r, i| {
        r.* = .{
            .server = try WptServer.init(allocator, root),
            .launcher = .{ .pid = no_such_pid - @as(posix.pid_t, @intCast(i)) },
            .go = &go,
        };
        r.server.launcher = r.launcher.launcher();
        r.server.probe_window_ms = 300;
        r.server.port = port;
    }
    defer for (&runners) |*r| {
        r.server.deinit();
        r.launcher.deinit();
    };

    var threads: [2]std.Thread = undefined;
    for (&threads, &runners) |*t, *r| t.* = try std.Thread.spawn(.{}, RacingRunner.run, .{r});
    go.store(true, .release);
    for (threads) |t| t.join();
    for (runners) |r| try r.result;

    try std.testing.expectEqual(@as(u32, 1), runners[0].launcher.spawns + runners[1].launcher.spawns);
    const spawner: usize = if (runners[0].server.we_spawned) 0 else 1;
    try std.testing.expect(runners[spawner].server.we_spawned);
    try std.testing.expect(!runners[1 - spawner].server.we_spawned);
    var expected: [64]u8 = undefined;
    try expectLockfile(tmp.dir, try std.fmt.bufPrint(&expected, "{d}:{d}\n", .{ runners[spawner].launcher.pid, port }));
}

test "WptServer.buildTestUrl" {
    const allocator = std.testing.allocator;

    const server = try WptServer.init(allocator, "tests/wpt");
    defer server.deinit();

    // Window context (default for .any.js)
    {
        const url = try server.buildTestUrl(allocator, "url/url-constructor.any.js", .window, "");
        defer allocator.free(url);
        try std.testing.expectEqualStrings("http://web-platform.test:8000/url/url-constructor.any.html", url);
    }

    // Worker context generates .any.worker.html
    {
        const url = try server.buildTestUrl(allocator, "url/url-constructor.any.js", .worker, "");
        defer allocator.free(url);
        try std.testing.expectEqualStrings("http://web-platform.test:8000/url/url-constructor.any.worker.html", url);
    }

    // A service worker variant is https whatever the file's name says
    // (WPT's manifest: tools/manifest/item.py), on the TLS listener.
    {
        const url = try server.buildTestUrl(allocator, "url/url-constructor.any.js", .serviceworker, "");
        defer allocator.free(url);
        try std.testing.expectEqualStrings("https://web-platform.test:8443/url/url-constructor.any.serviceworker.html", url);
    }
    {
        const url = try server.buildTestUrl(allocator, "cookiestore/x.https.any.js", .serviceworker, "?v");
        defer allocator.free(url);
        try std.testing.expectEqualStrings("https://web-platform.test:8443/cookiestore/x.https.any.serviceworker.html?v", url);
    }

    // Window context for another .any.js test
    {
        const url = try server.buildTestUrl(allocator, "encoding/api-basics.any.js", .window, "");
        defer allocator.free(url);
        try std.testing.expectEqualStrings("http://web-platform.test:8000/encoding/api-basics.any.html", url);
    }

    // HTML files ignore context (always use raw path)
    {
        const url = try server.buildTestUrl(allocator, "dom/nodes/Element-matches.html", .window, "");
        defer allocator.free(url);
        try std.testing.expectEqualStrings("http://web-platform.test:8000/dom/nodes/Element-matches.html", url);
    }
}

test "buildTestUrl appends a variant verbatim" {
    // A variant carries its own leading `?` or `#` - WPT writes them as
    // `<meta name="variant" content="?include=file">` - so it is concatenated
    // rather than joined. Anything that normalised it here would build a URL
    // that is not the one MANIFEST.json lists.
    const allocator = std.testing.allocator;

    const server = try WptServer.init(allocator, "tests/wpt");
    defer server.deinit();

    {
        const url = try server.buildTestUrl(allocator, "encoding/single-byte-decoder.html", .window, "?windows-1252");
        defer allocator.free(url);
        try std.testing.expectEqualStrings(
            "http://web-platform.test:8000/encoding/single-byte-decoder.html?windows-1252",
            url,
        );
    }

    // A fragment variant is passed through untouched, not turned into a query.
    {
        const url = try server.buildTestUrl(allocator, "dom/nodes/Element-matches.html", .window, "#target");
        defer allocator.free(url);
        try std.testing.expectEqualStrings(
            "http://web-platform.test:8000/dom/nodes/Element-matches.html#target",
            url,
        );
    }
}

test "buildTestUrl puts the variant after the generated wrapper suffix" {
    // The path `wpt serve` routes on is the wrapper - `x.any.worker.html` - and
    // the query is what the test reads back out of `location.search`. Appending
    // the variant before the suffix would ask for `x.any?q=1.worker.html` and
    // 404 every variant of every .any.js in the corpus.
    const allocator = std.testing.allocator;

    const server = try WptServer.init(allocator, "tests/wpt");
    defer server.deinit();

    {
        const url = try server.buildTestUrl(allocator, "url/url-constructor.any.js", .window, "?include=file");
        defer allocator.free(url);
        try std.testing.expectEqualStrings(
            "http://web-platform.test:8000/url/url-constructor.any.html?include=file",
            url,
        );
    }
    {
        const url = try server.buildTestUrl(allocator, "url/url-constructor.any.js", .worker, "?include=file");
        defer allocator.free(url);
        try std.testing.expectEqualStrings(
            "http://web-platform.test:8000/url/url-constructor.any.worker.html?include=file",
            url,
        );
    }
    {
        const url = try server.buildTestUrl(allocator, "html/dom/idlharness.https.window.js", .window, "?exclude=Node");
        defer allocator.free(url);
        try std.testing.expectEqualStrings(
            "https://web-platform.test:8443/html/dom/idlharness.https.window.html?exclude=Node",
            url,
        );
    }
}

test "buildTestUrl with an empty variant is byte-identical to no variant" {
    // Two thirds of the corpus declares no variant and is modelled as declaring
    // one empty one, so this is the path almost every test takes. It has to
    // produce exactly the URL it produced before variants existed.
    const allocator = std.testing.allocator;

    const server = try WptServer.init(allocator, "tests/wpt");
    defer server.deinit();

    for ([_][]const u8{
        "dom/nodes/Element-matches.html",
        "url/url-constructor.any.js",
        "fetch/api/basic/keepalive.https.any.js",
    }) |path| {
        for ([_]test_parser.GlobalType{ .window, .worker }) |ctx| {
            const url = try server.buildTestUrl(allocator, path, ctx, "");
            defer allocator.free(url);
            try std.testing.expect(std.mem.indexOfScalar(u8, url, '?') == null);
            try std.testing.expect(std.mem.endsWith(u8, url, ".html"));
        }
    }
}

test "a variant does not leak into the document origin" {
    // Same-origin checks compare against `originFor`, which is derived from the
    // path alone. If the query ever reached the origin string, every variant of
    // every test would look cross-origin to its own blob URLs and workers.
    const allocator = std.testing.allocator;

    var server = WptServer{ .allocator = allocator, .wpt_root = "tests/wpt" };

    const url = try server.buildTestUrl(allocator, "url/a-element.html", .window, "?include=file");
    defer allocator.free(url);
    const origin = try server.originFor(allocator, "url/a-element.html");
    defer allocator.free(origin);
    try std.testing.expectEqualStrings(origin, originOfUrl(url).?);
}

test "isHttpsTest keys off the filename, not the directory" {
    // WPT's convention is a flag in the *filename*. A directory that happens to
    // contain the string must not drag every test under it onto TLS.
    try std.testing.expect(isHttpsTest("fetch/api/basic/keepalive.https.any.js"));
    try std.testing.expect(isHttpsTest("cookiestore/cookieStore_get_arguments.https.html"));
    try std.testing.expect(isHttpsTest("html/dom/idlharness.https.window.js"));

    try std.testing.expect(!isHttpsTest("url/url-constructor.any.js"));
    try std.testing.expect(!isHttpsTest("dom/nodes/Element-matches.html"));
    // "https" without the trailing dot is just a word in a name.
    try std.testing.expect(!isHttpsTest("fetch/api/request/request-https.html"));
    // A directory carrying the marker does not make the test itself secure.
    try std.testing.expect(!isHttpsTest("some.https.dir/plain.html"));
}

test "a .https. test is fetched over TLS on the HTTPS port" {
    // These are 371 of the 4,107 in-scope sources. Served over plain HTTP they
    // 404 or hang, so every one of them baselines as TIMEOUT for a reason that
    // has nothing to do with the engine.
    const allocator = std.testing.allocator;

    const server = try WptServer.init(allocator, "tests/wpt");
    defer server.deinit();

    {
        const url = try server.buildTestUrl(allocator, "cookiestore/cookieStore_get_arguments.https.html", .window, "");
        defer allocator.free(url);
        try std.testing.expectEqualStrings(
            "https://web-platform.test:8443/cookiestore/cookieStore_get_arguments.https.html",
            url,
        );
    }

    // The suffix rewrite for generated wrappers still applies under TLS.
    {
        const url = try server.buildTestUrl(allocator, "fetch/api/basic/keepalive.https.any.js", .window, "");
        defer allocator.free(url);
        try std.testing.expectEqualStrings(
            "https://web-platform.test:8443/fetch/api/basic/keepalive.https.any.html",
            url,
        );
    }
    {
        const url = try server.buildTestUrl(allocator, "html/dom/idlharness.https.window.js", .window, "");
        defer allocator.free(url);
        try std.testing.expectEqualStrings(
            "https://web-platform.test:8443/html/dom/idlharness.https.window.html",
            url,
        );
    }
}

test "HTTPS query flags select the TLS listener without matching other parameters" {
    const allocator = std.testing.allocator;
    const server = try WptServer.init(allocator, "tests/wpt");
    defer server.deinit();
    server.port = 8001;
    server.https_port = 8444;

    const cases = [_]struct {
        path: []const u8 = "websockets/cookies/006.html",
        variant: []const u8 = "",
        origin: []const u8,
    }{
        .{ .path = "crane/ws3-secure-cookie.https.html", .origin = "https://web-platform.test:8444" },
        .{ .variant = "?wss&wpt_flags=https", .origin = "https://web-platform.test:8444" },
        .{ .origin = "http://web-platform.test:8001" },
        .{ .variant = "?wpt_flags=www&wpt_flags=https#fragment", .origin = "https://web-platform.test:8444" },
        .{ .variant = "?wpt%5Fflags=h%74tps", .origin = "https://web-platform.test:8444" },
        .{ .variant = "?not_wpt_flags=https", .origin = "http://web-platform.test:8001" },
        .{ .variant = "?wpt_flags=https-extra", .origin = "http://web-platform.test:8001" },
        .{ .variant = "?wpt_flags=HTTPS", .origin = "http://web-platform.test:8001" },
        .{ .variant = "?other=wpt_flags%3Dhttps", .origin = "http://web-platform.test:8001" },
        .{ .variant = "#?wpt_flags=https", .origin = "http://web-platform.test:8001" },
        .{ .variant = "?other=1#wpt_flags=https", .origin = "http://web-platform.test:8001" },
    };
    for (cases) |case| {
        const built = try server.buildTestUrl(allocator, case.path, .window, case.variant);
        defer allocator.free(built);
        try std.testing.expectEqualStrings(case.origin, originOfUrl(built).?);
        const expected = try std.mem.concat(allocator, u8, &.{ case.origin, "/", case.path, case.variant });
        defer allocator.free(expected);
        try std.testing.expectEqualStrings(expected, built);
    }

    const worker_url = try server.buildTestUrl(allocator, "crane/ws3-flag.any.js", .worker, "?wpt_flags=https");
    defer allocator.free(worker_url);
    try std.testing.expectEqualStrings("https://web-platform.test:8444/crane/ws3-flag.any.worker.html?wpt_flags=https", worker_url);

    const h2_url = try server.buildTestUrl(allocator, "example.h2.html", .window, "?wpt_flags=https");
    defer allocator.free(h2_url);
    try std.testing.expectEqualStrings("https://web-platform.test:9000/example.h2.html?wpt_flags=https", h2_url);
}

test "a wpt_flags=h2 variant is fetched from the HTTP/2 listener, ahead of wpt_flags=https" {
    const allocator = std.testing.allocator;
    const server = try WptServer.init(allocator, "tests/wpt");
    defer server.deinit();
    server.port = 8001;
    server.https_port = 8444;

    const cases = [_]struct {
        path: []const u8 = "websockets/Close-1000-reason.any.js",
        context: test_parser.GlobalType = .window,
        variant: []const u8,
        url: []const u8,
    }{
        .{ .variant = "?wpt_flags=h2", .url = "https://web-platform.test:9000/websockets/Close-1000-reason.any.html?wpt_flags=h2" },
        .{ .context = .worker, .variant = "?wpt_flags=h2", .url = "https://web-platform.test:9000/websockets/Close-1000-reason.any.worker.html?wpt_flags=h2" },
        .{ .variant = "?wpt_flags=https&wpt_flags=h2", .url = "https://web-platform.test:9000/websockets/Close-1000-reason.any.html?wpt_flags=https&wpt_flags=h2" },
        .{ .variant = "?wpt%5Fflags=h%32", .url = "https://web-platform.test:9000/websockets/Close-1000-reason.any.html?wpt%5Fflags=h%32" },
        .{ .path = "websockets/x.https.any.js", .variant = "?wpt_flags=h2", .url = "https://web-platform.test:9000/websockets/x.https.any.html?wpt_flags=h2" },
        .{ .path = "service-workers/x.https.any.js", .context = .serviceworker, .variant = "?wpt_flags=h2", .url = "https://web-platform.test:9000/service-workers/x.https.any.serviceworker.html?wpt_flags=h2" },
        .{ .variant = "?wss", .url = "http://web-platform.test:8001/websockets/Close-1000-reason.any.html?wss" },
        .{ .variant = "?wpt_flags=h2x", .url = "http://web-platform.test:8001/websockets/Close-1000-reason.any.html?wpt_flags=h2x" },
        .{ .variant = "?wpt_flags=H2", .url = "http://web-platform.test:8001/websockets/Close-1000-reason.any.html?wpt_flags=H2" },
        .{ .variant = "?other=wpt_flags%3Dh2", .url = "http://web-platform.test:8001/websockets/Close-1000-reason.any.html?other=wpt_flags%3Dh2" },
        .{ .variant = "#wpt_flags=h2", .url = "http://web-platform.test:8001/websockets/Close-1000-reason.any.html#wpt_flags=h2" },
    };
    for (cases) |case| {
        const built = try server.buildTestUrl(allocator, case.path, case.context, case.variant);
        defer allocator.free(built);
        try std.testing.expectEqualStrings(case.url, built);
    }
}

test "a .h2. test is fetched from the HTTP/2 listener, and every URL builder agrees" {
    const allocator = std.testing.allocator;

    try std.testing.expect(isH2Test("fetch/api/basic/request-upload.h2.any.js"));
    try std.testing.expect(isH2Test("fetch/api/basic/request-upload.h2.any.worker.html"));
    try std.testing.expect(!isH2Test("fetch/h2.test/a.any.js"));
    try std.testing.expect(!isH2Test("fetch/api/basic/request-upload.any.js"));

    try std.testing.expectEqualStrings("http://web-platform.test:8000", testOriginFor("dom/nodes/Element-matches.html"));
    try std.testing.expectEqualStrings("https://web-platform.test:8443", testOriginFor("fetch/api/basic/keepalive.https.any.js"));
    try std.testing.expectEqualStrings("https://web-platform.test:9000", testOriginFor("xhr/status.h2.window.js"));
    // An h2 test is TLS as well; the HTTP/2 listener wins.
    try std.testing.expectEqualStrings("https://web-platform.test:9000", testOriginFor("a/b.h2.https.html"));

    const server = try WptServer.init(allocator, "tests/wpt");
    defer server.deinit();
    {
        const url = try server.buildTestUrl(allocator, "fetch/api/basic/request-upload.h2.any.js", .worker, "");
        defer allocator.free(url);
        try std.testing.expectEqualStrings("https://web-platform.test:9000/fetch/api/basic/request-upload.h2.any.worker.html", url);
    }
    {
        const origin = try server.originFor(allocator, "xhr/status.h2.window.js");
        defer allocator.free(origin);
        try std.testing.expectEqualStrings(testOriginFor("xhr/status.h2.window.js"), origin);
    }
}

test "the document origin matches the scheme and port the test was fetched from" {
    // Blob URLs and worker script fetches are same-origin checked against this
    // string. Handing a TLS test the http:// origin makes those checks fail in
    // a way that looks like a spec bug.
    const allocator = std.testing.allocator;

    const server = try WptServer.init(allocator, "tests/wpt");
    defer server.deinit();

    {
        const origin = try server.originFor(allocator, "url/url-constructor.any.js");
        defer allocator.free(origin);
        try std.testing.expectEqualStrings("http://web-platform.test:8000", origin);
    }
    {
        const origin = try server.originFor(allocator, "fetch/api/basic/keepalive.https.any.js");
        defer allocator.free(origin);
        try std.testing.expectEqualStrings("https://web-platform.test:8443", origin);
    }
}

test "a non-default port pair is carried into both schemes" {
    // The ports are fields, not literals, so a run that had to move off 8000
    // still builds URLs that point at itself.
    const allocator = std.testing.allocator;

    const server = try WptServer.init(allocator, "tests/wpt");
    defer server.deinit();
    server.port = 8001;
    server.https_port = 8444;

    {
        const url = try server.buildTestUrl(allocator, "dom/nodes/Element-matches.html", .window, "");
        defer allocator.free(url);
        try std.testing.expectEqualStrings("http://web-platform.test:8001/dom/nodes/Element-matches.html", url);
    }
    {
        const url = try server.buildTestUrl(allocator, "dom/nodes/Element-matches.https.html", .window, "");
        defer allocator.free(url);
        try std.testing.expectEqualStrings("https://web-platform.test:8444/dom/nodes/Element-matches.https.html", url);
    }
}

test "originOfUrl keeps scheme, host and port and drops everything after" {
    try std.testing.expectEqualStrings(
        "http://web-platform.test:8000",
        originOfUrl("http://web-platform.test:8000/url/a-element.html").?,
    );
    try std.testing.expectEqualStrings(
        "https://web-platform.test:8443",
        originOfUrl("https://web-platform.test:8443/fetch/api/basic/x.https.html?q=1#frag").?,
    );
}

test "originOfUrl handles an authority with no path at all" {
    try std.testing.expectEqualStrings(
        "http://web-platform.test:8000",
        originOfUrl("http://web-platform.test:8000").?,
    );
}

test "originOfUrl stops at a query or fragment that precedes any slash" {
    try std.testing.expectEqualStrings(
        "http://web-platform.test:8000",
        originOfUrl("http://web-platform.test:8000?q=1").?,
    );
}

test "originOfUrl declines anything that is not an absolute URL" {
    try std.testing.expectEqual(@as(?[]const u8, null), originOfUrl("/url/a-element.html"));
    try std.testing.expectEqual(@as(?[]const u8, null), originOfUrl("a-element.html"));
    try std.testing.expectEqual(@as(?[]const u8, null), originOfUrl(""));
}

test "the origin of a built test URL is the origin the test will report" {
    const allocator = std.testing.allocator;

    var server = WptServer{ .allocator = allocator, .wpt_root = "tests/wpt" };

    const plain = try server.buildTestUrl(allocator, "url/a-element.html", .window, "");
    defer allocator.free(plain);
    const plain_origin = try server.originFor(allocator, "url/a-element.html");
    defer allocator.free(plain_origin);
    try std.testing.expectEqualStrings(plain_origin, originOfUrl(plain).?);

    const tls = try server.buildTestUrl(allocator, "fetch/api/basic/x.https.html", .window, "");
    defer allocator.free(tls);
    const tls_origin = try server.originFor(allocator, "fetch/api/basic/x.https.html");
    defer allocator.free(tls_origin);
    try std.testing.expectEqualStrings(tls_origin, originOfUrl(tls).?);
}

test "the server's config is the WPT root's own with the runner's report aliased over the stock one" {
    // wptrunner serves its own testharnessreport.js through its server's
    // routes (environment.py, get_routes); `wpt serve` takes the same as a
    // config alias: a file mount point at the stock file's URL.
    const allocator = std.testing.allocator;
    const base =
        \\{"ports": {"http": [8000, 8001], "https": [8443, 8444]}, "check_subdomains": false,
        \\ "aliases": [{"url-path": "/resources/testharnessreport.js", "local-dir": "/old"}, {"url-path": "/x/", "local-dir": "/y"}]}
    ;
    const text = try serveConfig(allocator, base, "/wpt/.crane-wpt-serve-0");
    defer allocator.free(text);
    const parsed = try std.json.parseFromSlice(std.json.Value, allocator, text, .{});
    defer parsed.deinit();
    const root = parsed.value.object;
    // The root's settings stay.
    try std.testing.expectEqual(@as(i64, 8000), root.get("ports").?.object.get("http").?.array.items[0].integer);
    try std.testing.expectEqual(false, root.get("check_subdomains").?.bool);
    // Another alias stays; one at the report's URL is replaced by ours, and
    // the vendor file's joins it.
    const aliases = root.get("aliases").?.array.items;
    try std.testing.expectEqual(@as(usize, 3), aliases.len);
    try std.testing.expectEqualStrings("/x/", aliases[0].object.get("url-path").?.string);
    try std.testing.expectEqualStrings(report_url_path, aliases[1].object.get("url-path").?.string);
    try std.testing.expectEqualStrings(vendor_url_path, aliases[2].object.get("url-path").?.string);
    // wptserve's file mount point joins "local-dir" with the URL's last
    // segment: the directory that holds testharnessreport.js and
    // testdriver-vendor.js.
    try std.testing.expectEqualStrings("/wpt/.crane-wpt-serve-0", aliases[1].object.get("local-dir").?.string);
    try std.testing.expectEqualStrings("/wpt/.crane-wpt-serve-0", aliases[2].object.get("local-dir").?.string);
}

test "a WPT root with no config.json gets a config of the runner's aliases alone" {
    const allocator = std.testing.allocator;
    const text = try serveConfig(allocator, null, "/r");
    defer allocator.free(text);
    const parsed = try std.json.parseFromSlice(std.json.Value, allocator, text, .{});
    defer parsed.deinit();
    const aliases = parsed.value.object.get("aliases").?.array.items;
    try std.testing.expectEqual(@as(usize, 2), aliases.len);
    try std.testing.expectEqualStrings("/r", aliases[0].object.get("local-dir").?.string);
    try std.testing.expectEqualStrings("/r", aliases[1].object.get("local-dir").?.string);
}

test "the served vendor file is wptrunner's message-queue.js and testdriver-extra.js, unchanged, with the stock vendor file's headers" {
    // The runner's vendor file carries its marker and the stock headers
    // (resources/testdriver-vendor.js.headers: UTF-8, cached); a server that
    // serves the stock (empty) file is refused.
    try std.testing.expect(std.mem.startsWith(u8, vendor_js, "// " ++ vendor_marker));
    try std.testing.expect(std.mem.indexOf(u8, vendor_headers, "Content-Type: text/javascript; charset=utf-8") != null);
    try std.testing.expect(std.mem.indexOf(u8, vendor_headers, "Cache-Control: max-age=3600") != null);
    try std.testing.expect(servesRunnerVendor("HTTP/1.1 200 OK\r\nContent-Type: text/javascript; charset=utf-8\r\n\r\n// " ++ vendor_marker ++ "\n"));
    try std.testing.expect(!servesRunnerVendor("HTTP/1.1 200 OK\r\nContent-Type: text/javascript; charset=utf-8\r\n\r\n// This file intentionally left blank\n"));
    try std.testing.expect(!servesRunnerVendor("HTTP/1.1 200 OK\r\nContent-Type: text/javascript\r\n\r\n// " ++ vendor_marker ++ "\n"));
    // The copies are the WPT checkout's own files, byte for byte: a WPT
    // update that changes them fails here until the vendor file follows.
    // (A worktree has no WPT checkout: skipped there.)
    const io = std.testing.io;
    const dir = "tests/wpt/tools/wptrunner/wptrunner/";
    for ([_][]const u8{ "executors/message-queue.js", "testdriver-extra.js" }) |name| {
        const path = try std.fs.path.join(std.testing.allocator, &.{ dir, name });
        defer std.testing.allocator.free(path);
        const upstream = std.Io.Dir.cwd().readFileAlloc(io, path, std.testing.allocator, .limited(1 << 20)) catch return error.SkipZigTest;
        defer std.testing.allocator.free(upstream);
        const begin = try std.fmt.allocPrint(std.testing.allocator, "// ---- BEGIN {s}\n", .{name});
        defer std.testing.allocator.free(begin);
        const end = try std.fmt.allocPrint(std.testing.allocator, "// ---- END {s}\n", .{name});
        defer std.testing.allocator.free(end);
        const start = (std.mem.indexOf(u8, vendor_js, begin) orelse return error.TestNoCopy) + begin.len;
        const stop = std.mem.indexOfPos(u8, vendor_js, start, end) orelse return error.TestNoCopy;
        const trimmed = std.mem.trimEnd(u8, upstream, "\n");
        try std.testing.expectEqualStrings(trimmed, std.mem.trimEnd(u8, vendor_js[start..stop], "\n"));
    }
    // The report carries message-queue.js too, as wptrunner's report route.
    const mq = std.Io.Dir.cwd().readFileAlloc(io, dir ++ "executors/message-queue.js", std.testing.allocator, .limited(1 << 20)) catch return error.SkipZigTest;
    defer std.testing.allocator.free(mq);
    try std.testing.expect(std.mem.indexOf(u8, report_js, std.mem.trimEnd(u8, mq, "\n")) != null);
}

test "the served report has the stock report's headers: UTF-8, cached as the harness is" {
    // A classic script with no charset decodes in its document's encoding
    // (HTML "fetch a classic script": the fallback encoding): a UTF-16 page
    // (html/syntax/charset/without-inheritance.html) decoded the report as
    // UTF-16 and never got its completion hook - TIMEOUT. wptserve reads a
    // served file's `<file>.headers` (handlers.load_headers); the stock
    // resources/testharnessreport.js.headers says this, as wptrunner's route
    // serves its own report "text/javascript;charset=utf8" (environment.py).
    try std.testing.expect(std.mem.indexOf(u8, report_headers, "Content-Type: text/javascript; charset=utf-8") != null);
    try std.testing.expect(std.mem.indexOf(u8, report_headers, "Cache-Control: max-age=3600") != null);
}

test "the served report carries the marker the runner checks a server for" {
    try std.testing.expect(std.mem.indexOf(u8, report_js, report_marker) != null);
    // An HTTP answer that carries it, as UTF-8, is the runner's report; the stock file's is not.
    try std.testing.expect(servesRunnerReport("HTTP/1.1 200 OK\r\nContent-Type: text/javascript; charset=utf-8\r\n\r\n// " ++ report_marker ++ "\n(function(){})();"));
    // One served without its charset - a server missing the .headers file - is refused.
    try std.testing.expect(!servesRunnerReport("HTTP/1.1 200 OK\r\nContent-Type: text/javascript\r\n\r\n// " ++ report_marker ++ "\n(function(){})();"));
    try std.testing.expect(!servesRunnerReport("HTTP/1.1 200 OK\r\n\r\n/* This file is intentionally empty; see \"Writing your own testharness report\" */"));
    try std.testing.expect(!servesRunnerReport("HTTP/1.1 404 Not Found\r\n\r\n" ++ report_marker));
}

test "the alias files are named by what they hold, so runners of two versions never overwrite each other's" {
    const a = serveFileStem("{}");
    const b = serveFileStem("{\"ports\":{}}");
    try std.testing.expect(!std.mem.eql(u8, &a, &b));
    try std.testing.expectEqualSlices(u8, &a, &serveFileStem("{}"));
}
