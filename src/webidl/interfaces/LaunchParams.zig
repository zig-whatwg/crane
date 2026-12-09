//! Generated from: web-app-launch.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const LaunchParamsImpl = @import("impls").LaunchParams;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;
const FileSystemHandle = @import("interfaces").FileSystemHandle;

pub const LaunchParams = struct {
    pub const Meta = struct {
        pub const name = "LaunchParams";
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
        pub const properties = webidl.exposure.attributes("LaunchParams", implemented, .{
            .{ "targetURL", "get_targetURL", null },
            .{ "files", "get_files", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "files",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("LaunchParams", implemented, .{
            .{ "targetURL", "get_targetURL", null },
            .{ "files", "get_files", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("LaunchParams", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*LaunchParamsImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_files = if (implemented.get_files) &get_files else null,
        .get_targetURL = if (implemented.get_targetURL) &get_targetURL else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("LaunchParams has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(LaunchParamsImpl, "init") and @hasDecl(LaunchParamsImpl, "initOwn")) @compileError("LaunchParamsImpl defines both init and initOwn");
        if (comptime @hasDecl(LaunchParamsImpl, "init")) return LaunchParamsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(LaunchParamsImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try LaunchParamsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(LaunchParamsImpl, "init")) return false;
        if (comptime @hasDecl(LaunchParamsImpl, "construction_args")) {
            inline for (LaunchParamsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(LaunchParamsImpl, "deinit") and @hasDecl(LaunchParamsImpl, "deinitOwn")) @compileError("LaunchParamsImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(LaunchParamsImpl, "deinit")) return LaunchParamsImpl.deinit(instance);
        if (comptime @hasDecl(LaunchParamsImpl, "deinitOwn")) LaunchParamsImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "LaunchParams")) {
            if (comptime @hasDecl(impls.LaunchParams, "installHooks")) impls.LaunchParams.installHooks();
        }
    }

    pub fn get_targetURL(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_targetURL) @compileError("LaunchParamsImpl declares no get_targetURL: LaunchParams.targetURL is not implemented");
        return try LaunchParamsImpl.get_targetURL(instance);
    }

    pub fn get_files(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_files) @compileError("LaunchParamsImpl declares no get_files: LaunchParams.files is not implemented");
        return try LaunchParamsImpl.get_files(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_targetURL = @hasDecl(LaunchParamsImpl, "get_targetURL"),
        .get_files = false, // LaunchParamsImpl.get_files is a NotImplemented stub
    };
};
