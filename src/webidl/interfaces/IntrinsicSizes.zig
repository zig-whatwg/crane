//! Generated from: css-layout-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const IntrinsicSizesImpl = @import("impls").IntrinsicSizes;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

pub const IntrinsicSizes = struct {
    pub const Meta = struct {
        pub const name = "IntrinsicSizes";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "LayoutWorklet" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .LayoutWorklet = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("IntrinsicSizes", implemented, .{
            .{ "minContentSize", "get_minContentSize", null },
            .{ "maxContentSize", "get_maxContentSize", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("IntrinsicSizes", implemented, .{
            .{ "minContentSize", "get_minContentSize", null },
            .{ "maxContentSize", "get_maxContentSize", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("IntrinsicSizes", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*IntrinsicSizesImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_maxContentSize = if (implemented.get_maxContentSize) &get_maxContentSize else null,
        .get_minContentSize = if (implemented.get_minContentSize) &get_minContentSize else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("IntrinsicSizes has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(IntrinsicSizesImpl, "init") and @hasDecl(IntrinsicSizesImpl, "initOwn")) @compileError("IntrinsicSizesImpl defines both init and initOwn");
        if (comptime @hasDecl(IntrinsicSizesImpl, "init")) return IntrinsicSizesImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(IntrinsicSizesImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try IntrinsicSizesImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(IntrinsicSizesImpl, "init")) return false;
        if (comptime @hasDecl(IntrinsicSizesImpl, "construction_args")) {
            inline for (IntrinsicSizesImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(IntrinsicSizesImpl, "deinit") and @hasDecl(IntrinsicSizesImpl, "deinitOwn")) @compileError("IntrinsicSizesImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(IntrinsicSizesImpl, "deinit")) return IntrinsicSizesImpl.deinit(instance);
        if (comptime @hasDecl(IntrinsicSizesImpl, "deinitOwn")) IntrinsicSizesImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "IntrinsicSizes")) {
            if (comptime @hasDecl(impls.IntrinsicSizes, "installHooks")) impls.IntrinsicSizes.installHooks();
        }
    }

    pub fn get_minContentSize(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_minContentSize) @compileError("IntrinsicSizesImpl declares no get_minContentSize: IntrinsicSizes.minContentSize is not implemented");
        return try IntrinsicSizesImpl.get_minContentSize(instance);
    }

    pub fn get_maxContentSize(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_maxContentSize) @compileError("IntrinsicSizesImpl declares no get_maxContentSize: IntrinsicSizes.maxContentSize is not implemented");
        return try IntrinsicSizesImpl.get_maxContentSize(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_minContentSize = false, // IntrinsicSizesImpl.get_minContentSize is a NotImplemented stub
        .get_maxContentSize = false, // IntrinsicSizesImpl.get_maxContentSize is a NotImplemented stub
    };
};
