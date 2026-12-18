//! Blob's and File's arguments convert left to right, and "process blob
//! parts" reads a buffer part's bytes when it runs, after every argument has
//! converted (GitHub #505, lane seq1, [ruling seq1-1] condition 3).
//!
//! A BufferSource IDL value is a reference to its object (WebIDL 3.2.26), and
//! the File API's "process blob parts" copies its bytes - "the result of
//! getting a copy of the bytes held by the buffer source" - only when the
//! constructor's steps run. So a later argument's getter, or a later part's
//! toString, that mutates or detaches an earlier part's buffer changes the
//! Blob's bytes. Chrome 159, Firefox 161 and Safari 27.3 agree on every case
//! below (a probe page, 2026-12-18). Crane copied a buffer part as it
//! converted it, and converted blobParts after the arguments that follow it:
//! a later part's toString could not reach the copy, and the options getter
//! ran before a part's toString threw (FileAPI/blob/Blob-constructor.any.html,
//! "Arguments should be evaluated from left to right").
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const page_url = "http://seq1-parts.test/page.html";

const page_html =
    \\<!doctype html><script>
    \\globalThis.detach = (buffer) => { structuredClone(buffer, { transfer: [buffer] }); };
    \\globalThis.describe = async (make) => {
    \\  try { const blob = make(); return JSON.stringify(await blob.text()) + ' size=' + blob.size; }
    \\  catch (e) { return 'threw ' + e.name; }
    \\};
    \\globalThis.result = 'pending';
    \\</script>
;

/// A Browser on the test page, its result read after the loop settles.
const Page = struct {
    browser: *browser_mod.Browser,

    fn open() !Page {
        const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
        errdefer browser.deinit();
        try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
        const context = browser.current_context orelse return error.NoPage;
        try context.loadHTML(page_html, .{ .base_url = page_url });
        try loop_settle.settle(browser);
        return .{ .browser = browser };
    }

    fn close(self: Page) void {
        self.browser.deinit();
    }

    /// `make` (an arrow function's body that returns a Blob), described as
    /// its text and size once its promise settles.
    fn expectBlob(self: Page, comptime make: []const u8, expected: []const u8) !void {
        const context = self.browser.current_context orelse return error.NoPage;
        try context.runScript("describe(() => { " ++ make ++ " }).then((r) => { result = r; });");
        try loop_settle.settle(self.browser);
        const got = try context.evaluateScriptToString("result", testing.allocator);
        defer testing.allocator.free(got);
        try testing.expectEqualStrings(expected, got);
    }
};

test "a view part sees the options getter's write to its buffer" {
    const page = try Page.open();
    defer page.close();
    try page.expectBlob(
        \\const u = new Uint8Array([0x41, 0x42]);
        \\return new Blob([u], { get type() { u[0] = 0x5A; return ''; } });
    , "\"ZB\" size=2");
}

test "an ArrayBuffer part sees the options getter's write to it" {
    const page = try Page.open();
    defer page.close();
    try page.expectBlob(
        \\const ab = new Uint8Array([0x41, 0x42]).buffer;
        \\return new Blob([ab], { get type() { new Uint8Array(ab)[0] = 0x5A; return ''; } });
    , "\"ZB\" size=2");
}

test "a view part sees a later part's toString write to its buffer" {
    const page = try Page.open();
    defer page.close();
    try page.expectBlob(
        \\const u = new Uint8Array([0x41, 0x42]);
        \\return new Blob([u, { toString() { u[0] = 0x5A; return 'c'; } }]);
    , "\"ZBc\" size=3");
}

test "a view part whose buffer the options getter detaches holds no bytes" {
    const page = try Page.open();
    defer page.close();
    try page.expectBlob(
        \\const u = new Uint8Array([0x41, 0x42]);
        \\return new Blob([u], { get type() { detach(u.buffer); return ''; } });
    , "\"\" size=0");
}

test "a view part whose buffer a later part's toString detaches holds no bytes" {
    const page = try Page.open();
    defer page.close();
    try page.expectBlob(
        \\const u = new Uint8Array([0x41, 0x42]);
        \\return new Blob([u, { toString() { detach(u.buffer); return 'c'; } }]);
    , "\"c\" size=1");
}

test "a File's view part sees the options getter's write to its buffer" {
    const page = try Page.open();
    defer page.close();
    try page.expectBlob(
        \\const u = new Uint8Array([0x41, 0x42]);
        \\return new File([u], 'n', { get type() { u[0] = 0x5A; return ''; } });
    , "\"ZB\" size=2");
}

test "a File's view part sees the file name's toString write to its buffer" {
    const page = try Page.open();
    defer page.close();
    try page.expectBlob(
        \\const u = new Uint8Array([0x41, 0x42]);
        \\return new File([u], { toString() { u[0] = 0x5A; return 'n'; } });
    , "\"ZB\" size=2");
}

// FileAPI/blob/Blob-constructor.any.html, "Arguments should be evaluated
// from left to right": a part's toString throws before options is read.
test "Blob's parts convert before its options: a part that throws leaves the options unread" {
    const page = try Page.open();
    defer page.close();
    const context = page.browser.current_context orelse return error.NoPage;
    const got = try context.evaluateScriptToString(
        \\const log = [];
        \\const error = new Error('part');
        \\try { new Blob([{ toString() { throw error; } }], { get type() { log.push('type'); return ''; } }); }
        \\catch (e) { log.push(e === error ? 'part threw' : 'other: ' + e); }
        \\log.join(', ');
    , testing.allocator);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings("part threw", got);
}
