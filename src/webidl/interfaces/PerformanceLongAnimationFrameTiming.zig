//! Generated from: long-animation-frames.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PerformanceLongAnimationFrameTimingImpl = @import("impls").PerformanceLongAnimationFrameTiming;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PerformanceEntry = @import("interfaces").PerformanceEntry;
const PaintTimingMixin = @import("mixins").PaintTimingMixin;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const PerformanceScriptTiming = @import("interfaces").PerformanceScriptTiming;
const DOMString = @import("typedefs").DOMString;

pub const PerformanceLongAnimationFrameTiming = struct {
    pub const Meta = struct {
        pub const name = "PerformanceLongAnimationFrameTiming";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = PerformanceEntry.State;
        pub const ParentInterface = PerformanceEntry;
        pub const MixinTypes = &.{
            PaintTimingMixin,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PerformanceLongAnimationFrameTiming", implemented, .{
            .{ "startTime", "get_startTime", null },
            .{ "duration", "get_duration", null },
            .{ "name", "get_name", null },
            .{ "entryType", "get_entryType", null },
            .{ "renderStart", "get_renderStart", null },
            .{ "styleAndLayoutStart", "get_styleAndLayoutStart", null },
            .{ "styleDuration", "get_styleDuration", null },
            .{ "layoutDuration", "get_layoutDuration", null },
            .{ "blockingDuration", "get_blockingDuration", null },
            .{ "firstUIEventTimestamp", "get_firstUIEventTimestamp", null },
            .{ "scripts", "get_scripts", null },
            .{ "paintTime", "get_paintTime", null },
            .{ "presentationTime", "get_presentationTime", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "scripts",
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
        pub const eager_properties = webidl.exposure.attributes("PerformanceLongAnimationFrameTiming", implemented, .{
            .{ "startTime", "get_startTime", null },
            .{ "duration", "get_duration", null },
            .{ "name", "get_name", null },
            .{ "entryType", "get_entryType", null },
            .{ "renderStart", "get_renderStart", null },
            .{ "styleAndLayoutStart", "get_styleAndLayoutStart", null },
            .{ "styleDuration", "get_styleDuration", null },
            .{ "layoutDuration", "get_layoutDuration", null },
            .{ "blockingDuration", "get_blockingDuration", null },
            .{ "firstUIEventTimestamp", "get_firstUIEventTimestamp", null },
            .{ "scripts", "get_scripts", null },
            .{ "paintTime", "get_paintTime", null },
            .{ "presentationTime", "get_presentationTime", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PerformanceLongAnimationFrameTiming", implemented, .{});

        pub const has_constructor = false;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "paintTime", .{"Window"} },
            .{ "presentationTime", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_scripts: ?runtime.JSValue = null,
            _internal: ?*PerformanceLongAnimationFrameTimingImpl.InternalState = null,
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
        .{ @import("interfaces").PerformanceLongAnimationFrameTiming.implemented.get_startTime, .{ "startTime", @import("interfaces").PerformanceLongAnimationFrameTiming, "get_startTime" } },
        .{ @import("interfaces").PerformanceLongAnimationFrameTiming.implemented.get_duration, .{ "duration", @import("interfaces").PerformanceLongAnimationFrameTiming, "get_duration" } },
        .{ @import("interfaces").PerformanceLongAnimationFrameTiming.implemented.get_name, .{ "name", @import("interfaces").PerformanceLongAnimationFrameTiming, "get_name" } },
        .{ @import("interfaces").PerformanceLongAnimationFrameTiming.implemented.get_entryType, .{ "entryType", @import("interfaces").PerformanceLongAnimationFrameTiming, "get_entryType" } },
        .{ @import("interfaces").PerformanceLongAnimationFrameTiming.implemented.get_renderStart, .{ "renderStart", @import("interfaces").PerformanceLongAnimationFrameTiming, "get_renderStart" } },
        .{ @import("interfaces").PerformanceLongAnimationFrameTiming.implemented.get_styleAndLayoutStart, .{ "styleAndLayoutStart", @import("interfaces").PerformanceLongAnimationFrameTiming, "get_styleAndLayoutStart" } },
        .{ @import("interfaces").PerformanceLongAnimationFrameTiming.implemented.get_styleDuration, .{ "styleDuration", @import("interfaces").PerformanceLongAnimationFrameTiming, "get_styleDuration" } },
        .{ @import("interfaces").PerformanceLongAnimationFrameTiming.implemented.get_layoutDuration, .{ "layoutDuration", @import("interfaces").PerformanceLongAnimationFrameTiming, "get_layoutDuration" } },
        .{ @import("interfaces").PerformanceLongAnimationFrameTiming.implemented.get_blockingDuration, .{ "blockingDuration", @import("interfaces").PerformanceLongAnimationFrameTiming, "get_blockingDuration" } },
        .{ @import("interfaces").PerformanceLongAnimationFrameTiming.implemented.get_firstUIEventTimestamp, .{ "firstUIEventTimestamp", @import("interfaces").PerformanceLongAnimationFrameTiming, "get_firstUIEventTimestamp" } },
        .{ @import("interfaces").PerformanceLongAnimationFrameTiming.implemented.get_scripts, .{ "scripts", @import("interfaces").PerformanceLongAnimationFrameTiming, "get_scripts" } },
        .{ @import("interfaces").PerformanceLongAnimationFrameTiming.implemented.get_paintTime, .{ "paintTime", @import("interfaces").PerformanceLongAnimationFrameTiming, "get_paintTime" } },
        .{ @import("interfaces").PerformanceLongAnimationFrameTiming.implemented.get_presentationTime, .{ "presentationTime", @import("interfaces").PerformanceLongAnimationFrameTiming, "get_presentationTime" } },
    });

    const delegates = .{
        .get_blockingDuration = if (implemented.get_blockingDuration) &get_blockingDuration else null,
        .get_duration = if (implemented.get_duration) &get_duration else null,
        .get_entryType = if (implemented.get_entryType) &get_entryType else null,
        .get_firstUIEventTimestamp = if (implemented.get_firstUIEventTimestamp) &get_firstUIEventTimestamp else null,
        .get_layoutDuration = if (implemented.get_layoutDuration) &get_layoutDuration else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_paintTime = if (implemented.get_paintTime) &get_paintTime else null,
        .get_presentationTime = if (implemented.get_presentationTime) &get_presentationTime else null,
        .get_renderStart = if (implemented.get_renderStart) &get_renderStart else null,
        .get_scripts = if (implemented.get_scripts) &get_scripts else null,
        .get_startTime = if (implemented.get_startTime) &get_startTime else null,
        .get_styleAndLayoutStart = if (implemented.get_styleAndLayoutStart) &get_styleAndLayoutStart else null,
        .get_styleDuration = if (implemented.get_styleDuration) &get_styleDuration else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PerformanceLongAnimationFrameTiming has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PerformanceLongAnimationFrameTimingImpl, "init") and @hasDecl(PerformanceLongAnimationFrameTimingImpl, "initOwn")) @compileError("PerformanceLongAnimationFrameTimingImpl defines both init and initOwn");
        if (comptime @hasDecl(PerformanceLongAnimationFrameTimingImpl, "init")) return PerformanceLongAnimationFrameTimingImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(PerformanceLongAnimationFrameTimingImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try PerformanceLongAnimationFrameTimingImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PerformanceLongAnimationFrameTimingImpl, "init")) return false;
        if (comptime @hasDecl(PerformanceLongAnimationFrameTimingImpl, "construction_args")) {
            inline for (PerformanceLongAnimationFrameTimingImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PerformanceLongAnimationFrameTimingImpl, "deinit") and @hasDecl(PerformanceLongAnimationFrameTimingImpl, "deinitOwn")) @compileError("PerformanceLongAnimationFrameTimingImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(PerformanceLongAnimationFrameTimingImpl, "deinit")) return PerformanceLongAnimationFrameTimingImpl.deinit(instance);
        if (comptime @hasDecl(PerformanceLongAnimationFrameTimingImpl, "deinitOwn")) PerformanceLongAnimationFrameTimingImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PerformanceLongAnimationFrameTiming")) {
            if (comptime @hasDecl(impls.PerformanceLongAnimationFrameTiming, "installHooks")) impls.PerformanceLongAnimationFrameTiming.installHooks();
        }
    }

    pub fn get_startTime(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_startTime) @compileError("PerformanceLongAnimationFrameTimingImpl declares no get_startTime: PerformanceLongAnimationFrameTiming.startTime is not implemented");
        return try PerformanceLongAnimationFrameTimingImpl.get_startTime(instance);
    }

    pub fn get_duration(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_duration) @compileError("PerformanceLongAnimationFrameTimingImpl declares no get_duration: PerformanceLongAnimationFrameTiming.duration is not implemented");
        return try PerformanceLongAnimationFrameTimingImpl.get_duration(instance);
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("PerformanceLongAnimationFrameTimingImpl declares no get_name: PerformanceLongAnimationFrameTiming.name is not implemented");
        return try PerformanceLongAnimationFrameTimingImpl.get_name(instance);
    }

    pub fn get_entryType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_entryType) @compileError("PerformanceLongAnimationFrameTimingImpl declares no get_entryType: PerformanceLongAnimationFrameTiming.entryType is not implemented");
        return try PerformanceLongAnimationFrameTimingImpl.get_entryType(instance);
    }

    pub fn get_renderStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_renderStart) @compileError("PerformanceLongAnimationFrameTimingImpl declares no get_renderStart: PerformanceLongAnimationFrameTiming.renderStart is not implemented");
        return try PerformanceLongAnimationFrameTimingImpl.get_renderStart(instance);
    }

    pub fn get_styleAndLayoutStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_styleAndLayoutStart) @compileError("PerformanceLongAnimationFrameTimingImpl declares no get_styleAndLayoutStart: PerformanceLongAnimationFrameTiming.styleAndLayoutStart is not implemented");
        return try PerformanceLongAnimationFrameTimingImpl.get_styleAndLayoutStart(instance);
    }

    pub fn get_styleDuration(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_styleDuration) @compileError("PerformanceLongAnimationFrameTimingImpl declares no get_styleDuration: PerformanceLongAnimationFrameTiming.styleDuration is not implemented");
        return try PerformanceLongAnimationFrameTimingImpl.get_styleDuration(instance);
    }

    pub fn get_layoutDuration(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_layoutDuration) @compileError("PerformanceLongAnimationFrameTimingImpl declares no get_layoutDuration: PerformanceLongAnimationFrameTiming.layoutDuration is not implemented");
        return try PerformanceLongAnimationFrameTimingImpl.get_layoutDuration(instance);
    }

    pub fn get_blockingDuration(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_blockingDuration) @compileError("PerformanceLongAnimationFrameTimingImpl declares no get_blockingDuration: PerformanceLongAnimationFrameTiming.blockingDuration is not implemented");
        return try PerformanceLongAnimationFrameTimingImpl.get_blockingDuration(instance);
    }

    pub fn get_firstUIEventTimestamp(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_firstUIEventTimestamp) @compileError("PerformanceLongAnimationFrameTimingImpl declares no get_firstUIEventTimestamp: PerformanceLongAnimationFrameTiming.firstUIEventTimestamp is not implemented");
        return try PerformanceLongAnimationFrameTimingImpl.get_firstUIEventTimestamp(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_scripts(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_scripts) @compileError("PerformanceLongAnimationFrameTimingImpl declares no get_scripts: PerformanceLongAnimationFrameTiming.scripts is not implemented");
        return try PerformanceLongAnimationFrameTimingImpl.get_scripts(instance);
    }

    /// Extended attributes: [Exposed=Window]
    pub const get_paintTime = mixins.PaintTimingMixin.get_paintTime;

    /// Extended attributes: [Exposed=Window]
    pub const get_presentationTime = mixins.PaintTimingMixin.get_presentationTime;

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_startTime = @hasDecl(PerformanceLongAnimationFrameTimingImpl, "get_startTime"),
        .get_duration = @hasDecl(PerformanceLongAnimationFrameTimingImpl, "get_duration"),
        .get_name = @hasDecl(PerformanceLongAnimationFrameTimingImpl, "get_name"),
        .get_entryType = @hasDecl(PerformanceLongAnimationFrameTimingImpl, "get_entryType"),
        .get_renderStart = @hasDecl(PerformanceLongAnimationFrameTimingImpl, "get_renderStart"),
        .get_styleAndLayoutStart = @hasDecl(PerformanceLongAnimationFrameTimingImpl, "get_styleAndLayoutStart"),
        .get_styleDuration = @hasDecl(PerformanceLongAnimationFrameTimingImpl, "get_styleDuration"),
        .get_layoutDuration = @hasDecl(PerformanceLongAnimationFrameTimingImpl, "get_layoutDuration"),
        .get_blockingDuration = @hasDecl(PerformanceLongAnimationFrameTimingImpl, "get_blockingDuration"),
        .get_firstUIEventTimestamp = @hasDecl(PerformanceLongAnimationFrameTimingImpl, "get_firstUIEventTimestamp"),
        .get_scripts = @hasDecl(PerformanceLongAnimationFrameTimingImpl, "get_scripts"),
        .get_paintTime = mixins.PaintTimingMixin.implemented.get_paintTime,
        .get_presentationTime = mixins.PaintTimingMixin.implemented.get_presentationTime,
        .call_toJSON = true,
    };
};
