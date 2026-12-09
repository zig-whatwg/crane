//! Fixture mixin impl for tests/codegen/expose1_implemented_members_test.zig
//! (GH #216): codegen reads it, never compiles it.
const runtime = @import("runtime");

pub fn get_depth(instance: *runtime.Instance) anyerror!i32 {
    _ = instance;
    return error.NotImplemented;
}

pub fn get_lining(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return runtime.DOMString.initEmpty();
}

pub fn set_lining(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    _ = instance;
    _ = value;
}

pub fn call_empty(instance: *runtime.Instance) anyerror!void {
    _ = instance;
}
