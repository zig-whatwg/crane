//! Generated from: webgpu.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPURenderBundleEncoderImpl = @import("impls").GPURenderBundleEncoder;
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
const GPURenderPipeline = @import("interfaces").GPURenderPipeline;
const GPUBufferDynamicOffset = @import("typedefs").GPUBufferDynamicOffset;
const GPURenderBundle = @import("interfaces").GPURenderBundle;
const GPUSize32 = @import("typedefs").GPUSize32;
const GPUIndexFormat = @import("enums").GPUIndexFormat;
const USVString = @import("typedefs").USVString;
const GPUBuffer = @import("interfaces").GPUBuffer;
const GPUSize64 = @import("typedefs").GPUSize64;
const GPUBindGroup = @import("interfaces").GPUBindGroup;
const GPUSignedOffset32 = @import("typedefs").GPUSignedOffset32;
const GPURenderBundleDescriptor = @import("dictionaries").GPURenderBundleDescriptor;

pub const GPURenderBundleEncoder = struct {
    pub const Meta = struct {
        pub const name = "GPURenderBundleEncoder";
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
        pub const properties = webidl.exposure.attributes("GPURenderBundleEncoder", implemented, .{
            .{ "label", "get_label", "set_label" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "finish", "call_finish", 0 },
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
            "finish",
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
        pub const eager_properties = webidl.exposure.attributes("GPURenderBundleEncoder", implemented, .{
            .{ "label", "get_label", "set_label" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GPURenderBundleEncoder", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GPURenderBundleEncoderImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_label = if (implemented.get_label) &get_label else null,

        .set_label = if (implemented.set_label) &set_label else null,

        .call_draw = if (implemented.call_draw) &call_draw else null,
        .call_drawIndexed = if (implemented.call_drawIndexed) &call_drawIndexed else null,
        .call_drawIndexedIndirect = if (implemented.call_drawIndexedIndirect) &call_drawIndexedIndirect else null,
        .call_drawIndirect = if (implemented.call_drawIndirect) &call_drawIndirect else null,
        .call_finish = if (implemented.call_finish) &call_finish else null,
        .call_insertDebugMarker = if (implemented.call_insertDebugMarker) &call_insertDebugMarker else null,
        .call_popDebugGroup = if (implemented.call_popDebugGroup) &call_popDebugGroup else null,
        .call_pushDebugGroup = if (implemented.call_pushDebugGroup) &call_pushDebugGroup else null,
        .call_setBindGroup = if (implemented.call_setBindGroup) &call_setBindGroup else null,
        .call_setImmediates = if (implemented.call_setImmediates) &call_setImmediates else null,
        .call_setIndexBuffer = if (implemented.call_setIndexBuffer) &call_setIndexBuffer else null,
        .call_setPipeline = if (implemented.call_setPipeline) &call_setPipeline else null,
        .call_setVertexBuffer = if (implemented.call_setVertexBuffer) &call_setVertexBuffer else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("GPURenderBundleEncoder has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(GPURenderBundleEncoderImpl, "init") and @hasDecl(GPURenderBundleEncoderImpl, "initOwn")) @compileError("GPURenderBundleEncoderImpl defines both init and initOwn");
        if (comptime @hasDecl(GPURenderBundleEncoderImpl, "init")) return GPURenderBundleEncoderImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(GPURenderBundleEncoderImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try GPURenderBundleEncoderImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(GPURenderBundleEncoderImpl, "init")) return false;
        if (comptime @hasDecl(GPURenderBundleEncoderImpl, "construction_args")) {
            inline for (GPURenderBundleEncoderImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(GPURenderBundleEncoderImpl, "deinit") and @hasDecl(GPURenderBundleEncoderImpl, "deinitOwn")) @compileError("GPURenderBundleEncoderImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(GPURenderBundleEncoderImpl, "deinit")) return GPURenderBundleEncoderImpl.deinit(instance);
        if (comptime @hasDecl(GPURenderBundleEncoderImpl, "deinitOwn")) GPURenderBundleEncoderImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GPURenderBundleEncoder")) {
            if (comptime @hasDecl(impls.GPURenderBundleEncoder, "installHooks")) impls.GPURenderBundleEncoder.installHooks();
        }
    }

    pub const get_label = mixins.GPUObjectBase.get_label;
    pub const set_label = mixins.GPUObjectBase.set_label;

    pub fn call_finish(instance: *runtime.Instance, descriptor: webidl.Opt(GPURenderBundleDescriptor)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_finish) @compileError("GPURenderBundleEncoderImpl declares no call_finish: GPURenderBundleEncoder.finish is not implemented");

        return try GPURenderBundleEncoderImpl.call_finish(instance, descriptor);
    }

    pub const call_setVertexBuffer = mixins.GPURenderCommandsMixin.call_setVertexBuffer;

    pub const call_setIndexBuffer = mixins.GPURenderCommandsMixin.call_setIndexBuffer;

    pub const call_drawIndexedIndirect = mixins.GPURenderCommandsMixin.call_drawIndexedIndirect;

    pub const call_drawIndexed = mixins.GPURenderCommandsMixin.call_drawIndexed;

    pub const call_insertDebugMarker = mixins.GPUDebugCommandsMixin.call_insertDebugMarker;

    pub const call_drawIndirect = mixins.GPURenderCommandsMixin.call_drawIndirect;

    pub const call_popDebugGroup = mixins.GPUDebugCommandsMixin.call_popDebugGroup;

    pub const call_setBindGroup = mixins.GPUBindingCommandsMixin.call_setBindGroup;

    pub const call_setImmediates = mixins.GPUBindingCommandsMixin.call_setImmediates;

    pub const call_draw = mixins.GPURenderCommandsMixin.call_draw;

    pub const call_pushDebugGroup = mixins.GPUDebugCommandsMixin.call_pushDebugGroup;

    pub const call_setPipeline = mixins.GPURenderCommandsMixin.call_setPipeline;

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

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_setBindGroup", 0b100 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_setVertexBuffer", 1, "GPUBuffer" },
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
        .call_finish = false, // GPURenderBundleEncoderImpl.call_finish is a NotImplemented stub
        .call_setVertexBuffer = mixins.GPURenderCommandsMixin.implemented.call_setVertexBuffer,
        .call_setIndexBuffer = mixins.GPURenderCommandsMixin.implemented.call_setIndexBuffer,
        .call_drawIndexedIndirect = mixins.GPURenderCommandsMixin.implemented.call_drawIndexedIndirect,
        .call_drawIndexed = mixins.GPURenderCommandsMixin.implemented.call_drawIndexed,
        .call_insertDebugMarker = mixins.GPUDebugCommandsMixin.implemented.call_insertDebugMarker,
        .call_drawIndirect = mixins.GPURenderCommandsMixin.implemented.call_drawIndirect,
        .call_popDebugGroup = mixins.GPUDebugCommandsMixin.implemented.call_popDebugGroup,
        .call_setBindGroup = mixins.GPUBindingCommandsMixin.implemented.call_setBindGroup,
        .call_setImmediates = mixins.GPUBindingCommandsMixin.implemented.call_setImmediates,
        .call_draw = mixins.GPURenderCommandsMixin.implemented.call_draw,
        .call_pushDebugGroup = mixins.GPUDebugCommandsMixin.implemented.call_pushDebugGroup,
        .call_setPipeline = mixins.GPURenderCommandsMixin.implemented.call_setPipeline,
    };
};
