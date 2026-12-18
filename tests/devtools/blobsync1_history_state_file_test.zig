//! history.pushState() and replaceState() of a file-backed File (lane
//! blobsync1): the state keeps the File as a handle - its file is not read
//! when the state is serialized, and a file that cannot be read does not
//! make pushState throw. The File history.state hands back reads its file
//! when script reads it, as the original would: a file gone since is
//! NotFoundError, one changed since NotReadableError (File API 7.1, the
//! snapshot state; ruling blobsrc2-9 for readers other than uploads).
//!
//! HTML "shared history push/replace state steps" step 3 is
//! StructuredSerializeForStorage(data), and File API's serialization steps
//! keep the File's snapshot state and byte sequence - not bytes read now. No
//! browser reads the file there: Blink keeps the BlobDataHandle in the
//! SerializedScriptValue (V8ScriptValueSerializer::AttachBlob), Gecko the
//! BlobImpl in nsStructuredCloneContainer (nsDocShell::AddState), WebKit the
//! blob handle in its SerializedScriptValue (CloneSerializer).
//!
//! The entry keeps the File after its document is gone ([ruling
//! blobsync1-1]): "restore the history object state" (HTML 7.4.6.2) reads
//! the entry's state into the new document's realm - a File on the same
//! file. Firefox (StructuredCloneData::WriteIPCParams sends the BlobImpls
//! with the state) and Safari (FrameState.sessionStateObject carries the
//! SerializedScriptValue, SessionStateConversion.cpp) keep it; Chrome's
//! HistoryItem::Create(PageState) has wire bytes only, so its history.state
//! is null there.

const std = @import("std");
const testing = std.testing;
const FilePage = @import("blobsync1_file_page.zig").FilePage;

/// The state's File: its interface, name, size, and what reading it gives.
const describe_state =
    \\(async () => {
    \\  const f = history.state && history.state.f;
    \\  if (!(f instanceof File)) return 'state ' + JSON.stringify(history.state);
    \\  const read = await f.text().then(t => 'read ' + t, e => e.name);
    \\  return f.constructor.name + ' ' + f.name + ' ' + f.size + ' ' + read;
    \\})()
;

test "pushState of a File whose file is gone: no throw, and the state's File fails its read with NotFoundError" {
    var page: FilePage = undefined;
    try page.open();
    defer page.close();
    try page.write("gone.txt", "gone-bytes");
    try page.select("gone.txt");
    try page.delete("gone.txt");
    try testing.expectEqualStrings("pushed", try page.evaluate(
        \\(() => {
        \\  try { history.pushState({ f: document.getElementById('f').files[0] }, '', '?pushed'); }
        \\  catch (e) { return 'pushState threw ' + e.name; }
        \\  return 'pushed';
        \\})()
    ));
    try testing.expectEqualStrings("File gone.txt 10 NotFoundError", try page.evaluate(describe_state));
}

test "replaceState of a File whose file then changes: the state's File fails its read with NotReadableError" {
    var page: FilePage = undefined;
    try page.open();
    defer page.close();
    try page.write("changed.txt", "short");
    try page.select("changed.txt");
    try testing.expectEqualStrings("replaced", try page.evaluate(
        \\(() => {
        \\  history.replaceState({ f: document.getElementById('f').files[0] }, '');
        \\  return 'replaced';
        \\})()
    ));
    try page.write("changed.txt", "now a longer file");
    try testing.expectEqualStrings("File changed.txt 5 NotReadableError", try page.evaluate(describe_state));
}

test "the entry keeps the File after its document is gone: back to it, history.state's File reads the file as it is then" {
    var page: FilePage = undefined;
    // The document is gone when the traversal comes back: a Browser whose
    // back/forward cache keeps no page (since lane bfh1, GitHub #534, a tab
    // the host made keeps its pages, as a popup does).
    try page.openWith(.{ .back_forward_cache_size = 0 });
    defer page.close();
    try page.write("kept.txt", "kept-bytes");
    try page.select("kept.txt");
    try testing.expectEqualStrings("pushed", try page.evaluate(
        \\(() => {
        \\  window.marker = 'first';
        \\  history.pushState({ f: document.getElementById('f').files[0] }, '', '?pushed');
        \\  return 'pushed';
        \\})()
    ));
    // Another document, then back to the pushed entry: a new document of
    // its own (not one a cache kept), whose history.state is the entry's.
    const next = try page.url("/echo?next");
    try page.navigateBy(try std.fmt.allocPrint(page.h.arena(), "(() => {{ location.href = '{s}'; return 'ok'; }})()", .{next}));
    try page.navigateBy("(() => { history.back(); return 'ok'; })()");
    try testing.expectEqualStrings("new document ?pushed", try page.evaluate(
        \\(() => (window.marker === undefined ? 'new document ' : 'kept document ') + location.search)()
    ));
    try testing.expectEqualStrings("File kept.txt 10 read kept-bytes", try page.evaluate(describe_state));
    // The File is the file's, not a copy of its bytes.
    try page.delete("kept.txt");
    try testing.expectEqualStrings("File kept.txt 10 NotFoundError", try page.evaluate(describe_state));
}

test "back to the entry a kept document was left from: the document itself, whose state's File reads the file as it is then" {
    var page: FilePage = undefined;
    try page.open();
    defer page.close();
    try page.write("kept.txt", "kept-bytes");
    try page.select("kept.txt");
    try testing.expectEqualStrings("pushed", try page.evaluate(
        \\(() => {
        \\  window.marker = 'first';
        \\  history.pushState({ f: document.getElementById('f').files[0] }, '', '?pushed');
        \\  return 'pushed';
        \\})()
    ));
    const next = try page.url("/echo?next");
    const before_next = page.h.seen.items.len;
    try page.navigateBy(try std.fmt.allocPrint(page.h.arena(), "(() => {{ location.href = '{s}'; return 'ok'; }})()", .{next}));
    _ = try page.h.waitEvent("Page.frameStoppedLoading", before_next);
    // Back to the pushed entry: the back/forward cache shows the document
    // that was left from it again (lane bfh1, GitHub #534: a tab the host
    // made keeps its pages, as a popup does) - no load event; the frame
    // stops loading after its pageshow.
    const before_back = page.h.seen.items.len;
    _ = try page.evaluate("(() => { history.back(); return 'ok'; })()");
    _ = try page.h.waitEvent("Page.frameStoppedLoading", before_back);
    try testing.expectEqualStrings("kept document ?pushed", try page.evaluate(
        \\(() => (window.marker === undefined ? 'new document ' : 'kept document ') + location.search)()
    ));
    try testing.expectEqualStrings("File kept.txt 10 read kept-bytes", try page.evaluate(describe_state));
    try page.delete("kept.txt");
    try testing.expectEqualStrings("File kept.txt 10 NotFoundError", try page.evaluate(describe_state));
}
