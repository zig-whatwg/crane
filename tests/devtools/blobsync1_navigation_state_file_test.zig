//! The navigation API's state holding a file-backed File (lane blobsync1):
//! navigation.updateCurrentEntry(), navigate() - with its navigate event's
//! destination.getState() - and reload() keep the File as a handle, its file
//! not read when the state is serialized, so a file that cannot be read
//! throws nothing there. getState() hands back a File that reads its file
//! when script reads it: gone since, NotFoundError.
//!
//! HTML updateCurrentEntry() step 3, navigate() step 7 and reload() step 3
//! (7.2.6.6, 7.2.6.7) serialize with StructuredSerializeForStorage;
//! NavigationHistoryEntry.getState() (7.2.6.5) and
//! NavigationDestination.getState() (7.2.6.10.3) deserialize. Blink keeps
//! the state's BlobDataHandles (NavigationApi::SerializeState,
//! NavigationHistoryEntry::getState), Gecko its BlobImpls
//! (nsStructuredCloneContainer, Navigation::Navigate); a cross-document
//! navigation's state is read in the new document from the entry ([ruling
//! blobsync1-1]).

const std = @import("std");
const testing = std.testing;
const FilePage = @import("blobsync1_file_page.zig").FilePage;

test "updateCurrentEntry and a same-document navigate of a File whose file is gone: no throw, and getState()'s File fails its read" {
    var page: FilePage = undefined;
    try page.open();
    defer page.close();
    try page.write("gone.txt", "gone-bytes");
    try page.select("gone.txt");
    try page.delete("gone.txt");
    try testing.expectEqualStrings("current gone.txt 10 NotFoundError | destination gone.txt NotFoundError | entry gone.txt 10 NotFoundError", try page.evaluate(
        \\(async () => {
        \\  const file = document.getElementById('f').files[0];
        \\  const read = (f) => f.text().then(t => 'read ' + t, e => e.name);
        \\  try { navigation.updateCurrentEntry({ state: { f: file } }); }
        \\  catch (e) { return 'updateCurrentEntry threw ' + e.name; }
        \\  const current = navigation.currentEntry.getState().f;
        \\  const out = ['current ' + current.name + ' ' + current.size + ' ' + await read(current)];
        \\  let destination = null;
        \\  navigation.addEventListener('navigate', (e) => { destination = e.destination.getState(); }, { once: true });
        \\  try { await navigation.navigate('#x', { state: { f: file } }).committed; }
        \\  catch (e) { return out.concat('navigate rejected ' + e.name).join(' | '); }
        \\  out.push('destination ' + destination.f.name + ' ' + await read(destination.f));
        \\  const entry = navigation.currentEntry.getState().f;
        \\  out.push('entry ' + entry.name + ' ' + entry.size + ' ' + await read(entry));
        \\  return out.join(' | ');
        \\})()
    ));
}

test "a cross-document navigate and reload carry the File to the new document, which reads the file as it is then" {
    var page: FilePage = undefined;
    try page.open();
    defer page.close();
    try page.write("kept.txt", "kept-bytes");
    try page.select("kept.txt");
    const next = try page.url("/echo?next");
    try page.navigateBy(try std.fmt.allocPrint(page.h.arena(), "(() => {{ navigation.navigate('{s}', {{ state: {{ f: document.getElementById('f').files[0] }} }}); return 'ok'; }})()", .{next}));
    const describe_state =
        \\(async () => {
        \\  const state = navigation.currentEntry.getState();
        \\  const f = state && state.f;
        \\  if (!(f instanceof File)) return 'state ' + JSON.stringify(state);
        \\  const read = await f.text().then(t => 'read ' + t, e => e.name);
        \\  return location.search + ' ' + f.name + ' ' + f.size + ' ' + read;
        \\})()
    ;
    try testing.expectEqualStrings("?next kept.txt 10 read kept-bytes", try page.evaluate(describe_state));
    // The new document's File is the file's: gone now, it fails.
    try page.delete("kept.txt");
    try testing.expectEqualStrings("?next kept.txt 10 NotFoundError", try page.evaluate(describe_state));
    // reload() with that File as its state: serialized again as a handle,
    // and read in the reloaded document.
    try page.navigateBy("(() => { navigation.reload({ state: navigation.currentEntry.getState() }); return 'ok'; })()");
    try testing.expectEqualStrings("?next kept.txt 10 NotFoundError", try page.evaluate(describe_state));
}
