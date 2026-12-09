//! Generated from: webcodecs.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const VideoColorSpaceImpl = @import("impls").VideoColorSpace;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const VideoTransferCharacteristics = @import("enums").VideoTransferCharacteristics;
const VideoColorSpaceInit = @import("dictionaries").VideoColorSpaceInit;
const VideoMatrixCoefficients = @import("enums").VideoMatrixCoefficients;
const VideoColorPrimaries = @import("enums").VideoColorPrimaries;

pub const VideoColorSpace = struct {
    pub const Meta = struct {
        pub const name = "VideoColorSpace";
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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("VideoColorSpace", implemented, .{
            .{ "primaries", "get_primaries", null },
            .{ "transfer", "get_transfer", null },
            .{ "matrix", "get_matrix", null },
            .{ "fullRange", "get_fullRange", null },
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
        pub const eager_properties = webidl.exposure.attributes("VideoColorSpace", implemented, .{
            .{ "primaries", "get_primaries", null },
            .{ "transfer", "get_transfer", null },
            .{ "matrix", "get_matrix", null },
            .{ "fullRange", "get_fullRange", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("VideoColorSpace", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*VideoColorSpaceImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").VideoColorSpace.implemented.get_primaries, .{ "primaries", @import("interfaces").VideoColorSpace, "get_primaries" } },
        .{ @import("interfaces").VideoColorSpace.implemented.get_transfer, .{ "transfer", @import("interfaces").VideoColorSpace, "get_transfer" } },
        .{ @import("interfaces").VideoColorSpace.implemented.get_matrix, .{ "matrix", @import("interfaces").VideoColorSpace, "get_matrix" } },
        .{ @import("interfaces").VideoColorSpace.implemented.get_fullRange, .{ "fullRange", @import("interfaces").VideoColorSpace, "get_fullRange" } },
    });

    const delegates = .{
        .get_fullRange = if (implemented.get_fullRange) &get_fullRange else null,
        .get_matrix = if (implemented.get_matrix) &get_matrix else null,
        .get_primaries = if (implemented.get_primaries) &get_primaries else null,
        .get_transfer = if (implemented.get_transfer) &get_transfer else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("VideoColorSpace has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(VideoColorSpaceImpl, "init") and @hasDecl(VideoColorSpaceImpl, "initOwn")) @compileError("VideoColorSpaceImpl defines both init and initOwn");
        if (comptime @hasDecl(VideoColorSpaceImpl, "init")) return VideoColorSpaceImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(VideoColorSpaceImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try VideoColorSpaceImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(VideoColorSpaceImpl, "init")) return false;
        if (comptime @hasDecl(VideoColorSpaceImpl, "construction_args")) {
            inline for (VideoColorSpaceImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(VideoColorSpaceImpl, "deinit") and @hasDecl(VideoColorSpaceImpl, "deinitOwn")) @compileError("VideoColorSpaceImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(VideoColorSpaceImpl, "deinit")) return VideoColorSpaceImpl.deinit(instance);
        if (comptime @hasDecl(VideoColorSpaceImpl, "deinitOwn")) VideoColorSpaceImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "VideoColorSpace")) {
            if (comptime @hasDecl(impls.VideoColorSpace, "installHooks")) impls.VideoColorSpace.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: webidl.Opt(VideoColorSpaceInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("VideoColorSpaceImpl declares no call_constructor: VideoColorSpace's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(VideoColorSpaceImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try VideoColorSpaceImpl.call_constructor(instance, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try VideoColorSpaceImpl.call_constructor(ctx, init_data);
        }
    }

    pub fn get_primaries(instance: *runtime.Instance) anyerror!?VideoColorPrimaries {
        if (comptime !implemented.get_primaries) @compileError("VideoColorSpaceImpl declares no get_primaries: VideoColorSpace.primaries is not implemented");
        return try VideoColorSpaceImpl.get_primaries(instance);
    }

    pub fn get_transfer(instance: *runtime.Instance) anyerror!?VideoTransferCharacteristics {
        if (comptime !implemented.get_transfer) @compileError("VideoColorSpaceImpl declares no get_transfer: VideoColorSpace.transfer is not implemented");
        return try VideoColorSpaceImpl.get_transfer(instance);
    }

    pub fn get_matrix(instance: *runtime.Instance) anyerror!?VideoMatrixCoefficients {
        if (comptime !implemented.get_matrix) @compileError("VideoColorSpaceImpl declares no get_matrix: VideoColorSpace.matrix is not implemented");
        return try VideoColorSpaceImpl.get_matrix(instance);
    }

    pub fn get_fullRange(instance: *runtime.Instance) anyerror!?bool {
        if (comptime !implemented.get_fullRange) @compileError("VideoColorSpaceImpl declares no get_fullRange: VideoColorSpace.fullRange is not implemented");
        return try VideoColorSpaceImpl.get_fullRange(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_primaries = @hasDecl(VideoColorSpaceImpl, "get_primaries"),
        .get_transfer = @hasDecl(VideoColorSpaceImpl, "get_transfer"),
        .get_matrix = @hasDecl(VideoColorSpaceImpl, "get_matrix"),
        .get_fullRange = @hasDecl(VideoColorSpaceImpl, "get_fullRange"),
        .call_toJSON = true,
        .call_constructor = @hasDecl(VideoColorSpaceImpl, "call_constructor"),
    };
};
