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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("URL", implemented, .{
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
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "searchParams",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "toJSON", "call_toJSON", 0 },
            .{ "toString", "get_href", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "parse", "call_static_parse", 1 },
            .{ "canParse", "call_static_canParse", 1 },
            .{ "createObjectURL", "call_static_createObjectURL", 1 },
            .{ "revokeObjectURL", "call_static_revokeObjectURL", 1 },
        });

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
        pub const eager_properties = webidl.exposure.attributes("URL", implemented, .{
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
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("URL", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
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
        .get_hash = if (implemented.get_hash) &get_hash else null,
        .get_host = if (implemented.get_host) &get_host else null,
        .get_hostname = if (implemented.get_hostname) &get_hostname else null,
        .get_href = if (implemented.get_href) &get_href else null,
        .get_origin = if (implemented.get_origin) &get_origin else null,
        .get_password = if (implemented.get_password) &get_password else null,
        .get_pathname = if (implemented.get_pathname) &get_pathname else null,
        .get_port = if (implemented.get_port) &get_port else null,
        .get_protocol = if (implemented.get_protocol) &get_protocol else null,
        .get_search = if (implemented.get_search) &get_search else null,
        .get_searchParams = if (implemented.get_searchParams) &get_searchParams else null,
        .get_username = if (implemented.get_username) &get_username else null,

        .set_hash = if (implemented.set_hash) &set_hash else null,
        .set_host = if (implemented.set_host) &set_host else null,
        .set_hostname = if (implemented.set_hostname) &set_hostname else null,
        .set_href = if (implemented.set_href) &set_href else null,
        .set_password = if (implemented.set_password) &set_password else null,
        .set_pathname = if (implemented.set_pathname) &set_pathname else null,
        .set_port = if (implemented.set_port) &set_port else null,
        .set_protocol = if (implemented.set_protocol) &set_protocol else null,
        .set_search = if (implemented.set_search) &set_search else null,
        .set_username = if (implemented.set_username) &set_username else null,

        .call_toJSON = if (implemented.call_toJSON) &call_toJSON else null,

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
        if (comptime !implemented.call_constructor) @compileError("URLImpl declares no call_constructor: URL's constructor is not implemented");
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
        if (comptime !implemented.get_href) @compileError("URLImpl declares no get_href: URL.href is not implemented");
        return try URLImpl.get_href(instance);
    }

    /// Extended attributes: [Stringifier]
    pub fn set_href(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_href) @compileError("URLImpl declares no set_href: URL.href is not implemented");
        try URLImpl.set_href(instance, value);
    }

    pub fn get_origin(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_origin) @compileError("URLImpl declares no get_origin: URL.origin is not implemented");
        return try URLImpl.get_origin(instance);
    }

    pub fn get_protocol(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_protocol) @compileError("URLImpl declares no get_protocol: URL.protocol is not implemented");
        return try URLImpl.get_protocol(instance);
    }

    pub fn set_protocol(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_protocol) @compileError("URLImpl declares no set_protocol: URL.protocol is not implemented");
        try URLImpl.set_protocol(instance, value);
    }

    pub fn get_username(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_username) @compileError("URLImpl declares no get_username: URL.username is not implemented");
        return try URLImpl.get_username(instance);
    }

    pub fn set_username(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_username) @compileError("URLImpl declares no set_username: URL.username is not implemented");
        try URLImpl.set_username(instance, value);
    }

    pub fn get_password(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_password) @compileError("URLImpl declares no get_password: URL.password is not implemented");
        return try URLImpl.get_password(instance);
    }

    pub fn set_password(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_password) @compileError("URLImpl declares no set_password: URL.password is not implemented");
        try URLImpl.set_password(instance, value);
    }

    pub fn get_host(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_host) @compileError("URLImpl declares no get_host: URL.host is not implemented");
        return try URLImpl.get_host(instance);
    }

    pub fn set_host(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_host) @compileError("URLImpl declares no set_host: URL.host is not implemented");
        try URLImpl.set_host(instance, value);
    }

    pub fn get_hostname(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_hostname) @compileError("URLImpl declares no get_hostname: URL.hostname is not implemented");
        return try URLImpl.get_hostname(instance);
    }

    pub fn set_hostname(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_hostname) @compileError("URLImpl declares no set_hostname: URL.hostname is not implemented");
        try URLImpl.set_hostname(instance, value);
    }

    pub fn get_port(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_port) @compileError("URLImpl declares no get_port: URL.port is not implemented");
        return try URLImpl.get_port(instance);
    }

    pub fn set_port(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_port) @compileError("URLImpl declares no set_port: URL.port is not implemented");
        try URLImpl.set_port(instance, value);
    }

    pub fn get_pathname(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_pathname) @compileError("URLImpl declares no get_pathname: URL.pathname is not implemented");
        return try URLImpl.get_pathname(instance);
    }

    pub fn set_pathname(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_pathname) @compileError("URLImpl declares no set_pathname: URL.pathname is not implemented");
        try URLImpl.set_pathname(instance, value);
    }

    pub fn get_search(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_search) @compileError("URLImpl declares no get_search: URL.search is not implemented");
        return try URLImpl.get_search(instance);
    }

    pub fn set_search(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_search) @compileError("URLImpl declares no set_search: URL.search is not implemented");
        try URLImpl.set_search(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_searchParams(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_searchParams) @compileError("URLImpl declares no get_searchParams: URL.searchParams is not implemented");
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
        if (comptime !implemented.get_hash) @compileError("URLImpl declares no get_hash: URL.hash is not implemented");
        return try URLImpl.get_hash(instance);
    }

    pub fn set_hash(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_hash) @compileError("URLImpl declares no set_hash: URL.hash is not implemented");
        try URLImpl.set_hash(instance, value);
    }

    pub fn call_toJSON(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.call_toJSON) @compileError("URLImpl declares no call_toJSON: URL.toJSON is not implemented");
        return try URLImpl.call_toJSON(instance);
    }

    pub fn call_static_canParse(instance: *runtime.Instance, url: runtime.USVString, base: webidl.Opt(runtime.USVString)) anyerror!bool {
        if (comptime !implemented.call_static_canParse) @compileError("URLImpl declares no call_static_canParse: URL.canParse is not implemented");

        return try URLImpl.call_static_canParse(instance, url, base);
    }

    /// Extended attributes: [Exposed=(Window,DedicatedWorker,SharedWorker)]
    pub fn call_static_createObjectURL(instance: *runtime.Instance, obj: BlobOrMediaSource) anyerror!runtime.DOMString {
        if (comptime !implemented.call_static_createObjectURL) @compileError("URLImpl declares no call_static_createObjectURL: URL.createObjectURL is not implemented");

        return try URLImpl.call_static_createObjectURL(instance, obj);
    }

    pub fn call_static_parse(instance: *runtime.Instance, url: runtime.USVString, base: webidl.Opt(runtime.USVString)) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_static_parse) @compileError("URLImpl declares no call_static_parse: URL.parse is not implemented");

        return try URLImpl.call_static_parse(instance, url, base);
    }

    /// Extended attributes: [Exposed=(Window,DedicatedWorker,SharedWorker)]
    pub fn call_static_revokeObjectURL(instance: *runtime.Instance, url: runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_static_revokeObjectURL) @compileError("URLImpl declares no call_static_revokeObjectURL: URL.revokeObjectURL is not implemented");

        return try URLImpl.call_static_revokeObjectURL(instance, url);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_href = @hasDecl(URLImpl, "get_href"),
        .set_href = @hasDecl(URLImpl, "set_href"),
        .get_origin = @hasDecl(URLImpl, "get_origin"),
        .get_protocol = @hasDecl(URLImpl, "get_protocol"),
        .set_protocol = @hasDecl(URLImpl, "set_protocol"),
        .get_username = @hasDecl(URLImpl, "get_username"),
        .set_username = @hasDecl(URLImpl, "set_username"),
        .get_password = @hasDecl(URLImpl, "get_password"),
        .set_password = @hasDecl(URLImpl, "set_password"),
        .get_host = @hasDecl(URLImpl, "get_host"),
        .set_host = @hasDecl(URLImpl, "set_host"),
        .get_hostname = @hasDecl(URLImpl, "get_hostname"),
        .set_hostname = @hasDecl(URLImpl, "set_hostname"),
        .get_port = @hasDecl(URLImpl, "get_port"),
        .set_port = @hasDecl(URLImpl, "set_port"),
        .get_pathname = @hasDecl(URLImpl, "get_pathname"),
        .set_pathname = @hasDecl(URLImpl, "set_pathname"),
        .get_search = @hasDecl(URLImpl, "get_search"),
        .set_search = @hasDecl(URLImpl, "set_search"),
        .get_searchParams = @hasDecl(URLImpl, "get_searchParams"),
        .get_hash = @hasDecl(URLImpl, "get_hash"),
        .set_hash = @hasDecl(URLImpl, "set_hash"),
        .call_toJSON = @hasDecl(URLImpl, "call_toJSON"),
        .call_static_canParse = @hasDecl(URLImpl, "call_static_canParse"),
        .call_static_createObjectURL = @hasDecl(URLImpl, "call_static_createObjectURL"),
        .call_static_parse = @hasDecl(URLImpl, "call_static_parse"),
        .call_static_revokeObjectURL = @hasDecl(URLImpl, "call_static_revokeObjectURL"),
        .call_constructor = @hasDecl(URLImpl, "call_constructor"),
    };
};
