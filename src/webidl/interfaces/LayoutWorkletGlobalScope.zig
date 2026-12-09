//! Generated from: css-layout-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const LayoutWorkletGlobalScopeImpl = @import("impls").LayoutWorkletGlobalScope;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const WorkletGlobalScope = @import("interfaces").WorkletGlobalScope;
const VoidFunction = @import("callbacks").VoidFunction;
const DOMString = @import("typedefs").DOMString;

pub const LayoutWorkletGlobalScope = struct {
    pub const Meta = struct {
        pub const name = "LayoutWorkletGlobalScope";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = WorkletGlobalScope.State;
        pub const ParentInterface = WorkletGlobalScope;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Global", .value = .{ .identifier_list = &.{ "Worklet", "LayoutWorklet" } } },
            .{ .name = "Exposed", .value = .{ .identifier = "LayoutWorklet" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .LayoutWorklet = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("LayoutWorkletGlobalScope", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "registerLayout", "call_registerLayout", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "registerLayout",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("LayoutWorkletGlobalScope", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("LayoutWorkletGlobalScope", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*LayoutWorkletGlobalScopeImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_registerLayout = if (implemented.call_registerLayout) &call_registerLayout else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("LayoutWorkletGlobalScope has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(LayoutWorkletGlobalScopeImpl, "init") and @hasDecl(LayoutWorkletGlobalScopeImpl, "initOwn")) @compileError("LayoutWorkletGlobalScopeImpl defines both init and initOwn");
        if (comptime @hasDecl(LayoutWorkletGlobalScopeImpl, "init")) return LayoutWorkletGlobalScopeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(LayoutWorkletGlobalScopeImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try LayoutWorkletGlobalScopeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(LayoutWorkletGlobalScopeImpl, "init")) return false;
        if (comptime @hasDecl(LayoutWorkletGlobalScopeImpl, "construction_args")) {
            inline for (LayoutWorkletGlobalScopeImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return Meta.ParentInterface.takesConstructionArg(name);
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(LayoutWorkletGlobalScopeImpl, "deinit") and @hasDecl(LayoutWorkletGlobalScopeImpl, "deinitOwn")) @compileError("LayoutWorkletGlobalScopeImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(LayoutWorkletGlobalScopeImpl, "deinit")) return LayoutWorkletGlobalScopeImpl.deinit(instance);
        if (comptime @hasDecl(LayoutWorkletGlobalScopeImpl, "deinitOwn")) LayoutWorkletGlobalScopeImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "LayoutWorkletGlobalScope")) {
            if (comptime @hasDecl(impls.LayoutWorkletGlobalScope, "installHooks")) impls.LayoutWorkletGlobalScope.installHooks();
        }
    }

    pub fn call_registerLayout(instance: *runtime.Instance, name: runtime.DOMString, layoutCtor: VoidFunction) anyerror!void {
        if (comptime !implemented.call_registerLayout) @compileError("LayoutWorkletGlobalScopeImpl declares no call_registerLayout: LayoutWorkletGlobalScope.registerLayout is not implemented");

        return try LayoutWorkletGlobalScopeImpl.call_registerLayout(instance, name, layoutCtor);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_registerLayout = @hasDecl(LayoutWorkletGlobalScopeImpl, "call_registerLayout"),
    };
};
