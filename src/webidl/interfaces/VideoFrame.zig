//! Generated from: webcodecs.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const VideoFrameImpl = @import("impls").VideoFrame;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AllowSharedBufferSource = @import("typedefs").AllowSharedBufferSource;
const VideoFrameMetadata = @import("dictionaries").VideoFrameMetadata;
const VideoFrameInit = @import("dictionaries").VideoFrameInit;
const VideoFrameCopyToOptions = @import("dictionaries").VideoFrameCopyToOptions;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const VideoColorSpace = @import("interfaces").VideoColorSpace;
const CanvasImageSource = @import("typedefs").CanvasImageSource;
const VideoFrameBufferInit = @import("dictionaries").VideoFrameBufferInit;
const VideoPixelFormat = @import("enums").VideoPixelFormat;

pub const VideoFrame = struct {
    pub const Meta = struct {
        pub const name = "VideoFrame";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "DedicatedWorker" } } },
            .{ .name = "Serializable" },
            .{ .name = "Transferable" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .DedicatedWorker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("VideoFrame", implemented, .{
            .{ "format", "get_format", null },
            .{ "codedWidth", "get_codedWidth", null },
            .{ "codedHeight", "get_codedHeight", null },
            .{ "codedRect", "get_codedRect", null },
            .{ "visibleRect", "get_visibleRect", null },
            .{ "rotation", "get_rotation", null },
            .{ "flip", "get_flip", null },
            .{ "displayWidth", "get_displayWidth", null },
            .{ "displayHeight", "get_displayHeight", null },
            .{ "duration", "get_duration", null },
            .{ "timestamp", "get_timestamp", null },
            .{ "colorSpace", "get_colorSpace", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "metadata", "call_metadata", 0 },
            .{ "allocationSize", "call_allocationSize", 0 },
            .{ "copyTo", "call_copyTo", 1 },
            .{ "clone", "call_clone", 0 },
            .{ "close", "call_close", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "metadata",
            "allocationSize",
            "copyTo",
            "clone",
            "close",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("VideoFrame", implemented, .{
            .{ "format", "get_format", null },
            .{ "codedWidth", "get_codedWidth", null },
            .{ "codedHeight", "get_codedHeight", null },
            .{ "codedRect", "get_codedRect", null },
            .{ "visibleRect", "get_visibleRect", null },
            .{ "rotation", "get_rotation", null },
            .{ "flip", "get_flip", null },
            .{ "displayWidth", "get_displayWidth", null },
            .{ "displayHeight", "get_displayHeight", null },
            .{ "duration", "get_duration", null },
            .{ "timestamp", "get_timestamp", null },
            .{ "colorSpace", "get_colorSpace", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("VideoFrame", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*VideoFrameImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_codedHeight = if (implemented.get_codedHeight) &get_codedHeight else null,
        .get_codedRect = if (implemented.get_codedRect) &get_codedRect else null,
        .get_codedWidth = if (implemented.get_codedWidth) &get_codedWidth else null,
        .get_colorSpace = if (implemented.get_colorSpace) &get_colorSpace else null,
        .get_displayHeight = if (implemented.get_displayHeight) &get_displayHeight else null,
        .get_displayWidth = if (implemented.get_displayWidth) &get_displayWidth else null,
        .get_duration = if (implemented.get_duration) &get_duration else null,
        .get_flip = if (implemented.get_flip) &get_flip else null,
        .get_format = if (implemented.get_format) &get_format else null,
        .get_rotation = if (implemented.get_rotation) &get_rotation else null,
        .get_timestamp = if (implemented.get_timestamp) &get_timestamp else null,
        .get_visibleRect = if (implemented.get_visibleRect) &get_visibleRect else null,

        .call_allocationSize = if (implemented.call_allocationSize) &call_allocationSize else null,
        .call_clone = if (implemented.call_clone) &call_clone else null,
        .call_close = if (implemented.call_close) &call_close else null,
        .call_copyTo = if (implemented.call_copyTo) &call_copyTo else null,
        .call_metadata = if (implemented.call_metadata) &call_metadata else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("VideoFrame has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(VideoFrameImpl, "init") and @hasDecl(VideoFrameImpl, "initOwn")) @compileError("VideoFrameImpl defines both init and initOwn");
        if (comptime @hasDecl(VideoFrameImpl, "init")) return VideoFrameImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(VideoFrameImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try VideoFrameImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(VideoFrameImpl, "init")) return false;
        if (comptime @hasDecl(VideoFrameImpl, "construction_args")) {
            inline for (VideoFrameImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(VideoFrameImpl, "deinit") and @hasDecl(VideoFrameImpl, "deinitOwn")) @compileError("VideoFrameImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(VideoFrameImpl, "deinit")) return VideoFrameImpl.deinit(instance);
        if (comptime @hasDecl(VideoFrameImpl, "deinitOwn")) VideoFrameImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "VideoFrame")) {
            if (comptime @hasDecl(impls.VideoFrame, "installHooks")) impls.VideoFrame.installHooks();
        }
    }

    // HTML 2.7.1 serializable objects: VideoFrame is [Serializable].

    /// VideoFrame's serialization steps, given `value` and `serialized`: its impl's.
    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {
        return @import("impls").VideoFrame.serializationSteps(value, serialized);
    }

    /// VideoFrame's deserialization steps, given `serialized`, `value` and
    /// `target_realm`: its impl's.
    pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {
        return @import("impls").VideoFrame.deserializationSteps(serialized, value, target_realm);
    }

    /// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of
    /// VideoFrame, created in `target_realm`, set up by its deserialization steps.
    /// Unwrapped: the engine wraps it in `target_realm`.
    fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {
        const value = try init(target_realm.allocator, target_realm);
        const generation = runtime.SlabAllocator.generationOf(value);
        errdefer value.releaseIfUnwrapped(generation);
        try deserializationSteps(serialized, value, target_realm);
        return value;
    }

    /// VideoFrame's serialization and deserialization steps, as an engine finds
    /// them by interface identifier; null while its impl defines none.
    pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{
        .serialize = &serializationSteps,
        .deserialize = &deserializeNew,
    } else null;

    const has_serializable_steps = blk: {
        const impls = @import("impls");
        if (!@hasDecl(impls, "VideoFrame")) break :blk false;
        break :blk @hasDecl(impls.VideoFrame, "serializationSteps") and @hasDecl(impls.VideoFrame, "deserializationSteps");
    };

    pub const constructor_required_arguments: usize = 1;

    /// Arguments for constructor (WebIDL overloading)
    pub const ConstructorArgs = union(enum) {
        /// constructor(image, init)
        CanvasImageSource_VideoFrameInit: struct {
            pub const webidl_arguments = true;
            image: CanvasImageSource,
            init: webidl.Opt(VideoFrameInit),
        },
        /// constructor(data, init)
        AllowSharedBufferSource_VideoFrameBufferInit: struct {
            pub const webidl_arguments = true;
            data: AllowSharedBufferSource,
            init: VideoFrameBufferInit,
        },
    };

    /// WebIDL overload set of the constructor: one entry per variant of
    /// ConstructorArgs, in its order, for the overload resolution algorithm
    /// (webidl.overload_resolution) the binding runs to pick the variant.
    pub const constructor_overloads = &[_]webidl.overload_resolution.Overload{
        .{ .function = "CanvasImageSource_VideoFrameInit", .args = &.{ .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "SVGImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").SVGImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other) } }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
        .{ .function = "AllowSharedBufferSource_VideoFrameBufferInit", .args = &.{ .{ .kinds = &.{ .array_buffer, .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view } }, .{ .kinds = &.{.dictionary} } } },
    };

    /// WebIDL constructor (overloaded)
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, args: ConstructorArgs) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("VideoFrameImpl declares no call_constructor: VideoFrame's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(VideoFrameImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try VideoFrameImpl.call_constructor(instance, args);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try VideoFrameImpl.call_constructor(ctx, args);
        }
    }

    pub fn get_format(instance: *runtime.Instance) anyerror!?VideoPixelFormat {
        if (comptime !implemented.get_format) @compileError("VideoFrameImpl declares no get_format: VideoFrame.format is not implemented");
        return try VideoFrameImpl.get_format(instance);
    }

    pub fn get_codedWidth(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_codedWidth) @compileError("VideoFrameImpl declares no get_codedWidth: VideoFrame.codedWidth is not implemented");
        return try VideoFrameImpl.get_codedWidth(instance);
    }

    pub fn get_codedHeight(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_codedHeight) @compileError("VideoFrameImpl declares no get_codedHeight: VideoFrame.codedHeight is not implemented");
        return try VideoFrameImpl.get_codedHeight(instance);
    }

    pub fn get_codedRect(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_codedRect) @compileError("VideoFrameImpl declares no get_codedRect: VideoFrame.codedRect is not implemented");
        return try VideoFrameImpl.get_codedRect(instance);
    }

    pub fn get_visibleRect(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_visibleRect) @compileError("VideoFrameImpl declares no get_visibleRect: VideoFrame.visibleRect is not implemented");
        return try VideoFrameImpl.get_visibleRect(instance);
    }

    pub fn get_rotation(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_rotation) @compileError("VideoFrameImpl declares no get_rotation: VideoFrame.rotation is not implemented");
        return try VideoFrameImpl.get_rotation(instance);
    }

    pub fn get_flip(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_flip) @compileError("VideoFrameImpl declares no get_flip: VideoFrame.flip is not implemented");
        return try VideoFrameImpl.get_flip(instance);
    }

    pub fn get_displayWidth(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_displayWidth) @compileError("VideoFrameImpl declares no get_displayWidth: VideoFrame.displayWidth is not implemented");
        return try VideoFrameImpl.get_displayWidth(instance);
    }

    pub fn get_displayHeight(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_displayHeight) @compileError("VideoFrameImpl declares no get_displayHeight: VideoFrame.displayHeight is not implemented");
        return try VideoFrameImpl.get_displayHeight(instance);
    }

    pub fn get_duration(instance: *runtime.Instance) anyerror!?u64 {
        if (comptime !implemented.get_duration) @compileError("VideoFrameImpl declares no get_duration: VideoFrame.duration is not implemented");
        return try VideoFrameImpl.get_duration(instance);
    }

    pub fn get_timestamp(instance: *runtime.Instance) anyerror!i64 {
        if (comptime !implemented.get_timestamp) @compileError("VideoFrameImpl declares no get_timestamp: VideoFrame.timestamp is not implemented");
        return try VideoFrameImpl.get_timestamp(instance);
    }

    pub fn get_colorSpace(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_colorSpace) @compileError("VideoFrameImpl declares no get_colorSpace: VideoFrame.colorSpace is not implemented");
        return try VideoFrameImpl.get_colorSpace(instance);
    }

    pub fn call_allocationSize(instance: *runtime.Instance, options: webidl.Opt(VideoFrameCopyToOptions)) anyerror!u32 {
        if (comptime !implemented.call_allocationSize) @compileError("VideoFrameImpl declares no call_allocationSize: VideoFrame.allocationSize is not implemented");

        return try VideoFrameImpl.call_allocationSize(instance, options);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_close) @compileError("VideoFrameImpl declares no call_close: VideoFrame.close is not implemented");
        return try VideoFrameImpl.call_close(instance);
    }

    pub fn call_metadata(instance: *runtime.Instance) anyerror!VideoFrameMetadata {
        if (comptime !implemented.call_metadata) @compileError("VideoFrameImpl declares no call_metadata: VideoFrame.metadata is not implemented");
        return try VideoFrameImpl.call_metadata(instance);
    }

    pub fn call_copyTo(instance: *runtime.Instance, destination: AllowSharedBufferSource, options: webidl.Opt(VideoFrameCopyToOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_copyTo) @compileError("VideoFrameImpl declares no call_copyTo: VideoFrame.copyTo is not implemented");

        return try VideoFrameImpl.call_copyTo(instance, destination, options);
    }

    pub fn call_clone(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_clone) @compileError("VideoFrameImpl declares no call_clone: VideoFrame.clone is not implemented");
        return try VideoFrameImpl.call_clone(instance);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_copyTo",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_format = @hasDecl(VideoFrameImpl, "get_format"),
        .get_codedWidth = false, // VideoFrameImpl.get_codedWidth is a NotImplemented stub
        .get_codedHeight = false, // VideoFrameImpl.get_codedHeight is a NotImplemented stub
        .get_codedRect = @hasDecl(VideoFrameImpl, "get_codedRect"),
        .get_visibleRect = @hasDecl(VideoFrameImpl, "get_visibleRect"),
        .get_rotation = false, // VideoFrameImpl.get_rotation is a NotImplemented stub
        .get_flip = false, // VideoFrameImpl.get_flip is a NotImplemented stub
        .get_displayWidth = false, // VideoFrameImpl.get_displayWidth is a NotImplemented stub
        .get_displayHeight = false, // VideoFrameImpl.get_displayHeight is a NotImplemented stub
        .get_duration = @hasDecl(VideoFrameImpl, "get_duration"),
        .get_timestamp = false, // VideoFrameImpl.get_timestamp is a NotImplemented stub
        .get_colorSpace = false, // VideoFrameImpl.get_colorSpace is a NotImplemented stub
        .call_allocationSize = false, // VideoFrameImpl.call_allocationSize is a NotImplemented stub
        .call_close = false, // VideoFrameImpl.call_close is a NotImplemented stub
        .call_metadata = false, // VideoFrameImpl.call_metadata is a NotImplemented stub
        .call_copyTo = false, // VideoFrameImpl.call_copyTo is a NotImplemented stub
        .call_clone = false, // VideoFrameImpl.call_clone is a NotImplemented stub
        .call_constructor = @hasDecl(VideoFrameImpl, "call_constructor"),
    };
};
