//! A value another world reads is structured-cloned NOT for storage (lane
//! stateser1, queue 145): a CustomEvent's detail made in the page's main
//! world and read by a listener of an isolated world crosses through the V8
//! adapter's acrossWorlds clone (engine section 4.2a). Blink's
//! WorldSafeV8Reference::ToWorldSafeValue clones it with
//! SerializedScriptValue::SerializeAndSwallowExceptions - SerializeOptions(),
//! kNotForStorage (bindings/core/v8/world_safe_v8_reference.cc,
//! serialization/serialized_script_value.cc; chromium 6b163243b6) - and
//! WebKit's cloneAcrossWorlds with SerializationForStorage::No
//! (bindings/js/JSDOMWrapper.cpp; WebKit 23e9a38d9447). Gecko has no
//! cross-world clone (Xray wrappers). So a WebAssembly.Module, whose
//! serialization steps throw only for storage (WebAssembly Web API 3 step 1),
//! reaches the world as a Module of its own; shared memory in a page that is
//! not cross-origin isolated still cannot be serialized (HTML
//! StructuredSerializeInternal step 14.1.1), and the world reads null with
//! nothing thrown, as Blink's swallowed exception gives.

const std = @import("std");
const testing = std.testing;
const FilePage = @import("blobsync1_file_page.zig").FilePage;

/// An isolated world on the page's main frame, listening for `stateser1`
/// events on the document and keeping each event's detail.
fn listeningWorld(page: *FilePage) !i64 {
    const tree = try page.h.call("Page.getFrameTree", "{}");
    const frame_id = tree.object.get("frameTree").?.object.get("frame").?.object.get("id").?.string;
    const world = try page.h.call("Page.createIsolatedWorld", try std.fmt.allocPrint(page.h.arena(), "{{\"frameId\":{f},\"worldName\":\"stateser1\"}}", .{std.json.fmt(frame_id, .{})}));
    const context = world.object.get("executionContextId").?.integer;
    try testing.expectEqualStrings("listening", try page.evaluateIn(context,
        \\(() => {
        \\  document.addEventListener('stateser1', (e) => { window.detail = e.detail; window.heard = true; });
        \\  return 'listening';
        \\})()
    ));
    return context;
}

test "an isolated world reads a page CustomEvent detail holding a WebAssembly.Module: a Module of its own" {
    var page: FilePage = undefined;
    try page.open();
    defer page.close();
    const context = try listeningWorld(&page);

    try testing.expectEqualStrings("dispatched", try page.evaluate(
        \\(() => {
        \\  window.pageModule = new WebAssembly.Module(new Uint8Array([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00]));
        \\  document.dispatchEvent(new CustomEvent('stateser1', { detail: { m: window.pageModule } }));
        \\  return 'dispatched';
        \\})()
    ));
    try testing.expectEqualStrings("Module exports 0 the world's Object", try page.evaluateIn(context,
        \\(() => {
        \\  if (!window.heard) return 'not heard';
        \\  const d = window.detail;
        \\  if (d === null) return 'detail null';
        \\  if (!(d.m instanceof WebAssembly.Module)) return 'm ' + Object.prototype.toString.call(d.m);
        \\  return 'Module exports ' + WebAssembly.Module.exports(d.m).length +
        \\    (Object.getPrototypeOf(d) === Object.prototype ? " the world's Object" : ' another Object');
        \\})()
    ));
}

test "an isolated world reads a page CustomEvent detail holding shared memory of a page that is not cross-origin isolated: null, nothing thrown" {
    var page: FilePage = undefined;
    try page.open();
    defer page.close();
    const context = try listeningWorld(&page);

    try testing.expectEqualStrings("false dispatched", try page.evaluate(
        \\(() => {
        \\  const memory = new WebAssembly.Memory({ shared: true, initial: 1, maximum: 1 });
        \\  document.dispatchEvent(new CustomEvent('stateser1', { detail: { b: memory.buffer } }));
        \\  return String(self.crossOriginIsolated) + ' dispatched';
        \\})()
    ));
    try testing.expectEqualStrings("heard null", try page.evaluateIn(context, "(() => (window.heard ? 'heard ' : 'not heard ') + String(window.detail))()"));
}
