//! Generated from: storage-buckets.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorStorageBucketsImpl = @import("impls").NavigatorStorageBuckets;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const StorageBucketManager = @import("interfaces").StorageBucketManager;

pub const NavigatorStorageBuckets = struct {
    pub const Meta = struct {
        pub const name = "NavigatorStorageBuckets";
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
        pub const properties = webidl.exposure.attributes("NavigatorStorageBuckets", implemented, .{
            .{ "storageBuckets", "get_storageBuckets", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("NavigatorStorageBuckets", implemented, .{
            .{ "storageBuckets", "get_storageBuckets", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("NavigatorStorageBuckets", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_storageBuckets: ?*runtime.Instance = null,
            _internal: ?*NavigatorStorageBucketsImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "NavigatorStorageBuckets")) {
            if (comptime @hasDecl(impls.NavigatorStorageBuckets, "installHooks")) impls.NavigatorStorageBuckets.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_storageBuckets(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_storageBuckets) @compileError("NavigatorStorageBucketsImpl declares no get_storageBuckets: NavigatorStorageBuckets.storageBuckets is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_storageBuckets) |cached| {
            return cached;
        }
        const value = try NavigatorStorageBucketsImpl.get_storageBuckets(instance);
        try @import("dom").same_object_cache.made(instance, value, "storageBuckets", .impl_keeps);
        state.own.cached_storageBuckets = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_storageBuckets = false, // NavigatorStorageBucketsImpl.get_storageBuckets is a NotImplemented stub
    };
};
