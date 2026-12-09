//! Generated from: saa-non-cookie-storage.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const StorageAccessHandleImpl = @import("impls").StorageAccessHandle;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const LockManager = @import("interfaces").LockManager;
const FileSystemDirectoryHandle = @import("interfaces").FileSystemDirectoryHandle;
const CacheStorage = @import("interfaces").CacheStorage;
const SharedWorker = @import("interfaces").SharedWorker;
const IDBFactory = @import("interfaces").IDBFactory;
const DOMStringOrSharedWorkerOptions = @import("typedefs").DOMStringOrSharedWorkerOptions;
const BlobOrMediaSource = @import("typedefs").BlobOrMediaSource;
const StorageEstimate = @import("dictionaries").StorageEstimate;
const USVString = @import("typedefs").USVString;
const Storage = @import("interfaces").Storage;
const BroadcastChannel = @import("interfaces").BroadcastChannel;
const DOMString = @import("typedefs").DOMString;

pub const StorageAccessHandle = struct {
    pub const Meta = struct {
        pub const name = "StorageAccessHandle";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("StorageAccessHandle", implemented, .{
            .{ "sessionStorage", "get_sessionStorage", null },
            .{ "localStorage", "get_localStorage", null },
            .{ "indexedDB", "get_indexedDB", null },
            .{ "locks", "get_locks", null },
            .{ "caches", "get_caches", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getDirectory", "call_getDirectory", 0 },
            .{ "estimate", "call_estimate", 0 },
            .{ "createObjectURL", "call_createObjectURL", 1 },
            .{ "revokeObjectURL", "call_revokeObjectURL", 1 },
            .{ "BroadcastChannel", "call_BroadcastChannel", 1 },
            .{ "SharedWorker", "call_SharedWorker", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getDirectory",
            "estimate",
            "createObjectURL",
            "revokeObjectURL",
            "BroadcastChannel",
            "SharedWorker",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("StorageAccessHandle", implemented, .{
            .{ "sessionStorage", "get_sessionStorage", null },
            .{ "localStorage", "get_localStorage", null },
            .{ "indexedDB", "get_indexedDB", null },
            .{ "locks", "get_locks", null },
            .{ "caches", "get_caches", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("StorageAccessHandle", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*StorageAccessHandleImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_caches = if (implemented.get_caches) &get_caches else null,
        .get_indexedDB = if (implemented.get_indexedDB) &get_indexedDB else null,
        .get_localStorage = if (implemented.get_localStorage) &get_localStorage else null,
        .get_locks = if (implemented.get_locks) &get_locks else null,
        .get_sessionStorage = if (implemented.get_sessionStorage) &get_sessionStorage else null,

        .call_BroadcastChannel = if (implemented.call_BroadcastChannel) &call_BroadcastChannel else null,
        .call_SharedWorker = if (implemented.call_SharedWorker) &call_SharedWorker else null,
        .call_createObjectURL = if (implemented.call_createObjectURL) &call_createObjectURL else null,
        .call_estimate = if (implemented.call_estimate) &call_estimate else null,
        .call_getDirectory = if (implemented.call_getDirectory) &call_getDirectory else null,
        .call_revokeObjectURL = if (implemented.call_revokeObjectURL) &call_revokeObjectURL else null,

        .deinit = &deinit,
    };
    pub const vtable = runtime.buildVTable(&delegates, Meta.name, State);

    /// Make a new instance: the construction chain, this interface's State
    /// and vtable.
    pub fn init(allocator: std.mem.Allocator, ctx: runtime.Context) !*runtime.Instance {
        return initChain(allocator, State, &vtable, ctx, .{});
    }

    /// Make a new instance with construction arguments: facts given at
    /// construction, as a C++ constructor's parameters. Each field of `args`
    /// must be taken by an impl on the chain (its `construction_args`).
    pub fn initWith(allocator: std.mem.Allocator, ctx: runtime.Context, args: anytype) !*runtime.Instance {
        inline for (@typeInfo(@TypeOf(args)).@"struct".field_names) |field_name| {
            if (comptime !takesConstructionArg(field_name)) @compileError("StorageAccessHandle has no construction argument '" ++ field_name ++ "'");
        }
        return initChain(allocator, State, &vtable, ctx, args);
    }

    /// The construction chain for a descendant's State and vtable, for an
    /// impl that still chains by hand.
    pub fn initWithState(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
    ) !*runtime.Instance {
        return initChain(allocator, StateType, vtable_ptr, ctx, .{});
    }

    /// The construction chain: the parent interface's, then the impl's own
    /// steps (`initOwn`), whose failure unwinds the parent's part and frees
    /// the slot. An impl that still defines `init` chains by hand.
    pub inline fn initChain(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
        args: anytype,
    ) !*runtime.Instance {
        if (comptime @hasDecl(StorageAccessHandleImpl, "init") and @hasDecl(StorageAccessHandleImpl, "initOwn")) @compileError("StorageAccessHandleImpl defines both init and initOwn");
        if (comptime @hasDecl(StorageAccessHandleImpl, "init")) return StorageAccessHandleImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(StorageAccessHandleImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try StorageAccessHandleImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(StorageAccessHandleImpl, "init")) return false;
        if (comptime @hasDecl(StorageAccessHandleImpl, "construction_args")) {
            inline for (StorageAccessHandleImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return false;
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(StorageAccessHandleImpl, "deinit") and @hasDecl(StorageAccessHandleImpl, "deinitOwn")) @compileError("StorageAccessHandleImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(StorageAccessHandleImpl, "deinit")) return StorageAccessHandleImpl.deinit(instance);
        if (comptime @hasDecl(StorageAccessHandleImpl, "deinitOwn")) StorageAccessHandleImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "StorageAccessHandle")) {
            if (comptime @hasDecl(impls.StorageAccessHandle, "installHooks")) impls.StorageAccessHandle.installHooks();
        }
    }

    pub fn get_sessionStorage(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_sessionStorage) @compileError("StorageAccessHandleImpl declares no get_sessionStorage: StorageAccessHandle.sessionStorage is not implemented");
        return try StorageAccessHandleImpl.get_sessionStorage(instance);
    }

    pub fn get_localStorage(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_localStorage) @compileError("StorageAccessHandleImpl declares no get_localStorage: StorageAccessHandle.localStorage is not implemented");
        return try StorageAccessHandleImpl.get_localStorage(instance);
    }

    pub fn get_indexedDB(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_indexedDB) @compileError("StorageAccessHandleImpl declares no get_indexedDB: StorageAccessHandle.indexedDB is not implemented");
        return try StorageAccessHandleImpl.get_indexedDB(instance);
    }

    pub fn get_locks(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_locks) @compileError("StorageAccessHandleImpl declares no get_locks: StorageAccessHandle.locks is not implemented");
        return try StorageAccessHandleImpl.get_locks(instance);
    }

    pub fn get_caches(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_caches) @compileError("StorageAccessHandleImpl declares no get_caches: StorageAccessHandle.caches is not implemented");
        return try StorageAccessHandleImpl.get_caches(instance);
    }

    pub fn call_getDirectory(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getDirectory) @compileError("StorageAccessHandleImpl declares no call_getDirectory: StorageAccessHandle.getDirectory is not implemented");
        return try StorageAccessHandleImpl.call_getDirectory(instance);
    }

    pub fn call_BroadcastChannel(instance: *runtime.Instance, name: runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_BroadcastChannel) @compileError("StorageAccessHandleImpl declares no call_BroadcastChannel: StorageAccessHandle.BroadcastChannel is not implemented");

        return try StorageAccessHandleImpl.call_BroadcastChannel(instance, name);
    }

    pub fn call_SharedWorker(instance: *runtime.Instance, scriptURL: runtime.USVString, options: webidl.Opt(DOMStringOrSharedWorkerOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_SharedWorker) @compileError("StorageAccessHandleImpl declares no call_SharedWorker: StorageAccessHandle.SharedWorker is not implemented");

        return try StorageAccessHandleImpl.call_SharedWorker(instance, scriptURL, options);
    }

    pub fn call_createObjectURL(instance: *runtime.Instance, obj: BlobOrMediaSource) anyerror!runtime.DOMString {
        if (comptime !implemented.call_createObjectURL) @compileError("StorageAccessHandleImpl declares no call_createObjectURL: StorageAccessHandle.createObjectURL is not implemented");

        return try StorageAccessHandleImpl.call_createObjectURL(instance, obj);
    }

    pub fn call_estimate(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_estimate) @compileError("StorageAccessHandleImpl declares no call_estimate: StorageAccessHandle.estimate is not implemented");
        return try StorageAccessHandleImpl.call_estimate(instance);
    }

    pub fn call_revokeObjectURL(instance: *runtime.Instance, url: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_revokeObjectURL) @compileError("StorageAccessHandleImpl declares no call_revokeObjectURL: StorageAccessHandle.revokeObjectURL is not implemented");

        return try StorageAccessHandleImpl.call_revokeObjectURL(instance, url);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_getDirectory",
        "call_estimate",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_sessionStorage = false, // StorageAccessHandleImpl.get_sessionStorage is a NotImplemented stub
        .get_localStorage = false, // StorageAccessHandleImpl.get_localStorage is a NotImplemented stub
        .get_indexedDB = false, // StorageAccessHandleImpl.get_indexedDB is a NotImplemented stub
        .get_locks = false, // StorageAccessHandleImpl.get_locks is a NotImplemented stub
        .get_caches = false, // StorageAccessHandleImpl.get_caches is a NotImplemented stub
        .call_getDirectory = false, // StorageAccessHandleImpl.call_getDirectory is a NotImplemented stub
        .call_BroadcastChannel = false, // StorageAccessHandleImpl.call_BroadcastChannel is a NotImplemented stub
        .call_SharedWorker = false, // StorageAccessHandleImpl.call_SharedWorker is a NotImplemented stub
        .call_createObjectURL = false, // StorageAccessHandleImpl.call_createObjectURL is a NotImplemented stub
        .call_estimate = false, // StorageAccessHandleImpl.call_estimate is a NotImplemented stub
        .call_revokeObjectURL = false, // StorageAccessHandleImpl.call_revokeObjectURL is a NotImplemented stub
    };
};
