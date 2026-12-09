//! Generated from: webgpu.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUTextureImpl = @import("impls").GPUTexture;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GPUObjectBase = @import("mixins").GPUObjectBase;
const GPUTextureView = @import("interfaces").GPUTextureView;
const GPUTextureDimension = @import("enums").GPUTextureDimension;
const GPUSize32Out = @import("typedefs").GPUSize32Out;
const GPUFlagsConstant = @import("typedefs").GPUFlagsConstant;
const GPUTextureFormat = @import("enums").GPUTextureFormat;
const GPUTextureViewDimensionOrUndefined = @import("typedefs").GPUTextureViewDimensionOrUndefined;
const USVString = @import("typedefs").USVString;
const GPUTextureViewDescriptor = @import("dictionaries").GPUTextureViewDescriptor;
const GPUIntegerCoordinateOut = @import("typedefs").GPUIntegerCoordinateOut;

pub const GPUTexture = struct {
    pub const Meta = struct {
        pub const name = "GPUTexture";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            GPUObjectBase,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("GPUTexture", implemented, .{
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "depthOrArrayLayers", "get_depthOrArrayLayers", null },
            .{ "mipLevelCount", "get_mipLevelCount", null },
            .{ "sampleCount", "get_sampleCount", null },
            .{ "dimension", "get_dimension", null },
            .{ "format", "get_format", null },
            .{ "usage", "get_usage", null },
            .{ "textureBindingViewDimension", "get_textureBindingViewDimension", null },
            .{ "label", "get_label", "set_label" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "createView", "call_createView", 0 },
            .{ "destroy", "call_destroy", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "createView",
            "destroy",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GPUTexture", implemented, .{
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "depthOrArrayLayers", "get_depthOrArrayLayers", null },
            .{ "mipLevelCount", "get_mipLevelCount", null },
            .{ "sampleCount", "get_sampleCount", null },
            .{ "dimension", "get_dimension", null },
            .{ "format", "get_format", null },
            .{ "usage", "get_usage", null },
            .{ "textureBindingViewDimension", "get_textureBindingViewDimension", null },
            .{ "label", "get_label", "set_label" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GPUTexture", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GPUTextureImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_depthOrArrayLayers = if (implemented.get_depthOrArrayLayers) &get_depthOrArrayLayers else null,
        .get_dimension = if (implemented.get_dimension) &get_dimension else null,
        .get_format = if (implemented.get_format) &get_format else null,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_label = if (implemented.get_label) &get_label else null,
        .get_mipLevelCount = if (implemented.get_mipLevelCount) &get_mipLevelCount else null,
        .get_sampleCount = if (implemented.get_sampleCount) &get_sampleCount else null,
        .get_textureBindingViewDimension = if (implemented.get_textureBindingViewDimension) &get_textureBindingViewDimension else null,
        .get_usage = if (implemented.get_usage) &get_usage else null,
        .get_width = if (implemented.get_width) &get_width else null,

        .set_label = if (implemented.set_label) &set_label else null,

        .call_createView = if (implemented.call_createView) &call_createView else null,
        .call_destroy = if (implemented.call_destroy) &call_destroy else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("GPUTexture has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(GPUTextureImpl, "init") and @hasDecl(GPUTextureImpl, "initOwn")) @compileError("GPUTextureImpl defines both init and initOwn");
        if (comptime @hasDecl(GPUTextureImpl, "init")) return GPUTextureImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(GPUTextureImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try GPUTextureImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(GPUTextureImpl, "init")) return false;
        if (comptime @hasDecl(GPUTextureImpl, "construction_args")) {
            inline for (GPUTextureImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(GPUTextureImpl, "deinit") and @hasDecl(GPUTextureImpl, "deinitOwn")) @compileError("GPUTextureImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(GPUTextureImpl, "deinit")) return GPUTextureImpl.deinit(instance);
        if (comptime @hasDecl(GPUTextureImpl, "deinitOwn")) GPUTextureImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GPUTexture")) {
            if (comptime @hasDecl(impls.GPUTexture, "installHooks")) impls.GPUTexture.installHooks();
        }
    }

    pub fn get_width(instance: *runtime.Instance) anyerror!GPUIntegerCoordinateOut {
        if (comptime !implemented.get_width) @compileError("GPUTextureImpl declares no get_width: GPUTexture.width is not implemented");
        return try GPUTextureImpl.get_width(instance);
    }

    pub fn get_height(instance: *runtime.Instance) anyerror!GPUIntegerCoordinateOut {
        if (comptime !implemented.get_height) @compileError("GPUTextureImpl declares no get_height: GPUTexture.height is not implemented");
        return try GPUTextureImpl.get_height(instance);
    }

    pub fn get_depthOrArrayLayers(instance: *runtime.Instance) anyerror!GPUIntegerCoordinateOut {
        if (comptime !implemented.get_depthOrArrayLayers) @compileError("GPUTextureImpl declares no get_depthOrArrayLayers: GPUTexture.depthOrArrayLayers is not implemented");
        return try GPUTextureImpl.get_depthOrArrayLayers(instance);
    }

    pub fn get_mipLevelCount(instance: *runtime.Instance) anyerror!GPUIntegerCoordinateOut {
        if (comptime !implemented.get_mipLevelCount) @compileError("GPUTextureImpl declares no get_mipLevelCount: GPUTexture.mipLevelCount is not implemented");
        return try GPUTextureImpl.get_mipLevelCount(instance);
    }

    pub fn get_sampleCount(instance: *runtime.Instance) anyerror!GPUSize32Out {
        if (comptime !implemented.get_sampleCount) @compileError("GPUTextureImpl declares no get_sampleCount: GPUTexture.sampleCount is not implemented");
        return try GPUTextureImpl.get_sampleCount(instance);
    }

    pub fn get_dimension(instance: *runtime.Instance) anyerror!GPUTextureDimension {
        if (comptime !implemented.get_dimension) @compileError("GPUTextureImpl declares no get_dimension: GPUTexture.dimension is not implemented");
        return try GPUTextureImpl.get_dimension(instance);
    }

    pub fn get_format(instance: *runtime.Instance) anyerror!GPUTextureFormat {
        if (comptime !implemented.get_format) @compileError("GPUTextureImpl declares no get_format: GPUTexture.format is not implemented");
        return try GPUTextureImpl.get_format(instance);
    }

    pub fn get_usage(instance: *runtime.Instance) anyerror!GPUFlagsConstant {
        if (comptime !implemented.get_usage) @compileError("GPUTextureImpl declares no get_usage: GPUTexture.usage is not implemented");
        return try GPUTextureImpl.get_usage(instance);
    }

    pub fn get_textureBindingViewDimension(instance: *runtime.Instance) anyerror!GPUTextureViewDimensionOrUndefined {
        if (comptime !implemented.get_textureBindingViewDimension) @compileError("GPUTextureImpl declares no get_textureBindingViewDimension: GPUTexture.textureBindingViewDimension is not implemented");
        return try GPUTextureImpl.get_textureBindingViewDimension(instance);
    }

    pub const get_label = mixins.GPUObjectBase.get_label;
    pub const set_label = mixins.GPUObjectBase.set_label;

    pub fn call_createView(instance: *runtime.Instance, descriptor: webidl.Opt(GPUTextureViewDescriptor)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createView) @compileError("GPUTextureImpl declares no call_createView: GPUTexture.createView is not implemented");

        return try GPUTextureImpl.call_createView(instance, descriptor);
    }

    pub fn call_destroy(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_destroy) @compileError("GPUTextureImpl declares no call_destroy: GPUTexture.destroy is not implemented");
        return try GPUTextureImpl.call_destroy(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_width = false, // GPUTextureImpl.get_width is a NotImplemented stub
        .get_height = false, // GPUTextureImpl.get_height is a NotImplemented stub
        .get_depthOrArrayLayers = false, // GPUTextureImpl.get_depthOrArrayLayers is a NotImplemented stub
        .get_mipLevelCount = false, // GPUTextureImpl.get_mipLevelCount is a NotImplemented stub
        .get_sampleCount = false, // GPUTextureImpl.get_sampleCount is a NotImplemented stub
        .get_dimension = false, // GPUTextureImpl.get_dimension is a NotImplemented stub
        .get_format = false, // GPUTextureImpl.get_format is a NotImplemented stub
        .get_usage = false, // GPUTextureImpl.get_usage is a NotImplemented stub
        .get_textureBindingViewDimension = false, // GPUTextureImpl.get_textureBindingViewDimension is a NotImplemented stub
        .get_label = mixins.GPUObjectBase.implemented.get_label,
        .set_label = mixins.GPUObjectBase.implemented.set_label,
        .call_createView = false, // GPUTextureImpl.call_createView is a NotImplemented stub
        .call_destroy = false, // GPUTextureImpl.call_destroy is a NotImplemented stub
    };
};
