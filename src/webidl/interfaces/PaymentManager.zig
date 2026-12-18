//! Generated from: web-based-payment-handler.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PaymentManagerImpl = @import("impls").PaymentManager;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PaymentDelegation = @import("enums").PaymentDelegation;
const DOMString = @import("typedefs").DOMString;

pub const PaymentManager = struct {
    pub const Meta = struct {
        pub const name = "PaymentManager";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{"Window"} } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PaymentManager", implemented, .{
            .{ "userHint", "get_userHint", "set_userHint" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "enableDelegations", "call_enableDelegations", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "enableDelegations",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PaymentManager", implemented, .{
            .{ "userHint", "get_userHint", "set_userHint" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PaymentManager", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PaymentManagerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_userHint = if (implemented.get_userHint) &get_userHint else null,

        .set_userHint = if (implemented.set_userHint) &set_userHint else null,

        .call_enableDelegations = if (implemented.call_enableDelegations) &call_enableDelegations else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PaymentManager has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PaymentManagerImpl, "init") and @hasDecl(PaymentManagerImpl, "initOwn")) @compileError("PaymentManagerImpl defines both init and initOwn");
        if (comptime @hasDecl(PaymentManagerImpl, "init")) return PaymentManagerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(PaymentManagerImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try PaymentManagerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PaymentManagerImpl, "init")) return false;
        if (comptime @hasDecl(PaymentManagerImpl, "construction_args")) {
            inline for (PaymentManagerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PaymentManagerImpl, "deinit") and @hasDecl(PaymentManagerImpl, "deinitOwn")) @compileError("PaymentManagerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PaymentManagerImpl, "deinit")) return PaymentManagerImpl.deinit(instance);
        if (comptime @hasDecl(PaymentManagerImpl, "deinitOwn")) PaymentManagerImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PaymentManager")) {
            if (comptime @hasDecl(impls.PaymentManager, "installHooks")) impls.PaymentManager.installHooks();
        }
    }

    pub fn get_userHint(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_userHint) @compileError("PaymentManagerImpl declares no get_userHint: PaymentManager.userHint is not implemented");
        return try PaymentManagerImpl.get_userHint(instance);
    }

    pub fn set_userHint(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_userHint) @compileError("PaymentManagerImpl declares no set_userHint: PaymentManager.userHint is not implemented");
        try PaymentManagerImpl.set_userHint(instance, value);
    }

    pub fn call_enableDelegations(instance: *runtime.Instance, delegations: []const PaymentDelegation) anyerror!runtime.JSValue {
        if (comptime !implemented.call_enableDelegations) @compileError("PaymentManagerImpl declares no call_enableDelegations: PaymentManager.enableDelegations is not implemented");

        return try PaymentManagerImpl.call_enableDelegations(instance, delegations);
    }

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_enableDelegations", 0b1 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_enableDelegations",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_userHint = false, // PaymentManagerImpl.get_userHint is a NotImplemented stub
        .set_userHint = false, // PaymentManagerImpl.set_userHint is a NotImplemented stub
        .call_enableDelegations = false, // PaymentManagerImpl.call_enableDelegations is a NotImplemented stub
    };
};
