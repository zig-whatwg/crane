//! The geometry corpus (corpus.zon): local pages only, never a live site
//! (the pool's hosts share one public address; memory real-site loads), each
//! laid out in a reference browser and in Crane by `collect`, and scored by
//! `score`.
//!
//! A group is pages under one root - `wpt` (the tests/wpt tree, served at
//! "/" so its absolute /resources/ and /fonts/ paths resolve) or
//! `frameworks` (fw_matrix's pinned trees, `fw_matrix fetch`) - and the
//! states each page is read in. A state is the page as loaded, or the page
//! after input steps the harness sends through CDP's Input domain (a todo
//! typed into a TodoMVC app): the same commands for every engine, so the
//! DOM the steps build is the engine's own answer to the same input.
//!
//! A case is one page in one state, named `<group>/<page>#<state>`; every
//! case of the corpus is listed by `cases`, in the file's order.

const std = @import("std");
const Allocator = std.mem.Allocator;

pub const Root = enum { wpt, frameworks };

/// One input step after the page settles. `focus`: the first element
/// matching a selector, searched through open shadow roots, is focused;
/// `text`: CDP Input.insertText into the focused element; `key`: a key
/// pressed and released (Input.dispatchKeyEvent) - only "Enter" is known.
pub const Step = union(enum) {
    focus: []const u8,
    text: []const u8,
    key: []const u8,
};

pub const State = struct {
    id: []const u8,
    steps: []const Step = &.{},
};

pub const Group = struct {
    id: []const u8,
    root: Root,
    /// Written before every page's path (a tree's directory).
    prefix: []const u8 = "",
    pages: []const []const u8,
    states: []const State = &.{.{ .id = "loaded" }},
};

pub const Viewport = struct {
    width: u32 = 1280,
    height: u32 = 720,
};

pub const Corpus = struct {
    viewport: Viewport = .{},
    groups: []const Group,
};

/// One page in one state.
pub const Case = struct {
    /// `<group>/<page>#<state>`.
    id: []const u8,
    group: []const u8,
    root: Root,
    /// Below the root, without a leading slash.
    path: []const u8,
    state: State,
};

pub const Error = error{ OutOfMemory, ParseZon, EmptyGroup, BadId, BadPath, BadStep, DuplicateCase, BadViewport };

pub const Failure = struct {
    what: []const u8 = "",
    diagnostics: std.zon.parse.Diagnostics = .{ .errors = &.{} },
};

pub fn parse(gpa: Allocator, arena: Allocator, source: [:0]const u8, failure: *Failure) Error!Corpus {
    const corpus = try std.zon.parse.fromSlice(Corpus, .{ .gpa = gpa, .arena = arena, .source = source, .diagnostics = &failure.diagnostics });
    try validate(arena, corpus, failure);
    return corpus;
}

/// A group or state id: lower-case letters, digits and '-'.
fn validId(id: []const u8) bool {
    if (id.len == 0) return false;
    for (id) |c| switch (c) {
        'a'...'z', '0'...'9', '-' => {},
        else => return false,
    };
    return true;
}

/// A page path below its root: relative, no "..", no scheme, no query of
/// its own beyond what a static server answers, no '#'.
pub fn validPath(path: []const u8) bool {
    if (path.len == 0 or path[0] == '/') return false;
    if (std.mem.indexOf(u8, path, "://") != null) return false;
    if (std.mem.indexOfScalar(u8, path, '#') != null) return false;
    if (std.mem.indexOfScalar(u8, path, '\\') != null) return false;
    var it = std.mem.splitScalar(u8, path, '/');
    while (it.next()) |part| if (std.mem.eql(u8, part, "..") or std.mem.eql(u8, part, ".")) return false;
    return true;
}

pub const known_keys = [_][]const u8{"Enter"};

fn validate(arena: Allocator, corpus: Corpus, failure: *Failure) Error!void {
    if (corpus.viewport.width == 0 or corpus.viewport.height == 0) {
        failure.what = "the viewport is empty";
        return error.BadViewport;
    }
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    for (corpus.groups) |g| {
        if (!validId(g.id)) {
            failure.what = try std.fmt.allocPrint(arena, "group id \"{s}\": lower-case letters, digits and '-' only", .{g.id});
            return error.BadId;
        }
        if (g.pages.len == 0 or g.states.len == 0) {
            failure.what = try std.fmt.allocPrint(arena, "group {s} has no pages or no states", .{g.id});
            return error.EmptyGroup;
        }
        for (g.states) |s| {
            if (!validId(s.id)) {
                failure.what = try std.fmt.allocPrint(arena, "group {s}: state id \"{s}\"", .{ g.id, s.id });
                return error.BadId;
            }
            for (s.steps) |step| switch (step) {
                .focus => |sel| if (sel.len == 0) {
                    failure.what = try std.fmt.allocPrint(arena, "group {s} state {s}: an empty focus selector", .{ g.id, s.id });
                    return error.BadStep;
                },
                .text => {},
                .key => |k| {
                    for (known_keys) |known| {
                        if (std.mem.eql(u8, k, known)) break;
                    } else {
                        failure.what = try std.fmt.allocPrint(arena, "group {s} state {s}: key \"{s}\" is not one the harness sends", .{ g.id, s.id, k });
                        return error.BadStep;
                    }
                },
            };
        }
        for (g.pages) |page| {
            const path = try std.fmt.allocPrint(arena, "{s}{s}", .{ g.prefix, page });
            if (!validPath(path)) {
                failure.what = try std.fmt.allocPrint(arena, "group {s}: page \"{s}\" is not a relative local path", .{ g.id, path });
                return error.BadPath;
            }
            for (g.states) |s| {
                const id = try caseId(arena, g.id, path, s.id);
                const entry = try seen.getOrPut(arena, id);
                if (entry.found_existing) {
                    failure.what = try std.fmt.allocPrint(arena, "case {s} is listed twice", .{id});
                    return error.DuplicateCase;
                }
            }
        }
    }
}

pub fn caseId(arena: Allocator, group: []const u8, path: []const u8, state: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena, "{s}/{s}#{s}", .{ group, path, state });
}

/// Every case, group by group, page by page, state by state.
pub fn cases(arena: Allocator, corpus: Corpus) ![]const Case {
    var out: std.ArrayList(Case) = .empty;
    for (corpus.groups) |g| {
        for (g.pages) |page| {
            const path = try std.fmt.allocPrint(arena, "{s}{s}", .{ g.prefix, page });
            for (g.states) |s| try out.append(arena, .{
                .id = try caseId(arena, g.id, path, s.id),
                .group = g.id,
                .root = g.root,
                .path = path,
                .state = s,
            });
        }
    }
    return out.items;
}

const testing = std.testing;

fn parseText(arena: Allocator, text: [:0]const u8, failure: *Failure) Error!Corpus {
    return parse(testing.allocator, arena, text, failure);
}

test "a corpus: groups, prefixes and states expand to cases in the file's order" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var failure: Failure = .{};
    const corpus = try parseText(arena,
        \\.{
        \\    .viewport = .{ .width = 800, .height = 600 },
        \\    .groups = .{
        \\        .{ .id = "flex", .root = .wpt, .pages = .{ "css/a.html", "css/b-ref.html" } },
        \\        .{ .id = "todomvc", .root = .frameworks, .prefix = "todomvc-x/examples/", .pages = .{"react/dist/index.html"}, .states = .{
        \\            .{ .id = "loaded" },
        \\            .{ .id = "two-todos", .steps = .{ .{ .focus = ".new-todo" }, .{ .text = "a" }, .{ .key = "Enter" } } },
        \\        } },
        \\    },
        \\}
    , &failure);
    try testing.expectEqual(@as(u32, 800), corpus.viewport.width);
    const all = try cases(arena, corpus);
    try testing.expectEqual(@as(usize, 4), all.len);
    try testing.expectEqualStrings("flex/css/a.html#loaded", all[0].id);
    try testing.expectEqualStrings("flex/css/b-ref.html#loaded", all[1].id);
    try testing.expectEqualStrings("todomvc/todomvc-x/examples/react/dist/index.html#loaded", all[2].id);
    try testing.expectEqualStrings("todomvc-x/examples/react/dist/index.html", all[3].path);
    try testing.expectEqual(Root.frameworks, all[3].root);
    try testing.expectEqual(@as(usize, 3), all[3].state.steps.len);
    try testing.expectEqualStrings(".new-todo", all[3].state.steps[0].focus);
    try testing.expectEqualStrings("Enter", all[3].state.steps[2].key);
}

test "a corpus is refused for a live URL, a path out of its root, a duplicate case, an unknown key, a bad id" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var failure: Failure = .{};
    try testing.expectError(error.BadPath, parseText(arena,
        \\.{ .groups = .{ .{ .id = "g", .root = .wpt, .pages = .{"https://example.com/"} } } }
    , &failure));
    try testing.expectError(error.BadPath, parseText(arena,
        \\.{ .groups = .{ .{ .id = "g", .root = .wpt, .pages = .{"css/../../etc/passwd"} } } }
    , &failure));
    try testing.expectError(error.BadPath, parseText(arena,
        \\.{ .groups = .{ .{ .id = "g", .root = .wpt, .pages = .{"/css/a.html"} } } }
    , &failure));
    try testing.expectError(error.DuplicateCase, parseText(arena,
        \\.{ .groups = .{ .{ .id = "g", .root = .wpt, .pages = .{ "a.html", "a.html" } } } }
    , &failure));
    try testing.expectError(error.BadStep, parseText(arena,
        \\.{ .groups = .{ .{ .id = "g", .root = .wpt, .pages = .{"a.html"}, .states = .{ .{ .id = "s", .steps = .{ .{ .key = "Tab" } } } } } } }
    , &failure));
    try testing.expectError(error.BadId, parseText(arena,
        \\.{ .groups = .{ .{ .id = "Flex", .root = .wpt, .pages = .{"a.html"} } } }
    , &failure));
    try testing.expectError(error.EmptyGroup, parseText(arena,
        \\.{ .groups = .{ .{ .id = "g", .root = .wpt, .pages = .{} } } }
    , &failure));
    try testing.expectError(error.ParseZon, parseText(arena,
        \\.{ .groups = .{ .{ .id = "g", .root = .live, .pages = .{"a.html"} } } }
    , &failure));
}

test "the committed corpus parses, and its cases are WPT css/ pages and the TodoMVC apps" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var failure: Failure = .{};
    const corpus = try parseText(arena, @embedFile("corpus.zon"), &failure);
    const all = try cases(arena, corpus);
    var wpt: usize = 0;
    var todomvc: usize = 0;
    for (all) |c| switch (c.root) {
        .wpt => {
            try testing.expect(std.mem.startsWith(u8, c.path, "css/"));
            wpt += 1;
        },
        .frameworks => todomvc += 1,
    };
    try testing.expect(wpt >= 250);
    try testing.expect(todomvc >= 60);
    try testing.expectEqual(@as(u32, 1280), corpus.viewport.width);
    try testing.expectEqual(@as(u32, 720), corpus.viewport.height);
}
