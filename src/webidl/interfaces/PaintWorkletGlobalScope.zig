//! Generated from: css-paint-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PaintWorkletGlobalScopeImpl = @import("impls").PaintWorkletGlobalScope;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const WorkletGlobalScope = @import("interfaces").WorkletGlobalScope;
const VoidFunction = @import("callbacks").VoidFunction;
const DOMString = @import("typedefs").DOMString;

pub const PaintWorkletGlobalScope = struct {
    pub const Meta = struct {
        pub const name = "PaintWorkletGlobalScope";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = WorkletGlobalScope.State;
        pub const ParentInterface = WorkletGlobalScope;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Global", .value = .{ .identifier_list = &.{ "Worklet", "PaintWorklet" } } },
            .{ .name = "Exposed", .value = .{ .identifier = "PaintWorklet" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .PaintWorklet = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PaintWorkletGlobalScope", implemented, .{
            .{ "devicePixelRatio", "get_devicePixelRatio", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "registerPaint", "call_registerPaint", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "registerPaint",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PaintWorkletGlobalScope", implemented, .{
            .{ "devicePixelRatio", "get_devicePixelRatio", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PaintWorkletGlobalScope", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PaintWorkletGlobalScopeImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_devicePixelRatio = if (implemented.get_devicePixelRatio) &get_devicePixelRatio else null,

        .call_registerPaint = if (implemented.call_registerPaint) &call_registerPaint else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PaintWorkletGlobalScope has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PaintWorkletGlobalScopeImpl, "init") and @hasDecl(PaintWorkletGlobalScopeImpl, "initOwn")) @compileError("PaintWorkletGlobalScopeImpl defines both init and initOwn");
        if (comptime @hasDecl(PaintWorkletGlobalScopeImpl, "init")) return PaintWorkletGlobalScopeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(PaintWorkletGlobalScopeImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try PaintWorkletGlobalScopeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PaintWorkletGlobalScopeImpl, "init")) return false;
        if (comptime @hasDecl(PaintWorkletGlobalScopeImpl, "construction_args")) {
            inline for (PaintWorkletGlobalScopeImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PaintWorkletGlobalScopeImpl, "deinit") and @hasDecl(PaintWorkletGlobalScopeImpl, "deinitOwn")) @compileError("PaintWorkletGlobalScopeImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PaintWorkletGlobalScopeImpl, "deinit")) return PaintWorkletGlobalScopeImpl.deinit(instance);
        if (comptime @hasDecl(PaintWorkletGlobalScopeImpl, "deinitOwn")) PaintWorkletGlobalScopeImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PaintWorkletGlobalScope")) {
            if (comptime @hasDecl(impls.PaintWorkletGlobalScope, "installHooks")) impls.PaintWorkletGlobalScope.installHooks();
        }
    }

    pub fn get_devicePixelRatio(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_devicePixelRatio) @compileError("PaintWorkletGlobalScopeImpl declares no get_devicePixelRatio: PaintWorkletGlobalScope.devicePixelRatio is not implemented");
        return try PaintWorkletGlobalScopeImpl.get_devicePixelRatio(instance);
    }

    pub fn call_registerPaint(instance: *runtime.Instance, name: runtime.DOMString, paintCtor: VoidFunction) anyerror!void {
        if (comptime !implemented.call_registerPaint) @compileError("PaintWorkletGlobalScopeImpl declares no call_registerPaint: PaintWorkletGlobalScope.registerPaint is not implemented");

        return try PaintWorkletGlobalScopeImpl.call_registerPaint(instance, name, paintCtor);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_devicePixelRatio = false, // PaintWorkletGlobalScopeImpl.get_devicePixelRatio is a NotImplemented stub
        .call_registerPaint = @hasDecl(PaintWorkletGlobalScopeImpl, "call_registerPaint"),
    };
};
