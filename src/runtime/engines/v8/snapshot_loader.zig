//! V8 Snapshot Loader for Fast Startup
//!
//! This module provides snapshot-based initialization for V8 isolates and contexts.
//! When a valid snapshot is available, startup time is reduced from ~40ms to <2ms.
//!
//! ## Usage
//!
//! ```zig
//! const loader = @import("snapshot_loader.zig");
//!
//! // Try to initialize from snapshot (or fall back to fresh isolate)
//! const result = try loader.initializeV8(allocator, .{
//!     .snapshot_path = "whatwg_snapshot.bin",
//! });
//!
//! // Use result.isolate and result.context
//! // result.used_snapshot indicates which path was taken
//! ```
//!
//! ## Snapshot File Format
//!
//! The snapshot file is a raw V8 StartupData blob created by the snapshot generator.
//! It contains serialized heap state with V8 builtins AND all WebIDL interfaces
//! pre-registered on the global object. This enables fast startup (~2ms vs ~40ms)
//! by avoiding per-context interface registration.
//!
//! ## Context Restoration
//!
//! Contexts are restored using Context::FromSnapshot(isolate, 0), which retrieves
//! the indexed context that was added via AddContext() during snapshot creation.
//! This is the proper V8 API for context restoration (not Context::New()).
//!
//! IMPORTANT: The snapshot context already has all 1,099 WebIDL interfaces
//! registered on the global object. Calling initializeBindings() on a snapshot
//! context would be redundant and wasteful.
//!
//! ## External References
//!
//! V8 snapshots require that all native callback function pointers be registered
//! in the same order at snapshot creation and loading time. This module uses the
//! external_references.zig module to provide these references.

const std = @import("std");
const adapter_options = @import("adapter_options");
const ffi = @import("ffi.zig");
const ext_refs = @import("external_references.zig");
/// The constructs table and the snapshot templates (the stamp's `Tables`).
const interface_bindings = @import("interface_bindings.zig");
/// The global's internal field count (the stamp's `templates`).
const interface_mod = @import("interface.zig");
/// The generated interfaces, whose member tables the templates digest folds.
const interfaces = @import("interfaces");
const host = @import("host");
const memory_pool = @import("memory_pool.zig");
/// The platform protocol: its preferred languages, for ICU's default locale.
const platform = @import("platform");
const clock = @import("clock");

/// Tracked snapshot data for cleanup
/// V8 requires snapshot data to remain valid for the isolate's lifetime,
/// so we track it here and free it when the runtime is deinitialized.
// process-wide: the snapshot bytes V8 deserializes lazily for the life of the platform, one per process like V8's platform itself; written by initializeV8's file path on the thread that starts the engine, before any agent, and freed by cleanupSnapshotData after V8 ends (neither has a caller left - queued for deletion with the pre-protocol start path, lane hookfreeze2)
var tracked_snapshot_data: ?[]u8 = null;
// process-wide: the allocator of tracked_snapshot_data, written and cleared with it
var tracked_snapshot_allocator: ?std.mem.Allocator = null;

/// Standard V8 flags for deterministic snapshot creation and loading.
/// These MUST be set BEFORE v8_Platform_Initialize() is called.
/// They ensure consistent hash behavior between snapshot creation and loading.
///
/// Note: --no-random-gc was removed as it's not a valid V8 flag in current versions.
/// The --predictable flag already handles deterministic behavior.
///
/// --harmony-shadow-realm enables the TC39 Stage 3 ShadowRealm proposal which provides
/// isolated JavaScript execution environments with their own global objects.
/// V8 flags applied before platform init.
///
/// `--jitless` is appended when built for a target that cannot JIT. iOS gives
/// third-party apps no W^X exception, so V8 generating code there gets the process
/// killed; interpreter-only is the only way to run at all. It is a build-time
/// decision rather than runtime because it must be set before V8 initializes.
pub const SNAPSHOT_V8_FLAGS = snapshot_only_flags ++ " " ++ RUNTIME_V8_FLAGS;

/// Flags that belong to snapshot GENERATION only.
///
/// `--predictable` is the important one. In this V8 checkout
/// (`flag-definitions.h:3866-3881`) it implies `single_threaded_gc` and negates
/// `concurrent_recompilation`, `lazy_compile_dispatcher`,
/// `parallel_compile_tasks_for_{eager_toplevel,lazy}`,
/// `maglev_{deopt_data,build_code}_on_background`, `concurrent_sparkplug` and
/// `memory_reducer`, and pins `random_seed` to 12347. Applying it at RUNTIME, as
/// this code did, has three costs: V8's own parallelism is off, so every
/// "single-threaded Crane" measurement was against a hobbled engine; `Math.random()`
/// is deterministic across runs, which is observable to content; and `--hash-seed=0`
/// removes hash-flooding protection.
///
/// Both are still needed while BUILDING the snapshot, where determinism is the
/// point. They are not needed to load one: `v8_Snapshot_CanBeRehashed` reports
/// true for the snapshot this build produces, which is precisely V8 saying the
/// blob tolerates a different hash seed at load time.
const snapshot_only_flags = "--hash-seed=0 --predictable";

/// Flags that apply wherever V8 runs, snapshot generation included.
///
/// `--harmony-shadow-realm` enables the TC39 Stage 3 ShadowRealm proposal.
///
/// Float16Array, Wasm memory64, Wasm exnref and JSPI were flags here while
/// Crane linked V8 13.1 (--js-float16array, --experimental-wasm-memory64,
/// --experimental-wasm-exnref, --experimental-wasm-jspi). V8 15.7.112.43 ships
/// all four and has deleted their flags, and V8::SetFlagsFromString stops at
/// the first flag it does not know (flags.cc:771): leaving them would drop
/// every flag after them without a sign. Their effects are pinned by
/// tests/v8/v8up_flag_effects_test.zig.
///
/// `--jitless` is appended when built for a target that cannot JIT. iOS gives
/// third-party apps no W^X exception, so V8 generating code there gets the process
/// killed; interpreter-only is the only way to run at all. It is a build-time
/// decision rather than runtime because it must be set before V8 initializes.
///
/// `--no-compilation-cache`: Crane starts V8 without its compilation cache
/// (the user's ruling, 2026-11-11; build.zig has the evidence): V8 15.7's
/// eval cache answers `new Function(...)` by source text alone, with the
/// first caller's base URL and nonce. -Dv8-compilation-cache leaves the flag
/// out, for measurement only.
///
/// `--no-handle-weak-ref-weakly-in-minor-gc`: a FinalizationRegistry callback
/// must not run for a node that is still in its document (the integrator's
/// ruling, 2026-11-13, golden rule 2: the browsers split, the majority and
/// the spec agree). V8 15.7 treats WeakRef and FinalizationRegistry targets
/// WEAKLY in a young-generation collection (flag
/// handle_weak_ref_weakly_in_minor_gc, on by default: 15.7.112.43
/// src/flags/flag-definitions.h:3901-3908; src/heap/scavenger.cc:1659-1661
/// and ScavengerWeakObjectsProcessor, :205-276; 13.1.203 held them strongly
/// in a scavenge and left them to full collections). A node's wrapper is a
/// droppable reference (the wrapper redesign's P8, v8_wrapper.cpp
/// NodeWrapperRootsHandler), which V8 reclaims in a scavenge while it is an
/// "unmodified API object" nothing else reaches - and being registered in a
/// FinalizationRegistry does not modify it (a WeakRef target is spared only
/// because Heap::KeepDuringJob gives it an identity hash). So with the flag
/// on, script that registers `document.body.firstChild` and lets the wrapper
/// go sees the callback run at the next scavenge although the node, and a
/// wrapper for it on its next access, are still there.
/// - ECMA-262 9.9.2 (Liveness): a set of objects is live while "there
///   exists a valid future hypothetical WeakRef-oblivious execution ... that
///   observes the identity of any value" in it - script can reach the node
///   through its tree and compare what it gets; and 9.9.3 (Execution) lets an
///   implementation empty a registry's cell, and enqueue its cleanup, only
///   for objects that are NOT live.
/// - Firefox 159.0.1 does not run it (measured, lane wr1 b11's probe: an
///   in-tree span registered and dropped, 30 tasks of allocation: only the
///   detached, dropped control was finalized); Gecko preserves a DOM
///   wrapper that becomes a weak target, on purpose (bugzilla.mozilla.org
///   1642685, "WeakRef and FinalizationRegistry should preserve DOM
///   wrappers", fixed).
/// - Safari: WebKit keeps a wrapper whose node is reachable from an opaque
///   root marked in every collection (WebCore/bindings/js/JSNodeCustom.cpp
///   JSNodeOwner::isReachableFromOpaqueRoots); not measured - a hidden Safari
///   did not run the probe.
/// - Chrome 157.0.8103.51 DOES run it (measured, the same probe:
///   "span-in-tree: FinalizationRegistry only" was finalized). It links this
///   V8 with the flag on and Blink's wrappers are droppable the same way
///   (platform/bindings/dom_data_store.h SetWrapperInInlineStorage): the
///   in-tree run arrived with this V8 change and is the one behaviour here
///   the spec forbids, which is why Crane sets a flag Chrome does not.
/// With the flag off such a target survives scavenges, as on 13.1, and a full
/// collection decides through the walk (a node's wrapper lives while its
/// tree's does). Pinned by tests/v8/wr8_young_generation_test.zig and
/// tests/wpt/crane/wr11-finalization-registry-live-node.html.
///
/// `measurement_v8_flags` come last: nothing in a default build.
pub const RUNTIME_V8_FLAGS = "--harmony-shadow-realm" ++
    (if (compilation_cache_measurement) "" else " --no-compilation-cache") ++
    " --no-handle-weak-ref-weakly-in-minor-gc" ++
    (if (adapter_options.jitless) " --jitless" else "") ++
    memory_pool.flag ++ // -Dv8-memory-pool-timeout-s (memory_pool.zig): empty unless the build gives it
    (if (measurement_v8_flags.len != 0) " " ++ measurement_v8_flags else "");

/// V8 flags a measurement build adds (-Dv8-extra-flags="<flags>"; empty in
/// every default build, which tests/v8/v8_flags_test.zig pins). V8 freezes its
/// flags when it starts, so a flag that changes or traces the collector
/// (--trace-gc, --max-semi-space-size) has to be in the set V8 starts with:
/// the route is a build option, as Chromium's is a switch a developer passes
/// (--js-flags, applied in gin/v8_initializer.cc before V8 starts) - never an
/// environment variable the product reads. V8::SetFlagsFromString stops at
/// the first flag it does not know, so they come after the product's.
pub const measurement_v8_flags: []const u8 = adapter_options.v8_extra_flags;

/// Whether this is a measurement build that starts V8 WITH its compilation
/// cache (-Dv8-compilation-cache; off by default).
pub const compilation_cache_measurement = adapter_options.v8_compilation_cache;

/// Room for ICU's default locale tag at V8's start, NUL-terminated. A BCP 47
/// tag a browser offers as its language ("en-US", "zh-Hant-TW",
/// "sr-Latn-RS") is far shorter; a longer one leaves ICU's default to the
/// fallback.
pub const LocaleTag = [64:0]u8;

/// The locale V8's Intl and the locale-sensitive String methods default to,
/// written into `tag`: the platform's most preferred language
/// (platform.preferredLanguages, HTML 8.10.1.2) - the language
/// navigator.language reports (html.window.host_overrides.platformLanguages
/// reads the same list, sanitized the same way: whitespace trimmed, '_' as
/// '-'), as Chrome sets ICU's default to the browser's locale
/// (base/i18n/rtl.cc SetICUDefaultLocale) - or "en-US" when the platform
/// has no list, as navigator.language then answers. v8_Platform_Start
/// passes it to V8's start, which sets it before any isolate exists
/// (v8_wrapper.cpp setIcuDefaultLocale): never the host process's LANG.
pub fn icuDefaultLocale(tag: *LocaleTag) [*:0]const u8 {
    const fallback = "en-US";
    // direct-allocator: process-wide ICU default locale read at V8 platform start before any Browser exists
    const allocator = std.heap.c_allocator;
    const list = platform.preferredLanguages(allocator) catch return fallback;
    defer allocator.free(list);
    defer for (list) |language| allocator.free(language.slice());
    if (list.len == 0) return fallback;
    const first = std.mem.trim(u8, list[0].slice(), " \t\n\r\x0b\x0c");
    if (first.len == 0 or first.len >= tag.len) return fallback;
    for (first, 0..) |c, i| tag[i] = if (c == '_') '-' else c;
    tag[first.len] = 0;
    return tag[0..first.len :0].ptr;
}

/// Initialize V8 platform with proper flags for snapshot support.
/// This MUST be called instead of v8_Platform_Initialize() when using snapshots.
///
/// The order is critical - the flags (--hash-seed=0, --predictable), then the
/// platform - so both are one v8_Platform_Start, under the start's lock: no
/// other thread's start comes between them. A V8 already started with other
/// flags keeps them (they freeze when it starts): that is said at err level,
/// never passed over.
///
/// Calling v8_Platform_Initialize() directly without setting flags first
/// will cause snapshot loading to fail with "rehashability" assertion errors.
pub fn initializePlatformForSnapshots() void {
    switch (ffi.v8_Platform_Start(SNAPSHOT_V8_FLAGS)) {
        .started_now, .already_started => {},
        .started_with_other_flags => std.log.err("V8 started with the flags '{s}' before this start asked for '{s}': V8 freezes its flags when it starts, so these are not in effect", .{ std.mem.span(ffi.v8_Platform_StartFlags() orelse ""), SNAPSHOT_V8_FLAGS }),
        .disposed => std.log.err("V8 was disposed: it cannot start again in this process", .{}),
    }
}

/// Initialize the V8 platform for RUNNING, including loading a snapshot.
///
/// Differs from `initializePlatformForSnapshots` by leaving out `--predictable`
/// and `--hash-seed=0`, which are generation-time determinism knobs. See
/// `snapshot_only_flags` for what applying them at runtime costs.
///
/// If a snapshot ever turns out NOT to be rehashable, loading fails loudly with
/// V8's rehashability assertion rather than misbehaving quietly - which is why
/// this is safe to change: the failure mode is immediate and named.
///
/// The flags and the platform are one v8_Platform_Start, as for
/// `initializePlatformForSnapshots`. An isolate made before this
/// (ffi.v8_Isolate_New) starts V8 with these same flags; a V8 started with
/// other flags keeps them, and that is said at err level.
pub fn initializePlatformForRuntime() void {
    switch (ffi.v8_Platform_Start(RUNTIME_V8_FLAGS)) {
        .started_now, .already_started => {},
        .started_with_other_flags => std.log.err("V8 started with the flags '{s}' before this start asked for '{s}': V8 freezes its flags when it starts, so these are not in effect", .{ std.mem.span(ffi.v8_Platform_StartFlags() orelse ""), RUNTIME_V8_FLAGS }),
        .disposed => std.log.err("V8 was disposed: it cannot start again in this process", .{}),
    }
}

/// Result of V8 initialization
pub const InitResult = struct {
    /// The V8 isolate (caller owns, must dispose)
    isolate: *ffi.Isolate,
    /// The V8 context (caller owns, must dispose)
    context: *ffi.Context,
    /// Whether initialization used a snapshot (true) or manual registration (false)
    used_snapshot: bool,
    /// Startup time in milliseconds (for performance tracking)
    startup_time_ms: i64,
};

/// Options for V8 initialization
pub const InitOptions = struct {
    /// Path to the snapshot file. If null, skips snapshot loading.
    snapshot_path: ?[]const u8 = null,
    /// Embedded snapshot data (takes precedence over snapshot_path),
    /// BORROWED for the life of the isolate made from it: V8 reads it in
    /// place, again for every context restored from it
    /// (v8_Isolate_NewFromSnapshot).
    embedded_snapshot: ?[]const u8 = null,
    /// Whether to log performance information
    log_performance: bool = true,
};

/// Error set for snapshot loading
pub const SnapshotError = error{
    /// Failed to read snapshot file
    SnapshotFileReadFailed,
    /// Snapshot data is invalid or corrupted
    SnapshotInvalid,
    /// Failed to create isolate from snapshot
    IsolateCreationFailed,
    /// Failed to create context from snapshot
    ContextCreationFailed,
    /// Platform initialization failed
    PlatformInitFailed,
    /// Out of memory
    OutOfMemory,
};

/// The build stamp the snapshot generator appends to every blob, read from
/// the end: the identity of the V8 build it linked (`build_id_len` bytes,
/// zero-padded), the digests of the tables the blob addresses by position
/// (`Tables`: constructs, its entry count, templates, references - each a
/// little-endian u64), then `stamp_magic`, then its external-reference count
/// (a little-endian u64).
///
/// V8 resolves each callback in a snapshot by its index in the embedder's
/// external-reference table, so a blob restored against another build's table
/// wires callbacks to whatever sits at those indices now, and V8 cannot tell.
/// A January snapshot tracked in git was restored that way by every run from
/// the repo root for nine months (docs/lessons/
/// debugging-a-tracked-build-artifact-shadows-the-build.md). The count was a
/// proxy for "the same table": a build that adds or removes a callback
/// changes it - but one that adds a callback in one interface and drops one
/// in another does not, and moves every index after the first.
///
/// The engine build's identity is what V8 itself does not check: it
/// compares only its version string (src/snapshot/snapshot.cc
/// SnapshotImpl::CheckVersion) and so takes the blob of another build of
/// the same version, then CHECK-fails while deserializing it ("Check
/// failed: table->address(index) == table->address(encoded_index)" in
/// StartupDeserializer::DeserializeAndCheckExternalReferenceTable - a
/// component build's blob beside a static build, chat.local 2026-11-27).
/// Chromium never offers V8 a foreign blob - gin/v8_initializer.cc
/// V8Initializer::LoadV8Snapshot reads snapshot_blob.bin from the
/// executable's own directory (GetV8FilePath, DIR_ASSETS) - but a file
/// beside a binary can still be another build's, so the stamp says whose it
/// is and the loader refuses it before V8 sees it.
///
/// The tables (lane snapstamp1, GitHub #105): a blob names more than its
/// callbacks by position, and two trees can differ in any of them with the
/// same callback count. Window's exposed constructs are lazy data
/// properties whose data is an index into interface_bindings.constructs
/// (lazyConstructGetter -> makeConstruct(index)), so a blob made from a tree
/// with one construct more builds, for every global after it, the next
/// one's interface object; on 2026-12-03 a lane's blob left in a pool
/// mirror's zig-out ran main's tests that way, accepted. Each table is
/// digested (`Tables`), and a blob whose tables are not this build's is
/// refused, naming the table.
pub const stamp_magic = "CRANESN3";
/// The first stamp: magic, then the count. Refused - it names no engine
/// build and no table.
pub const old_stamp_magic = "CRANESNP";
/// The second: the engine build's identity, magic, then the count.
/// Refused - it names no table.
pub const v2_stamp_magic = "CRANESN2";
pub const build_id_len = 32;
/// The tables' four little-endian u64s (`Tables`).
const tables_len = 4 * 8;
pub const stamp_len = build_id_len + tables_len + stamp_magic.len + 8;
const v2_stamp_len = build_id_len + v2_stamp_magic.len + 8;

/// This build's engine identity (engine_build.zig `engineBuildId`, given to
/// the generator and to every program that restores a snapshot).
pub const build_id: []const u8 = adapter_options.engine_build_id;

/// What a blob addresses by position, beside its callbacks' count, as
/// 64-bit FNV-1a digests of each table's content in order - functions of
/// the source, never of the optimizer (docs/lessons/
/// architecture-a-snapshot-s-external-reference-table-must-not-depend-on-the-optimizer.md):
/// - `constructs`: interface_bindings.constructs, entry by entry - name,
///   exposure, [SecureContext] (`constructsDigest`). The data of each of
///   the global template's lazy construct properties is an index into it.
/// - `templates`: the templates attached to the isolate snapshot, by their
///   AddData index (interface_bindings.snapshot_templates, taken back by
///   takeSnapshotTemplates), and what they hold - each one's generated
///   member tables, which pair its members' names with their callbacks'
///   indices - and the global's internal field count (`templatesDigest`).
/// - `references`: the external-reference table's layout - who registered
///   how many callbacks, in order (external_references.zig `Registration`);
///   never the addresses, which differ between build modes.
pub const Tables = struct {
    constructs: u64,
    /// How many entries `constructs` has: what the refusal names.
    constructs_count: u64,
    templates: u64,
    references: u64,
};

/// This build's constructs digest, computed at compile time.
pub const constructs_digest: u64 = constructsDigest(&interface_bindings.constructs);
/// This build's templates digest, computed at compile time.
pub const templates_digest: u64 = templatesDigest(&interface_bindings.snapshot_templates);

/// This build's tables: the compile-time digests, and the layout of the
/// external-reference table registered so far - registerAllExternalReferences
/// runs before every generation and every load.
pub fn tablesHere() Tables {
    return .{
        .constructs = constructs_digest,
        .constructs_count = interface_bindings.constructs.len,
        .templates = templates_digest,
        .references = ext_refs.getExternalReferenceStats().layout,
    };
}

pub const Stamped = struct {
    /// V8's bytes, without the stamp.
    blob: []const u8,
    reference_count: u64,
    /// The engine build that made it; empty for an older stamp.
    build_id: []const u8 = "",
    /// The tables it was made from; zero for an older stamp.
    tables: Tables = .{ .constructs = 0, .constructs_count = 0, .templates = 0, .references = 0 },
    /// An older stamp (CRANESNP or CRANESN2), which names no table.
    old: bool = false,
};

/// Split a stamped blob, or null when it carries no stamp.
pub fn splitStamp(data: []const u8) ?Stamped {
    // Every stamp ends in its magic and the reference count.
    if (data.len >= 16) {
        const tail = data[data.len - 16 ..];
        const count = std.mem.readInt(u64, tail[8..16], .little);
        if (std.mem.eql(u8, tail[0..8], old_stamp_magic)) return .{ .blob = data[0 .. data.len - 16], .reference_count = count, .old = true };
        if (std.mem.eql(u8, tail[0..8], v2_stamp_magic)) {
            if (data.len < v2_stamp_len) return null;
            return .{
                .blob = data[0 .. data.len - v2_stamp_len],
                .reference_count = count,
                .build_id = std.mem.sliceTo(data[data.len - v2_stamp_len ..][0..build_id_len], 0),
                .old = true,
            };
        }
    }
    if (data.len < stamp_len) return null;
    const tail = data[data.len - stamp_len ..];
    if (!std.mem.eql(u8, tail[build_id_len + tables_len ..][0..stamp_magic.len], stamp_magic)) return null;
    const tables = tail[build_id_len..][0..tables_len];
    return .{
        .blob = data[0 .. data.len - stamp_len],
        .reference_count = std.mem.readInt(u64, tail[build_id_len + tables_len + stamp_magic.len ..][0..8], .little),
        .build_id = std.mem.sliceTo(tail[0..build_id_len], 0),
        .tables = .{
            .constructs = std.mem.readInt(u64, tables[0..8], .little),
            .constructs_count = std.mem.readInt(u64, tables[8..16], .little),
            .templates = std.mem.readInt(u64, tables[16..24], .little),
            .references = std.mem.readInt(u64, tables[24..32], .little),
        },
    };
}

/// The stamp for a blob made with `reference_count` external references by
/// the engine build `engine_build_id` (at most `build_id_len` bytes) from
/// this build's tables (`tablesHere`).
pub fn writeStamp(out: *[stamp_len]u8, reference_count: u64, engine_build_id: []const u8) void {
    writeStampOf(out, .{ .reference_count = reference_count, .build_id = engine_build_id, .tables = tablesHere() });
}

/// What a stamp says: a blob's identity.
pub const Identity = struct {
    reference_count: u64,
    build_id: []const u8,
    tables: Tables,
};

/// The stamp of a blob of `identity` - another tree's, in a test. The id may
/// be the one `out` holds now (a blob restamped in place: splitStamp's
/// build_id points into its stamp), so it is copied out first.
pub fn writeStampOf(out: *[stamp_len]u8, identity: Identity) void {
    var id: [build_id_len]u8 = @splat(0);
    const n = @min(identity.build_id.len, build_id_len);
    @memcpy(id[0..n], identity.build_id[0..n]);
    out[0..build_id_len].* = id;
    const tables = out[build_id_len..][0..tables_len];
    std.mem.writeInt(u64, tables[0..8], identity.tables.constructs, .little);
    std.mem.writeInt(u64, tables[8..16], identity.tables.constructs_count, .little);
    std.mem.writeInt(u64, tables[16..24], identity.tables.templates, .little);
    std.mem.writeInt(u64, tables[24..32], identity.tables.references, .little);
    @memcpy(out[build_id_len + tables_len ..][0..stamp_magic.len], stamp_magic);
    std.mem.writeInt(u64, out[build_id_len + tables_len + stamp_magic.len ..][0..8], identity.reference_count, .little);
}

/// Why a stamped blob cannot be restored here, or `.none`: the first of
/// its differences, in this order.
pub const Mismatch = enum {
    none,
    /// CRANESNP or CRANESN2: it cannot name its tables.
    old_stamp,
    other_engine_build,
    /// interface_bindings.constructs differs: every construct after the
    /// first difference would be built as another one.
    other_constructs,
    /// The snapshot templates or what they hold differ.
    other_templates,
    /// Another number of external references.
    other_references,
    /// As many external references, in another layout: every callback after
    /// the first difference would be another one.
    other_reference_layout,
};

/// This build's identity, with the reference count `runtime_count` and the
/// engine build `runtime_build_id` (what the caller registered and is).
pub fn identityHere(runtime_count: usize, runtime_build_id: []const u8) Identity {
    return .{ .reference_count = runtime_count, .build_id = runtime_build_id, .tables = tablesHere() };
}

/// Whether a stamped blob was made by this engine build (`runtime_build_id`)
/// against a table of `runtime_count` from this build's tables, and if not,
/// why.
pub fn mismatch(stamped: Stamped, runtime_count: usize, runtime_build_id: []const u8) Mismatch {
    return mismatchWith(stamped, identityHere(runtime_count, runtime_build_id));
}

/// Whether a stamped blob is of identity `here`, and if not, the first
/// difference (`Mismatch`).
pub fn mismatchWith(stamped: Stamped, here: Identity) Mismatch {
    if (stamped.old) return .old_stamp;
    const ours = here.build_id[0..@min(here.build_id.len, build_id_len)];
    if (!std.mem.eql(u8, stamped.build_id, ours)) return .other_engine_build;
    if (stamped.tables.constructs != here.tables.constructs or stamped.tables.constructs_count != here.tables.constructs_count) return .other_constructs;
    if (stamped.tables.templates != here.tables.templates) return .other_templates;
    if (stamped.reference_count != here.reference_count) return .other_references;
    if (stamped.tables.references != here.tables.references) return .other_reference_layout;
    return .none;
}

/// Whether a stamped blob can be restored here.
pub fn stampMatches(stamped: Stamped, runtime_count: usize, runtime_build_id: []const u8) bool {
    return mismatch(stamped, runtime_count, runtime_build_id) == .none;
}

/// Say why the blob is not used - the table that differs, with both
/// counts and digests, or both engine builds - and that the process starts
/// without it (slower). A test build's own snapshot refused fails its
/// start instead (browser process.zig).
pub fn warnRefused(stamped: Stamped, runtime_count: usize, runtime_build_id: []const u8) void {
    var buffer: [512]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buffer);
    writeRefusal(&w, stamped, identityHere(runtime_count, runtime_build_id)) catch {};
    if (w.end == 0) return;
    std.log.warn("{s}; not using it - starting without a snapshot", .{w.buffered()});
}

/// Why `stamped` is refused here, in words: nothing when it is not.
pub fn writeRefusal(w: *std.Io.Writer, stamped: Stamped, here: Identity) std.Io.Writer.Error!void {
    switch (mismatchWith(stamped, here)) {
        .none => {},
        .old_stamp => try w.writeAll("the snapshot was made by an older Crane build (its stamp names none of the tables it addresses by position)"),
        .other_engine_build => try w.print("the snapshot was made by another build of the engine (V8 archives {s}), not this one's ({s}) - V8 would abort on it", .{ if (stamped.build_id.len > 0) stamped.build_id else "unknown", here.build_id }),
        .other_constructs => try w.print("the snapshot was made from another constructs table (interface_bindings.constructs: {d} entries, digest {x:0>16}; this build: {d} entries, digest {x:0>16}) - its Window would build the wrong interface objects", .{ stamped.tables.constructs_count, stamped.tables.constructs, here.tables.constructs_count, here.tables.constructs }),
        .other_templates => try w.print("the snapshot was made from other snapshot templates (EventTarget and Window's member tables or the global's internal fields: digest {x:0>16}; this build: {x:0>16})", .{ stamped.tables.templates, here.tables.templates }),
        .other_references => try w.print("the snapshot was made against {d} external references and this build has {d}", .{ stamped.reference_count, here.reference_count }),
        .other_reference_layout => try w.print("the snapshot was made against another layout of its {d} external references (digest {x:0>16}; this build: {x:0>16}) - its callbacks would be other functions", .{ stamped.reference_count, stamped.tables.references, here.tables.references }),
    }
}

const Fnv = std.hash.Fnv1a_64;

/// The digest of a constructs table (interface_bindings.Construct entries,
/// or any with `name`, `exposure` and `secure`): its length, then each entry
/// in order - its name, the globals that expose it by scope name, and
/// whether only a secure context does. An entry added, removed, moved or
/// exposed elsewhere changes it.
pub fn constructsDigest(comptime table: anytype) u64 {
    comptime {
        @setEvalBranchQuota(50_000_000);
        var h = foldInt(Fnv.init(), table.len);
        for (table) |entry| {
            h = foldBytes(h, entry.name);
            for (std.enums.values(@TypeOf(entry.exposure).Key)) |scope| {
                if (entry.exposure.contains(scope)) h = foldBytes(h, @tagName(scope));
            }
            h = foldTag(h, if (entry.secure) 's' else '-');
        }
        return h.final();
    }
}

/// The digest of the templates attached to the isolate snapshot, named in
/// AddData order: each name and its interface's generated member tables
/// (`Meta`, folded by `foldValue`), then the global's internal field count.
pub fn templatesDigest(comptime names: anytype) u64 {
    comptime {
        @setEvalBranchQuota(50_000_000);
        var h = foldInt(Fnv.init(), names.len);
        for (names) |name| {
            h = foldBytes(h, name);
            const Meta = @field(interfaces, name).Meta;
            for (@typeInfo(Meta).@"struct".decl_names) |decl| h = foldValue(foldBytes(h, decl), @field(Meta, decl));
        }
        var out = foldInt(h, @intCast(interface_mod.GLOBAL_INTERNAL_FIELD_COUNT));
        return out.final();
    }
}

fn foldTag(h: Fnv, tag: u8) Fnv {
    var out = h;
    out.update(&.{tag});
    return out;
}

fn foldInt(h: Fnv, n: u64) Fnv {
    var out = h;
    var bytes: [8]u8 = undefined;
    std.mem.writeInt(u64, &bytes, n, .little);
    out.update(&bytes);
    return out;
}

fn foldBytes(h: Fnv, bytes: []const u8) Fnv {
    var out = foldInt(h, bytes.len);
    out.update(bytes);
    return out;
}

/// Fold a comptime value of a generated member table - strings, numbers,
/// booleans, enum literals, null, and tuples, structs and arrays of them -
/// with its shape. A type folds as its kind only: a Meta names its parent's
/// and its mixins' types, whose member tables are their own.
fn foldValue(comptime h: Fnv, comptime value: anytype) Fnv {
    const T = @TypeOf(value);
    switch (@typeInfo(T)) {
        .type => return foldTag(h, 't'),
        .void, .null => return foldTag(h, 'n'),
        .bool => return foldTag(h, if (value) 'T' else 'F'),
        .int, .comptime_int, .float, .comptime_float => return foldBytes(foldTag(h, 'i'), std.fmt.comptimePrint("{d}", .{value})),
        .enum_literal, .@"enum" => return foldBytes(foldTag(h, 'e'), @tagName(value)),
        .optional => return if (value) |inner| foldValue(foldTag(h, 'o'), inner) else foldTag(h, 'n'),
        .pointer => |p| {
            if (p.size == .slice and p.child == u8) return foldBytes(foldTag(h, 'x'), value);
            if (p.size == .slice) {
                var out = foldInt(foldTag(h, 'l'), value.len);
                for (value) |item| out = foldValue(out, item);
                return out;
            }
            if (p.size == .one) {
                if (@typeInfo(p.child) == .array and @typeInfo(p.child).array.child == u8) return foldBytes(foldTag(h, 'x'), value);
                return foldValue(h, value.*);
            }
            return foldTag(h, 'p');
        },
        .array => {
            var out = foldInt(foldTag(h, 'a'), value.len);
            for (value) |item| out = foldValue(out, item);
            return out;
        },
        .@"struct" => |s| {
            var out = foldInt(foldTag(h, 'r'), s.field_names.len);
            for (s.field_names) |field| out = foldValue(foldBytes(out, field), @field(value, field));
            return out;
        },
        .@"fn" => return foldTag(h, 'f'),
        else => return foldBytes(foldTag(h, '?'), @typeName(T)),
    }
}

/// Initialize V8 from a snapshot if available, otherwise fall back to fresh initialization.
///
/// This is the main entry point for V8 initialization. It:
/// 1. Tries to load from embedded snapshot (if provided)
/// 2. Falls back to loading from file (if snapshot_path provided)
/// 3. Falls back to creating a fresh isolate if no snapshot available
///
/// The caller is responsible for disposing the isolate and context.
pub fn initializeV8(allocator: std.mem.Allocator, options: InitOptions) !InitResult {
    const start_time = clock.monotonicMillis();

    // Try embedded snapshot first
    if (options.embedded_snapshot) |snapshot_data| {
        if (try initFromSnapshotData(snapshot_data, options.log_performance)) |result| {
            const elapsed = clock.monotonicMillis() - start_time;
            return .{
                .isolate = result.isolate,
                .context = result.context,
                .used_snapshot = true,
                .startup_time_ms = elapsed,
            };
        }
    }

    // Try loading from file
    if (options.snapshot_path) |path| {
        if (try initFromSnapshotFile(allocator, path, options.log_performance)) |result| {
            const elapsed = clock.monotonicMillis() - start_time;
            return .{
                .isolate = result.isolate,
                .context = result.context,
                .used_snapshot = true,
                .startup_time_ms = elapsed,
            };
        }
    }

    // Fall back to fresh initialization (no interfaces registered)

    const isolate = ffi.v8_Isolate_New() orelse return error.IsolateCreationFailed;
    errdefer ffi.v8_Isolate_Dispose(isolate);

    ffi.v8_Isolate_Enter(isolate);
    errdefer ffi.v8_Isolate_Exit(isolate);

    const context = ffi.v8_Context_New(isolate) orelse {
        ffi.v8_Isolate_Exit(isolate);
        return error.ContextCreationFailed;
    };

    const elapsed = clock.monotonicMillis() - start_time;

    return .{
        .isolate = isolate,
        .context = context,
        .used_snapshot = false,
        .startup_time_ms = elapsed,
    };
}

/// Internal result for snapshot initialization (before timing)
const SnapshotResult = struct {
    isolate: *ffi.Isolate,
    context: *ffi.Context,
};

/// Try to initialize from in-memory snapshot data
fn initFromSnapshotData(stamped_data: []const u8, log_performance: bool) !?SnapshotResult {
    // A blob this build's generator did not make is not restored at all.
    // Warned whatever `log_performance` says: the fallback is a slower mode.
    const stamped = splitStamp(stamped_data) orelse {
        std.log.warn("snapshot carries no build stamp - not made by this build's snapshot generator; not using it", .{});
        return null;
    };
    const data = stamped.blob;

    // === Snapshot Validation ===
    // Validate snapshot data thoroughly before attempting to load.
    // This helps provide clear error messages and fail fast.

    // Step 1: Basic size check
    if (data.len < 8) {
        if (log_performance) {
            std.log.warn("Snapshot validation failed: data too small ({d} bytes, minimum 8)", .{data.len});
        }
        return null;
    }

    // Step 2: Check if snapshot data is valid (V8's internal validation)
    const is_valid = ffi.v8_Snapshot_IsValid(data.ptr, @intCast(data.len));
    if (!is_valid) {
        if (log_performance) {
            std.log.warn("Snapshot validation failed: v8_Snapshot_IsValid returned false", .{});
            std.log.warn("  This usually means the snapshot is corrupted or was created with an incompatible V8 version", .{});
        }
        return null;
    }

    // Step 3: Check if the snapshot can be rehashed (required for cross-isolate loading)
    const can_rehash = ffi.v8_Snapshot_CanBeRehashed(data.ptr, @intCast(data.len));
    _ = can_rehash; // Validation check only

    // Register and use external references - REQUIRED for V8 snapshot context restoration.
    // External references must be registered in the SAME ORDER as during snapshot creation.
    // This allows V8 to resolve callback function pointers when restoring context.
    //
    // IMPORTANT: The hash of external references differs between binaries because function
    // pointers have different addresses in each binary. What matters is:
    // 1. The COUNT must be the same (11168)
    // 2. The ORDER must be the same (alphabetical by interface name)
    //
    // V8 uses indices into the external references array, not actual addresses.
    // As long as the order is deterministic, snapshots work correctly.
    const external_refs = @import("external_references.zig");
    external_refs.registerAllExternalReferences();
    const stats = external_refs.getExternalReferenceStats();
    if (!stampMatches(stamped, stats.count, build_id)) {
        warnRefused(stamped, stats.count, build_id);
        return null;
    }
    const refs_ptr: ?[*]const isize = external_refs.getRuntimeExternalReferencesPtr();

    // NOTE: V8 flags (--hash-seed=0, --predictable, --no-random-gc) MUST be set
    // BEFORE v8_Platform_Initialize() is called, not here.
    // Use initializePlatformForSnapshots() or set flags manually before platform init.
    // Setting flags here is too late - the platform has already been initialized.
    //
    // If you're seeing "rehashability" assertion failures, ensure you're using
    // initializePlatformForSnapshots() instead of v8_Platform_Initialize() directly.

    // Create isolate from snapshot
    const isolate = ffi.v8_Isolate_NewFromSnapshot(
        data.ptr,
        @intCast(data.len),
        refs_ptr,
    ) orelse {
        if (log_performance) {
            std.log.warn("Failed to create isolate from snapshot, falling back", .{});
        }
        return null;
    };
    errdefer ffi.v8_Isolate_Dispose(isolate);

    ffi.v8_Isolate_Enter(isolate);
    errdefer ffi.v8_Isolate_Exit(isolate);

    // Create a context from the snapshot using Context::FromSnapshot(isolate, 0).
    // This retrieves the indexed context that was added via AddContext() during
    // snapshot creation. This is the proper way to restore context state from snapshot.
    //
    // IMPORTANT: The snapshot generator MUST add a context at index 0 using
    // v8_SnapshotCreator_CreateAndAddContext() for this to work.
    //
    // This gives us:
    // - Fast isolate startup (~2ms vs ~40ms) from snapshot's pre-compiled builtins
    // - Context from the snapshot (currently V8 builtins, will contain WebIDL interfaces later)
    const context = ffi.v8_Context_NewFromSnapshot(isolate) orelse {
        if (log_performance) {
            std.log.warn("Failed to create context from snapshot (Context::FromSnapshot failed)", .{});
            std.log.warn("  This usually means no indexed context was added during snapshot creation", .{});
            std.log.warn("  Ensure snapshot generator uses v8_SnapshotCreator_CreateAndAddContext()", .{});
        }
        ffi.v8_Isolate_Exit(isolate);
        return null;
    };

    return .{
        .isolate = isolate,
        .context = context,
    };
}

/// Try to initialize from a snapshot file
fn initFromSnapshotFile(allocator: std.mem.Allocator, path: []const u8, _: bool) !?SnapshotResult {

    // Try to open and read the snapshot file
    const io = host.io();
    const file = host.cwd().openFile(io, path, .{}) catch {
        return null;
    };
    defer file.close(io);

    // Get file size and read data
    const stat = file.stat(io) catch {
        return null;
    };

    const snapshot_data = allocator.alloc(u8, stat.size) catch {
        return null;
    };
    // Track the snapshot data for cleanup when the runtime is deinitialized.
    // V8 keeps a reference to the snapshot data for lazy deserialization,
    // so the data must remain valid for the entire lifetime of the isolate.
    // We free it in cleanupSnapshotData() which is called during runtime shutdown.
    tracked_snapshot_data = snapshot_data;
    tracked_snapshot_allocator = allocator;

    const bytes_read = file.readPositionalAll(io, snapshot_data, 0) catch {
        return null;
    };

    if (bytes_read != stat.size) {
        return null;
    }

    return initFromSnapshotData(snapshot_data, false);
}

/// Register all external references for snapshot loading
///
/// This MUST be called before attempting to load a snapshot.
/// The external references must match the order used when creating the snapshot.
///
/// IMPORTANT: This now uses the centralized registerAllExternalReferences()
/// from external_references.zig which registers ALL callbacks in deterministic
/// order, including all interface callbacks.
pub fn registerExternalReferences() void {
    // Use the centralized external reference registration
    // This ensures the same order at snapshot creation and loading time
    ext_refs.registerAllExternalReferences();
}

/// Snapshot validation result with detailed diagnostics
pub const SnapshotValidation = struct {
    is_valid: bool,
    can_rehash: bool,
    size: usize,
    error_message: ?[]const u8,

    pub fn isUsable(self: SnapshotValidation) bool {
        return self.is_valid and self.can_rehash;
    }
};

/// Validate snapshot data without attempting to load it.
/// Use this to check if a snapshot is valid before loading.
///
/// Returns detailed validation results including:
/// - is_valid: Whether V8 considers the snapshot data valid
/// - can_rehash: Whether the snapshot can be loaded with different hash seeds
/// - error_message: Description of any validation failure
pub fn validateSnapshotData(stamped_data: []const u8) SnapshotValidation {
    const stamped = splitStamp(stamped_data) orelse return .{
        .is_valid = false,
        .can_rehash = false,
        .size = stamped_data.len,
        .error_message = "Snapshot carries no build stamp (not made by this build's snapshot generator)",
    };
    const data = stamped.blob;
    if (data.len < 8) {
        return .{
            .is_valid = false,
            .can_rehash = false,
            .size = data.len,
            .error_message = "Snapshot data too small (minimum 8 bytes required)",
        };
    }

    const is_valid = ffi.v8_Snapshot_IsValid(data.ptr, @intCast(data.len));
    if (!is_valid) {
        return .{
            .is_valid = false,
            .can_rehash = false,
            .size = data.len,
            .error_message = "Snapshot data is invalid or corrupted",
        };
    }

    const can_rehash = ffi.v8_Snapshot_CanBeRehashed(data.ptr, @intCast(data.len));
    return .{
        .is_valid = true,
        .can_rehash = can_rehash,
        .size = stamped_data.len,
        .error_message = if (!can_rehash) "Snapshot not rehashable - requires matching hash seed" else null,
    };
}

/// Check if a valid snapshot file exists at the given path
pub fn hasValidSnapshot(allocator: std.mem.Allocator, path: []const u8) bool {
    const io = host.io();
    const file = host.cwd().openFile(io, path, .{}) catch return false;
    defer file.close(io);

    const stat = file.stat(io) catch return false;
    if (stat.size < 8) return false; // Too small to be valid

    const data = allocator.alloc(u8, stat.size) catch return false;
    defer allocator.free(data);

    const bytes_read = file.readPositionalAll(io, data, 0) catch return false;
    if (bytes_read != stat.size) return false;

    const stamped = splitStamp(data) orelse return false;
    return ffi.v8_Snapshot_IsValid(stamped.blob.ptr, @intCast(stamped.blob.len));
}

/// Clean up snapshot data that was allocated during initialization.
/// This should be called during runtime shutdown, AFTER the V8 isolate is disposed.
/// V8 requires the snapshot data to remain valid for the isolate's entire lifetime,
/// so this must only be called after all V8 resources have been cleaned up.
pub fn cleanupSnapshotData() void {
    if (tracked_snapshot_data) |data| {
        if (tracked_snapshot_allocator) |allocator| {
            allocator.free(data);
        }
        tracked_snapshot_data = null;
        tracked_snapshot_allocator = null;
    }
}
