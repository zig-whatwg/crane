//! Generated from: navigation-timing.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PerformanceNavigationTimingImpl = @import("impls").PerformanceNavigationTiming;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PerformanceResourceTiming = @import("interfaces").PerformanceResourceTiming;
const ByteString = @import("typedefs").ByteString;
const NotRestoredReasons = @import("interfaces").NotRestoredReasons;
const PerformanceServerTiming = @import("interfaces").PerformanceServerTiming;
const RenderBlockingStatusType = @import("enums").RenderBlockingStatusType;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const PerformanceTimingConfidence = @import("interfaces").PerformanceTimingConfidence;
const NavigationTimingType = @import("enums").NavigationTimingType;
const DOMString = @import("typedefs").DOMString;

pub const PerformanceNavigationTiming = struct {
    pub const Meta = struct {
        pub const name = "PerformanceNavigationTiming";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = PerformanceResourceTiming.State;
        pub const ParentInterface = PerformanceResourceTiming;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties
        pub const properties = .{
            .{ "unloadEventStart", "get_unloadEventStart", null },
            .{ "unloadEventEnd", "get_unloadEventEnd", null },
            .{ "domInteractive", "get_domInteractive", null },
            .{ "domContentLoadedEventStart", "get_domContentLoadedEventStart", null },
            .{ "domContentLoadedEventEnd", "get_domContentLoadedEventEnd", null },
            .{ "domComplete", "get_domComplete", null },
            .{ "loadEventStart", "get_loadEventStart", null },
            .{ "loadEventEnd", "get_loadEventEnd", null },
            .{ "type", "get_type", null },
            .{ "redirectCount", "get_redirectCount", null },
            .{ "criticalCHRestart", "get_criticalCHRestart", null },
            .{ "notRestoredReasons", "get_notRestoredReasons", null },
            .{ "confidence", "get_confidence", null },
            .{ "activationStart", "get_activationStart", null },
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
            .{ "unloadEventStart", "get_unloadEventStart", null },
            .{ "unloadEventEnd", "get_unloadEventEnd", null },
            .{ "domInteractive", "get_domInteractive", null },
            .{ "domContentLoadedEventStart", "get_domContentLoadedEventStart", null },
            .{ "domContentLoadedEventEnd", "get_domContentLoadedEventEnd", null },
            .{ "domComplete", "get_domComplete", null },
            .{ "loadEventStart", "get_loadEventStart", null },
            .{ "loadEventEnd", "get_loadEventEnd", null },
            .{ "type", "get_type", null },
            .{ "redirectCount", "get_redirectCount", null },
            .{ "criticalCHRestart", "get_criticalCHRestart", null },
            .{ "notRestoredReasons", "get_notRestoredReasons", null },
            .{ "confidence", "get_confidence", null },
            .{ "activationStart", "get_activationStart", null },
        };

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = .{};

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PerformanceNavigationTimingImpl.InternalState = null,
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
        .{ "unloadEventStart", @import("interfaces").PerformanceNavigationTiming, "get_unloadEventStart" },
        .{ "unloadEventEnd", @import("interfaces").PerformanceNavigationTiming, "get_unloadEventEnd" },
        .{ "domInteractive", @import("interfaces").PerformanceNavigationTiming, "get_domInteractive" },
        .{ "domContentLoadedEventStart", @import("interfaces").PerformanceNavigationTiming, "get_domContentLoadedEventStart" },
        .{ "domContentLoadedEventEnd", @import("interfaces").PerformanceNavigationTiming, "get_domContentLoadedEventEnd" },
        .{ "domComplete", @import("interfaces").PerformanceNavigationTiming, "get_domComplete" },
        .{ "loadEventStart", @import("interfaces").PerformanceNavigationTiming, "get_loadEventStart" },
        .{ "loadEventEnd", @import("interfaces").PerformanceNavigationTiming, "get_loadEventEnd" },
        .{ "type", @import("interfaces").PerformanceNavigationTiming, "get_type" },
        .{ "redirectCount", @import("interfaces").PerformanceNavigationTiming, "get_redirectCount" },
        .{ "criticalCHRestart", @import("interfaces").PerformanceNavigationTiming, "get_criticalCHRestart" },
        .{ "notRestoredReasons", @import("interfaces").PerformanceNavigationTiming, "get_notRestoredReasons" },
        .{ "confidence", @import("interfaces").PerformanceNavigationTiming, "get_confidence" },
        .{ "activationStart", @import("interfaces").PerformanceNavigationTiming, "get_activationStart" },
    };

    const delegates = .{
        .get_activationStart = &get_activationStart,
        .get_confidence = &get_confidence,
        .get_criticalCHRestart = &get_criticalCHRestart,
        .get_domComplete = &get_domComplete,
        .get_domContentLoadedEventEnd = &get_domContentLoadedEventEnd,
        .get_domContentLoadedEventStart = &get_domContentLoadedEventStart,
        .get_domInteractive = &get_domInteractive,
        .get_loadEventEnd = &get_loadEventEnd,
        .get_loadEventStart = &get_loadEventStart,
        .get_notRestoredReasons = &get_notRestoredReasons,
        .get_redirectCount = &get_redirectCount,
        .get_type = &get_type,
        .get_unloadEventEnd = &get_unloadEventEnd,
        .get_unloadEventStart = &get_unloadEventStart,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PerformanceNavigationTiming has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PerformanceNavigationTimingImpl, "init") and @hasDecl(PerformanceNavigationTimingImpl, "initOwn")) @compileError("PerformanceNavigationTimingImpl defines both init and initOwn");
        if (comptime @hasDecl(PerformanceNavigationTimingImpl, "init")) return PerformanceNavigationTimingImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(PerformanceNavigationTimingImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try PerformanceNavigationTimingImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PerformanceNavigationTimingImpl, "init")) return false;
        if (comptime @hasDecl(PerformanceNavigationTimingImpl, "construction_args")) {
            inline for (PerformanceNavigationTimingImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PerformanceNavigationTimingImpl, "deinit") and @hasDecl(PerformanceNavigationTimingImpl, "deinitOwn")) @compileError("PerformanceNavigationTimingImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PerformanceNavigationTimingImpl, "deinit")) return PerformanceNavigationTimingImpl.deinit(instance);
        if (comptime @hasDecl(PerformanceNavigationTimingImpl, "deinitOwn")) PerformanceNavigationTimingImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PerformanceNavigationTiming")) {
            if (comptime @hasDecl(impls.PerformanceNavigationTiming, "installHooks")) impls.PerformanceNavigationTiming.installHooks();
        }
    }

    pub fn get_unloadEventStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceNavigationTimingImpl.get_unloadEventStart(instance);
    }

    pub fn get_unloadEventEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceNavigationTimingImpl.get_unloadEventEnd(instance);
    }

    pub fn get_domInteractive(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceNavigationTimingImpl.get_domInteractive(instance);
    }

    pub fn get_domContentLoadedEventStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceNavigationTimingImpl.get_domContentLoadedEventStart(instance);
    }

    pub fn get_domContentLoadedEventEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceNavigationTimingImpl.get_domContentLoadedEventEnd(instance);
    }

    pub fn get_domComplete(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceNavigationTimingImpl.get_domComplete(instance);
    }

    pub fn get_loadEventStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceNavigationTimingImpl.get_loadEventStart(instance);
    }

    pub fn get_loadEventEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceNavigationTimingImpl.get_loadEventEnd(instance);
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!NavigationTimingType {
        return try PerformanceNavigationTimingImpl.get_type(instance);
    }

    pub fn get_redirectCount(instance: *runtime.Instance) anyerror!u16 {
        return try PerformanceNavigationTimingImpl.get_redirectCount(instance);
    }

    pub fn get_criticalCHRestart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceNavigationTimingImpl.get_criticalCHRestart(instance);
    }

    pub fn get_notRestoredReasons(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        return try PerformanceNavigationTimingImpl.get_notRestoredReasons(instance);
    }

    pub fn get_confidence(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try PerformanceNavigationTimingImpl.get_confidence(instance);
    }

    pub fn get_activationStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceNavigationTimingImpl.get_activationStart(instance);
    }
};
