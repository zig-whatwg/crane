//! Generated from: payment-request.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PaymentResponseImpl = @import("impls").PaymentResponse;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const PaymentComplete = @import("enums").PaymentComplete;
const PaymentValidationErrors = @import("dictionaries").PaymentValidationErrors;
const PaymentCompleteDetails = @import("dictionaries").PaymentCompleteDetails;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const ContactAddress = @import("interfaces").ContactAddress;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const EventHandler = @import("typedefs").EventHandler;

pub const PaymentResponse = struct {
    pub const Meta = struct {
        pub const name = "PaymentResponse";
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
        pub const properties = webidl.exposure.attributes("PaymentResponse", implemented, .{
            .{ "requestId", "get_requestId", null },
            .{ "methodName", "get_methodName", null },
            .{ "details", "get_details", null },
            .{ "shippingAddress", "get_shippingAddress", null },
            .{ "shippingOption", "get_shippingOption", null },
            .{ "payerName", "get_payerName", null },
            .{ "payerEmail", "get_payerEmail", null },
            .{ "payerPhone", "get_payerPhone", null },
            .{ "onpayerdetailchange", "get_onpayerdetailchange", "set_onpayerdetailchange" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "toJSON", "call_toJSON", 0 },
            .{ "complete", "call_complete", 0 },
            .{ "retry", "call_retry", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "toJSON",
            "complete",
            "retry",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PaymentResponse", implemented, .{
            .{ "requestId", "get_requestId", null },
            .{ "methodName", "get_methodName", null },
            .{ "details", "get_details", null },
            .{ "shippingAddress", "get_shippingAddress", null },
            .{ "shippingOption", "get_shippingOption", null },
            .{ "payerName", "get_payerName", null },
            .{ "payerEmail", "get_payerEmail", null },
            .{ "payerPhone", "get_payerPhone", null },
            .{ "onpayerdetailchange", "get_onpayerdetailchange", "set_onpayerdetailchange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PaymentResponse", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PaymentResponseImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").PaymentResponse.implemented.get_requestId, .{ "requestId", @import("interfaces").PaymentResponse, "get_requestId" } },
        .{ @import("interfaces").PaymentResponse.implemented.get_methodName, .{ "methodName", @import("interfaces").PaymentResponse, "get_methodName" } },
        .{ @import("interfaces").PaymentResponse.implemented.get_details, .{ "details", @import("interfaces").PaymentResponse, "get_details" } },
        .{ @import("interfaces").PaymentResponse.implemented.get_shippingAddress, .{ "shippingAddress", @import("interfaces").PaymentResponse, "get_shippingAddress" } },
        .{ @import("interfaces").PaymentResponse.implemented.get_shippingOption, .{ "shippingOption", @import("interfaces").PaymentResponse, "get_shippingOption" } },
        .{ @import("interfaces").PaymentResponse.implemented.get_payerName, .{ "payerName", @import("interfaces").PaymentResponse, "get_payerName" } },
        .{ @import("interfaces").PaymentResponse.implemented.get_payerEmail, .{ "payerEmail", @import("interfaces").PaymentResponse, "get_payerEmail" } },
        .{ @import("interfaces").PaymentResponse.implemented.get_payerPhone, .{ "payerPhone", @import("interfaces").PaymentResponse, "get_payerPhone" } },
    });

    const delegates = .{
        .get_details = if (implemented.get_details) &get_details else null,
        .get_methodName = if (implemented.get_methodName) &get_methodName else null,
        .get_onpayerdetailchange = if (implemented.get_onpayerdetailchange) &get_onpayerdetailchange else null,
        .get_payerEmail = if (implemented.get_payerEmail) &get_payerEmail else null,
        .get_payerName = if (implemented.get_payerName) &get_payerName else null,
        .get_payerPhone = if (implemented.get_payerPhone) &get_payerPhone else null,
        .get_requestId = if (implemented.get_requestId) &get_requestId else null,
        .get_shippingAddress = if (implemented.get_shippingAddress) &get_shippingAddress else null,
        .get_shippingOption = if (implemented.get_shippingOption) &get_shippingOption else null,

        .set_onpayerdetailchange = if (implemented.set_onpayerdetailchange) &set_onpayerdetailchange else null,

        .call_complete = if (implemented.call_complete) &call_complete else null,
        .call_retry = if (implemented.call_retry) &call_retry else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PaymentResponse has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PaymentResponseImpl, "init") and @hasDecl(PaymentResponseImpl, "initOwn")) @compileError("PaymentResponseImpl defines both init and initOwn");
        if (comptime @hasDecl(PaymentResponseImpl, "init")) return PaymentResponseImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(PaymentResponseImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try PaymentResponseImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PaymentResponseImpl, "init")) return false;
        if (comptime @hasDecl(PaymentResponseImpl, "construction_args")) {
            inline for (PaymentResponseImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PaymentResponseImpl, "deinit") and @hasDecl(PaymentResponseImpl, "deinitOwn")) @compileError("PaymentResponseImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PaymentResponseImpl, "deinit")) return PaymentResponseImpl.deinit(instance);
        if (comptime @hasDecl(PaymentResponseImpl, "deinitOwn")) PaymentResponseImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PaymentResponse")) {
            if (comptime @hasDecl(impls.PaymentResponse, "installHooks")) impls.PaymentResponse.installHooks();
        }
    }

    pub fn get_requestId(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_requestId) @compileError("PaymentResponseImpl declares no get_requestId: PaymentResponse.requestId is not implemented");
        return try PaymentResponseImpl.get_requestId(instance);
    }

    pub fn get_methodName(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_methodName) @compileError("PaymentResponseImpl declares no get_methodName: PaymentResponse.methodName is not implemented");
        return try PaymentResponseImpl.get_methodName(instance);
    }

    pub fn get_details(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_details) @compileError("PaymentResponseImpl declares no get_details: PaymentResponse.details is not implemented");
        return try PaymentResponseImpl.get_details(instance);
    }

    pub fn get_shippingAddress(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_shippingAddress) @compileError("PaymentResponseImpl declares no get_shippingAddress: PaymentResponse.shippingAddress is not implemented");
        return try PaymentResponseImpl.get_shippingAddress(instance);
    }

    pub fn get_shippingOption(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_shippingOption) @compileError("PaymentResponseImpl declares no get_shippingOption: PaymentResponse.shippingOption is not implemented");
        return try PaymentResponseImpl.get_shippingOption(instance);
    }

    pub fn get_payerName(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_payerName) @compileError("PaymentResponseImpl declares no get_payerName: PaymentResponse.payerName is not implemented");
        return try PaymentResponseImpl.get_payerName(instance);
    }

    pub fn get_payerEmail(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_payerEmail) @compileError("PaymentResponseImpl declares no get_payerEmail: PaymentResponse.payerEmail is not implemented");
        return try PaymentResponseImpl.get_payerEmail(instance);
    }

    pub fn get_payerPhone(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_payerPhone) @compileError("PaymentResponseImpl declares no get_payerPhone: PaymentResponse.payerPhone is not implemented");
        return try PaymentResponseImpl.get_payerPhone(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onpayerdetailchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(PaymentResponseImpl, "get_onpayerdetailchange")) @compileError("PaymentResponseImpl.get_onpayerdetailchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onpayerdetailchange");
    }

    pub fn set_onpayerdetailchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(PaymentResponseImpl, "set_onpayerdetailchange")) @compileError("PaymentResponseImpl.set_onpayerdetailchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onpayerdetailchange", value);
    }

    /// Extended attributes: [NewObject]
    pub fn call_complete(instance: *runtime.Instance, result: webidl.Opt(PaymentComplete), details: webidl.Opt(PaymentCompleteDetails)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_complete) @compileError("PaymentResponseImpl declares no call_complete: PaymentResponse.complete is not implemented");
        // [NewObject] - Caller owns the returned object

        return try PaymentResponseImpl.call_complete(instance, result, details);
    }

    /// Extended attributes: [NewObject]
    pub fn call_retry(instance: *runtime.Instance, errorFields: webidl.Opt(PaymentValidationErrors)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_retry) @compileError("PaymentResponseImpl declares no call_retry: PaymentResponse.retry is not implemented");
        // [NewObject] - Caller owns the returned object

        return try PaymentResponseImpl.call_retry(instance, errorFields);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onpayerdetailchange"};

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_complete",
        "call_retry",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_requestId = false, // PaymentResponseImpl.get_requestId is a NotImplemented stub
        .get_methodName = false, // PaymentResponseImpl.get_methodName is a NotImplemented stub
        .get_details = false, // PaymentResponseImpl.get_details is a NotImplemented stub
        .get_shippingAddress = @hasDecl(PaymentResponseImpl, "get_shippingAddress"),
        .get_shippingOption = @hasDecl(PaymentResponseImpl, "get_shippingOption"),
        .get_payerName = @hasDecl(PaymentResponseImpl, "get_payerName"),
        .get_payerEmail = @hasDecl(PaymentResponseImpl, "get_payerEmail"),
        .get_payerPhone = @hasDecl(PaymentResponseImpl, "get_payerPhone"),
        .get_onpayerdetailchange = true,
        .set_onpayerdetailchange = true,
        .call_toJSON = true,
        .call_complete = false, // PaymentResponseImpl.call_complete is a NotImplemented stub
        .call_retry = false, // PaymentResponseImpl.call_retry is a NotImplemented stub
    };
};
