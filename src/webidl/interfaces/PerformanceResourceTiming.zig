//! Generated from: resource-timing.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PerformanceResourceTimingImpl = @import("impls").PerformanceResourceTiming;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PerformanceEntry = @import("interfaces").PerformanceEntry;
const ByteString = @import("typedefs").ByteString;
const RenderBlockingStatusType = @import("enums").RenderBlockingStatusType;
const PerformanceServerTiming = @import("interfaces").PerformanceServerTiming;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const DOMString = @import("typedefs").DOMString;

pub const PerformanceResourceTiming = struct {
    pub const Meta = struct {
        pub const name = "PerformanceResourceTiming";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = PerformanceEntry.State;
        pub const ParentInterface = PerformanceEntry;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PerformanceResourceTiming", implemented, .{
            .{ "initiatorType", "get_initiatorType", null },
            .{ "deliveryType", "get_deliveryType", null },
            .{ "nextHopProtocol", "get_nextHopProtocol", null },
            .{ "workerStart", "get_workerStart", null },
            .{ "redirectStart", "get_redirectStart", null },
            .{ "redirectEnd", "get_redirectEnd", null },
            .{ "fetchStart", "get_fetchStart", null },
            .{ "domainLookupStart", "get_domainLookupStart", null },
            .{ "domainLookupEnd", "get_domainLookupEnd", null },
            .{ "connectStart", "get_connectStart", null },
            .{ "connectEnd", "get_connectEnd", null },
            .{ "secureConnectionStart", "get_secureConnectionStart", null },
            .{ "requestStart", "get_requestStart", null },
            .{ "finalResponseHeadersStart", "get_finalResponseHeadersStart", null },
            .{ "firstInterimResponseStart", "get_firstInterimResponseStart", null },
            .{ "responseStart", "get_responseStart", null },
            .{ "responseEnd", "get_responseEnd", null },
            .{ "workerRouterEvaluationStart", "get_workerRouterEvaluationStart", null },
            .{ "workerCacheLookupStart", "get_workerCacheLookupStart", null },
            .{ "workerMatchedRouterSource", "get_workerMatchedRouterSource", null },
            .{ "workerFinalRouterSource", "get_workerFinalRouterSource", null },
            .{ "transferSize", "get_transferSize", null },
            .{ "encodedBodySize", "get_encodedBodySize", null },
            .{ "decodedBodySize", "get_decodedBodySize", null },
            .{ "responseStatus", "get_responseStatus", null },
            .{ "renderBlockingStatus", "get_renderBlockingStatus", null },
            .{ "contentType", "get_contentType", null },
            .{ "contentEncoding", "get_contentEncoding", null },
            .{ "serverTiming", "get_serverTiming", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "serverTiming",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "toJSON", "call_toJSON", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "toJSON",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PerformanceResourceTiming", implemented, .{
            .{ "initiatorType", "get_initiatorType", null },
            .{ "deliveryType", "get_deliveryType", null },
            .{ "nextHopProtocol", "get_nextHopProtocol", null },
            .{ "workerStart", "get_workerStart", null },
            .{ "redirectStart", "get_redirectStart", null },
            .{ "redirectEnd", "get_redirectEnd", null },
            .{ "fetchStart", "get_fetchStart", null },
            .{ "domainLookupStart", "get_domainLookupStart", null },
            .{ "domainLookupEnd", "get_domainLookupEnd", null },
            .{ "connectStart", "get_connectStart", null },
            .{ "connectEnd", "get_connectEnd", null },
            .{ "secureConnectionStart", "get_secureConnectionStart", null },
            .{ "requestStart", "get_requestStart", null },
            .{ "finalResponseHeadersStart", "get_finalResponseHeadersStart", null },
            .{ "firstInterimResponseStart", "get_firstInterimResponseStart", null },
            .{ "responseStart", "get_responseStart", null },
            .{ "responseEnd", "get_responseEnd", null },
            .{ "workerRouterEvaluationStart", "get_workerRouterEvaluationStart", null },
            .{ "workerCacheLookupStart", "get_workerCacheLookupStart", null },
            .{ "workerMatchedRouterSource", "get_workerMatchedRouterSource", null },
            .{ "workerFinalRouterSource", "get_workerFinalRouterSource", null },
            .{ "transferSize", "get_transferSize", null },
            .{ "encodedBodySize", "get_encodedBodySize", null },
            .{ "decodedBodySize", "get_decodedBodySize", null },
            .{ "responseStatus", "get_responseStatus", null },
            .{ "renderBlockingStatus", "get_renderBlockingStatus", null },
            .{ "contentType", "get_contentType", null },
            .{ "contentEncoding", "get_contentEncoding", null },
            .{ "serverTiming", "get_serverTiming", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PerformanceResourceTiming", implemented, .{});

        pub const has_constructor = false;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "serverTiming", .{ "Window", "Worker" } },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PerformanceResourceTimingImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").PerformanceEntry.implemented.get_id, .{ "id", @import("interfaces").PerformanceEntry, "get_id" } },
        .{ @import("interfaces").PerformanceEntry.implemented.get_name, .{ "name", @import("interfaces").PerformanceEntry, "get_name" } },
        .{ @import("interfaces").PerformanceEntry.implemented.get_entryType, .{ "entryType", @import("interfaces").PerformanceEntry, "get_entryType" } },
        .{ @import("interfaces").PerformanceEntry.implemented.get_startTime, .{ "startTime", @import("interfaces").PerformanceEntry, "get_startTime" } },
        .{ @import("interfaces").PerformanceEntry.implemented.get_duration, .{ "duration", @import("interfaces").PerformanceEntry, "get_duration" } },
        .{ @import("interfaces").PerformanceEntry.implemented.get_navigationId, .{ "navigationId", @import("interfaces").PerformanceEntry, "get_navigationId" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_initiatorType, .{ "initiatorType", @import("interfaces").PerformanceResourceTiming, "get_initiatorType" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_deliveryType, .{ "deliveryType", @import("interfaces").PerformanceResourceTiming, "get_deliveryType" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_nextHopProtocol, .{ "nextHopProtocol", @import("interfaces").PerformanceResourceTiming, "get_nextHopProtocol" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_workerStart, .{ "workerStart", @import("interfaces").PerformanceResourceTiming, "get_workerStart" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_redirectStart, .{ "redirectStart", @import("interfaces").PerformanceResourceTiming, "get_redirectStart" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_redirectEnd, .{ "redirectEnd", @import("interfaces").PerformanceResourceTiming, "get_redirectEnd" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_fetchStart, .{ "fetchStart", @import("interfaces").PerformanceResourceTiming, "get_fetchStart" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_domainLookupStart, .{ "domainLookupStart", @import("interfaces").PerformanceResourceTiming, "get_domainLookupStart" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_domainLookupEnd, .{ "domainLookupEnd", @import("interfaces").PerformanceResourceTiming, "get_domainLookupEnd" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_connectStart, .{ "connectStart", @import("interfaces").PerformanceResourceTiming, "get_connectStart" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_connectEnd, .{ "connectEnd", @import("interfaces").PerformanceResourceTiming, "get_connectEnd" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_secureConnectionStart, .{ "secureConnectionStart", @import("interfaces").PerformanceResourceTiming, "get_secureConnectionStart" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_requestStart, .{ "requestStart", @import("interfaces").PerformanceResourceTiming, "get_requestStart" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_finalResponseHeadersStart, .{ "finalResponseHeadersStart", @import("interfaces").PerformanceResourceTiming, "get_finalResponseHeadersStart" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_firstInterimResponseStart, .{ "firstInterimResponseStart", @import("interfaces").PerformanceResourceTiming, "get_firstInterimResponseStart" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_responseStart, .{ "responseStart", @import("interfaces").PerformanceResourceTiming, "get_responseStart" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_responseEnd, .{ "responseEnd", @import("interfaces").PerformanceResourceTiming, "get_responseEnd" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_workerRouterEvaluationStart, .{ "workerRouterEvaluationStart", @import("interfaces").PerformanceResourceTiming, "get_workerRouterEvaluationStart" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_workerCacheLookupStart, .{ "workerCacheLookupStart", @import("interfaces").PerformanceResourceTiming, "get_workerCacheLookupStart" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_workerMatchedRouterSource, .{ "workerMatchedRouterSource", @import("interfaces").PerformanceResourceTiming, "get_workerMatchedRouterSource" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_workerFinalRouterSource, .{ "workerFinalRouterSource", @import("interfaces").PerformanceResourceTiming, "get_workerFinalRouterSource" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_transferSize, .{ "transferSize", @import("interfaces").PerformanceResourceTiming, "get_transferSize" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_encodedBodySize, .{ "encodedBodySize", @import("interfaces").PerformanceResourceTiming, "get_encodedBodySize" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_decodedBodySize, .{ "decodedBodySize", @import("interfaces").PerformanceResourceTiming, "get_decodedBodySize" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_responseStatus, .{ "responseStatus", @import("interfaces").PerformanceResourceTiming, "get_responseStatus" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_renderBlockingStatus, .{ "renderBlockingStatus", @import("interfaces").PerformanceResourceTiming, "get_renderBlockingStatus" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_contentType, .{ "contentType", @import("interfaces").PerformanceResourceTiming, "get_contentType" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_contentEncoding, .{ "contentEncoding", @import("interfaces").PerformanceResourceTiming, "get_contentEncoding" } },
        .{ @import("interfaces").PerformanceResourceTiming.implemented.get_serverTiming, .{ "serverTiming", @import("interfaces").PerformanceResourceTiming, "get_serverTiming" } },
    });

    const delegates = .{
        .get_connectEnd = if (implemented.get_connectEnd) &get_connectEnd else null,
        .get_connectStart = if (implemented.get_connectStart) &get_connectStart else null,
        .get_contentEncoding = if (implemented.get_contentEncoding) &get_contentEncoding else null,
        .get_contentType = if (implemented.get_contentType) &get_contentType else null,
        .get_decodedBodySize = if (implemented.get_decodedBodySize) &get_decodedBodySize else null,
        .get_deliveryType = if (implemented.get_deliveryType) &get_deliveryType else null,
        .get_domainLookupEnd = if (implemented.get_domainLookupEnd) &get_domainLookupEnd else null,
        .get_domainLookupStart = if (implemented.get_domainLookupStart) &get_domainLookupStart else null,
        .get_encodedBodySize = if (implemented.get_encodedBodySize) &get_encodedBodySize else null,
        .get_fetchStart = if (implemented.get_fetchStart) &get_fetchStart else null,
        .get_finalResponseHeadersStart = if (implemented.get_finalResponseHeadersStart) &get_finalResponseHeadersStart else null,
        .get_firstInterimResponseStart = if (implemented.get_firstInterimResponseStart) &get_firstInterimResponseStart else null,
        .get_initiatorType = if (implemented.get_initiatorType) &get_initiatorType else null,
        .get_nextHopProtocol = if (implemented.get_nextHopProtocol) &get_nextHopProtocol else null,
        .get_redirectEnd = if (implemented.get_redirectEnd) &get_redirectEnd else null,
        .get_redirectStart = if (implemented.get_redirectStart) &get_redirectStart else null,
        .get_renderBlockingStatus = if (implemented.get_renderBlockingStatus) &get_renderBlockingStatus else null,
        .get_requestStart = if (implemented.get_requestStart) &get_requestStart else null,
        .get_responseEnd = if (implemented.get_responseEnd) &get_responseEnd else null,
        .get_responseStart = if (implemented.get_responseStart) &get_responseStart else null,
        .get_responseStatus = if (implemented.get_responseStatus) &get_responseStatus else null,
        .get_secureConnectionStart = if (implemented.get_secureConnectionStart) &get_secureConnectionStart else null,
        .get_serverTiming = if (implemented.get_serverTiming) &get_serverTiming else null,
        .get_transferSize = if (implemented.get_transferSize) &get_transferSize else null,
        .get_workerCacheLookupStart = if (implemented.get_workerCacheLookupStart) &get_workerCacheLookupStart else null,
        .get_workerFinalRouterSource = if (implemented.get_workerFinalRouterSource) &get_workerFinalRouterSource else null,
        .get_workerMatchedRouterSource = if (implemented.get_workerMatchedRouterSource) &get_workerMatchedRouterSource else null,
        .get_workerRouterEvaluationStart = if (implemented.get_workerRouterEvaluationStart) &get_workerRouterEvaluationStart else null,
        .get_workerStart = if (implemented.get_workerStart) &get_workerStart else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PerformanceResourceTiming has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PerformanceResourceTimingImpl, "init") and @hasDecl(PerformanceResourceTimingImpl, "initOwn")) @compileError("PerformanceResourceTimingImpl defines both init and initOwn");
        if (comptime @hasDecl(PerformanceResourceTimingImpl, "init")) return PerformanceResourceTimingImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(PerformanceResourceTimingImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try PerformanceResourceTimingImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PerformanceResourceTimingImpl, "init")) return false;
        if (comptime @hasDecl(PerformanceResourceTimingImpl, "construction_args")) {
            inline for (PerformanceResourceTimingImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PerformanceResourceTimingImpl, "deinit") and @hasDecl(PerformanceResourceTimingImpl, "deinitOwn")) @compileError("PerformanceResourceTimingImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PerformanceResourceTimingImpl, "deinit")) return PerformanceResourceTimingImpl.deinit(instance);
        if (comptime @hasDecl(PerformanceResourceTimingImpl, "deinitOwn")) PerformanceResourceTimingImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PerformanceResourceTiming")) {
            if (comptime @hasDecl(impls.PerformanceResourceTiming, "installHooks")) impls.PerformanceResourceTiming.installHooks();
        }
    }

    pub fn get_initiatorType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_initiatorType) @compileError("PerformanceResourceTimingImpl declares no get_initiatorType: PerformanceResourceTiming.initiatorType is not implemented");
        return try PerformanceResourceTimingImpl.get_initiatorType(instance);
    }

    pub fn get_deliveryType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_deliveryType) @compileError("PerformanceResourceTimingImpl declares no get_deliveryType: PerformanceResourceTiming.deliveryType is not implemented");
        return try PerformanceResourceTimingImpl.get_deliveryType(instance);
    }

    pub fn get_nextHopProtocol(instance: *runtime.Instance) anyerror!runtime.ByteString {
        if (comptime !implemented.get_nextHopProtocol) @compileError("PerformanceResourceTimingImpl declares no get_nextHopProtocol: PerformanceResourceTiming.nextHopProtocol is not implemented");
        return try PerformanceResourceTimingImpl.get_nextHopProtocol(instance);
    }

    pub fn get_workerStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_workerStart) @compileError("PerformanceResourceTimingImpl declares no get_workerStart: PerformanceResourceTiming.workerStart is not implemented");
        return try PerformanceResourceTimingImpl.get_workerStart(instance);
    }

    pub fn get_redirectStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_redirectStart) @compileError("PerformanceResourceTimingImpl declares no get_redirectStart: PerformanceResourceTiming.redirectStart is not implemented");
        return try PerformanceResourceTimingImpl.get_redirectStart(instance);
    }

    pub fn get_redirectEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_redirectEnd) @compileError("PerformanceResourceTimingImpl declares no get_redirectEnd: PerformanceResourceTiming.redirectEnd is not implemented");
        return try PerformanceResourceTimingImpl.get_redirectEnd(instance);
    }

    pub fn get_fetchStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_fetchStart) @compileError("PerformanceResourceTimingImpl declares no get_fetchStart: PerformanceResourceTiming.fetchStart is not implemented");
        return try PerformanceResourceTimingImpl.get_fetchStart(instance);
    }

    pub fn get_domainLookupStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_domainLookupStart) @compileError("PerformanceResourceTimingImpl declares no get_domainLookupStart: PerformanceResourceTiming.domainLookupStart is not implemented");
        return try PerformanceResourceTimingImpl.get_domainLookupStart(instance);
    }

    pub fn get_domainLookupEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_domainLookupEnd) @compileError("PerformanceResourceTimingImpl declares no get_domainLookupEnd: PerformanceResourceTiming.domainLookupEnd is not implemented");
        return try PerformanceResourceTimingImpl.get_domainLookupEnd(instance);
    }

    pub fn get_connectStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_connectStart) @compileError("PerformanceResourceTimingImpl declares no get_connectStart: PerformanceResourceTiming.connectStart is not implemented");
        return try PerformanceResourceTimingImpl.get_connectStart(instance);
    }

    pub fn get_connectEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_connectEnd) @compileError("PerformanceResourceTimingImpl declares no get_connectEnd: PerformanceResourceTiming.connectEnd is not implemented");
        return try PerformanceResourceTimingImpl.get_connectEnd(instance);
    }

    pub fn get_secureConnectionStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_secureConnectionStart) @compileError("PerformanceResourceTimingImpl declares no get_secureConnectionStart: PerformanceResourceTiming.secureConnectionStart is not implemented");
        return try PerformanceResourceTimingImpl.get_secureConnectionStart(instance);
    }

    pub fn get_requestStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_requestStart) @compileError("PerformanceResourceTimingImpl declares no get_requestStart: PerformanceResourceTiming.requestStart is not implemented");
        return try PerformanceResourceTimingImpl.get_requestStart(instance);
    }

    pub fn get_finalResponseHeadersStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_finalResponseHeadersStart) @compileError("PerformanceResourceTimingImpl declares no get_finalResponseHeadersStart: PerformanceResourceTiming.finalResponseHeadersStart is not implemented");
        return try PerformanceResourceTimingImpl.get_finalResponseHeadersStart(instance);
    }

    pub fn get_firstInterimResponseStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_firstInterimResponseStart) @compileError("PerformanceResourceTimingImpl declares no get_firstInterimResponseStart: PerformanceResourceTiming.firstInterimResponseStart is not implemented");
        return try PerformanceResourceTimingImpl.get_firstInterimResponseStart(instance);
    }

    pub fn get_responseStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_responseStart) @compileError("PerformanceResourceTimingImpl declares no get_responseStart: PerformanceResourceTiming.responseStart is not implemented");
        return try PerformanceResourceTimingImpl.get_responseStart(instance);
    }

    pub fn get_responseEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_responseEnd) @compileError("PerformanceResourceTimingImpl declares no get_responseEnd: PerformanceResourceTiming.responseEnd is not implemented");
        return try PerformanceResourceTimingImpl.get_responseEnd(instance);
    }

    pub fn get_workerRouterEvaluationStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_workerRouterEvaluationStart) @compileError("PerformanceResourceTimingImpl declares no get_workerRouterEvaluationStart: PerformanceResourceTiming.workerRouterEvaluationStart is not implemented");
        return try PerformanceResourceTimingImpl.get_workerRouterEvaluationStart(instance);
    }

    pub fn get_workerCacheLookupStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_workerCacheLookupStart) @compileError("PerformanceResourceTimingImpl declares no get_workerCacheLookupStart: PerformanceResourceTiming.workerCacheLookupStart is not implemented");
        return try PerformanceResourceTimingImpl.get_workerCacheLookupStart(instance);
    }

    pub fn get_workerMatchedRouterSource(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_workerMatchedRouterSource) @compileError("PerformanceResourceTimingImpl declares no get_workerMatchedRouterSource: PerformanceResourceTiming.workerMatchedRouterSource is not implemented");
        return try PerformanceResourceTimingImpl.get_workerMatchedRouterSource(instance);
    }

    pub fn get_workerFinalRouterSource(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_workerFinalRouterSource) @compileError("PerformanceResourceTimingImpl declares no get_workerFinalRouterSource: PerformanceResourceTiming.workerFinalRouterSource is not implemented");
        return try PerformanceResourceTimingImpl.get_workerFinalRouterSource(instance);
    }

    pub fn get_transferSize(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_transferSize) @compileError("PerformanceResourceTimingImpl declares no get_transferSize: PerformanceResourceTiming.transferSize is not implemented");
        return try PerformanceResourceTimingImpl.get_transferSize(instance);
    }

    pub fn get_encodedBodySize(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_encodedBodySize) @compileError("PerformanceResourceTimingImpl declares no get_encodedBodySize: PerformanceResourceTiming.encodedBodySize is not implemented");
        return try PerformanceResourceTimingImpl.get_encodedBodySize(instance);
    }

    pub fn get_decodedBodySize(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_decodedBodySize) @compileError("PerformanceResourceTimingImpl declares no get_decodedBodySize: PerformanceResourceTiming.decodedBodySize is not implemented");
        return try PerformanceResourceTimingImpl.get_decodedBodySize(instance);
    }

    pub fn get_responseStatus(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_responseStatus) @compileError("PerformanceResourceTimingImpl declares no get_responseStatus: PerformanceResourceTiming.responseStatus is not implemented");
        return try PerformanceResourceTimingImpl.get_responseStatus(instance);
    }

    pub fn get_renderBlockingStatus(instance: *runtime.Instance) anyerror!RenderBlockingStatusType {
        if (comptime !implemented.get_renderBlockingStatus) @compileError("PerformanceResourceTimingImpl declares no get_renderBlockingStatus: PerformanceResourceTiming.renderBlockingStatus is not implemented");
        return try PerformanceResourceTimingImpl.get_renderBlockingStatus(instance);
    }

    pub fn get_contentType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_contentType) @compileError("PerformanceResourceTimingImpl declares no get_contentType: PerformanceResourceTiming.contentType is not implemented");
        return try PerformanceResourceTimingImpl.get_contentType(instance);
    }

    pub fn get_contentEncoding(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_contentEncoding) @compileError("PerformanceResourceTimingImpl declares no get_contentEncoding: PerformanceResourceTiming.contentEncoding is not implemented");
        return try PerformanceResourceTimingImpl.get_contentEncoding(instance);
    }

    /// Extended attributes: [Exposed=(Window,Worker)]
    pub fn get_serverTiming(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_serverTiming) @compileError("PerformanceResourceTimingImpl declares no get_serverTiming: PerformanceResourceTiming.serverTiming is not implemented");
        return try PerformanceResourceTimingImpl.get_serverTiming(instance);
    }

    /// WebIDL ByteString results: each byte becomes the code unit of its value.
    pub const byte_string_returns = .{
        "get_nextHopProtocol",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_initiatorType = @hasDecl(PerformanceResourceTimingImpl, "get_initiatorType"),
        .get_deliveryType = @hasDecl(PerformanceResourceTimingImpl, "get_deliveryType"),
        .get_nextHopProtocol = @hasDecl(PerformanceResourceTimingImpl, "get_nextHopProtocol"),
        .get_workerStart = @hasDecl(PerformanceResourceTimingImpl, "get_workerStart"),
        .get_redirectStart = @hasDecl(PerformanceResourceTimingImpl, "get_redirectStart"),
        .get_redirectEnd = @hasDecl(PerformanceResourceTimingImpl, "get_redirectEnd"),
        .get_fetchStart = @hasDecl(PerformanceResourceTimingImpl, "get_fetchStart"),
        .get_domainLookupStart = @hasDecl(PerformanceResourceTimingImpl, "get_domainLookupStart"),
        .get_domainLookupEnd = @hasDecl(PerformanceResourceTimingImpl, "get_domainLookupEnd"),
        .get_connectStart = @hasDecl(PerformanceResourceTimingImpl, "get_connectStart"),
        .get_connectEnd = @hasDecl(PerformanceResourceTimingImpl, "get_connectEnd"),
        .get_secureConnectionStart = @hasDecl(PerformanceResourceTimingImpl, "get_secureConnectionStart"),
        .get_requestStart = @hasDecl(PerformanceResourceTimingImpl, "get_requestStart"),
        .get_finalResponseHeadersStart = @hasDecl(PerformanceResourceTimingImpl, "get_finalResponseHeadersStart"),
        .get_firstInterimResponseStart = @hasDecl(PerformanceResourceTimingImpl, "get_firstInterimResponseStart"),
        .get_responseStart = @hasDecl(PerformanceResourceTimingImpl, "get_responseStart"),
        .get_responseEnd = @hasDecl(PerformanceResourceTimingImpl, "get_responseEnd"),
        .get_workerRouterEvaluationStart = @hasDecl(PerformanceResourceTimingImpl, "get_workerRouterEvaluationStart"),
        .get_workerCacheLookupStart = @hasDecl(PerformanceResourceTimingImpl, "get_workerCacheLookupStart"),
        .get_workerMatchedRouterSource = @hasDecl(PerformanceResourceTimingImpl, "get_workerMatchedRouterSource"),
        .get_workerFinalRouterSource = @hasDecl(PerformanceResourceTimingImpl, "get_workerFinalRouterSource"),
        .get_transferSize = @hasDecl(PerformanceResourceTimingImpl, "get_transferSize"),
        .get_encodedBodySize = @hasDecl(PerformanceResourceTimingImpl, "get_encodedBodySize"),
        .get_decodedBodySize = @hasDecl(PerformanceResourceTimingImpl, "get_decodedBodySize"),
        .get_responseStatus = @hasDecl(PerformanceResourceTimingImpl, "get_responseStatus"),
        .get_renderBlockingStatus = @hasDecl(PerformanceResourceTimingImpl, "get_renderBlockingStatus"),
        .get_contentType = @hasDecl(PerformanceResourceTimingImpl, "get_contentType"),
        .get_contentEncoding = @hasDecl(PerformanceResourceTimingImpl, "get_contentEncoding"),
        .get_serverTiming = @hasDecl(PerformanceResourceTimingImpl, "get_serverTiming"),
        .call_toJSON = true,
    };
};
