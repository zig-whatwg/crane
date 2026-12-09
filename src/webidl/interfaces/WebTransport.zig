//! Generated from: webtransport.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WebTransportImpl = @import("impls").WebTransport;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;
const WebTransportConnectionStats = @import("dictionaries").WebTransportConnectionStats;
const WebTransportSendStream = @import("interfaces").WebTransportSendStream;
const WebTransportCongestionControl = @import("enums").WebTransportCongestionControl;
const WebTransportDatagramDuplexStream = @import("interfaces").WebTransportDatagramDuplexStream;
const WebTransportReliabilityMode = @import("enums").WebTransportReliabilityMode;
const USVString = @import("typedefs").USVString;
const WebTransportOptions = @import("dictionaries").WebTransportOptions;
const WebTransportBidirectionalStream = @import("interfaces").WebTransportBidirectionalStream;
const ReadableStream = @import("interfaces").ReadableStream;
const BufferSource = @import("typedefs").BufferSource;
const WebTransportSendStreamOptions = @import("dictionaries").WebTransportSendStreamOptions;
const WebTransportCloseInfo = @import("dictionaries").WebTransportCloseInfo;
const Headers = @import("interfaces").Headers;
const WebTransportSendGroup = @import("interfaces").WebTransportSendGroup;

pub const WebTransport = struct {
    pub const Meta = struct {
        pub const name = "WebTransport";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WebTransport", implemented, .{
            .{ "ready", "get_ready", null },
            .{ "reliability", "get_reliability", null },
            .{ "congestionControl", "get_congestionControl", null },
            .{ "anticipatedConcurrentIncomingUnidirectionalStreams", "get_anticipatedConcurrentIncomingUnidirectionalStreams", "set_anticipatedConcurrentIncomingUnidirectionalStreams" },
            .{ "anticipatedConcurrentIncomingBidirectionalStreams", "get_anticipatedConcurrentIncomingBidirectionalStreams", "set_anticipatedConcurrentIncomingBidirectionalStreams" },
            .{ "responseHeaders", "get_responseHeaders", null },
            .{ "protocol", "get_protocol", null },
            .{ "closed", "get_closed", null },
            .{ "draining", "get_draining", null },
            .{ "datagrams", "get_datagrams", null },
            .{ "incomingBidirectionalStreams", "get_incomingBidirectionalStreams", null },
            .{ "incomingUnidirectionalStreams", "get_incomingUnidirectionalStreams", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getStats", "call_getStats", 0 },
            .{ "exportKeyingMaterial", "call_exportKeyingMaterial", 3 },
            .{ "close", "call_close", 0 },
            .{ "createBidirectionalStream", "call_createBidirectionalStream", 0 },
            .{ "createUnidirectionalStream", "call_createUnidirectionalStream", 0 },
            .{ "createSendGroup", "call_createSendGroup", 0 },
        });

        /// Static attribute binding hints for V8Interface (JS name, getter fn name, setter fn name or null)
        pub const static_properties = webidl.exposure.attributes("WebTransport", implemented, .{
            .{ "supportsReliableOnly", "get_static_supportsReliableOnly", null },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getStats",
            "exportKeyingMaterial",
            "close",
            "createBidirectionalStream",
            "createUnidirectionalStream",
            "createSendGroup",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WebTransport", implemented, .{
            .{ "ready", "get_ready", null },
            .{ "reliability", "get_reliability", null },
            .{ "congestionControl", "get_congestionControl", null },
            .{ "anticipatedConcurrentIncomingUnidirectionalStreams", "get_anticipatedConcurrentIncomingUnidirectionalStreams", "set_anticipatedConcurrentIncomingUnidirectionalStreams" },
            .{ "anticipatedConcurrentIncomingBidirectionalStreams", "get_anticipatedConcurrentIncomingBidirectionalStreams", "set_anticipatedConcurrentIncomingBidirectionalStreams" },
            .{ "responseHeaders", "get_responseHeaders", null },
            .{ "protocol", "get_protocol", null },
            .{ "closed", "get_closed", null },
            .{ "draining", "get_draining", null },
            .{ "datagrams", "get_datagrams", null },
            .{ "incomingBidirectionalStreams", "get_incomingBidirectionalStreams", null },
            .{ "incomingUnidirectionalStreams", "get_incomingUnidirectionalStreams", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WebTransport", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WebTransportImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_anticipatedConcurrentIncomingBidirectionalStreams = if (implemented.get_anticipatedConcurrentIncomingBidirectionalStreams) &get_anticipatedConcurrentIncomingBidirectionalStreams else null,
        .get_anticipatedConcurrentIncomingUnidirectionalStreams = if (implemented.get_anticipatedConcurrentIncomingUnidirectionalStreams) &get_anticipatedConcurrentIncomingUnidirectionalStreams else null,
        .get_closed = if (implemented.get_closed) &get_closed else null,
        .get_congestionControl = if (implemented.get_congestionControl) &get_congestionControl else null,
        .get_datagrams = if (implemented.get_datagrams) &get_datagrams else null,
        .get_draining = if (implemented.get_draining) &get_draining else null,
        .get_incomingBidirectionalStreams = if (implemented.get_incomingBidirectionalStreams) &get_incomingBidirectionalStreams else null,
        .get_incomingUnidirectionalStreams = if (implemented.get_incomingUnidirectionalStreams) &get_incomingUnidirectionalStreams else null,
        .get_protocol = if (implemented.get_protocol) &get_protocol else null,
        .get_ready = if (implemented.get_ready) &get_ready else null,
        .get_reliability = if (implemented.get_reliability) &get_reliability else null,
        .get_responseHeaders = if (implemented.get_responseHeaders) &get_responseHeaders else null,

        .set_anticipatedConcurrentIncomingBidirectionalStreams = if (implemented.set_anticipatedConcurrentIncomingBidirectionalStreams) &set_anticipatedConcurrentIncomingBidirectionalStreams else null,
        .set_anticipatedConcurrentIncomingUnidirectionalStreams = if (implemented.set_anticipatedConcurrentIncomingUnidirectionalStreams) &set_anticipatedConcurrentIncomingUnidirectionalStreams else null,

        .call_close = if (implemented.call_close) &call_close else null,
        .call_createBidirectionalStream = if (implemented.call_createBidirectionalStream) &call_createBidirectionalStream else null,
        .call_createSendGroup = if (implemented.call_createSendGroup) &call_createSendGroup else null,
        .call_createUnidirectionalStream = if (implemented.call_createUnidirectionalStream) &call_createUnidirectionalStream else null,
        .call_exportKeyingMaterial = if (implemented.call_exportKeyingMaterial) &call_exportKeyingMaterial else null,
        .call_getStats = if (implemented.call_getStats) &call_getStats else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WebTransport has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WebTransportImpl, "init") and @hasDecl(WebTransportImpl, "initOwn")) @compileError("WebTransportImpl defines both init and initOwn");
        if (comptime @hasDecl(WebTransportImpl, "init")) return WebTransportImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(WebTransportImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try WebTransportImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WebTransportImpl, "init")) return false;
        if (comptime @hasDecl(WebTransportImpl, "construction_args")) {
            inline for (WebTransportImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WebTransportImpl, "deinit") and @hasDecl(WebTransportImpl, "deinitOwn")) @compileError("WebTransportImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WebTransportImpl, "deinit")) return WebTransportImpl.deinit(instance);
        if (comptime @hasDecl(WebTransportImpl, "deinitOwn")) WebTransportImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WebTransport")) {
            if (comptime @hasDecl(impls.WebTransport, "installHooks")) impls.WebTransport.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, url: runtime.USVString, options: webidl.Opt(WebTransportOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("WebTransportImpl declares no call_constructor: WebTransport's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(WebTransportImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try WebTransportImpl.call_constructor(instance, url, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try WebTransportImpl.call_constructor(ctx, url, options);
        }
    }

    pub fn get_ready(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_ready) @compileError("WebTransportImpl declares no get_ready: WebTransport.ready is not implemented");
        return try WebTransportImpl.get_ready(instance);
    }

    pub fn get_reliability(instance: *runtime.Instance) anyerror!WebTransportReliabilityMode {
        if (comptime !implemented.get_reliability) @compileError("WebTransportImpl declares no get_reliability: WebTransport.reliability is not implemented");
        return try WebTransportImpl.get_reliability(instance);
    }

    pub fn get_congestionControl(instance: *runtime.Instance) anyerror!WebTransportCongestionControl {
        if (comptime !implemented.get_congestionControl) @compileError("WebTransportImpl declares no get_congestionControl: WebTransport.congestionControl is not implemented");
        return try WebTransportImpl.get_congestionControl(instance);
    }

    /// Extended attributes: [EnforceRange]
    pub fn get_anticipatedConcurrentIncomingUnidirectionalStreams(instance: *runtime.Instance) anyerror!?u16 {
        if (comptime !implemented.get_anticipatedConcurrentIncomingUnidirectionalStreams) @compileError("WebTransportImpl declares no get_anticipatedConcurrentIncomingUnidirectionalStreams: WebTransport.anticipatedConcurrentIncomingUnidirectionalStreams is not implemented");
        return try WebTransportImpl.get_anticipatedConcurrentIncomingUnidirectionalStreams(instance);
    }

    /// Extended attributes: [EnforceRange]
    pub fn set_anticipatedConcurrentIncomingUnidirectionalStreams(instance: *runtime.Instance, value: ?u16) anyerror!void {
        if (comptime !implemented.set_anticipatedConcurrentIncomingUnidirectionalStreams) @compileError("WebTransportImpl declares no set_anticipatedConcurrentIncomingUnidirectionalStreams: WebTransport.anticipatedConcurrentIncomingUnidirectionalStreams is not implemented");
        try WebTransportImpl.set_anticipatedConcurrentIncomingUnidirectionalStreams(instance, value);
    }

    /// Extended attributes: [EnforceRange]
    pub fn get_anticipatedConcurrentIncomingBidirectionalStreams(instance: *runtime.Instance) anyerror!?u16 {
        if (comptime !implemented.get_anticipatedConcurrentIncomingBidirectionalStreams) @compileError("WebTransportImpl declares no get_anticipatedConcurrentIncomingBidirectionalStreams: WebTransport.anticipatedConcurrentIncomingBidirectionalStreams is not implemented");
        return try WebTransportImpl.get_anticipatedConcurrentIncomingBidirectionalStreams(instance);
    }

    /// Extended attributes: [EnforceRange]
    pub fn set_anticipatedConcurrentIncomingBidirectionalStreams(instance: *runtime.Instance, value: ?u16) anyerror!void {
        if (comptime !implemented.set_anticipatedConcurrentIncomingBidirectionalStreams) @compileError("WebTransportImpl declares no set_anticipatedConcurrentIncomingBidirectionalStreams: WebTransport.anticipatedConcurrentIncomingBidirectionalStreams is not implemented");
        try WebTransportImpl.set_anticipatedConcurrentIncomingBidirectionalStreams(instance, value);
    }

    pub fn get_responseHeaders(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_responseHeaders) @compileError("WebTransportImpl declares no get_responseHeaders: WebTransport.responseHeaders is not implemented");
        return try WebTransportImpl.get_responseHeaders(instance);
    }

    pub fn get_protocol(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_protocol) @compileError("WebTransportImpl declares no get_protocol: WebTransport.protocol is not implemented");
        return try WebTransportImpl.get_protocol(instance);
    }

    pub fn get_closed(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_closed) @compileError("WebTransportImpl declares no get_closed: WebTransport.closed is not implemented");
        return try WebTransportImpl.get_closed(instance);
    }

    pub fn get_draining(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_draining) @compileError("WebTransportImpl declares no get_draining: WebTransport.draining is not implemented");
        return try WebTransportImpl.get_draining(instance);
    }

    pub fn get_datagrams(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_datagrams) @compileError("WebTransportImpl declares no get_datagrams: WebTransport.datagrams is not implemented");
        return try WebTransportImpl.get_datagrams(instance);
    }

    pub fn get_incomingBidirectionalStreams(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_incomingBidirectionalStreams) @compileError("WebTransportImpl declares no get_incomingBidirectionalStreams: WebTransport.incomingBidirectionalStreams is not implemented");
        return try WebTransportImpl.get_incomingBidirectionalStreams(instance);
    }

    pub fn get_incomingUnidirectionalStreams(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_incomingUnidirectionalStreams) @compileError("WebTransportImpl declares no get_incomingUnidirectionalStreams: WebTransport.incomingUnidirectionalStreams is not implemented");
        return try WebTransportImpl.get_incomingUnidirectionalStreams(instance);
    }

    pub fn get_static_supportsReliableOnly(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_static_supportsReliableOnly) @compileError("WebTransportImpl declares no get_static_supportsReliableOnly: WebTransport.supportsReliableOnly is not implemented");
        return try WebTransportImpl.get_static_supportsReliableOnly(instance);
    }

    pub fn call_getStats(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getStats) @compileError("WebTransportImpl declares no call_getStats: WebTransport.getStats is not implemented");
        return try WebTransportImpl.call_getStats(instance);
    }

    pub fn call_createUnidirectionalStream(instance: *runtime.Instance, options: webidl.Opt(WebTransportSendStreamOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_createUnidirectionalStream) @compileError("WebTransportImpl declares no call_createUnidirectionalStream: WebTransport.createUnidirectionalStream is not implemented");

        return try WebTransportImpl.call_createUnidirectionalStream(instance, options);
    }

    pub fn call_close(instance: *runtime.Instance, closeInfo: webidl.Opt(WebTransportCloseInfo)) anyerror!void {
        if (comptime !implemented.call_close) @compileError("WebTransportImpl declares no call_close: WebTransport.close is not implemented");

        return try WebTransportImpl.call_close(instance, closeInfo);
    }

    /// Extended attributes: [NewObject]
    pub fn call_exportKeyingMaterial(instance: *runtime.Instance, label: BufferSource, context: BufferSource, outputLength: u32) anyerror!runtime.JSValue {
        if (comptime !implemented.call_exportKeyingMaterial) @compileError("WebTransportImpl declares no call_exportKeyingMaterial: WebTransport.exportKeyingMaterial is not implemented");
        // [NewObject] - Caller owns the returned object

        return try WebTransportImpl.call_exportKeyingMaterial(instance, label, context, outputLength);
    }

    pub fn call_createSendGroup(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createSendGroup) @compileError("WebTransportImpl declares no call_createSendGroup: WebTransport.createSendGroup is not implemented");
        return try WebTransportImpl.call_createSendGroup(instance);
    }

    pub fn call_createBidirectionalStream(instance: *runtime.Instance, options: webidl.Opt(WebTransportSendStreamOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_createBidirectionalStream) @compileError("WebTransportImpl declares no call_createBidirectionalStream: WebTransport.createBidirectionalStream is not implemented");

        return try WebTransportImpl.call_createBidirectionalStream(instance, options);
    }

    /// WebIDL [EnforceRange]: the integer arguments and attribute values
    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;
    /// an attribute setter's value is bit 0).
    pub const enforce_range = .{
        .{ "set_anticipatedConcurrentIncomingUnidirectionalStreams", 0b1 },
        .{ "set_anticipatedConcurrentIncomingBidirectionalStreams", 0b1 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    /// So does a promise-typed attribute's getter.
    pub const promise_returning = .{
        "get_ready",
        "get_closed",
        "get_draining",
        "call_getStats",
        "call_createUnidirectionalStream",
        "call_exportKeyingMaterial",
        "call_createBidirectionalStream",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_ready = false, // WebTransportImpl.get_ready is a NotImplemented stub
        .get_reliability = false, // WebTransportImpl.get_reliability is a NotImplemented stub
        .get_congestionControl = false, // WebTransportImpl.get_congestionControl is a NotImplemented stub
        .get_anticipatedConcurrentIncomingUnidirectionalStreams = false, // hidden: WebTransportImpl.set_anticipatedConcurrentIncomingUnidirectionalStreams is a NotImplemented stub
        .set_anticipatedConcurrentIncomingUnidirectionalStreams = false, // WebTransportImpl.set_anticipatedConcurrentIncomingUnidirectionalStreams is a NotImplemented stub
        .get_anticipatedConcurrentIncomingBidirectionalStreams = false, // hidden: WebTransportImpl.set_anticipatedConcurrentIncomingBidirectionalStreams is a NotImplemented stub
        .set_anticipatedConcurrentIncomingBidirectionalStreams = false, // WebTransportImpl.set_anticipatedConcurrentIncomingBidirectionalStreams is a NotImplemented stub
        .get_responseHeaders = false, // WebTransportImpl.get_responseHeaders is a NotImplemented stub
        .get_protocol = false, // WebTransportImpl.get_protocol is a NotImplemented stub
        .get_closed = false, // WebTransportImpl.get_closed is a NotImplemented stub
        .get_draining = false, // WebTransportImpl.get_draining is a NotImplemented stub
        .get_datagrams = false, // WebTransportImpl.get_datagrams is a NotImplemented stub
        .get_incomingBidirectionalStreams = false, // WebTransportImpl.get_incomingBidirectionalStreams is a NotImplemented stub
        .get_incomingUnidirectionalStreams = false, // WebTransportImpl.get_incomingUnidirectionalStreams is a NotImplemented stub
        .get_static_supportsReliableOnly = @hasDecl(WebTransportImpl, "get_static_supportsReliableOnly"),
        .call_getStats = false, // WebTransportImpl.call_getStats is a NotImplemented stub
        .call_createUnidirectionalStream = false, // WebTransportImpl.call_createUnidirectionalStream is a NotImplemented stub
        .call_close = false, // WebTransportImpl.call_close is a NotImplemented stub
        .call_exportKeyingMaterial = false, // WebTransportImpl.call_exportKeyingMaterial is a NotImplemented stub
        .call_createSendGroup = false, // WebTransportImpl.call_createSendGroup is a NotImplemented stub
        .call_createBidirectionalStream = false, // WebTransportImpl.call_createBidirectionalStream is a NotImplemented stub
        .call_constructor = @hasDecl(WebTransportImpl, "call_constructor"),
    };
};
