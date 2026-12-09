//! WebIDL namespace: GPUBufferUsage
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUBufferUsage_impl = @import("impls").GPUBufferUsage;

pub const GPUBufferUsage = struct {
    pub const Meta = struct {
        pub const name = "GPUBufferUsage";
        pub const is_namespace = true;
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "SecureContext" },
        };
        pub const BaseType = null;
        pub const MixinTypes = &.{};

        /// Method binding hints (JS name, Zig function name, WebIDL length),
        /// only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        pub const has_constructor = false;
        pub const properties = .{};
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each operation's impl function exists. An operation is exposed if and
    /// only if it does: Meta.methods keeps only these rows (webidl.exposure).
    pub const implemented = .{};

    pub const State = struct {};
};
