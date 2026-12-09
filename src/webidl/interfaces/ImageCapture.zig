//! Generated from: image-capture.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ImageCaptureImpl = @import("impls").ImageCapture;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PhotoSettings = @import("dictionaries").PhotoSettings;
const MediaStreamTrack = @import("interfaces").MediaStreamTrack;
const PhotoCapabilities = @import("dictionaries").PhotoCapabilities;
const Blob = @import("interfaces").Blob;
const ImageBitmap = @import("interfaces").ImageBitmap;

pub const ImageCapture = struct {
    pub const Meta = struct {
        pub const name = "ImageCapture";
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
        pub const properties = webidl.exposure.attributes("ImageCapture", implemented, .{
            .{ "track", "get_track", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "takePhoto", "call_takePhoto", 0 },
            .{ "getPhotoCapabilities", "call_getPhotoCapabilities", 0 },
            .{ "getPhotoSettings", "call_getPhotoSettings", 0 },
            .{ "grabFrame", "call_grabFrame", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "takePhoto",
            "getPhotoCapabilities",
            "getPhotoSettings",
            "grabFrame",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ImageCapture", implemented, .{
            .{ "track", "get_track", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ImageCapture", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ImageCaptureImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_track = if (implemented.get_track) &get_track else null,

        .call_getPhotoCapabilities = if (implemented.call_getPhotoCapabilities) &call_getPhotoCapabilities else null,
        .call_getPhotoSettings = if (implemented.call_getPhotoSettings) &call_getPhotoSettings else null,
        .call_grabFrame = if (implemented.call_grabFrame) &call_grabFrame else null,
        .call_takePhoto = if (implemented.call_takePhoto) &call_takePhoto else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ImageCapture has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ImageCaptureImpl, "init") and @hasDecl(ImageCaptureImpl, "initOwn")) @compileError("ImageCaptureImpl defines both init and initOwn");
        if (comptime @hasDecl(ImageCaptureImpl, "init")) return ImageCaptureImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(ImageCaptureImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try ImageCaptureImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ImageCaptureImpl, "init")) return false;
        if (comptime @hasDecl(ImageCaptureImpl, "construction_args")) {
            inline for (ImageCaptureImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ImageCaptureImpl, "deinit") and @hasDecl(ImageCaptureImpl, "deinitOwn")) @compileError("ImageCaptureImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ImageCaptureImpl, "deinit")) return ImageCaptureImpl.deinit(instance);
        if (comptime @hasDecl(ImageCaptureImpl, "deinitOwn")) ImageCaptureImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ImageCapture")) {
            if (comptime @hasDecl(impls.ImageCapture, "installHooks")) impls.ImageCapture.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, videoTrack: *runtime.Instance) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("ImageCaptureImpl declares no call_constructor: ImageCapture's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(ImageCaptureImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try ImageCaptureImpl.call_constructor(instance, videoTrack);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try ImageCaptureImpl.call_constructor(ctx, videoTrack);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "MediaStreamTrack" },
    };

    pub fn get_track(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_track) @compileError("ImageCaptureImpl declares no get_track: ImageCapture.track is not implemented");
        return try ImageCaptureImpl.get_track(instance);
    }

    pub fn call_takePhoto(instance: *runtime.Instance, photoSettings: webidl.Opt(PhotoSettings)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_takePhoto) @compileError("ImageCaptureImpl declares no call_takePhoto: ImageCapture.takePhoto is not implemented");

        return try ImageCaptureImpl.call_takePhoto(instance, photoSettings);
    }

    pub fn call_getPhotoCapabilities(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getPhotoCapabilities) @compileError("ImageCaptureImpl declares no call_getPhotoCapabilities: ImageCapture.getPhotoCapabilities is not implemented");
        return try ImageCaptureImpl.call_getPhotoCapabilities(instance);
    }

    pub fn call_getPhotoSettings(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getPhotoSettings) @compileError("ImageCaptureImpl declares no call_getPhotoSettings: ImageCapture.getPhotoSettings is not implemented");
        return try ImageCaptureImpl.call_getPhotoSettings(instance);
    }

    pub fn call_grabFrame(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_grabFrame) @compileError("ImageCaptureImpl declares no call_grabFrame: ImageCapture.grabFrame is not implemented");
        return try ImageCaptureImpl.call_grabFrame(instance);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_takePhoto",
        "call_getPhotoCapabilities",
        "call_getPhotoSettings",
        "call_grabFrame",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_track = false, // ImageCaptureImpl.get_track is a NotImplemented stub
        .call_takePhoto = false, // ImageCaptureImpl.call_takePhoto is a NotImplemented stub
        .call_getPhotoCapabilities = false, // ImageCaptureImpl.call_getPhotoCapabilities is a NotImplemented stub
        .call_getPhotoSettings = false, // ImageCaptureImpl.call_getPhotoSettings is a NotImplemented stub
        .call_grabFrame = false, // ImageCaptureImpl.call_grabFrame is a NotImplemented stub
        .call_constructor = @hasDecl(ImageCaptureImpl, "call_constructor"),
    };
};
