//! V8 External References Registry for Snapshot Support
//!
//! This module collects all FunctionCallback pointers used by V8 interface bindings.
//! These external references are REQUIRED for V8 snapshots to work correctly.
//!
//! ## Background
//!
//! When V8 creates a snapshot, it serializes the heap including all FunctionTemplates.
//! These templates contain pointers to C++ callback functions. When loading a snapshot,
//! V8 needs to know where these callback functions are located in memory.
//!
//! The external references array tells V8: "These are all the native function pointers
//! that may be referenced from the snapshot. Use this array to resolve them."
//!
//! ## Critical Requirement: Deterministic Ordering
//!
//! The external references array MUST:
//! 1. Contain ALL callback pointers used in interface bindings
//! 2. Be in the SAME ORDER at snapshot creation and loading time
//! 3. Be null-terminated
//!
//! If any callback is missing or in a different order, V8 will crash when loading
//! the snapshot because it cannot resolve the callback addresses.
//!
//! ## Determinism Guarantees
//!
//! This implementation provides deterministic ordering through:
//!
//! 1. **Interface Order**: Interfaces are processed in declaration order from the
//!    `interfaces` module, which is alphabetical (as defined in root.zig).
//!
//! 2. **Callback Order**: Within each interface, callbacks are registered in a
//!    fixed order: constructor → property getters → property setters → methods →
//!    static methods → iterator callbacks → property handlers.
//!
//! 3. **Fixed Prefix**: Core callbacks (async iterators, Zig callbacks, Intl, etc.)
//!    are always registered first in a fixed order.
//!
//! The resulting array has ~11,168 callbacks for ~1,099 interfaces, consistently
//! ordered across builds.
//!
//! ## Hash Verification
//!
//! Use `computeExternalReferenceHash()` to compute a hash of the external reference
//! array for debugging. Note that the hash will differ between binaries (snapshot
//! generator vs. runtime) because function pointers have different addresses.
//! However, the ORDER is deterministic, which is what V8 requires.
//!
//! ## Usage
//!
//! When creating a snapshot:
//! ```zig
//! external_references.registerAllExternalReferences();
//! const refs = external_references.getRuntimeExternalReferencesPtr();
//! const creator = v8.v8_SnapshotCreator_New(refs);
//! ```
//!
//! When loading a snapshot:
//! ```zig
//! external_references.registerAllExternalReferences();
//! const refs = external_references.getRuntimeExternalReferencesPtr();
//! const isolate = v8.v8_Isolate_NewFromSnapshot(data, size, refs);
//! ```

const std = @import("std");
const v8 = @import("ffi.zig");

/// Maximum number of external references we can collect
/// This needs to be large enough for all interfaces * (methods + properties + callbacks)
/// Estimate: ~1200 interfaces * ~20 callbacks each = ~24000 callbacks
/// Plus namespaces, iterators, etc. = ~30000 total
const MAX_EXTERNAL_REFS = 50000;

/// A single external reference entry
pub const ExternalRef = struct {
    ptr: isize,
    name: []const u8 = "", // For debugging
};

/// The process's external reference table, null-terminated at
/// `runtime_registration.count`: what V8 resolves a snapshot's callbacks against, by
/// index. Filled by `registerAllExternalReferences` - the engine's start
/// (protocol_agents.initializeEngine, through usableSnapshot) or the snapshot
/// generator - while no isolate exists, and only read after: every isolate
/// is made with a pointer to it (V8's CreateParams::external_references,
/// "must outlive the isolate"). It was written on every isolate's creation
/// too (the terminator, from whichever thread made the isolate); the
/// terminator is now written with each registration.
// process-wide: V8's external reference table - one per process, because the process's one snapshot names every callback by its index in it and every isolate restores against it; written only by the engine's start (or the snapshot generator) while no isolate exists, read-only while any isolate lives.
var runtime_refs: [MAX_EXTERNAL_REFS]isize = @as([MAX_EXTERNAL_REFS]isize, @splat(0));
// process-wide: the length of V8's external reference table (runtime_refs) and the digest of its layout; written with it by the engine's start while no isolate exists, read-only after.
var runtime_registration: Registration = .{};

/// How far the table is filled, and who filled it: its length, and a
/// digest of its LAYOUT - each registrant's name and kind with the length
/// at which it began (`setRegistrationContext`), never an address, which
/// differs between build modes (identical functions merged). A snapshot is
/// stamped with the layout it was made against and restored only against
/// the same one (snapshot_loader.zig `Tables.references`): with the same
/// length, an interface that registers one callback more and another one
/// less moves every index between them, and V8 would wire each of those
/// callbacks to its neighbour (lane snapstamp1, GitHub #105).
pub const Registration = struct {
    count: usize = 0,
    /// FNV-1a 64 over the registrants so far (`layoutDigest` adds the
    /// final length).
    layout: u64 = layout_seed,

    const layout_seed = std.hash.Fnv1a_64.init().value;

    /// The layout's digest with the table's final length folded in.
    pub fn layoutDigest(self: Registration) u64 {
        var h: std.hash.Fnv1a_64 = .{ .value = self.layout };
        foldCount(&h, self.count);
        return h.final();
    }

    /// A registrant begins at the table's current length.
    pub fn begin(self: *Registration, name: []const u8, kind: RegistrationContextType) void {
        var h: std.hash.Fnv1a_64 = .{ .value = self.layout };
        foldCount(&h, name.len);
        h.update(name);
        const kind_byte: u8 = @backingInt(kind);
        h.update(&.{kind_byte});
        foldCount(&h, self.count);
        self.layout = h.final();
    }

    fn foldCount(h: *std.hash.Fnv1a_64, n: usize) void {
        var bytes: [8]u8 = undefined;
        std.mem.writeInt(u64, &bytes, n, .little);
        h.update(&bytes);
    }
};

/// Register a callback at runtime
///
/// This is used when callbacks cannot be collected at comptime.
/// Must be called before snapshot creation.
pub fn registerCallbackRuntime(callback: v8.FunctionCallback) void {
    registerPointer(@intFromPtr(callback));
}

/// Register any pointer as an external reference
///
/// This is the generic version that accepts any pointer type.
/// Use this for non-FunctionCallback callbacks (e.g., NamedPropertyCallback).
///
/// Every registration takes the next index, a repeated address included. A
/// snapshot names a callback by its index, so the table must have the same
/// entries in the same order at generation and at load whatever the build
/// mode - and which callbacks share an address IS mode-dependent: an
/// optimized build merges identical functions. V8 expects that and keeps the
/// first index of a repeated address ("This can happen due to ICF. See
/// http://crbug.com/726896.", src/codegen/external-reference-encoder.cc).
/// Dropping repeats here made a ReleaseSafe table 8,287 entries long against
/// the Debug generator's 11,465, so ReleaseSafe runners never restored the
/// snapshot.
pub fn registerPointer(ptr: usize) void {
    const ptr_value: isize = @intCast(ptr);

    // One slot stays for the terminator.
    if (runtime_registration.count + 1 >= MAX_EXTERNAL_REFS) {
        std.debug.panic("Too many external references - increase MAX_EXTERNAL_REFS", .{});
    }

    runtime_refs[runtime_registration.count] = ptr_value;
    runtime_registration.count += 1;
    runtime_refs[runtime_registration.count] = 0; // null-terminate
}

/// Register a callback at comptime
///
/// Returns the callback unchanged but records it for later collection.
/// This is designed to be used inline in V8Interface:
/// ```zig
/// const callback = ext_refs.comptimeRegister(myCallback, "MyInterface.myMethod");
/// ```
pub inline fn comptimeRegister(
    comptime callback: v8.FunctionCallback,
    comptime _: []const u8, // name for debugging
) v8.FunctionCallback {
    // At comptime, we just return the callback
    // The actual collection happens via collectInterfaceCallbacks
    return callback;
}

/// Get the current count of runtime-registered references
pub fn getRuntimeCount() usize {
    return runtime_registration.count;
}

/// Get runtime external references array (null-terminated). Reads only:
/// the table is terminated as it is filled.
pub fn getRuntimeExternalReferences() []const isize {
    return runtime_refs[0 .. runtime_registration.count + 1];
}

/// Get a raw pointer to runtime external references (null-terminated).
/// Reads only - every isolate's creation asks for it, from any thread.
pub fn getRuntimeExternalReferencesPtr() [*]const isize {
    return &runtime_refs;
}

/// Empty the table, before it is filled again (the engine's start, with no
/// isolate alive).
pub fn clearRuntimeReferences() void {
    runtime_registration = .{};
    runtime_refs[0] = 0;
}

/// Verify that a callback is registered at runtime
pub fn isRegisteredRuntime(callback: v8.FunctionCallback) bool {
    const ptr_value: isize = @intCast(@intFromPtr(callback));
    for (runtime_refs[0..runtime_registration.count]) |ref| {
        if (ref == ptr_value) return true;
    }
    return false;
}

/// Registration context types for manifest tracking
pub const RegistrationContextType = enum {
    interface_constructor,
    interface_property_getter,
    interface_property_setter,
    interface_method,
    interface_static_method,
    interface_indexed_getter,
    interface_indexed_setter,
    interface_indexed_property,
    interface_named_getter,
    interface_named_setter,
    interface_named_property,
    interface_iterator,
    namespace_method,
    namespace_property_getter,
    /// One of the fixed groups registerAllExternalReferences registers
    /// before the interfaces (v8_wrapper.cpp's callbacks, the context
    /// manager's, ...), named by its source.
    group,
};

/// Say that the callbacks registered next are `name`'s, of `kind`: the
/// table's layout (`Registration`) records each registrant with the length
/// at which it began. Every interface's registration says so at its
/// constructor and at each change of kind (interface.zig
/// registerExternalReferences), and so do the namespaces and the fixed
/// groups (`registerAllExternalReferences`).
pub fn setRegistrationContext(name: []const u8, kind: RegistrationContextType) void {
    runtime_registration.begin(name, kind);
}

// ============================================================================
// Comptime Collection - Deterministic External Reference Collection
// ============================================================================
//
// V8 snapshots require that external references (callback pointers) be provided
// in the EXACT same order at snapshot creation and loading time.
//
// This module collects ALL callbacks at comptime in deterministic alphabetical
// order by:
// 1. Sorting interface names alphabetically
// 2. For each interface, collecting callbacks in deterministic order:
//    - Constructor callback
//    - Property getters (alphabetical)
//    - Property setters (alphabetical)
//    - Methods (alphabetical)
//    - Static methods (alphabetical)
//    - Iterator callbacks (if applicable)
//    - Property handlers (if applicable)
//
// The result is a comptime-known array that can be used at both snapshot
// creation and loading time.

/// Register all external references for all interfaces at runtime.
/// This MUST be called before snapshot creation or loading.
/// Uses runtime registration but iterates in deterministic order.
pub fn registerAllInterfaceCallbacks() void {
    @setEvalBranchQuota(50_000_000);
    const interface_bindings = @import("interface_bindings.zig");
    const interfaces = @import("interfaces");
    const V8Interface = @import("interface.zig").V8Interface;

    // Get all interface declarations - these are already in declaration order
    // which is deterministic (alphabetical in root.zig)
    const decls = zig017DeclsOf(@typeInfo(interfaces).@"struct".decl_names);

    // Register callbacks for each interface in order
    inline for (decls) |decl| {
        // Skip interfaces in the skip list
        if (comptime interface_bindings.shouldSkipInterface(decl.name)) continue;

        const InterfaceType = @field(interfaces, decl.name);

        // Only process types that have Meta (actual interfaces)
        if (@typeInfo(InterfaceType) == .@"struct" and @hasDecl(InterfaceType, "Meta")) {
            // Skip mixin interfaces - they don't have their own callbacks
            const is_mixin = comptime blk: {
                const Meta = InterfaceType.Meta;
                if (@hasDecl(Meta, "is_mixin")) {
                    break :blk Meta.is_mixin;
                }
                break :blk false;
            };
            if (is_mixin) continue;

            // Register all callbacks for this interface
            V8Interface(InterfaceType).registerExternalReferences();
        }
    }
}

/// Register all external references required for V8 snapshot support.
/// This includes:
/// 1. C++ callbacks from v8_wrapper.cpp
/// 2. Zig callbacks for streams/promises
/// 3. Intl callbacks
/// 4. All interface callbacks (in deterministic order)
/// 5. Namespace callbacks
/// 6. Window properties callbacks
/// 7. Context manager callbacks
pub fn registerAllExternalReferences() void {
    // Clear any previous registrations to ensure clean state
    clearRuntimeReferences();

    // Register C++ callbacks from v8_wrapper.cpp
    // These MUST be registered first and in a fixed order
    setRegistrationContext("v8_wrapper.cpp", .group);
    registerCallbackRuntime(v8.v8_GetAsyncIteratorNextCallback());
    registerCallbackRuntime(v8.v8_GetAsyncIteratorReturnCallback());
    registerCallbackRuntime(v8.v8_GetAsyncIteratorSelfCallback());

    // Register Zig callbacks used by streams and promise handlers
    const zig_callbacks = @import("zig_callbacks.zig");
    setRegistrationContext("zig_callbacks.zig", .group);
    registerCallbackRuntime(zig_callbacks.genericZigCallback);

    // Register window properties callbacks
    const window_properties = @import("window_properties.zig");
    setRegistrationContext("window_properties.zig", .group);
    window_properties.registerExternalReferences();

    // Register context manager callbacks
    const context_manager = @import("context_manager.zig");
    setRegistrationContext("context_manager.zig", .group);
    context_manager.registerExternalReferences();
    // The cross-origin access check and interceptors on the Window and
    // Location templates (cross_origin.zig).
    setRegistrationContext("cross_origin.zig", .group);
    @import("cross_origin.zig").registerExternalReferences();

    // Register the legacy factory functions (Image, Audio, Option)
    setRegistrationContext("legacy_factory_functions.zig", .group);
    @import("legacy_factory_functions.zig").registerExternalReferences();
    // The exposed constructs' lazy getter: the snapshot's Window template
    // carries one lazy data property per construct (lane tmpl1).
    setRegistrationContext("global_constructor_handler.zig", .group);
    @import("global_constructor_handler.zig").registerExternalReferences();

    // Register all interface callbacks in deterministic order
    registerAllInterfaceCallbacks();

    // Register namespace callbacks
    registerAllNamespaceCallbacks();
}

/// Register callbacks for all namespaces
fn registerAllNamespaceCallbacks() void {
    @setEvalBranchQuota(10_000_000);
    const V8Namespace = @import("namespace.zig").V8Namespace;

    // Import namespaces module if available
    // Note: This is done conditionally since namespaces may not always be available
    if (@hasDecl(@import("root"), "namespaces")) {
        const namespaces = @import("root").namespaces;
        const ns_decls = zig017DeclsOf(@typeInfo(namespaces).@"struct".decl_names);

        inline for (ns_decls) |decl| {
            const NamespaceType = @field(namespaces, decl.name);
            if (@typeInfo(NamespaceType) == .@"struct" and @hasDecl(NamespaceType, "Meta")) {
                setRegistrationContext(decl.name, .namespace_method);
                V8Namespace(NamespaceType).registerExternalReferences();
            }
        }
    }
}

/// The digest of the table's layout so far (`Registration.layoutDigest`):
/// what a snapshot's stamp carries, without hashing the addresses.
pub fn getLayoutDigest() u64 {
    return runtime_registration.layoutDigest();
}

/// Get the count of registered external references
pub fn getExternalReferenceCount() usize {
    return runtime_registration.count;
}

/// Compute a hash of the external reference array for determinism verification.
///
/// This hash can be used to verify that snapshot creation and loading use
/// the EXACT same set of external references in the EXACT same order.
///
/// Returns a 64-bit hash computed from all registered external references.
/// The hash is order-dependent - same references in different order = different hash.
///
/// Usage:
/// 1. During snapshot creation: log/store the hash
/// 2. During snapshot loading: compute hash and compare
/// 3. If hashes differ, the snapshot may crash when V8 tries to resolve callbacks
pub fn computeExternalReferenceHash() u64 {
    // Use FNV-1a hash for simplicity and determinism
    // This is fast, order-dependent, and provides good distribution
    var hash: u64 = 0xcbf29ce484222325; // FNV offset basis

    for (runtime_refs[0..runtime_registration.count]) |ref| {
        // FNV-1a: XOR then multiply
        const ref_bytes: [8]u8 = @bitCast(@as(i64, ref));
        for (ref_bytes) |byte| {
            hash ^= byte;
            hash *%= 0x100000001b3; // FNV prime
        }
    }

    return hash;
}

/// Get external reference statistics for debugging
pub const ExternalRefStats = struct {
    count: usize,
    /// Of the addresses: this binary's alone (`computeExternalReferenceHash`).
    hash: u64,
    /// Of the layout: the same for every build of the same source
    /// (`Registration.layoutDigest`), which a snapshot's stamp carries.
    layout: u64,
};

pub fn getExternalReferenceStats() ExternalRefStats {
    return .{
        .count = runtime_registration.count,
        .hash = computeExternalReferenceHash(),
        .layout = runtime_registration.layoutDigest(),
    };
}

// ============================================================================
// Tests
// ============================================================================

// Zig 0.17 compat: Zig 0.17's @typeInfo is struct-of-arrays. These rebuild 0.16's lists
// (comptime-only element types, so every call is evaluated at comptime).
const Zig017Param = struct { type: ?type, is_generic: bool, is_noalias: bool };
fn zig017ParamsOf(comptime info: @import("std").builtin.Type.Fn) [info.param_types.len]Zig017Param {
    var out: [info.param_types.len]Zig017Param = undefined;
    for (info.param_types, info.param_attrs, 0..) |t, a, i| out[i] = .{ .type = t, .is_generic = t == null, .is_noalias = a.@"noalias" };
    return out;
}
const Zig017Decl = struct { name: [:0]const u8, comptime_only: type = void };
fn zig017DeclsOf(comptime names: []const [:0]const u8) [names.len]Zig017Decl {
    var out: [names.len]Zig017Decl = undefined;
    for (names, 0..) |n, i| out[i] = .{ .name = n };
    return out;
}
