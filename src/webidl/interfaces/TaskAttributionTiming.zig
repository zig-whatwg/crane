//! Generated from: longtasks.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const TaskAttributionTimingImpl = @import("impls").TaskAttributionTiming;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PerformanceEntry = @import("interfaces").PerformanceEntry;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const DOMString = @import("typedefs").DOMString;

pub const TaskAttributionTiming = struct {
    pub const Meta = struct {
        pub const name = "TaskAttributionTiming";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = PerformanceEntry.State;
        pub const ParentInterface = PerformanceEntry;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("TaskAttributionTiming", implemented, .{
            .{ "startTime", "get_startTime", null },
            .{ "duration", "get_duration", null },
            .{ "name", "get_name", null },
            .{ "entryType", "get_entryType", null },
            .{ "containerType", "get_containerType", null },
            .{ "containerSrc", "get_containerSrc", null },
            .{ "containerId", "get_containerId", null },
            .{ "containerName", "get_containerName", null },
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
        pub const eager_properties = webidl.exposure.attributes("TaskAttributionTiming", implemented, .{
            .{ "startTime", "get_startTime", null },
            .{ "duration", "get_duration", null },
            .{ "name", "get_name", null },
            .{ "entryType", "get_entryType", null },
            .{ "containerType", "get_containerType", null },
            .{ "containerSrc", "get_containerSrc", null },
            .{ "containerId", "get_containerId", null },
            .{ "containerName", "get_containerName", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("TaskAttributionTiming", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*TaskAttributionTimingImpl.InternalState = null,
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
        .{ @import("interfaces").TaskAttributionTiming.implemented.get_startTime, .{ "startTime", @import("interfaces").TaskAttributionTiming, "get_startTime" } },
        .{ @import("interfaces").TaskAttributionTiming.implemented.get_duration, .{ "duration", @import("interfaces").TaskAttributionTiming, "get_duration" } },
        .{ @import("interfaces").TaskAttributionTiming.implemented.get_name, .{ "name", @import("interfaces").TaskAttributionTiming, "get_name" } },
        .{ @import("interfaces").TaskAttributionTiming.implemented.get_entryType, .{ "entryType", @import("interfaces").TaskAttributionTiming, "get_entryType" } },
        .{ @import("interfaces").TaskAttributionTiming.implemented.get_containerType, .{ "containerType", @import("interfaces").TaskAttributionTiming, "get_containerType" } },
        .{ @import("interfaces").TaskAttributionTiming.implemented.get_containerSrc, .{ "containerSrc", @import("interfaces").TaskAttributionTiming, "get_containerSrc" } },
        .{ @import("interfaces").TaskAttributionTiming.implemented.get_containerId, .{ "containerId", @import("interfaces").TaskAttributionTiming, "get_containerId" } },
        .{ @import("interfaces").TaskAttributionTiming.implemented.get_containerName, .{ "containerName", @import("interfaces").TaskAttributionTiming, "get_containerName" } },
    });

    const delegates = .{
        .get_containerId = if (implemented.get_containerId) &get_containerId else null,
        .get_containerName = if (implemented.get_containerName) &get_containerName else null,
        .get_containerSrc = if (implemented.get_containerSrc) &get_containerSrc else null,
        .get_containerType = if (implemented.get_containerType) &get_containerType else null,
        .get_duration = if (implemented.get_duration) &get_duration else null,
        .get_entryType = if (implemented.get_entryType) &get_entryType else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_startTime = if (implemented.get_startTime) &get_startTime else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("TaskAttributionTiming has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(TaskAttributionTimingImpl, "init") and @hasDecl(TaskAttributionTimingImpl, "initOwn")) @compileError("TaskAttributionTimingImpl defines both init and initOwn");
        if (comptime @hasDecl(TaskAttributionTimingImpl, "init")) return TaskAttributionTimingImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(TaskAttributionTimingImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try TaskAttributionTimingImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(TaskAttributionTimingImpl, "init")) return false;
        if (comptime @hasDecl(TaskAttributionTimingImpl, "construction_args")) {
            inline for (TaskAttributionTimingImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(TaskAttributionTimingImpl, "deinit") and @hasDecl(TaskAttributionTimingImpl, "deinitOwn")) @compileError("TaskAttributionTimingImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(TaskAttributionTimingImpl, "deinit")) return TaskAttributionTimingImpl.deinit(instance);
        if (comptime @hasDecl(TaskAttributionTimingImpl, "deinitOwn")) TaskAttributionTimingImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "TaskAttributionTiming")) {
            if (comptime @hasDecl(impls.TaskAttributionTiming, "installHooks")) impls.TaskAttributionTiming.installHooks();
        }
    }

    pub fn get_startTime(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_startTime) @compileError("TaskAttributionTimingImpl declares no get_startTime: TaskAttributionTiming.startTime is not implemented");
        return try TaskAttributionTimingImpl.get_startTime(instance);
    }

    pub fn get_duration(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_duration) @compileError("TaskAttributionTimingImpl declares no get_duration: TaskAttributionTiming.duration is not implemented");
        return try TaskAttributionTimingImpl.get_duration(instance);
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("TaskAttributionTimingImpl declares no get_name: TaskAttributionTiming.name is not implemented");
        return try TaskAttributionTimingImpl.get_name(instance);
    }

    pub fn get_entryType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_entryType) @compileError("TaskAttributionTimingImpl declares no get_entryType: TaskAttributionTiming.entryType is not implemented");
        return try TaskAttributionTimingImpl.get_entryType(instance);
    }

    pub fn get_containerType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_containerType) @compileError("TaskAttributionTimingImpl declares no get_containerType: TaskAttributionTiming.containerType is not implemented");
        return try TaskAttributionTimingImpl.get_containerType(instance);
    }

    pub fn get_containerSrc(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_containerSrc) @compileError("TaskAttributionTimingImpl declares no get_containerSrc: TaskAttributionTiming.containerSrc is not implemented");
        return try TaskAttributionTimingImpl.get_containerSrc(instance);
    }

    pub fn get_containerId(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_containerId) @compileError("TaskAttributionTimingImpl declares no get_containerId: TaskAttributionTiming.containerId is not implemented");
        return try TaskAttributionTimingImpl.get_containerId(instance);
    }

    pub fn get_containerName(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_containerName) @compileError("TaskAttributionTimingImpl declares no get_containerName: TaskAttributionTiming.containerName is not implemented");
        return try TaskAttributionTimingImpl.get_containerName(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_startTime = false, // TaskAttributionTimingImpl.get_startTime is a NotImplemented stub
        .get_duration = false, // TaskAttributionTimingImpl.get_duration is a NotImplemented stub
        .get_name = false, // TaskAttributionTimingImpl.get_name is a NotImplemented stub
        .get_entryType = false, // TaskAttributionTimingImpl.get_entryType is a NotImplemented stub
        .get_containerType = false, // TaskAttributionTimingImpl.get_containerType is a NotImplemented stub
        .get_containerSrc = false, // TaskAttributionTimingImpl.get_containerSrc is a NotImplemented stub
        .get_containerId = false, // TaskAttributionTimingImpl.get_containerId is a NotImplemented stub
        .get_containerName = false, // TaskAttributionTimingImpl.get_containerName is a NotImplemented stub
        .call_toJSON = true,
    };
};
