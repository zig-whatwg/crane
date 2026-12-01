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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties
        pub const properties = .{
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
        };

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "serverTiming",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods
        pub const methods = .{
            .{ "toJSON", "call_toJSON", 0 },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "toJSON",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = .{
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
        };

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = .{};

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
    pub const default_to_json = .{
        .{ "id", @import("interfaces").PerformanceEntry, "get_id" },
        .{ "name", @import("interfaces").PerformanceEntry, "get_name" },
        .{ "entryType", @import("interfaces").PerformanceEntry, "get_entryType" },
        .{ "startTime", @import("interfaces").PerformanceEntry, "get_startTime" },
        .{ "duration", @import("interfaces").PerformanceEntry, "get_duration" },
        .{ "navigationId", @import("interfaces").PerformanceEntry, "get_navigationId" },
        .{ "initiatorType", @import("interfaces").PerformanceResourceTiming, "get_initiatorType" },
        .{ "deliveryType", @import("interfaces").PerformanceResourceTiming, "get_deliveryType" },
        .{ "nextHopProtocol", @import("interfaces").PerformanceResourceTiming, "get_nextHopProtocol" },
        .{ "workerStart", @import("interfaces").PerformanceResourceTiming, "get_workerStart" },
        .{ "redirectStart", @import("interfaces").PerformanceResourceTiming, "get_redirectStart" },
        .{ "redirectEnd", @import("interfaces").PerformanceResourceTiming, "get_redirectEnd" },
        .{ "fetchStart", @import("interfaces").PerformanceResourceTiming, "get_fetchStart" },
        .{ "domainLookupStart", @import("interfaces").PerformanceResourceTiming, "get_domainLookupStart" },
        .{ "domainLookupEnd", @import("interfaces").PerformanceResourceTiming, "get_domainLookupEnd" },
        .{ "connectStart", @import("interfaces").PerformanceResourceTiming, "get_connectStart" },
        .{ "connectEnd", @import("interfaces").PerformanceResourceTiming, "get_connectEnd" },
        .{ "secureConnectionStart", @import("interfaces").PerformanceResourceTiming, "get_secureConnectionStart" },
        .{ "requestStart", @import("interfaces").PerformanceResourceTiming, "get_requestStart" },
        .{ "finalResponseHeadersStart", @import("interfaces").PerformanceResourceTiming, "get_finalResponseHeadersStart" },
        .{ "firstInterimResponseStart", @import("interfaces").PerformanceResourceTiming, "get_firstInterimResponseStart" },
        .{ "responseStart", @import("interfaces").PerformanceResourceTiming, "get_responseStart" },
        .{ "responseEnd", @import("interfaces").PerformanceResourceTiming, "get_responseEnd" },
        .{ "workerRouterEvaluationStart", @import("interfaces").PerformanceResourceTiming, "get_workerRouterEvaluationStart" },
        .{ "workerCacheLookupStart", @import("interfaces").PerformanceResourceTiming, "get_workerCacheLookupStart" },
        .{ "workerMatchedRouterSource", @import("interfaces").PerformanceResourceTiming, "get_workerMatchedRouterSource" },
        .{ "workerFinalRouterSource", @import("interfaces").PerformanceResourceTiming, "get_workerFinalRouterSource" },
        .{ "transferSize", @import("interfaces").PerformanceResourceTiming, "get_transferSize" },
        .{ "encodedBodySize", @import("interfaces").PerformanceResourceTiming, "get_encodedBodySize" },
        .{ "decodedBodySize", @import("interfaces").PerformanceResourceTiming, "get_decodedBodySize" },
        .{ "responseStatus", @import("interfaces").PerformanceResourceTiming, "get_responseStatus" },
        .{ "renderBlockingStatus", @import("interfaces").PerformanceResourceTiming, "get_renderBlockingStatus" },
        .{ "contentType", @import("interfaces").PerformanceResourceTiming, "get_contentType" },
        .{ "contentEncoding", @import("interfaces").PerformanceResourceTiming, "get_contentEncoding" },
        .{ "serverTiming", @import("interfaces").PerformanceResourceTiming, "get_serverTiming" },
    };

    const delegates = .{
        .get_connectEnd = &get_connectEnd,
        .get_connectStart = &get_connectStart,
        .get_contentEncoding = &get_contentEncoding,
        .get_contentType = &get_contentType,
        .get_decodedBodySize = &get_decodedBodySize,
        .get_deliveryType = &get_deliveryType,
        .get_domainLookupEnd = &get_domainLookupEnd,
        .get_domainLookupStart = &get_domainLookupStart,
        .get_encodedBodySize = &get_encodedBodySize,
        .get_fetchStart = &get_fetchStart,
        .get_finalResponseHeadersStart = &get_finalResponseHeadersStart,
        .get_firstInterimResponseStart = &get_firstInterimResponseStart,
        .get_initiatorType = &get_initiatorType,
        .get_nextHopProtocol = &get_nextHopProtocol,
        .get_redirectEnd = &get_redirectEnd,
        .get_redirectStart = &get_redirectStart,
        .get_renderBlockingStatus = &get_renderBlockingStatus,
        .get_requestStart = &get_requestStart,
        .get_responseEnd = &get_responseEnd,
        .get_responseStart = &get_responseStart,
        .get_responseStatus = &get_responseStatus,
        .get_secureConnectionStart = &get_secureConnectionStart,
        .get_serverTiming = &get_serverTiming,
        .get_transferSize = &get_transferSize,
        .get_workerCacheLookupStart = &get_workerCacheLookupStart,
        .get_workerFinalRouterSource = &get_workerFinalRouterSource,
        .get_workerMatchedRouterSource = &get_workerMatchedRouterSource,
        .get_workerRouterEvaluationStart = &get_workerRouterEvaluationStart,
        .get_workerStart = &get_workerStart,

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
        return try PerformanceResourceTimingImpl.get_initiatorType(instance);
    }

    pub fn get_deliveryType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try PerformanceResourceTimingImpl.get_deliveryType(instance);
    }

    pub fn get_nextHopProtocol(instance: *runtime.Instance) anyerror!runtime.ByteString {
        return try PerformanceResourceTimingImpl.get_nextHopProtocol(instance);
    }

    pub fn get_workerStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_workerStart(instance);
    }

    pub fn get_redirectStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_redirectStart(instance);
    }

    pub fn get_redirectEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_redirectEnd(instance);
    }

    pub fn get_fetchStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_fetchStart(instance);
    }

    pub fn get_domainLookupStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_domainLookupStart(instance);
    }

    pub fn get_domainLookupEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_domainLookupEnd(instance);
    }

    pub fn get_connectStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_connectStart(instance);
    }

    pub fn get_connectEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_connectEnd(instance);
    }

    pub fn get_secureConnectionStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_secureConnectionStart(instance);
    }

    pub fn get_requestStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_requestStart(instance);
    }

    pub fn get_finalResponseHeadersStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_finalResponseHeadersStart(instance);
    }

    pub fn get_firstInterimResponseStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_firstInterimResponseStart(instance);
    }

    pub fn get_responseStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_responseStart(instance);
    }

    pub fn get_responseEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_responseEnd(instance);
    }

    pub fn get_workerRouterEvaluationStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_workerRouterEvaluationStart(instance);
    }

    pub fn get_workerCacheLookupStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceResourceTimingImpl.get_workerCacheLookupStart(instance);
    }

    pub fn get_workerMatchedRouterSource(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try PerformanceResourceTimingImpl.get_workerMatchedRouterSource(instance);
    }

    pub fn get_workerFinalRouterSource(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try PerformanceResourceTimingImpl.get_workerFinalRouterSource(instance);
    }

    pub fn get_transferSize(instance: *runtime.Instance) anyerror!u64 {
        return try PerformanceResourceTimingImpl.get_transferSize(instance);
    }

    pub fn get_encodedBodySize(instance: *runtime.Instance) anyerror!u64 {
        return try PerformanceResourceTimingImpl.get_encodedBodySize(instance);
    }

    pub fn get_decodedBodySize(instance: *runtime.Instance) anyerror!u64 {
        return try PerformanceResourceTimingImpl.get_decodedBodySize(instance);
    }

    pub fn get_responseStatus(instance: *runtime.Instance) anyerror!u16 {
        return try PerformanceResourceTimingImpl.get_responseStatus(instance);
    }

    pub fn get_renderBlockingStatus(instance: *runtime.Instance) anyerror!RenderBlockingStatusType {
        return try PerformanceResourceTimingImpl.get_renderBlockingStatus(instance);
    }

    pub fn get_contentType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try PerformanceResourceTimingImpl.get_contentType(instance);
    }

    pub fn get_contentEncoding(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try PerformanceResourceTimingImpl.get_contentEncoding(instance);
    }

    /// Extended attributes: [Exposed=(Window,Worker)]
    pub fn get_serverTiming(instance: *runtime.Instance) anyerror!runtime.JSValue {
        return try PerformanceResourceTimingImpl.get_serverTiming(instance);
    }

    /// WebIDL ByteString results: each byte becomes the code unit of its value.
    pub const byte_string_returns = .{
        "get_nextHopProtocol",
    };
};
