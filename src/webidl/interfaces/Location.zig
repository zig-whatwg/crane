//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const LocationImpl = @import("impls").Location;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMStringList = @import("interfaces").DOMStringList;
const USVString = @import("typedefs").USVString;

pub const Location = struct {
    pub const Meta = struct {
        pub const name = "Location";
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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Location", implemented, .{
            .{ "href", "get_href", "set_href" },
            .{ "origin", "get_origin", null },
            .{ "protocol", "get_protocol", "set_protocol" },
            .{ "host", "get_host", "set_host" },
            .{ "hostname", "get_hostname", "set_hostname" },
            .{ "port", "get_port", "set_port" },
            .{ "pathname", "get_pathname", "set_pathname" },
            .{ "search", "get_search", "set_search" },
            .{ "hash", "get_hash", "set_hash" },
            .{ "ancestorOrigins", "get_ancestorOrigins", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "assign", "call_assign", 1 },
            .{ "replace", "call_replace", 1 },
            .{ "reload", "call_reload", 0 },
            .{ "toString", "get_href", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "assign",
            "replace",
            "reload",
            "toString",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Location", implemented, .{
            .{ "href", "get_href", "set_href" },
            .{ "origin", "get_origin", null },
            .{ "protocol", "get_protocol", "set_protocol" },
            .{ "host", "get_host", "set_host" },
            .{ "hostname", "get_hostname", "set_hostname" },
            .{ "port", "get_port", "set_port" },
            .{ "pathname", "get_pathname", "set_pathname" },
            .{ "search", "get_search", "set_search" },
            .{ "hash", "get_hash", "set_hash" },
            .{ "ancestorOrigins", "get_ancestorOrigins", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Location", implemented, .{});

        pub const has_constructor = false;
        pub const unforgeable_members = webidl.exposure.rows(.{ .{ implemented.get_href, "href" }, .{ implemented.get_href, "toString" }, .{ implemented.get_origin, "origin" }, .{ implemented.get_protocol, "protocol" }, .{ implemented.get_host, "host" }, .{ implemented.get_hostname, "hostname" }, .{ implemented.get_port, "port" }, .{ implemented.get_pathname, "pathname" }, .{ implemented.get_search, "search" }, .{ implemented.get_hash, "hash" }, .{ implemented.get_ancestorOrigins, "ancestorOrigins" }, .{ implemented.call_assign, "assign" }, .{ implemented.call_replace, "replace" }, .{ implemented.call_reload, "reload" } });
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*LocationImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_ancestorOrigins = if (implemented.get_ancestorOrigins) &get_ancestorOrigins else null,
        .get_hash = if (implemented.get_hash) &get_hash else null,
        .get_host = if (implemented.get_host) &get_host else null,
        .get_hostname = if (implemented.get_hostname) &get_hostname else null,
        .get_href = if (implemented.get_href) &get_href else null,
        .get_origin = if (implemented.get_origin) &get_origin else null,
        .get_pathname = if (implemented.get_pathname) &get_pathname else null,
        .get_port = if (implemented.get_port) &get_port else null,
        .get_protocol = if (implemented.get_protocol) &get_protocol else null,
        .get_search = if (implemented.get_search) &get_search else null,

        .set_hash = if (implemented.set_hash) &set_hash else null,
        .set_host = if (implemented.set_host) &set_host else null,
        .set_hostname = if (implemented.set_hostname) &set_hostname else null,
        .set_href = if (implemented.set_href) &set_href else null,
        .set_pathname = if (implemented.set_pathname) &set_pathname else null,
        .set_port = if (implemented.set_port) &set_port else null,
        .set_protocol = if (implemented.set_protocol) &set_protocol else null,
        .set_search = if (implemented.set_search) &set_search else null,

        .call_assign = if (implemented.call_assign) &call_assign else null,
        .call_reload = if (implemented.call_reload) &call_reload else null,
        .call_replace = if (implemented.call_replace) &call_replace else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Location has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(LocationImpl, "init") and @hasDecl(LocationImpl, "initOwn")) @compileError("LocationImpl defines both init and initOwn");
        if (comptime @hasDecl(LocationImpl, "init")) return LocationImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(LocationImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try LocationImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(LocationImpl, "init")) return false;
        if (comptime @hasDecl(LocationImpl, "construction_args")) {
            inline for (LocationImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(LocationImpl, "deinit") and @hasDecl(LocationImpl, "deinitOwn")) @compileError("LocationImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(LocationImpl, "deinit")) return LocationImpl.deinit(instance);
        if (comptime @hasDecl(LocationImpl, "deinitOwn")) LocationImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Location")) {
            if (comptime @hasDecl(impls.Location, "installHooks")) impls.Location.installHooks();
        }
    }

    /// Extended attributes: [LegacyUnforgeable], [Stringifier]
    pub fn get_href(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_href) @compileError("LocationImpl declares no get_href: Location.href is not implemented");
        return try LocationImpl.get_href(instance);
    }

    /// Extended attributes: [LegacyUnforgeable], [Stringifier]
    pub fn set_href(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_href) @compileError("LocationImpl declares no set_href: Location.href is not implemented");
        try LocationImpl.set_href(instance, value);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn get_origin(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_origin) @compileError("LocationImpl declares no get_origin: Location.origin is not implemented");
        return try LocationImpl.get_origin(instance);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn get_protocol(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_protocol) @compileError("LocationImpl declares no get_protocol: Location.protocol is not implemented");
        return try LocationImpl.get_protocol(instance);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn set_protocol(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_protocol) @compileError("LocationImpl declares no set_protocol: Location.protocol is not implemented");
        try LocationImpl.set_protocol(instance, value);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn get_host(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_host) @compileError("LocationImpl declares no get_host: Location.host is not implemented");
        return try LocationImpl.get_host(instance);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn set_host(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_host) @compileError("LocationImpl declares no set_host: Location.host is not implemented");
        try LocationImpl.set_host(instance, value);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn get_hostname(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_hostname) @compileError("LocationImpl declares no get_hostname: Location.hostname is not implemented");
        return try LocationImpl.get_hostname(instance);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn set_hostname(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_hostname) @compileError("LocationImpl declares no set_hostname: Location.hostname is not implemented");
        try LocationImpl.set_hostname(instance, value);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn get_port(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_port) @compileError("LocationImpl declares no get_port: Location.port is not implemented");
        return try LocationImpl.get_port(instance);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn set_port(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_port) @compileError("LocationImpl declares no set_port: Location.port is not implemented");
        try LocationImpl.set_port(instance, value);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn get_pathname(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_pathname) @compileError("LocationImpl declares no get_pathname: Location.pathname is not implemented");
        return try LocationImpl.get_pathname(instance);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn set_pathname(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_pathname) @compileError("LocationImpl declares no set_pathname: Location.pathname is not implemented");
        try LocationImpl.set_pathname(instance, value);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn get_search(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_search) @compileError("LocationImpl declares no get_search: Location.search is not implemented");
        return try LocationImpl.get_search(instance);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn set_search(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_search) @compileError("LocationImpl declares no set_search: Location.search is not implemented");
        try LocationImpl.set_search(instance, value);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn get_hash(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_hash) @compileError("LocationImpl declares no get_hash: Location.hash is not implemented");
        return try LocationImpl.get_hash(instance);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn set_hash(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
        if (comptime !implemented.set_hash) @compileError("LocationImpl declares no set_hash: Location.hash is not implemented");
        try LocationImpl.set_hash(instance, value);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn get_ancestorOrigins(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_ancestorOrigins) @compileError("LocationImpl declares no get_ancestorOrigins: Location.ancestorOrigins is not implemented");
        return try LocationImpl.get_ancestorOrigins(instance);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn call_replace(instance: *runtime.Instance, url: runtime.USVString) anyerror!void {
        if (comptime !implemented.call_replace) @compileError("LocationImpl declares no call_replace: Location.replace is not implemented");

        return try LocationImpl.call_replace(instance, url);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn call_assign(instance: *runtime.Instance, url: runtime.USVString) anyerror!void {
        if (comptime !implemented.call_assign) @compileError("LocationImpl declares no call_assign: Location.assign is not implemented");

        return try LocationImpl.call_assign(instance, url);
    }

    /// Extended attributes: [LegacyUnforgeable]
    pub fn call_reload(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_reload) @compileError("LocationImpl declares no call_reload: Location.reload is not implemented");
        return try LocationImpl.call_reload(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_href = @hasDecl(LocationImpl, "get_href"),
        .set_href = @hasDecl(LocationImpl, "set_href"),
        .get_origin = @hasDecl(LocationImpl, "get_origin"),
        .get_protocol = @hasDecl(LocationImpl, "get_protocol"),
        .set_protocol = @hasDecl(LocationImpl, "set_protocol"),
        .get_host = @hasDecl(LocationImpl, "get_host"),
        .set_host = @hasDecl(LocationImpl, "set_host"),
        .get_hostname = @hasDecl(LocationImpl, "get_hostname"),
        .set_hostname = @hasDecl(LocationImpl, "set_hostname"),
        .get_port = @hasDecl(LocationImpl, "get_port"),
        .set_port = @hasDecl(LocationImpl, "set_port"),
        .get_pathname = @hasDecl(LocationImpl, "get_pathname"),
        .set_pathname = @hasDecl(LocationImpl, "set_pathname"),
        .get_search = @hasDecl(LocationImpl, "get_search"),
        .set_search = @hasDecl(LocationImpl, "set_search"),
        .get_hash = @hasDecl(LocationImpl, "get_hash"),
        .set_hash = @hasDecl(LocationImpl, "set_hash"),
        .get_ancestorOrigins = @hasDecl(LocationImpl, "get_ancestorOrigins"),
        .call_replace = @hasDecl(LocationImpl, "call_replace"),
        .call_assign = @hasDecl(LocationImpl, "call_assign"),
        .call_reload = @hasDecl(LocationImpl, "call_reload"),
    };
};
