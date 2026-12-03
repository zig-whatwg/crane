//! A file-backed File inside a value another world reads (lane blobsync1):
//! a CustomEvent's detail made in the page's main world and read by a
//! listener of an isolated world is structured-cloned into that world
//! (engine section 4.2a, the V8 adapter's acrossWorlds) - and the clone
//! keeps the File as a handle, its file not read, as Blink's
//! WorldSafeV8Reference does (ToWorldSafeValue ->
//! SerializedScriptValue::SerializeAndSwallowExceptions, whose
//! SerializedScriptValue keeps the BlobDataHandles). A file that cannot be
//! read no longer makes the detail null; the world's File fails its read.

const std = @import("std");
const testing = std.testing;
const FilePage = @import("blobsync1_file_page.zig").FilePage;

test "an isolated world reads a CustomEvent detail holding a File whose file is gone: a File, which fails its read" {
    var page: FilePage = undefined;
    try page.open();
    defer page.close();
    try page.write("gone.txt", "gone-bytes");
    try page.select("gone.txt");
    try page.delete("gone.txt");

    const tree = try page.h.call("Page.getFrameTree", "{}");
    const frame_id = tree.object.get("frameTree").?.object.get("frame").?.object.get("id").?.string;
    const world = try page.h.call("Page.createIsolatedWorld", try std.fmt.allocPrint(page.h.arena(), "{{\"frameId\":{f},\"worldName\":\"blobsync1\"}}", .{std.json.fmt(frame_id, .{})}));
    const context = world.object.get("executionContextId").?.integer;

    try testing.expectEqualStrings("listening", try page.evaluateIn(context,
        \\(() => {
        \\  document.addEventListener('blobsync1', (e) => { window.detail = e.detail; window.heard = true; });
        \\  return 'listening';
        \\})()
    ));
    try testing.expectEqualStrings("dispatched", try page.evaluate(
        \\(() => {
        \\  document.dispatchEvent(new CustomEvent('blobsync1', { detail: { f: document.getElementById('f').files[0] } }));
        \\  return 'dispatched';
        \\})()
    ));
    try testing.expectEqualStrings("gone.txt 10 NotFoundError", try page.evaluateIn(context,
        \\(async () => {
        \\  if (!window.heard) return 'not heard';
        \\  const f = window.detail && window.detail.f;
        \\  if (!(f instanceof File)) return 'detail ' + JSON.stringify(window.detail);
        \\  return f.name + ' ' + f.size + ' ' + await f.text().then(t => 'read ' + t, e => e.name);
        \\})()
    ));
}
