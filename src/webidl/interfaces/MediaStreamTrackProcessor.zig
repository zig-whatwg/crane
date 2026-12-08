//! Generated from: mediacapture-transform.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MediaStreamTrackProcessorImpl = @import("impls").MediaStreamTrackProcessor;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const MediaStreamTrackProcessorInit = @import("dictionaries").MediaStreamTrackProcessorInit;
const ReadableStream = @import("interfaces").ReadableStream;

pub const MediaStreamTrackProcessor = struct {
    pub const Meta = struct {
        pub const name = "MediaStreamTrackProcessor";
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
        pub const properties = webidl.exposure.attributes("MediaStreamTrackProcessor", implemented, .{
            .{ "readable", "get_readable", null },
            .{ "discardedFrames", "get_discardedFrames", null },
            .{ "totalFrames", "get_totalFrames", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("MediaStreamTrackProcessor", implemented, .{
            .{ "readable", "get_readable", null },
            .{ "discardedFrames", "get_discardedFrames", null },
            .{ "totalFrames", "get_totalFrames", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MediaStreamTrackProcessor", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*MediaStreamTrackProcessorImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_discardedFrames = if (implemented.get_discardedFrames) &get_discardedFrames else null,
        .get_readable = if (implemented.get_readable) &get_readable else null,
        .get_totalFrames = if (implemented.get_totalFrames) &get_totalFrames else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MediaStreamTrackProcessor has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MediaStreamTrackProcessorImpl, "init") and @hasDecl(MediaStreamTrackProcessorImpl, "initOwn")) @compileError("MediaStreamTrackProcessorImpl defines both init and initOwn");
        if (comptime @hasDecl(MediaStreamTrackProcessorImpl, "init")) return MediaStreamTrackProcessorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(MediaStreamTrackProcessorImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try MediaStreamTrackProcessorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MediaStreamTrackProcessorImpl, "init")) return false;
        if (comptime @hasDecl(MediaStreamTrackProcessorImpl, "construction_args")) {
            inline for (MediaStreamTrackProcessorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MediaStreamTrackProcessorImpl, "deinit") and @hasDecl(MediaStreamTrackProcessorImpl, "deinitOwn")) @compileError("MediaStreamTrackProcessorImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MediaStreamTrackProcessorImpl, "deinit")) return MediaStreamTrackProcessorImpl.deinit(instance);
        if (comptime @hasDecl(MediaStreamTrackProcessorImpl, "deinitOwn")) MediaStreamTrackProcessorImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MediaStreamTrackProcessor")) {
            if (comptime @hasDecl(impls.MediaStreamTrackProcessor, "installHooks")) impls.MediaStreamTrackProcessor.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: MediaStreamTrackProcessorInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("MediaStreamTrackProcessorImpl declares no call_constructor: MediaStreamTrackProcessor's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(MediaStreamTrackProcessorImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try MediaStreamTrackProcessorImpl.call_constructor(instance, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try MediaStreamTrackProcessorImpl.call_constructor(ctx, init_data);
        }
    }

    pub fn get_readable(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_readable) @compileError("MediaStreamTrackProcessorImpl declares no get_readable: MediaStreamTrackProcessor.readable is not implemented");
        return try MediaStreamTrackProcessorImpl.get_readable(instance);
    }

    pub fn get_discardedFrames(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_discardedFrames) @compileError("MediaStreamTrackProcessorImpl declares no get_discardedFrames: MediaStreamTrackProcessor.discardedFrames is not implemented");
        return try MediaStreamTrackProcessorImpl.get_discardedFrames(instance);
    }

    pub fn get_totalFrames(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_totalFrames) @compileError("MediaStreamTrackProcessorImpl declares no get_totalFrames: MediaStreamTrackProcessor.totalFrames is not implemented");
        return try MediaStreamTrackProcessorImpl.get_totalFrames(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_readable = false, // MediaStreamTrackProcessorImpl.get_readable is a NotImplemented stub
        .get_discardedFrames = false, // MediaStreamTrackProcessorImpl.get_discardedFrames is a NotImplemented stub
        .get_totalFrames = false, // MediaStreamTrackProcessorImpl.get_totalFrames is a NotImplemented stub
        .call_constructor = @hasDecl(MediaStreamTrackProcessorImpl, "call_constructor"),
    };
};
