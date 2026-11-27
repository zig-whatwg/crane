//! The self-hosted runner's security rule, held: the repository is public,
//! and a GitHub Actions job on a self-hosted runner runs on server1 itself,
//! inside the home network. So a workflow with a job on the self-hosted
//! runner may start only from a push (to main) or by hand
//! (workflow_dispatch) - never from `pull_request` or `pull_request_target`,
//! whose code a fork writes (main's ruling, 2026-11-27, relaying the user's
//! CI decision). `zig build lint-workflows` (part of `zig build test`) reads
//! every .github/workflows/*.yml and fails on a workflow that names the
//! self-hosted runner and has any trigger but those two.
//!
//! The workflow files are YAML, read here only as far as the rule needs:
//! the top-level `on:` key's triggers (a scalar, a flow list `[a, b]`, or a
//! block of `trigger:` keys / `- trigger` items) and whether any line names
//! the runner (`self-hosted`, or the runner's own label). std only.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// The label the server1 runner registers with, beside GitHub's
/// `self-hosted`.
pub const runner_label = "crane-server1";

/// The triggers a self-hosted workflow may have.
pub const allowed_triggers = [_][]const u8{ "push", "workflow_dispatch" };

pub const Workflow = struct {
    /// The top-level `on:` triggers, in the file's order.
    triggers: []const []const u8,
    /// Some line names the self-hosted runner.
    self_hosted: bool,
    /// `push:` names a branch filter that is exactly `main`.
    push_main_only: bool,
};

fn indentOf(line: []const u8) usize {
    var n: usize = 0;
    while (n < line.len and line[n] == ' ') n += 1;
    return n;
}

fn stripComment(line: []const u8) []const u8 {
    // A `#` that starts a comment: at the line's start or after a space.
    var i: usize = 0;
    while (i < line.len) : (i += 1) {
        if (line[i] == '#' and (i == 0 or line[i - 1] == ' ')) return std.mem.trimEnd(u8, line[0..i], " ");
    }
    return std.mem.trimEnd(u8, line, " \r");
}

fn unquote(text: []const u8) []const u8 {
    const t = std.mem.trim(u8, text, " ");
    if (t.len >= 2 and (t[0] == '"' or t[0] == '\'') and t[t.len - 1] == t[0]) return t[1 .. t.len - 1];
    return t;
}

/// Read what the rule needs of one workflow file's text.
pub fn read(arena: Allocator, text: []const u8) !Workflow {
    var triggers: std.ArrayList([]const u8) = .empty;
    var self_hosted = false;
    var push_main_only = false;
    var lines = std.mem.splitScalar(u8, text, '\n');
    // Inside the top-level `on:` block: the indent of its children.
    var in_on = false;
    var on_child_indent: ?usize = null;
    var in_push = false;
    var push_indent: usize = 0;
    var in_branches = false;
    var branches: std.ArrayList([]const u8) = .empty;
    while (lines.next()) |raw| {
        const line = stripComment(raw);
        if (std.mem.indexOf(u8, line, "self-hosted") != null or std.mem.indexOf(u8, line, runner_label) != null) self_hosted = true;
        if (std.mem.trim(u8, line, " ").len == 0) continue;
        const indent = indentOf(line);
        const body = line[indent..];
        if (indent == 0) {
            in_on = false;
            in_push = false;
            in_branches = false;
            // `on:`, or `"on":` / `'on':` (YAML 1.1 reads a bare `on` as true).
            const key_end = std.mem.indexOfScalar(u8, body, ':') orelse continue;
            const key = unquote(body[0..key_end]);
            if (!std.mem.eql(u8, key, "on")) continue;
            const rest = std.mem.trim(u8, body[key_end + 1 ..], " ");
            if (rest.len == 0) {
                in_on = true;
                on_child_indent = null;
            } else if (rest[0] == '[') {
                const inner = std.mem.trim(u8, rest, "[] ");
                var items = std.mem.splitScalar(u8, inner, ',');
                while (items.next()) |item| try triggers.append(arena, unquote(item));
            } else try triggers.append(arena, unquote(rest));
            continue;
        }
        if (!in_on) continue;
        if (on_child_indent == null) on_child_indent = indent;
        if (indent == on_child_indent.?) {
            in_push = false;
            in_branches = false;
            var name = body;
            if (std.mem.startsWith(u8, name, "- ")) name = name[2..];
            if (std.mem.indexOfScalar(u8, name, ':')) |colon| name = name[0..colon];
            const trigger = unquote(name);
            try triggers.append(arena, trigger);
            if (std.mem.eql(u8, trigger, "push")) {
                in_push = true;
                push_indent = indent;
            }
            continue;
        }
        if (in_push and indent > push_indent) {
            if (std.mem.startsWith(u8, body, "branches:")) {
                in_branches = true;
                const rest = std.mem.trim(u8, body["branches:".len..], " ");
                if (rest.len > 0) {
                    var items = std.mem.splitScalar(u8, std.mem.trim(u8, rest, "[] "), ',');
                    while (items.next()) |item| try branches.append(arena, unquote(item));
                    in_branches = false;
                }
            } else if (in_branches and std.mem.startsWith(u8, body, "- ")) {
                try branches.append(arena, unquote(body[2..]));
            } else in_branches = false;
        }
    }
    push_main_only = branches.items.len == 1 and std.mem.eql(u8, branches.items[0], "main");
    return .{ .triggers = try triggers.toOwnedSlice(arena), .self_hosted = self_hosted, .push_main_only = push_main_only };
}

/// Each problem with `w` (named `name`), written to `out`; their number.
pub fn check(w: Workflow, name: []const u8, out: *std.Io.Writer) std.Io.Writer.Error!usize {
    if (!w.self_hosted) return 0;
    var problems: usize = 0;
    for (w.triggers) |trigger| {
        const allowed = for (allowed_triggers) |a| {
            if (std.mem.eql(u8, a, trigger)) break true;
        } else false;
        if (allowed) continue;
        try out.print("lint-workflows: {s}: runs on the self-hosted runner and triggers on `{s}`: only push (to main) and workflow_dispatch may start a self-hosted job - a pull request's code is a fork's\n", .{ name, trigger });
        problems += 1;
    }
    for (w.triggers) |trigger| if (std.mem.eql(u8, trigger, "push") and !w.push_main_only) {
        try out.print("lint-workflows: {s}: runs on the self-hosted runner and triggers on push without `branches: [main]`\n", .{name});
        problems += 1;
    };
    return problems;
}

pub fn main(init: std.process.Init) !u8 {
    const arena = init.arena.allocator();
    const io = init.io;
    var out_buffer: [4096]u8 = undefined;
    var out_file = std.Io.File.stdout().writerStreaming(io, &out_buffer);
    const out = &out_file.interface;
    defer out.flush() catch {};
    const dir_path = ".github/workflows";
    var dir = std.Io.Dir.cwd().openDir(io, dir_path, .{ .iterate = true }) catch |err| {
        try out.print("lint-workflows: {s}: {t}\n", .{ dir_path, err });
        return 1;
    };
    defer dir.close(io);
    var it = dir.iterate();
    var files: usize = 0;
    var self_hosted: usize = 0;
    var problems: usize = 0;
    while (try it.next(io)) |entry| {
        if (entry.kind != .file) continue;
        if (!std.mem.endsWith(u8, entry.name, ".yml") and !std.mem.endsWith(u8, entry.name, ".yaml")) continue;
        const text = try dir.readFileAlloc(io, entry.name, arena, .limited(1 << 20));
        const w = try read(arena, text);
        files += 1;
        if (w.self_hosted) self_hosted += 1;
        problems += try check(w, try std.fmt.allocPrint(arena, "{s}/{s}", .{ dir_path, entry.name }), out);
    }
    if (problems != 0) {
        try out.print("lint-workflows: FAIL ({d} problem{s})\n", .{ problems, if (problems == 1) "" else "s" });
        return 1;
    }
    try out.print("lint-workflows: {d} workflows, {d} on the self-hosted runner, each started only by a push to main or by hand.\n", .{ files, self_hosted });
    return 0;
}
