//! Generated from: mediacapture-extensions.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MediaStreamTrackAudioStatsImpl = @import("impls").MediaStreamTrackAudioStats;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;

pub const MediaStreamTrackAudioStats = struct {
    pub const Meta = struct {
        pub const name = "MediaStreamTrackAudioStats";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "DedicatedWorker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .DedicatedWorker = true,
        };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"DedicatedWorker"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("MediaStreamTrackAudioStats", implemented, .{
            .{ "latency", "get_latency", null },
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
        pub const eager_properties = webidl.exposure.attributes("MediaStreamTrackAudioStats", implemented, .{
            .{ "latency", "get_latency", null },
            .{ "averageLatency", "get_averageLatency", null },
            .{ "minimumLatency", "get_minimumLatency", null },
            .{ "maximumLatency", "get_maximumLatency", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MediaStreamTrackAudioStats", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*MediaStreamTrackAudioStatsImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").MediaStreamTrackAudioStats.implemented.get_latency, .{ "latency", @import("interfaces").MediaStreamTrackAudioStats, "get_latency" } },
        .{ @import("interfaces").MediaStreamTrackAudioStats.implemented.get_averageLatency, .{ "averageLatency", @import("interfaces").MediaStreamTrackAudioStats, "get_averageLatency" } },
        .{ @import("interfaces").MediaStreamTrackAudioStats.implemented.get_minimumLatency, .{ "minimumLatency", @import("interfaces").MediaStreamTrackAudioStats, "get_minimumLatency" } },
        .{ @import("interfaces").MediaStreamTrackAudioStats.implemented.get_maximumLatency, .{ "maximumLatency", @import("interfaces").MediaStreamTrackAudioStats, "get_maximumLatency" } },
    });

    const delegates = .{
        .get_averageLatency = if (implemented.get_averageLatency) &get_averageLatency else null,
        .get_latency = if (implemented.get_latency) &get_latency else null,
        .get_maximumLatency = if (implemented.get_maximumLatency) &get_maximumLatency else null,
        .get_minimumLatency = if (implemented.get_minimumLatency) &get_minimumLatency else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MediaStreamTrackAudioStats has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MediaStreamTrackAudioStatsImpl, "init") and @hasDecl(MediaStreamTrackAudioStatsImpl, "initOwn")) @compileError("MediaStreamTrackAudioStatsImpl defines both init and initOwn");
        if (comptime @hasDecl(MediaStreamTrackAudioStatsImpl, "init")) return MediaStreamTrackAudioStatsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(MediaStreamTrackAudioStatsImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try MediaStreamTrackAudioStatsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MediaStreamTrackAudioStatsImpl, "init")) return false;
        if (comptime @hasDecl(MediaStreamTrackAudioStatsImpl, "construction_args")) {
            inline for (MediaStreamTrackAudioStatsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MediaStreamTrackAudioStatsImpl, "deinit") and @hasDecl(MediaStreamTrackAudioStatsImpl, "deinitOwn")) @compileError("MediaStreamTrackAudioStatsImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MediaStreamTrackAudioStatsImpl, "deinit")) return MediaStreamTrackAudioStatsImpl.deinit(instance);
        if (comptime @hasDecl(MediaStreamTrackAudioStatsImpl, "deinitOwn")) MediaStreamTrackAudioStatsImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MediaStreamTrackAudioStats")) {
            if (comptime @hasDecl(impls.MediaStreamTrackAudioStats, "installHooks")) impls.MediaStreamTrackAudioStats.installHooks();
        }
    }

    pub fn get_latency(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_latency) @compileError("MediaStreamTrackAudioStatsImpl declares no get_latency: MediaStreamTrackAudioStats.latency is not implemented");
        return try MediaStreamTrackAudioStatsImpl.get_latency(instance);
    }

    pub fn get_averageLatency(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_averageLatency) @compileError("MediaStreamTrackAudioStatsImpl declares no get_averageLatency: MediaStreamTrackAudioStats.averageLatency is not implemented");
        return try MediaStreamTrackAudioStatsImpl.get_averageLatency(instance);
    }

    pub fn get_minimumLatency(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_minimumLatency) @compileError("MediaStreamTrackAudioStatsImpl declares no get_minimumLatency: MediaStreamTrackAudioStats.minimumLatency is not implemented");
        return try MediaStreamTrackAudioStatsImpl.get_minimumLatency(instance);
    }

    pub fn get_maximumLatency(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_maximumLatency) @compileError("MediaStreamTrackAudioStatsImpl declares no get_maximumLatency: MediaStreamTrackAudioStats.maximumLatency is not implemented");
        return try MediaStreamTrackAudioStatsImpl.get_maximumLatency(instance);
    }

    pub fn call_resetLatency(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_resetLatency) @compileError("MediaStreamTrackAudioStatsImpl declares no call_resetLatency: MediaStreamTrackAudioStats.resetLatency is not implemented");
        return try MediaStreamTrackAudioStatsImpl.call_resetLatency(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_latency = false, // MediaStreamTrackAudioStatsImpl.get_latency is a NotImplemented stub
        .get_averageLatency = false, // MediaStreamTrackAudioStatsImpl.get_averageLatency is a NotImplemented stub
        .get_minimumLatency = false, // MediaStreamTrackAudioStatsImpl.get_minimumLatency is a NotImplemented stub
        .get_maximumLatency = false, // MediaStreamTrackAudioStatsImpl.get_maximumLatency is a NotImplemented stub
        .call_toJSON = true,
        .call_resetLatency = false, // MediaStreamTrackAudioStatsImpl.call_resetLatency is a NotImplemented stub
    };
};
