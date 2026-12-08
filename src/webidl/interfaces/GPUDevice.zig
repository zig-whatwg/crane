//! Generated from: webgpu.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUDeviceImpl = @import("impls").GPUDevice;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const GPUObjectBase = @import("mixins").GPUObjectBase;
const GPURenderBundleEncoder = @import("interfaces").GPURenderBundleEncoder;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const DOMString = @import("typedefs").DOMString;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const GPURenderPipeline = @import("interfaces").GPURenderPipeline;
const GPUSamplerDescriptor = @import("dictionaries").GPUSamplerDescriptor;
const GPUQuerySetDescriptor = @import("dictionaries").GPUQuerySetDescriptor;
const GPUSupportedFeatures = @import("interfaces").GPUSupportedFeatures;
const USVString = @import("typedefs").USVString;
const GPUBuffer = @import("interfaces").GPUBuffer;
const GPUComputePipeline = @import("interfaces").GPUComputePipeline;
const GPUQuerySet = @import("interfaces").GPUQuerySet;
const GPURenderPipelineDescriptor = @import("dictionaries").GPURenderPipelineDescriptor;
const GPURenderBundleEncoderDescriptor = @import("dictionaries").GPURenderBundleEncoderDescriptor;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const GPUComputePipelineDescriptor = @import("dictionaries").GPUComputePipelineDescriptor;
const GPUDeviceLostInfo = @import("interfaces").GPUDeviceLostInfo;
const EventListener = @import("interfaces").EventListener;
const GPUSupportedLimits = @import("interfaces").GPUSupportedLimits;
const EventHandler = @import("typedefs").EventHandler;
const GPUAdapterInfo = @import("interfaces").GPUAdapterInfo;
const GPUShaderModule = @import("interfaces").GPUShaderModule;
const GPUSampler = @import("interfaces").GPUSampler;
const GPUBindGroupDescriptor = @import("dictionaries").GPUBindGroupDescriptor;
const GPUBufferDescriptor = @import("dictionaries").GPUBufferDescriptor;
const GPUShaderModuleDescriptor = @import("dictionaries").GPUShaderModuleDescriptor;
const GPUCommandEncoderDescriptor = @import("dictionaries").GPUCommandEncoderDescriptor;
const GPUError = @import("interfaces").GPUError;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const GPUBindGroupLayout = @import("interfaces").GPUBindGroupLayout;
const GPUBindGroup = @import("interfaces").GPUBindGroup;
const GPUErrorFilter = @import("enums").GPUErrorFilter;
const GPUCommandEncoder = @import("interfaces").GPUCommandEncoder;
const GPUTexture = @import("interfaces").GPUTexture;
const GPUTextureDescriptor = @import("dictionaries").GPUTextureDescriptor;
const GPUPipelineLayoutDescriptor = @import("dictionaries").GPUPipelineLayoutDescriptor;
const GPUExternalTexture = @import("interfaces").GPUExternalTexture;
const GPUBindGroupLayoutDescriptor = @import("dictionaries").GPUBindGroupLayoutDescriptor;
const GPUExternalTextureDescriptor = @import("dictionaries").GPUExternalTextureDescriptor;
const GPUPipelineLayout = @import("interfaces").GPUPipelineLayout;
const GPUQueue = @import("interfaces").GPUQueue;

pub const GPUDevice = struct {
    pub const Meta = struct {
        pub const name = "GPUDevice";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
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
        pub const properties = webidl.exposure.attributes("GPUDevice", implemented, .{
            .{ "features", "get_features", null },
            .{ "limits", "get_limits", null },
            .{ "adapterInfo", "get_adapterInfo", null },
            .{ "queue", "get_queue", null },
            .{ "lost", "get_lost", null },
            .{ "onuncapturederror", "get_onuncapturederror", "set_onuncapturederror" },
            .{ "label", "get_label", "set_label" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "features",
            "limits",
            "adapterInfo",
            "queue",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "destroy", "call_destroy", 0 },
            .{ "createBuffer", "call_createBuffer", 1 },
            .{ "createTexture", "call_createTexture", 1 },
            .{ "createSampler", "call_createSampler", 0 },
            .{ "importExternalTexture", "call_importExternalTexture", 1 },
            .{ "createBindGroupLayout", "call_createBindGroupLayout", 1 },
            .{ "createPipelineLayout", "call_createPipelineLayout", 1 },
            .{ "createBindGroup", "call_createBindGroup", 1 },
            .{ "createShaderModule", "call_createShaderModule", 1 },
            .{ "createComputePipeline", "call_createComputePipeline", 1 },
            .{ "createRenderPipeline", "call_createRenderPipeline", 1 },
            .{ "createComputePipelineAsync", "call_createComputePipelineAsync", 1 },
            .{ "createRenderPipelineAsync", "call_createRenderPipelineAsync", 1 },
            .{ "createCommandEncoder", "call_createCommandEncoder", 0 },
            .{ "createRenderBundleEncoder", "call_createRenderBundleEncoder", 1 },
            .{ "createQuerySet", "call_createQuerySet", 1 },
            .{ "pushErrorScope", "call_pushErrorScope", 1 },
            .{ "popErrorScope", "call_popErrorScope", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "destroy",
            "createBuffer",
            "createTexture",
            "createSampler",
            "importExternalTexture",
            "createBindGroupLayout",
            "createPipelineLayout",
            "createBindGroup",
            "createShaderModule",
            "createComputePipeline",
            "createRenderPipeline",
            "createComputePipelineAsync",
            "createRenderPipelineAsync",
            "createCommandEncoder",
            "createRenderBundleEncoder",
            "createQuerySet",
            "pushErrorScope",
            "popErrorScope",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GPUDevice", implemented, .{
            .{ "features", "get_features", null },
            .{ "limits", "get_limits", null },
            .{ "adapterInfo", "get_adapterInfo", null },
            .{ "queue", "get_queue", null },
            .{ "lost", "get_lost", null },
            .{ "onuncapturederror", "get_onuncapturederror", "set_onuncapturederror" },
            .{ "label", "get_label", "set_label" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GPUDevice", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_features: ?*runtime.Instance = null,
            cached_limits: ?*runtime.Instance = null,
            cached_adapterInfo: ?*runtime.Instance = null,
            cached_queue: ?*runtime.Instance = null,
            _internal: ?*GPUDeviceImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_adapterInfo = if (implemented.get_adapterInfo) &get_adapterInfo else null,
        .get_features = if (implemented.get_features) &get_features else null,
        .get_label = if (implemented.get_label) &get_label else null,
        .get_limits = if (implemented.get_limits) &get_limits else null,
        .get_lost = if (implemented.get_lost) &get_lost else null,
        .get_onuncapturederror = if (implemented.get_onuncapturederror) &get_onuncapturederror else null,
        .get_queue = if (implemented.get_queue) &get_queue else null,

        .set_label = if (implemented.set_label) &set_label else null,
        .set_onuncapturederror = if (implemented.set_onuncapturederror) &set_onuncapturederror else null,

        .call_createBindGroup = if (implemented.call_createBindGroup) &call_createBindGroup else null,
        .call_createBindGroupLayout = if (implemented.call_createBindGroupLayout) &call_createBindGroupLayout else null,
        .call_createBuffer = if (implemented.call_createBuffer) &call_createBuffer else null,
        .call_createCommandEncoder = if (implemented.call_createCommandEncoder) &call_createCommandEncoder else null,
        .call_createComputePipeline = if (implemented.call_createComputePipeline) &call_createComputePipeline else null,
        .call_createComputePipelineAsync = if (implemented.call_createComputePipelineAsync) &call_createComputePipelineAsync else null,
        .call_createPipelineLayout = if (implemented.call_createPipelineLayout) &call_createPipelineLayout else null,
        .call_createQuerySet = if (implemented.call_createQuerySet) &call_createQuerySet else null,
        .call_createRenderBundleEncoder = if (implemented.call_createRenderBundleEncoder) &call_createRenderBundleEncoder else null,
        .call_createRenderPipeline = if (implemented.call_createRenderPipeline) &call_createRenderPipeline else null,
        .call_createRenderPipelineAsync = if (implemented.call_createRenderPipelineAsync) &call_createRenderPipelineAsync else null,
        .call_createSampler = if (implemented.call_createSampler) &call_createSampler else null,
        .call_createShaderModule = if (implemented.call_createShaderModule) &call_createShaderModule else null,
        .call_createTexture = if (implemented.call_createTexture) &call_createTexture else null,
        .call_destroy = if (implemented.call_destroy) &call_destroy else null,
        .call_importExternalTexture = if (implemented.call_importExternalTexture) &call_importExternalTexture else null,
        .call_popErrorScope = if (implemented.call_popErrorScope) &call_popErrorScope else null,
        .call_pushErrorScope = if (implemented.call_pushErrorScope) &call_pushErrorScope else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("GPUDevice has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(GPUDeviceImpl, "init") and @hasDecl(GPUDeviceImpl, "initOwn")) @compileError("GPUDeviceImpl defines both init and initOwn");
        if (comptime @hasDecl(GPUDeviceImpl, "init")) return GPUDeviceImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(GPUDeviceImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try GPUDeviceImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(GPUDeviceImpl, "init")) return false;
        if (comptime @hasDecl(GPUDeviceImpl, "construction_args")) {
            inline for (GPUDeviceImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return Meta.ParentInterface.takesConstructionArg(name);
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(GPUDeviceImpl, "deinit") and @hasDecl(GPUDeviceImpl, "deinitOwn")) @compileError("GPUDeviceImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(GPUDeviceImpl, "deinit")) return GPUDeviceImpl.deinit(instance);
        if (comptime @hasDecl(GPUDeviceImpl, "deinitOwn")) GPUDeviceImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GPUDevice")) {
            if (comptime @hasDecl(impls.GPUDevice, "installHooks")) impls.GPUDevice.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_features(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_features) @compileError("GPUDeviceImpl declares no get_features: GPUDevice.features is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_features) |cached| {
            return cached;
        }
        const value = try GPUDeviceImpl.get_features(instance);
        try @import("dom").same_object_cache.made(instance, value, "features", .impl_keeps);
        state.own.cached_features = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_limits(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_limits) @compileError("GPUDeviceImpl declares no get_limits: GPUDevice.limits is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_limits) |cached| {
            return cached;
        }
        const value = try GPUDeviceImpl.get_limits(instance);
        try @import("dom").same_object_cache.made(instance, value, "limits", .impl_keeps);
        state.own.cached_limits = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_adapterInfo(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_adapterInfo) @compileError("GPUDeviceImpl declares no get_adapterInfo: GPUDevice.adapterInfo is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_adapterInfo) |cached| {
            return cached;
        }
        const value = try GPUDeviceImpl.get_adapterInfo(instance);
        try @import("dom").same_object_cache.made(instance, value, "adapterInfo", .impl_keeps);
        state.own.cached_adapterInfo = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_queue(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_queue) @compileError("GPUDeviceImpl declares no get_queue: GPUDevice.queue is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_queue) |cached| {
            return cached;
        }
        const value = try GPUDeviceImpl.get_queue(instance);
        try @import("dom").same_object_cache.made(instance, value, "queue", .impl_keeps);
        state.own.cached_queue = value;
        return value;
    }

    pub fn get_lost(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_lost) @compileError("GPUDeviceImpl declares no get_lost: GPUDevice.lost is not implemented");
        return try GPUDeviceImpl.get_lost(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onuncapturederror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(GPUDeviceImpl, "get_onuncapturederror")) @compileError("GPUDeviceImpl.get_onuncapturederror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onuncapturederror");
    }

    pub fn set_onuncapturederror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(GPUDeviceImpl, "set_onuncapturederror")) @compileError("GPUDeviceImpl.set_onuncapturederror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onuncapturederror", value);
    }

    pub const get_label = mixins.GPUObjectBase.get_label;
    pub const set_label = mixins.GPUObjectBase.set_label;

    pub fn call_createComputePipeline(instance: *runtime.Instance, descriptor: GPUComputePipelineDescriptor) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createComputePipeline) @compileError("GPUDeviceImpl declares no call_createComputePipeline: GPUDevice.createComputePipeline is not implemented");

        return try GPUDeviceImpl.call_createComputePipeline(instance, descriptor);
    }

    pub fn call_createBindGroup(instance: *runtime.Instance, descriptor: GPUBindGroupDescriptor) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createBindGroup) @compileError("GPUDeviceImpl declares no call_createBindGroup: GPUDevice.createBindGroup is not implemented");

        return try GPUDeviceImpl.call_createBindGroup(instance, descriptor);
    }

    pub fn call_destroy(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_destroy) @compileError("GPUDeviceImpl declares no call_destroy: GPUDevice.destroy is not implemented");
        return try GPUDeviceImpl.call_destroy(instance);
    }

    pub fn call_createComputePipelineAsync(instance: *runtime.Instance, descriptor: GPUComputePipelineDescriptor) anyerror!runtime.JSValue {
        if (comptime !implemented.call_createComputePipelineAsync) @compileError("GPUDeviceImpl declares no call_createComputePipelineAsync: GPUDevice.createComputePipelineAsync is not implemented");

        return try GPUDeviceImpl.call_createComputePipelineAsync(instance, descriptor);
    }

    pub fn call_createBindGroupLayout(instance: *runtime.Instance, descriptor: GPUBindGroupLayoutDescriptor) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createBindGroupLayout) @compileError("GPUDeviceImpl declares no call_createBindGroupLayout: GPUDevice.createBindGroupLayout is not implemented");

        return try GPUDeviceImpl.call_createBindGroupLayout(instance, descriptor);
    }

    pub fn call_createSampler(instance: *runtime.Instance, descriptor: webidl.Opt(GPUSamplerDescriptor)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createSampler) @compileError("GPUDeviceImpl declares no call_createSampler: GPUDevice.createSampler is not implemented");

        return try GPUDeviceImpl.call_createSampler(instance, descriptor);
    }

    pub fn call_importExternalTexture(instance: *runtime.Instance, descriptor: GPUExternalTextureDescriptor) anyerror!*runtime.Instance {
        if (comptime !implemented.call_importExternalTexture) @compileError("GPUDeviceImpl declares no call_importExternalTexture: GPUDevice.importExternalTexture is not implemented");

        return try GPUDeviceImpl.call_importExternalTexture(instance, descriptor);
    }

    pub fn call_createRenderPipeline(instance: *runtime.Instance, descriptor: GPURenderPipelineDescriptor) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createRenderPipeline) @compileError("GPUDeviceImpl declares no call_createRenderPipeline: GPUDevice.createRenderPipeline is not implemented");

        return try GPUDeviceImpl.call_createRenderPipeline(instance, descriptor);
    }

    pub fn call_createQuerySet(instance: *runtime.Instance, descriptor: GPUQuerySetDescriptor) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createQuerySet) @compileError("GPUDeviceImpl declares no call_createQuerySet: GPUDevice.createQuerySet is not implemented");

        return try GPUDeviceImpl.call_createQuerySet(instance, descriptor);
    }

    pub fn call_createRenderBundleEncoder(instance: *runtime.Instance, descriptor: GPURenderBundleEncoderDescriptor) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createRenderBundleEncoder) @compileError("GPUDeviceImpl declares no call_createRenderBundleEncoder: GPUDevice.createRenderBundleEncoder is not implemented");

        return try GPUDeviceImpl.call_createRenderBundleEncoder(instance, descriptor);
    }

    pub fn call_createTexture(instance: *runtime.Instance, descriptor: GPUTextureDescriptor) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createTexture) @compileError("GPUDeviceImpl declares no call_createTexture: GPUDevice.createTexture is not implemented");

        return try GPUDeviceImpl.call_createTexture(instance, descriptor);
    }

    pub fn call_createPipelineLayout(instance: *runtime.Instance, descriptor: GPUPipelineLayoutDescriptor) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createPipelineLayout) @compileError("GPUDeviceImpl declares no call_createPipelineLayout: GPUDevice.createPipelineLayout is not implemented");

        return try GPUDeviceImpl.call_createPipelineLayout(instance, descriptor);
    }

    pub fn call_createCommandEncoder(instance: *runtime.Instance, descriptor: webidl.Opt(GPUCommandEncoderDescriptor)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createCommandEncoder) @compileError("GPUDeviceImpl declares no call_createCommandEncoder: GPUDevice.createCommandEncoder is not implemented");

        return try GPUDeviceImpl.call_createCommandEncoder(instance, descriptor);
    }

    pub fn call_pushErrorScope(instance: *runtime.Instance, filter: GPUErrorFilter) anyerror!void {
        if (comptime !implemented.call_pushErrorScope) @compileError("GPUDeviceImpl declares no call_pushErrorScope: GPUDevice.pushErrorScope is not implemented");

        return try GPUDeviceImpl.call_pushErrorScope(instance, filter);
    }

    pub fn call_createShaderModule(instance: *runtime.Instance, descriptor: GPUShaderModuleDescriptor) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createShaderModule) @compileError("GPUDeviceImpl declares no call_createShaderModule: GPUDevice.createShaderModule is not implemented");

        return try GPUDeviceImpl.call_createShaderModule(instance, descriptor);
    }

    pub fn call_createRenderPipelineAsync(instance: *runtime.Instance, descriptor: GPURenderPipelineDescriptor) anyerror!runtime.JSValue {
        if (comptime !implemented.call_createRenderPipelineAsync) @compileError("GPUDeviceImpl declares no call_createRenderPipelineAsync: GPUDevice.createRenderPipelineAsync is not implemented");

        return try GPUDeviceImpl.call_createRenderPipelineAsync(instance, descriptor);
    }

    pub fn call_popErrorScope(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_popErrorScope) @compileError("GPUDeviceImpl declares no call_popErrorScope: GPUDevice.popErrorScope is not implemented");
        return try GPUDeviceImpl.call_popErrorScope(instance);
    }

    pub fn call_createBuffer(instance: *runtime.Instance, descriptor: GPUBufferDescriptor) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createBuffer) @compileError("GPUDeviceImpl declares no call_createBuffer: GPUDevice.createBuffer is not implemented");

        return try GPUDeviceImpl.call_createBuffer(instance, descriptor);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onuncapturederror"};

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    /// So does a promise-typed attribute's getter.
    pub const promise_returning = .{
        "get_lost",
        "call_createComputePipelineAsync",
        "call_createRenderPipelineAsync",
        "call_popErrorScope",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_features = false, // GPUDeviceImpl.get_features is a NotImplemented stub
        .get_limits = false, // GPUDeviceImpl.get_limits is a NotImplemented stub
        .get_adapterInfo = false, // GPUDeviceImpl.get_adapterInfo is a NotImplemented stub
        .get_queue = false, // GPUDeviceImpl.get_queue is a NotImplemented stub
        .get_lost = false, // GPUDeviceImpl.get_lost is a NotImplemented stub
        .get_onuncapturederror = true,
        .set_onuncapturederror = true,
        .get_label = mixins.GPUObjectBase.implemented.get_label,
        .set_label = mixins.GPUObjectBase.implemented.set_label,
        .call_createComputePipeline = false, // GPUDeviceImpl.call_createComputePipeline is a NotImplemented stub
        .call_createBindGroup = false, // GPUDeviceImpl.call_createBindGroup is a NotImplemented stub
        .call_destroy = false, // GPUDeviceImpl.call_destroy is a NotImplemented stub
        .call_createComputePipelineAsync = false, // GPUDeviceImpl.call_createComputePipelineAsync is a NotImplemented stub
        .call_createBindGroupLayout = false, // GPUDeviceImpl.call_createBindGroupLayout is a NotImplemented stub
        .call_createSampler = false, // GPUDeviceImpl.call_createSampler is a NotImplemented stub
        .call_importExternalTexture = false, // GPUDeviceImpl.call_importExternalTexture is a NotImplemented stub
        .call_createRenderPipeline = false, // GPUDeviceImpl.call_createRenderPipeline is a NotImplemented stub
        .call_createQuerySet = false, // GPUDeviceImpl.call_createQuerySet is a NotImplemented stub
        .call_createRenderBundleEncoder = false, // GPUDeviceImpl.call_createRenderBundleEncoder is a NotImplemented stub
        .call_createTexture = false, // GPUDeviceImpl.call_createTexture is a NotImplemented stub
        .call_createPipelineLayout = false, // GPUDeviceImpl.call_createPipelineLayout is a NotImplemented stub
        .call_createCommandEncoder = false, // GPUDeviceImpl.call_createCommandEncoder is a NotImplemented stub
        .call_pushErrorScope = false, // GPUDeviceImpl.call_pushErrorScope is a NotImplemented stub
        .call_createShaderModule = false, // GPUDeviceImpl.call_createShaderModule is a NotImplemented stub
        .call_createRenderPipelineAsync = false, // GPUDeviceImpl.call_createRenderPipelineAsync is a NotImplemented stub
        .call_popErrorScope = false, // GPUDeviceImpl.call_popErrorScope is a NotImplemented stub
        .call_createBuffer = false, // GPUDeviceImpl.call_createBuffer is a NotImplemented stub
    };
};
