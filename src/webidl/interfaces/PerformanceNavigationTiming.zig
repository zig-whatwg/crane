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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PerformanceNavigationTiming", implemented, .{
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
        });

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
        pub const eager_properties = webidl.exposure.attributes("PerformanceNavigationTiming", implemented, .{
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
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PerformanceNavigationTiming", implemented, .{});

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
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_unloadEventStart, .{ "unloadEventStart", @import("interfaces").PerformanceNavigationTiming, "get_unloadEventStart" } },
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_unloadEventEnd, .{ "unloadEventEnd", @import("interfaces").PerformanceNavigationTiming, "get_unloadEventEnd" } },
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_domInteractive, .{ "domInteractive", @import("interfaces").PerformanceNavigationTiming, "get_domInteractive" } },
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_domContentLoadedEventStart, .{ "domContentLoadedEventStart", @import("interfaces").PerformanceNavigationTiming, "get_domContentLoadedEventStart" } },
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_domContentLoadedEventEnd, .{ "domContentLoadedEventEnd", @import("interfaces").PerformanceNavigationTiming, "get_domContentLoadedEventEnd" } },
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_domComplete, .{ "domComplete", @import("interfaces").PerformanceNavigationTiming, "get_domComplete" } },
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_loadEventStart, .{ "loadEventStart", @import("interfaces").PerformanceNavigationTiming, "get_loadEventStart" } },
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_loadEventEnd, .{ "loadEventEnd", @import("interfaces").PerformanceNavigationTiming, "get_loadEventEnd" } },
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_type, .{ "type", @import("interfaces").PerformanceNavigationTiming, "get_type" } },
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_redirectCount, .{ "redirectCount", @import("interfaces").PerformanceNavigationTiming, "get_redirectCount" } },
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_criticalCHRestart, .{ "criticalCHRestart", @import("interfaces").PerformanceNavigationTiming, "get_criticalCHRestart" } },
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_notRestoredReasons, .{ "notRestoredReasons", @import("interfaces").PerformanceNavigationTiming, "get_notRestoredReasons" } },
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_confidence, .{ "confidence", @import("interfaces").PerformanceNavigationTiming, "get_confidence" } },
        .{ @import("interfaces").PerformanceNavigationTiming.implemented.get_activationStart, .{ "activationStart", @import("interfaces").PerformanceNavigationTiming, "get_activationStart" } },
    });

    const delegates = .{
        .get_activationStart = if (implemented.get_activationStart) &get_activationStart else null,
        .get_confidence = if (implemented.get_confidence) &get_confidence else null,
        .get_criticalCHRestart = if (implemented.get_criticalCHRestart) &get_criticalCHRestart else null,
        .get_domComplete = if (implemented.get_domComplete) &get_domComplete else null,
        .get_domContentLoadedEventEnd = if (implemented.get_domContentLoadedEventEnd) &get_domContentLoadedEventEnd else null,
        .get_domContentLoadedEventStart = if (implemented.get_domContentLoadedEventStart) &get_domContentLoadedEventStart else null,
        .get_domInteractive = if (implemented.get_domInteractive) &get_domInteractive else null,
        .get_loadEventEnd = if (implemented.get_loadEventEnd) &get_loadEventEnd else null,
        .get_loadEventStart = if (implemented.get_loadEventStart) &get_loadEventStart else null,
        .get_notRestoredReasons = if (implemented.get_notRestoredReasons) &get_notRestoredReasons else null,
        .get_redirectCount = if (implemented.get_redirectCount) &get_redirectCount else null,
        .get_type = if (implemented.get_type) &get_type else null,
        .get_unloadEventEnd = if (implemented.get_unloadEventEnd) &get_unloadEventEnd else null,
        .get_unloadEventStart = if (implemented.get_unloadEventStart) &get_unloadEventStart else null,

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
        if (comptime !implemented.get_unloadEventStart) @compileError("PerformanceNavigationTimingImpl declares no get_unloadEventStart: PerformanceNavigationTiming.unloadEventStart is not implemented");
        return try PerformanceNavigationTimingImpl.get_unloadEventStart(instance);
    }

    pub fn get_unloadEventEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_unloadEventEnd) @compileError("PerformanceNavigationTimingImpl declares no get_unloadEventEnd: PerformanceNavigationTiming.unloadEventEnd is not implemented");
        return try PerformanceNavigationTimingImpl.get_unloadEventEnd(instance);
    }

    pub fn get_domInteractive(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_domInteractive) @compileError("PerformanceNavigationTimingImpl declares no get_domInteractive: PerformanceNavigationTiming.domInteractive is not implemented");
        return try PerformanceNavigationTimingImpl.get_domInteractive(instance);
    }

    pub fn get_domContentLoadedEventStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_domContentLoadedEventStart) @compileError("PerformanceNavigationTimingImpl declares no get_domContentLoadedEventStart: PerformanceNavigationTiming.domContentLoadedEventStart is not implemented");
        return try PerformanceNavigationTimingImpl.get_domContentLoadedEventStart(instance);
    }

    pub fn get_domContentLoadedEventEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_domContentLoadedEventEnd) @compileError("PerformanceNavigationTimingImpl declares no get_domContentLoadedEventEnd: PerformanceNavigationTiming.domContentLoadedEventEnd is not implemented");
        return try PerformanceNavigationTimingImpl.get_domContentLoadedEventEnd(instance);
    }

    pub fn get_domComplete(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_domComplete) @compileError("PerformanceNavigationTimingImpl declares no get_domComplete: PerformanceNavigationTiming.domComplete is not implemented");
        return try PerformanceNavigationTimingImpl.get_domComplete(instance);
    }

    pub fn get_loadEventStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_loadEventStart) @compileError("PerformanceNavigationTimingImpl declares no get_loadEventStart: PerformanceNavigationTiming.loadEventStart is not implemented");
        return try PerformanceNavigationTimingImpl.get_loadEventStart(instance);
    }

    pub fn get_loadEventEnd(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_loadEventEnd) @compileError("PerformanceNavigationTimingImpl declares no get_loadEventEnd: PerformanceNavigationTiming.loadEventEnd is not implemented");
        return try PerformanceNavigationTimingImpl.get_loadEventEnd(instance);
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!NavigationTimingType {
        if (comptime !implemented.get_type) @compileError("PerformanceNavigationTimingImpl declares no get_type: PerformanceNavigationTiming.type is not implemented");
        return try PerformanceNavigationTimingImpl.get_type(instance);
    }

    pub fn get_redirectCount(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_redirectCount) @compileError("PerformanceNavigationTimingImpl declares no get_redirectCount: PerformanceNavigationTiming.redirectCount is not implemented");
        return try PerformanceNavigationTimingImpl.get_redirectCount(instance);
    }

    pub fn get_criticalCHRestart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_criticalCHRestart) @compileError("PerformanceNavigationTimingImpl declares no get_criticalCHRestart: PerformanceNavigationTiming.criticalCHRestart is not implemented");
        return try PerformanceNavigationTimingImpl.get_criticalCHRestart(instance);
    }

    pub fn get_notRestoredReasons(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_notRestoredReasons) @compileError("PerformanceNavigationTimingImpl declares no get_notRestoredReasons: PerformanceNavigationTiming.notRestoredReasons is not implemented");
        return try PerformanceNavigationTimingImpl.get_notRestoredReasons(instance);
    }

    pub fn get_confidence(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_confidence) @compileError("PerformanceNavigationTimingImpl declares no get_confidence: PerformanceNavigationTiming.confidence is not implemented");
        return try PerformanceNavigationTimingImpl.get_confidence(instance);
    }

    pub fn get_activationStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_activationStart) @compileError("PerformanceNavigationTimingImpl declares no get_activationStart: PerformanceNavigationTiming.activationStart is not implemented");
        return try PerformanceNavigationTimingImpl.get_activationStart(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_unloadEventStart = @hasDecl(PerformanceNavigationTimingImpl, "get_unloadEventStart"),
        .get_unloadEventEnd = @hasDecl(PerformanceNavigationTimingImpl, "get_unloadEventEnd"),
        .get_domInteractive = @hasDecl(PerformanceNavigationTimingImpl, "get_domInteractive"),
        .get_domContentLoadedEventStart = @hasDecl(PerformanceNavigationTimingImpl, "get_domContentLoadedEventStart"),
        .get_domContentLoadedEventEnd = @hasDecl(PerformanceNavigationTimingImpl, "get_domContentLoadedEventEnd"),
        .get_domComplete = @hasDecl(PerformanceNavigationTimingImpl, "get_domComplete"),
        .get_loadEventStart = @hasDecl(PerformanceNavigationTimingImpl, "get_loadEventStart"),
        .get_loadEventEnd = @hasDecl(PerformanceNavigationTimingImpl, "get_loadEventEnd"),
        .get_type = @hasDecl(PerformanceNavigationTimingImpl, "get_type"),
        .get_redirectCount = @hasDecl(PerformanceNavigationTimingImpl, "get_redirectCount"),
        .get_criticalCHRestart = @hasDecl(PerformanceNavigationTimingImpl, "get_criticalCHRestart"),
        .get_notRestoredReasons = @hasDecl(PerformanceNavigationTimingImpl, "get_notRestoredReasons"),
        .get_confidence = @hasDecl(PerformanceNavigationTimingImpl, "get_confidence"),
        .get_activationStart = @hasDecl(PerformanceNavigationTimingImpl, "get_activationStart"),
        .call_toJSON = true,
    };
};
