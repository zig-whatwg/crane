//! Generated from: navigation-timing.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PerformanceTimingImpl = @import("impls").PerformanceTiming;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

pub const PerformanceTiming = struct {
    pub const Meta = struct {
        pub const name = "PerformanceTiming";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PerformanceTiming", implemented, .{
            .{ "navigationStart", "get_navigationStart", null },
            .{ "unloadEventStart", "get_unloadEventStart", null },
            .{ "unloadEventEnd", "get_unloadEventEnd", null },
            .{ "redirectStart", "get_redirectStart", null },
            .{ "redirectEnd", "get_redirectEnd", null },
            .{ "fetchStart", "get_fetchStart", null },
            .{ "domainLookupStart", "get_domainLookupStart", null },
            .{ "domainLookupEnd", "get_domainLookupEnd", null },
            .{ "connectStart", "get_connectStart", null },
            .{ "connectEnd", "get_connectEnd", null },
            .{ "secureConnectionStart", "get_secureConnectionStart", null },
            .{ "requestStart", "get_requestStart", null },
            .{ "responseStart", "get_responseStart", null },
            .{ "responseEnd", "get_responseEnd", null },
            .{ "domLoading", "get_domLoading", null },
            .{ "domInteractive", "get_domInteractive", null },
            .{ "domContentLoadedEventStart", "get_domContentLoadedEventStart", null },
            .{ "domContentLoadedEventEnd", "get_domContentLoadedEventEnd", null },
            .{ "domComplete", "get_domComplete", null },
            .{ "loadEventStart", "get_loadEventStart", null },
            .{ "loadEventEnd", "get_loadEventEnd", null },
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
        pub const eager_properties = webidl.exposure.attributes("PerformanceTiming", implemented, .{
            .{ "navigationStart", "get_navigationStart", null },
            .{ "unloadEventStart", "get_unloadEventStart", null },
            .{ "unloadEventEnd", "get_unloadEventEnd", null },
            .{ "redirectStart", "get_redirectStart", null },
            .{ "redirectEnd", "get_redirectEnd", null },
            .{ "fetchStart", "get_fetchStart", null },
            .{ "domainLookupStart", "get_domainLookupStart", null },
            .{ "domainLookupEnd", "get_domainLookupEnd", null },
            .{ "connectStart", "get_connectStart", null },
            .{ "connectEnd", "get_connectEnd", null },
            .{ "secureConnectionStart", "get_secureConnectionStart", null },
            .{ "requestStart", "get_requestStart", null },
            .{ "responseStart", "get_responseStart", null },
            .{ "responseEnd", "get_responseEnd", null },
            .{ "domLoading", "get_domLoading", null },
            .{ "domInteractive", "get_domInteractive", null },
            .{ "domContentLoadedEventStart", "get_domContentLoadedEventStart", null },
            .{ "domContentLoadedEventEnd", "get_domContentLoadedEventEnd", null },
            .{ "domComplete", "get_domComplete", null },
            .{ "loadEventStart", "get_loadEventStart", null },
            .{ "loadEventEnd", "get_loadEventEnd", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PerformanceTiming", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PerformanceTimingImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").PerformanceTiming.implemented.get_navigationStart, .{ "navigationStart", @import("interfaces").PerformanceTiming, "get_navigationStart" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_unloadEventStart, .{ "unloadEventStart", @import("interfaces").PerformanceTiming, "get_unloadEventStart" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_unloadEventEnd, .{ "unloadEventEnd", @import("interfaces").PerformanceTiming, "get_unloadEventEnd" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_redirectStart, .{ "redirectStart", @import("interfaces").PerformanceTiming, "get_redirectStart" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_redirectEnd, .{ "redirectEnd", @import("interfaces").PerformanceTiming, "get_redirectEnd" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_fetchStart, .{ "fetchStart", @import("interfaces").PerformanceTiming, "get_fetchStart" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_domainLookupStart, .{ "domainLookupStart", @import("interfaces").PerformanceTiming, "get_domainLookupStart" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_domainLookupEnd, .{ "domainLookupEnd", @import("interfaces").PerformanceTiming, "get_domainLookupEnd" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_connectStart, .{ "connectStart", @import("interfaces").PerformanceTiming, "get_connectStart" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_connectEnd, .{ "connectEnd", @import("interfaces").PerformanceTiming, "get_connectEnd" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_secureConnectionStart, .{ "secureConnectionStart", @import("interfaces").PerformanceTiming, "get_secureConnectionStart" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_requestStart, .{ "requestStart", @import("interfaces").PerformanceTiming, "get_requestStart" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_responseStart, .{ "responseStart", @import("interfaces").PerformanceTiming, "get_responseStart" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_responseEnd, .{ "responseEnd", @import("interfaces").PerformanceTiming, "get_responseEnd" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_domLoading, .{ "domLoading", @import("interfaces").PerformanceTiming, "get_domLoading" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_domInteractive, .{ "domInteractive", @import("interfaces").PerformanceTiming, "get_domInteractive" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_domContentLoadedEventStart, .{ "domContentLoadedEventStart", @import("interfaces").PerformanceTiming, "get_domContentLoadedEventStart" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_domContentLoadedEventEnd, .{ "domContentLoadedEventEnd", @import("interfaces").PerformanceTiming, "get_domContentLoadedEventEnd" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_domComplete, .{ "domComplete", @import("interfaces").PerformanceTiming, "get_domComplete" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_loadEventStart, .{ "loadEventStart", @import("interfaces").PerformanceTiming, "get_loadEventStart" } },
        .{ @import("interfaces").PerformanceTiming.implemented.get_loadEventEnd, .{ "loadEventEnd", @import("interfaces").PerformanceTiming, "get_loadEventEnd" } },
    });

    const delegates = .{
        .get_connectEnd = if (implemented.get_connectEnd) &get_connectEnd else null,
        .get_connectStart = if (implemented.get_connectStart) &get_connectStart else null,
        .get_domComplete = if (implemented.get_domComplete) &get_domComplete else null,
        .get_domContentLoadedEventEnd = if (implemented.get_domContentLoadedEventEnd) &get_domContentLoadedEventEnd else null,
        .get_domContentLoadedEventStart = if (implemented.get_domContentLoadedEventStart) &get_domContentLoadedEventStart else null,
        .get_domInteractive = if (implemented.get_domInteractive) &get_domInteractive else null,
        .get_domLoading = if (implemented.get_domLoading) &get_domLoading else null,
        .get_domainLookupEnd = if (implemented.get_domainLookupEnd) &get_domainLookupEnd else null,
        .get_domainLookupStart = if (implemented.get_domainLookupStart) &get_domainLookupStart else null,
        .get_fetchStart = if (implemented.get_fetchStart) &get_fetchStart else null,
        .get_loadEventEnd = if (implemented.get_loadEventEnd) &get_loadEventEnd else null,
        .get_loadEventStart = if (implemented.get_loadEventStart) &get_loadEventStart else null,
        .get_navigationStart = if (implemented.get_navigationStart) &get_navigationStart else null,
        .get_redirectEnd = if (implemented.get_redirectEnd) &get_redirectEnd else null,
        .get_redirectStart = if (implemented.get_redirectStart) &get_redirectStart else null,
        .get_requestStart = if (implemented.get_requestStart) &get_requestStart else null,
        .get_responseEnd = if (implemented.get_responseEnd) &get_responseEnd else null,
        .get_responseStart = if (implemented.get_responseStart) &get_responseStart else null,
        .get_secureConnectionStart = if (implemented.get_secureConnectionStart) &get_secureConnectionStart else null,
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
            if (comptime !takesConstructionArg(field_name)) @compileError("PerformanceTiming has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PerformanceTimingImpl, "init") and @hasDecl(PerformanceTimingImpl, "initOwn")) @compileError("PerformanceTimingImpl defines both init and initOwn");
        if (comptime @hasDecl(PerformanceTimingImpl, "init")) return PerformanceTimingImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(PerformanceTimingImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try PerformanceTimingImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PerformanceTimingImpl, "init")) return false;
        if (comptime @hasDecl(PerformanceTimingImpl, "construction_args")) {
            inline for (PerformanceTimingImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PerformanceTimingImpl, "deinit") and @hasDecl(PerformanceTimingImpl, "deinitOwn")) @compileError("PerformanceTimingImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PerformanceTimingImpl, "deinit")) return PerformanceTimingImpl.deinit(instance);
        if (comptime @hasDecl(PerformanceTimingImpl, "deinitOwn")) PerformanceTimingImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PerformanceTiming")) {
            if (comptime @hasDecl(impls.PerformanceTiming, "installHooks")) impls.PerformanceTiming.installHooks();
        }
    }

    pub fn get_navigationStart(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_navigationStart) @compileError("PerformanceTimingImpl declares no get_navigationStart: PerformanceTiming.navigationStart is not implemented");
        return try PerformanceTimingImpl.get_navigationStart(instance);
    }

    pub fn get_unloadEventStart(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_unloadEventStart) @compileError("PerformanceTimingImpl declares no get_unloadEventStart: PerformanceTiming.unloadEventStart is not implemented");
        return try PerformanceTimingImpl.get_unloadEventStart(instance);
    }

    pub fn get_unloadEventEnd(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_unloadEventEnd) @compileError("PerformanceTimingImpl declares no get_unloadEventEnd: PerformanceTiming.unloadEventEnd is not implemented");
        return try PerformanceTimingImpl.get_unloadEventEnd(instance);
    }

    pub fn get_redirectStart(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_redirectStart) @compileError("PerformanceTimingImpl declares no get_redirectStart: PerformanceTiming.redirectStart is not implemented");
        return try PerformanceTimingImpl.get_redirectStart(instance);
    }

    pub fn get_redirectEnd(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_redirectEnd) @compileError("PerformanceTimingImpl declares no get_redirectEnd: PerformanceTiming.redirectEnd is not implemented");
        return try PerformanceTimingImpl.get_redirectEnd(instance);
    }

    pub fn get_fetchStart(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_fetchStart) @compileError("PerformanceTimingImpl declares no get_fetchStart: PerformanceTiming.fetchStart is not implemented");
        return try PerformanceTimingImpl.get_fetchStart(instance);
    }

    pub fn get_domainLookupStart(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_domainLookupStart) @compileError("PerformanceTimingImpl declares no get_domainLookupStart: PerformanceTiming.domainLookupStart is not implemented");
        return try PerformanceTimingImpl.get_domainLookupStart(instance);
    }

    pub fn get_domainLookupEnd(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_domainLookupEnd) @compileError("PerformanceTimingImpl declares no get_domainLookupEnd: PerformanceTiming.domainLookupEnd is not implemented");
        return try PerformanceTimingImpl.get_domainLookupEnd(instance);
    }

    pub fn get_connectStart(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_connectStart) @compileError("PerformanceTimingImpl declares no get_connectStart: PerformanceTiming.connectStart is not implemented");
        return try PerformanceTimingImpl.get_connectStart(instance);
    }

    pub fn get_connectEnd(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_connectEnd) @compileError("PerformanceTimingImpl declares no get_connectEnd: PerformanceTiming.connectEnd is not implemented");
        return try PerformanceTimingImpl.get_connectEnd(instance);
    }

    pub fn get_secureConnectionStart(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_secureConnectionStart) @compileError("PerformanceTimingImpl declares no get_secureConnectionStart: PerformanceTiming.secureConnectionStart is not implemented");
        return try PerformanceTimingImpl.get_secureConnectionStart(instance);
    }

    pub fn get_requestStart(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_requestStart) @compileError("PerformanceTimingImpl declares no get_requestStart: PerformanceTiming.requestStart is not implemented");
        return try PerformanceTimingImpl.get_requestStart(instance);
    }

    pub fn get_responseStart(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_responseStart) @compileError("PerformanceTimingImpl declares no get_responseStart: PerformanceTiming.responseStart is not implemented");
        return try PerformanceTimingImpl.get_responseStart(instance);
    }

    pub fn get_responseEnd(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_responseEnd) @compileError("PerformanceTimingImpl declares no get_responseEnd: PerformanceTiming.responseEnd is not implemented");
        return try PerformanceTimingImpl.get_responseEnd(instance);
    }

    pub fn get_domLoading(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_domLoading) @compileError("PerformanceTimingImpl declares no get_domLoading: PerformanceTiming.domLoading is not implemented");
        return try PerformanceTimingImpl.get_domLoading(instance);
    }

    pub fn get_domInteractive(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_domInteractive) @compileError("PerformanceTimingImpl declares no get_domInteractive: PerformanceTiming.domInteractive is not implemented");
        return try PerformanceTimingImpl.get_domInteractive(instance);
    }

    pub fn get_domContentLoadedEventStart(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_domContentLoadedEventStart) @compileError("PerformanceTimingImpl declares no get_domContentLoadedEventStart: PerformanceTiming.domContentLoadedEventStart is not implemented");
        return try PerformanceTimingImpl.get_domContentLoadedEventStart(instance);
    }

    pub fn get_domContentLoadedEventEnd(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_domContentLoadedEventEnd) @compileError("PerformanceTimingImpl declares no get_domContentLoadedEventEnd: PerformanceTiming.domContentLoadedEventEnd is not implemented");
        return try PerformanceTimingImpl.get_domContentLoadedEventEnd(instance);
    }

    pub fn get_domComplete(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_domComplete) @compileError("PerformanceTimingImpl declares no get_domComplete: PerformanceTiming.domComplete is not implemented");
        return try PerformanceTimingImpl.get_domComplete(instance);
    }

    pub fn get_loadEventStart(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_loadEventStart) @compileError("PerformanceTimingImpl declares no get_loadEventStart: PerformanceTiming.loadEventStart is not implemented");
        return try PerformanceTimingImpl.get_loadEventStart(instance);
    }

    pub fn get_loadEventEnd(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_loadEventEnd) @compileError("PerformanceTimingImpl declares no get_loadEventEnd: PerformanceTiming.loadEventEnd is not implemented");
        return try PerformanceTimingImpl.get_loadEventEnd(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_navigationStart = @hasDecl(PerformanceTimingImpl, "get_navigationStart"),
        .get_unloadEventStart = @hasDecl(PerformanceTimingImpl, "get_unloadEventStart"),
        .get_unloadEventEnd = @hasDecl(PerformanceTimingImpl, "get_unloadEventEnd"),
        .get_redirectStart = @hasDecl(PerformanceTimingImpl, "get_redirectStart"),
        .get_redirectEnd = @hasDecl(PerformanceTimingImpl, "get_redirectEnd"),
        .get_fetchStart = @hasDecl(PerformanceTimingImpl, "get_fetchStart"),
        .get_domainLookupStart = @hasDecl(PerformanceTimingImpl, "get_domainLookupStart"),
        .get_domainLookupEnd = @hasDecl(PerformanceTimingImpl, "get_domainLookupEnd"),
        .get_connectStart = @hasDecl(PerformanceTimingImpl, "get_connectStart"),
        .get_connectEnd = @hasDecl(PerformanceTimingImpl, "get_connectEnd"),
        .get_secureConnectionStart = @hasDecl(PerformanceTimingImpl, "get_secureConnectionStart"),
        .get_requestStart = @hasDecl(PerformanceTimingImpl, "get_requestStart"),
        .get_responseStart = @hasDecl(PerformanceTimingImpl, "get_responseStart"),
        .get_responseEnd = @hasDecl(PerformanceTimingImpl, "get_responseEnd"),
        .get_domLoading = @hasDecl(PerformanceTimingImpl, "get_domLoading"),
        .get_domInteractive = @hasDecl(PerformanceTimingImpl, "get_domInteractive"),
        .get_domContentLoadedEventStart = @hasDecl(PerformanceTimingImpl, "get_domContentLoadedEventStart"),
        .get_domContentLoadedEventEnd = @hasDecl(PerformanceTimingImpl, "get_domContentLoadedEventEnd"),
        .get_domComplete = @hasDecl(PerformanceTimingImpl, "get_domComplete"),
        .get_loadEventStart = @hasDecl(PerformanceTimingImpl, "get_loadEventStart"),
        .get_loadEventEnd = @hasDecl(PerformanceTimingImpl, "get_loadEventEnd"),
        .call_toJSON = true,
    };
};
