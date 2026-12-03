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
//! (nsStructuredCloneContainer, Navigation::Navigate); an entry keeps its
//! state after its document is gone, and another document reads it from
//! the entry ([ruling blobsync1-1]).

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

test "an entry keeps its navigation API state's File after its document is gone; a reload with it reads the file as it is then" {
    var page: FilePage = undefined;
    try page.open();
    defer page.close();
    try page.write("kept.txt", "kept-bytes");
    try page.select("kept.txt");
    try testing.expectEqualStrings("updated", try page.evaluate(
        \\(() => {
        \\  navigation.updateCurrentEntry({ state: { f: document.getElementById('f').files[0] } });
        \\  return 'updated';
        \\})()
    ));
    // Another document: the entry before it, not current and not its
    // document's any more, still has its state (navigation-api/state/
    // cross-document-getState.html), read into this document's realm.
    const next = try page.url("/echo?next");
    try page.navigateBy(try std.fmt.allocPrint(page.h.arena(), "(() => {{ location.href = '{s}'; return 'ok'; }})()", .{next}));
    const describe_first =
        \\(async () => {
        \\  const state = navigation.entries()[navigation.currentEntry.index - 1].getState();
        \\  const f = state && state.f;
        \\  if (!(f instanceof File)) return 'state ' + JSON.stringify(state);
        \\  const read = await f.text().then(t => 'read ' + t, e => e.name);
        \\  return location.search + ' ' + f.name + ' ' + f.size + ' ' + read;
        \\})()
    ;
    try testing.expectEqualStrings("?next kept.txt 10 read kept-bytes", try page.evaluate(describe_first));
    // Its File is the file's: gone now, it fails.
    try page.delete("kept.txt");
    try testing.expectEqualStrings("?next kept.txt 10 NotFoundError", try page.evaluate(describe_first));
    // reload() with that File as its state (HTML 7.4.3 "reload" steps
    // 1.2-1.3), intercepted: serialized again as a handle, and read from
    // the entry it commits to ("notify about the committed-to entry" step
    // 2). A cross-document reload would not give the entry the state (lane
    // stateser1: "reload" sets it on the navigate event's destination only,
    // as Chrome, Firefox and Safari do).
    const describe_current =
        \\(async () => {
        \\  const state = navigation.currentEntry.getState();
        \\  const f = state && state.f;
        \\  if (!(f instanceof File)) return 'state ' + JSON.stringify(state);
        \\  return location.search + ' ' + f.name + ' ' + f.size + ' ' + await f.text().then(t => 'read ' + t, e => e.name) +
        \\    ('other' in state ? ' other ' + state.other : '');
        \\})()
    ;
    try testing.expectEqualStrings("committed", try page.evaluate(
        \\(async () => {
        \\  navigation.addEventListener('navigate', (e) => e.intercept(), { once: true });
        \\  await navigation.reload({ state: navigation.entries()[navigation.currentEntry.index - 1].getState() }).committed;
        \\  return 'committed';
        \\})()
    ));
    try testing.expectEqualStrings("?next kept.txt 10 NotFoundError", try page.evaluate(describe_current));
    // A cross-document reload given another state: the reloaded document's
    // entry keeps its OLD state, a File set through updateCurrentEntry() -
    // the same handle, which still fails its read ([ruling stateser1-3] with
    // [ruling blobsync1-1]: the entry's state outlives its document).
    try testing.expectEqualStrings("ok", try page.evaluate("(() => { navigation.updateCurrentEntry({ state: { f: navigation.currentEntry.getState().f } }); return 'ok'; })()"));
    try page.navigateBy("(() => { navigation.reload({ state: { other: 1 } }); return 'ok'; })()");
    try testing.expectEqualStrings("?next kept.txt 10 NotFoundError", try page.evaluate(describe_current));
}
