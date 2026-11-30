//! IndexedDB put() of a File whose file cannot be read when the record is
//! stored (lane blobsrc2, ruling blobsrc2-3): the put request fails with an
//! "UnknownError" DOMException, its error event fires at the request and
//! bubbles to the transaction, and - its default not prevented - the
//! transaction aborts with that error.
//!
//! IndexedDB's error table: UnknownError is for an operation that "failed for
//! transient reasons unrelated to the database itself or not covered by any
//! other error" (specs/w3c/IndexedDB.md, the DOMException names), and its
//! commit steps name UnknownError as a write failure's error. The browsers,
//! read and probed by lane blobsrc2 (chat.local, 2026-11-29 2:33 PM UTC):
//! - Firefox 159 (probe, a deleted file): request error UnknownError, error
//!   event at the request, transaction abort UnknownError -
//!   ObjectStoreAddOrPutRequestOp::DoDatabaseWork maps a failed
//!   CreateFileFromStream to NS_ERROR_DOM_INDEXEDDB_UNKNOWN_ERR
//!   (dom/indexedDB/ActorsParent.cpp, firefox 46b47ff24a);
//! - Safari 27.2 (probe of a file it could not read): the same, "Error
//!   preparing Blob/File data to be stored in object store" -
//!   IDBTransaction::putOrAddOnServer (Source/WebCore/Modules/indexeddb/
//!   IDBTransaction.cpp, WebKit 7b383b2a63);
//! - Chrome 157: the request succeeds and the transaction aborts at commit
//!   with DataError "Failed to write blobs" (Transaction::BlobWriteComplete,
//!   content/browser/indexed_db/instance/transaction.cc, chromium
//!   1fa7bf144c).
//! Firefox and Safari are the majority, and Crane's behaviour.
//!
//! A file CHANGED since its selection is stored as it now is, with no error
//! (the user's ruling blobsrc2-9: Firefox and Safari store a changed file's
//! bytes - Firefox 159 in the probe, WebKit's populateBlobsForFileWriting
//! passes only the path - where Chrome checks the size and aborts with
//! DataError).

const std = @import("std");
const testing = std.testing;
const harness = @import("cdpd1_harness.zig");
const Harness = harness.Harness;
const setUp = harness.setUp;
const site_mod = @import("cdpt2_site.zig");

fn evaluate(h: *Harness, expression: []const u8) ![]const u8 {
    var params: std.ArrayList(u8) = .empty;
    try params.appendSlice(h.arena(), "{\"expression\":");
    try params.appendSlice(h.arena(), try std.json.Stringify.valueAlloc(h.arena(), expression, .{}));
    try params.appendSlice(h.arena(), ",\"awaitPromise\":true,\"returnByValue\":true}");
    const got = try h.call("Runtime.evaluate", params.items);
    if (got.object.get("exceptionDetails")) |ex| {
        std.log.err("JS exception: {f}", .{std.json.fmt(ex, .{})});
        return error.JSException;
    }
    const result = got.object.get("result").?.object;
    if (result.get("value")) |v| {
        if (v == .string) return v.string;
    }
    return error.UnexpectedResult;
}

fn setFile(h: *Harness, path: []const u8) !void {
    const node = (try h.call("DOM.querySelector", "{\"nodeId\":1,\"selector\":\"#f\"}")).object.get("nodeId").?.integer;
    const files = try std.json.Stringify.valueAlloc(h.arena(), [_][]const u8{path}, .{});
    _ = try h.call("DOM.setFileInputFiles", try std.fmt.allocPrint(h.arena(), "{{\"nodeId\":{d},\"files\":{s}}}", .{ node, files }));
}

/// put({f: file}) in a new database, and what the request and the
/// transaction saw, in order.
const put_script =
    \\(async () => {
    \\  const file = document.getElementById('f').files[0];
    \\  const db = await new Promise((res, rej) => {
    \\    const open = indexedDB.open('blobsrc2-' + Math.random(), 1);
    \\    open.onupgradeneeded = () => open.result.createObjectStore('s');
    \\    open.onsuccess = () => res(open.result);
    \\    open.onerror = () => rej(open.error);
    \\  });
    \\  const log = [];
    \\  await new Promise((res) => {
    \\    const tx = db.transaction('s', 'readwrite');
    \\    const req = tx.objectStore('s').put({ f: file }, 1);
    \\    req.onsuccess = () => log.push('request success');
    \\    req.onerror = () => log.push('request error ' + req.error.name);
    \\    tx.addEventListener('error', (e) => log.push('tx error event from ' + (e.target === req ? 'request' : 'tx')));
    \\    tx.oncomplete = () => {
    \\      log.push('complete');
    \\      const get = db.transaction('s').objectStore('s').get(1);
    \\      get.onsuccess = () => get.result.f.text().then(t => { log.push('stored ' + get.result.f.size + ' ' + t); res(); }, e => { log.push('stored ' + e.name); res(); });
    \\      get.onerror = () => { log.push('get ' + get.error.name); res(); };
    \\    };
    \\    tx.onabort = () => { log.push('abort ' + (tx.error && tx.error.name)); res(); };
    \\  });
    \\  db.close();
    \\  return log.join('; ');
    \\})()
;

test "put() of a File deleted after selection: request UnknownError, then the transaction aborts with it" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    const site = try site_mod.Site.start(testing.allocator);
    defer site.stop();
    var url_buf: [96]u8 = undefined;
    try setUp(&h, try site.url(&url_buf, "/echo"), null);
    _ = try evaluate(&h, "(() => { document.body.innerHTML = '<input type=file id=f>'; return 'ok'; })()");

    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "kept.txt", .data = "kept-bytes" });
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "gone.txt", .data = "gone-bytes" });
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "changed.txt", .data = "short" });
    var buffer: [std.fs.max_path_bytes]u8 = undefined;
    const root = buffer[0..try tmp.dir.realPathFile(testing.io, ".", &buffer)];

    // Readable: stored, and read back from the record.
    try setFile(&h, try std.fs.path.join(h.arena(), &.{ root, "kept.txt" }));
    try testing.expectEqualStrings("request success; complete; stored 10 kept-bytes", try evaluate(&h, put_script));

    // Deleted after selection.
    try setFile(&h, try std.fs.path.join(h.arena(), &.{ root, "gone.txt" }));
    try tmp.dir.deleteFile(testing.io, "gone.txt");
    try testing.expectEqualStrings("request error UnknownError; tx error event from request; abort UnknownError", try evaluate(&h, put_script));

    // Changed after selection: stored as it now is (ruling blobsrc2-9).
    try setFile(&h, try std.fs.path.join(h.arena(), &.{ root, "changed.txt" }));
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "changed.txt", .data = "now a longer file" });
    try testing.expectEqualStrings("request success; complete; stored 17 now a longer file", try evaluate(&h, put_script));

    // Its FileReader still holds the snapshot: a changed file is not the
    // file that was chosen (File API 7.1, SnapshotState: NotReadableError) -
    // only uploads and IndexedDB read a file as it now is.
    try testing.expectEqualStrings("NotReadableError|NotReadableError", try evaluate(&h,
        \\(async () => {
        \\  const file = document.getElementById('f').files[0];
        \\  const reader = await new Promise((res) => { const r = new FileReader(); r.onloadend = () => res(r.error ? r.error.name : 'loaded'); r.readAsText(file); });
        \\  const text = await file.text().then(() => 'read', e => e.name);
        \\  return reader + '|' + text;
        \\})()
    ));
}
