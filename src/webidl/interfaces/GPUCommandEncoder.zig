//! Generated from: webgpu.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUCommandEncoderImpl = @import("impls").GPUCommandEncoder;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GPUObjectBase = @import("mixins").GPUObjectBase;
const GPUCommandsMixin = @import("mixins").GPUCommandsMixin;
const GPUDebugCommandsMixin = @import("mixins").GPUDebugCommandsMixin;
const GPURenderPassDescriptor = @import("dictionaries").GPURenderPassDescriptor;
const GPUSize32 = @import("typedefs").GPUSize32;
const GPUCommandBuffer = @import("interfaces").GPUCommandBuffer;
const GPUExtent3D = @import("typedefs").GPUExtent3D;
const USVString = @import("typedefs").USVString;
const GPURenderPassEncoder = @import("interfaces").GPURenderPassEncoder;
const GPUComputePassEncoder = @import("interfaces").GPUComputePassEncoder;
const GPUCommandBufferDescriptor = @import("dictionaries").GPUCommandBufferDescriptor;
const GPUComputePassDescriptor = @import("dictionaries").GPUComputePassDescriptor;
const GPUBuffer = @import("interfaces").GPUBuffer;
const GPUSize64 = @import("typedefs").GPUSize64;
const GPUTexelCopyTextureInfo = @import("dictionaries").GPUTexelCopyTextureInfo;
const GPUQuerySet = @import("interfaces").GPUQuerySet;
const GPUTexelCopyBufferInfo = @import("dictionaries").GPUTexelCopyBufferInfo;

pub const GPUCommandEncoder = struct {
    pub const Meta = struct {
        pub const name = "GPUCommandEncoder";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            GPUObjectBase,
            GPUCommandsMixin,
            GPUDebugCommandsMixin,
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
        pub const properties = webidl.exposure.attributes("GPUCommandEncoder", implemented, .{
            .{ "label", "get_label", "set_label" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "beginRenderPass", "call_beginRenderPass", 1 },
            .{ "beginComputePass", "call_beginComputePass", 0 },
            .{ "copyBufferToBuffer", "call_copyBufferToBuffer", 2 },
            .{ "copyBufferToTexture", "call_copyBufferToTexture", 3 },
            .{ "copyTextureToBuffer", "call_copyTextureToBuffer", 3 },
            .{ "copyTextureToTexture", "call_copyTextureToTexture", 3 },
            .{ "clearBuffer", "call_clearBuffer", 1 },
            .{ "resolveQuerySet", "call_resolveQuerySet", 5 },
            .{ "finish", "call_finish", 0 },
            .{ "pushDebugGroup", "call_pushDebugGroup", 1 },
            .{ "popDebugGroup", "call_popDebugGroup", 0 },
            .{ "insertDebugMarker", "call_insertDebugMarker", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "beginRenderPass",
            "beginComputePass",
            "copyBufferToBuffer",
            "copyBufferToTexture",
            "copyTextureToBuffer",
            "copyTextureToTexture",
            "clearBuffer",
            "resolveQuerySet",
            "finish",
            "pushDebugGroup",
            "popDebugGroup",
            "insertDebugMarker",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GPUCommandEncoder", implemented, .{
            .{ "label", "get_label", "set_label" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GPUCommandEncoder", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GPUCommandEncoderImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_label = if (implemented.get_label) &get_label else null,

        .set_label = if (implemented.set_label) &set_label else null,

        .call_beginComputePass = if (implemented.call_beginComputePass) &call_beginComputePass else null,
        .call_beginRenderPass = if (implemented.call_beginRenderPass) &call_beginRenderPass else null,
        .call_clearBuffer = if (implemented.call_clearBuffer) &call_clearBuffer else null,
        .call_copyBufferToBuffer = if (implemented.call_copyBufferToBuffer) &call_copyBufferToBuffer else null,
        .call_copyBufferToTexture = if (implemented.call_copyBufferToTexture) &call_copyBufferToTexture else null,
        .call_copyTextureToBuffer = if (implemented.call_copyTextureToBuffer) &call_copyTextureToBuffer else null,
        .call_copyTextureToTexture = if (implemented.call_copyTextureToTexture) &call_copyTextureToTexture else null,
        .call_finish = if (implemented.call_finish) &call_finish else null,
        .call_insertDebugMarker = if (implemented.call_insertDebugMarker) &call_insertDebugMarker else null,
        .call_popDebugGroup = if (implemented.call_popDebugGroup) &call_popDebugGroup else null,
        .call_pushDebugGroup = if (implemented.call_pushDebugGroup) &call_pushDebugGroup else null,
        .call_resolveQuerySet = if (implemented.call_resolveQuerySet) &call_resolveQuerySet else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("GPUCommandEncoder has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(GPUCommandEncoderImpl, "init") and @hasDecl(GPUCommandEncoderImpl, "initOwn")) @compileError("GPUCommandEncoderImpl defines both init and initOwn");
        if (comptime @hasDecl(GPUCommandEncoderImpl, "init")) return GPUCommandEncoderImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(GPUCommandEncoderImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try GPUCommandEncoderImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(GPUCommandEncoderImpl, "init")) return false;
        if (comptime @hasDecl(GPUCommandEncoderImpl, "construction_args")) {
            inline for (GPUCommandEncoderImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(GPUCommandEncoderImpl, "deinit") and @hasDecl(GPUCommandEncoderImpl, "deinitOwn")) @compileError("GPUCommandEncoderImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(GPUCommandEncoderImpl, "deinit")) return GPUCommandEncoderImpl.deinit(instance);
        if (comptime @hasDecl(GPUCommandEncoderImpl, "deinitOwn")) GPUCommandEncoderImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GPUCommandEncoder")) {
            if (comptime @hasDecl(impls.GPUCommandEncoder, "installHooks")) impls.GPUCommandEncoder.installHooks();
        }
    }

    pub const get_label = mixins.GPUObjectBase.get_label;
    pub const set_label = mixins.GPUObjectBase.set_label;

    pub fn call_finish(instance: *runtime.Instance, descriptor: webidl.Opt(GPUCommandBufferDescriptor)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_finish) @compileError("GPUCommandEncoderImpl declares no call_finish: GPUCommandEncoder.finish is not implemented");

        return try GPUCommandEncoderImpl.call_finish(instance, descriptor);
    }

    pub const call_popDebugGroup = mixins.GPUDebugCommandsMixin.call_popDebugGroup;

    pub const call_insertDebugMarker = mixins.GPUDebugCommandsMixin.call_insertDebugMarker;

    pub fn call_clearBuffer(instance: *runtime.Instance, buffer: *runtime.Instance, offset: webidl.Opt(GPUSize64), size: webidl.Opt(GPUSize64)) anyerror!void {
        if (comptime !implemented.call_clearBuffer) @compileError("GPUCommandEncoderImpl declares no call_clearBuffer: GPUCommandEncoder.clearBuffer is not implemented");

        return try GPUCommandEncoderImpl.call_clearBuffer(instance, buffer, offset, size);
    }

    pub fn call_resolveQuerySet(instance: *runtime.Instance, querySet: *runtime.Instance, firstQuery: GPUSize32, queryCount: GPUSize32, destination: *runtime.Instance, destinationOffset: GPUSize64) anyerror!void {
        if (comptime !implemented.call_resolveQuerySet) @compileError("GPUCommandEncoderImpl declares no call_resolveQuerySet: GPUCommandEncoder.resolveQuerySet is not implemented");

        return try GPUCommandEncoderImpl.call_resolveQuerySet(instance, querySet, firstQuery, queryCount, destination, destinationOffset);
    }

    pub fn call_copyTextureToBuffer(instance: *runtime.Instance, source: GPUTexelCopyTextureInfo, destination: GPUTexelCopyBufferInfo, copySize: GPUExtent3D) anyerror!void {
        if (comptime !implemented.call_copyTextureToBuffer) @compileError("GPUCommandEncoderImpl declares no call_copyTextureToBuffer: GPUCommandEncoder.copyTextureToBuffer is not implemented");

        return try GPUCommandEncoderImpl.call_copyTextureToBuffer(instance, source, destination, copySize);
    }

    pub fn call_beginComputePass(instance: *runtime.Instance, descriptor: webidl.Opt(GPUComputePassDescriptor)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_beginComputePass) @compileError("GPUCommandEncoderImpl declares no call_beginComputePass: GPUCommandEncoder.beginComputePass is not implemented");

        return try GPUCommandEncoderImpl.call_beginComputePass(instance, descriptor);
    }

    pub fn call_copyBufferToBuffer(instance: *runtime.Instance, source: *runtime.Instance, destination: *runtime.Instance, size: webidl.Opt(GPUSize64)) anyerror!void {
        if (comptime !implemented.call_copyBufferToBuffer) @compileError("GPUCommandEncoderImpl declares no call_copyBufferToBuffer: GPUCommandEncoder.copyBufferToBuffer is not implemented");

        return try GPUCommandEncoderImpl.call_copyBufferToBuffer(instance, source, destination, size);
    }

    pub fn call_copyBufferToTexture(instance: *runtime.Instance, source: GPUTexelCopyBufferInfo, destination: GPUTexelCopyTextureInfo, copySize: GPUExtent3D) anyerror!void {
        if (comptime !implemented.call_copyBufferToTexture) @compileError("GPUCommandEncoderImpl declares no call_copyBufferToTexture: GPUCommandEncoder.copyBufferToTexture is not implemented");

        return try GPUCommandEncoderImpl.call_copyBufferToTexture(instance, source, destination, copySize);
    }

    pub fn call_beginRenderPass(instance: *runtime.Instance, descriptor: GPURenderPassDescriptor) anyerror!*runtime.Instance {
        if (comptime !implemented.call_beginRenderPass) @compileError("GPUCommandEncoderImpl declares no call_beginRenderPass: GPUCommandEncoder.beginRenderPass is not implemented");

        return try GPUCommandEncoderImpl.call_beginRenderPass(instance, descriptor);
    }

    pub fn call_copyTextureToTexture(instance: *runtime.Instance, source: GPUTexelCopyTextureInfo, destination: GPUTexelCopyTextureInfo, copySize: GPUExtent3D) anyerror!void {
        if (comptime !implemented.call_copyTextureToTexture) @compileError("GPUCommandEncoderImpl declares no call_copyTextureToTexture: GPUCommandEncoder.copyTextureToTexture is not implemented");

        return try GPUCommandEncoderImpl.call_copyTextureToTexture(instance, source, destination, copySize);
    }

    pub const call_pushDebugGroup = mixins.GPUDebugCommandsMixin.call_pushDebugGroup;

    pub fn call_copyBufferToBuffer__1(instance: *runtime.Instance, source: *runtime.Instance, sourceOffset: GPUSize64, destination: *runtime.Instance, destinationOffset: GPUSize64, size: webidl.Opt(GPUSize64)) anyerror!void {
        if (comptime @hasDecl(GPUCommandEncoderImpl, "call_copyBufferToBuffer__1")) {
            return try GPUCommandEncoderImpl.call_copyBufferToBuffer__1(instance, source, sourceOffset, destination, destinationOffset, size);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "copyBufferToBuffer", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_copyBufferToBuffer", .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "GPUBuffer")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").GPUBuffer.State) } else .other)} }, .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "GPUBuffer")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").GPUBuffer.State) } else .other)} }, .{ .kinds = &.{.numeric}, .optionality = .optional } } },
            .{ .function = "call_copyBufferToBuffer__1", .implemented = @hasDecl(GPUCommandEncoderImpl, "call_copyBufferToBuffer__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "GPUBuffer")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").GPUBuffer.State) } else .other)} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "GPUBuffer")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").GPUBuffer.State) } else .other)} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric}, .optionality = .optional } } },
        } },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_clearBuffer", 0, "GPUBuffer" },
        .{ "call_resolveQuerySet", 0, "GPUQuerySet" },
        .{ "call_resolveQuerySet", 3, "GPUBuffer" },
        .{ "call_copyBufferToBuffer", 0, "GPUBuffer" },
        .{ "call_copyBufferToBuffer", 1, "GPUBuffer" },
        .{ "call_copyBufferToBuffer__1", 0, "GPUBuffer" },
        .{ "call_copyBufferToBuffer__1", 2, "GPUBuffer" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_label = mixins.GPUObjectBase.implemented.get_label,
        .set_label = mixins.GPUObjectBase.implemented.set_label,
        .call_finish = false, // GPUCommandEncoderImpl.call_finish is a NotImplemented stub
        .call_popDebugGroup = mixins.GPUDebugCommandsMixin.implemented.call_popDebugGroup,
        .call_insertDebugMarker = mixins.GPUDebugCommandsMixin.implemented.call_insertDebugMarker,
        .call_clearBuffer = false, // GPUCommandEncoderImpl.call_clearBuffer is a NotImplemented stub
        .call_resolveQuerySet = false, // GPUCommandEncoderImpl.call_resolveQuerySet is a NotImplemented stub
        .call_copyTextureToBuffer = false, // GPUCommandEncoderImpl.call_copyTextureToBuffer is a NotImplemented stub
        .call_beginComputePass = false, // GPUCommandEncoderImpl.call_beginComputePass is a NotImplemented stub
        .call_copyBufferToBuffer = webidl.exposure.overloadSet("GPUCommandEncoder", "copyBufferToBuffer", .{ false, @hasDecl(GPUCommandEncoderImpl, "call_copyBufferToBuffer__1") }),
        .call_copyBufferToTexture = false, // GPUCommandEncoderImpl.call_copyBufferToTexture is a NotImplemented stub
        .call_beginRenderPass = false, // GPUCommandEncoderImpl.call_beginRenderPass is a NotImplemented stub
        .call_copyTextureToTexture = false, // GPUCommandEncoderImpl.call_copyTextureToTexture is a NotImplemented stub
        .call_pushDebugGroup = mixins.GPUDebugCommandsMixin.implemented.call_pushDebugGroup,
    };
};
