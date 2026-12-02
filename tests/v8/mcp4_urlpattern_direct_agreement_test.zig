//! Lane mcp4 batch F1 ([ruling mcp4-16]): the engine-free matcher (a null
//! realm, src/urlpattern/direct.zig) against V8's RegExp over the upstream
//! URLPattern vectors (tests/wpt/urlpattern/resources/
//! urlpatterntestdata.json). For every vector whose pattern a realm
//! constructs, has no regexp group and no ignoreCase, the null realm
//! constructs it too, with the same component patterns, and test() gives
//! the engine's answer for the vector's input. This is the guard that the
//! direct matcher and the generated regular expressions agree.

const std = @import("std");
const up = @import("urlpattern");
const harness = @import("urlpattern_realm.zig");
const A = std.testing.allocator;
const Value = std.json.Value;
const names = .{ "protocol", "username", "password", "hostname", "port", "pathname", "search", "hash" };

fn get(value: Value, key: []const u8) ?Value {
    return if (value == .object) value.object.get(key) else null;
}
fn string(value: ?Value) ?[]const u8 {
    const v = value orelse return null;
    return if (v == .string) v.string else null;
}
fn initFrom(value: Value) up.URLPatternInit {
    var result: up.URLPatternInit = .{};
    inline for (names) |name| @field(result, name) = string(get(value, name));
    result.base_url = string(get(value, "baseURL"));
    return result;
}
fn construct(realm: up.Realm, args: []const Value) !up.URLPattern {
    const input: up.Input = if (args.len == 0) .{ .init = .{} } else if (args[0] == .string)
        .{ .string = args[0].string }
    else
        .{ .init = initFrom(args[0]) };
    var options: up.URLPatternOptions = .{};
    var base: ?[]const u8 = null;
    if (args.len > 2 and args[2] != .object and args[2] != .null) return error.InvalidPattern;
    for (args[if (args.len > 0) @as(usize, 1) else 0..]) |arg| {
        if (arg == .string) base = arg.string;
        if (get(arg, "ignoreCase")) |v| options.ignore_case = v.bool;
    }
    return up.URLPattern.createWithBase(A, realm, input, base, options);
}
fn matchingInput(value: Value) up.URLPatternInput {
    if (value == .string) return .{ .string = value.string };
    var input: up.URLPatternInput = .{ .init = .{} };
    inline for (names) |name| @field(input.init, name) = string(get(value, name));
    input.init.baseURL = string(get(value, "baseURL"));
    return input;
}

// As urlpattern_corpus_test.zig: lone surrogate escapes become U+FFFD.
fn jsonUSVStrings(bytes: []const u8) ![]u8 {
    const result = try A.dupe(u8, bytes);
    var i: usize = 0;
    while (i + 1 < bytes.len) {
        if (bytes[i] != '\\') {
            i += 1;
            continue;
        }
        if (bytes[i + 1] != 'u' or i + 6 > bytes.len) {
            i += 2;
            continue;
        }
        const unit = std.fmt.parseInt(u16, bytes[i + 2 ..][0..4], 16) catch {
            i += 6;
            continue;
        };
        if (unit >= 0xd800 and unit <= 0xdbff and i + 12 <= bytes.len and std.mem.eql(u8, bytes[i + 6 ..][0..2], "\\u")) {
            const low = std.fmt.parseInt(u16, bytes[i + 8 ..][0..4], 16) catch 0;
            if (low >= 0xdc00 and low <= 0xdfff) {
                i += 12;
                continue;
            }
        }
        if (unit >= 0xd800 and unit <= 0xdfff) @memcpy(result[i + 2 ..][0..4], "fffd");
        i += 6;
    }
    return result;
}

/// Whether the vector agrees; `compared` counts the vectors both sides ran.
fn agree(realm: up.Realm, entry: Value, index: usize, compared: *usize) !bool {
    const args = get(entry, "pattern").?.array.items;
    var engine_pattern = construct(realm, args) catch return true;
    defer engine_pattern.deinit(A);
    if (engine_pattern.hasRegexpGroups() or engine_pattern.ignore_case) return true;
    var direct = construct(null, args) catch |err| {
        std.debug.print("DIRECT\t{d}\tconstructor\t{s}\n", .{ index, @errorName(err) });
        return false;
    };
    defer direct.deinit(A);
    var passed = true;
    inline for (names) |name| {
        if (!std.mem.eql(u8, @field(engine_pattern, name).pattern_string, @field(direct, name).pattern_string)) {
            std.debug.print("DIRECT\t{d}\tpattern-{s}\n", .{ index, name });
            passed = false;
        }
    }
    const inputs = if (get(entry, "inputs")) |v| v.array.items else &.{};
    const input = matchingInput(if (inputs.len > 0) inputs[0] else .null);
    const base = if (inputs.len > 1) string(inputs[1]) else null;
    const by_engine: ?bool = up.testMatchInput(A, realm, &engine_pattern, input, base) catch |err| switch (err) {
        error.InvalidInput => null,
        else => return err,
    };
    const by_direct: ?bool = up.testMatchInput(A, null, &direct, input, base) catch |err| switch (err) {
        error.InvalidInput => null,
        else => {
            std.debug.print("DIRECT\t{d}\ttest\t{s}\n", .{ index, @errorName(err) });
            return false;
        },
    };
    compared.* += 1;
    if (by_engine != by_direct) {
        std.debug.print("DIRECT\t{d}\ttest\tengine={?}\tdirect={?}\n", .{ index, by_engine, by_direct });
        passed = false;
    }
    return passed;
}

test "the engine-free matcher agrees with V8 on every group-free upstream URLPattern vector" {
    const page = try harness.Page.open();
    defer page.close();
    const bytes = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "tests/wpt/urlpattern/resources/urlpatterntestdata.json", A, .limited(2 << 20));
    defer A.free(bytes);
    const scalar_json = try jsonUSVStrings(bytes);
    defer A.free(scalar_json);
    const parsed = try std.json.parseFromSlice(Value, A, scalar_json, .{});
    defer parsed.deinit();
    var failed: usize = 0;
    var compared: usize = 0;
    for (parsed.value.array.items, 0..) |entry, i| {
        if (!try agree(page.realm, entry, i, &compared)) failed += 1;
    }
    std.debug.print("URLPattern direct agreement: {d} group-free vectors compared, {d} disagree\n", .{ compared, failed });
    // Most vectors are group-free: a guard that compares almost nothing is
    // no guard.
    try std.testing.expect(compared > 150);
    try std.testing.expectEqual(@as(usize, 0), failed);
}
