//! Every callback function whose return value needs a WebIDL conversion is
//! either converted by generated code or listed (lane bind1, 2026-11-24).
//!
//! WebIDL "invoke a callback function" converts the returned value to the
//! callback's return type. Before batch B6 codegen generated no invocation,
//! so an impl converted by hand - and nothing said which callbacks those
//! were: the createParserOptions callback's `SetHTMLUnsafeOptions?` was found
//! only when its dictionary's union left codegen's table of hand-converted
//! unions. `callback_returns_converted_by_impl` is that list, at its true
//! size: this test reads every generated callback (src/webidl/callbacks/,
//! which `codegen-check` keeps equal to the IDL), requires each to have its
//! generated `invoke`, and requires the list to be exactly the ones an impl
//! still converts whose return type is neither `undefined` nor `any`. B6 took
//! it to zero; it stays there (the hand-built ARGUMENTS are held at zero by
//! tools/lint_callback_invocations.zig, lane bindfix2).

const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;

const Entry = struct { []const u8, []const u8 };
const list: []const Entry = &codegen.callback_returns.callback_returns_converted_by_impl;

fn read(path: []const u8) ![]u8 {
    return std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(1024 * 1024));
}

/// The return type in a generated callback file's signature line,
/// `/// callback Name = <return type> (<arguments>)`; null when the file
/// has no such line for `name`.
fn returnTypeOf(source: []const u8, name: []const u8) ?[]const u8 {
    var lines = std.mem.splitScalar(u8, source, '\n');
    while (lines.next()) |line| {
        if (!std.mem.startsWith(u8, line, "/// callback ")) continue;
        const rest = line["/// callback ".len..];
        if (!std.mem.startsWith(u8, rest, name)) continue;
        const after = rest[name.len..];
        if (!std.mem.startsWith(u8, after, " = ")) continue;
        const signature = after[" = ".len..];
        const open = std.mem.indexOf(u8, signature, " (") orelse return null;
        return signature[0..open];
    }
    return null;
}

fn listed(name: []const u8) ?Entry {
    for (list) |entry| if (std.mem.eql(u8, entry[0], name)) return entry;
    return null;
}

test "the list is exactly the generated callbacks whose return type is neither undefined nor any" {
    const root = try read("src/webidl/callbacks/root.zig");
    defer testing.allocator.free(root);
    var seen: usize = 0;
    var callbacks: usize = 0;
    var lines = std.mem.splitScalar(u8, root, '\n');
    while (lines.next()) |line| {
        // `pub const Name = @import("Name.zig").Name;`
        if (!std.mem.startsWith(u8, line, "pub const ")) continue;
        const rest = line["pub const ".len..];
        const end = std.mem.indexOf(u8, rest, " = @import(\"") orelse continue;
        const name = rest[0..end];
        const path = try std.fmt.allocPrint(testing.allocator, "src/webidl/callbacks/{s}.zig", .{name});
        defer testing.allocator.free(path);
        const source = try read(path);
        defer testing.allocator.free(source);
        const return_type = returnTypeOf(source, name) orelse {
            std.debug.print("src/webidl/callbacks/{s}.zig has no `/// callback {s} = ...` line\n", .{ name, name });
            return error.TestUnexpectedResult;
        };
        callbacks += 1;
        // Every generated callback now emits a typed `pub fn invoke(`.
        try testing.expect(std.mem.indexOf(u8, source, "pub fn invoke(") != null);
        const converts = !std.mem.eql(u8, return_type, "undefined") and !std.mem.eql(u8, return_type, "any");
        if (listed(name)) |entry| {
            seen += 1;
            if (!converts) {
                std.debug.print("{s} returns {s}: nothing to convert, it does not belong in the list\n", .{ name, return_type });
                return error.TestUnexpectedResult;
            }
            try testing.expectEqualStrings(return_type, entry[1]);
        }
    }
    // Every entry names a generated callback, once.
    try testing.expectEqual(list.len, seen);
    for (list, 0..) |entry, i| {
        for (list[0..i]) |earlier| try testing.expect(!std.mem.eql(u8, entry[0], earlier[0]));
    }
    try testing.expect(callbacks > list.len);
}

test "the callback returns an impl still converts only shrink" {
    // 28 -> 19 (codegen) -> 15 (Trusted Types) -> 6 (Streams) -> 5 (Custom Elements) -> 4 (beforeunload) -> 0 (Navigation/ViewTransition/Locks).
    try testing.expectEqual(@as(usize, 0), list.len);
}

const IfaceEntry = struct { []const u8, []const u8, []const u8 };
const ProseEntry = struct { []const u8, []const u8 };
const iface_list: []const IfaceEntry = &codegen.callback_returns.callback_interface_returns_converted_by_impl;
const prose_list: []const ProseEntry = &codegen.callback_returns.prose_dictionary_conversions_by_impl;

fn listedIfaceOp(iface: []const u8, op: []const u8) ?IfaceEntry {
    for (iface_list) |entry| {
        if (std.mem.eql(u8, entry[0], iface) and std.mem.eql(u8, entry[1], op)) return entry;
    }
    return null;
}

test "the callback-interface list is exactly every callback interface operation with a typed return" {
    const root = try read("src/webidl/interfaces/root.zig");
    defer testing.allocator.free(root);
    var seen: usize = 0;
    var callback_interfaces: usize = 0;
    var lines = std.mem.splitScalar(u8, root, '\n');
    while (lines.next()) |line| {
        if (!std.mem.startsWith(u8, line, "pub const ")) continue;
        const rest = line["pub const ".len..];
        const end = std.mem.indexOf(u8, rest, " = @import(\"") orelse continue;
        const name = rest[0..end];
        const path = try std.fmt.allocPrint(testing.allocator, "src/webidl/interfaces/{s}.zig", .{name});
        defer testing.allocator.free(path);
        const source = try read(path);
        defer testing.allocator.free(source);
        if (std.mem.indexOf(u8, source, "pub const is_callback_interface = true;") == null) continue;
        callback_interfaces += 1;

        var src_lines = std.mem.splitScalar(u8, source, '\n');
        while (src_lines.next()) |src_line| {
            const trimmed = std.mem.trimStart(u8, src_line, " ");
            if (!std.mem.startsWith(u8, trimmed, "pub fn call_")) continue;
            const after_call = trimmed["pub fn call_".len..];
            const paren = std.mem.indexOfScalar(u8, after_call, '(') orelse continue;
            const op_name = after_call[0..paren];
            const err_marker = std.mem.indexOf(u8, after_call, "anyerror!") orelse continue;
            const ret_start = after_call[err_marker + "anyerror!".len ..];
            const brace = std.mem.indexOf(u8, ret_start, " {") orelse continue;
            const ret_type = ret_start[0..brace];
            const converts = !std.mem.eql(u8, ret_type, "void") and !std.mem.eql(u8, ret_type, "runtime.JSValue");
            // Every callback interface operation now emits a typed `pub fn invoke_<op>(`.
            const invoke_decl = try std.fmt.allocPrint(testing.allocator, "pub fn invoke_{s}(", .{op_name});
            defer testing.allocator.free(invoke_decl);
            try testing.expect(std.mem.indexOf(u8, source, invoke_decl) != null);
            if (listedIfaceOp(name, op_name)) |entry| {
                seen += 1;
                try testing.expect(converts);
                try testing.expectEqualStrings(ret_type, entry[2]);
            }
        }
    }
    try testing.expectEqual(@as(usize, 3), callback_interfaces);
    try testing.expectEqual(iface_list.len, seen);
    // 2 -> 0 (NodeFilter.acceptNode, XPathNSResolver.lookupNamespaceURI).
    try testing.expectEqual(@as(usize, 0), iface_list.len);
}

test "prose dictionary conversions list names generated dictionaries and only shrinks" {
    // 2 -> 0 (BasePropertyIndexedKeyframe, BaseKeyframe via engine.convertFromJS).
    try testing.expectEqual(@as(usize, 0), prose_list.len);
    for (prose_list) |entry| {
        const path = try std.fmt.allocPrint(testing.allocator, "src/webidl/dictionaries/{s}.zig", .{entry[0]});
        defer testing.allocator.free(path);
        const source = try read(path);
        defer testing.allocator.free(source);
        try testing.expect(std.mem.indexOf(u8, source, "pub const webidl_dictionary = true;") != null);
    }
}
