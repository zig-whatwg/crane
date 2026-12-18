//! Generated from: webgpu.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUBindingCommandsMixinImpl = @import("impls").GPUBindingCommandsMixin;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AllowSharedBufferSource = @import("typedefs").AllowSharedBufferSource;
const GPUIndex32 = @import("typedefs").GPUIndex32;
const GPUSize64 = @import("typedefs").GPUSize64;
const GPUBindGroup = @import("interfaces").GPUBindGroup;
const GPUBufferDynamicOffset = @import("typedefs").GPUBufferDynamicOffset;
const GPUSize32 = @import("typedefs").GPUSize32;

pub const GPUBindingCommandsMixin = struct {
    pub const Meta = struct {
        pub const name = "GPUBindingCommandsMixin";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("GPUBindingCommandsMixin", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "setBindGroup", "call_setBindGroup", 2 },
            .{ "setImmediates", "call_setImmediates", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "setBindGroup",
            "setImmediates",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GPUBindingCommandsMixin", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GPUBindingCommandsMixin", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GPUBindingCommandsMixinImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GPUBindingCommandsMixin")) {
            if (comptime @hasDecl(impls.GPUBindingCommandsMixin, "installHooks")) impls.GPUBindingCommandsMixin.installHooks();
        }
    }

    pub fn call_setImmediates(instance: *runtime.Instance, rangeOffset: GPUSize32, data: AllowSharedBufferSource, dataOffset: webidl.Opt(GPUSize64), dataSize: webidl.Opt(GPUSize64)) anyerror!void {
        if (comptime !implemented.call_setImmediates) @compileError("GPUBindingCommandsMixinImpl declares no call_setImmediates: GPUBindingCommandsMixin.setImmediates is not implemented");

        return try GPUBindingCommandsMixinImpl.call_setImmediates(instance, rangeOffset, data, dataOffset, dataSize);
    }

    pub fn call_setBindGroup(instance: *runtime.Instance, index: GPUIndex32, bindGroup: ?*runtime.Instance, dynamicOffsets: webidl.Opt([]const GPUBufferDynamicOffset)) anyerror!void {
        if (comptime !implemented.call_setBindGroup) @compileError("GPUBindingCommandsMixinImpl declares no call_setBindGroup: GPUBindingCommandsMixin.setBindGroup is not implemented");

        return try GPUBindingCommandsMixinImpl.call_setBindGroup(instance, index, bindGroup, dynamicOffsets);
    }

    pub fn call_setBindGroup__1(instance: *runtime.Instance, index: GPUIndex32, bindGroup: ?*runtime.Instance, dynamicOffsetsData: runtime.JSValue, dynamicOffsetsDataStart: GPUSize64, dynamicOffsetsDataLength: GPUSize32) anyerror!void {
        if (comptime @hasDecl(GPUBindingCommandsMixinImpl, "call_setBindGroup__1")) {
            return try GPUBindingCommandsMixinImpl.call_setBindGroup__1(instance, index, bindGroup, dynamicOffsetsData, dynamicOffsetsDataStart, dynamicOffsetsDataLength);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "setBindGroup", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_setBindGroup", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "GPUBindGroup")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").GPUBindGroup.State) } else .other)}, .nullable = true }, .{ .kinds = &.{.sequence}, .optionality = .optional } } },
            .{ .function = "call_setBindGroup__1", .implemented = @hasDecl(GPUBindingCommandsMixinImpl, "call_setBindGroup__1"), .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "GPUBindGroup")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").GPUBindGroup.State) } else .other)}, .nullable = true }, .{ .kinds = &.{.{ .typed_array = "Uint32Array" }} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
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
        .{ "call_setBindGroup", 1, "GPUBindGroup" },
        .{ "call_setBindGroup__1", 1, "GPUBindGroup" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_setImmediates = false, // GPUBindingCommandsMixinImpl.call_setImmediates is a NotImplemented stub
        .call_setBindGroup = webidl.exposure.overloadSet("GPUBindingCommandsMixin", "setBindGroup", .{ false, @hasDecl(GPUBindingCommandsMixinImpl, "call_setBindGroup__1") }),
    };
};
