//! Generated from: hr-time.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PerformanceImpl = @import("impls").Performance;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const PerformanceEntryList = @import("typedefs").PerformanceEntryList;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventCounts = @import("interfaces").EventCounts;
const MemoryMeasurement = @import("dictionaries").MemoryMeasurement;
const PerformanceTiming = @import("interfaces").PerformanceTiming;
const PerformanceMeasure = @import("interfaces").PerformanceMeasure;
const Observable = @import("interfaces").Observable;
const PerformanceMarkOptions = @import("dictionaries").PerformanceMarkOptions;
const Event = @import("interfaces").Event;
const DOMStringOrPerformanceMeasureOptions = @import("typedefs").DOMStringOrPerformanceMeasureOptions;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const PerformanceNavigation = @import("interfaces").PerformanceNavigation;
const EventListener = @import("interfaces").EventListener;
const PerformanceMark = @import("interfaces").PerformanceMark;
const DOMString = @import("typedefs").DOMString;
const EventHandler = @import("typedefs").EventHandler;

pub const Performance = struct {
    pub const Meta = struct {
        pub const name = "Performance";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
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
        pub const properties = webidl.exposure.attributes("Performance", implemented, .{
            .{ "timeOrigin", "get_timeOrigin", null },
            .{ "eventCounts", "get_eventCounts", null },
            .{ "interactionCount", "get_interactionCount", null },
            .{ "timing", "get_timing", null },
            .{ "navigation", "get_navigation", null },
            .{ "onresourcetimingbufferfull", "get_onresourcetimingbufferfull", "set_onresourcetimingbufferfull" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "eventCounts",
            "timing",
            "navigation",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "now", "call_now", 0 },
            .{ "toJSON", "call_toJSON", 0 },
            .{ "measureUserAgentSpecificMemory", "call_measureUserAgentSpecificMemory", 0 },
            .{ "getEntries", "call_getEntries", 0 },
            .{ "getEntriesByType", "call_getEntriesByType", 1 },
            .{ "getEntriesByName", "call_getEntriesByName", 1 },
            .{ "clearResourceTimings", "call_clearResourceTimings", 0 },
            .{ "setResourceTimingBufferSize", "call_setResourceTimingBufferSize", 1 },
            .{ "mark", "call_mark", 1 },
            .{ "clearMarks", "call_clearMarks", 0 },
            .{ "measure", "call_measure", 1 },
            .{ "clearMeasures", "call_clearMeasures", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "now",
            "toJSON",
            "measureUserAgentSpecificMemory",
            "getEntries",
            "getEntriesByType",
            "getEntriesByName",
            "clearResourceTimings",
            "setResourceTimingBufferSize",
            "mark",
            "clearMarks",
            "measure",
            "clearMeasures",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Performance", implemented, .{
            .{ "timeOrigin", "get_timeOrigin", null },
            .{ "eventCounts", "get_eventCounts", null },
            .{ "interactionCount", "get_interactionCount", null },
            .{ "timing", "get_timing", null },
            .{ "navigation", "get_navigation", null },
            .{ "onresourcetimingbufferfull", "get_onresourcetimingbufferfull", "set_onresourcetimingbufferfull" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Performance", implemented, .{});

        pub const has_constructor = false;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "eventCounts", .{"Window"} },
            .{ "interactionCount", .{"Window"} },
            .{ "timing", .{"Window"} },
            .{ "navigation", .{"Window"} },
            .{ "measureUserAgentSpecificMemory", .{ "Window", "ServiceWorker", "SharedWorker" } },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_eventCounts: ?*runtime.Instance = null,
            cached_timing: ?*runtime.Instance = null,
            cached_navigation: ?*runtime.Instance = null,
            _internal: ?*PerformanceImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").Performance.implemented.get_timeOrigin, .{ "timeOrigin", @import("interfaces").Performance, "get_timeOrigin" } },
        .{ @import("interfaces").Performance.implemented.get_interactionCount, .{ "interactionCount", @import("interfaces").Performance, "get_interactionCount" } },
        .{ @import("interfaces").Performance.implemented.get_timing, .{ "timing", @import("interfaces").Performance, "get_timing" } },
        .{ @import("interfaces").Performance.implemented.get_navigation, .{ "navigation", @import("interfaces").Performance, "get_navigation" } },
    });

    const delegates = .{
        .get_eventCounts = if (implemented.get_eventCounts) &get_eventCounts else null,
        .get_interactionCount = if (implemented.get_interactionCount) &get_interactionCount else null,
        .get_navigation = if (implemented.get_navigation) &get_navigation else null,
        .get_onresourcetimingbufferfull = if (implemented.get_onresourcetimingbufferfull) &get_onresourcetimingbufferfull else null,
        .get_timeOrigin = if (implemented.get_timeOrigin) &get_timeOrigin else null,
        .get_timing = if (implemented.get_timing) &get_timing else null,

        .set_onresourcetimingbufferfull = if (implemented.set_onresourcetimingbufferfull) &set_onresourcetimingbufferfull else null,

        .call_clearMarks = if (implemented.call_clearMarks) &call_clearMarks else null,
        .call_clearMeasures = if (implemented.call_clearMeasures) &call_clearMeasures else null,
        .call_clearResourceTimings = if (implemented.call_clearResourceTimings) &call_clearResourceTimings else null,
        .call_getEntries = if (implemented.call_getEntries) &call_getEntries else null,
        .call_getEntriesByName = if (implemented.call_getEntriesByName) &call_getEntriesByName else null,
        .call_getEntriesByType = if (implemented.call_getEntriesByType) &call_getEntriesByType else null,
        .call_mark = if (implemented.call_mark) &call_mark else null,
        .call_measure = if (implemented.call_measure) &call_measure else null,
        .call_measureUserAgentSpecificMemory = if (implemented.call_measureUserAgentSpecificMemory) &call_measureUserAgentSpecificMemory else null,
        .call_now = if (implemented.call_now) &call_now else null,
        .call_setResourceTimingBufferSize = if (implemented.call_setResourceTimingBufferSize) &call_setResourceTimingBufferSize else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Performance has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PerformanceImpl, "init") and @hasDecl(PerformanceImpl, "initOwn")) @compileError("PerformanceImpl defines both init and initOwn");
        if (comptime @hasDecl(PerformanceImpl, "init")) return PerformanceImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(PerformanceImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try PerformanceImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PerformanceImpl, "init")) return false;
        if (comptime @hasDecl(PerformanceImpl, "construction_args")) {
            inline for (PerformanceImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PerformanceImpl, "deinit") and @hasDecl(PerformanceImpl, "deinitOwn")) @compileError("PerformanceImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(PerformanceImpl, "deinit")) return PerformanceImpl.deinit(instance);
        if (comptime @hasDecl(PerformanceImpl, "deinitOwn")) PerformanceImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Performance")) {
            if (comptime @hasDecl(impls.Performance, "installHooks")) impls.Performance.installHooks();
        }
    }

    pub fn get_timeOrigin(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_timeOrigin) @compileError("PerformanceImpl declares no get_timeOrigin: Performance.timeOrigin is not implemented");
        return try PerformanceImpl.get_timeOrigin(instance);
    }

    /// Extended attributes: [SameObject], [Exposed=Window]
    pub fn get_eventCounts(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_eventCounts) @compileError("PerformanceImpl declares no get_eventCounts: Performance.eventCounts is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_eventCounts) |cached| {
            return cached;
        }
        const value = try PerformanceImpl.get_eventCounts(instance);
        try @import("dom").same_object_cache.made(instance, value, "eventCounts", .impl_keeps);
        state.own.cached_eventCounts = value;
        return value;
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_interactionCount(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_interactionCount) @compileError("PerformanceImpl declares no get_interactionCount: Performance.interactionCount is not implemented");
        return try PerformanceImpl.get_interactionCount(instance);
    }

    /// Extended attributes: [SameObject], [Exposed=Window]
    pub fn get_timing(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_timing) @compileError("PerformanceImpl declares no get_timing: Performance.timing is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_timing) |cached| {
            return cached;
        }
        const value = try PerformanceImpl.get_timing(instance);
        try @import("dom").same_object_cache.made(instance, value, "timing", .per_miss);
        state.own.cached_timing = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Exposed=Window]
    pub fn get_navigation(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_navigation) @compileError("PerformanceImpl declares no get_navigation: Performance.navigation is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_navigation) |cached| {
            return cached;
        }
        const value = try PerformanceImpl.get_navigation(instance);
        try @import("dom").same_object_cache.made(instance, value, "navigation", .per_miss);
        state.own.cached_navigation = value;
        return value;
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onresourcetimingbufferfull(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(PerformanceImpl, "get_onresourcetimingbufferfull")) return try PerformanceImpl.get_onresourcetimingbufferfull(instance);
        return event_handlers.value(EventHandler, instance, "onresourcetimingbufferfull");
    }

    pub fn set_onresourcetimingbufferfull(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(PerformanceImpl, "set_onresourcetimingbufferfull")) return try PerformanceImpl.set_onresourcetimingbufferfull(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onresourcetimingbufferfull", value);
    }

    pub fn call_clearResourceTimings(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_clearResourceTimings) @compileError("PerformanceImpl declares no call_clearResourceTimings: Performance.clearResourceTimings is not implemented");
        return try PerformanceImpl.call_clearResourceTimings(instance);
    }

    pub fn call_clearMeasures(instance: *runtime.Instance, measureName: webidl.Opt(runtime.DOMString)) anyerror!void {
        if (comptime !implemented.call_clearMeasures) @compileError("PerformanceImpl declares no call_clearMeasures: Performance.clearMeasures is not implemented");

        return try PerformanceImpl.call_clearMeasures(instance, measureName);
    }

    pub fn call_mark(instance: *runtime.Instance, markName: runtime.DOMString, markOptions: webidl.Opt(PerformanceMarkOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_mark) @compileError("PerformanceImpl declares no call_mark: Performance.mark is not implemented");

        return try PerformanceImpl.call_mark(instance, markName, markOptions);
    }

    pub fn call_getEntriesByName(instance: *runtime.Instance, name: runtime.DOMString, @"type": webidl.Opt(runtime.DOMString)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getEntriesByName) @compileError("PerformanceImpl declares no call_getEntriesByName: Performance.getEntriesByName is not implemented");

        return try PerformanceImpl.call_getEntriesByName(instance, name, @"type");
    }

    pub fn call_setResourceTimingBufferSize(instance: *runtime.Instance, maxSize: u32) anyerror!void {
        if (comptime !implemented.call_setResourceTimingBufferSize) @compileError("PerformanceImpl declares no call_setResourceTimingBufferSize: Performance.setResourceTimingBufferSize is not implemented");

        return try PerformanceImpl.call_setResourceTimingBufferSize(instance, maxSize);
    }

    pub fn call_measure(instance: *runtime.Instance, measureName: runtime.DOMString, startOrMeasureOptions: webidl.Opt(DOMStringOrPerformanceMeasureOptions), endMark: webidl.Opt(runtime.DOMString)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_measure) @compileError("PerformanceImpl declares no call_measure: Performance.measure is not implemented");

        return try PerformanceImpl.call_measure(instance, measureName, startOrMeasureOptions, endMark);
    }

    pub fn call_now(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.call_now) @compileError("PerformanceImpl declares no call_now: Performance.now is not implemented");
        return try PerformanceImpl.call_now(instance);
    }

    pub fn call_getEntries(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getEntries) @compileError("PerformanceImpl declares no call_getEntries: Performance.getEntries is not implemented");
        return try PerformanceImpl.call_getEntries(instance);
    }

    pub fn call_clearMarks(instance: *runtime.Instance, markName: webidl.Opt(runtime.DOMString)) anyerror!void {
        if (comptime !implemented.call_clearMarks) @compileError("PerformanceImpl declares no call_clearMarks: Performance.clearMarks is not implemented");

        return try PerformanceImpl.call_clearMarks(instance, markName);
    }

    pub fn call_getEntriesByType(instance: *runtime.Instance, @"type": runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getEntriesByType) @compileError("PerformanceImpl declares no call_getEntriesByType: Performance.getEntriesByType is not implemented");

        return try PerformanceImpl.call_getEntriesByType(instance, @"type");
    }

    /// Extended attributes: [Exposed=(Window,ServiceWorker,SharedWorker)], [CrossOriginIsolated]
    pub fn call_measureUserAgentSpecificMemory(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_measureUserAgentSpecificMemory) @compileError("PerformanceImpl declares no call_measureUserAgentSpecificMemory: Performance.measureUserAgentSpecificMemory is not implemented");
        return try PerformanceImpl.call_measureUserAgentSpecificMemory(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onresourcetimingbufferfull"};

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_measureUserAgentSpecificMemory",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_timeOrigin = @hasDecl(PerformanceImpl, "get_timeOrigin"),
        .get_eventCounts = @hasDecl(PerformanceImpl, "get_eventCounts"),
        .get_interactionCount = @hasDecl(PerformanceImpl, "get_interactionCount"),
        .get_timing = @hasDecl(PerformanceImpl, "get_timing"),
        .get_navigation = @hasDecl(PerformanceImpl, "get_navigation"),
        .get_onresourcetimingbufferfull = true,
        .set_onresourcetimingbufferfull = true,
        .call_clearResourceTimings = @hasDecl(PerformanceImpl, "call_clearResourceTimings"),
        .call_clearMeasures = @hasDecl(PerformanceImpl, "call_clearMeasures"),
        .call_mark = @hasDecl(PerformanceImpl, "call_mark"),
        .call_getEntriesByName = @hasDecl(PerformanceImpl, "call_getEntriesByName"),
        .call_setResourceTimingBufferSize = @hasDecl(PerformanceImpl, "call_setResourceTimingBufferSize"),
        .call_toJSON = true,
        .call_measure = @hasDecl(PerformanceImpl, "call_measure"),
        .call_now = @hasDecl(PerformanceImpl, "call_now"),
        .call_getEntries = @hasDecl(PerformanceImpl, "call_getEntries"),
        .call_clearMarks = @hasDecl(PerformanceImpl, "call_clearMarks"),
        .call_getEntriesByType = @hasDecl(PerformanceImpl, "call_getEntriesByType"),
        .call_measureUserAgentSpecificMemory = false, // PerformanceImpl.call_measureUserAgentSpecificMemory is a NotImplemented stub
    };
};
