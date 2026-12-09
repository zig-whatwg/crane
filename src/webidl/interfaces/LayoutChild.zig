//! Generated from: css-layout-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const LayoutChildImpl = @import("impls").LayoutChild;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const LayoutFragment = @import("interfaces").LayoutFragment;
const IntrinsicSizes = @import("interfaces").IntrinsicSizes;
const ChildBreakToken = @import("interfaces").ChildBreakToken;
const LayoutConstraintsOptions = @import("dictionaries").LayoutConstraintsOptions;

pub const LayoutChild = struct {
    pub const Meta = struct {
        pub const name = "LayoutChild";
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
        pub const properties = webidl.exposure.attributes("LayoutChild", implemented, .{
            .{ "styleMap", "get_styleMap", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "intrinsicSizes", "call_intrinsicSizes", 0 },
            .{ "layoutNextFragment", "call_layoutNextFragment", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "intrinsicSizes",
            "layoutNextFragment",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("LayoutChild", implemented, .{
            .{ "styleMap", "get_styleMap", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("LayoutChild", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*LayoutChildImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_styleMap = if (implemented.get_styleMap) &get_styleMap else null,

        .call_intrinsicSizes = if (implemented.call_intrinsicSizes) &call_intrinsicSizes else null,
        .call_layoutNextFragment = if (implemented.call_layoutNextFragment) &call_layoutNextFragment else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("LayoutChild has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(LayoutChildImpl, "init") and @hasDecl(LayoutChildImpl, "initOwn")) @compileError("LayoutChildImpl defines both init and initOwn");
        if (comptime @hasDecl(LayoutChildImpl, "init")) return LayoutChildImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(LayoutChildImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try LayoutChildImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(LayoutChildImpl, "init")) return false;
        if (comptime @hasDecl(LayoutChildImpl, "construction_args")) {
            inline for (LayoutChildImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(LayoutChildImpl, "deinit") and @hasDecl(LayoutChildImpl, "deinitOwn")) @compileError("LayoutChildImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(LayoutChildImpl, "deinit")) return LayoutChildImpl.deinit(instance);
        if (comptime @hasDecl(LayoutChildImpl, "deinitOwn")) LayoutChildImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "LayoutChild")) {
            if (comptime @hasDecl(impls.LayoutChild, "installHooks")) impls.LayoutChild.installHooks();
        }
    }

    pub fn get_styleMap(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_styleMap) @compileError("LayoutChildImpl declares no get_styleMap: LayoutChild.styleMap is not implemented");
        return try LayoutChildImpl.get_styleMap(instance);
    }

    pub fn call_intrinsicSizes(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_intrinsicSizes) @compileError("LayoutChildImpl declares no call_intrinsicSizes: LayoutChild.intrinsicSizes is not implemented");
        return try LayoutChildImpl.call_intrinsicSizes(instance);
    }

    pub fn call_layoutNextFragment(instance: *runtime.Instance, constraints: LayoutConstraintsOptions, breakToken: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_layoutNextFragment) @compileError("LayoutChildImpl declares no call_layoutNextFragment: LayoutChild.layoutNextFragment is not implemented");

        return try LayoutChildImpl.call_layoutNextFragment(instance, constraints, breakToken);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_layoutNextFragment", 1, "ChildBreakToken" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_intrinsicSizes",
        "call_layoutNextFragment",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_styleMap = false, // LayoutChildImpl.get_styleMap is a NotImplemented stub
        .call_intrinsicSizes = false, // LayoutChildImpl.call_intrinsicSizes is a NotImplemented stub
        .call_layoutNextFragment = false, // LayoutChildImpl.call_layoutNextFragment is a NotImplemented stub
    };
};
