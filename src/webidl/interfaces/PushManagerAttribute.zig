//! Generated from: push-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PushManagerAttributeImpl = @import("impls").PushManagerAttribute;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PushManager = @import("interfaces").PushManager;

pub const PushManagerAttribute = struct {
    pub const Meta = struct {
        pub const name = "PushManagerAttribute";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PushManagerAttribute", implemented, .{
            .{ "pushManager", "get_pushManager", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PushManagerAttribute", implemented, .{
            .{ "pushManager", "get_pushManager", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PushManagerAttribute", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PushManagerAttributeImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PushManagerAttribute")) {
            if (comptime @hasDecl(impls.PushManagerAttribute, "installHooks")) impls.PushManagerAttribute.installHooks();
        }
    }

    pub fn get_pushManager(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_pushManager) @compileError("PushManagerAttributeImpl declares no get_pushManager: PushManagerAttribute.pushManager is not implemented");
        return try PushManagerAttributeImpl.get_pushManager(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_pushManager = false, // PushManagerAttributeImpl.get_pushManager is a NotImplemented stub
    };
};
