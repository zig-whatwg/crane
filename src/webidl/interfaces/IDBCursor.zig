//! Generated from: IndexedDB.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const IDBCursorImpl = @import("impls").IDBCursor;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const IDBRequest = @import("interfaces").IDBRequest;
const IDBIndex = @import("interfaces").IDBIndex;
const IDBCursorDirection = @import("enums").IDBCursorDirection;
const IDBObjectStore = @import("interfaces").IDBObjectStore;

pub const IDBCursor = struct {
    pub const Meta = struct {
        pub const name = "IDBCursor";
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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("IDBCursor", implemented, .{
            .{ "source", "get_source", null },
            .{ "direction", "get_direction", null },
            .{ "key", "get_key", null },
            .{ "primaryKey", "get_primaryKey", null },
            .{ "request", "get_request", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "request",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "advance", "call_advance", 1 },
            .{ "continue", "call_continue", 0 },
            .{ "continuePrimaryKey", "call_continuePrimaryKey", 2 },
            .{ "update", "call_update", 1 },
            .{ "delete", "call_delete", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "advance",
            "continue",
            "continuePrimaryKey",
            "update",
            "delete",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("IDBCursor", implemented, .{
            .{ "source", "get_source", null },
            .{ "direction", "get_direction", null },
            .{ "key", "get_key", null },
            .{ "primaryKey", "get_primaryKey", null },
            .{ "request", "get_request", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("IDBCursor", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_request: ?*runtime.Instance = null,
            _internal: ?*IDBCursorImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_direction = if (implemented.get_direction) &get_direction else null,
        .get_key = if (implemented.get_key) &get_key else null,
        .get_primaryKey = if (implemented.get_primaryKey) &get_primaryKey else null,
        .get_request = if (implemented.get_request) &get_request else null,
        .get_source = if (implemented.get_source) &get_source else null,

        .call_advance = if (implemented.call_advance) &call_advance else null,
        .call_continue = if (implemented.call_continue) &call_continue else null,
        .call_continuePrimaryKey = if (implemented.call_continuePrimaryKey) &call_continuePrimaryKey else null,
        .call_delete = if (implemented.call_delete) &call_delete else null,
        .call_update = if (implemented.call_update) &call_update else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("IDBCursor has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(IDBCursorImpl, "init") and @hasDecl(IDBCursorImpl, "initOwn")) @compileError("IDBCursorImpl defines both init and initOwn");
        if (comptime @hasDecl(IDBCursorImpl, "init")) return IDBCursorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(IDBCursorImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try IDBCursorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(IDBCursorImpl, "init")) return false;
        if (comptime @hasDecl(IDBCursorImpl, "construction_args")) {
            inline for (IDBCursorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(IDBCursorImpl, "deinit") and @hasDecl(IDBCursorImpl, "deinitOwn")) @compileError("IDBCursorImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(IDBCursorImpl, "deinit")) return IDBCursorImpl.deinit(instance);
        if (comptime @hasDecl(IDBCursorImpl, "deinitOwn")) IDBCursorImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "IDBCursor")) {
            if (comptime @hasDecl(impls.IDBCursor, "installHooks")) impls.IDBCursor.installHooks();
        }
    }

    pub fn get_source(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_source) @compileError("IDBCursorImpl declares no get_source: IDBCursor.source is not implemented");
        return try IDBCursorImpl.get_source(instance);
    }

    pub fn get_direction(instance: *runtime.Instance) anyerror!IDBCursorDirection {
        if (comptime !implemented.get_direction) @compileError("IDBCursorImpl declares no get_direction: IDBCursor.direction is not implemented");
        return try IDBCursorImpl.get_direction(instance);
    }

    pub fn get_key(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_key) @compileError("IDBCursorImpl declares no get_key: IDBCursor.key is not implemented");
        return try IDBCursorImpl.get_key(instance);
    }

    pub fn get_primaryKey(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_primaryKey) @compileError("IDBCursorImpl declares no get_primaryKey: IDBCursor.primaryKey is not implemented");
        return try IDBCursorImpl.get_primaryKey(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_request(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_request) @compileError("IDBCursorImpl declares no get_request: IDBCursor.request is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_request) |cached| {
            return cached;
        }
        const value = try IDBCursorImpl.get_request(instance);
        try @import("dom").same_object_cache.made(instance, value, "request", .impl_keeps);
        state.own.cached_request = value;
        return value;
    }

    pub fn call_advance(instance: *runtime.Instance, count: u32) anyerror!void {
        if (comptime !implemented.call_advance) @compileError("IDBCursorImpl declares no call_advance: IDBCursor.advance is not implemented");

        return try IDBCursorImpl.call_advance(instance, count);
    }

    pub fn call_continue(instance: *runtime.Instance, key: webidl.Opt(runtime.JSValue)) anyerror!void {
        if (comptime !implemented.call_continue) @compileError("IDBCursorImpl declares no call_continue: IDBCursor.continue is not implemented");

        return try IDBCursorImpl.call_continue(instance, key);
    }

    /// Extended attributes: [NewObject]
    pub fn call_delete(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_delete) @compileError("IDBCursorImpl declares no call_delete: IDBCursor.delete is not implemented");
        // [NewObject] - Caller owns the returned object
        return try IDBCursorImpl.call_delete(instance);
    }

    pub fn call_continuePrimaryKey(instance: *runtime.Instance, key: runtime.JSValue, primaryKey: runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_continuePrimaryKey) @compileError("IDBCursorImpl declares no call_continuePrimaryKey: IDBCursor.continuePrimaryKey is not implemented");

        return try IDBCursorImpl.call_continuePrimaryKey(instance, key, primaryKey);
    }

    /// Extended attributes: [NewObject]
    pub fn call_update(instance: *runtime.Instance, value: runtime.JSValue) anyerror!*runtime.Instance {
        if (comptime !implemented.call_update) @compileError("IDBCursorImpl declares no call_update: IDBCursor.update is not implemented");
        // [NewObject] - Caller owns the returned object

        return try IDBCursorImpl.call_update(instance, value);
    }

    /// WebIDL [EnforceRange]: the integer arguments and attribute values
    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;
    /// an attribute setter's value is bit 0).
    pub const enforce_range = .{
        .{ "call_advance", 0b1 },
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_delete",
        "call_update",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_source = @hasDecl(IDBCursorImpl, "get_source"),
        .get_direction = @hasDecl(IDBCursorImpl, "get_direction"),
        .get_key = @hasDecl(IDBCursorImpl, "get_key"),
        .get_primaryKey = @hasDecl(IDBCursorImpl, "get_primaryKey"),
        .get_request = @hasDecl(IDBCursorImpl, "get_request"),
        .call_advance = @hasDecl(IDBCursorImpl, "call_advance"),
        .call_continue = @hasDecl(IDBCursorImpl, "call_continue"),
        .call_delete = @hasDecl(IDBCursorImpl, "call_delete"),
        .call_continuePrimaryKey = @hasDecl(IDBCursorImpl, "call_continuePrimaryKey"),
        .call_update = @hasDecl(IDBCursorImpl, "call_update"),
    };
};
