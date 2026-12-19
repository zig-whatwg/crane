//! WebIDL namespace: TestUtils
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const TestUtils_impl = @import("impls").TestUtils;

pub const TestUtils = struct {
    pub const Meta = struct {
        pub const name = "TestUtils";
        pub const is_namespace = true;
        /// A testing API (codegen testing_specs.zig): installed only in a
        /// realm whose Browser enables them (BrowserConfig.enable_test_utils).
        pub const testing_only = true;
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };
        pub const BaseType = null;
        pub const MixinTypes = &.{};

        /// Method binding hints (JS name, Zig function name, WebIDL length),
        /// only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "gc", "call_gc", 0 },
        });

        pub const has_constructor = false;
        pub const properties = .{};
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each operation's impl function exists. An operation is exposed if and
    /// only if it does: Meta.methods keeps only these rows (webidl.exposure).
    pub const implemented = .{
        .call_gc = @hasDecl(TestUtils_impl, "call_gc"),
    };

    pub const State = struct {};

    pub fn call_gc(ctx: runtime.Context) anyerror!runtime.JSValue {
        if (comptime !implemented.call_gc) @compileError("TestUtils_impl declares no call_gc: TestUtils.gc is not implemented");
        return try TestUtils_impl.call_gc(ctx);
    }
};
