//! Generated from: payment-request.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PaymentRequestImpl = @import("impls").PaymentRequest;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const EventHandler = @import("typedefs").EventHandler;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const PaymentMethodData = @import("dictionaries").PaymentMethodData;
const PaymentShippingType = @import("enums").PaymentShippingType;
const SecurePaymentConfirmationAvailability = @import("enums").SecurePaymentConfirmationAvailability;
const PaymentOptions = @import("dictionaries").PaymentOptions;
const Observable = @import("interfaces").Observable;
const SecurePaymentConfirmationCapabilities = @import("typedefs").SecurePaymentConfirmationCapabilities;
const Event = @import("interfaces").Event;
const PaymentDetailsInit = @import("dictionaries").PaymentDetailsInit;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const PaymentResponse = @import("interfaces").PaymentResponse;
const ContactAddress = @import("interfaces").ContactAddress;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const PaymentDetailsUpdate = @import("dictionaries").PaymentDetailsUpdate;

pub const PaymentRequest = struct {
    pub const Meta = struct {
        pub const name = "PaymentRequest";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PaymentRequest", implemented, .{
            .{ "id", "get_id", null },
            .{ "shippingAddress", "get_shippingAddress", null },
            .{ "shippingOption", "get_shippingOption", null },
            .{ "shippingType", "get_shippingType", null },
            .{ "onshippingaddresschange", "get_onshippingaddresschange", "set_onshippingaddresschange" },
            .{ "onshippingoptionchange", "get_onshippingoptionchange", "set_onshippingoptionchange" },
            .{ "onpaymentmethodchange", "get_onpaymentmethodchange", "set_onpaymentmethodchange" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "show", "call_show", 0 },
            .{ "abort", "call_abort", 0 },
            .{ "canMakePayment", "call_canMakePayment", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "securePaymentConfirmationAvailability", "call_static_securePaymentConfirmationAvailability", 0 },
            .{ "getSecurePaymentConfirmationCapabilities", "call_static_getSecurePaymentConfirmationCapabilities", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "show",
            "abort",
            "canMakePayment",
            "securePaymentConfirmationAvailability",
            "getSecurePaymentConfirmationCapabilities",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PaymentRequest", implemented, .{
            .{ "id", "get_id", null },
            .{ "shippingAddress", "get_shippingAddress", null },
            .{ "shippingOption", "get_shippingOption", null },
            .{ "shippingType", "get_shippingType", null },
            .{ "onshippingaddresschange", "get_onshippingaddresschange", "set_onshippingaddresschange" },
            .{ "onshippingoptionchange", "get_onshippingoptionchange", "set_onshippingoptionchange" },
            .{ "onpaymentmethodchange", "get_onpaymentmethodchange", "set_onpaymentmethodchange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PaymentRequest", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PaymentRequestImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_id = if (implemented.get_id) &get_id else null,
        .get_onpaymentmethodchange = if (implemented.get_onpaymentmethodchange) &get_onpaymentmethodchange else null,
        .get_onshippingaddresschange = if (implemented.get_onshippingaddresschange) &get_onshippingaddresschange else null,
        .get_onshippingoptionchange = if (implemented.get_onshippingoptionchange) &get_onshippingoptionchange else null,
        .get_shippingAddress = if (implemented.get_shippingAddress) &get_shippingAddress else null,
        .get_shippingOption = if (implemented.get_shippingOption) &get_shippingOption else null,
        .get_shippingType = if (implemented.get_shippingType) &get_shippingType else null,

        .set_onpaymentmethodchange = if (implemented.set_onpaymentmethodchange) &set_onpaymentmethodchange else null,
        .set_onshippingaddresschange = if (implemented.set_onshippingaddresschange) &set_onshippingaddresschange else null,
        .set_onshippingoptionchange = if (implemented.set_onshippingoptionchange) &set_onshippingoptionchange else null,

        .call_abort = if (implemented.call_abort) &call_abort else null,
        .call_canMakePayment = if (implemented.call_canMakePayment) &call_canMakePayment else null,
        .call_show = if (implemented.call_show) &call_show else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PaymentRequest has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PaymentRequestImpl, "init") and @hasDecl(PaymentRequestImpl, "initOwn")) @compileError("PaymentRequestImpl defines both init and initOwn");
        if (comptime @hasDecl(PaymentRequestImpl, "init")) return PaymentRequestImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(PaymentRequestImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try PaymentRequestImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PaymentRequestImpl, "init")) return false;
        if (comptime @hasDecl(PaymentRequestImpl, "construction_args")) {
            inline for (PaymentRequestImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PaymentRequestImpl, "deinit") and @hasDecl(PaymentRequestImpl, "deinitOwn")) @compileError("PaymentRequestImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PaymentRequestImpl, "deinit")) return PaymentRequestImpl.deinit(instance);
        if (comptime @hasDecl(PaymentRequestImpl, "deinitOwn")) PaymentRequestImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PaymentRequest")) {
            if (comptime @hasDecl(impls.PaymentRequest, "installHooks")) impls.PaymentRequest.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL sequence constructor arguments, converted in their place, never a
    /// variadic (bit i = argument i).
    pub const constructor_sequence_arguments: u32 = 0b1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, methodData: []const PaymentMethodData, details: PaymentDetailsInit, options: webidl.Opt(PaymentOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("PaymentRequestImpl declares no call_constructor: PaymentRequest's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(PaymentRequestImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try PaymentRequestImpl.call_constructor(instance, methodData, details, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try PaymentRequestImpl.call_constructor(ctx, methodData, details, options);
        }
    }

    pub fn get_id(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_id) @compileError("PaymentRequestImpl declares no get_id: PaymentRequest.id is not implemented");
        return try PaymentRequestImpl.get_id(instance);
    }

    pub fn get_shippingAddress(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_shippingAddress) @compileError("PaymentRequestImpl declares no get_shippingAddress: PaymentRequest.shippingAddress is not implemented");
        return try PaymentRequestImpl.get_shippingAddress(instance);
    }

    pub fn get_shippingOption(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_shippingOption) @compileError("PaymentRequestImpl declares no get_shippingOption: PaymentRequest.shippingOption is not implemented");
        return try PaymentRequestImpl.get_shippingOption(instance);
    }

    pub fn get_shippingType(instance: *runtime.Instance) anyerror!?PaymentShippingType {
        if (comptime !implemented.get_shippingType) @compileError("PaymentRequestImpl declares no get_shippingType: PaymentRequest.shippingType is not implemented");
        return try PaymentRequestImpl.get_shippingType(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onshippingaddresschange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(PaymentRequestImpl, "get_onshippingaddresschange")) @compileError("PaymentRequestImpl.get_onshippingaddresschange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onshippingaddresschange");
    }

    pub fn set_onshippingaddresschange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(PaymentRequestImpl, "set_onshippingaddresschange")) @compileError("PaymentRequestImpl.set_onshippingaddresschange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onshippingaddresschange", value);
    }

    pub fn get_onshippingoptionchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(PaymentRequestImpl, "get_onshippingoptionchange")) @compileError("PaymentRequestImpl.get_onshippingoptionchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onshippingoptionchange");
    }

    pub fn set_onshippingoptionchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(PaymentRequestImpl, "set_onshippingoptionchange")) @compileError("PaymentRequestImpl.set_onshippingoptionchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onshippingoptionchange", value);
    }

    pub fn get_onpaymentmethodchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(PaymentRequestImpl, "get_onpaymentmethodchange")) @compileError("PaymentRequestImpl.get_onpaymentmethodchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onpaymentmethodchange");
    }

    pub fn set_onpaymentmethodchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(PaymentRequestImpl, "set_onpaymentmethodchange")) @compileError("PaymentRequestImpl.set_onpaymentmethodchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onpaymentmethodchange", value);
    }

    /// Extended attributes: [NewObject]
    pub fn call_abort(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_abort) @compileError("PaymentRequestImpl declares no call_abort: PaymentRequest.abort is not implemented");
        // [NewObject] - Caller owns the returned object
        return try PaymentRequestImpl.call_abort(instance);
    }

    pub fn call_static_getSecurePaymentConfirmationCapabilities(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_getSecurePaymentConfirmationCapabilities) @compileError("PaymentRequestImpl declares no call_static_getSecurePaymentConfirmationCapabilities: PaymentRequest.getSecurePaymentConfirmationCapabilities is not implemented");
        return try PaymentRequestImpl.call_static_getSecurePaymentConfirmationCapabilities(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_canMakePayment(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_canMakePayment) @compileError("PaymentRequestImpl declares no call_canMakePayment: PaymentRequest.canMakePayment is not implemented");
        // [NewObject] - Caller owns the returned object
        return try PaymentRequestImpl.call_canMakePayment(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_show(instance: *runtime.Instance, detailsPromise: webidl.Opt(runtime.JSValue)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_show) @compileError("PaymentRequestImpl declares no call_show: PaymentRequest.show is not implemented");
        // [NewObject] - Caller owns the returned object

        return try PaymentRequestImpl.call_show(instance, detailsPromise);
    }

    pub fn call_static_securePaymentConfirmationAvailability(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_securePaymentConfirmationAvailability) @compileError("PaymentRequestImpl declares no call_static_securePaymentConfirmationAvailability: PaymentRequest.securePaymentConfirmationAvailability is not implemented");
        return try PaymentRequestImpl.call_static_securePaymentConfirmationAvailability(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onshippingaddresschange", "set_onshippingoptionchange", "set_onpaymentmethodchange" };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_abort",
        "call_static_getSecurePaymentConfirmationCapabilities",
        "call_canMakePayment",
        "call_show",
        "call_static_securePaymentConfirmationAvailability",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_id = false, // PaymentRequestImpl.get_id is a NotImplemented stub
        .get_shippingAddress = @hasDecl(PaymentRequestImpl, "get_shippingAddress"),
        .get_shippingOption = @hasDecl(PaymentRequestImpl, "get_shippingOption"),
        .get_shippingType = @hasDecl(PaymentRequestImpl, "get_shippingType"),
        .get_onshippingaddresschange = true,
        .set_onshippingaddresschange = true,
        .get_onshippingoptionchange = true,
        .set_onshippingoptionchange = true,
        .get_onpaymentmethodchange = true,
        .set_onpaymentmethodchange = true,
        .call_abort = false, // PaymentRequestImpl.call_abort is a NotImplemented stub
        .call_static_getSecurePaymentConfirmationCapabilities = false, // PaymentRequestImpl.call_static_getSecurePaymentConfirmationCapabilities is a NotImplemented stub
        .call_canMakePayment = false, // PaymentRequestImpl.call_canMakePayment is a NotImplemented stub
        .call_show = false, // PaymentRequestImpl.call_show is a NotImplemented stub
        .call_static_securePaymentConfirmationAvailability = false, // PaymentRequestImpl.call_static_securePaymentConfirmationAvailability is a NotImplemented stub
        .call_constructor = @hasDecl(PaymentRequestImpl, "call_constructor"),
    };
};
