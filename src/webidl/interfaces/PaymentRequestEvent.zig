//! Generated from: web-based-payment-handler.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PaymentRequestEventImpl = @import("impls").PaymentRequestEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ExtendableEvent = @import("interfaces").ExtendableEvent;
const PaymentMethodData = @import("dictionaries").PaymentMethodData;
const WindowClient = @import("interfaces").WindowClient;
const PaymentShippingOption = @import("dictionaries").PaymentShippingOption;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const PaymentRequestEventInit = @import("dictionaries").PaymentRequestEventInit;
const AddressInit = @import("dictionaries").AddressInit;
const USVString = @import("typedefs").USVString;
const ExtendableEventInit = @import("dictionaries").ExtendableEventInit;
const EventTarget = @import("interfaces").EventTarget;
const PaymentDetailsModifier = @import("dictionaries").PaymentDetailsModifier;
const EventInit = @import("dictionaries").EventInit;
const PaymentRequestDetailsUpdate = @import("dictionaries").PaymentRequestDetailsUpdate;
const PaymentHandlerResponse = @import("dictionaries").PaymentHandlerResponse;
const DOMString = @import("typedefs").DOMString;

pub const PaymentRequestEvent = struct {
    pub const Meta = struct {
        pub const name = "PaymentRequestEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = ExtendableEvent.State;
        pub const ParentInterface = ExtendableEvent;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "ServiceWorker" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .ServiceWorker = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PaymentRequestEvent", implemented, .{
            .{ "topOrigin", "get_topOrigin", null },
            .{ "paymentRequestOrigin", "get_paymentRequestOrigin", null },
            .{ "paymentRequestId", "get_paymentRequestId", null },
            .{ "methodData", "get_methodData", null },
            .{ "total", "get_total", null },
            .{ "modifiers", "get_modifiers", null },
            .{ "paymentOptions", "get_paymentOptions", null },
            .{ "shippingOptions", "get_shippingOptions", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "methodData",
            "modifiers",
            "shippingOptions",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "openWindow", "call_openWindow", 1 },
            .{ "changePaymentMethod", "call_changePaymentMethod", 1 },
            .{ "changeShippingAddress", "call_changeShippingAddress", 0 },
            .{ "changeShippingOption", "call_changeShippingOption", 1 },
            .{ "respondWith", "call_respondWith", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "openWindow",
            "changePaymentMethod",
            "changeShippingAddress",
            "changeShippingOption",
            "respondWith",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
            "waitUntil",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PaymentRequestEvent", implemented, .{
            .{ "topOrigin", "get_topOrigin", null },
            .{ "paymentRequestOrigin", "get_paymentRequestOrigin", null },
            .{ "paymentRequestId", "get_paymentRequestId", null },
            .{ "methodData", "get_methodData", null },
            .{ "total", "get_total", null },
            .{ "modifiers", "get_modifiers", null },
            .{ "paymentOptions", "get_paymentOptions", null },
            .{ "shippingOptions", "get_shippingOptions", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PaymentRequestEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PaymentRequestEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_methodData = if (implemented.get_methodData) &get_methodData else null,
        .get_modifiers = if (implemented.get_modifiers) &get_modifiers else null,
        .get_paymentOptions = if (implemented.get_paymentOptions) &get_paymentOptions else null,
        .get_paymentRequestId = if (implemented.get_paymentRequestId) &get_paymentRequestId else null,
        .get_paymentRequestOrigin = if (implemented.get_paymentRequestOrigin) &get_paymentRequestOrigin else null,
        .get_shippingOptions = if (implemented.get_shippingOptions) &get_shippingOptions else null,
        .get_topOrigin = if (implemented.get_topOrigin) &get_topOrigin else null,
        .get_total = if (implemented.get_total) &get_total else null,

        .call_changePaymentMethod = if (implemented.call_changePaymentMethod) &call_changePaymentMethod else null,
        .call_changeShippingAddress = if (implemented.call_changeShippingAddress) &call_changeShippingAddress else null,
        .call_changeShippingOption = if (implemented.call_changeShippingOption) &call_changeShippingOption else null,
        .call_openWindow = if (implemented.call_openWindow) &call_openWindow else null,
        .call_respondWith = if (implemented.call_respondWith) &call_respondWith else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PaymentRequestEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PaymentRequestEventImpl, "init") and @hasDecl(PaymentRequestEventImpl, "initOwn")) @compileError("PaymentRequestEventImpl defines both init and initOwn");
        if (comptime @hasDecl(PaymentRequestEventImpl, "init")) return PaymentRequestEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(PaymentRequestEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try PaymentRequestEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PaymentRequestEventImpl, "init")) return false;
        if (comptime @hasDecl(PaymentRequestEventImpl, "construction_args")) {
            inline for (PaymentRequestEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PaymentRequestEventImpl, "deinit") and @hasDecl(PaymentRequestEventImpl, "deinitOwn")) @compileError("PaymentRequestEventImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PaymentRequestEventImpl, "deinit")) return PaymentRequestEventImpl.deinit(instance);
        if (comptime @hasDecl(PaymentRequestEventImpl, "deinitOwn")) PaymentRequestEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PaymentRequestEvent")) {
            if (comptime @hasDecl(impls.PaymentRequestEvent, "installHooks")) impls.PaymentRequestEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: webidl.Opt(PaymentRequestEventInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("PaymentRequestEventImpl declares no call_constructor: PaymentRequestEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(PaymentRequestEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try PaymentRequestEventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try PaymentRequestEventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    pub fn get_topOrigin(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_topOrigin) @compileError("PaymentRequestEventImpl declares no get_topOrigin: PaymentRequestEvent.topOrigin is not implemented");
        return try PaymentRequestEventImpl.get_topOrigin(instance);
    }

    pub fn get_paymentRequestOrigin(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_paymentRequestOrigin) @compileError("PaymentRequestEventImpl declares no get_paymentRequestOrigin: PaymentRequestEvent.paymentRequestOrigin is not implemented");
        return try PaymentRequestEventImpl.get_paymentRequestOrigin(instance);
    }

    pub fn get_paymentRequestId(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_paymentRequestId) @compileError("PaymentRequestEventImpl declares no get_paymentRequestId: PaymentRequestEvent.paymentRequestId is not implemented");
        return try PaymentRequestEventImpl.get_paymentRequestId(instance);
    }

    pub fn get_methodData(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_methodData) @compileError("PaymentRequestEventImpl declares no get_methodData: PaymentRequestEvent.methodData is not implemented");
        return try PaymentRequestEventImpl.get_methodData(instance);
    }

    pub fn get_total(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_total) @compileError("PaymentRequestEventImpl declares no get_total: PaymentRequestEvent.total is not implemented");
        return try PaymentRequestEventImpl.get_total(instance);
    }

    pub fn get_modifiers(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_modifiers) @compileError("PaymentRequestEventImpl declares no get_modifiers: PaymentRequestEvent.modifiers is not implemented");
        return try PaymentRequestEventImpl.get_modifiers(instance);
    }

    pub fn get_paymentOptions(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_paymentOptions) @compileError("PaymentRequestEventImpl declares no get_paymentOptions: PaymentRequestEvent.paymentOptions is not implemented");
        return try PaymentRequestEventImpl.get_paymentOptions(instance);
    }

    pub fn get_shippingOptions(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_shippingOptions) @compileError("PaymentRequestEventImpl declares no get_shippingOptions: PaymentRequestEvent.shippingOptions is not implemented");
        return try PaymentRequestEventImpl.get_shippingOptions(instance);
    }

    pub fn call_respondWith(instance: *runtime.Instance, handlerResponsePromise: runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_respondWith) @compileError("PaymentRequestEventImpl declares no call_respondWith: PaymentRequestEvent.respondWith is not implemented");

        return try PaymentRequestEventImpl.call_respondWith(instance, handlerResponsePromise);
    }

    pub fn call_openWindow(instance: *runtime.Instance, url: runtime.USVString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_openWindow) @compileError("PaymentRequestEventImpl declares no call_openWindow: PaymentRequestEvent.openWindow is not implemented");

        return try PaymentRequestEventImpl.call_openWindow(instance, url);
    }

    pub fn call_changeShippingOption(instance: *runtime.Instance, shippingOption: runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_changeShippingOption) @compileError("PaymentRequestEventImpl declares no call_changeShippingOption: PaymentRequestEvent.changeShippingOption is not implemented");

        return try PaymentRequestEventImpl.call_changeShippingOption(instance, shippingOption);
    }

    pub fn call_changeShippingAddress(instance: *runtime.Instance, shippingAddress: webidl.Opt(AddressInit)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_changeShippingAddress) @compileError("PaymentRequestEventImpl declares no call_changeShippingAddress: PaymentRequestEvent.changeShippingAddress is not implemented");

        return try PaymentRequestEventImpl.call_changeShippingAddress(instance, shippingAddress);
    }

    pub fn call_changePaymentMethod(instance: *runtime.Instance, methodName: runtime.DOMString, methodDetails: webidl.Opt(?runtime.JSValue)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_changePaymentMethod) @compileError("PaymentRequestEventImpl declares no call_changePaymentMethod: PaymentRequestEvent.changePaymentMethod is not implemented");

        return try PaymentRequestEventImpl.call_changePaymentMethod(instance, methodName, methodDetails);
    }

    /// WebIDL `object` arguments (or sequences of `object`): a value that is
    /// not an Object throws a TypeError (bit i = argument i).
    pub const object_arguments = .{
        .{ "call_changePaymentMethod", 0b10 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_openWindow",
        "call_changeShippingOption",
        "call_changeShippingAddress",
        "call_changePaymentMethod",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_topOrigin = false, // PaymentRequestEventImpl.get_topOrigin is a NotImplemented stub
        .get_paymentRequestOrigin = false, // PaymentRequestEventImpl.get_paymentRequestOrigin is a NotImplemented stub
        .get_paymentRequestId = false, // PaymentRequestEventImpl.get_paymentRequestId is a NotImplemented stub
        .get_methodData = false, // PaymentRequestEventImpl.get_methodData is a NotImplemented stub
        .get_total = false, // PaymentRequestEventImpl.get_total is a NotImplemented stub
        .get_modifiers = false, // PaymentRequestEventImpl.get_modifiers is a NotImplemented stub
        .get_paymentOptions = @hasDecl(PaymentRequestEventImpl, "get_paymentOptions"),
        .get_shippingOptions = @hasDecl(PaymentRequestEventImpl, "get_shippingOptions"),
        .call_respondWith = false, // PaymentRequestEventImpl.call_respondWith is a NotImplemented stub
        .call_openWindow = false, // PaymentRequestEventImpl.call_openWindow is a NotImplemented stub
        .call_changeShippingOption = false, // PaymentRequestEventImpl.call_changeShippingOption is a NotImplemented stub
        .call_changeShippingAddress = false, // PaymentRequestEventImpl.call_changeShippingAddress is a NotImplemented stub
        .call_changePaymentMethod = false, // PaymentRequestEventImpl.call_changePaymentMethod is a NotImplemented stub
        .call_constructor = @hasDecl(PaymentRequestEventImpl, "call_constructor"),
    };
};
