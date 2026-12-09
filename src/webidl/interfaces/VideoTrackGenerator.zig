//! Generated from: mediacapture-transform.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const VideoTrackGeneratorImpl = @import("impls").VideoTrackGenerator;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const MediaStreamTrack = @import("interfaces").MediaStreamTrack;
const WritableStream = @import("interfaces").WritableStream;

pub const VideoTrackGenerator = struct {
    pub const Meta = struct {
        pub const name = "VideoTrackGenerator";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "DedicatedWorker" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .DedicatedWorker = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("VideoTrackGenerator", implemented, .{
            .{ "writable", "get_writable", null },
            .{ "muted", "get_muted", "set_muted" },
            .{ "track", "get_track", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("VideoTrackGenerator", implemented, .{
            .{ "writable", "get_writable", null },
            .{ "muted", "get_muted", "set_muted" },
            .{ "track", "get_track", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("VideoTrackGenerator", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*VideoTrackGeneratorImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_muted = if (implemented.get_muted) &get_muted else null,
        .get_track = if (implemented.get_track) &get_track else null,
        .get_writable = if (implemented.get_writable) &get_writable else null,

        .set_muted = if (implemented.set_muted) &set_muted else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("VideoTrackGenerator has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(VideoTrackGeneratorImpl, "init") and @hasDecl(VideoTrackGeneratorImpl, "initOwn")) @compileError("VideoTrackGeneratorImpl defines both init and initOwn");
        if (comptime @hasDecl(VideoTrackGeneratorImpl, "init")) return VideoTrackGeneratorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(VideoTrackGeneratorImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try VideoTrackGeneratorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(VideoTrackGeneratorImpl, "init")) return false;
        if (comptime @hasDecl(VideoTrackGeneratorImpl, "construction_args")) {
            inline for (VideoTrackGeneratorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(VideoTrackGeneratorImpl, "deinit") and @hasDecl(VideoTrackGeneratorImpl, "deinitOwn")) @compileError("VideoTrackGeneratorImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(VideoTrackGeneratorImpl, "deinit")) return VideoTrackGeneratorImpl.deinit(instance);
        if (comptime @hasDecl(VideoTrackGeneratorImpl, "deinitOwn")) VideoTrackGeneratorImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "VideoTrackGenerator")) {
            if (comptime @hasDecl(impls.VideoTrackGenerator, "installHooks")) impls.VideoTrackGenerator.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("VideoTrackGeneratorImpl declares no call_constructor: VideoTrackGenerator's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(VideoTrackGeneratorImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try VideoTrackGeneratorImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try VideoTrackGeneratorImpl.call_constructor(ctx);
        }
    }

    pub fn get_writable(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_writable) @compileError("VideoTrackGeneratorImpl declares no get_writable: VideoTrackGenerator.writable is not implemented");
        return try VideoTrackGeneratorImpl.get_writable(instance);
    }

    pub fn get_muted(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_muted) @compileError("VideoTrackGeneratorImpl declares no get_muted: VideoTrackGenerator.muted is not implemented");
        return try VideoTrackGeneratorImpl.get_muted(instance);
    }

    pub fn set_muted(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_muted) @compileError("VideoTrackGeneratorImpl declares no set_muted: VideoTrackGenerator.muted is not implemented");
        try VideoTrackGeneratorImpl.set_muted(instance, value);
    }

    pub fn get_track(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_track) @compileError("VideoTrackGeneratorImpl declares no get_track: VideoTrackGenerator.track is not implemented");
        return try VideoTrackGeneratorImpl.get_track(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_writable = false, // VideoTrackGeneratorImpl.get_writable is a NotImplemented stub
        .get_muted = false, // VideoTrackGeneratorImpl.get_muted is a NotImplemented stub
        .set_muted = false, // VideoTrackGeneratorImpl.set_muted is a NotImplemented stub
        .get_track = false, // VideoTrackGeneratorImpl.get_track is a NotImplemented stub
        .call_constructor = @hasDecl(VideoTrackGeneratorImpl, "call_constructor"),
    };
};
