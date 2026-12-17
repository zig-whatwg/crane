//! Lane blobsync1's page for the storage serializers' tests
//! (tests/devtools/blobsync1_*_test.zig): a Browser tab on a loopback page
//! (cdpt2_site.zig's `/echo`, a text document) with an <input type=file
//! id=f>, real files in a temporary directory, and a file chosen for the
//! input as the host chooses one (DOM.setFileInputFiles) - a lazy
//! file-backed File, read only when script reads it (html/file_selection.zig).
//!
//! Each test then changes or deletes the file - before or after the API
//! under test serialized it - and reads the File the API hands back.

const std = @import("std");
const testing = std.testing;
const harness = @import("cdpd1_harness.zig");
const Harness = harness.Harness;
const site_mod = @import("cdpt2_site.zig");

pub const FilePage = struct {
    h: Harness,
    site: *site_mod.Site,
    tmp: testing.TmpDir,
    /// The temporary directory's real path, in the harness's arena.
    root: []const u8,

    /// The tab on `/echo` with the input, and an empty directory for files.
    /// `self` stays where it is until `close`.
    pub fn open(self: *FilePage) !void {
        return self.openWith(.{});
    }

    /// `open` in a Browser configured with `config`.
    pub fn openWith(self: *FilePage, config: @import("browser").BrowserConfig) !void {
        try self.h.initWith(testing.allocator, config);
        errdefer self.h.deinit();
        self.site = try site_mod.Site.start(testing.allocator);
        errdefer self.site.stop();
        try harness.setUp(&self.h, try self.url("/echo"), null);
        _ = try self.evaluate("(() => { document.body.innerHTML = '<input type=file id=f>'; return 'ok'; })()");
        self.tmp = testing.tmpDir(.{});
        errdefer self.tmp.cleanup();
        var buffer: [std.fs.max_path_bytes]u8 = undefined;
        const real = buffer[0..try self.tmp.dir.realPathFile(testing.io, ".", &buffer)];
        self.root = try self.h.arena().dupe(u8, real);
    }

    pub fn close(self: *FilePage) void {
        self.tmp.cleanup();
        self.h.deinit();
        self.site.stop();
    }

    /// The site's `path`, in the harness's arena.
    pub fn url(self: *FilePage, path: []const u8) ![]const u8 {
        var buffer: [128]u8 = undefined;
        return self.h.arena().dupe(u8, try self.site.url(&buffer, path));
    }

    /// The file `name` holds `data` now.
    pub fn write(self: *FilePage, name: []const u8, data: []const u8) !void {
        try self.tmp.dir.writeFile(testing.io, .{ .sub_path = name, .data = data });
    }

    pub fn delete(self: *FilePage, name: []const u8) !void {
        try self.tmp.dir.deleteFile(testing.io, name);
    }

    /// The input's files are the file `name` (the first document's input).
    pub fn select(self: *FilePage, name: []const u8) !void {
        const path = try std.fs.path.join(self.h.arena(), &.{ self.root, name });
        const node = (try self.h.call("DOM.querySelector", "{\"nodeId\":1,\"selector\":\"#f\"}")).object.get("nodeId").?.integer;
        const files = try std.json.Stringify.valueAlloc(self.h.arena(), [_][]const u8{path}, .{});
        _ = try self.h.call("DOM.setFileInputFiles", try std.fmt.allocPrint(self.h.arena(), "{{\"nodeId\":{d},\"files\":{s}}}", .{ node, files }));
    }

    /// `expression`'s string value in the page's main world, a promise
    /// awaited.
    pub fn evaluate(self: *FilePage, expression: []const u8) ![]const u8 {
        return self.evaluateIn(null, expression);
    }

    /// `expression`'s string value in the execution context `context`
    /// (an isolated world's), or the main world's when null.
    pub fn evaluateIn(self: *FilePage, context: ?i64, expression: []const u8) ![]const u8 {
        const arena = self.h.arena();
        var params: std.ArrayList(u8) = .empty;
        try params.appendSlice(arena, "{\"expression\":");
        try params.appendSlice(arena, try std.json.Stringify.valueAlloc(arena, expression, .{}));
        if (context) |id| try params.print(arena, ",\"contextId\":{d}", .{id});
        try params.appendSlice(arena, ",\"awaitPromise\":true,\"returnByValue\":true}");
        const got = try self.h.call("Runtime.evaluate", params.items);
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

    /// Run `expression`, which starts a cross-document navigation, and wait
    /// for the new document's load event.
    pub fn navigateBy(self: *FilePage, expression: []const u8) !void {
        const from = self.h.seen.items.len;
        _ = try self.evaluate(expression);
        _ = try self.h.waitEvent("Page.loadEventFired", from);
    }
};
