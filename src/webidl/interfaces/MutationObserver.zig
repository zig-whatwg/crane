//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MutationObserverImpl = @import("impls").MutationObserver;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const MutationCallback = @import("callbacks").MutationCallback;
const Node = @import("interfaces").Node;
const MutationRecord = @import("interfaces").MutationRecord;
const MutationObserverInit = @import("dictionaries").MutationObserverInit;

pub const MutationObserver = struct {
    pub const Meta = struct {
        pub const name = "MutationObserver";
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
        pub const properties = webidl.exposure.attributes("MutationObserver", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "observe", "call_observe", 1 },
            .{ "disconnect", "call_disconnect", 0 },
            .{ "takeRecords", "call_takeRecords", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "observe",
            "disconnect",
            "takeRecords",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("MutationObserver", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MutationObserver", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*MutationObserverImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_disconnect = if (implemented.call_disconnect) &call_disconnect else null,
        .call_observe = if (implemented.call_observe) &call_observe else null,
        .call_takeRecords = if (implemented.call_takeRecords) &call_takeRecords else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MutationObserver has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MutationObserverImpl, "init") and @hasDecl(MutationObserverImpl, "initOwn")) @compileError("MutationObserverImpl defines both init and initOwn");
        if (comptime @hasDecl(MutationObserverImpl, "init")) return MutationObserverImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(MutationObserverImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try MutationObserverImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MutationObserverImpl, "init")) return false;
        if (comptime @hasDecl(MutationObserverImpl, "construction_args")) {
            inline for (MutationObserverImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MutationObserverImpl, "deinit") and @hasDecl(MutationObserverImpl, "deinitOwn")) @compileError("MutationObserverImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MutationObserverImpl, "deinit")) return MutationObserverImpl.deinit(instance);
        if (comptime @hasDecl(MutationObserverImpl, "deinitOwn")) MutationObserverImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MutationObserver")) {
            if (comptime @hasDecl(impls.MutationObserver, "installHooks")) impls.MutationObserver.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, callback: MutationCallback) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("MutationObserverImpl declares no call_constructor: MutationObserver's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(MutationObserverImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try MutationObserverImpl.call_constructor(instance, callback);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try MutationObserverImpl.call_constructor(ctx, callback);
        }
    }

    pub fn call_observe(instance: *runtime.Instance, target: *runtime.Instance, options: webidl.Opt(MutationObserverInit)) anyerror!void {
        if (comptime !implemented.call_observe) @compileError("MutationObserverImpl declares no call_observe: MutationObserver.observe is not implemented");

        return try MutationObserverImpl.call_observe(instance, target, options);
    }

    pub fn call_disconnect(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_disconnect) @compileError("MutationObserverImpl declares no call_disconnect: MutationObserver.disconnect is not implemented");
        return try MutationObserverImpl.call_disconnect(instance);
    }

    pub fn call_takeRecords(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_takeRecords) @compileError("MutationObserverImpl declares no call_takeRecords: MutationObserver.takeRecords is not implemented");
        return try MutationObserverImpl.call_takeRecords(instance);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_observe", 0, "Node" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_observe = @hasDecl(MutationObserverImpl, "call_observe"),
        .call_disconnect = @hasDecl(MutationObserverImpl, "call_disconnect"),
        .call_takeRecords = @hasDecl(MutationObserverImpl, "call_takeRecords"),
        .call_constructor = @hasDecl(MutationObserverImpl, "call_constructor"),
    };
};
