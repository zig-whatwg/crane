//! Generated from: webaudio.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AudioPlaybackStatsImpl = @import("impls").AudioPlaybackStats;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

pub const AudioPlaybackStats = struct {
    pub const Meta = struct {
        pub const name = "AudioPlaybackStats";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("AudioPlaybackStats", implemented, .{
            .{ "underrunDuration", "get_underrunDuration", null },
            .{ "underrunEvents", "get_underrunEvents", null },
            .{ "totalDuration", "get_totalDuration", null },
            .{ "averageLatency", "get_averageLatency", null },
            .{ "minimumLatency", "get_minimumLatency", null },
            .{ "maximumLatency", "get_maximumLatency", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "resetLatency", "call_resetLatency", 0 },
            .{ "toJSON", "call_toJSON", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "resetLatency",
            "toJSON",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("AudioPlaybackStats", implemented, .{
            .{ "underrunDuration", "get_underrunDuration", null },
            .{ "underrunEvents", "get_underrunEvents", null },
            .{ "totalDuration", "get_totalDuration", null },
            .{ "averageLatency", "get_averageLatency", null },
            .{ "minimumLatency", "get_minimumLatency", null },
            .{ "maximumLatency", "get_maximumLatency", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("AudioPlaybackStats", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*AudioPlaybackStatsImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").AudioPlaybackStats.implemented.get_underrunDuration, .{ "underrunDuration", @import("interfaces").AudioPlaybackStats, "get_underrunDuration" } },
        .{ @import("interfaces").AudioPlaybackStats.implemented.get_underrunEvents, .{ "underrunEvents", @import("interfaces").AudioPlaybackStats, "get_underrunEvents" } },
        .{ @import("interfaces").AudioPlaybackStats.implemented.get_totalDuration, .{ "totalDuration", @import("interfaces").AudioPlaybackStats, "get_totalDuration" } },
        .{ @import("interfaces").AudioPlaybackStats.implemented.get_averageLatency, .{ "averageLatency", @import("interfaces").AudioPlaybackStats, "get_averageLatency" } },
        .{ @import("interfaces").AudioPlaybackStats.implemented.get_minimumLatency, .{ "minimumLatency", @import("interfaces").AudioPlaybackStats, "get_minimumLatency" } },
        .{ @import("interfaces").AudioPlaybackStats.implemented.get_maximumLatency, .{ "maximumLatency", @import("interfaces").AudioPlaybackStats, "get_maximumLatency" } },
    });

    const delegates = .{
        .get_averageLatency = if (implemented.get_averageLatency) &get_averageLatency else null,
        .get_maximumLatency = if (implemented.get_maximumLatency) &get_maximumLatency else null,
        .get_minimumLatency = if (implemented.get_minimumLatency) &get_minimumLatency else null,
        .get_totalDuration = if (implemented.get_totalDuration) &get_totalDuration else null,
        .get_underrunDuration = if (implemented.get_underrunDuration) &get_underrunDuration else null,
        .get_underrunEvents = if (implemented.get_underrunEvents) &get_underrunEvents else null,

        .call_resetLatency = if (implemented.call_resetLatency) &call_resetLatency else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("AudioPlaybackStats has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(AudioPlaybackStatsImpl, "init") and @hasDecl(AudioPlaybackStatsImpl, "initOwn")) @compileError("AudioPlaybackStatsImpl defines both init and initOwn");
        if (comptime @hasDecl(AudioPlaybackStatsImpl, "init")) return AudioPlaybackStatsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(AudioPlaybackStatsImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try AudioPlaybackStatsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(AudioPlaybackStatsImpl, "init")) return false;
        if (comptime @hasDecl(AudioPlaybackStatsImpl, "construction_args")) {
            inline for (AudioPlaybackStatsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(AudioPlaybackStatsImpl, "deinit") and @hasDecl(AudioPlaybackStatsImpl, "deinitOwn")) @compileError("AudioPlaybackStatsImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(AudioPlaybackStatsImpl, "deinit")) return AudioPlaybackStatsImpl.deinit(instance);
        if (comptime @hasDecl(AudioPlaybackStatsImpl, "deinitOwn")) AudioPlaybackStatsImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "AudioPlaybackStats")) {
            if (comptime @hasDecl(impls.AudioPlaybackStats, "installHooks")) impls.AudioPlaybackStats.installHooks();
        }
    }

    pub fn get_underrunDuration(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_underrunDuration) @compileError("AudioPlaybackStatsImpl declares no get_underrunDuration: AudioPlaybackStats.underrunDuration is not implemented");
        return try AudioPlaybackStatsImpl.get_underrunDuration(instance);
    }

    pub fn get_underrunEvents(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_underrunEvents) @compileError("AudioPlaybackStatsImpl declares no get_underrunEvents: AudioPlaybackStats.underrunEvents is not implemented");
        return try AudioPlaybackStatsImpl.get_underrunEvents(instance);
    }

    pub fn get_totalDuration(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_totalDuration) @compileError("AudioPlaybackStatsImpl declares no get_totalDuration: AudioPlaybackStats.totalDuration is not implemented");
        return try AudioPlaybackStatsImpl.get_totalDuration(instance);
    }

    pub fn get_averageLatency(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_averageLatency) @compileError("AudioPlaybackStatsImpl declares no get_averageLatency: AudioPlaybackStats.averageLatency is not implemented");
        return try AudioPlaybackStatsImpl.get_averageLatency(instance);
    }

    pub fn get_minimumLatency(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_minimumLatency) @compileError("AudioPlaybackStatsImpl declares no get_minimumLatency: AudioPlaybackStats.minimumLatency is not implemented");
        return try AudioPlaybackStatsImpl.get_minimumLatency(instance);
    }

    pub fn get_maximumLatency(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_maximumLatency) @compileError("AudioPlaybackStatsImpl declares no get_maximumLatency: AudioPlaybackStats.maximumLatency is not implemented");
        return try AudioPlaybackStatsImpl.get_maximumLatency(instance);
    }

    pub fn call_resetLatency(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_resetLatency) @compileError("AudioPlaybackStatsImpl declares no call_resetLatency: AudioPlaybackStats.resetLatency is not implemented");
        return try AudioPlaybackStatsImpl.call_resetLatency(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_underrunDuration = false, // AudioPlaybackStatsImpl.get_underrunDuration is a NotImplemented stub
        .get_underrunEvents = false, // AudioPlaybackStatsImpl.get_underrunEvents is a NotImplemented stub
        .get_totalDuration = false, // AudioPlaybackStatsImpl.get_totalDuration is a NotImplemented stub
        .get_averageLatency = false, // AudioPlaybackStatsImpl.get_averageLatency is a NotImplemented stub
        .get_minimumLatency = false, // AudioPlaybackStatsImpl.get_minimumLatency is a NotImplemented stub
        .get_maximumLatency = false, // AudioPlaybackStatsImpl.get_maximumLatency is a NotImplemented stub
        .call_toJSON = true,
        .call_resetLatency = false, // AudioPlaybackStatsImpl.call_resetLatency is a NotImplemented stub
    };
};
