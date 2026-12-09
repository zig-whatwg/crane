//! Generated from: url.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const URLSearchParamsImpl = @import("impls").URLSearchParams;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SequenceOfSequenceUSVStringOrRecordOfUSVStringToUSVStringOrUSVString = @import("typedefs").SequenceOfSequenceUSVStringOrRecordOfUSVStringToUSVStringOrUSVString;
const USVString = @import("typedefs").USVString;
const DOMString = @import("typedefs").DOMString;

pub const URLSearchParams = struct {
    pub const Meta = struct {
        pub const name = "URLSearchParams";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "*" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in_all_contexts = true;

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("URLSearchParams", implemented, .{
            .{ "size", "get_size", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "append", "call_append", 2 },
            .{ "delete", "call_delete", 1 },
            .{ "get", "call_get", 1 },
            .{ "getAll", "call_getAll", 1 },
            .{ "has", "call_has", 1 },
            .{ "set", "call_set", 2 },
            .{ "sort", "call_sort", 0 },
            .{ "toString", "serialize", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "append",
            "delete",
            "get",
            "getAll",
            "has",
            "set",
            "sort",
            "toString",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("URLSearchParams", implemented, .{
            .{ "size", "get_size", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("URLSearchParams", implemented, .{});

        pub const has_constructor = implemented.call_constructor;

        /// Iterable declaration (for Symbol.iterator support)
        pub const iterable = .{
            .value_type = "runtime.USVString",
            .key_type = "runtime.USVString",
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*URLSearchParamsImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_size = if (implemented.get_size) &get_size else null,

        .call_append = if (implemented.call_append) &call_append else null,
        .call_delete = if (implemented.call_delete) &call_delete else null,
        .call_get = if (implemented.call_get) &call_get else null,
        .call_getAll = if (implemented.call_getAll) &call_getAll else null,
        .call_has = if (implemented.call_has) &call_has else null,
        .call_set = if (implemented.call_set) &call_set else null,
        .call_sort = if (implemented.call_sort) &call_sort else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("URLSearchParams has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(URLSearchParamsImpl, "init") and @hasDecl(URLSearchParamsImpl, "initOwn")) @compileError("URLSearchParamsImpl defines both init and initOwn");
        if (comptime @hasDecl(URLSearchParamsImpl, "init")) return URLSearchParamsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(URLSearchParamsImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try URLSearchParamsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(URLSearchParamsImpl, "init")) return false;
        if (comptime @hasDecl(URLSearchParamsImpl, "construction_args")) {
            inline for (URLSearchParamsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(URLSearchParamsImpl, "deinit") and @hasDecl(URLSearchParamsImpl, "deinitOwn")) @compileError("URLSearchParamsImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(URLSearchParamsImpl, "deinit")) return URLSearchParamsImpl.deinit(instance);
        if (comptime @hasDecl(URLSearchParamsImpl, "deinitOwn")) URLSearchParamsImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "URLSearchParams")) {
            if (comptime @hasDecl(impls.URLSearchParams, "installHooks")) impls.URLSearchParams.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: webidl.Opt(SequenceOfSequenceUSVStringOrRecordOfUSVStringToUSVStringOrUSVString)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("URLSearchParamsImpl declares no call_constructor: URLSearchParams's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(URLSearchParamsImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try URLSearchParamsImpl.call_constructor(instance, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try URLSearchParamsImpl.call_constructor(ctx, init_data);
        }
    }

    pub fn get_size(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_size) @compileError("URLSearchParamsImpl declares no get_size: URLSearchParams.size is not implemented");
        return try URLSearchParamsImpl.get_size(instance);
    }

    pub fn call_delete(instance: *runtime.Instance, name: runtime.USVString, value: webidl.Opt(runtime.USVString)) anyerror!void {
        if (comptime !implemented.call_delete) @compileError("URLSearchParamsImpl declares no call_delete: URLSearchParams.delete is not implemented");

        return try URLSearchParamsImpl.call_delete(instance, name, value);
    }

    pub fn call_get(instance: *runtime.Instance, name: runtime.USVString) anyerror!?runtime.USVString {
        if (comptime !implemented.call_get) @compileError("URLSearchParamsImpl declares no call_get: URLSearchParams.get is not implemented");

        return try URLSearchParamsImpl.call_get(instance, name);
    }

    pub fn call_stringifier(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.call_stringifier) @compileError("URLSearchParamsImpl declares no call_stringifier: URLSearchParams.stringifier is not implemented");
        return try URLSearchParamsImpl.call_stringifier(instance);
    }

    pub fn call_has(instance: *runtime.Instance, name: runtime.USVString, value: webidl.Opt(runtime.USVString)) anyerror!bool {
        if (comptime !implemented.call_has) @compileError("URLSearchParamsImpl declares no call_has: URLSearchParams.has is not implemented");

        return try URLSearchParamsImpl.call_has(instance, name, value);
    }

    pub fn call_getAll(instance: *runtime.Instance, name: runtime.USVString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getAll) @compileError("URLSearchParamsImpl declares no call_getAll: URLSearchParams.getAll is not implemented");

        return try URLSearchParamsImpl.call_getAll(instance, name);
    }

    pub fn call_set(instance: *runtime.Instance, name: runtime.USVString, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.call_set) @compileError("URLSearchParamsImpl declares no call_set: URLSearchParams.set is not implemented");

        return try URLSearchParamsImpl.call_set(instance, name, value);
    }

    pub fn call_sort(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_sort) @compileError("URLSearchParamsImpl declares no call_sort: URLSearchParams.sort is not implemented");
        return try URLSearchParamsImpl.call_sort(instance);
    }

    pub fn call_append(instance: *runtime.Instance, name: runtime.USVString, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.call_append) @compileError("URLSearchParamsImpl declares no call_append: URLSearchParams.append is not implemented");

        return try URLSearchParamsImpl.call_append(instance, name, value);
    }

    /// Stringifier delegate - toString() implementation
    /// Per WebIDL spec: https://webidl.spec.whatwg.org/#es-stringifier
    pub fn serialize(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.serialize) @compileError("URLSearchParamsImpl declares no serialize: URLSearchParams.toString is not implemented");
        return try URLSearchParamsImpl.serialize(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_size = @hasDecl(URLSearchParamsImpl, "get_size"),
        .call_delete = @hasDecl(URLSearchParamsImpl, "call_delete"),
        .call_get = @hasDecl(URLSearchParamsImpl, "call_get"),
        .call_has = @hasDecl(URLSearchParamsImpl, "call_has"),
        .call_getAll = @hasDecl(URLSearchParamsImpl, "call_getAll"),
        .call_set = @hasDecl(URLSearchParamsImpl, "call_set"),
        .call_sort = @hasDecl(URLSearchParamsImpl, "call_sort"),
        .call_append = @hasDecl(URLSearchParamsImpl, "call_append"),
        .serialize = @hasDecl(URLSearchParamsImpl, "serialize"),
        .call_constructor = @hasDecl(URLSearchParamsImpl, "call_constructor"),
    };

    /// Get entries for pair iterable support (used by V8 for iteration)
    /// Returns slice of entries with .name and .value fields
    pub fn getEntriesForIterable(instance: *runtime.Instance) ?[]const URLSearchParamsImpl.IterableEntry {
        return URLSearchParamsImpl.getEntriesInternal(instance);
    }

    /// The impl's snapshot of the value pairs to iterate over, taken once
    /// when iteration starts (`iterableSnapshot`), or null when the
    /// impl's live list (`getEntriesInternal`) is read at each step.
    pub const iterable_snapshot = if (@hasDecl(URLSearchParamsImpl, "iterableSnapshot")) URLSearchParamsImpl.iterableSnapshot else null;
};
