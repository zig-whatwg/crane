//! Generated from: url.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const URLImpl = @import("impls").URL;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const BlobOrMediaSource = @import("typedefs").BlobOrMediaSource;
const USVString = @import("typedefs").USVString;
const URLSearchParams = @import("interfaces").URLSearchParams;
const DOMString = @import("typedefs").DOMString;

pub const URL = struct {
    pub const Meta = struct {
        pub const name = "URL";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "*" } },
            .{ .name = "LegacyWindowAlias", .value = .{ .identifier = "webkitURL" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in_all_contexts = true;

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties
        pub const properties = .{
            .{ "href", "get_href", "set_href" },
            .{ "origin", "get_origin", null },
            .{ "protocol", "get_protocol", "set_protocol" },
            .{ "username", "get_username", "set_username" },
            .{ "password", "get_password", "set_password" },
            .{ "host", "get_host", "set_host" },
            .{ "hostname", "get_hostname", "set_hostname" },
            .{ "port", "get_port", "set_port" },
            .{ "pathname", "get_pathname", "set_pathname" },
            .{ "search", "get_search", "set_search" },
            .{ "searchParams", "get_searchParams", null },
            .{ "hash", "get_hash", "set_hash" },
        };

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "searchParams",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods
        pub const methods = .{
            .{ "toJSON", "call_toJSON", 0 },
            .{ "toString", "get_href", 0 },
        };

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = .{
            .{ "parse", "call_static_parse", 1 },
            .{ "canParse", "call_static_canParse", 1 },
            .{ "createObjectURL", "call_static_createObjectURL", 1 },
            .{ "revokeObjectURL", "call_static_revokeObjectURL", 1 },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "parse",
            "canParse",
            "toJSON",
            "createObjectURL",
            "revokeObjectURL",
            "toString",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = .{
            .{ "href", "get_href", "set_href" },
            .{ "origin", "get_origin", null },
            .{ "protocol", "get_protocol", "set_protocol" },
            .{ "username", "get_username", "set_username" },
            .{ "password", "get_password", "set_password" },
            .{ "host", "get_host", "set_host" },
            .{ "hostname", "get_hostname", "set_hostname" },
            .{ "port", "get_port", "set_port" },
            .{ "pathname", "get_pathname", "set_pathname" },
            .{ "search", "get_search", "set_search" },
            .{ "searchParams", "get_searchParams", null },
            .{ "hash", "get_hash", "set_hash" },
        };

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = .{};

        pub const has_constructor = true;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_static_members = .{
            .{ "createObjectURL", .{ "Window", "DedicatedWorker", "SharedWorker" } },
            .{ "revokeObjectURL", .{ "Window", "DedicatedWorker", "SharedWorker" } },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_searchParams: ?*runtime.Instance = null,
            _internal: ?*URLImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_hash = &get_hash,
        .get_host = &get_host,
        .get_hostname = &get_hostname,
        .get_href = &get_href,
        .get_origin = &get_origin,
        .get_password = &get_password,
        .get_pathname = &get_pathname,
        .get_port = &get_port,
        .get_protocol = &get_protocol,
        .get_search = &get_search,
        .get_searchParams = &get_searchParams,
        .get_username = &get_username,

        .set_hash = &set_hash,
        .set_host = &set_host,
        .set_hostname = &set_hostname,
        .set_href = &set_href,
        .set_password = &set_password,
        .set_pathname = &set_pathname,
        .set_port = &set_port,
        .set_protocol = &set_protocol,
        .set_search = &set_search,
        .set_username = &set_username,

        .call_toJSON = &call_toJSON,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("URL has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(URLImpl, "init") and @hasDecl(URLImpl, "initOwn")) @compileError("URLImpl defines both init and initOwn");
        if (comptime @hasDecl(URLImpl, "init")) return URLImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(URLImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try URLImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(URLImpl, "init")) return false;
        if (comptime @hasDecl(URLImpl, "construction_args")) {
            inline for (URLImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(URLImpl, "deinit") and @hasDecl(URLImpl, "deinitOwn")) @compileError("URLImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(URLImpl, "deinit")) return URLImpl.deinit(instance);
        if (comptime @hasDecl(URLImpl, "deinitOwn")) URLImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "URL")) {
            if (comptime @hasDecl(impls.URL, "installHooks")) impls.URL.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, url: runtime.USVString, base: webidl.Opt(runtime.USVString)) !*runtime.Instance {
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(URLImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try URLImpl.call_constructor(instance, url, base);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try URLImpl.call_constructor(ctx, url, base);
        }
    }

    /// Extended attributes: [Stringifier]
    pub fn get_href(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try URLImpl.get_href(instance);
    }

    /// Extended attributes: [Stringifier]
    pub fn set_href(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        try URLImpl.set_href(instance, value);
    }

    pub fn get_origin(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try URLImpl.get_origin(instance);
    }

    pub fn get_protocol(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try URLImpl.get_protocol(instance);
    }

    pub fn set_protocol(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        try URLImpl.set_protocol(instance, value);
    }

    pub fn get_username(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try URLImpl.get_username(instance);
    }

    pub fn set_username(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        try URLImpl.set_username(instance, value);
    }

    pub fn get_password(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try URLImpl.get_password(instance);
    }

    pub fn set_password(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        try URLImpl.set_password(instance, value);
    }

    pub fn get_host(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try URLImpl.get_host(instance);
    }

    pub fn set_host(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        try URLImpl.set_host(instance, value);
    }

    pub fn get_hostname(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try URLImpl.get_hostname(instance);
    }

    pub fn set_hostname(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        try URLImpl.set_hostname(instance, value);
    }

    pub fn get_port(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try URLImpl.get_port(instance);
    }

    pub fn set_port(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        try URLImpl.set_port(instance, value);
    }

    pub fn get_pathname(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try URLImpl.get_pathname(instance);
    }

    pub fn set_pathname(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        try URLImpl.set_pathname(instance, value);
    }

    pub fn get_search(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try URLImpl.get_search(instance);
    }

    pub fn set_search(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        try URLImpl.set_search(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_searchParams(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_searchParams) |cached| {
            return cached;
        }
        const value = try URLImpl.get_searchParams(instance);
        try @import("dom").same_object_cache.made(instance, value, "searchParams", .impl_keeps);
        state.own.cached_searchParams = value;
        return value;
    }

    pub fn get_hash(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try URLImpl.get_hash(instance);
    }

    pub fn set_hash(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        try URLImpl.set_hash(instance, value);
    }

    pub fn call_toJSON(instance: *runtime.Instance) anyerror!runtime.USVString {
        return try URLImpl.call_toJSON(instance);
    }

    pub fn call_static_canParse(instance: *runtime.Instance, url: runtime.USVString, base: webidl.Opt(runtime.USVString)) anyerror!bool {
        return try URLImpl.call_static_canParse(instance, url, base);
    }

    /// Extended attributes: [Exposed=(Window,DedicatedWorker,SharedWorker)]
    pub fn call_static_createObjectURL(instance: *runtime.Instance, obj: BlobOrMediaSource) anyerror!runtime.DOMString {
        return try URLImpl.call_static_createObjectURL(instance, obj);
    }

    pub fn call_static_parse(instance: *runtime.Instance, url: runtime.USVString, base: webidl.Opt(runtime.USVString)) anyerror!?*runtime.Instance {
        return try URLImpl.call_static_parse(instance, url, base);
    }

    /// Extended attributes: [Exposed=(Window,DedicatedWorker,SharedWorker)]
    pub fn call_static_revokeObjectURL(instance: *runtime.Instance, url: runtime.DOMString) anyerror!void {
        return try URLImpl.call_static_revokeObjectURL(instance, url);
    }
};
