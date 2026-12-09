//! Generated from: urlpattern.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const URLPatternImpl = @import("impls").URLPattern;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const URLPatternOptions = @import("dictionaries").URLPatternOptions;
const USVString = @import("typedefs").USVString;
const URLPatternResult = @import("dictionaries").URLPatternResult;
const URLPatternInput = @import("typedefs").URLPatternInput;

pub const URLPattern = struct {
    pub const Meta = struct {
        pub const name = "URLPattern";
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
        pub const properties = webidl.exposure.attributes("URLPattern", implemented, .{
            .{ "protocol", "get_protocol", null },
            .{ "username", "get_username", null },
            .{ "password", "get_password", null },
            .{ "hostname", "get_hostname", null },
            .{ "port", "get_port", null },
            .{ "pathname", "get_pathname", null },
            .{ "search", "get_search", null },
            .{ "hash", "get_hash", null },
            .{ "hasRegExpGroups", "get_hasRegExpGroups", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "test", "call_test", 0 },
            .{ "exec", "call_exec", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "test",
            "exec",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("URLPattern", implemented, .{
            .{ "protocol", "get_protocol", null },
            .{ "username", "get_username", null },
            .{ "password", "get_password", null },
            .{ "hostname", "get_hostname", null },
            .{ "port", "get_port", null },
            .{ "pathname", "get_pathname", null },
            .{ "search", "get_search", null },
            .{ "hash", "get_hash", null },
            .{ "hasRegExpGroups", "get_hasRegExpGroups", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("URLPattern", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*URLPatternImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_hasRegExpGroups = if (implemented.get_hasRegExpGroups) &get_hasRegExpGroups else null,
        .get_hash = if (implemented.get_hash) &get_hash else null,
        .get_hostname = if (implemented.get_hostname) &get_hostname else null,
        .get_password = if (implemented.get_password) &get_password else null,
        .get_pathname = if (implemented.get_pathname) &get_pathname else null,
        .get_port = if (implemented.get_port) &get_port else null,
        .get_protocol = if (implemented.get_protocol) &get_protocol else null,
        .get_search = if (implemented.get_search) &get_search else null,
        .get_username = if (implemented.get_username) &get_username else null,

        .call_exec = if (implemented.call_exec) &call_exec else null,
        .call_test = if (implemented.call_test) &call_test else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("URLPattern has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(URLPatternImpl, "init") and @hasDecl(URLPatternImpl, "initOwn")) @compileError("URLPatternImpl defines both init and initOwn");
        if (comptime @hasDecl(URLPatternImpl, "init")) return URLPatternImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(URLPatternImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try URLPatternImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(URLPatternImpl, "init")) return false;
        if (comptime @hasDecl(URLPatternImpl, "construction_args")) {
            inline for (URLPatternImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(URLPatternImpl, "deinit") and @hasDecl(URLPatternImpl, "deinitOwn")) @compileError("URLPatternImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(URLPatternImpl, "deinit")) return URLPatternImpl.deinit(instance);
        if (comptime @hasDecl(URLPatternImpl, "deinitOwn")) URLPatternImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "URLPattern")) {
            if (comptime @hasDecl(impls.URLPattern, "installHooks")) impls.URLPattern.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// Arguments for constructor (WebIDL overloading)
    pub const ConstructorArgs = union(enum) {
        /// constructor(input, baseURL, options)
        URLPatternInput_USVString_URLPatternOptions: struct {
            pub const webidl_arguments = true;
            input: URLPatternInput,
            baseURL: runtime.USVString,
            options: webidl.Opt(URLPatternOptions),
        },
        /// constructor(input, options)
        URLPatternInput_URLPatternOptions: struct {
            pub const webidl_arguments = true;
            input: webidl.Opt(URLPatternInput),
            options: webidl.Opt(URLPatternOptions),
        },
    };

    /// WebIDL overload set of the constructor: one entry per variant of
    /// ConstructorArgs, in its order, for the overload resolution algorithm
    /// (webidl.overload_resolution) the binding runs to pick the variant.
    pub const constructor_overloads = &[_]webidl.overload_resolution.Overload{
        .{ .function = "URLPatternInput_USVString_URLPatternOptions", .args = &.{ .{ .kinds = &.{ .string, .dictionary } }, .{ .kinds = &.{.string} }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
        .{ .function = "URLPatternInput_URLPatternOptions", .args = &.{ .{ .kinds = &.{ .string, .dictionary }, .optionality = .optional }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
    };

    /// WebIDL constructor (overloaded)
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, args: ConstructorArgs) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("URLPatternImpl declares no call_constructor: URLPattern's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(URLPatternImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try URLPatternImpl.call_constructor(instance, args);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try URLPatternImpl.call_constructor(ctx, args);
        }
    }

    pub fn get_protocol(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_protocol) @compileError("URLPatternImpl declares no get_protocol: URLPattern.protocol is not implemented");
        return try URLPatternImpl.get_protocol(instance);
    }

    pub fn get_username(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_username) @compileError("URLPatternImpl declares no get_username: URLPattern.username is not implemented");
        return try URLPatternImpl.get_username(instance);
    }

    pub fn get_password(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_password) @compileError("URLPatternImpl declares no get_password: URLPattern.password is not implemented");
        return try URLPatternImpl.get_password(instance);
    }

    pub fn get_hostname(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_hostname) @compileError("URLPatternImpl declares no get_hostname: URLPattern.hostname is not implemented");
        return try URLPatternImpl.get_hostname(instance);
    }

    pub fn get_port(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_port) @compileError("URLPatternImpl declares no get_port: URLPattern.port is not implemented");
        return try URLPatternImpl.get_port(instance);
    }

    pub fn get_pathname(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_pathname) @compileError("URLPatternImpl declares no get_pathname: URLPattern.pathname is not implemented");
        return try URLPatternImpl.get_pathname(instance);
    }

    pub fn get_search(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_search) @compileError("URLPatternImpl declares no get_search: URLPattern.search is not implemented");
        return try URLPatternImpl.get_search(instance);
    }

    pub fn get_hash(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_hash) @compileError("URLPatternImpl declares no get_hash: URLPattern.hash is not implemented");
        return try URLPatternImpl.get_hash(instance);
    }

    pub fn get_hasRegExpGroups(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_hasRegExpGroups) @compileError("URLPatternImpl declares no get_hasRegExpGroups: URLPattern.hasRegExpGroups is not implemented");
        return try URLPatternImpl.get_hasRegExpGroups(instance);
    }

    pub fn call_test(instance: *runtime.Instance, input: webidl.Opt(URLPatternInput), baseURL: webidl.Opt(runtime.USVString)) anyerror!bool {
        if (comptime !implemented.call_test) @compileError("URLPatternImpl declares no call_test: URLPattern.test is not implemented");

        return try URLPatternImpl.call_test(instance, input, baseURL);
    }

    pub fn call_exec(instance: *runtime.Instance, input: webidl.Opt(URLPatternInput), baseURL: webidl.Opt(runtime.USVString)) anyerror!?URLPatternResult {
        if (comptime !implemented.call_exec) @compileError("URLPatternImpl declares no call_exec: URLPattern.exec is not implemented");

        return try URLPatternImpl.call_exec(instance, input, baseURL);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_protocol = @hasDecl(URLPatternImpl, "get_protocol"),
        .get_username = @hasDecl(URLPatternImpl, "get_username"),
        .get_password = @hasDecl(URLPatternImpl, "get_password"),
        .get_hostname = @hasDecl(URLPatternImpl, "get_hostname"),
        .get_port = @hasDecl(URLPatternImpl, "get_port"),
        .get_pathname = @hasDecl(URLPatternImpl, "get_pathname"),
        .get_search = @hasDecl(URLPatternImpl, "get_search"),
        .get_hash = @hasDecl(URLPatternImpl, "get_hash"),
        .get_hasRegExpGroups = @hasDecl(URLPatternImpl, "get_hasRegExpGroups"),
        .call_test = @hasDecl(URLPatternImpl, "call_test"),
        .call_exec = @hasDecl(URLPatternImpl, "call_exec"),
        .call_constructor = @hasDecl(URLPatternImpl, "call_constructor"),
    };
};
