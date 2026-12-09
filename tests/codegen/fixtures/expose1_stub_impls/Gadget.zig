//! Fixture impl for tests/codegen/expose1_implemented_members_test.zig (GH
//! #216): codegen reads it, never compiles it. Its whole-body
//! NotImplemented stubs are not implemented, so their members are not
//! exposed; the rest are.
const runtime = @import("runtime");

/// Implemented - but its setter is a stub, so `label` is hidden whole.
pub fn get_label(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return runtime.DOMString.initEmpty();
}

pub fn set_label(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    _ = instance;
    _ = value;
    return error.NotImplemented;
}

pub fn get_size(instance: *runtime.Instance) anyerror!i32 {
    _ = instance;
    return error.NotImplemented;
}

/// An event handler's stub: HTML's own steps run instead.
pub fn get_onping(instance: *runtime.Instance) anyerror!?runtime.JSValue {
    _ = instance;
    return error.NotImplemented;
}

pub fn call_spin(instance: *runtime.Instance) anyerror!void {
    _ = instance;
}

pub fn call_twist(instance: *runtime.Instance, turns: i32) anyerror!void {
    _ = instance;
    _ = turns;
}

pub fn call_twist__1(instance: *runtime.Instance, how: runtime.DOMString) anyerror!void {
    _ = instance;
    _ = how;
    return error.NotImplemented;
}

pub fn call_static_reset(instance: *runtime.Instance) anyerror!void {
    _ = instance;
    return error.NotImplemented;
}

pub fn get_static_count(instance: *runtime.Instance) anyerror!i32 {
    _ = instance;
    return 0;
}

pub fn serialize(instance: *runtime.Instance) anyerror!runtime.USVString {
    _ = instance;
    return "";
}

pub fn call_constructor(instance: *runtime.Instance, name: runtime.DOMString) !void {
    _ = instance;
    _ = name;
    return error.NotImplemented;
}
