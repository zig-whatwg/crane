//! Generated from: webcodecs.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ImageDecoderImpl = @import("impls").ImageDecoder;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ImageDecodeOptions = @import("dictionaries").ImageDecodeOptions;
const ImageDecoderInit = @import("dictionaries").ImageDecoderInit;
const ImageTrackList = @import("interfaces").ImageTrackList;
const ImageDecodeResult = @import("dictionaries").ImageDecodeResult;
const DOMString = @import("typedefs").DOMString;

pub const ImageDecoder = struct {
    pub const Meta = struct {
        pub const name = "ImageDecoder";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "DedicatedWorker" } } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .DedicatedWorker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ImageDecoder", implemented, .{
            .{ "type", "get_type", null },
            .{ "complete", "get_complete", null },
            .{ "completed", "get_completed", null },
            .{ "tracks", "get_tracks", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "decode", "call_decode", 0 },
            .{ "reset", "call_reset", 0 },
            .{ "close", "call_close", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "isTypeSupported", "call_static_isTypeSupported", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "decode",
            "reset",
            "close",
            "isTypeSupported",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ImageDecoder", implemented, .{
            .{ "type", "get_type", null },
            .{ "complete", "get_complete", null },
            .{ "completed", "get_completed", null },
            .{ "tracks", "get_tracks", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ImageDecoder", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ImageDecoderImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_complete = if (implemented.get_complete) &get_complete else null,
        .get_completed = if (implemented.get_completed) &get_completed else null,
        .get_tracks = if (implemented.get_tracks) &get_tracks else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .call_close = if (implemented.call_close) &call_close else null,
        .call_decode = if (implemented.call_decode) &call_decode else null,
        .call_reset = if (implemented.call_reset) &call_reset else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ImageDecoder has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ImageDecoderImpl, "init") and @hasDecl(ImageDecoderImpl, "initOwn")) @compileError("ImageDecoderImpl defines both init and initOwn");
        if (comptime @hasDecl(ImageDecoderImpl, "init")) return ImageDecoderImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(ImageDecoderImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try ImageDecoderImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ImageDecoderImpl, "init")) return false;
        if (comptime @hasDecl(ImageDecoderImpl, "construction_args")) {
            inline for (ImageDecoderImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ImageDecoderImpl, "deinit") and @hasDecl(ImageDecoderImpl, "deinitOwn")) @compileError("ImageDecoderImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ImageDecoderImpl, "deinit")) return ImageDecoderImpl.deinit(instance);
        if (comptime @hasDecl(ImageDecoderImpl, "deinitOwn")) ImageDecoderImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ImageDecoder")) {
            if (comptime @hasDecl(impls.ImageDecoder, "installHooks")) impls.ImageDecoder.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: ImageDecoderInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("ImageDecoderImpl declares no call_constructor: ImageDecoder's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(ImageDecoderImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try ImageDecoderImpl.call_constructor(instance, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try ImageDecoderImpl.call_constructor(ctx, init_data);
        }
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_type) @compileError("ImageDecoderImpl declares no get_type: ImageDecoder.type is not implemented");
        return try ImageDecoderImpl.get_type(instance);
    }

    pub fn get_complete(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_complete) @compileError("ImageDecoderImpl declares no get_complete: ImageDecoder.complete is not implemented");
        return try ImageDecoderImpl.get_complete(instance);
    }

    pub fn get_completed(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_completed) @compileError("ImageDecoderImpl declares no get_completed: ImageDecoder.completed is not implemented");
        return try ImageDecoderImpl.get_completed(instance);
    }

    pub fn get_tracks(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_tracks) @compileError("ImageDecoderImpl declares no get_tracks: ImageDecoder.tracks is not implemented");
        return try ImageDecoderImpl.get_tracks(instance);
    }

    pub fn call_reset(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_reset) @compileError("ImageDecoderImpl declares no call_reset: ImageDecoder.reset is not implemented");
        return try ImageDecoderImpl.call_reset(instance);
    }

    pub fn call_decode(instance: *runtime.Instance, options: webidl.Opt(ImageDecodeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_decode) @compileError("ImageDecoderImpl declares no call_decode: ImageDecoder.decode is not implemented");

        return try ImageDecoderImpl.call_decode(instance, options);
    }

    pub fn call_static_isTypeSupported(instance: *runtime.Instance, @"type": runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_isTypeSupported) @compileError("ImageDecoderImpl declares no call_static_isTypeSupported: ImageDecoder.isTypeSupported is not implemented");

        return try ImageDecoderImpl.call_static_isTypeSupported(instance, @"type");
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_close) @compileError("ImageDecoderImpl declares no call_close: ImageDecoder.close is not implemented");
        return try ImageDecoderImpl.call_close(instance);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    /// So does a promise-typed attribute's getter.
    pub const promise_returning = .{
        "get_completed",
        "call_decode",
        "call_static_isTypeSupported",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_type = false, // ImageDecoderImpl.get_type is a NotImplemented stub
        .get_complete = false, // ImageDecoderImpl.get_complete is a NotImplemented stub
        .get_completed = false, // ImageDecoderImpl.get_completed is a NotImplemented stub
        .get_tracks = false, // ImageDecoderImpl.get_tracks is a NotImplemented stub
        .call_reset = false, // ImageDecoderImpl.call_reset is a NotImplemented stub
        .call_decode = false, // ImageDecoderImpl.call_decode is a NotImplemented stub
        .call_static_isTypeSupported = false, // ImageDecoderImpl.call_static_isTypeSupported is a NotImplemented stub
        .call_close = false, // ImageDecoderImpl.call_close is a NotImplemented stub
        .call_constructor = @hasDecl(ImageDecoderImpl, "call_constructor"),
    };
};
