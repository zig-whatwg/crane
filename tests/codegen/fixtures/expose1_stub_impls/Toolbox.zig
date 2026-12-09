//! Fixture namespace impl for tests/codegen/expose1_implemented_members_test.zig
//! (GH #216): codegen reads it, never compiles it.
const runtime = @import("runtime");

pub fn call_hammer(ctx: runtime.Context, times: i32) anyerror!void {
    _ = ctx;
    _ = times;
    return error.NotImplemented;
}
