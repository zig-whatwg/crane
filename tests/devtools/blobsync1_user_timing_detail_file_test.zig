//! User Timing's detail holding a file-backed File (lane blobsync1):
//! performance.mark(), new PerformanceMark() and performance.measure() clone
//! the detail without reading the File's file - a file that cannot be read
//! throws nothing - and the entry's detail is a File that reads the file
//! when script reads it: gone since, NotFoundError.
//!
//! User Timing 2.2.1 step 8 and 2.1.3 step 9: StructuredDeserialize(
//! StructuredSerialize(detail), the current realm). Every browser keeps the
//! handle: Blink's PerformanceMark::Create keeps the SerializedScriptValue
//! and its BlobDataHandles, Gecko's PerformanceMark::Constructor clones with
//! nsContentUtils::StructuredClone, WebKit's PerformanceMark::create keeps
//! its SerializedScriptValue.

const std = @import("std");
const testing = std.testing;
const FilePage = @import("blobsync1_file_page.zig").FilePage;

/// mark(), the PerformanceMark constructor and measure(), each with the
/// File as detail, kept on window.
const make_entries =
    \\(() => {
    \\  const file = document.getElementById('f').files[0];
    \\  try {
    \\    window.entries = [
    \\      performance.mark('blobsync1-mark', { detail: { f: file } }),
    \\      new PerformanceMark('blobsync1-constructed', { detail: { f: file } }),
    \\      performance.measure('blobsync1-measure', { start: 0, detail: { f: file } }),
    \\    ];
    \\  } catch (e) { return 'threw ' + e.name; }
    \\  return 'made';
    \\})()
;

const describe_details =
    \\(async () => {
    \\  const out = [];
    \\  for (const entry of window.entries) {
    \\    const f = entry.detail && entry.detail.f;
    \\    if (!(f instanceof File)) { out.push('detail ' + JSON.stringify(entry.detail)); continue; }
    \\    out.push(f.name + ' ' + f.size + ' ' + await f.text().then(t => 'read ' + t, e => e.name));
    \\  }
    \\  return out.join(' | ');
    \\})()
;

test "mark, PerformanceMark and measure with a File whose file is gone: no throw, and detail's File fails its read" {
    var page: FilePage = undefined;
    try page.open();
    defer page.close();
    try page.write("gone.txt", "gone-bytes");
    try page.select("gone.txt");
    try page.delete("gone.txt");
    try testing.expectEqualStrings("made", try page.evaluate(make_entries));
    try testing.expectEqualStrings("gone.txt 10 NotFoundError | gone.txt 10 NotFoundError | gone.txt 10 NotFoundError", try page.evaluate(describe_details));
}

test "detail's File reads its file when read: deleted after the entries were made, NotFoundError" {
    var page: FilePage = undefined;
    try page.open();
    defer page.close();
    try page.write("kept.txt", "kept-bytes");
    try page.select("kept.txt");
    try testing.expectEqualStrings("made", try page.evaluate(make_entries));
    try page.delete("kept.txt");
    try testing.expectEqualStrings("kept.txt 10 NotFoundError | kept.txt 10 NotFoundError | kept.txt 10 NotFoundError", try page.evaluate(describe_details));
}
