//! Lane crash420 B3 (GH #420; [rulings crash420-7, -8]): a traversable's
//! top-level session history saved past its documents
//! (JointHistory.saveTopLevel) and restored into a new traversable in place
//! of its initial entry (JointHistory.restore) - what Chrome's
//! NavigationController keeps of a tab whose renderer crashed and gives the
//! tab that revives it (tests/devtools/crash420_reload_after_crash_test.zig
//! has the Chrome 157 probes): every entry under its id, step, record and
//! navigation API key, its classic state, with no document; a child
//! navigable's entries are not saved (the file comment of joint_history:
//! they go with their parent's document here; 0.2 with the bfcache work);
//! the current entry restored afresh for the reload that revives the tab
//! (result2-chrome-keys.txt), or in full.

const std = @import("std");
const testing = std.testing;
const joint = @import("html_core").navigation.joint_history;

const top: u64 = 1;
const frame: u64 = 2;
const revived: u64 = 7;

/// one, two (history state "kept"), three, a child's entry under three, and
/// the history gone back to two. Owned by the caller.
fn crashedHistory() !joint.JointHistory {
    var h = joint.JointHistory.init(testing.allocator);
    errdefer h.deinit();
    try h.addInitialEntry(top, "http://a.test/one.html", null, "http://a.test");
    h.recordTitle("one");
    try h.commitDocument(top, "http://a.test/two.html", null, "http://a.test", .push);
    h.recordNavigationEntry(h.currentEntry(top).?.id, .typed, "http://a.test/two.html");
    h.recordTitle("two");
    try h.commitSameDocument(top, "http://a.test/two.html", .{ .string = try testing.allocator.dupe(u8, "kept") }, .replace, null);
    const two_step = h.current_step;
    try h.commitDocument(top, "http://a.test/three.html", null, "http://a.test", .push);
    h.recordNavigationEntry(h.currentEntry(top).?.id, .typed, "http://a.test/three.html");
    h.recordTitle("three");
    try h.addChildInitialEntry(frame, top, "about:blank", null, "http://a.test");
    try h.commitDocument(frame, "http://a.test/frame.html", null, "http://a.test", .push);
    h.setCurrentStep(two_step);
    return h;
}

fn keyOf(h: *joint.JointHistory, url: []const u8) [36]u8 {
    for (h.entries.items) |entry| if (std.mem.eql(u8, entry.url, url)) return entry.api_key;
    return @splat(0);
}

test "a saved history restored in full: the traversable's own entries under their ids, steps, records, keys and states, no documents, the child's left out, the current step kept, and new ids past the saved ones" {
    var crashed = try crashedHistory();
    defer crashed.deinit();
    var listed: std.ArrayList(joint.NavigationEntry) = .empty;
    defer listed.deinit(testing.allocator);
    _ = try crashed.navigationEntries(testing.allocator, &listed);
    // The child's push added a step of its own.
    try testing.expectEqual(@as(usize, 4), listed.items.len);
    const ids = [3]u64{ listed.items[0].id, listed.items[1].id, listed.items[2].id };
    const transitions = [3]joint.NavigationEntryRecord.Transition{ listed.items[0].transition, listed.items[1].transition, listed.items[2].transition };

    var saved = try crashed.saveTopLevel(testing.allocator);
    defer saved.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 3), saved.entries.len);
    for (saved.entries) |entry| try testing.expect(entry.document == null and entry.navigable == top);

    var h = joint.JointHistory.init(testing.allocator);
    defer h.deinit();
    try h.addInitialEntry(revived, "about:blank", null, "null");
    try h.restore(revived, &saved, .kept);

    var restored: std.ArrayList(joint.NavigationEntry) = .empty;
    defer restored.deinit(testing.allocator);
    const current = try h.navigationEntries(testing.allocator, &restored);
    try testing.expectEqual(@as(usize, 1), current);
    try testing.expectEqual(@as(usize, 3), restored.items.len);
    for (restored.items, ids, transitions, [_][]const u8{ "one", "two", "three" }) |e, id, transition, title| {
        try testing.expectEqual(id, e.id);
        try testing.expectEqual(transition, e.transition);
        try testing.expectEqualStrings(title, e.title);
    }
    // Two, current, in full: its state and key.
    const two = h.currentEntry(revived).?;
    try testing.expectEqualStrings("http://a.test/two.html", two.url);
    try testing.expect(two.document == null);
    try testing.expectEqualStrings("kept", two.state.string);
    try testing.expectEqualSlices(u8, &keyOf(&crashed, "http://a.test/two.html"), &two.api_key);
    try testing.expectEqualSlices(u8, &keyOf(&crashed, "http://a.test/one.html"), &keyOf(&h, "http://a.test/one.html"));
    try testing.expectEqual(@as(u32, 3), h.lengthAndIndex().length);
    // A new entry's id is past every saved one.
    try h.commitDocument(revived, "http://a.test/four.html", null, "http://a.test", .push);
    const four = h.currentEntry(revived).?.id;
    for (ids) |id| try testing.expect(four > id);
}

test "restored afresh, the current entry has no classic state and a new navigation API key and ID; the other entries keep theirs (Chrome's reload of a crashed tab: result2-chrome-keys.txt)" {
    var crashed = try crashedHistory();
    defer crashed.deinit();
    var saved = try crashed.saveTopLevel(testing.allocator);
    defer saved.deinit(testing.allocator);
    var h = joint.JointHistory.init(testing.allocator);
    defer h.deinit();
    try h.addInitialEntry(revived, "about:blank", null, "null");
    try h.restore(revived, &saved, .afresh);
    const two = h.currentEntry(revived).?;
    try testing.expect(two.state == .null);
    try testing.expect(two.api_state == .undefined);
    const old_two = keyOf(&crashed, "http://a.test/two.html");
    try testing.expect(!std.mem.eql(u8, &old_two, &two.api_key));
    try testing.expectEqualSlices(u8, &keyOf(&crashed, "http://a.test/one.html"), &keyOf(&h, "http://a.test/one.html"));
    try testing.expectEqualSlices(u8, &keyOf(&crashed, "http://a.test/three.html"), &keyOf(&h, "http://a.test/three.html"));
    // Its document state is its own now.
    for (h.entries.items) |entry| {
        if (entry.id == two.id) continue;
        try testing.expect(entry.document_state != two.document_state);
    }
}

test "a saved history pruned to its current entry (Page.resetNavigationHistory on a crashed tab) restores as one entry; a traversable with more than its initial entry takes none" {
    var crashed = try crashedHistory();
    defer crashed.deinit();
    var saved = try crashed.saveTopLevel(testing.allocator);
    defer saved.deinit(testing.allocator);
    saved.pruneToCurrent(testing.allocator);
    try testing.expectEqual(@as(usize, 1), saved.entries.len);
    try testing.expectEqualStrings("http://a.test/two.html", saved.entries[0].url);

    var h = joint.JointHistory.init(testing.allocator);
    defer h.deinit();
    try h.addInitialEntry(revived, "about:blank", null, "null");
    try h.restore(revived, &saved, .kept);
    try testing.expectEqual(@as(u32, 1), h.lengthAndIndex().length);
    try testing.expectEqualStrings("http://a.test/two.html", h.currentEntry(revived).?.url);

    var busy = joint.JointHistory.init(testing.allocator);
    defer busy.deinit();
    try busy.addInitialEntry(revived, "about:blank", null, "null");
    try busy.commitDocument(revived, "http://a.test/other.html", null, "http://a.test", .push);
    try testing.expectError(error.HistoryBusy, busy.restore(revived, &saved, .kept));
}
