//! Generated from: webgpu.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPURenderPassEncoderImpl = @import("impls").GPURenderPassEncoder;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GPUObjectBase = @import("mixins").GPUObjectBase;
const GPUCommandsMixin = @import("mixins").GPUCommandsMixin;
const GPUDebugCommandsMixin = @import("mixins").GPUDebugCommandsMixin;
const GPUBindingCommandsMixin = @import("mixins").GPUBindingCommandsMixin;
const GPURenderCommandsMixin = @import("mixins").GPURenderCommandsMixin;
const AllowSharedBufferSource = @import("typedefs").AllowSharedBufferSource;
const GPUIndex32 = @import("typedefs").GPUIndex32;
const GPUIntegerCoordinate = @import("typedefs").GPUIntegerCoordinate;
const GPUStencilValue = @import("typedefs").GPUStencilValue;
const GPUSize32 = @import("typedefs").GPUSize32;
const GPURenderBundle = @import("interfaces").GPURenderBundle;
const GPUBufferDynamicOffset = @import("typedefs").GPUBufferDynamicOffset;
const GPURenderPipeline = @import("interfaces").GPURenderPipeline;
const USVString = @import("typedefs").USVString;
const GPUIndexFormat = @import("enums").GPUIndexFormat;
const GPUBuffer = @import("interfaces").GPUBuffer;
const GPUSize64 = @import("typedefs").GPUSize64;
const GPUBindGroup = @import("interfaces").GPUBindGroup;
const GPUSignedOffset32 = @import("typedefs").GPUSignedOffset32;
const GPUColor = @import("typedefs").GPUColor;

pub const GPURenderPassEncoder = struct {
    pub const Meta = struct {
        pub const name = "GPURenderPassEncoder";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            GPUObjectBase,
            GPUCommandsMixin,
            GPUDebugCommandsMixin,
            GPUBindingCommandsMixin,
            GPURenderCommandsMixin,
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
        pub const properties = webidl.exposure.attributes("GPURenderPassEncoder", implemented, .{
            .{ "label", "get_label", "set_label" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "setViewport", "call_setViewport", 6 },
            .{ "setScissorRect", "call_setScissorRect", 4 },
            .{ "setBlendConstant", "call_setBlendConstant", 1 },
            .{ "setStencilReference", "call_setStencilReference", 1 },
            .{ "beginOcclusionQuery", "call_beginOcclusionQuery", 1 },
            .{ "endOcclusionQuery", "call_endOcclusionQuery", 0 },
            .{ "executeBundles", "call_executeBundles", 1 },
            .{ "end", "call_end", 0 },
            .{ "pushDebugGroup", "call_pushDebugGroup", 1 },
            .{ "popDebugGroup", "call_popDebugGroup", 0 },
            .{ "insertDebugMarker", "call_insertDebugMarker", 1 },
            .{ "setBindGroup", "call_setBindGroup", 2 },
            .{ "setImmediates", "call_setImmediates", 2 },
            .{ "setPipeline", "call_setPipeline", 1 },
            .{ "setIndexBuffer", "call_setIndexBuffer", 2 },
            .{ "setVertexBuffer", "call_setVertexBuffer", 2 },
            .{ "draw", "call_draw", 1 },
            .{ "drawIndexed", "call_drawIndexed", 1 },
            .{ "drawIndirect", "call_drawIndirect", 2 },
            .{ "drawIndexedIndirect", "call_drawIndexedIndirect", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "setViewport",
            "setScissorRect",
            "setBlendConstant",
            "setStencilReference",
            "beginOcclusionQuery",
            "endOcclusionQuery",
            "executeBundles",
            "end",
            "pushDebugGroup",
            "popDebugGroup",
            "insertDebugMarker",
            "setBindGroup",
            "setImmediates",
            "setPipeline",
            "setIndexBuffer",
            "setVertexBuffer",
            "draw",
            "drawIndexed",
            "drawIndirect",
            "drawIndexedIndirect",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GPURenderPassEncoder", implemented, .{
            .{ "label", "get_label", "set_label" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GPURenderPassEncoder", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GPURenderPassEncoderImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_label = if (implemented.get_label) &get_label else null,

        .set_label = if (implemented.set_label) &set_label else null,

        .call_beginOcclusionQuery = if (implemented.call_beginOcclusionQuery) &call_beginOcclusionQuery else null,
        .call_draw = if (implemented.call_draw) &call_draw else null,
        .call_drawIndexed = if (implemented.call_drawIndexed) &call_drawIndexed else null,
        .call_drawIndexedIndirect = if (implemented.call_drawIndexedIndirect) &call_drawIndexedIndirect else null,
        .call_drawIndirect = if (implemented.call_drawIndirect) &call_drawIndirect else null,
        .call_end = if (implemented.call_end) &call_end else null,
        .call_endOcclusionQuery = if (implemented.call_endOcclusionQuery) &call_endOcclusionQuery else null,
        .call_executeBundles = if (implemented.call_executeBundles) &call_executeBundles else null,
        .call_insertDebugMarker = if (implemented.call_insertDebugMarker) &call_insertDebugMarker else null,
        .call_popDebugGroup = if (implemented.call_popDebugGroup) &call_popDebugGroup else null,
        .call_pushDebugGroup = if (implemented.call_pushDebugGroup) &call_pushDebugGroup else null,
        .call_setBindGroup = if (implemented.call_setBindGroup) &call_setBindGroup else null,
        .call_setBlendConstant = if (implemented.call_setBlendConstant) &call_setBlendConstant else null,
        .call_setImmediates = if (implemented.call_setImmediates) &call_setImmediates else null,
        .call_setIndexBuffer = if (implemented.call_setIndexBuffer) &call_setIndexBuffer else null,
        .call_setPipeline = if (implemented.call_setPipeline) &call_setPipeline else null,
        .call_setScissorRect = if (implemented.call_setScissorRect) &call_setScissorRect else null,
        .call_setStencilReference = if (implemented.call_setStencilReference) &call_setStencilReference else null,
        .call_setVertexBuffer = if (implemented.call_setVertexBuffer) &call_setVertexBuffer else null,
        .call_setViewport = if (implemented.call_setViewport) &call_setViewport else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("GPURenderPassEncoder has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(GPURenderPassEncoderImpl, "init") and @hasDecl(GPURenderPassEncoderImpl, "initOwn")) @compileError("GPURenderPassEncoderImpl defines both init and initOwn");
        if (comptime @hasDecl(GPURenderPassEncoderImpl, "init")) return GPURenderPassEncoderImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(GPURenderPassEncoderImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try GPURenderPassEncoderImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(GPURenderPassEncoderImpl, "init")) return false;
        if (comptime @hasDecl(GPURenderPassEncoderImpl, "construction_args")) {
            inline for (GPURenderPassEncoderImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(GPURenderPassEncoderImpl, "deinit") and @hasDecl(GPURenderPassEncoderImpl, "deinitOwn")) @compileError("GPURenderPassEncoderImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(GPURenderPassEncoderImpl, "deinit")) return GPURenderPassEncoderImpl.deinit(instance);
        if (comptime @hasDecl(GPURenderPassEncoderImpl, "deinitOwn")) GPURenderPassEncoderImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GPURenderPassEncoder")) {
            if (comptime @hasDecl(impls.GPURenderPassEncoder, "installHooks")) impls.GPURenderPassEncoder.installHooks();
        }
    }

    pub const get_label = mixins.GPUObjectBase.get_label;
    pub const set_label = mixins.GPUObjectBase.set_label;

    pub const call_setVertexBuffer = mixins.GPURenderCommandsMixin.call_setVertexBuffer;

    pub fn call_endOcclusionQuery(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_endOcclusionQuery) @compileError("GPURenderPassEncoderImpl declares no call_endOcclusionQuery: GPURenderPassEncoder.endOcclusionQuery is not implemented");
        return try GPURenderPassEncoderImpl.call_endOcclusionQuery(instance);
    }

    pub fn call_executeBundles(instance: *runtime.Instance, bundles: []const *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_executeBundles) @compileError("GPURenderPassEncoderImpl declares no call_executeBundles: GPURenderPassEncoder.executeBundles is not implemented");

        return try GPURenderPassEncoderImpl.call_executeBundles(instance, bundles);
    }

    pub fn call_setScissorRect(instance: *runtime.Instance, x: GPUIntegerCoordinate, y: GPUIntegerCoordinate, width: GPUIntegerCoordinate, height: GPUIntegerCoordinate) anyerror!void {
        if (comptime !implemented.call_setScissorRect) @compileError("GPURenderPassEncoderImpl declares no call_setScissorRect: GPURenderPassEncoder.setScissorRect is not implemented");

        return try GPURenderPassEncoderImpl.call_setScissorRect(instance, x, y, width, height);
    }

    pub const call_setIndexBuffer = mixins.GPURenderCommandsMixin.call_setIndexBuffer;

    pub const call_drawIndexedIndirect = mixins.GPURenderCommandsMixin.call_drawIndexedIndirect;

    pub fn call_setBlendConstant(instance: *runtime.Instance, color: GPUColor) anyerror!void {
        if (comptime !implemented.call_setBlendConstant) @compileError("GPURenderPassEncoderImpl declares no call_setBlendConstant: GPURenderPassEncoder.setBlendConstant is not implemented");

        return try GPURenderPassEncoderImpl.call_setBlendConstant(instance, color);
    }

    pub const call_insertDebugMarker = mixins.GPUDebugCommandsMixin.call_insertDebugMarker;

    pub const call_drawIndexed = mixins.GPURenderCommandsMixin.call_drawIndexed;

    pub const call_drawIndirect = mixins.GPURenderCommandsMixin.call_drawIndirect;

    pub const call_popDebugGroup = mixins.GPUDebugCommandsMixin.call_popDebugGroup;

    pub fn call_setStencilReference(instance: *runtime.Instance, reference: GPUStencilValue) anyerror!void {
        if (comptime !implemented.call_setStencilReference) @compileError("GPURenderPassEncoderImpl declares no call_setStencilReference: GPURenderPassEncoder.setStencilReference is not implemented");

        return try GPURenderPassEncoderImpl.call_setStencilReference(instance, reference);
    }

    pub fn call_beginOcclusionQuery(instance: *runtime.Instance, queryIndex: GPUSize32) anyerror!void {
        if (comptime !implemented.call_beginOcclusionQuery) @compileError("GPURenderPassEncoderImpl declares no call_beginOcclusionQuery: GPURenderPassEncoder.beginOcclusionQuery is not implemented");

        return try GPURenderPassEncoderImpl.call_beginOcclusionQuery(instance, queryIndex);
    }

    pub const call_setBindGroup = mixins.GPUBindingCommandsMixin.call_setBindGroup;

    pub fn call_setViewport(instance: *runtime.Instance, x: f32, y: f32, width: f32, height: f32, minDepth: f32, maxDepth: f32) anyerror!void {
        if (comptime !implemented.call_setViewport) @compileError("GPURenderPassEncoderImpl declares no call_setViewport: GPURenderPassEncoder.setViewport is not implemented");

        return try GPURenderPassEncoderImpl.call_setViewport(instance, x, y, width, height, minDepth, maxDepth);
    }

    pub const call_setImmediates = mixins.GPUBindingCommandsMixin.call_setImmediates;

    pub const call_draw = mixins.GPURenderCommandsMixin.call_draw;

    pub const call_pushDebugGroup = mixins.GPUDebugCommandsMixin.call_pushDebugGroup;

    pub const call_setPipeline = mixins.GPURenderCommandsMixin.call_setPipeline;

    pub fn call_end(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_end) @compileError("GPURenderPassEncoderImpl declares no call_end: GPURenderPassEncoder.end is not implemented");
        return try GPURenderPassEncoderImpl.call_end(instance);
    }

    pub const call_setBindGroup__1 = mixins.GPUBindingCommandsMixin.call_setBindGroup__1;

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "setBindGroup", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_setBindGroup", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "GPUBindGroup")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").GPUBindGroup.State) } else .other)}, .nullable = true }, .{ .kinds = &.{.sequence}, .optionality = .optional } } },
            .{ .function = "call_setBindGroup__1", .implemented = @hasDecl(@import("impls").GPUBindingCommandsMixin, "call_setBindGroup__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "GPUBindGroup")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").GPUBindGroup.State) } else .other)}, .nullable = true }, .{ .kinds = &.{.{ .typed_array = "Uint32Array" }} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
        } },
    };

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "call_setViewport", 0b111111 },
    };

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_executeBundles", 0b1 },
        .{ "call_setBindGroup", 0b100 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_setVertexBuffer", 1, "GPUBuffer" },
        .{ "call_executeBundles", 0, "GPURenderBundle" },
        .{ "call_setIndexBuffer", 0, "GPUBuffer" },
        .{ "call_drawIndexedIndirect", 0, "GPUBuffer" },
        .{ "call_drawIndirect", 0, "GPUBuffer" },
        .{ "call_setBindGroup", 1, "GPUBindGroup" },
        .{ "call_setBindGroup__1", 1, "GPUBindGroup" },
        .{ "call_setPipeline", 0, "GPURenderPipeline" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_label = mixins.GPUObjectBase.implemented.get_label,
        .set_label = mixins.GPUObjectBase.implemented.set_label,
        .call_setVertexBuffer = mixins.GPURenderCommandsMixin.implemented.call_setVertexBuffer,
        .call_endOcclusionQuery = false, // GPURenderPassEncoderImpl.call_endOcclusionQuery is a NotImplemented stub
        .call_executeBundles = false, // GPURenderPassEncoderImpl.call_executeBundles is a NotImplemented stub
        .call_setScissorRect = false, // GPURenderPassEncoderImpl.call_setScissorRect is a NotImplemented stub
        .call_setIndexBuffer = mixins.GPURenderCommandsMixin.implemented.call_setIndexBuffer,
        .call_drawIndexedIndirect = mixins.GPURenderCommandsMixin.implemented.call_drawIndexedIndirect,
        .call_setBlendConstant = false, // GPURenderPassEncoderImpl.call_setBlendConstant is a NotImplemented stub
        .call_insertDebugMarker = mixins.GPUDebugCommandsMixin.implemented.call_insertDebugMarker,
        .call_drawIndexed = mixins.GPURenderCommandsMixin.implemented.call_drawIndexed,
        .call_drawIndirect = mixins.GPURenderCommandsMixin.implemented.call_drawIndirect,
        .call_popDebugGroup = mixins.GPUDebugCommandsMixin.implemented.call_popDebugGroup,
        .call_setStencilReference = false, // GPURenderPassEncoderImpl.call_setStencilReference is a NotImplemented stub
        .call_beginOcclusionQuery = false, // GPURenderPassEncoderImpl.call_beginOcclusionQuery is a NotImplemented stub
        .call_setBindGroup = mixins.GPUBindingCommandsMixin.implemented.call_setBindGroup,
        .call_setViewport = false, // GPURenderPassEncoderImpl.call_setViewport is a NotImplemented stub
        .call_setImmediates = mixins.GPUBindingCommandsMixin.implemented.call_setImmediates,
        .call_draw = mixins.GPURenderCommandsMixin.implemented.call_draw,
        .call_pushDebugGroup = mixins.GPUDebugCommandsMixin.implemented.call_pushDebugGroup,
        .call_setPipeline = mixins.GPURenderCommandsMixin.implemented.call_setPipeline,
        .call_end = false, // GPURenderPassEncoderImpl.call_end is a NotImplemented stub
    };
};
