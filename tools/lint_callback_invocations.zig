//! lint-callbacks: a callback is invoked through its generated invoker, never
//! by hand (lane bindfix2, [ruling bindfix2-4]).
//!
//! WebIDL "invoke a callback function" (3.12), "construct a callback
//! function" and "call a user object's operation" (3.11) convert each IDL
//! argument to a JavaScript value in F's associated realm (steps 5 and 10)
//! and the completion's value to the callback's return type (step 13). The
//! codegen writes that conversion from the IDL: every callback function has
//! `callbacks.call.<Type>.invoke` (and `construct`, or `invokePromiseResolve`
//! for a promise type) over its typed `Args`, and every callback interface
//! operation `interfaces.<Interface>.invoke_<op>` (lane bind1 batch B6). A
//! host that calls the engine's invocation operations itself builds its own
//! JavaScript arguments - another realm's Array (the fw2 lesson), the
//! WindowProxy as an animation frame's `this` - so the conversion is not the
//! generated one. Lane bindfix2 moved the last 17 such sites onto their
//! invokers; this keeps the count at zero.
//!
//! What is flagged, in src/**/*.zig through std.zig.Tokenizer (so comments
//! and string literals never are): a `.` followed by one of the engine's
//! callback invocation operations - the untyped `invokeCallbackFunction`,
//! `constructCallbackFunction` and `callUserObjectOperation`, and the typed
//! `invokeCallbackFunctionAs`, `constructCallbackFunctionAs`,
//! `callUserObjectOperationAs` and `invokeCallbackFunctionToPromise`, whose
//! only callers are the generated invokers.
//!
//! Not scanned: the protocol that declares the operations
//! (src/runtime/engine_protocol.zig), the engine adapters that implement them
//! (src/runtime/engines/), the generated layer that calls them
//! (src/webidl/callbacks/, src/webidl/interfaces/), the generator that writes
//! those calls as text (src/webidl/codegen/) and codegen's unbuilt stubs
//! (src/webidl/impls_tmp/). tests/ is not scanned either: the adapter's own
//! tests exercise the operations, and the WPT runner's test driver calls its
//! harness function, which has no IDL callback type ([ruling bindfix2-4]).
//!
//! One site is allowed by name (`allowed`), with its reason: a conversion the
//! generated Args cannot express. The count there must match exactly, so the
//! exception neither grows nor outlives its site.
//!
//! Not a ratchet: there is no baseline, and any other use fails.
//!
//!   zig build lint-callbacks      (part of `zig build test`)

const std = @import("std");
const stdout_stream = @import("stdout_stream.zig");

/// The tree held to the rule.
const scanned_root = "src";

/// Paths of src/ that are not held to it, each with its reason above.
const exempt_prefixes = [_][]const u8{
    "src/runtime/engine_protocol.zig",
    "src/runtime/engines/",
    "src/webidl/callbacks/",
    "src/webidl/interfaces/",
    "src/webidl/codegen/",
    "src/webidl/impls_tmp/",
};

/// The engine's callback invocation operations (engine_protocol.zig 4.4).
pub const operations = [_][]const u8{
    "invokeCallbackFunction",
    "constructCallbackFunction",
    "callUserObjectOperation",
    "invokeCallbackFunctionAs",
    "constructCallbackFunctionAs",
    "callUserObjectOperationAs",
    "invokeCallbackFunctionToPromise",
};

/// A site allowed by name: its file, the operation, how many uses, and why.
pub const Allowed = struct {
    path: []const u8,
    operation: []const u8,
    count: usize,
    reason: []const u8,
};

/// The one ruled exception ([ruling bindfix2-2]). ReportingObserverCallback's
/// sequence<Report> holds each Report's `body`, typed as the memberless base
/// dictionary ReportBody: a literal WebIDL 3.2.18 conversion makes every body
/// `{}`. dom.reporting converts each body with its own dictionary (lesson
/// spec-compliance-a-dictionary-member-typed-as-its-base-converts-with-the-
/// values-own-dictionary.md; WebKit's union of body dictionaries is not valid
/// WebIDL), makes the Array in F's realm, and invokes through the typed
/// operation with the generated Return and return_options.
pub const allowed = [_]Allowed{
    .{
        .path = "src/dom/reporting.zig",
        .operation = "invokeCallbackFunctionAs",
        .count = 1,
        .reason = "ReportingObserverCallback: each Report body converts with its own dictionary ([ruling bindfix2-2])",
    },
};

/// Whether `path` (from the repo root, `/`-separated) is held to the rule.
pub fn isScanned(path: []const u8) bool {
    if (!std.mem.endsWith(u8, path, ".zig")) return false;
    if (!std.mem.startsWith(u8, path, scanned_root ++ "/")) return false;
    if (std.mem.indexOf(u8, path, ".zig-cache/") != null) return false;
    for (exempt_prefixes) |prefix| if (std.mem.startsWith(u8, path, prefix)) return false;
    return true;
}

/// One use of an invocation operation: its 1-based line and column and the
/// operation's name (a slice of `operations`).
pub const Use = struct {
    line: usize,
    column: usize,
    operation: []const u8,
};

fn operationNamed(name: []const u8) ?[]const u8 {
    for (operations) |operation| if (std.mem.eql(u8, name, operation)) return operation;
    return null;
}

/// Every use of an invocation operation in `source`.
pub fn uses(gpa: std.mem.Allocator, source: [:0]const u8) !std.ArrayList(Use) {
    var found: std.ArrayList(Use) = .empty;
    errdefer found.deinit(gpa);
    var tokenizer = std.zig.Tokenizer.init(source);
    var previous: std.zig.Token.Tag = .eof;
    while (true) {
        const token = tokenizer.next();
        if (token.tag == .eof) break;
        defer previous = token.tag;
        if (token.tag != .identifier or previous != .period) continue;
        const operation = operationNamed(source[token.loc.start..token.loc.end]) orelse continue;
        const line_start = if (std.mem.lastIndexOfScalar(u8, source[0..token.loc.start], '\n')) |nl| nl + 1 else 0;
        try found.append(gpa, .{
            .line = std.mem.count(u8, source[0..line_start], "\n") + 1,
            .column = token.loc.start - line_start + 1,
            .operation = operation,
        });
    }
    return found;
}

fn allowedCount(path: []const u8, operation: []const u8) ?usize {
    for (allowed) |site| {
        if (std.mem.eql(u8, site.path, path) and std.mem.eql(u8, site.operation, operation)) return site.count;
    }
    return null;
}

/// What `check` found: the uses that fail the rule, and the allowed sites
/// whose count did not match (each also fails).
pub const Result = struct {
    hand_built: usize,
    allowed_uses: usize,
    mismatched_allowances: usize,

    pub fn passes(self: Result) bool {
        return self.hand_built == 0 and self.mismatched_allowances == 0;
    }
};

/// Check every scanned file under `dir`'s src/; print each failing use, and
/// each allowed site whose count is not its own, to `out`.
pub fn check(io: std.Io, gpa: std.mem.Allocator, dir: std.Io.Dir, out: *std.Io.Writer) !Result {
    var result: Result = .{ .hand_built = 0, .allowed_uses = 0, .mismatched_allowances = 0 };
    var seen: [allowed.len]usize = @splat(0);
    var root = dir.openDir(io, scanned_root, .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound => return result,
        else => return err,
    };
    defer root.close(io);
    var walker = try root.walk(gpa);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        const path = try std.fmt.allocPrint(gpa, "{s}/{s}", .{ scanned_root, entry.path });
        defer gpa.free(path);
        std.mem.replaceScalar(u8, path, '\\', '/');
        if (!isScanned(path)) continue;
        const source = try dir.readFileAllocOptions(io, path, gpa, .limited(64 << 20), .of(u8), 0);
        defer gpa.free(source);
        var found = try uses(gpa, source);
        defer found.deinit(gpa);
        for (found.items) |use| {
            if (allowedCount(path, use.operation) != null) {
                for (allowed, 0..) |site, i| {
                    if (std.mem.eql(u8, site.path, path) and std.mem.eql(u8, site.operation, use.operation)) seen[i] += 1;
                }
                result.allowed_uses += 1;
                continue;
            }
            result.hand_built += 1;
            try out.print("{s}:{d}:{d}: error: a callback invoked by hand (engine.{s}): call its generated invoker - callbacks.call.<Type>.invoke for a callback function, interfaces.<Interface>.invoke_<op> for a callback interface - so each argument is converted in F's realm and the result to the return type the WebIDL way (tools/lint_callback_invocations.zig)\n", .{ path, use.line, use.column, use.operation });
        }
    }
    for (allowed, seen) |site, count| {
        if (count == site.count) continue;
        result.mismatched_allowances += 1;
        try out.print("{s}: error: {d} use(s) of engine.{s}, but {d} are allowed there ({s}): change the site or the allowance in tools/lint_callback_invocations.zig with its ruling\n", .{ site.path, count, site.operation, site.count, site.reason });
    }
    return result;
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var stdout_buf: [4096]u8 = undefined;
    var stdout_writer = stdout_stream.writer(io, &stdout_buf);
    const out = &stdout_writer.interface;
    defer out.flush() catch {};

    const result = try check(io, init.gpa, std.Io.Dir.cwd(), out);
    if (!result.passes()) {
        try out.print("\nlint-callbacks: {d} hand-built callback invocation(s) in src/, {d} allowed site(s) off their count (tools/lint_callback_invocations.zig).\n", .{ result.hand_built, result.mismatched_allowances });
        try out.flush();
        std.process.exit(1);
    }
    try out.print("lint-callbacks: 0 hand-built callback invocations in src/; {d} allowed by name.\n", .{result.allowed_uses});
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

fn usesOf(source: [:0]const u8) !std.ArrayList(Use) {
    return uses(testing.allocator, source);
}

test "every invocation operation through a field access is found; a comment, a string or another name is not" {
    var found = try usesOf(
        \\// engine.invokeCallbackFunction(realm, ...) in a comment
        \\/// and in a doc comment: engine.callUserObjectOperation
        \\const text = "engine.invokeCallbackFunctionAs(";
        \\fn f() void {
        \\    _ = engine.invokeCallbackFunction(realm, "X", &cb, .undefined, &.{}, .rethrow);
        \\    _ = engine.constructCallbackFunction(realm, "X", &cb, &.{});
        \\    _ = engine.callUserObjectOperation(realm, "X", &cb, "op", .undefined, &.{}, .rethrow);
        \\    _ = engine.invokeCallbackFunctionAs(void, .{}, realm, &cb, .undefined, .{}, .rethrow, a);
        \\    _ = engine.constructCallbackFunctionAs(void, .{}, realm, &cb, .{}, a);
        \\    _ = engine.callUserObjectOperationAs(void, .{}, realm, &cb, "op", .undefined, .{}, .rethrow, a);
        \\    _ = engine.invokeCallbackFunctionToPromise(.webidl, "X", realm, &cb, .undefined, .{});
        \\    const alias = @import("engine").invokeCallbackFunction;
        \\    _ = callbacks.call.MutationCallback.invoke(realm, &cb, .undefined, args, .rethrow, a);
        \\    _ = engine.invokeCallbackFunctionWithSomethingElse(realm);
        \\    _ = invokeCallbackFunction;
        \\}
    );
    defer found.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 8), found.items.len);
    try testing.expectEqual(@as(usize, 5), found.items[0].line);
    try testing.expectEqual(@as(usize, 16), found.items[0].column);
    try testing.expectEqualStrings("invokeCallbackFunction", found.items[0].operation);
    try testing.expectEqualStrings("constructCallbackFunction", found.items[1].operation);
    try testing.expectEqualStrings("callUserObjectOperation", found.items[2].operation);
    try testing.expectEqualStrings("invokeCallbackFunctionAs", found.items[3].operation);
    try testing.expectEqualStrings("constructCallbackFunctionAs", found.items[4].operation);
    try testing.expectEqualStrings("callUserObjectOperationAs", found.items[5].operation);
    try testing.expectEqualStrings("invokeCallbackFunctionToPromise", found.items[6].operation);
    try testing.expectEqual(@as(usize, 12), found.items[7].line);
}

test "src/ is scanned except the protocol, the adapters, the generated layer, the generator and its stubs" {
    try testing.expect(isScanned("src/dom/reporting.zig"));
    try testing.expect(isScanned("src/webidl/impls/MutationObserver.zig"));
    try testing.expect(isScanned("src/browser/Context.zig"));
    try testing.expect(isScanned("src/runtime/gc_integration.zig"));
    try testing.expect(!isScanned("src/runtime/engine_protocol.zig"));
    try testing.expect(!isScanned("src/runtime/engines/v8/protocol_callbacks.zig"));
    try testing.expect(!isScanned("src/runtime/engines/jsc/protocol.zig"));
    try testing.expect(!isScanned("src/webidl/callbacks/MutationCallback.zig"));
    try testing.expect(!isScanned("src/webidl/interfaces/EventListener.zig"));
    try testing.expect(!isScanned("src/webidl/codegen/generator.zig"));
    try testing.expect(!isScanned("src/webidl/impls_tmp/EventTarget.zig"));
    try testing.expect(!isScanned("tests/wpt_runner/test_driver.zig"));
    try testing.expect(!isScanned("tests/v8/construct_callback_function_test.zig"));
    try testing.expect(!isScanned("src/dom/notes.md"));
    try testing.expect(!isScanned("src/.zig-cache/o/x.zig"));
}

test "the allowance names one site with its ruling" {
    try testing.expectEqual(@as(usize, 1), allowed.len);
    try testing.expectEqualStrings("src/dom/reporting.zig", allowed[0].path);
    try testing.expectEqualStrings("invokeCallbackFunctionAs", allowed[0].operation);
    try testing.expectEqual(@as(usize, 1), allowed[0].count);
    try testing.expect(std.mem.indexOf(u8, allowed[0].reason, "[ruling bindfix2-2]") != null);
}

fn writeFixture(dir: std.Io.Dir, io: std.Io, path: []const u8, data: []const u8) !void {
    if (std.fs.path.dirname(path)) |parent| try dir.createDirPath(io, parent);
    try dir.writeFile(io, .{ .sub_path = path, .data = data });
}

test "check flags a hand-built invocation with its place, skips the exempt paths, and holds the allowance to its count" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const io = testing.io;
    try writeFixture(tmp.dir, io, "src/html/worker_host.zig", "fn f() void {\n    _ = engine.invokeCallbackFunction(realm, \"FrameRequestCallback\", &cb, .undefined, &.{}, .rethrow);\n}\n");
    try writeFixture(tmp.dir, io, "src/runtime/engines/v8/protocol_callbacks.zig", "fn g() void { _ = engine.invokeCallbackFunction(r); }\n");
    try writeFixture(tmp.dir, io, "src/webidl/callbacks/MutationCallback.zig", "fn h() void { _ = engine.invokeCallbackFunctionAs(void, .{}, r); }\n");
    try writeFixture(tmp.dir, io, "src/dom/reporting.zig", "fn r() void { _ = engine.invokeCallbackFunctionAs(void, .{}, r); }\n");
    var buf: [8192]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buf);
    const result = try check(io, testing.allocator, tmp.dir, &w);
    try testing.expectEqual(@as(usize, 1), result.hand_built);
    try testing.expectEqual(@as(usize, 1), result.allowed_uses);
    try testing.expectEqual(@as(usize, 0), result.mismatched_allowances);
    try testing.expect(!result.passes());
    const text = w.buffered();
    try testing.expect(std.mem.indexOf(u8, text, "src/html/worker_host.zig:2:16: error: a callback invoked by hand (engine.invokeCallbackFunction)") != null);
    try testing.expect(std.mem.indexOf(u8, text, "protocol_callbacks") == null);
    try testing.expect(std.mem.indexOf(u8, text, "MutationCallback") == null);
    try testing.expect(std.mem.indexOf(u8, text, "reporting.zig") == null);
}

test "an allowed site with a second use, or with none left, fails" {
    const io = testing.io;
    {
        var tmp = testing.tmpDir(.{});
        defer tmp.cleanup();
        try writeFixture(tmp.dir, io, "src/dom/reporting.zig", "fn r() void {\n    _ = engine.invokeCallbackFunctionAs(void, .{}, r);\n    _ = engine.invokeCallbackFunctionAs(void, .{}, r);\n}\n");
        var buf: [4096]u8 = undefined;
        var w: std.Io.Writer = .fixed(&buf);
        const result = try check(io, testing.allocator, tmp.dir, &w);
        try testing.expectEqual(@as(usize, 0), result.hand_built);
        try testing.expectEqual(@as(usize, 1), result.mismatched_allowances);
        try testing.expect(std.mem.indexOf(u8, w.buffered(), "src/dom/reporting.zig: error: 2 use(s) of engine.invokeCallbackFunctionAs, but 1 are allowed there") != null);
    }
    {
        var tmp = testing.tmpDir(.{});
        defer tmp.cleanup();
        try writeFixture(tmp.dir, io, "src/dom/reporting.zig", "fn r() void {}\n");
        var buf: [4096]u8 = undefined;
        var w: std.Io.Writer = .fixed(&buf);
        const result = try check(io, testing.allocator, tmp.dir, &w);
        try testing.expectEqual(@as(usize, 1), result.mismatched_allowances);
        try testing.expect(!result.passes());
    }
    {
        // The allowance is for that operation there: another operation in
        // the same file is a hand-built invocation.
        var tmp = testing.tmpDir(.{});
        defer tmp.cleanup();
        try writeFixture(tmp.dir, io, "src/dom/reporting.zig", "fn r() void {\n    _ = engine.invokeCallbackFunctionAs(void, .{}, r);\n    _ = engine.invokeCallbackFunction(r);\n}\n");
        var buf: [4096]u8 = undefined;
        var w: std.Io.Writer = .fixed(&buf);
        const result = try check(io, testing.allocator, tmp.dir, &w);
        try testing.expectEqual(@as(usize, 1), result.hand_built);
        try testing.expectEqual(@as(usize, 0), result.mismatched_allowances);
    }
}
