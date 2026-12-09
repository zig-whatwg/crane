//! Generated from: webgpu.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUDebugCommandsMixinImpl = @import("impls").GPUDebugCommandsMixin;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const USVString = @import("typedefs").USVString;

pub const GPUDebugCommandsMixin = struct {
    pub const Meta = struct {
        pub const name = "GPUDebugCommandsMixin";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("GPUDebugCommandsMixin", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "pushDebugGroup", "call_pushDebugGroup", 1 },
            .{ "popDebugGroup", "call_popDebugGroup", 0 },
            .{ "insertDebugMarker", "call_insertDebugMarker", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "pushDebugGroup",
            "popDebugGroup",
            "insertDebugMarker",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GPUDebugCommandsMixin", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GPUDebugCommandsMixin", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GPUDebugCommandsMixinImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GPUDebugCommandsMixin")) {
            if (comptime @hasDecl(impls.GPUDebugCommandsMixin, "installHooks")) impls.GPUDebugCommandsMixin.installHooks();
        }
    }

    pub fn call_insertDebugMarker(instance: *runtime.Instance, markerLabel: runtime.USVString) anyerror!void {
        if (comptime !implemented.call_insertDebugMarker) @compileError("GPUDebugCommandsMixinImpl declares no call_insertDebugMarker: GPUDebugCommandsMixin.insertDebugMarker is not implemented");

        return try GPUDebugCommandsMixinImpl.call_insertDebugMarker(instance, markerLabel);
    }

    pub fn call_pushDebugGroup(instance: *runtime.Instance, groupLabel: runtime.USVString) anyerror!void {
        if (comptime !implemented.call_pushDebugGroup) @compileError("GPUDebugCommandsMixinImpl declares no call_pushDebugGroup: GPUDebugCommandsMixin.pushDebugGroup is not implemented");

        return try GPUDebugCommandsMixinImpl.call_pushDebugGroup(instance, groupLabel);
    }

    pub fn call_popDebugGroup(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_popDebugGroup) @compileError("GPUDebugCommandsMixinImpl declares no call_popDebugGroup: GPUDebugCommandsMixin.popDebugGroup is not implemented");
        return try GPUDebugCommandsMixinImpl.call_popDebugGroup(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_insertDebugMarker = false, // GPUDebugCommandsMixinImpl.call_insertDebugMarker is a NotImplemented stub
        .call_pushDebugGroup = false, // GPUDebugCommandsMixinImpl.call_pushDebugGroup is a NotImplemented stub
        .call_popDebugGroup = false, // GPUDebugCommandsMixinImpl.call_popDebugGroup is a NotImplemented stub
    };
};
