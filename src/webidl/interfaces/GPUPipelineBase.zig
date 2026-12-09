//! Generated from: webgpu.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUPipelineBaseImpl = @import("impls").GPUPipelineBase;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GPUBindGroupLayout = @import("interfaces").GPUBindGroupLayout;

pub const GPUPipelineBase = struct {
    pub const Meta = struct {
        pub const name = "GPUPipelineBase";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("GPUPipelineBase", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getBindGroupLayout", "call_getBindGroupLayout", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getBindGroupLayout",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GPUPipelineBase", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GPUPipelineBase", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GPUPipelineBaseImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GPUPipelineBase")) {
            if (comptime @hasDecl(impls.GPUPipelineBase, "installHooks")) impls.GPUPipelineBase.installHooks();
        }
    }

    /// Extended attributes: [NewObject]
    pub fn call_getBindGroupLayout(instance: *runtime.Instance, index: u32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getBindGroupLayout) @compileError("GPUPipelineBaseImpl declares no call_getBindGroupLayout: GPUPipelineBase.getBindGroupLayout is not implemented");
        // [NewObject] - Caller owns the returned object

        return try GPUPipelineBaseImpl.call_getBindGroupLayout(instance, index);
    }

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_getBindGroupLayout",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_getBindGroupLayout = false, // GPUPipelineBaseImpl.call_getBindGroupLayout is a NotImplemented stub
    };
};
