//! Generated from: digital-goods.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DigitalGoodsServiceImpl = @import("impls").DigitalGoodsService;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const DigitalGoodsService = struct {
    pub const Meta = struct {
        pub const name = "DigitalGoodsService";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("DigitalGoodsService", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getDetails", "call_getDetails", 1 },
            .{ "listPurchases", "call_listPurchases", 0 },
            .{ "listPurchaseHistory", "call_listPurchaseHistory", 0 },
            .{ "consume", "call_consume", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getDetails",
            "listPurchases",
            "listPurchaseHistory",
            "consume",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("DigitalGoodsService", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("DigitalGoodsService", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*DigitalGoodsServiceImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_consume = if (implemented.call_consume) &call_consume else null,
        .call_getDetails = if (implemented.call_getDetails) &call_getDetails else null,
        .call_listPurchaseHistory = if (implemented.call_listPurchaseHistory) &call_listPurchaseHistory else null,
        .call_listPurchases = if (implemented.call_listPurchases) &call_listPurchases else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("DigitalGoodsService has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(DigitalGoodsServiceImpl, "init") and @hasDecl(DigitalGoodsServiceImpl, "initOwn")) @compileError("DigitalGoodsServiceImpl defines both init and initOwn");
        if (comptime @hasDecl(DigitalGoodsServiceImpl, "init")) return DigitalGoodsServiceImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(DigitalGoodsServiceImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try DigitalGoodsServiceImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(DigitalGoodsServiceImpl, "init")) return false;
        if (comptime @hasDecl(DigitalGoodsServiceImpl, "construction_args")) {
            inline for (DigitalGoodsServiceImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(DigitalGoodsServiceImpl, "deinit") and @hasDecl(DigitalGoodsServiceImpl, "deinitOwn")) @compileError("DigitalGoodsServiceImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(DigitalGoodsServiceImpl, "deinit")) return DigitalGoodsServiceImpl.deinit(instance);
        if (comptime @hasDecl(DigitalGoodsServiceImpl, "deinitOwn")) DigitalGoodsServiceImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "DigitalGoodsService")) {
            if (comptime @hasDecl(impls.DigitalGoodsService, "installHooks")) impls.DigitalGoodsService.installHooks();
        }
    }

    pub fn call_listPurchases(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_listPurchases) @compileError("DigitalGoodsServiceImpl declares no call_listPurchases: DigitalGoodsService.listPurchases is not implemented");
        return try DigitalGoodsServiceImpl.call_listPurchases(instance);
    }

    pub fn call_getDetails(instance: *runtime.Instance, itemIds: []const runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getDetails) @compileError("DigitalGoodsServiceImpl declares no call_getDetails: DigitalGoodsService.getDetails is not implemented");

        return try DigitalGoodsServiceImpl.call_getDetails(instance, itemIds);
    }

    pub fn call_consume(instance: *runtime.Instance, purchaseToken: runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_consume) @compileError("DigitalGoodsServiceImpl declares no call_consume: DigitalGoodsService.consume is not implemented");

        return try DigitalGoodsServiceImpl.call_consume(instance, purchaseToken);
    }

    pub fn call_listPurchaseHistory(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_listPurchaseHistory) @compileError("DigitalGoodsServiceImpl declares no call_listPurchaseHistory: DigitalGoodsService.listPurchaseHistory is not implemented");
        return try DigitalGoodsServiceImpl.call_listPurchaseHistory(instance);
    }

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_getDetails", 0b1 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_listPurchases",
        "call_getDetails",
        "call_consume",
        "call_listPurchaseHistory",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_listPurchases = false, // DigitalGoodsServiceImpl.call_listPurchases is a NotImplemented stub
        .call_getDetails = false, // DigitalGoodsServiceImpl.call_getDetails is a NotImplemented stub
        .call_consume = false, // DigitalGoodsServiceImpl.call_consume is a NotImplemented stub
        .call_listPurchaseHistory = false, // DigitalGoodsServiceImpl.call_listPurchaseHistory is a NotImplemented stub
    };
};
