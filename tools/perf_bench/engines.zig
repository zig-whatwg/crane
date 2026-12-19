//! The engines and how each is launched on a page: pinned binaries (a pin
//! file per engine, written by its setup script on the measuring host) and
//! the exact command line, which every journal row records.
//!
//! Launched as each is used headless, in the background, never taking focus
//! (the user's rule):
//!   crane       the browser's own binary, `crane <url>` (GitHub #549: the
//!               binary that ships is the one timed), with neither of its
//!               default listeners (`crane_flags`): it opens its first window
//!               on the page and runs until the runner's SIGTERM; crane_fast
//!               is the same binary from the ReleaseFast release build. In
//!               the pressure pass of a lane's cost pair (`--pressure`) its
//!               CDP port is on (`LaunchOptions.remote_debugging`: [ruling
//!               perf-2], [ruling mempress1-3]). A pin whose binary is named
//!               `repl` - the retired console an earlier round timed, a drift
//!               control - keeps the console's own command line, `repl <url>`
//!               with its stdin a pipe held open (`craneBinaryOf`, [ruling
//!               norepl1-1] Q4);
//!   chrome      `--headless=new <url>` with a fresh --user-data-dir;
//!   firefox     `--headless --profile <dir> <url>`, the profile's user.js
//!               turning off first-run pages, telemetry and updates;
//!   lightpanda  `serve` (its CDP server), driven over CDP (cdp.zig);
//!   safari      safaridriver, driven over WebDriver (webdriver.zig): Safari
//!               has no headless mode, and its WebKit processes are launchd's
//!               children, so the process set names them;
//!   ladybird    Ladybird Alpha's bundled WebDriver (`--headless --listen-address
//!               127.0.0.1 --port <port> --profile-path <profile>`), driven over
//!               WebDriver (webdriver.zig), its profile's `config/Settings.json`
//!               turning off update checks, background networking and crash
//!               report sending; every child process (Ladybird, WebContent,
//!               RequestServer, Compositor, ProcessReaper, ...) stays under
//!               WebDriver's tree.

const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const journal = @import("journal.zig");

pub const Name = journal.EngineName;

/// A pin file: `key=value` lines. Required: name, version, build, binary,
/// sha256. Crane's also: commit, optimize, v8, target_cpu. Safari's: webdriver.
/// Crane's may add `args`.
pub const Pin = struct {
    name: Name,
    version: []const u8,
    build: []const u8,
    binary: []const u8,
    sha256: []const u8,
    commit: ?[]const u8 = null,
    optimize: ?[]const u8 = null,
    /// The CPU the build's code is for (crane.modes `target_cpu`, repl.modes
    /// in a console from before GitHub #549; build_mode.zig `writeCpu`):
    /// "apple_m1".
    target_cpu: ?[]const u8 = null,
    v8: ?[]const u8 = null,
    /// safaridriver (Safari) or Ladybird's bundled WebDriver (Ladybird).
    webdriver: ?[]const u8 = null,
    /// When the setup script installed or checked it.
    installed: ?[]const u8 = null,
    /// A Crane build's flags beyond the suite's, space-separated,
    /// appended after them (`launchWith`): a cost window's Profile row runs
    /// the tip's build again with `--renderer-process-limit=2`, which
    /// gives its Browser a Profile (lane conc1 B6a-1, [ruling conc1-48]).
    /// Such a pin runs a byte copy of the build from a dir of its own: a
    /// record names its pin by its binary's path (runner.pinOf), so two
    /// pins of one binary are one engine twice (`checkPinSet`).
    args: ?[]const u8 = null,
    /// A Crane build's console takes `--enable-test-utils` (GitHub #601):
    /// its usage lists the switch (`usageListsTestUtilsSwitch`, asked once
    /// per pin by `perf_bench run`'s input checks), so a collecting launch
    /// turns TestUtils on with it, as Chrome's takes --js-flags=--expose-gc.
    /// A console from before the switch has TestUtils in every page and
    /// refuses a switch it does not know: it is launched as it was timed.
    /// Never read from a pin file.
    test_utils_switch: bool = false,
};

pub const PinError = error{ PinMissingKey, PinUnknownEngine, PinBadSha256, PinMissingBuildIdentity, PinWrongBuild, PinMissingWebDriver, PinArgsNotCrane };

pub const PinSetError = error{ PinDuplicateEngine, PinsSameCommit, PinsTwoCommits, PinBaseWithoutTip, PinWrongTarget };

/// How a pin set is read (`checkPinSet`).
pub const PinSetOptions = struct {
    /// `--same-commit`: a base-vs-base pair - the Crane base and the tip of
    /// one commit, which measures the pair's own noise (main, 2026-11-29,
    /// lane gatefix2).
    same_commit: bool = false,
    /// `--shared`: a shared cost window ([ruling tools3-1], lane tools3):
    /// one base and several tips, each a `crane` pin of its own binary,
    /// each held against the base to the pair's rules.
    shared: bool = false,
};

/// What a run's pins must be together: one pin per engine; a Crane base
/// (`crane_base`) only beside the Crane it is the base of (`crane`), and
/// never of the same commit as another Crane pin - the base and the tip of
/// one commit compare nothing (lane perf2's Crane-only window). ReleaseFast
/// beside ReleaseSafe of one commit is round 0's pair, and allowed.
///
/// The Crane builds a run compares - `crane`, `crane_fast`, `crane_base` -
/// share one CPU target (`PinWrongTarget`; the user, 2026-11-06: published
/// numbers use a fixed target, -Dcpu=apple_m1): two targets are two code
/// layouts, so a tip against a base built for another CPU measures the
/// target, not the change (lane perf2b: a chat2-built tip, +12.6% on a
/// sub-microsecond row against a chat.local-built base). The drift control
/// (`crane_control`) is exempt from both rules: it is an earlier round's
/// binary as that round built it, compared only with that round's rows, and
/// beside a base of its own commit rebuilt for the fixed target it is what
/// isolates the target change. With `same_commit` (`--same-commit`) the
/// Crane base and the Crane pins beside it are ONE commit - a base-vs-base
/// pair, the pair's own noise - and two commits are refused; every other
/// rule holds. With `shared` (`--shared`, a shared cost window: [ruling
/// tools3-1]) the set may hold several `crane` pins - the tips - each of its
/// own binary; every rule above holds between each tip and the base.
pub fn checkPinSet(pins: []const Pin, opts: PinSetOptions) PinSetError!void {
    for (pins, 0..) |p, i| {
        for (pins[i + 1 ..]) |q| {
            if (p.name == q.name) {
                // A shared window's tips: one engine, each its own console.
                // One binary twice is one engine twice whatever its args: a
                // record names its pin by its binary (runner.pinOf), so
                // another configuration runs a byte copy of the build.
                if (!opts.shared or p.name != .crane or std.mem.eql(u8, p.binary, q.binary)) return error.PinDuplicateEngine;
            }
            if (p.name == .crane_control or q.name == .crane_control) continue;
            const base_pair = p.name == .crane_base or q.name == .crane_base;
            if (base_pair and p.name.isCrane() and q.name.isCrane()) {
                const one_commit = p.commit != null and q.commit != null and std.mem.eql(u8, p.commit.?, q.commit.?);
                // --same-commit: the base-vs-base pair is one commit, and nothing else.
                if (opts.same_commit) {
                    if (!one_commit) return error.PinsTwoCommits;
                } else if (one_commit) return error.PinsSameCommit;
            }
            if (p.name.isCrane() and q.name.isCrane()) {
                const pt = p.target_cpu orelse return error.PinWrongTarget;
                const qt = q.target_cpu orelse return error.PinWrongTarget;
                if (!std.mem.eql(u8, pt, qt)) return error.PinWrongTarget;
            }
        }
    }
    var base = false;
    var tip = false;
    for (pins) |p| switch (p.name) {
        .crane_base => base = true,
        .crane => tip = true,
        else => {},
    };
    if (base and !tip) return error.PinBaseWithoutTip;
}

/// The name a pin's launches, logs and lines go by: its engine's, or - in a
/// shared set, where several tips are `crane` - the engine's with the tip's
/// ordinal among them ("crane-2"). A set whose names are all different (every
/// run but a shared window's) is labelled exactly as it always was.
pub fn pinLabel(arena: Allocator, pins: []const Pin, i: usize) Allocator.Error![]const u8 {
    var w: Io.Writer.Allocating = .init(arena);
    writePinLabel(&w.writer, pins, i) catch return error.OutOfMemory;
    return w.written();
}

/// `pinLabel`, written to `w`.
pub fn writePinLabel(w: *Io.Writer, pins: []const Pin, i: usize) Io.Writer.Error!void {
    var ordinal: usize = 0;
    var count: usize = 0;
    for (pins, 0..) |p, k| if (p.name == pins[i].name) {
        count += 1;
        if (k <= i) ordinal += 1;
    };
    if (count == 1) return w.writeAll(@tagName(pins[i].name));
    try w.print("{t}-{d}", .{ pins[i].name, ordinal });
}

pub fn parsePin(arena: Allocator, text: []const u8) (PinError || Allocator.Error)!Pin {
    var name: ?Name = null;
    var fields: struct { version: ?[]const u8 = null, build: ?[]const u8 = null, binary: ?[]const u8 = null, sha256: ?[]const u8 = null, commit: ?[]const u8 = null, optimize: ?[]const u8 = null, target_cpu: ?[]const u8 = null, v8: ?[]const u8 = null, webdriver: ?[]const u8 = null, installed: ?[]const u8 = null, args: ?[]const u8 = null } = .{};
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        const eq = std.mem.indexOfScalar(u8, line, '=') orelse continue;
        const key = line[0..eq];
        const value = try arena.dupe(u8, line[eq + 1 ..]);
        if (std.mem.eql(u8, key, "name")) {
            name = std.meta.stringToEnum(Name, value) orelse return error.PinUnknownEngine;
        } else inline for (@typeInfo(@TypeOf(fields)).@"struct".field_names) |field| {
            if (std.mem.eql(u8, key, field)) @field(fields, field) = value;
        }
    }
    const pin: Pin = .{
        .name = name orelse return error.PinMissingKey,
        .version = fields.version orelse return error.PinMissingKey,
        .build = fields.build orelse return error.PinMissingKey,
        .binary = fields.binary orelse return error.PinMissingKey,
        .sha256 = fields.sha256 orelse return error.PinMissingKey,
        .commit = fields.commit,
        .optimize = fields.optimize,
        .target_cpu = fields.target_cpu,
        .v8 = fields.v8,
        .webdriver = fields.webdriver,
        .installed = fields.installed,
        .args = fields.args,
    };
    if (!journal.isSha256(pin.sha256)) return error.PinBadSha256;
    if (pin.args != null and !pin.name.isCrane()) return error.PinArgsNotCrane;
    if (pin.name.isCrane()) {
        if (pin.commit == null or pin.optimize == null or pin.v8 == null) return error.PinMissingBuildIdentity;
        // The CPU the build's code is for (crane.modes `target_cpu`): a build
        // identity without it does not say which code was timed - two
        // builds of one source for two CPUs are two layouts (docs/lessons/
        // testing-a-frozen-console-is-one-builds-layout.md). The drift
        // control is an earlier round's binary, pinned as that round pinned
        // it: round 0's recorded none.
        if (pin.target_cpu == null and pin.name != .crane_control) return error.PinMissingBuildIdentity;
        // The comparison rule: Crane is timed in its release build, never the
        // correctness runner, and each Crane engine in its own mode - the
        // modes as build_mode.zig `describe` names them (zig-out/bin/
        // crane.modes), so a pin cannot put one build under the other's name.
        if (!std.mem.eql(u8, pin.optimize.?, craneModes(pin.name))) return error.PinWrongBuild;
    }
    if ((pin.name == .safari or pin.name == .ladybird) and pin.webdriver == null) return error.PinMissingWebDriver;
    return pin;
}

/// The modes a Crane engine's build has, as build_mode.zig `describe`
/// writes them into zig-out/bin/crane.modes (the production graph's,
/// ReleaseSafe or under -Dwpt-runner-release-fast ReleaseFast; a console
/// from before GitHub #549 wrote the same lines into repl.modes).
pub fn craneModes(name: Name) []const u8 {
    return switch (name) {
        // The base is an earlier build of the same release build.
        .crane, .crane_base, .crane_control => "root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap, libc malloc",
        .crane_fast => "root ReleaseFast, Crane modules ReleaseFast, C libraries ReleaseFast, sanitize_c off, libc malloc",
        .chrome, .firefox, .safari, .lightpanda, .ladybird => unreachable,
    };
}

/// The SHA-256 of a file, as 64 lowercase hex digits.
pub fn sha256File(io: Io, path: []const u8, out: *[64]u8) !void {
    var file = try Io.Dir.cwd().openFile(io, path, .{});
    defer file.close(io);
    var hasher = std.crypto.hash.sha2.Sha256.init(.{});
    var buf: [64 * 1024]u8 = undefined;
    var reader = file.reader(io, &buf);
    while (true) {
        const chunk = reader.interface.peekGreedy(1) catch |err| switch (err) {
            error.EndOfStream => break,
            else => return err,
        };
        hasher.update(chunk);
        reader.interface.toss(chunk.len);
    }
    var digest: [32]u8 = undefined;
    hasher.final(&digest);
    out.* = std.fmt.bytesToHex(digest, .lower);
}

/// Firefox's user.js: no first-run pages, default-browser check, telemetry,
/// updates, Normandy, captive-portal probe or crash-restore prompt - the
/// prefs mozprofile and geckodriver set for automation (each one a network
/// request or a page the measured run would otherwise include).
pub const firefox_user_js =
    \\user_pref("browser.shell.checkDefaultBrowser", false);
    \\user_pref("browser.startup.homepage_override.mstone", "ignore");
    \\user_pref("browser.startup.page", 0);
    \\user_pref("browser.aboutwelcome.enabled", false);
    \\user_pref("browser.newtabpage.enabled", false);
    \\user_pref("browser.sessionstore.resume_from_crash", false);
    \\user_pref("browser.tabs.warnOnClose", false);
    \\user_pref("datareporting.policy.dataSubmissionEnabled", false);
    \\user_pref("datareporting.healthreport.uploadEnabled", false);
    \\user_pref("toolkit.telemetry.enabled", false);
    \\user_pref("toolkit.telemetry.unified", false);
    \\user_pref("toolkit.telemetry.server", "");
    \\user_pref("app.update.auto", false);
    \\user_pref("app.update.checkInstallTime", false);
    \\user_pref("app.update.disabledForTesting", true);
    \\user_pref("app.normandy.enabled", false);
    \\user_pref("extensions.update.enabled", false);
    \\user_pref("extensions.getAddons.cache.enabled", false);
    \\user_pref("network.captive-portal-service.enabled", false);
    \\user_pref("network.connectivity-service.enabled", false);
    \\user_pref("browser.safebrowsing.malware.enabled", false);
    \\user_pref("browser.safebrowsing.phishing.enabled", false);
    \\user_pref("browser.safebrowsing.downloads.enabled", false);
    \\user_pref("browser.safebrowsing.update.enabled", false);
    \\user_pref("services.settings.server", "");
    \\user_pref("browser.region.network.url", "");
    \\user_pref("dom.disable_open_during_load", false);
    \\
;

/// Chrome's flags beside --headless=new: puppeteer's defaults for a quiet
/// automated profile (no first run, no background networking, component
/// updates, sync, extensions or keychain prompts).
pub const chrome_flags = [_][]const u8{
    "--headless=new",
    "--no-first-run",
    "--no-default-browser-check",
    "--disable-background-networking",
    "--disable-component-update",
    "--disable-sync",
    "--disable-default-apps",
    "--disable-extensions",
    "--disable-features=Translate,MediaRouter,OptimizationHints",
    "--metrics-recording-only",
    "--mute-audio",
    "--password-store=basic",
    "--use-mock-keychain",
};

/// Chrome's flags on the host's OS beside `chrome_flags`. Linux: no sandbox.
/// Ubuntu 26.04 restricts unprivileged user namespaces to programs with an
/// AppArmor profile (kernel.apparmor_restrict_unprivileged_userns = 1), and a
/// Chrome for Testing copy has none, so its namespace sandbox cannot start
/// and it exits ("No usable sandbox"); puppeteer's documented setting for such
/// a host is --no-sandbox. The process model is the same (a zygote, renderer,
/// GPU and utility processes); the renderers run without the seccomp-bpf
/// filter and the broker. Every row records the flag (lane icount1).
pub fn chromeOsFlags(os: std.Target.Os.Tag) []const []const u8 {
    return switch (os) {
        .linux => &.{"--no-sandbox"},
        else => &.{},
    };
}

/// Crane's own binary (GitHub #549): no proxy (the pages are on loopback),
/// and neither default listener - CDP on 9222 and MCP on 9223 are a
/// client's way in, and no client talks to a timed page (tools/crane.zig
/// serveDaemon starts no DevTools server when both are off). It reads no
/// input, waits on no load of its own (its `--timeout` is a dump's) and
/// shuts down cleanly on SIGTERM, which is how the runner ends it.
pub const crane_flags = [_][]const u8{ "--proxy=direct", "--remote-debugging-port=off", "--mcp-port=off" };

/// The retired console's (`repl`, [ruling norepl1-1] Q4: an earlier round's
/// binary keeps the command line it was timed with): no proxy, and evaluation
/// and load ceilings above any page's own timeout (the runner's decide).
pub const repl_flags = [_][]const u8{ "--proxy=direct", "--timeout=900000" };

/// Which program a Crane pin's binary is, by its file's name: the retired
/// console when it is named `repl` (every console frozen before GitHub #549:
/// a drift control, the day before's console in the first round after the
/// change, an instrument-step window's base), else the browser's own binary
/// (`crane`, or a channel's, `crane-nightly`). A console is started through a
/// link that keeps its file's name (runner.zig `consoleLink`).
pub const CraneBinary = enum {
    crane,
    repl,

    /// The binary's file name as a journal row's `engine.binary` ends in it.
    pub fn fileName(b: CraneBinary) []const u8 {
        return @tagName(b);
    }
};

pub fn craneBinaryOf(binary: []const u8) CraneBinary {
    return if (std.mem.eql(u8, std.fs.path.basename(binary), "repl")) .repl else .crane;
}

pub const firefox_flags = [_][]const u8{ "--headless", "--no-remote" };

/// Safari's app: one per launch (`Launch.app_names`).
pub const safari_app_names = [_][]const u8{"Safari"};

/// Ladybird's per-profile config/Settings.json: no background networking,
/// no content blocker subscription downloads, no rolling-channel update
/// checks, and no crash report prompts/sending (keys verified from Ladybird
/// Alpha 2026.47.8's LibWebView Settings.cpp and about:settings scripts).
pub const ladybird_settings_json =
    \\{
    \\  "backgroundNetworking": {
    \\    "enabled": false,
    \\    "features": {
    \\      "contentBlockerSubscriptionUpdates": false,
    \\      "updateChecks": false
    \\    }
    \\  },
    \\  "crashReportSending": "never"
    \\}
    \\
;

/// `name`'s app, outside its launched tree (`Launch.app_names`).
pub fn appNames(name: Name) []const []const u8 {
    return switch (name) {
        .safari => &safari_app_names,
        .crane, .crane_fast, .crane_base, .crane_control, .chrome, .firefox, .lightpanda, .ladybird => &.{},
    };
}

/// The process names `name`'s set adds to its launched tree (`Launch.names`).
pub fn setNames(name: Name) []const []const u8 {
    return switch (name) {
        .safari => &safari_process_names,
        .crane, .crane_fast, .crane_base, .crane_control, .chrome, .firefox, .lightpanda, .ladybird => &.{},
    };
}

/// The process names Safari's set adds to safaridriver's tree: the browser
/// and the WebKit processes launchd starts for it.
pub const safari_process_names = [_][]const u8{
    "Safari",
    "com.apple.WebKit.WebContent",
    "com.apple.WebKit.Networking",
    "com.apple.WebKit.GPU",
};

/// How an engine reaches the page: on its command line, or by a protocol
/// after it starts.
pub const Drive = enum { argv, cdp, webdriver };

pub fn driveOf(name: Name) Drive {
    return switch (name) {
        .crane, .crane_fast, .crane_base, .crane_control, .chrome, .firefox => .argv,
        .lightpanda => .cdp,
        .safari, .ladybird => .webdriver,
    };
}

/// The command line that launches `pin`'s engine. `url` goes on it for the
/// engines that take one; `profile` is a fresh directory for this launch;
/// `port` the protocol port for those driven by one. The flags the journal
/// records are `argv[1..]` without the URL, with the profile directory
/// written as `<profile>`.
pub const Launch = struct {
    argv: []const []const u8,
    flags: []const []const u8,
    drive: Drive,
    /// Processes outside the launched tree that belong to the engine.
    names: []const []const u8 = &.{},
    /// The engine's own app, outside the launched tree (Safari: launchd
    /// starts it for safaridriver): the runner refuses the launch while one
    /// runs - started before the launch, its processes would be outside the
    /// set - and ends the one the launch started, by exact pid, when the
    /// launch ends. safaridriver leaves it running after Delete Session
    /// (Safari 27.2; perf round 0, 2026-11-06).
    app_names: []const []const u8 = &.{},
    /// Environment additions.
    env: []const [2][]const u8 = &.{},
    /// Its stdin a pipe the runner holds open: the retired console (`repl`)
    /// reads its input there and exits when it closes (as on Ctrl+D), so the
    /// page stays live until the launch ends. Every other engine's stdin,
    /// `crane`'s too, is /dev/null.
    stdin_pipe: bool = false,
    /// The directory it runs in, when not the runner's: a Crane build's own
    /// (its binary's). The binary restores the snapshot built into it
    /// (GitHub #211; one from before read the file beside its executable)
    /// and searches nowhere else (src/browser/process.zig, GitHub #105); it
    /// runs in its own build's directory all the same, so nothing it reads by
    /// a relative path is another build's.
    cwd: ?[]const u8 = null,
};

/// What a page asks of its engine's launch beyond the page itself.
pub const LaunchOptions = struct {
    /// A retained page (suite kind `retained`, docs/performance.md "Memory
    /// per element"): its readings come after a full collection where the
    /// page can ask for one, and beside the JS heap where the engine tells
    /// a page. Chrome has launch switches for them (`chrome_collect_flags`),
    /// and a Crane build has the TestUtils Standard's TestUtils.gc() - since
    /// GitHub #601 only when launched with `crane_collect_flag`, which its
    /// pin says it takes (`Pin.test_utils_switch`); a console from before
    /// has it in every page. Firefox, Safari and Lightpanda have no switch
    /// that gives a page either.
    collect: bool = false,
    /// The pressure pass of a lane's cost pair (`perf_bench run --pressure`;
    /// [ruling perf-2] and [ruling mempress1-3], 2026-11-30): a Crane build
    /// serves CDP, `--remote-debugging-port=<port>` beside the page's URL -
    /// the headless browser a CDP client drives - so that after each
    /// workload's collection the runner can send it the critical
    /// memory-pressure notice over CDP (Memory.simulatePressureNotification,
    /// runner.zig `PressureLink`); `crane`'s MCP listener stays off. The page
    /// is still the one on the command line (the first window opens on it:
    /// tools/browser_cli.zig openFirstWindow), and nothing reads input, so
    /// there is no stdin to hold: the runner ends it as it ends a browser,
    /// SIGTERM to its group. Crane's engines only; no other engine's launch
    /// changes.
    remote_debugging: bool = false,
    /// An `mcp` page (suite.zig `Page.mcp`, GitHub #557): a Crane build's
    /// MCP listener on this port, `--mcp-port=<port>` in place of `off`,
    /// which the runner calls tools on (runner.zig `McpLink`). Its bearer
    /// token goes in the runner's environment for the launch, never on the
    /// command line. 0: off. The crane only (`mcpServes`).
    mcp_port: u16 = 0,
};

/// Whether `pin`'s engine serves the MCP an `mcp` page drives: a Crane
/// build's own binary, `crane` (GitHub #549) - not another engine, and not
/// the retired console, which a pin naming `repl` launches.
pub fn mcpServes(pin: Pin) bool {
    return pin.name.isCrane() and craneBinaryOf(pin.binary) == .crane;
}

/// Chrome's switches for a retained page: `gc()` on the global
/// (`--js-flags=--expose-gc`, a V8 flag), and performance.memory's figures
/// precise and fresh at each read (`--enable-precise-memory-info`; without
/// it Blink may round them into buckets and serve them from a cache,
/// third_party/blink/renderer/core/timing/memory_info.cc).
pub const chrome_collect_flags = [_][]const u8{ "--js-flags=--expose-gc", "--enable-precise-memory-info" };

/// A Crane build's switch for a collecting launch (GitHub #601): the
/// TestUtils Standard's TestUtils.gc(), which a page has only when its
/// Browser was launched with it - the counterpart of Chrome's
/// `--js-flags=--expose-gc` (`chrome_collect_flags`).
pub const crane_collect_flag = "--enable-test-utils";

/// Whether a Crane console's `--help` output lists `crane_collect_flag`:
/// a console built before GitHub #601 neither knows the switch nor needs
/// it (its pages have TestUtils whatever it is given).
pub fn usageListsTestUtilsSwitch(usage: []const u8) bool {
    var lines = std.mem.splitScalar(u8, usage, '\n');
    while (lines.next()) |line| {
        // An option's line: the switch first, then spaces or its end.
        const option = std.mem.trimStart(u8, line, " ");
        if (!std.mem.startsWith(u8, option, crane_collect_flag)) continue;
        const rest = option[crane_collect_flag.len..];
        if (rest.len == 0 or rest[0] == ' ') return true;
    }
    return false;
}

pub fn launch(arena: Allocator, pin: Pin, url: []const u8, profile: []const u8, port: u16) Allocator.Error!Launch {
    return launchWith(arena, pin, url, profile, port, .{});
}

pub fn launchWith(arena: Allocator, pin: Pin, url: []const u8, profile: []const u8, port: u16, options: LaunchOptions) Allocator.Error!Launch {
    var argv: std.ArrayList([]const u8) = .empty;
    var flags: std.ArrayList([]const u8) = .empty;
    switch (pin.name) {
        .crane, .crane_fast, .crane_base, .crane_control => {
            const program = craneBinaryOf(pin.binary);
            try argv.append(arena, pin.binary);
            try argv.append(arena, url);
            const port_flag = try std.fmt.allocPrint(arena, "--remote-debugging-port={d}", .{port});
            switch (program) {
                // The pressure pass turns its CDP port on in place of `off`;
                // an `mcp` page, MCP's.
                .crane => {
                    for (crane_flags) |f| {
                        const debugging = options.remote_debugging and std.mem.eql(u8, f, "--remote-debugging-port=off");
                        const mcp = options.mcp_port != 0 and std.mem.eql(u8, f, "--mcp-port=off");
                        if (mcp) {
                            try argv.append(arena, try std.fmt.allocPrint(arena, "--mcp-port={d}", .{options.mcp_port}));
                            try flags.append(arena, "--mcp-port=<port>");
                            continue;
                        }
                        try argv.append(arena, if (debugging) port_flag else f);
                        try flags.append(arena, if (debugging) "--remote-debugging-port=<port>" else f);
                    }
                    // A collecting launch: TestUtils.gc() for the page, where
                    // the console takes the switch (GitHub #601).
                    if (options.collect and pin.test_utils_switch) {
                        try argv.append(arena, crane_collect_flag);
                        try flags.append(arena, crane_collect_flag);
                    }
                },
                .repl => for (repl_flags) |f| {
                    try argv.append(arena, f);
                    try flags.append(arena, f);
                },
            }
            if (pin.args) |args| {
                var each = std.mem.tokenizeScalar(u8, args, ' ');
                while (each.next()) |f| {
                    try argv.append(arena, f);
                    try flags.append(arena, f);
                }
            }
            // The retired console took the port last, as it was timed.
            if (options.remote_debugging and program == .repl) {
                try argv.append(arena, port_flag);
                try flags.append(arena, "--remote-debugging-port=<port>");
            }
            // Only the retired console reads input: its stdin is held open in
            // the plain passes, so the page stays live until the launch ends.
            const stdin_pipe = program == .repl and !options.remote_debugging;
            return .{ .argv = argv.items, .flags = flags.items, .drive = .argv, .stdin_pipe = stdin_pipe, .cwd = std.fs.path.dirname(pin.binary) };
        },
        .chrome => {
            try argv.append(arena, pin.binary);
            for (chrome_flags) |f| {
                try argv.append(arena, f);
                try flags.append(arena, f);
            }
            if (options.collect) for (chrome_collect_flags) |f| {
                try argv.append(arena, f);
                try flags.append(arena, f);
            };
            for (chromeOsFlags(builtin.os.tag)) |f| {
                try argv.append(arena, f);
                try flags.append(arena, f);
            }
            try argv.append(arena, try std.fmt.allocPrint(arena, "--user-data-dir={s}", .{profile}));
            try flags.append(arena, "--user-data-dir=<profile>");
            try argv.append(arena, url);
            return .{ .argv = argv.items, .flags = flags.items, .drive = .argv };
        },
        .firefox => {
            try argv.append(arena, pin.binary);
            for (firefox_flags) |f| {
                try argv.append(arena, f);
                try flags.append(arena, f);
            }
            try argv.appendSlice(arena, &.{ "--profile", profile });
            try flags.appendSlice(arena, &.{ "--profile", "<profile>" });
            try argv.append(arena, url);
            return .{
                .argv = argv.items,
                .flags = flags.items,
                .drive = .argv,
                .env = &.{.{ "MOZ_CRASHREPORTER_DISABLE", "1" }},
            };
        },
        .lightpanda => {
            const port_text = try std.fmt.allocPrint(arena, "{d}", .{port});
            try argv.appendSlice(arena, &.{ pin.binary, "serve", "--host", "127.0.0.1", "--port", port_text });
            try flags.appendSlice(arena, &.{ "serve", "--host", "127.0.0.1", "--port", "<port>" });
            return .{
                .argv = argv.items,
                .flags = flags.items,
                .drive = .cdp,
                .env = &.{.{ "LIGHTPANDA_DISABLE_TELEMETRY", "true" }},
            };
        },
        .safari => {
            const port_text = try std.fmt.allocPrint(arena, "{d}", .{port});
            try argv.appendSlice(arena, &.{ pin.webdriver.?, "-p", port_text });
            try flags.appendSlice(arena, &.{ "safaridriver", "-p", "<port>" });
            return .{ .argv = argv.items, .flags = flags.items, .drive = .webdriver, .names = setNames(.safari), .app_names = appNames(.safari) };
        },
        .ladybird => {
            const port_text = try std.fmt.allocPrint(arena, "{d}", .{port});
            try argv.appendSlice(arena, &.{ pin.webdriver.?, "--headless", "--listen-address", "127.0.0.1", "--port", port_text, "--profile-path", profile });
            try flags.appendSlice(arena, &.{ "WebDriver", "--headless", "--listen-address", "127.0.0.1", "--port", "<port>", "--profile-path", "<profile>" });
            return .{ .argv = argv.items, .flags = flags.items, .drive = .webdriver };
        },
    }
}

const testing = std.testing;

/// Two lists of strings, equal string by string (expectEqualSlices compares
/// a slice of slices by pointer).
fn expectStrings(want: []const []const u8, got: []const []const u8) !void {
    try testing.expectEqual(want.len, got.len);
    for (want, got) |w, g| try testing.expectEqualStrings(w, g);
}

const crane_pin_text =
    \\# written by the window script
    \\name=crane
    \\version=e7101e588f1
    \\build=release: ReleaseSafe everywhere, C .trap, libc malloc
    \\commit=e7101e588f1
    \\optimize=root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap, libc malloc
    \\target_cpu=apple_m1
    \\v8=13.1.203 static
    \\binary=/x/crane
    \\sha256=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
;

test "a pin file: keys, comments, and Crane's build identity" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const pin = try parsePin(a, crane_pin_text);
    try testing.expectEqual(Name.crane, pin.name);
    try testing.expectEqualStrings("13.1.203 static", pin.v8.?);
    try testing.expectEqualStrings("/x/crane", pin.binary);
    // Crane without its V8 is not a pin: the release build names its parts.
    const no_v8 = try std.mem.replaceOwned(u8, a, crane_pin_text, "v8=13.1.203 static\n", "");
    try testing.expectError(error.PinMissingBuildIdentity, parsePin(a, no_v8));
    try testing.expectError(error.PinUnknownEngine, parsePin(a, "name=netscape\n"));
    try testing.expectError(error.PinMissingKey, parsePin(a, "name=chrome\nversion=1\n"));
    const bad_sha = try std.mem.replaceOwned(u8, a, crane_pin_text, "sha256=0123", "sha256=XYZ");
    try testing.expectError(error.PinBadSha256, parsePin(a, bad_sha));
    try testing.expectError(error.PinMissingWebDriver, parsePin(a, "name=safari\nversion=26.1\nbuild=x\nbinary=/Applications/Safari.app\nsha256=" ++ "abababababababababababababababababababababababababababababababab" ++ "\n"));
}

test "a Crane pin's args: its console's flags after the suite's; another engine's is refused; a shared window runs them from a copy of the console (lane conc1 B6a-1)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const with_args = try std.mem.concat(a, u8, &.{ crane_pin_text, "\nargs=--renderer-process-limit=2  --foo\n" });
    const pin = try parsePin(a, with_args);
    try testing.expectEqualStrings("--renderer-process-limit=2  --foo", pin.args.?);
    // None: no args.
    try testing.expect((try parsePin(a, crane_pin_text)).args == null);
    // Only a Crane console takes them.
    try testing.expectError(error.PinArgsNotCrane, parsePin(a, "name=chrome\nversion=1\nbuild=b\nbinary=/c\nargs=--x\nsha256=" ++ "abababababababababababababababababababababababababababababababab" ++ "\n"));
    const url = "http://127.0.0.1:8000/workloads/timers.html?perf=t";
    const run = try launch(a, pin, url, "/p", 0);
    try expectStrings(&.{ "/x/crane", url, "--proxy=direct", "--remote-debugging-port=off", "--mcp-port=off", "--renderer-process-limit=2", "--foo" }, run.argv);
    try expectStrings(&.{ "--proxy=direct", "--remote-debugging-port=off", "--mcp-port=off", "--renderer-process-limit=2", "--foo" }, run.flags);
    // A shared window runs the tip's console plainly and, from a byte copy
    // of it, with args; one binary twice is one engine twice whatever its
    // args - a record names its pin by its binary (runner.pinOf).
    var base = pin;
    base.name = .crane_base;
    base.binary = "/b/crane";
    base.commit = "9b0f1b1f382";
    base.args = null;
    var plain = pin;
    plain.args = null;
    try testing.expectError(error.PinDuplicateEngine, checkPinSet(&.{ base, plain, pin }, .{ .shared = true }));
    var copy = pin;
    copy.binary = "/x-profile/crane";
    try checkPinSet(&.{ base, plain, copy }, .{ .shared = true });
}

test "Crane ReleaseFast's pin: Crane's build identity, in its own mode" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const safe_modes = "optimize=root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap, libc malloc";
    const fast_modes = "optimize=root ReleaseFast, Crane modules ReleaseFast, C libraries ReleaseFast, sanitize_c off, libc malloc";
    const named_fast = try std.mem.replaceOwned(u8, a, crane_pin_text, "name=crane\n", "name=crane_fast\n");
    const fast_text = try std.mem.replaceOwned(u8, a, named_fast, safe_modes, fast_modes);
    const pin = try parsePin(a, fast_text);
    try testing.expectEqual(Name.crane_fast, pin.name);
    try testing.expectEqualStrings(fast_modes["optimize=".len..], pin.optimize.?);
    // Its build identity is required as Crane's is.
    const no_v8 = try std.mem.replaceOwned(u8, a, fast_text, "v8=13.1.203 static\n", "");
    try testing.expectError(error.PinMissingBuildIdentity, parsePin(a, no_v8));
    // A pin whose modes are not its engine's is refused: the ReleaseSafe
    // build under Crane ReleaseFast's name, the ReleaseFast build under
    // Crane's, or the correctness runner under either.
    try testing.expectError(error.PinWrongBuild, parsePin(a, named_fast));
    try testing.expectError(error.PinWrongBuild, parsePin(a, try std.mem.replaceOwned(u8, a, crane_pin_text, safe_modes, fast_modes)));
    try testing.expectError(error.PinWrongBuild, parsePin(a, try std.mem.replaceOwned(u8, a, crane_pin_text, safe_modes, "optimize=root ReleaseSafe, Crane modules Debug, C libraries ReleaseSafe, sanitize_c full")));
}

test "Crane ReleaseFast launches as Crane does: the browser's own binary, no listener, no stdin" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const url = "http://127.0.0.1:8000/workloads/dom.html?perf=t";
    const fast = try launch(a, .{ .name = .crane_fast, .version = "v", .build = "b", .binary = "/f/crane", .sha256 = sha, .commit = "c", .optimize = "o", .v8 = "v8" }, url, "/p", 0);
    try expectStrings(&.{ "/f/crane", url, "--proxy=direct", "--remote-debugging-port=off", "--mcp-port=off" }, fast.argv);
    try expectStrings(&crane_flags, fast.flags);
    try testing.expectEqual(Drive.argv, fast.drive);
    try testing.expectEqual(Drive.argv, driveOf(.crane_fast));
    // It reads no input: the runner ends it with SIGTERM to its group.
    try testing.expect(!fast.stdin_pipe);
    const crane = try launch(a, .{ .name = .crane, .version = "v", .build = "b", .binary = "/b/crane", .sha256 = sha, .commit = "c", .optimize = "o", .v8 = "v8" }, url, "/p", 0);
    try testing.expect(!crane.stdin_pipe);
    // The browsers' stdin is not the page's: nothing to hold open.
    const chrome = try launch(a, .{ .name = .chrome, .version = "157", .build = "b", .binary = "/c/chrome", .sha256 = sha }, url, "/p/1", 0);
    try testing.expect(!chrome.stdin_pipe);
}

test "each Crane build runs in its own directory, so it restores its own snapshot" {
    // A Crane build restores only the snapshot built into it (GitHub #211;
    // src/browser/process.zig searches no working directory
    // since GitHub #105). Before that it fell back to zig-out/bin/ from its
    // working directory: started from the runner's directory, that was
    // whatever snapshot the directory's last build left (docs/lessons/
    // testing-a-runner-finds-its-snapshot-from-its-working-directory.md).
    // Each frozen build keeps its snapshot beside its binary, and runs there.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const url = "http://127.0.0.1:8000/x.html";
    const safe = try launch(a, .{ .name = .crane, .version = "v", .build = "b", .binary = "/bins/crane-abc/crane", .sha256 = sha, .commit = "c", .optimize = "o", .v8 = "v8" }, url, "/p", 0);
    try testing.expectEqualStrings("/bins/crane-abc", safe.cwd.?);
    const fast = try launch(a, .{ .name = .crane_fast, .version = "v", .build = "b", .binary = "/bins/crane-fast-abc/crane", .sha256 = sha, .commit = "c", .optimize = "o", .v8 = "v8" }, url, "/p", 0);
    try testing.expectEqualStrings("/bins/crane-fast-abc", fast.cwd.?);
    // The flags the journal records are unchanged by it.
    try expectStrings(&crane_flags, fast.flags);
    // A browser keeps the runner's directory.
    const chrome = try launch(a, .{ .name = .chrome, .version = "157", .build = "b", .binary = "/c/chrome", .sha256 = sha }, url, "/p/1", 0);
    try testing.expectEqual(@as(?[]const u8, null), chrome.cwd);
}

test "each engine's command line, and the flags the journal records" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const url = "http://127.0.0.1:8000/workloads/dom.html?perf=t";

    const crane = try launch(a, .{ .name = .crane, .version = "v", .build = "b", .binary = "/b/crane", .sha256 = sha, .commit = "c", .optimize = "o", .v8 = "v8" }, url, "/p", 0);
    try testing.expectEqualStrings("/b/crane", crane.argv[0]);
    try testing.expectEqualStrings(url, crane.argv[1]);
    try expectStrings(&crane_flags, crane.flags);

    const chrome = try launch(a, .{ .name = .chrome, .version = "157", .build = "b", .binary = "/c/chrome", .sha256 = sha }, url, "/p/1", 0);
    try testing.expectEqualStrings("--headless=new", chrome.argv[1]);
    try testing.expectEqualStrings("--user-data-dir=/p/1", chrome.argv[chrome.argv.len - 2]);
    try testing.expectEqualStrings(url, chrome.argv[chrome.argv.len - 1]);
    try testing.expectEqualStrings("--user-data-dir=<profile>", chrome.flags[chrome.flags.len - 1]);

    try expectStrings(chromeOsFlags(builtin.os.tag), chrome.argv[1 + chrome_flags.len ..][0..chromeOsFlags(builtin.os.tag).len]);

    const firefox = try launch(a, .{ .name = .firefox, .version = "146", .build = "b", .binary = "/f/firefox", .sha256 = sha }, url, "/p/2", 0);
    try expectStrings(&.{ "/f/firefox", "--headless", "--no-remote", "--profile", "/p/2", url }, firefox.argv);
    try testing.expectEqualStrings("MOZ_CRASHREPORTER_DISABLE", firefox.env[0][0]);

    const lp = try launch(a, .{ .name = .lightpanda, .version = "n", .build = "b", .binary = "/l/lightpanda", .sha256 = sha }, url, "/p", 9333);
    try expectStrings(&.{ "/l/lightpanda", "serve", "--host", "127.0.0.1", "--port", "9333" }, lp.argv);
    try testing.expectEqual(Drive.cdp, lp.drive);

    const safari = try launch(a, .{ .name = .safari, .version = "26", .build = "b", .binary = "/Applications/Safari.app/Contents/MacOS/Safari", .sha256 = sha, .webdriver = "/usr/bin/safaridriver" }, url, "/p", 4444);
    try expectStrings(&.{ "/usr/bin/safaridriver", "-p", "4444" }, safari.argv);
    try testing.expectEqual(@as(usize, 4), safari.names.len);
    try testing.expectEqual(Drive.webdriver, safari.drive);
}

test "a retained page: Chrome's page may ask for a collection and read its JS heap; nothing else changes" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const url = "http://127.0.0.1:8000/memory/elements-detached-div.html?perf=t";
    const chrome_pin: Pin = .{ .name = .chrome, .version = "157", .build = "b", .binary = "/c/chrome", .sha256 = sha };
    const plain = try launch(a, chrome_pin, url, "/p/1", 0);
    const collecting = try launchWith(a, chrome_pin, url, "/p/1", 0, .{ .collect = true });
    // The two switches, after the quiet-profile flags, before the profile
    // and the URL; recorded in the row's flags.
    try testing.expectEqual(plain.argv.len + 2, collecting.argv.len);
    try expectStrings(plain.argv[0 .. chrome_flags.len + 1], collecting.argv[0 .. chrome_flags.len + 1]);
    try expectStrings(&chrome_collect_flags, collecting.argv[chrome_flags.len + 1 .. chrome_flags.len + 3]);
    try expectStrings(plain.argv[chrome_flags.len + 1 ..], collecting.argv[chrome_flags.len + 3 ..]);
    try expectStrings(&chrome_collect_flags, collecting.flags[chrome_flags.len .. chrome_flags.len + 2]);
    // Every page that is not a retained one launches Chrome as before.
    for (plain.flags) |f| try testing.expect(!std.mem.startsWith(u8, f, "--js-flags") and !std.mem.eql(u8, f, "--enable-precise-memory-info"));
    // The other engines have no such switch: their launch is the same.
    inline for (.{
        Pin{ .name = .crane, .version = "v", .build = "b", .binary = "/b/crane", .sha256 = sha, .commit = "c", .optimize = "o", .v8 = "v8" },
        Pin{ .name = .firefox, .version = "159", .build = "b", .binary = "/f/firefox", .sha256 = sha },
        Pin{ .name = .lightpanda, .version = "n", .build = "b", .binary = "/l/lightpanda", .sha256 = sha },
        Pin{ .name = .safari, .version = "27.2", .build = "b", .binary = "/s", .sha256 = sha, .webdriver = "/usr/bin/safaridriver" },
        Pin{ .name = .ladybird, .version = "2026.47.8", .build = "b", .binary = "/lb/Ladybird", .sha256 = sha, .webdriver = "/lb/WebDriver" },
    }) |pin| {
        const x = try launch(a, pin, url, "/p/2", 9333);
        const y = try launchWith(a, pin, url, "/p/2", 9333, .{ .collect = true });
        try expectStrings(x.argv, y.argv);
        try expectStrings(x.flags, y.flags);
    }
}

test "a collecting launch of a Crane build that takes --enable-test-utils turns TestUtils on, as Chrome's takes --js-flags=--expose-gc; a console from before the switch is launched as it was timed" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const url = "http://127.0.0.1:8000/memory/elements-detached-div.html?perf=t";
    var pin: Pin = .{ .name = .crane, .version = "v", .build = "b", .binary = "/b/crane", .sha256 = sha, .commit = "c", .optimize = "o", .v8 = "v8", .args = "--renderer-process-limit=2", .test_utils_switch = true };
    // A timed page: the release configuration, no switch.
    const plain = try launch(a, pin, url, "/p", 0);
    try expectStrings(&.{ "/b/crane", url, "--proxy=direct", "--remote-debugging-port=off", "--mcp-port=off", "--renderer-process-limit=2" }, plain.argv);
    // A retained page or a collected pass: the switch after the suite's
    // flags and before the pin's, recorded in the row's flags.
    const collecting = try launchWith(a, pin, url, "/p", 0, .{ .collect = true });
    try expectStrings(&.{ "/b/crane", url, "--proxy=direct", "--remote-debugging-port=off", "--mcp-port=off", "--enable-test-utils", "--renderer-process-limit=2" }, collecting.argv);
    try expectStrings(&.{ "--proxy=direct", "--remote-debugging-port=off", "--mcp-port=off", "--enable-test-utils", "--renderer-process-limit=2" }, collecting.flags);
    // With the pressure pass's CDP port too.
    const pressure = try launchWith(a, pin, url, "/p", 9333, .{ .collect = true, .remote_debugging = true });
    try expectStrings(&.{ "/b/crane", url, "--proxy=direct", "--remote-debugging-port=9333", "--mcp-port=off", "--enable-test-utils", "--renderer-process-limit=2" }, pressure.argv);
    // A console from before the switch: launched as it was timed.
    pin.test_utils_switch = false;
    const old = try launchWith(a, pin, url, "/p", 0, .{ .collect = true });
    try expectStrings(plain.argv, old.argv);
    // The retired console never takes it.
    const repl: Pin = .{ .name = .crane_base, .version = "v", .build = "b", .binary = "/old/repl", .sha256 = sha, .commit = "c", .optimize = "o", .v8 = "v8", .test_utils_switch = true };
    for ((try launchWith(a, repl, url, "/p", 0, .{ .collect = true })).argv) |arg| try testing.expect(!std.mem.eql(u8, arg, crane_collect_flag));
}

test "a console's --help says whether it takes --enable-test-utils" {
    try testing.expect(usageListsTestUtilsSwitch("Browser & network options:\n  --enable-test-utils              Expose TestUtils\n"));
    try testing.expect(!usageListsTestUtilsSwitch("Browser & network options:\n  --disable-back-forward-cache     Keep no page\n"));
    try testing.expect(!usageListsTestUtilsSwitch(""));
}

test "an mcp page: a Crane build's MCP listener on the port given, the journal recording the mode; only the crane serves one" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const url = "http://127.0.0.1:8000/workloads/dump.html?perf=t";
    inline for (.{ Name.crane, Name.crane_base, Name.crane_fast, Name.crane_control }) |name| {
        const pin: Pin = .{ .name = name, .version = "v", .build = "b", .binary = "/bins/tip/crane", .sha256 = sha, .commit = "c", .optimize = "o", .v8 = "v8" };
        try testing.expect(mcpServes(pin));
        const l = try launchWith(a, pin, url, "/p", 0, .{ .mcp_port = 9444 });
        try expectStrings(&.{ "/bins/tip/crane", url, "--proxy=direct", "--remote-debugging-port=off", "--mcp-port=9444" }, l.argv);
        try expectStrings(&.{ "--proxy=direct", "--remote-debugging-port=off", "--mcp-port=<port>" }, l.flags);
        // The token is the runner's to hand over in the environment: nothing
        // of it on the command line or in the launch's own environment.
        try testing.expectEqual(@as(usize, 0), l.env.len);
        // Beside the pressure pass's CDP port.
        const both = try launchWith(a, pin, url, "/p", 9333, .{ .mcp_port = 9444, .remote_debugging = true });
        try expectStrings(&.{ "/bins/tip/crane", url, "--proxy=direct", "--remote-debugging-port=9333", "--mcp-port=9444" }, both.argv);
    }
    // The retired console and every other engine serve none.
    try testing.expect(!mcpServes(.{ .name = .crane_base, .version = "v", .build = "b", .binary = "/bins/old/repl", .sha256 = sha, .commit = "c", .optimize = "o", .v8 = "v8" }));
    try testing.expect(!mcpServes(.{ .name = .chrome, .version = "157", .build = "b", .binary = "/c/chrome", .sha256 = sha }));
    try testing.expect(!mcpServes(.{ .name = .lightpanda, .version = "n", .build = "b", .binary = "/l/lightpanda", .sha256 = sha }));
}

test "a Crane build in a collected pass: its CDP port on the port given, MCP still off, no stdin to hold, every other engine as it was" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const url = "http://127.0.0.1:8000/workloads/timers.html?perf=t&collect=1";
    inline for (.{ Name.crane, Name.crane_base, Name.crane_fast, Name.crane_control }) |name| {
        const pin: Pin = .{ .name = name, .version = "v", .build = "b", .binary = "/bins/tip/crane", .sha256 = sha, .commit = "c", .optimize = "o", .v8 = "v8" };
        const l = try launchWith(a, pin, url, "/p", 9333, .{ .collect = true, .remote_debugging = true });
        // The page on the command line, as always, and the debugging port:
        // Puppeteer's launch of a headless browser (tools/crane.zig
        // serveDaemon); MCP's listener stays off.
        try expectStrings(&.{ "/bins/tip/crane", url, "--proxy=direct", "--remote-debugging-port=9333", "--mcp-port=off" }, l.argv);
        // The journal records the mode, not the port of one launch.
        try expectStrings(&.{ "--proxy=direct", "--remote-debugging-port=<port>", "--mcp-port=off" }, l.flags);
        // It reads no input: nothing to hold open, and the runner ends it
        // with SIGTERM to its group.
        try testing.expect(!l.stdin_pipe);
        try testing.expectEqual(Drive.argv, l.drive);
        try testing.expectEqualStrings("/bins/tip", l.cwd.?);
        // Without it, no listener at all.
        const plain = try launchWith(a, pin, url, "/p", 0, .{ .collect = true });
        try expectStrings(&.{ "/bins/tip/crane", url, "--proxy=direct", "--remote-debugging-port=off", "--mcp-port=off" }, plain.argv);
        try testing.expect(!plain.stdin_pipe);
    }
    // No other engine has the mode in this runner: their launch is the same.
    inline for (.{
        Pin{ .name = .chrome, .version = "157", .build = "b", .binary = "/c/chrome", .sha256 = sha },
        Pin{ .name = .firefox, .version = "159", .build = "b", .binary = "/f/firefox", .sha256 = sha },
        Pin{ .name = .lightpanda, .version = "n", .build = "b", .binary = "/l/lightpanda", .sha256 = sha },
    }) |pin| {
        const x = try launchWith(a, pin, url, "/p/2", 9333, .{ .collect = true });
        const y = try launchWith(a, pin, url, "/p/2", 9333, .{ .collect = true, .remote_debugging = true });
        try expectStrings(x.argv, y.argv);
        try expectStrings(x.flags, y.flags);
    }
}

test "a pin whose binary is named repl keeps the retired console's command line: its stdin held open, its own flags, the CDP port appended in a collected pass ([ruling norepl1-1] Q4)" {
    // GitHub #549 retired the console; the performance suite times `crane`.
    // An earlier round's console - a drift control, the day before's console
    // in the first round after the change, an instrument step's base - is
    // launched as it was timed, so its rows compare with that round's.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const url = "http://127.0.0.1:8000/workloads/dom.html?perf=t";
    try testing.expectEqual(CraneBinary.repl, craneBinaryOf("/bins/main-9b0f1b1f382/repl"));
    try testing.expectEqual(CraneBinary.crane, craneBinaryOf("/bins/main-9b0f1b1f382/crane"));
    // A channel's binary is crane's too (tools/crane_channel.zig binaryName).
    try testing.expectEqual(CraneBinary.crane, craneBinaryOf("/bins/nightly/crane-nightly"));
    // Only the file's name says: a directory named repl is no console.
    try testing.expectEqual(CraneBinary.crane, craneBinaryOf("/w/repl/crane"));
    inline for (.{ Name.crane, Name.crane_base, Name.crane_fast, Name.crane_control }) |name| {
        const pin: Pin = .{ .name = name, .version = "v", .build = "b", .binary = "/bins/old/repl", .sha256 = sha, .commit = "c", .optimize = "o", .v8 = "v8", .args = "--renderer-process-limit=2" };
        const l = try launch(a, pin, url, "/p", 0);
        try expectStrings(&.{ "/bins/old/repl", url, "--proxy=direct", "--timeout=900000", "--renderer-process-limit=2" }, l.argv);
        try expectStrings(&.{ "--proxy=direct", "--timeout=900000", "--renderer-process-limit=2" }, l.flags);
        try testing.expect(l.stdin_pipe);
        try testing.expectEqualStrings("/bins/old", l.cwd.?);
        const p = try launchWith(a, pin, url, "/p", 9333, .{ .collect = true, .remote_debugging = true });
        try expectStrings(&.{ "/bins/old/repl", url, "--proxy=direct", "--timeout=900000", "--renderer-process-limit=2", "--remote-debugging-port=9333" }, p.argv);
        try expectStrings(&.{ "--proxy=direct", "--timeout=900000", "--renderer-process-limit=2", "--remote-debugging-port=<port>" }, p.flags);
        try testing.expect(!p.stdin_pipe);
    }
    try expectStrings(&.{ "--proxy=direct", "--timeout=900000" }, &repl_flags);
}

test "Safari's app is its launch's own: none running before it, and ended after it" {
    // safaridriver starts Safari (--automation) for a session and, on
    // Safari 27.2, leaves it running after Delete Session: the next launch
    // reused it, and its app, Networking and GPU processes - started before
    // that launch - were not counted (perf round 0, 2026-11-06). Safari's
    // app is named so that the runner refuses a launch while one runs and
    // ends the one its launch started, by exact pid.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const url = "http://127.0.0.1:8000/x.html";
    const safari = try launch(a, .{ .name = .safari, .version = "27.2", .build = "b", .binary = "/Applications/Safari.app/Contents/MacOS/Safari", .sha256 = sha, .webdriver = "/usr/bin/safaridriver" }, url, "/p", 4444);
    try expectStrings(&.{"Safari"}, safari.app_names);
    // The app is one of the set's names: counted while the launch runs.
    try testing.expect(for (safari.names) |n| {
        if (std.mem.eql(u8, n, "Safari")) break true;
    } else false);
    // Every other engine's processes are its launched tree.
    const chrome = try launch(a, .{ .name = .chrome, .version = "157", .build = "b", .binary = "/c/chrome", .sha256 = sha }, url, "/p/1", 0);
    try testing.expectEqual(@as(usize, 0), chrome.app_names.len);
    const crane = try launch(a, .{ .name = .crane, .version = "v", .build = "b", .binary = "/b/crane", .sha256 = sha, .commit = "c", .optimize = "o", .v8 = "v8" }, url, "/p", 0);
    try testing.expectEqual(@as(usize, 0), crane.app_names.len);
}

test "a file's SHA-256" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "f", .data = "abc" });
    const path = try tmp.dir.realPathFileAlloc(testing.io, "f", testing.allocator);
    defer testing.allocator.free(path);
    var hex: [64]u8 = undefined;
    try sha256File(testing.io, path, &hex);
    try testing.expectEqualStrings("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", &hex);
}

test "a Crane base pin: the ReleaseSafe build's modes, launched as its own binary from its own directory" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const base_text = try std.mem.replaceOwned(u8, a, crane_pin_text, "name=crane\n", "name=crane_base\n");
    const pin = try parsePin(a, base_text);
    try testing.expectEqual(Name.crane_base, pin.name);
    // A ReleaseFast build is no base under the ReleaseSafe build's name.
    const fast_modes = try std.mem.replaceOwned(u8, a, base_text, craneModes(.crane), craneModes(.crane_fast));
    try testing.expectError(error.PinWrongBuild, parsePin(a, fast_modes));
    const sha = "abababababababababababababababababababababababababababababababab";
    const url = "http://127.0.0.1:8000/p.html";
    const base = try launch(a, .{ .name = .crane_base, .version = "v", .build = "b", .binary = "/bins/crane-9b0f1b1f382/crane", .sha256 = sha, .commit = "9b0f1b1f382", .optimize = "o", .v8 = "v8" }, url, "/p", 0);
    try testing.expect(!base.stdin_pipe);
    try testing.expectEqualStrings("/bins/crane-9b0f1b1f382", base.cwd.?);
    try testing.expectEqual(Drive.argv, driveOf(.crane_base));
    try expectStrings(&crane_flags, base.flags);
}

test "a pin set: one pin per engine, and no two Crane pins of one commit" {
    const sha = "abababababababababababababababababababababababababababababababab";
    const tip: Pin = .{ .name = .crane, .version = "d0d8be54612", .build = "b", .binary = "/t/crane", .sha256 = sha, .commit = "d0d8be54612", .optimize = "o", .v8 = "v8", .target_cpu = "apple_m1" };
    const base: Pin = .{ .name = .crane_base, .version = "9b0f1b1f382", .build = "b", .binary = "/b/crane", .sha256 = sha, .commit = "9b0f1b1f382", .optimize = "o", .v8 = "v8", .target_cpu = "apple_m1" };
    const chrome: Pin = .{ .name = .chrome, .version = "157", .build = "b", .binary = "/c", .sha256 = sha };
    try checkPinSet(&.{ tip, base, chrome }, .{});
    try testing.expectError(error.PinDuplicateEngine, checkPinSet(&.{ tip, base, tip }, .{}));
    // The base and the tip built from one commit compare nothing.
    var same = base;
    same.commit = tip.commit;
    try testing.expectError(error.PinsSameCommit, checkPinSet(&.{ tip, same }, .{}));
    // ReleaseFast beside ReleaseSafe of one commit is the round-0 pair, and allowed.
    var fast = tip;
    fast.name = .crane_fast;
    try checkPinSet(&.{ tip, fast }, .{});
    // A base needs a tip to be the base of.
    try testing.expectError(error.PinBaseWithoutTip, checkPinSet(&.{base}, .{}));
    // --same-commit: the base-vs-base pair, the tip and the base of one
    // commit; two commits are no such pair, and every other rule holds.
    try checkPinSet(&.{ tip, same }, .{ .same_commit = true });
    try testing.expectError(error.PinsTwoCommits, checkPinSet(&.{ tip, base }, .{ .same_commit = true }));
    try testing.expectError(error.PinBaseWithoutTip, checkPinSet(&.{same}, .{ .same_commit = true }));
    var other_cpu = same;
    other_cpu.target_cpu = "native";
    try testing.expectError(error.PinWrongTarget, checkPinSet(&.{ tip, other_cpu }, .{ .same_commit = true }));
}

test "a shared pin set: one base and several tips, each its own binary, each held to the pair's rules against the base ([ruling tools3-1])" {
    const sha = "abababababababababababababababababababababababababababababababab";
    const base: Pin = .{ .name = .crane_base, .version = "9b0f1b1f382", .build = "b", .binary = "/b/crane", .sha256 = sha, .commit = "9b0f1b1f382", .optimize = "o", .v8 = "v8", .target_cpu = "apple_m1" };
    const tip1: Pin = .{ .name = .crane, .version = "d0d8be54612", .build = "b", .binary = "/lane1-bins/tip/crane", .sha256 = sha, .commit = "d0d8be54612", .optimize = "o", .v8 = "v8", .target_cpu = "apple_m1" };
    var tip2 = tip1;
    tip2.binary = "/lane2-bins/tip/crane";
    tip2.commit = "a5a5a5a5a5a";
    tip2.version = "a5a5a5a5a5a";
    // Without --shared, two tips are two pins for one engine.
    try testing.expectError(error.PinDuplicateEngine, checkPinSet(&.{ base, tip1, tip2 }, .{}));
    try checkPinSet(&.{ base, tip1, tip2 }, .{ .shared = true });
    // Two tips of one binary are one console twice.
    var twin = tip2;
    twin.binary = tip1.binary;
    try testing.expectError(error.PinDuplicateEngine, checkPinSet(&.{ base, tip1, twin }, .{ .shared = true }));
    // Only tips repeat: two bases are still two pins for one engine.
    var base2 = base;
    base2.binary = "/b2/crane";
    try testing.expectError(error.PinDuplicateEngine, checkPinSet(&.{ base, base2, tip1 }, .{ .shared = true }));
    // Each tip against the base, as a pair: one of the base's commit
    // compares nothing; another CPU target is another layout.
    var stale = tip2;
    stale.commit = base.commit;
    try testing.expectError(error.PinsSameCommit, checkPinSet(&.{ base, tip1, stale }, .{ .shared = true }));
    var other_cpu = tip2;
    other_cpu.target_cpu = "apple_m4";
    try testing.expectError(error.PinWrongTarget, checkPinSet(&.{ base, tip1, other_cpu }, .{ .shared = true }));
    // The proof window: three copies of one console, base-vs-base-vs-base.
    var copy1 = base;
    copy1.name = .crane;
    copy1.binary = "/copy1/crane";
    var copy2 = copy1;
    copy2.binary = "/copy2/crane";
    try checkPinSet(&.{ base, copy1, copy2 }, .{ .shared = true, .same_commit = true });
    try testing.expectError(error.PinsTwoCommits, checkPinSet(&.{ base, copy1, tip1 }, .{ .shared = true, .same_commit = true }));
}

test "a pin's label: its engine's name, and an ordinal where a shared set repeats the name" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const base: Pin = .{ .name = .crane_base, .version = "b", .build = "b", .binary = "/b/crane", .sha256 = sha };
    const tip: Pin = .{ .name = .crane, .version = "t", .build = "b", .binary = "/t1/crane", .sha256 = sha };
    var tip2 = tip;
    tip2.binary = "/t2/crane";
    const pair = [_]Pin{ tip, base };
    // A pair's labels are its engines' names, as its logs have always been.
    try testing.expectEqualStrings("crane", try pinLabel(a, &pair, 0));
    try testing.expectEqualStrings("crane_base", try pinLabel(a, &pair, 1));
    const shared = [_]Pin{ base, tip, tip2 };
    try testing.expectEqualStrings("crane_base", try pinLabel(a, &shared, 0));
    try testing.expectEqualStrings("crane-1", try pinLabel(a, &shared, 1));
    try testing.expectEqualStrings("crane-2", try pinLabel(a, &shared, 2));
}

test "a Crane pin names the CPU its build's code is for, as crane.modes records it" {
    // The user, 2026-11-06: published Crane numbers use one fixed CPU target
    // (-Dcpu=apple_m1). The build writes it into crane.modes (build_mode.zig
    // writeModesFile), the pin copies it, and every journal row carries it.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const pin = try parsePin(a, crane_pin_text);
    try testing.expectEqualStrings("apple_m1", pin.target_cpu.?);
    const untargeted = try std.mem.replaceOwned(u8, a, crane_pin_text, "target_cpu=apple_m1\n", "");
    // Without one, a tip, a ReleaseFast build or a base has no build identity:
    // two builds of one source are two layouts, and a build from another host
    // another CPU (docs/lessons/testing-a-frozen-console-is-one-builds-layout.md).
    try testing.expectError(error.PinMissingBuildIdentity, parsePin(a, untargeted));
    const fast = try std.mem.replaceOwned(u8, a, try std.mem.replaceOwned(u8, a, untargeted, "name=crane\n", "name=crane_fast\n"), craneModes(.crane), craneModes(.crane_fast));
    try testing.expectError(error.PinMissingBuildIdentity, parsePin(a, fast));
    try testing.expectEqualStrings("apple_m1", (try parsePin(a, try std.mem.concat(a, u8, &.{ fast, "\ntarget_cpu=apple_m1\n" }))).target_cpu.?);
    const base = try std.mem.replaceOwned(u8, a, untargeted, "name=crane\n", "name=crane_base\n");
    try testing.expectError(error.PinMissingBuildIdentity, parsePin(a, base));
}

test "a Crane control pin: an earlier round's binary, as that round pinned it" {
    // The drift control is the frozen binary an earlier round measured as
    // `crane`, run unchanged; round 0's was built before the target was
    // recorded, so its pin may name none. It is ReleaseSafe's build.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const control_text = try std.mem.replaceOwned(u8, a, try std.mem.replaceOwned(u8, a, crane_pin_text, "target_cpu=apple_m1\n", ""), "name=crane\n", "name=crane_control\n");
    const pin = try parsePin(a, control_text);
    try testing.expectEqual(Name.crane_control, pin.name);
    try testing.expectEqual(@as(?[]const u8, null), pin.target_cpu);
    try testing.expectEqualStrings("apple_m4 (native)", (try parsePin(a, try std.mem.concat(a, u8, &.{ control_text, "\ntarget_cpu=apple_m4 (native)\n" }))).target_cpu.?);
    try testing.expectError(error.PinWrongBuild, parsePin(a, try std.mem.replaceOwned(u8, a, control_text, craneModes(.crane), craneModes(.crane_fast))));
    // Launched as every Crane build is: its own binary, from its own directory.
    const sha = "abababababababababababababababababababababababababababababababab";
    const control = try launch(a, .{ .name = .crane_control, .version = "9b0f1b1f382", .build = "b", .binary = "/bins/crane-9b0f1b1f382/crane", .sha256 = sha, .commit = "9b0f1b1f382", .optimize = "o", .v8 = "v8" }, "http://127.0.0.1:8000/p.html", "/p", 0);
    try testing.expect(!control.stdin_pipe);
    try testing.expectEqualStrings("/bins/crane-9b0f1b1f382", control.cwd.?);
    try testing.expectEqual(Drive.argv, driveOf(.crane_control));
}

test "a pin set's Crane builds share one CPU target; the drift control keeps its own" {
    const sha = "abababababababababababababababababababababababababababababababab";
    const tip: Pin = .{ .name = .crane, .version = "1111111", .build = "b", .binary = "/t/crane", .sha256 = sha, .commit = "1111111", .optimize = "o", .v8 = "v8", .target_cpu = "apple_m1" };
    var fast = tip;
    fast.name = .crane_fast;
    const base: Pin = .{ .name = .crane_base, .version = "9b0f1b1f382", .build = "b", .binary = "/b/crane", .sha256 = sha, .commit = "9b0f1b1f382", .optimize = "o", .v8 = "v8", .target_cpu = "apple_m1" };
    try checkPinSet(&.{ tip, fast, base }, .{});
    // A base built for another CPU: the comparison would be the target's,
    // not the code's (lane perf2's getter-loop: a chat2-built tip against a
    // chat.local-built base).
    var native_base = base;
    native_base.target_cpu = "apple_m4 (native)";
    try testing.expectError(error.PinWrongTarget, checkPinSet(&.{ tip, native_base }, .{}));
    var other_fast = fast;
    other_fast.target_cpu = "apple_m1+sm4";
    try testing.expectError(error.PinWrongTarget, checkPinSet(&.{ tip, other_fast }, .{}));
    // The control is the earlier round's binary: whatever it was built for,
    // and of the base's commit too (round 0's source rebuilt for the fixed
    // target, beside the round-0 binary, is what isolates the target).
    const control: Pin = .{ .name = .crane_control, .version = "9b0f1b1f382", .build = "b", .binary = "/c/crane", .sha256 = sha, .commit = "9b0f1b1f382", .optimize = "o", .v8 = "v8" };
    try checkPinSet(&.{ tip, fast, base, control }, .{});
    var native_control = control;
    native_control.target_cpu = "apple_m4 (native)";
    try checkPinSet(&.{ tip, fast, base, native_control }, .{});
    // Still one pin per engine.
    try testing.expectError(error.PinDuplicateEngine, checkPinSet(&.{ tip, control, control }, .{}));
}

test "Chrome on Linux runs without its namespace sandbox, which an unprofiled copy cannot start there; on macOS as before" {
    try expectStrings(&.{"--no-sandbox"}, chromeOsFlags(.linux));
    try testing.expectEqual(@as(usize, 0), chromeOsFlags(.macos).len);
}

test "Ladybird's pin needs WebDriver and launches WebDriver headless with a fresh profile" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const pin_text =
        \\name=ladybird
        \\version=2026.47.8
        \\build=Ladybird Alpha (official macOS arm64 dmg, commit 0be55a57cc07)
        \\binary=/b/Ladybird.app/Contents/MacOS/Ladybird
        \\webdriver=/b/Ladybird.app/Contents/MacOS/WebDriver
        \\sha256=abababababababababababababababababababababababababababababababab
    ;
    const pin = try parsePin(a, pin_text);
    try testing.expectEqualStrings("2026.47.8", pin.version);
    try testing.expectEqualStrings("/b/Ladybird.app/Contents/MacOS/WebDriver", pin.webdriver.?);
    try testing.expectEqual(Drive.webdriver, driveOf(pin.name));

    // Without webdriver= a Ladybird pin is refused, like Safari's.
    const no_wd = try std.mem.replaceOwned(u8, a, pin_text, "webdriver=/b/Ladybird.app/Contents/MacOS/WebDriver\n", "");
    try testing.expectError(error.PinMissingWebDriver, parsePin(a, no_wd));

    // Launched via WebDriver headless, bound to loopback, with a fresh profile dir.
    const url = "http://127.0.0.1:8000/workloads/dom.html?perf=t";
    const l = try launch(a, pin, url, "/p/lb", 4445);
    try expectStrings(&.{
        "/b/Ladybird.app/Contents/MacOS/WebDriver",
        "--headless",
        "--listen-address",
        "127.0.0.1",
        "--port",
        "4445",
        "--profile-path",
        "/p/lb",
    }, l.argv);
    try expectStrings(&.{
        "WebDriver",
        "--headless",
        "--listen-address",
        "127.0.0.1",
        "--port",
        "<port>",
        "--profile-path",
        "<profile>",
    }, l.flags);
    try testing.expectEqual(Drive.webdriver, l.drive);
    // Every Ladybird child (Ladybird, WebContent, RequestServer, Compositor,
    // ProcessReaper, ImageDecoder) stays under WebDriver's tree: no named
    // out-of-tree processes needed.
    try testing.expectEqual(@as(usize, 0), l.names.len);
    try testing.expectEqual(@as(usize, 0), l.app_names.len);
    try testing.expect(!l.stdin_pipe);
    try testing.expectEqual(@as(?[]const u8, null), l.cwd);
    // Settings.json written into each fresh profile disables update checks,
    // background networking and crash report sending, and is valid JSON.
    const parsed = try std.json.parseFromSliceLeaky(std.json.Value, a, ladybird_settings_json, .{});
    const bg = parsed.object.get("backgroundNetworking").?.object;
    try testing.expect(!bg.get("enabled").?.bool);
    try testing.expect(!bg.get("features").?.object.get("updateChecks").?.bool);
    try testing.expect(!bg.get("features").?.object.get("contentBlockerSubscriptionUpdates").?.bool);
    try testing.expectEqualStrings("never", parsed.object.get("crashReportSending").?.string);
    _ = sha;
}
