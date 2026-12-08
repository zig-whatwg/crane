//! Generated from: webgpu.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUSupportedLimitsImpl = @import("impls").GPUSupportedLimits;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

pub const GPUSupportedLimits = struct {
    pub const Meta = struct {
        pub const name = "GPUSupportedLimits";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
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
        pub const properties = webidl.exposure.attributes("GPUSupportedLimits", implemented, .{
            .{ "maxTextureDimension1D", "get_maxTextureDimension1D", null },
            .{ "maxTextureDimension2D", "get_maxTextureDimension2D", null },
            .{ "maxTextureDimension3D", "get_maxTextureDimension3D", null },
            .{ "maxTextureArrayLayers", "get_maxTextureArrayLayers", null },
            .{ "maxBindGroups", "get_maxBindGroups", null },
            .{ "maxBindGroupsPlusVertexBuffers", "get_maxBindGroupsPlusVertexBuffers", null },
            .{ "maxImmediateSize", "get_maxImmediateSize", null },
            .{ "maxBindingsPerBindGroup", "get_maxBindingsPerBindGroup", null },
            .{ "maxDynamicUniformBuffersPerPipelineLayout", "get_maxDynamicUniformBuffersPerPipelineLayout", null },
            .{ "maxDynamicStorageBuffersPerPipelineLayout", "get_maxDynamicStorageBuffersPerPipelineLayout", null },
            .{ "maxSampledTexturesPerShaderStage", "get_maxSampledTexturesPerShaderStage", null },
            .{ "maxSamplersPerShaderStage", "get_maxSamplersPerShaderStage", null },
            .{ "maxStorageBuffersPerShaderStage", "get_maxStorageBuffersPerShaderStage", null },
            .{ "maxStorageBuffersInVertexStage", "get_maxStorageBuffersInVertexStage", null },
            .{ "maxStorageBuffersInFragmentStage", "get_maxStorageBuffersInFragmentStage", null },
            .{ "maxStorageTexturesPerShaderStage", "get_maxStorageTexturesPerShaderStage", null },
            .{ "maxStorageTexturesInVertexStage", "get_maxStorageTexturesInVertexStage", null },
            .{ "maxStorageTexturesInFragmentStage", "get_maxStorageTexturesInFragmentStage", null },
            .{ "maxUniformBuffersPerShaderStage", "get_maxUniformBuffersPerShaderStage", null },
            .{ "maxUniformBufferBindingSize", "get_maxUniformBufferBindingSize", null },
            .{ "maxStorageBufferBindingSize", "get_maxStorageBufferBindingSize", null },
            .{ "minUniformBufferOffsetAlignment", "get_minUniformBufferOffsetAlignment", null },
            .{ "minStorageBufferOffsetAlignment", "get_minStorageBufferOffsetAlignment", null },
            .{ "maxVertexBuffers", "get_maxVertexBuffers", null },
            .{ "maxBufferSize", "get_maxBufferSize", null },
            .{ "maxVertexAttributes", "get_maxVertexAttributes", null },
            .{ "maxVertexBufferArrayStride", "get_maxVertexBufferArrayStride", null },
            .{ "maxInterStageShaderVariables", "get_maxInterStageShaderVariables", null },
            .{ "maxColorAttachments", "get_maxColorAttachments", null },
            .{ "maxColorAttachmentBytesPerSample", "get_maxColorAttachmentBytesPerSample", null },
            .{ "maxComputeWorkgroupStorageSize", "get_maxComputeWorkgroupStorageSize", null },
            .{ "maxComputeInvocationsPerWorkgroup", "get_maxComputeInvocationsPerWorkgroup", null },
            .{ "maxComputeWorkgroupSizeX", "get_maxComputeWorkgroupSizeX", null },
            .{ "maxComputeWorkgroupSizeY", "get_maxComputeWorkgroupSizeY", null },
            .{ "maxComputeWorkgroupSizeZ", "get_maxComputeWorkgroupSizeZ", null },
            .{ "maxComputeWorkgroupsPerDimension", "get_maxComputeWorkgroupsPerDimension", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GPUSupportedLimits", implemented, .{
            .{ "maxTextureDimension1D", "get_maxTextureDimension1D", null },
            .{ "maxTextureDimension2D", "get_maxTextureDimension2D", null },
            .{ "maxTextureDimension3D", "get_maxTextureDimension3D", null },
            .{ "maxTextureArrayLayers", "get_maxTextureArrayLayers", null },
            .{ "maxBindGroups", "get_maxBindGroups", null },
            .{ "maxBindGroupsPlusVertexBuffers", "get_maxBindGroupsPlusVertexBuffers", null },
            .{ "maxImmediateSize", "get_maxImmediateSize", null },
            .{ "maxBindingsPerBindGroup", "get_maxBindingsPerBindGroup", null },
            .{ "maxDynamicUniformBuffersPerPipelineLayout", "get_maxDynamicUniformBuffersPerPipelineLayout", null },
            .{ "maxDynamicStorageBuffersPerPipelineLayout", "get_maxDynamicStorageBuffersPerPipelineLayout", null },
            .{ "maxSampledTexturesPerShaderStage", "get_maxSampledTexturesPerShaderStage", null },
            .{ "maxSamplersPerShaderStage", "get_maxSamplersPerShaderStage", null },
            .{ "maxStorageBuffersPerShaderStage", "get_maxStorageBuffersPerShaderStage", null },
            .{ "maxStorageBuffersInVertexStage", "get_maxStorageBuffersInVertexStage", null },
            .{ "maxStorageBuffersInFragmentStage", "get_maxStorageBuffersInFragmentStage", null },
            .{ "maxStorageTexturesPerShaderStage", "get_maxStorageTexturesPerShaderStage", null },
            .{ "maxStorageTexturesInVertexStage", "get_maxStorageTexturesInVertexStage", null },
            .{ "maxStorageTexturesInFragmentStage", "get_maxStorageTexturesInFragmentStage", null },
            .{ "maxUniformBuffersPerShaderStage", "get_maxUniformBuffersPerShaderStage", null },
            .{ "maxUniformBufferBindingSize", "get_maxUniformBufferBindingSize", null },
            .{ "maxStorageBufferBindingSize", "get_maxStorageBufferBindingSize", null },
            .{ "minUniformBufferOffsetAlignment", "get_minUniformBufferOffsetAlignment", null },
            .{ "minStorageBufferOffsetAlignment", "get_minStorageBufferOffsetAlignment", null },
            .{ "maxVertexBuffers", "get_maxVertexBuffers", null },
            .{ "maxBufferSize", "get_maxBufferSize", null },
            .{ "maxVertexAttributes", "get_maxVertexAttributes", null },
            .{ "maxVertexBufferArrayStride", "get_maxVertexBufferArrayStride", null },
            .{ "maxInterStageShaderVariables", "get_maxInterStageShaderVariables", null },
            .{ "maxColorAttachments", "get_maxColorAttachments", null },
            .{ "maxColorAttachmentBytesPerSample", "get_maxColorAttachmentBytesPerSample", null },
            .{ "maxComputeWorkgroupStorageSize", "get_maxComputeWorkgroupStorageSize", null },
            .{ "maxComputeInvocationsPerWorkgroup", "get_maxComputeInvocationsPerWorkgroup", null },
            .{ "maxComputeWorkgroupSizeX", "get_maxComputeWorkgroupSizeX", null },
            .{ "maxComputeWorkgroupSizeY", "get_maxComputeWorkgroupSizeY", null },
            .{ "maxComputeWorkgroupSizeZ", "get_maxComputeWorkgroupSizeZ", null },
            .{ "maxComputeWorkgroupsPerDimension", "get_maxComputeWorkgroupsPerDimension", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GPUSupportedLimits", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GPUSupportedLimitsImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_maxBindGroups = if (implemented.get_maxBindGroups) &get_maxBindGroups else null,
        .get_maxBindGroupsPlusVertexBuffers = if (implemented.get_maxBindGroupsPlusVertexBuffers) &get_maxBindGroupsPlusVertexBuffers else null,
        .get_maxBindingsPerBindGroup = if (implemented.get_maxBindingsPerBindGroup) &get_maxBindingsPerBindGroup else null,
        .get_maxBufferSize = if (implemented.get_maxBufferSize) &get_maxBufferSize else null,
        .get_maxColorAttachmentBytesPerSample = if (implemented.get_maxColorAttachmentBytesPerSample) &get_maxColorAttachmentBytesPerSample else null,
        .get_maxColorAttachments = if (implemented.get_maxColorAttachments) &get_maxColorAttachments else null,
        .get_maxComputeInvocationsPerWorkgroup = if (implemented.get_maxComputeInvocationsPerWorkgroup) &get_maxComputeInvocationsPerWorkgroup else null,
        .get_maxComputeWorkgroupSizeX = if (implemented.get_maxComputeWorkgroupSizeX) &get_maxComputeWorkgroupSizeX else null,
        .get_maxComputeWorkgroupSizeY = if (implemented.get_maxComputeWorkgroupSizeY) &get_maxComputeWorkgroupSizeY else null,
        .get_maxComputeWorkgroupSizeZ = if (implemented.get_maxComputeWorkgroupSizeZ) &get_maxComputeWorkgroupSizeZ else null,
        .get_maxComputeWorkgroupStorageSize = if (implemented.get_maxComputeWorkgroupStorageSize) &get_maxComputeWorkgroupStorageSize else null,
        .get_maxComputeWorkgroupsPerDimension = if (implemented.get_maxComputeWorkgroupsPerDimension) &get_maxComputeWorkgroupsPerDimension else null,
        .get_maxDynamicStorageBuffersPerPipelineLayout = if (implemented.get_maxDynamicStorageBuffersPerPipelineLayout) &get_maxDynamicStorageBuffersPerPipelineLayout else null,
        .get_maxDynamicUniformBuffersPerPipelineLayout = if (implemented.get_maxDynamicUniformBuffersPerPipelineLayout) &get_maxDynamicUniformBuffersPerPipelineLayout else null,
        .get_maxImmediateSize = if (implemented.get_maxImmediateSize) &get_maxImmediateSize else null,
        .get_maxInterStageShaderVariables = if (implemented.get_maxInterStageShaderVariables) &get_maxInterStageShaderVariables else null,
        .get_maxSampledTexturesPerShaderStage = if (implemented.get_maxSampledTexturesPerShaderStage) &get_maxSampledTexturesPerShaderStage else null,
        .get_maxSamplersPerShaderStage = if (implemented.get_maxSamplersPerShaderStage) &get_maxSamplersPerShaderStage else null,
        .get_maxStorageBufferBindingSize = if (implemented.get_maxStorageBufferBindingSize) &get_maxStorageBufferBindingSize else null,
        .get_maxStorageBuffersInFragmentStage = if (implemented.get_maxStorageBuffersInFragmentStage) &get_maxStorageBuffersInFragmentStage else null,
        .get_maxStorageBuffersInVertexStage = if (implemented.get_maxStorageBuffersInVertexStage) &get_maxStorageBuffersInVertexStage else null,
        .get_maxStorageBuffersPerShaderStage = if (implemented.get_maxStorageBuffersPerShaderStage) &get_maxStorageBuffersPerShaderStage else null,
        .get_maxStorageTexturesInFragmentStage = if (implemented.get_maxStorageTexturesInFragmentStage) &get_maxStorageTexturesInFragmentStage else null,
        .get_maxStorageTexturesInVertexStage = if (implemented.get_maxStorageTexturesInVertexStage) &get_maxStorageTexturesInVertexStage else null,
        .get_maxStorageTexturesPerShaderStage = if (implemented.get_maxStorageTexturesPerShaderStage) &get_maxStorageTexturesPerShaderStage else null,
        .get_maxTextureArrayLayers = if (implemented.get_maxTextureArrayLayers) &get_maxTextureArrayLayers else null,
        .get_maxTextureDimension1D = if (implemented.get_maxTextureDimension1D) &get_maxTextureDimension1D else null,
        .get_maxTextureDimension2D = if (implemented.get_maxTextureDimension2D) &get_maxTextureDimension2D else null,
        .get_maxTextureDimension3D = if (implemented.get_maxTextureDimension3D) &get_maxTextureDimension3D else null,
        .get_maxUniformBufferBindingSize = if (implemented.get_maxUniformBufferBindingSize) &get_maxUniformBufferBindingSize else null,
        .get_maxUniformBuffersPerShaderStage = if (implemented.get_maxUniformBuffersPerShaderStage) &get_maxUniformBuffersPerShaderStage else null,
        .get_maxVertexAttributes = if (implemented.get_maxVertexAttributes) &get_maxVertexAttributes else null,
        .get_maxVertexBufferArrayStride = if (implemented.get_maxVertexBufferArrayStride) &get_maxVertexBufferArrayStride else null,
        .get_maxVertexBuffers = if (implemented.get_maxVertexBuffers) &get_maxVertexBuffers else null,
        .get_minStorageBufferOffsetAlignment = if (implemented.get_minStorageBufferOffsetAlignment) &get_minStorageBufferOffsetAlignment else null,
        .get_minUniformBufferOffsetAlignment = if (implemented.get_minUniformBufferOffsetAlignment) &get_minUniformBufferOffsetAlignment else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("GPUSupportedLimits has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(GPUSupportedLimitsImpl, "init") and @hasDecl(GPUSupportedLimitsImpl, "initOwn")) @compileError("GPUSupportedLimitsImpl defines both init and initOwn");
        if (comptime @hasDecl(GPUSupportedLimitsImpl, "init")) return GPUSupportedLimitsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(GPUSupportedLimitsImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try GPUSupportedLimitsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(GPUSupportedLimitsImpl, "init")) return false;
        if (comptime @hasDecl(GPUSupportedLimitsImpl, "construction_args")) {
            inline for (GPUSupportedLimitsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(GPUSupportedLimitsImpl, "deinit") and @hasDecl(GPUSupportedLimitsImpl, "deinitOwn")) @compileError("GPUSupportedLimitsImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(GPUSupportedLimitsImpl, "deinit")) return GPUSupportedLimitsImpl.deinit(instance);
        if (comptime @hasDecl(GPUSupportedLimitsImpl, "deinitOwn")) GPUSupportedLimitsImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GPUSupportedLimits")) {
            if (comptime @hasDecl(impls.GPUSupportedLimits, "installHooks")) impls.GPUSupportedLimits.installHooks();
        }
    }

    pub fn get_maxTextureDimension1D(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxTextureDimension1D) @compileError("GPUSupportedLimitsImpl declares no get_maxTextureDimension1D: GPUSupportedLimits.maxTextureDimension1D is not implemented");
        return try GPUSupportedLimitsImpl.get_maxTextureDimension1D(instance);
    }

    pub fn get_maxTextureDimension2D(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxTextureDimension2D) @compileError("GPUSupportedLimitsImpl declares no get_maxTextureDimension2D: GPUSupportedLimits.maxTextureDimension2D is not implemented");
        return try GPUSupportedLimitsImpl.get_maxTextureDimension2D(instance);
    }

    pub fn get_maxTextureDimension3D(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxTextureDimension3D) @compileError("GPUSupportedLimitsImpl declares no get_maxTextureDimension3D: GPUSupportedLimits.maxTextureDimension3D is not implemented");
        return try GPUSupportedLimitsImpl.get_maxTextureDimension3D(instance);
    }

    pub fn get_maxTextureArrayLayers(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxTextureArrayLayers) @compileError("GPUSupportedLimitsImpl declares no get_maxTextureArrayLayers: GPUSupportedLimits.maxTextureArrayLayers is not implemented");
        return try GPUSupportedLimitsImpl.get_maxTextureArrayLayers(instance);
    }

    pub fn get_maxBindGroups(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxBindGroups) @compileError("GPUSupportedLimitsImpl declares no get_maxBindGroups: GPUSupportedLimits.maxBindGroups is not implemented");
        return try GPUSupportedLimitsImpl.get_maxBindGroups(instance);
    }

    pub fn get_maxBindGroupsPlusVertexBuffers(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxBindGroupsPlusVertexBuffers) @compileError("GPUSupportedLimitsImpl declares no get_maxBindGroupsPlusVertexBuffers: GPUSupportedLimits.maxBindGroupsPlusVertexBuffers is not implemented");
        return try GPUSupportedLimitsImpl.get_maxBindGroupsPlusVertexBuffers(instance);
    }

    pub fn get_maxImmediateSize(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxImmediateSize) @compileError("GPUSupportedLimitsImpl declares no get_maxImmediateSize: GPUSupportedLimits.maxImmediateSize is not implemented");
        return try GPUSupportedLimitsImpl.get_maxImmediateSize(instance);
    }

    pub fn get_maxBindingsPerBindGroup(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxBindingsPerBindGroup) @compileError("GPUSupportedLimitsImpl declares no get_maxBindingsPerBindGroup: GPUSupportedLimits.maxBindingsPerBindGroup is not implemented");
        return try GPUSupportedLimitsImpl.get_maxBindingsPerBindGroup(instance);
    }

    pub fn get_maxDynamicUniformBuffersPerPipelineLayout(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxDynamicUniformBuffersPerPipelineLayout) @compileError("GPUSupportedLimitsImpl declares no get_maxDynamicUniformBuffersPerPipelineLayout: GPUSupportedLimits.maxDynamicUniformBuffersPerPipelineLayout is not implemented");
        return try GPUSupportedLimitsImpl.get_maxDynamicUniformBuffersPerPipelineLayout(instance);
    }

    pub fn get_maxDynamicStorageBuffersPerPipelineLayout(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxDynamicStorageBuffersPerPipelineLayout) @compileError("GPUSupportedLimitsImpl declares no get_maxDynamicStorageBuffersPerPipelineLayout: GPUSupportedLimits.maxDynamicStorageBuffersPerPipelineLayout is not implemented");
        return try GPUSupportedLimitsImpl.get_maxDynamicStorageBuffersPerPipelineLayout(instance);
    }

    pub fn get_maxSampledTexturesPerShaderStage(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxSampledTexturesPerShaderStage) @compileError("GPUSupportedLimitsImpl declares no get_maxSampledTexturesPerShaderStage: GPUSupportedLimits.maxSampledTexturesPerShaderStage is not implemented");
        return try GPUSupportedLimitsImpl.get_maxSampledTexturesPerShaderStage(instance);
    }

    pub fn get_maxSamplersPerShaderStage(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxSamplersPerShaderStage) @compileError("GPUSupportedLimitsImpl declares no get_maxSamplersPerShaderStage: GPUSupportedLimits.maxSamplersPerShaderStage is not implemented");
        return try GPUSupportedLimitsImpl.get_maxSamplersPerShaderStage(instance);
    }

    pub fn get_maxStorageBuffersPerShaderStage(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxStorageBuffersPerShaderStage) @compileError("GPUSupportedLimitsImpl declares no get_maxStorageBuffersPerShaderStage: GPUSupportedLimits.maxStorageBuffersPerShaderStage is not implemented");
        return try GPUSupportedLimitsImpl.get_maxStorageBuffersPerShaderStage(instance);
    }

    pub fn get_maxStorageBuffersInVertexStage(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxStorageBuffersInVertexStage) @compileError("GPUSupportedLimitsImpl declares no get_maxStorageBuffersInVertexStage: GPUSupportedLimits.maxStorageBuffersInVertexStage is not implemented");
        return try GPUSupportedLimitsImpl.get_maxStorageBuffersInVertexStage(instance);
    }

    pub fn get_maxStorageBuffersInFragmentStage(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxStorageBuffersInFragmentStage) @compileError("GPUSupportedLimitsImpl declares no get_maxStorageBuffersInFragmentStage: GPUSupportedLimits.maxStorageBuffersInFragmentStage is not implemented");
        return try GPUSupportedLimitsImpl.get_maxStorageBuffersInFragmentStage(instance);
    }

    pub fn get_maxStorageTexturesPerShaderStage(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxStorageTexturesPerShaderStage) @compileError("GPUSupportedLimitsImpl declares no get_maxStorageTexturesPerShaderStage: GPUSupportedLimits.maxStorageTexturesPerShaderStage is not implemented");
        return try GPUSupportedLimitsImpl.get_maxStorageTexturesPerShaderStage(instance);
    }

    pub fn get_maxStorageTexturesInVertexStage(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxStorageTexturesInVertexStage) @compileError("GPUSupportedLimitsImpl declares no get_maxStorageTexturesInVertexStage: GPUSupportedLimits.maxStorageTexturesInVertexStage is not implemented");
        return try GPUSupportedLimitsImpl.get_maxStorageTexturesInVertexStage(instance);
    }

    pub fn get_maxStorageTexturesInFragmentStage(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxStorageTexturesInFragmentStage) @compileError("GPUSupportedLimitsImpl declares no get_maxStorageTexturesInFragmentStage: GPUSupportedLimits.maxStorageTexturesInFragmentStage is not implemented");
        return try GPUSupportedLimitsImpl.get_maxStorageTexturesInFragmentStage(instance);
    }

    pub fn get_maxUniformBuffersPerShaderStage(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxUniformBuffersPerShaderStage) @compileError("GPUSupportedLimitsImpl declares no get_maxUniformBuffersPerShaderStage: GPUSupportedLimits.maxUniformBuffersPerShaderStage is not implemented");
        return try GPUSupportedLimitsImpl.get_maxUniformBuffersPerShaderStage(instance);
    }

    pub fn get_maxUniformBufferBindingSize(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_maxUniformBufferBindingSize) @compileError("GPUSupportedLimitsImpl declares no get_maxUniformBufferBindingSize: GPUSupportedLimits.maxUniformBufferBindingSize is not implemented");
        return try GPUSupportedLimitsImpl.get_maxUniformBufferBindingSize(instance);
    }

    pub fn get_maxStorageBufferBindingSize(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_maxStorageBufferBindingSize) @compileError("GPUSupportedLimitsImpl declares no get_maxStorageBufferBindingSize: GPUSupportedLimits.maxStorageBufferBindingSize is not implemented");
        return try GPUSupportedLimitsImpl.get_maxStorageBufferBindingSize(instance);
    }

    pub fn get_minUniformBufferOffsetAlignment(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_minUniformBufferOffsetAlignment) @compileError("GPUSupportedLimitsImpl declares no get_minUniformBufferOffsetAlignment: GPUSupportedLimits.minUniformBufferOffsetAlignment is not implemented");
        return try GPUSupportedLimitsImpl.get_minUniformBufferOffsetAlignment(instance);
    }

    pub fn get_minStorageBufferOffsetAlignment(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_minStorageBufferOffsetAlignment) @compileError("GPUSupportedLimitsImpl declares no get_minStorageBufferOffsetAlignment: GPUSupportedLimits.minStorageBufferOffsetAlignment is not implemented");
        return try GPUSupportedLimitsImpl.get_minStorageBufferOffsetAlignment(instance);
    }

    pub fn get_maxVertexBuffers(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxVertexBuffers) @compileError("GPUSupportedLimitsImpl declares no get_maxVertexBuffers: GPUSupportedLimits.maxVertexBuffers is not implemented");
        return try GPUSupportedLimitsImpl.get_maxVertexBuffers(instance);
    }

    pub fn get_maxBufferSize(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_maxBufferSize) @compileError("GPUSupportedLimitsImpl declares no get_maxBufferSize: GPUSupportedLimits.maxBufferSize is not implemented");
        return try GPUSupportedLimitsImpl.get_maxBufferSize(instance);
    }

    pub fn get_maxVertexAttributes(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxVertexAttributes) @compileError("GPUSupportedLimitsImpl declares no get_maxVertexAttributes: GPUSupportedLimits.maxVertexAttributes is not implemented");
        return try GPUSupportedLimitsImpl.get_maxVertexAttributes(instance);
    }

    pub fn get_maxVertexBufferArrayStride(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxVertexBufferArrayStride) @compileError("GPUSupportedLimitsImpl declares no get_maxVertexBufferArrayStride: GPUSupportedLimits.maxVertexBufferArrayStride is not implemented");
        return try GPUSupportedLimitsImpl.get_maxVertexBufferArrayStride(instance);
    }

    pub fn get_maxInterStageShaderVariables(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxInterStageShaderVariables) @compileError("GPUSupportedLimitsImpl declares no get_maxInterStageShaderVariables: GPUSupportedLimits.maxInterStageShaderVariables is not implemented");
        return try GPUSupportedLimitsImpl.get_maxInterStageShaderVariables(instance);
    }

    pub fn get_maxColorAttachments(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxColorAttachments) @compileError("GPUSupportedLimitsImpl declares no get_maxColorAttachments: GPUSupportedLimits.maxColorAttachments is not implemented");
        return try GPUSupportedLimitsImpl.get_maxColorAttachments(instance);
    }

    pub fn get_maxColorAttachmentBytesPerSample(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxColorAttachmentBytesPerSample) @compileError("GPUSupportedLimitsImpl declares no get_maxColorAttachmentBytesPerSample: GPUSupportedLimits.maxColorAttachmentBytesPerSample is not implemented");
        return try GPUSupportedLimitsImpl.get_maxColorAttachmentBytesPerSample(instance);
    }

    pub fn get_maxComputeWorkgroupStorageSize(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxComputeWorkgroupStorageSize) @compileError("GPUSupportedLimitsImpl declares no get_maxComputeWorkgroupStorageSize: GPUSupportedLimits.maxComputeWorkgroupStorageSize is not implemented");
        return try GPUSupportedLimitsImpl.get_maxComputeWorkgroupStorageSize(instance);
    }

    pub fn get_maxComputeInvocationsPerWorkgroup(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxComputeInvocationsPerWorkgroup) @compileError("GPUSupportedLimitsImpl declares no get_maxComputeInvocationsPerWorkgroup: GPUSupportedLimits.maxComputeInvocationsPerWorkgroup is not implemented");
        return try GPUSupportedLimitsImpl.get_maxComputeInvocationsPerWorkgroup(instance);
    }

    pub fn get_maxComputeWorkgroupSizeX(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxComputeWorkgroupSizeX) @compileError("GPUSupportedLimitsImpl declares no get_maxComputeWorkgroupSizeX: GPUSupportedLimits.maxComputeWorkgroupSizeX is not implemented");
        return try GPUSupportedLimitsImpl.get_maxComputeWorkgroupSizeX(instance);
    }

    pub fn get_maxComputeWorkgroupSizeY(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxComputeWorkgroupSizeY) @compileError("GPUSupportedLimitsImpl declares no get_maxComputeWorkgroupSizeY: GPUSupportedLimits.maxComputeWorkgroupSizeY is not implemented");
        return try GPUSupportedLimitsImpl.get_maxComputeWorkgroupSizeY(instance);
    }

    pub fn get_maxComputeWorkgroupSizeZ(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxComputeWorkgroupSizeZ) @compileError("GPUSupportedLimitsImpl declares no get_maxComputeWorkgroupSizeZ: GPUSupportedLimits.maxComputeWorkgroupSizeZ is not implemented");
        return try GPUSupportedLimitsImpl.get_maxComputeWorkgroupSizeZ(instance);
    }

    pub fn get_maxComputeWorkgroupsPerDimension(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxComputeWorkgroupsPerDimension) @compileError("GPUSupportedLimitsImpl declares no get_maxComputeWorkgroupsPerDimension: GPUSupportedLimits.maxComputeWorkgroupsPerDimension is not implemented");
        return try GPUSupportedLimitsImpl.get_maxComputeWorkgroupsPerDimension(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_maxTextureDimension1D = false, // GPUSupportedLimitsImpl.get_maxTextureDimension1D is a NotImplemented stub
        .get_maxTextureDimension2D = false, // GPUSupportedLimitsImpl.get_maxTextureDimension2D is a NotImplemented stub
        .get_maxTextureDimension3D = false, // GPUSupportedLimitsImpl.get_maxTextureDimension3D is a NotImplemented stub
        .get_maxTextureArrayLayers = false, // GPUSupportedLimitsImpl.get_maxTextureArrayLayers is a NotImplemented stub
        .get_maxBindGroups = false, // GPUSupportedLimitsImpl.get_maxBindGroups is a NotImplemented stub
        .get_maxBindGroupsPlusVertexBuffers = false, // GPUSupportedLimitsImpl.get_maxBindGroupsPlusVertexBuffers is a NotImplemented stub
        .get_maxImmediateSize = false, // GPUSupportedLimitsImpl.get_maxImmediateSize is a NotImplemented stub
        .get_maxBindingsPerBindGroup = false, // GPUSupportedLimitsImpl.get_maxBindingsPerBindGroup is a NotImplemented stub
        .get_maxDynamicUniformBuffersPerPipelineLayout = false, // GPUSupportedLimitsImpl.get_maxDynamicUniformBuffersPerPipelineLayout is a NotImplemented stub
        .get_maxDynamicStorageBuffersPerPipelineLayout = false, // GPUSupportedLimitsImpl.get_maxDynamicStorageBuffersPerPipelineLayout is a NotImplemented stub
        .get_maxSampledTexturesPerShaderStage = false, // GPUSupportedLimitsImpl.get_maxSampledTexturesPerShaderStage is a NotImplemented stub
        .get_maxSamplersPerShaderStage = false, // GPUSupportedLimitsImpl.get_maxSamplersPerShaderStage is a NotImplemented stub
        .get_maxStorageBuffersPerShaderStage = false, // GPUSupportedLimitsImpl.get_maxStorageBuffersPerShaderStage is a NotImplemented stub
        .get_maxStorageBuffersInVertexStage = false, // GPUSupportedLimitsImpl.get_maxStorageBuffersInVertexStage is a NotImplemented stub
        .get_maxStorageBuffersInFragmentStage = false, // GPUSupportedLimitsImpl.get_maxStorageBuffersInFragmentStage is a NotImplemented stub
        .get_maxStorageTexturesPerShaderStage = false, // GPUSupportedLimitsImpl.get_maxStorageTexturesPerShaderStage is a NotImplemented stub
        .get_maxStorageTexturesInVertexStage = false, // GPUSupportedLimitsImpl.get_maxStorageTexturesInVertexStage is a NotImplemented stub
        .get_maxStorageTexturesInFragmentStage = false, // GPUSupportedLimitsImpl.get_maxStorageTexturesInFragmentStage is a NotImplemented stub
        .get_maxUniformBuffersPerShaderStage = false, // GPUSupportedLimitsImpl.get_maxUniformBuffersPerShaderStage is a NotImplemented stub
        .get_maxUniformBufferBindingSize = false, // GPUSupportedLimitsImpl.get_maxUniformBufferBindingSize is a NotImplemented stub
        .get_maxStorageBufferBindingSize = false, // GPUSupportedLimitsImpl.get_maxStorageBufferBindingSize is a NotImplemented stub
        .get_minUniformBufferOffsetAlignment = false, // GPUSupportedLimitsImpl.get_minUniformBufferOffsetAlignment is a NotImplemented stub
        .get_minStorageBufferOffsetAlignment = false, // GPUSupportedLimitsImpl.get_minStorageBufferOffsetAlignment is a NotImplemented stub
        .get_maxVertexBuffers = false, // GPUSupportedLimitsImpl.get_maxVertexBuffers is a NotImplemented stub
        .get_maxBufferSize = false, // GPUSupportedLimitsImpl.get_maxBufferSize is a NotImplemented stub
        .get_maxVertexAttributes = false, // GPUSupportedLimitsImpl.get_maxVertexAttributes is a NotImplemented stub
        .get_maxVertexBufferArrayStride = false, // GPUSupportedLimitsImpl.get_maxVertexBufferArrayStride is a NotImplemented stub
        .get_maxInterStageShaderVariables = false, // GPUSupportedLimitsImpl.get_maxInterStageShaderVariables is a NotImplemented stub
        .get_maxColorAttachments = false, // GPUSupportedLimitsImpl.get_maxColorAttachments is a NotImplemented stub
        .get_maxColorAttachmentBytesPerSample = false, // GPUSupportedLimitsImpl.get_maxColorAttachmentBytesPerSample is a NotImplemented stub
        .get_maxComputeWorkgroupStorageSize = false, // GPUSupportedLimitsImpl.get_maxComputeWorkgroupStorageSize is a NotImplemented stub
        .get_maxComputeInvocationsPerWorkgroup = false, // GPUSupportedLimitsImpl.get_maxComputeInvocationsPerWorkgroup is a NotImplemented stub
        .get_maxComputeWorkgroupSizeX = false, // GPUSupportedLimitsImpl.get_maxComputeWorkgroupSizeX is a NotImplemented stub
        .get_maxComputeWorkgroupSizeY = false, // GPUSupportedLimitsImpl.get_maxComputeWorkgroupSizeY is a NotImplemented stub
        .get_maxComputeWorkgroupSizeZ = false, // GPUSupportedLimitsImpl.get_maxComputeWorkgroupSizeZ is a NotImplemented stub
        .get_maxComputeWorkgroupsPerDimension = false, // GPUSupportedLimitsImpl.get_maxComputeWorkgroupsPerDimension is a NotImplemented stub
    };
};
