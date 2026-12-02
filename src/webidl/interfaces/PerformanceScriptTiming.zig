//! Generated from: long-animation-frames.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PerformanceScriptTimingImpl = @import("impls").PerformanceScriptTiming;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PerformanceEntry = @import("interfaces").PerformanceEntry;
const Window = @import("interfaces").Window;
const ScriptWindowAttribution = @import("enums").ScriptWindowAttribution;
const ScriptInvokerType = @import("enums").ScriptInvokerType;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const DOMString = @import("typedefs").DOMString;

pub const PerformanceScriptTiming = struct {
    pub const Meta = struct {
        pub const name = "PerformanceScriptTiming";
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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties
        pub const properties = .{
            .{ "startTime", "get_startTime", null },
            .{ "duration", "get_duration", null },
            .{ "name", "get_name", null },
            .{ "entryType", "get_entryType", null },
            .{ "invokerType", "get_invokerType", null },
            .{ "invoker", "get_invoker", null },
            .{ "executionStart", "get_executionStart", null },
            .{ "sourceURL", "get_sourceURL", null },
            .{ "sourceFunctionName", "get_sourceFunctionName", null },
            .{ "sourceCharPosition", "get_sourceCharPosition", null },
            .{ "sourceLine", "get_sourceLine", null },
            .{ "sourceColumn", "get_sourceColumn", null },
            .{ "pauseDuration", "get_pauseDuration", null },
            .{ "forcedStyleAndLayoutDuration", "get_forcedStyleAndLayoutDuration", null },
            .{ "forcedStyleDuration", "get_forcedStyleDuration", null },
            .{ "forcedLayoutDuration", "get_forcedLayoutDuration", null },
            .{ "window", "get_window", null },
            .{ "windowAttribution", "get_windowAttribution", null },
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
            .{ "startTime", "get_startTime", null },
            .{ "duration", "get_duration", null },
            .{ "name", "get_name", null },
            .{ "entryType", "get_entryType", null },
            .{ "invokerType", "get_invokerType", null },
            .{ "invoker", "get_invoker", null },
            .{ "executionStart", "get_executionStart", null },
            .{ "sourceURL", "get_sourceURL", null },
            .{ "sourceFunctionName", "get_sourceFunctionName", null },
            .{ "sourceCharPosition", "get_sourceCharPosition", null },
            .{ "sourceLine", "get_sourceLine", null },
            .{ "sourceColumn", "get_sourceColumn", null },
            .{ "pauseDuration", "get_pauseDuration", null },
            .{ "forcedStyleAndLayoutDuration", "get_forcedStyleAndLayoutDuration", null },
            .{ "forcedStyleDuration", "get_forcedStyleDuration", null },
            .{ "forcedLayoutDuration", "get_forcedLayoutDuration", null },
            .{ "window", "get_window", null },
            .{ "windowAttribution", "get_windowAttribution", null },
        };

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = .{};

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PerformanceScriptTimingImpl.InternalState = null,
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
        .{ "startTime", @import("interfaces").PerformanceScriptTiming, "get_startTime" },
        .{ "duration", @import("interfaces").PerformanceScriptTiming, "get_duration" },
        .{ "name", @import("interfaces").PerformanceScriptTiming, "get_name" },
        .{ "entryType", @import("interfaces").PerformanceScriptTiming, "get_entryType" },
        .{ "invokerType", @import("interfaces").PerformanceScriptTiming, "get_invokerType" },
        .{ "invoker", @import("interfaces").PerformanceScriptTiming, "get_invoker" },
        .{ "executionStart", @import("interfaces").PerformanceScriptTiming, "get_executionStart" },
        .{ "sourceURL", @import("interfaces").PerformanceScriptTiming, "get_sourceURL" },
        .{ "sourceFunctionName", @import("interfaces").PerformanceScriptTiming, "get_sourceFunctionName" },
        .{ "sourceCharPosition", @import("interfaces").PerformanceScriptTiming, "get_sourceCharPosition" },
        .{ "sourceLine", @import("interfaces").PerformanceScriptTiming, "get_sourceLine" },
        .{ "sourceColumn", @import("interfaces").PerformanceScriptTiming, "get_sourceColumn" },
        .{ "pauseDuration", @import("interfaces").PerformanceScriptTiming, "get_pauseDuration" },
        .{ "forcedStyleAndLayoutDuration", @import("interfaces").PerformanceScriptTiming, "get_forcedStyleAndLayoutDuration" },
        .{ "forcedStyleDuration", @import("interfaces").PerformanceScriptTiming, "get_forcedStyleDuration" },
        .{ "forcedLayoutDuration", @import("interfaces").PerformanceScriptTiming, "get_forcedLayoutDuration" },
        .{ "windowAttribution", @import("interfaces").PerformanceScriptTiming, "get_windowAttribution" },
    };

    const delegates = .{
        .get_duration = &get_duration,
        .get_entryType = &get_entryType,
        .get_executionStart = &get_executionStart,
        .get_forcedLayoutDuration = &get_forcedLayoutDuration,
        .get_forcedStyleAndLayoutDuration = &get_forcedStyleAndLayoutDuration,
        .get_forcedStyleDuration = &get_forcedStyleDuration,
        .get_invoker = &get_invoker,
        .get_invokerType = &get_invokerType,
        .get_name = &get_name,
        .get_pauseDuration = &get_pauseDuration,
        .get_sourceCharPosition = &get_sourceCharPosition,
        .get_sourceColumn = &get_sourceColumn,
        .get_sourceFunctionName = &get_sourceFunctionName,
        .get_sourceLine = &get_sourceLine,
        .get_sourceURL = &get_sourceURL,
        .get_startTime = &get_startTime,
        .get_window = &get_window,
        .get_windowAttribution = &get_windowAttribution,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PerformanceScriptTiming has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PerformanceScriptTimingImpl, "init") and @hasDecl(PerformanceScriptTimingImpl, "initOwn")) @compileError("PerformanceScriptTimingImpl defines both init and initOwn");
        if (comptime @hasDecl(PerformanceScriptTimingImpl, "init")) return PerformanceScriptTimingImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(PerformanceScriptTimingImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try PerformanceScriptTimingImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PerformanceScriptTimingImpl, "init")) return false;
        if (comptime @hasDecl(PerformanceScriptTimingImpl, "construction_args")) {
            inline for (PerformanceScriptTimingImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PerformanceScriptTimingImpl, "deinit") and @hasDecl(PerformanceScriptTimingImpl, "deinitOwn")) @compileError("PerformanceScriptTimingImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PerformanceScriptTimingImpl, "deinit")) return PerformanceScriptTimingImpl.deinit(instance);
        if (comptime @hasDecl(PerformanceScriptTimingImpl, "deinitOwn")) PerformanceScriptTimingImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PerformanceScriptTiming")) {
            if (comptime @hasDecl(impls.PerformanceScriptTiming, "installHooks")) impls.PerformanceScriptTiming.installHooks();
        }
    }

    pub fn get_startTime(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceScriptTimingImpl.get_startTime(instance);
    }

    pub fn get_duration(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceScriptTimingImpl.get_duration(instance);
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try PerformanceScriptTimingImpl.get_name(instance);
    }

    pub fn get_entryType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try PerformanceScriptTimingImpl.get_entryType(instance);
    }

    pub fn get_invokerType(instance: *runtime.Instance) anyerror!ScriptInvokerType {
        return try PerformanceScriptTimingImpl.get_invokerType(instance);
    }

    pub fn get_invoker(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try PerformanceScriptTimingImpl.get_invoker(instance);
    }

    pub fn get_executionStart(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceScriptTimingImpl.get_executionStart(instance);
    }

    pub fn get_sourceURL(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try PerformanceScriptTimingImpl.get_sourceURL(instance);
    }

    pub fn get_sourceFunctionName(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try PerformanceScriptTimingImpl.get_sourceFunctionName(instance);
    }

    pub fn get_sourceCharPosition(instance: *runtime.Instance) anyerror!i64 {
        return try PerformanceScriptTimingImpl.get_sourceCharPosition(instance);
    }

    pub fn get_sourceLine(instance: *runtime.Instance) anyerror!i64 {
        return try PerformanceScriptTimingImpl.get_sourceLine(instance);
    }

    pub fn get_sourceColumn(instance: *runtime.Instance) anyerror!i64 {
        return try PerformanceScriptTimingImpl.get_sourceColumn(instance);
    }

    pub fn get_pauseDuration(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceScriptTimingImpl.get_pauseDuration(instance);
    }

    pub fn get_forcedStyleAndLayoutDuration(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceScriptTimingImpl.get_forcedStyleAndLayoutDuration(instance);
    }

    pub fn get_forcedStyleDuration(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceScriptTimingImpl.get_forcedStyleDuration(instance);
    }

    pub fn get_forcedLayoutDuration(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        return try PerformanceScriptTimingImpl.get_forcedLayoutDuration(instance);
    }

    pub fn get_window(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        return try PerformanceScriptTimingImpl.get_window(instance);
    }

    pub fn get_windowAttribution(instance: *runtime.Instance) anyerror!ScriptWindowAttribution {
        return try PerformanceScriptTimingImpl.get_windowAttribution(instance);
    }
};
