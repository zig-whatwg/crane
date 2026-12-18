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
/// The build graph's own engine startup data (build.zig
/// ModuleConfig.startup_data): in a test build an options module whose
/// `path` is the snapshot the graph's generator made; in a products' build
/// the data built into the program (src/runtime/engine_startup_data.zig:
/// `embedded`, or `none` saying why there is none; GitHub #211).
const startup_data = @import("startup_data");

const log = std.log.scoped(.process);

pub const Options = struct {
    /// The snapshot agents are made from. Null: this build's own
    /// (`own_snapshot`) - in a product, the one built into the program, as
    /// V8's and Node's are built into theirs (Snapshot::DefaultSnapshotBlob,
    /// SnapshotBuilder::GetEmbeddedSnapshotData); in a test build, the one
    /// its build graph made. Empty: none. A path: that file, which wins over
    /// the build's own - and when the engine refuses it, the process starts
    /// from the build's own instead and says so at warn (the integrator's
    /// [ruling snap1-1]), as Node's --snapshot-blob overrides its built-in
    /// blob. Never a file found from the working directory or beside the
    /// program.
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
    /// This build's own snapshot (`own_snapshot`) could not be read or was
    /// refused - the engine said why. A test never runs without the snapshot
    /// its build made, and a program never without the one built into it:
    /// only a broken build has either refused.
    SnapshotRefused,
    /// curl's global initialization failed.
    NetworkStartFailed,
};

/// What a process started with no snapshot path restores from, and what an
/// explicitly given file the engine refuses falls back to.
pub const OwnSnapshot = union(enum) {
    /// A test build's: the file its build graph's generator made (build.zig
    /// ModuleConfig.startup_data), named by an absolute path - never one
    /// found from the working directory.
    file: []const u8,
    /// A product's: the snapshot built into the program. Static data in the
    /// program's read-only segment, owned by nobody; the engine borrows it
    /// from the process's start to its end.
    embedded: []const u8,
    /// None, and why: a program built for a target whose generator the build
    /// machine cannot run (another OS), or an engine that starts from none.
    absent: []const u8,
};

/// This build's own snapshot.
///
/// The process searched the working directory's zig-out/bin/, ./ and ../ for
/// the snapshot file: every run from the repository root restored a snapshot tracked
/// in git for nine months (docs/lessons/
/// debugging-a-tracked-build-artifact-shadows-the-build.md), and on
/// 2026-12-03 main's tests in a shared pool mirror restored a lane's, built
/// from another tree whose constructs table its stamp could not name
/// (GitHub #105). Crane's programs then read the file beside themselves, so a
/// moved binary lost it (GitHub #211); now each carries its own.
pub const own_snapshot: OwnSnapshot = own: {
    // hasdecl: startup_data in the test graph is the engine's test options module (Engine.startupTestOptions), whose generated options are pub: `path`
    if (@hasDecl(startup_data, "path")) break :own .{ .file = startup_data.path };
    // hasdecl: startup_data in a products' graph is src/runtime/engine_startup_data.zig (engine_build.ProductStartup), which declares `embedded` and `none` pub
    if (@hasDecl(startup_data, "embedded")) {
        break :own if (startup_data.embedded) |bytes| .{ .embedded = bytes } else .{ .absent = startup_data.none };
    }
    // A test graph of an engine with no startup data: an empty options
    // module.
    break :own .{ .absent = "this build's engine starts from no startup data" };
};

/// A test build's own snapshot file, or null in a products' build.
pub const build_startup_data: ?[]const u8 = switch (own_snapshot) {
    .file => |path| path,
    .embedded, .absent => null,
};

/// The process, started. Held by the host from `init` to `deinit`.
pub const Process = struct {
    /// A snapshot FILE's bytes, lent to the engine until `deinit`: V8
    /// deserializes from them lazily. Owned by `allocator`. Null when the
    /// engine started from the snapshot built into the program (static data
    /// nobody frees) or from none.
    snapshot: ?[]u8,

    /// The process's own allocations (a snapshot file's bytes): not any
    /// Browser's.
    // page-allocator: the process's one startup buffer, a V8 snapshot file (half a megabyte and up, whole pages), read once before any Browser and freed at the process's end.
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
        if (!start.taken) engine.initializeEngine(.{}) catch {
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
        process_start.finish(start.taken);
        return .{ .snapshot = start.owned };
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
    // Fetch's opaque-response-safelist check parses with the agent's engine
    // (fetch.algorithms.orb, step 15): src/dom hands it to each agent's
    // fetches and never names the operation itself.
    @import("dom").agent_fetches.installParseSteps(&script_steps);
}

/// The engine's parse for Fetch's check (dom.agent_fetches.ParseSteps):
/// engine.parseTextAsScript, and engine.scriptStream* for a body still
/// arriving ([rulings orb1-17, orb1-18]); the context is the agent.
const script_steps: @import("fetch").algorithms.orb.ScriptSteps = .{
    .parse = parseTextAsScript,
    .streaming = .{
        .begin = scriptStreamBegin,
        .push = scriptStreamPush,
        .end = scriptStreamEnd,
        .state = scriptStreamState,
        .finish = scriptStreamFinish,
        .release = scriptStreamRelease,
    },
};

/// engine.parseTextAsScript for `agent`.
fn parseTextAsScript(agent: *anyopaque, source_text: []const u8) error{ NotSupported, OutOfMemory }!bool {
    return engine.parseTextAsScript(@ptrCast(agent), source_text);
}

fn scriptStreamBegin(agent: *anyopaque) error{ NotSupported, Busy, OutOfMemory }!*anyopaque {
    return @ptrCast(try engine.scriptStreamBegin(@ptrCast(agent)));
}

fn scriptStreamPush(_: *anyopaque, stream: *anyopaque, utf8: []const u8) error{OutOfMemory}!void {
    return engine.scriptStreamPush(@ptrCast(stream), utf8);
}

fn scriptStreamEnd(_: *anyopaque, stream: *anyopaque) void {
    engine.scriptStreamEnd(@ptrCast(stream));
}

fn scriptStreamState(_: *anyopaque, stream: *anyopaque) @import("fetch").algorithms.orb.StreamState {
    return switch (engine.scriptStreamState(@ptrCast(stream))) {
        .parsing => .parsing,
        .rejected => .rejected,
        .ended => .ended,
    };
}

fn scriptStreamFinish(agent: *anyopaque, stream: *anyopaque, source_text: []const u8) error{OutOfMemory}!bool {
    return engine.scriptStreamFinish(@ptrCast(agent), @ptrCast(stream), source_text);
}

fn scriptStreamRelease(agent: *anyopaque, stream: *anyopaque) void {
    engine.scriptStreamRelease(@ptrCast(agent), @ptrCast(stream));
}

/// Whether Fetch's opaque-response-safelist check has the engine as its
/// parser - what a started process installs, so its step 15 never takes the
/// no-parser fallback in a Browser that ships (tests/browser pins it).
pub fn hasOpaqueResponseParser() bool {
    return @import("dom").agent_fetches.hasParseSteps();
}

/// Whether that parser streams: a body parsed as it arrives, so the check
/// answers one that never ends ([ruling orb1-17]; tests/browser pins it).
pub fn hasStreamingOpaqueResponseParser() bool {
    return @import("dom").agent_fetches.hasStreamingParseSteps();
}

/// The engine, started with the snapshot of the first candidate it takes
/// (engine.initializeEngine refuses a blob this build cannot restore).
const EngineStart = struct {
    /// The engine started from a snapshot.
    taken: bool = false,
    /// A taken FILE's bytes, OWNED by Process.allocator; null for the
    /// snapshot built into the program.
    owned: ?[]u8 = null,

    /// Start the engine with the snapshot file at `path`, if it reads and
    /// the engine takes it.
    fn offerFile(self: *EngineStart, path: []const u8) bool {
        const bytes = readSnapshot(Process.allocator, path) orelse return false;
        engine.initializeEngine(.{ .snapshot = bytes }) catch {
            Process.allocator.free(bytes);
            return false;
        };
        self.* = .{ .taken = true, .owned = bytes };
        return true;
    }

    /// Start the engine with the snapshot built into the program, BORROWED
    /// for the process's life: static data, never freed.
    fn offerEmbedded(self: *EngineStart, bytes: []const u8) bool {
        engine.initializeEngine(.{ .snapshot = bytes }) catch return false;
        self.* = .{ .taken = true };
        return true;
    }
};

/// Start the engine with the snapshot `snapshotSource` names. `start.taken`
/// is false when no snapshot was taken, and the engine is not started then;
/// a build whose own snapshot was refused fails instead.
fn startEngine(start: *EngineStart, config_path: ?[]const u8) Error!void {
    switch (snapshotSource(config_path)) {
        .none => {},
        // The host's file wins; refused (the engine said why), the build's
        // own takes its place - the integrator's [ruling snap1-1]: a stale
        // file a host kept from an older build would otherwise slow every
        // page.
        .host => |path| if (!start.offerFile(path)) {
            log.warn("{s} was not taken (the reason is above); starting from this build's own snapshot instead", .{path});
            try startOwn(start, own_snapshot);
        },
        .own => try startOwn(start, own_snapshot),
    }
}

/// Start the engine with this build's own snapshot (`own_snapshot`): taken,
/// or the process does not start - only a broken build has its own refused.
fn startOwn(start: *EngineStart, own: OwnSnapshot) Error!void {
    switch (own) {
        .file => |path| if (!start.offerFile(path)) {
            log.err("this test build's own snapshot {s} was not taken (unreadable, or refused for the reason above): a test never runs without the snapshot its build made", .{path});
            return error.SnapshotRefused;
        },
        .embedded => |bytes| if (!start.offerEmbedded(bytes)) {
            log.err("the snapshot built into this program ({d} bytes) was refused for the reason above: the program was not built from one tree", .{bytes.len});
            return error.SnapshotRefused;
        },
        // The smoke of every release reads this line (tools/release/
        // smoke.zig `startedWithoutSnapshot`).
        .absent => |why| log.warn("starting without a snapshot: {s} (each page's realm is built from scratch: a slower start)", .{why}),
    }
}

/// Which snapshot a process starts from.
const SnapshotSource = union(enum) {
    /// The host asked for none ("").
    none,
    /// The host's file, which wins over the build's own.
    host: []const u8,
    /// This build's own (`own_snapshot`).
    own,
};

/// Which snapshot a process with `config_path` (Options.snapshot_path)
/// starts from: never a path of its own making.
fn snapshotSource(config_path: ?[]const u8) SnapshotSource {
    const path = config_path orelse return .own;
    return if (path.len == 0) .none else .{ .host = path };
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

test "a process starts from the host's file, none, or its build's own - never one it looks for" {
    // A path: the host's file, which wins over the build's own.
    try std.testing.expectEqualStrings("/opt/app/crane_snapshot.bin", snapshotSource("/opt/app/crane_snapshot.bin").host);
    // "" is none.
    try std.testing.expect(snapshotSource("") == .none);
    // No path: the build's own - built into a product, its graph's file in a
    // test build (`own_snapshot`).
    try std.testing.expect(snapshotSource(null) == .own);
}

test "this build's own snapshot is its graph's file in a test build, named by an absolute path" {
    // src/browser's own tests are built in the test graph: the generator's
    // output in the build cache - never a path resolved from the working
    // directory - or, for an engine with no startup data, none and why.
    switch (own_snapshot) {
        .file => |path| {
            try std.testing.expect(std.fs.path.isAbsolute(path));
            try std.testing.expect(std.mem.endsWith(u8, path, ".bin"));
            try std.testing.expectEqualStrings(path, build_startup_data.?);
        },
        .absent => |why| try std.testing.expect(why.len > 0),
        // A test build never embeds its snapshot (build.zig
        // ModuleConfig.startup_data).
        .embedded => return error.TestUnexpectedResult,
    }
}
