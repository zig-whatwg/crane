//! Generated from: IndexedDB.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const IDBObjectStoreImpl = @import("impls").IDBObjectStore;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const IDBRequest = @import("interfaces").IDBRequest;
const IDBGetAllOptions = @import("dictionaries").IDBGetAllOptions;
const DOMStringList = @import("interfaces").DOMStringList;
const DOMStringOrSequenceOfDOMString = @import("typedefs").DOMStringOrSequenceOfDOMString;
const IDBIndexParameters = @import("dictionaries").IDBIndexParameters;
const IDBCursorDirection = @import("enums").IDBCursorDirection;
const IDBIndex = @import("interfaces").IDBIndex;
const IDBTransaction = @import("interfaces").IDBTransaction;
const DOMString = @import("typedefs").DOMString;

pub const IDBObjectStore = struct {
    pub const Meta = struct {
        pub const name = "IDBObjectStore";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties
        pub const properties = .{
            .{ "name", "get_name", "set_name" },
            .{ "keyPath", "get_keyPath", null },
            .{ "indexNames", "get_indexNames", null },
            .{ "transaction", "get_transaction", null },
            .{ "autoIncrement", "get_autoIncrement", null },
        };

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "transaction",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods
        pub const methods = .{
            .{ "put", "call_put", 1 },
            .{ "add", "call_add", 1 },
            .{ "delete", "call_delete", 1 },
            .{ "clear", "call_clear", 0 },
            .{ "get", "call_get", 1 },
            .{ "getKey", "call_getKey", 1 },
            .{ "getAll", "call_getAll", 0 },
            .{ "getAllKeys", "call_getAllKeys", 0 },
            .{ "getAllRecords", "call_getAllRecords", 0 },
            .{ "count", "call_count", 0 },
            .{ "openCursor", "call_openCursor", 0 },
            .{ "openKeyCursor", "call_openKeyCursor", 0 },
            .{ "index", "call_index", 1 },
            .{ "createIndex", "call_createIndex", 2 },
            .{ "deleteIndex", "call_deleteIndex", 1 },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "put",
            "add",
            "delete",
            "clear",
            "get",
            "getKey",
            "getAll",
            "getAllKeys",
            "getAllRecords",
            "count",
            "openCursor",
            "openKeyCursor",
            "index",
            "createIndex",
            "deleteIndex",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = .{
            .{ "name", "get_name", "set_name" },
            .{ "keyPath", "get_keyPath", null },
            .{ "indexNames", "get_indexNames", null },
            .{ "transaction", "get_transaction", null },
            .{ "autoIncrement", "get_autoIncrement", null },
        };

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = .{};

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_transaction: ?*runtime.Instance = null,
            _internal: ?*IDBObjectStoreImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_autoIncrement = &get_autoIncrement,
        .get_indexNames = &get_indexNames,
        .get_keyPath = &get_keyPath,
        .get_name = &get_name,
        .get_transaction = &get_transaction,

        .set_name = &set_name,

        .call_add = &call_add,
        .call_clear = &call_clear,
        .call_count = &call_count,
        .call_createIndex = &call_createIndex,
        .call_delete = &call_delete,
        .call_deleteIndex = &call_deleteIndex,
        .call_get = &call_get,
        .call_getAll = &call_getAll,
        .call_getAllKeys = &call_getAllKeys,
        .call_getAllRecords = &call_getAllRecords,
        .call_getKey = &call_getKey,
        .call_index = &call_index,
        .call_openCursor = &call_openCursor,
        .call_openKeyCursor = &call_openKeyCursor,
        .call_put = &call_put,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("IDBObjectStore has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(IDBObjectStoreImpl, "init") and @hasDecl(IDBObjectStoreImpl, "initOwn")) @compileError("IDBObjectStoreImpl defines both init and initOwn");
        if (comptime @hasDecl(IDBObjectStoreImpl, "init")) return IDBObjectStoreImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(IDBObjectStoreImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try IDBObjectStoreImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(IDBObjectStoreImpl, "init")) return false;
        if (comptime @hasDecl(IDBObjectStoreImpl, "construction_args")) {
            inline for (IDBObjectStoreImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(IDBObjectStoreImpl, "deinit") and @hasDecl(IDBObjectStoreImpl, "deinitOwn")) @compileError("IDBObjectStoreImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(IDBObjectStoreImpl, "deinit")) return IDBObjectStoreImpl.deinit(instance);
        if (comptime @hasDecl(IDBObjectStoreImpl, "deinitOwn")) IDBObjectStoreImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "IDBObjectStore")) {
            if (comptime @hasDecl(impls.IDBObjectStore, "installHooks")) impls.IDBObjectStore.installHooks();
        }
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try IDBObjectStoreImpl.get_name(instance);
    }

    pub fn set_name(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        try IDBObjectStoreImpl.set_name(instance, value);
    }

    pub fn get_keyPath(instance: *runtime.Instance) anyerror!runtime.JSValue {
        return try IDBObjectStoreImpl.get_keyPath(instance);
    }

    pub fn get_indexNames(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try IDBObjectStoreImpl.get_indexNames(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_transaction(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_transaction) |cached| {
            return cached;
        }
        const value = try IDBObjectStoreImpl.get_transaction(instance);
        try @import("dom").same_object_cache.made(instance, value, "transaction", .impl_keeps);
        state.own.cached_transaction = value;
        return value;
    }

    pub fn get_autoIncrement(instance: *runtime.Instance) anyerror!bool {
        return try IDBObjectStoreImpl.get_autoIncrement(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_clear(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try IDBObjectStoreImpl.call_clear(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_get(instance: *runtime.Instance, query: runtime.JSValue) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try IDBObjectStoreImpl.call_get(instance, query);
    }

    /// Extended attributes: [NewObject]
    pub fn call_getAllKeys(instance: *runtime.Instance, queryOrOptions: webidl.Opt(runtime.JSValue), count: webidl.Opt(u32)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try IDBObjectStoreImpl.call_getAllKeys(instance, queryOrOptions, count);
    }

    /// Extended attributes: [NewObject]
    pub fn call_count(instance: *runtime.Instance, query: webidl.Opt(runtime.JSValue)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try IDBObjectStoreImpl.call_count(instance, query);
    }

    pub fn call_deleteIndex(instance: *runtime.Instance, name: runtime.DOMString) anyerror!void {
        return try IDBObjectStoreImpl.call_deleteIndex(instance, name);
    }

    pub fn call_index(instance: *runtime.Instance, name: runtime.DOMString) anyerror!*runtime.Instance {
        return try IDBObjectStoreImpl.call_index(instance, name);
    }

    /// Extended attributes: [NewObject]
    pub fn call_openCursor(instance: *runtime.Instance, query: webidl.Opt(runtime.JSValue), direction: webidl.Opt(IDBCursorDirection)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try IDBObjectStoreImpl.call_openCursor(instance, query, direction);
    }

    /// Extended attributes: [NewObject]
    pub fn call_add(instance: *runtime.Instance, value: runtime.JSValue, key: webidl.Opt(runtime.JSValue)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try IDBObjectStoreImpl.call_add(instance, value, key);
    }

    /// Extended attributes: [NewObject]
    pub fn call_getKey(instance: *runtime.Instance, query: runtime.JSValue) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try IDBObjectStoreImpl.call_getKey(instance, query);
    }

    /// Extended attributes: [NewObject]
    pub fn call_delete(instance: *runtime.Instance, query: runtime.JSValue) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try IDBObjectStoreImpl.call_delete(instance, query);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createIndex(instance: *runtime.Instance, name: runtime.DOMString, keyPath: DOMStringOrSequenceOfDOMString, options: webidl.Opt(IDBIndexParameters)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try IDBObjectStoreImpl.call_createIndex(instance, name, keyPath, options);
    }

    /// Extended attributes: [NewObject]
    pub fn call_put(instance: *runtime.Instance, value: runtime.JSValue, key: webidl.Opt(runtime.JSValue)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try IDBObjectStoreImpl.call_put(instance, value, key);
    }

    /// Extended attributes: [NewObject]
    pub fn call_getAll(instance: *runtime.Instance, queryOrOptions: webidl.Opt(runtime.JSValue), count: webidl.Opt(u32)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try IDBObjectStoreImpl.call_getAll(instance, queryOrOptions, count);
    }

    /// Extended attributes: [NewObject]
    pub fn call_getAllRecords(instance: *runtime.Instance, options: webidl.Opt(IDBGetAllOptions)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try IDBObjectStoreImpl.call_getAllRecords(instance, options);
    }

    /// Extended attributes: [NewObject]
    pub fn call_openKeyCursor(instance: *runtime.Instance, query: webidl.Opt(runtime.JSValue), direction: webidl.Opt(IDBCursorDirection)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try IDBObjectStoreImpl.call_openKeyCursor(instance, query, direction);
    }

    /// WebIDL [EnforceRange]: the integer arguments and attribute values
    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;
    /// an attribute setter's value is bit 0).
    pub const enforce_range = .{
        .{ "call_getAllKeys", 0b10 },
        .{ "call_getAll", 0b10 },
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_clear",
        "call_get",
        "call_getAllKeys",
        "call_count",
        "call_openCursor",
        "call_add",
        "call_getKey",
        "call_delete",
        "call_createIndex",
        "call_put",
        "call_getAll",
        "call_getAllRecords",
        "call_openKeyCursor",
    };
};
