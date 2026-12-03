//! Notification data holding a file-backed File (lane blobsync1): the
//! notification keeps the File as a handle - "create a notification" step 3,
//! StructuredSerializeForStorage(options["data"]), does not read its file,
//! so a file that cannot be read throws nothing - and the data getter
//! (Notifications 3.4, StructuredDeserialize) hands back a File that reads
//! the file when script reads it: gone since, NotFoundError; changed since,
//! NotReadableError.
//!
//! [ruling blobsync1-2], golden rule 2 by mechanism (the browsers split):
//! Chrome stores wire bytes only (CreateNotificationData, notification_data
//! .cc: GetWireData), so Notification::data deserializes no Blob and is
//! null; Gecko's constructor throws for any Blob (Notification::
//! ValidateAndCreate -> SerializeDataAsBase64: nsStructuredCloneContainer::
//! GetDataAsBase64 fails with cloned DOM objects); WebKit keeps the
//! SerializedScriptValue with its blob handles (Notification::create,
//! createSerializedScriptValue; dataForBindings deserializes it). Two of
//! three construct; their values split, so the spec decides: the Blob is
//! kept - WebKit's shipped behaviour.

const std = @import("std");
const testing = std.testing;
const FilePage = @import("blobsync1_file_page.zig").FilePage;

const describe_data =
    \\(async () => {
    \\  const f = window.notification.data && window.notification.data.f;
    \\  if (!(f instanceof File)) return 'data ' + JSON.stringify(window.notification.data);
    \\  const read = await f.text().then(t => 'read ' + t, e => e.name);
    \\  return f.name + ' ' + f.size + ' ' + (window.notification.data === window.notification.data) + ' ' + read;
    \\})()
;

const construct =
    \\(() => {
    \\  try { window.notification = new Notification('t', { data: { f: document.getElementById('f').files[0] } }); }
    \\  catch (e) { return 'Notification threw ' + e.name; }
    \\  return 'made';
    \\})()
;

test "new Notification with data holding a File whose file is gone: no throw, and data's File fails its read with NotFoundError" {
    var page: FilePage = undefined;
    try page.open();
    defer page.close();
    try page.write("gone.txt", "gone-bytes");
    try page.select("gone.txt");
    try page.delete("gone.txt");
    try testing.expectEqualStrings("made", try page.evaluate(construct));
    try testing.expectEqualStrings("gone.txt 10 true NotFoundError", try page.evaluate(describe_data));
}

test "Notification data's File reads its file when read: changed since the notification was made, NotReadableError" {
    var page: FilePage = undefined;
    try page.open();
    defer page.close();
    try page.write("changed.txt", "short");
    try page.select("changed.txt");
    try testing.expectEqualStrings("made", try page.evaluate(construct));
    try page.write("changed.txt", "now a longer file");
    try testing.expectEqualStrings("changed.txt 5 true NotReadableError", try page.evaluate(describe_data));
}
