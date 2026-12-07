//! crane.Process: what is the same for every Browser, started once, before
//! any Browser exists (docs/instances.md; the instances design, 4.1 and 4.6).
//!
//! It starts the engine - V8's platform and flags, and the snapshot agents
//! are made from, validated against the external references this build
//! registers - and installs every src/dom hook, exactly once: the generated
//! `interfaces.process_hooks.install()` and `mixins.process_hooks.install()` reach each impl's
//! `installHooks` through its own generated file, and the browser layer's
//! (Context.installHooks) follow. Hooks are function tables identical for
//! every instance; written while the process starts and read without a lock
//! after, they are never null on an instance's thread and never depend on
//! which page ran first (docs/lessons/architecture-a-threadlocal-hook-installed-by-the-first-owner.md).
//! Blink's CoreInitializer installs core's hooks the same way, once, before
//! any frame exists.
//!
//! A host starts the process itself (`init`, and `deinit` after its last
//! Browser). `Browser.init` still calls `ensureStarted` for hosts that do
//! not yet - a compatibility path that keeps the process started until it
//! exits (removed when the host API lands, design batch B6).
//!
//! It also starts curl's global state (curl_global_init, which must run once
//! before any thread makes a transfer). Connections are not the process's:
//! each Browser's network context keeps its own and closes them at its end
//! (fetch.network.NetworkContext; instances B3).
//!
//! Not here yet, and why (listed for a later batch): the engine adapter's
//! wrapper type registry is still built lazily inside the adapter (B2).

const std = @import("std");
const invariant = @import("invariant");
const engine = @import("engine");
const host = @import("host");
const process_start = @import("dom").process_start;
/// The build graph's own engine startup data, in a test build (build.zig
/// ModuleConfig.startup_data): an options module whose `path` is the
/// snapshot the graph's generator made. Empty in a products' graph.
const startup_data = @import("startup_data");

const log = std.log.scoped(.process);

pub const Options = struct {
    /// The snapshot agents are made from: the whatwg_snapshot.bin shipped
    /// beside the program, as Crane's own programs pass it (tools/crane.zig,
    /// tools/repl.zig, the WPT runner: Chromium's gin reads snapshot_blob.bin
    /// only from the executable's directory, GetV8FilePath / DIR_ASSETS).
    /// Empty: none. Null: none either, said at warn - except in a test
    /// build, where it is the build graph's own snapshot (`build_startup_data`).
    /// Never a file found from the working directory.
    snapshot_path: ?[]const u8 = null,
};

pub const Error = error{
    /// `init` ran already, or is running on another thread.
    ProcessAlreadyStarted,
    /// `deinit` ran: V8 cannot start its platform twice in one process.
    ProcessEnded,
    /// The platform's process-wide start failed
    /// (platform.initializePlatform).
    PlatformStartFailed,
    /// The engine would not start.
    EngineStartFailed,
    /// A test build's own snapshot (`build_startup_data`) could not be read
    /// or was refused - the engine said why: a test never runs without the
    /// snapshot its build made.
    SnapshotRefused,
    /// curl's global initialization failed.
    NetworkStartFailed,
};

/// The snapshot a Browser started with no snapshot path restores from in a
/// TEST build: the one the build graph's own generator made (build.zig
/// ModuleConfig.startup_data), never one found from the working directory.
/// Null in a products' build, which starts from the snapshot its host
/// passes or none.
///
/// The process searched zig-out/bin/whatwg_snapshot.bin, then
/// ./whatwg_snapshot.bin and ../whatwg_snapshot.bin, relative to the working
/// directory: every run from the repository root restored a snapshot tracked
/// in git for nine months (docs/lessons/
/// debugging-a-tracked-build-artifact-shadows-the-build.md), and on
/// 2026-12-03 main's tests in a shared pool mirror restored a lane's, built
/// from another tree whose constructs table its stamp could not name
/// (GitHub #105).
// hasdecl: startup_data is the options module build.zig gives the browser module (ModuleConfig.startup_data) - the test graph's declares `path`, a products' graph's is empty
pub const build_startup_data: ?[]const u8 = if (@hasDecl(startup_data, "path")) startup_data.path else null;

/// The process, started. Held by the host from `init` to `deinit`.
pub const Process = struct {
    /// The snapshot's bytes, lent to the engine until `deinit`: V8
    /// deserializes from them lazily. Owned by `allocator`.
    snapshot: ?[]u8,

    /// The process's own allocations (the snapshot): not any Browser's.
    // page-allocator: the process's one startup buffer, the V8 snapshot (megabytes, whole pages), read once before any Browser and freed at the process's end.
    const allocator = std.heap.page_allocator;

    /// Start the process: the engine, then every hook. Once per process,
    /// on one thread, before any Browser exists.
    pub fn init(options: Options) Error!Process {
        if (!process_start.begin()) {
            return if (process_start.get().phase == .ended) error.ProcessEnded else error.ProcessAlreadyStarted;
        }
        // The platform's process-wide start first (docs/platform-protocol.md
        // 6.1: "once, before any Browser; crane.Process calls it").
        @import("platform").initializePlatform(&.{}) catch {
            process_start.end();
            return error.PlatformStartFailed;
        };
        var start: EngineStart = .{};
        startEngine(&start, options.snapshot_path) catch |err| {
            process_start.end();
            return err;
        };
        if (start.snapshot == null) engine.initializeEngine(.{}) catch {
            process_start.end();
            return error.EngineStartFailed;
        };
        // curl's global state, held until `deinit`.
        @import("fetch").network.globalInit() catch {
            process_start.end();
            return error.NetworkStartFailed;
        };
        installHooks();
        // The UA style sheet's rule sets, which every Browser reads (dom.style;
        // ruling Q2 of the style design).
        @import("dom").style.ua_sheet.build();
        process_start.finish(start.snapshot != null);
        return .{ .snapshot = start.snapshot };
    }

    /// End the process, after its last Browser: the engine forgets the
    /// snapshot, which is freed. V8 keeps its platform until exit.
    pub fn deinit(self: *Process) void {
        @import("fetch").network.globalCleanup();
        @import("dom").style.ua_sheet.release();
        engine.deinitializeEngine();
        // A release of the allocator's free memory still running on its
        // detached thread ends first (memory_release.zig): nothing of the
        // process's is written after its end.
        @import("memory_release.zig").processGate().settle();
        if (self.snapshot) |bytes| allocator.free(bytes);
        self.snapshot = null;
        process_start.end();
    }

    /// For hosts that do not start the process themselves (Browser.init):
    /// start it if nothing has, or wait for a start under way. The process
    /// then stays started until it exits - its snapshot is never freed.
    pub fn ensureStarted(options: Options) Error!void {
        switch (process_start.get().phase) {
            .running => return,
            .ended => return error.ProcessEnded,
            .not_started, .starting => {},
        }
        _ = init(options) catch |err| switch (err) {
            error.ProcessAlreadyStarted => switch (process_start.waitUntilStarted()) {
                .running => return,
                .ended, .not_started => return error.ProcessEnded,
                .starting => invariant.fail(@src(), "waitUntilStarted returns only once the phase has left starting"),
            },
            else => return err,
        };
    }

    /// Whether agents can be made from a snapshot.
    pub fn hasSnapshot() bool {
        return process_start.get().has_snapshot;
    }
};

/// Every src/dom hook, once (process_start: the hook modules assert it).
fn installHooks() void {
    @import("interfaces").process_hooks.install();
    @import("mixins").process_hooks.install();
    @import("Context.zig").installHooks();
    @import("html").platform_state.installHooks();
    @import("html").user_agent_override.installHooks();
}

/// The engine, started with the snapshot of the first candidate it takes
/// (engine.initializeEngine refuses a blob this build cannot restore).
const EngineStart = struct {
    /// The accepted snapshot's bytes, OWNED by Process.allocator.
    snapshot: ?[]u8 = null,

    /// Start the engine with the snapshot at `path`, if it reads and the
    /// engine takes it.
    fn offer(self: *EngineStart, path: []const u8) bool {
        const bytes = readSnapshot(Process.allocator, path) orelse return false;
        engine.initializeEngine(.{ .snapshot = bytes }) catch {
            Process.allocator.free(bytes);
            return false;
        };
        self.snapshot = bytes;
        return true;
    }
};

/// Start the engine with the snapshot `snapshotSource` names. `start.snapshot`
/// is null when no snapshot was taken, and the engine is not started then;
/// a test build whose own snapshot was not taken fails instead.
fn startEngine(start: *EngineStart, config_path: ?[]const u8) Error!void {
    switch (snapshotSource(config_path, build_startup_data)) {
        .none => {},
        .unconfigured => log.warn("no snapshot path was given; starting without a snapshot (each page's realm is built from scratch: a slower start) - pass the whatwg_snapshot.bin shipped beside the program (Options.snapshot_path)", .{}),
        // The engine said why when it refused it; the process starts
        // without it, as Chrome would start V8 without a snapshot it could
        // not load.
        .host => |path| _ = start.offer(path),
        .build => |path| if (!start.offer(path)) {
            log.err("this test build's own snapshot {s} was not taken (unreadable, or refused for the reason above): a test never runs without the snapshot its build made", .{path});
            return error.SnapshotRefused;
        },
    }
}

/// Which snapshot a process starts from.
const SnapshotSource = union(enum) {
    /// The host asked for none ("").
    none,
    /// The host gave no path, in a products' build: none, said at warn.
    unconfigured,
    /// The host's path; refused, the process starts without it.
    host: []const u8,
    /// A test build's own snapshot, which it must take.
    build: []const u8,
};

/// Which snapshot a process with `config_path` (Options.snapshot_path)
/// starts from in a build whose own startup data is `build_path`
/// (`build_startup_data`): never a path of its own making.
fn snapshotSource(config_path: ?[]const u8, build_path: ?[]const u8) SnapshotSource {
    if (config_path) |path| return if (path.len == 0) .none else .{ .host = path };
    if (build_path) |path| return .{ .build = path };
    return .unconfigured;
}

/// The file's bytes, or null when it cannot be read. OWNED by `allocator`.
fn readSnapshot(allocator: std.mem.Allocator, path: []const u8) ?[]u8 {
    const io = host.io();
    const file = host.cwd().openFile(io, path, .{}) catch return null;
    defer file.close(io);
    const stat = file.stat(io) catch return null;
    const bytes = allocator.alloc(u8, stat.size) catch return null;
    const read = file.readPositionalAll(io, bytes, 0) catch {
        allocator.free(bytes);
        return null;
    };
    if (read != stat.size) {
        allocator.free(bytes);
        return null;
    }
    return bytes;
}

test "a process starts from the host's snapshot, none, or a test build's own - never one it looks for" {
    // The host's path, whatever the build.
    try std.testing.expectEqualStrings("/opt/app/whatwg_snapshot.bin", snapshotSource("/opt/app/whatwg_snapshot.bin", "/cache/o/1/whatwg_snapshot.bin").host);
    try std.testing.expectEqualStrings("/opt/app/whatwg_snapshot.bin", snapshotSource("/opt/app/whatwg_snapshot.bin", null).host);
    // "" is none, whatever the build.
    try std.testing.expect(snapshotSource("", "/cache/o/1/whatwg_snapshot.bin") == .none);
    try std.testing.expect(snapshotSource("", null) == .none);
    // No path: a test build's own, which it must take; a product's none.
    try std.testing.expectEqualStrings("/cache/o/1/whatwg_snapshot.bin", snapshotSource(null, "/cache/o/1/whatwg_snapshot.bin").build);
    try std.testing.expect(snapshotSource(null, null) == .unconfigured);
}

test "this build's own snapshot, if it has one, is its graph's file, named by an absolute path" {
    // A test build of an engine with startup data (src/browser's own tests
    // are built in the test graph): the generator's output in the build
    // cache - never a path resolved from the working directory.
    const path = build_startup_data orelse return;
    try std.testing.expect(std.fs.path.isAbsolute(path));
    try std.testing.expect(std.mem.endsWith(u8, path, "whatwg_snapshot.bin"));
}
