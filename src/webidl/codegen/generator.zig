//! WebIDL Code Generator
//!
//! This module provides the main code generation function that ties together
//! all the other codegen modules.

const std = @import("std");
const types = @import("types.zig");
const parser = @import("parser.zig");
const setlike_mod = @import("setlike.zig");
const maplike_mod = @import("maplike.zig");
const writer = @import("writer.zig");
const files = @import("files.zig");
const refs = @import("refs.zig");
const ir_mod = @import("ir.zig");
const config_mod = @import("config.zig");
const overload = @import("overload.zig");
const reflect = @import("reflect.zig");
const argument_unions = @import("argument_unions.zig");
const union_arms = @import("union_arms.zig");
const special_operations = @import("special_operations.zig");
const host = @import("host");
const format = @import("format.zig");
const CodegenConfig = config_mod.CodegenConfig;

/// Escape a name if it's a Zig keyword (e.g., "type" -> "@\"type\"")
fn escapeIfKeyword(name: []const u8) []const u8 {
    if (isZigKeyword(name)) {
        // Return the escaped version - these are compile-time known strings
        // so we can use static strings for common keywords
        if (std.mem.eql(u8, name, "type")) return "@\"type\"";
        if (std.mem.eql(u8, name, "error")) return "@\"error\"";
        if (std.mem.eql(u8, name, "defer")) return "@\"defer\"";
        if (std.mem.eql(u8, name, "return")) return "@\"return\"";
        if (std.mem.eql(u8, name, "var")) return "@\"var\"";
        if (std.mem.eql(u8, name, "const")) return "@\"const\"";
        if (std.mem.eql(u8, name, "fn")) return "@\"fn\"";
        if (std.mem.eql(u8, name, "struct")) return "@\"struct\"";
        if (std.mem.eql(u8, name, "enum")) return "@\"enum\"";
        if (std.mem.eql(u8, name, "union")) return "@\"union\"";
        if (std.mem.eql(u8, name, "opaque")) return "@\"opaque\"";
        if (std.mem.eql(u8, name, "try")) return "@\"try\"";
        if (std.mem.eql(u8, name, "catch")) return "@\"catch\"";
        if (std.mem.eql(u8, name, "async")) return "@\"async\"";
        if (std.mem.eql(u8, name, "await")) return "@\"await\"";
        if (std.mem.eql(u8, name, "suspend")) return "@\"suspend\"";
        if (std.mem.eql(u8, name, "resume")) return "@\"resume\"";
        if (std.mem.eql(u8, name, "export")) return "@\"export\"";
        if (std.mem.eql(u8, name, "extern")) return "@\"extern\"";
        if (std.mem.eql(u8, name, "pub")) return "@\"pub\"";
        if (std.mem.eql(u8, name, "inline")) return "@\"inline\"";
        if (std.mem.eql(u8, name, "comptime")) return "@\"comptime\"";
        if (std.mem.eql(u8, name, "callconv")) return "@\"callconv\"";
        if (std.mem.eql(u8, name, "test")) return "@\"test\"";
        if (std.mem.eql(u8, name, "and")) return "@\"and\"";
        if (std.mem.eql(u8, name, "or")) return "@\"or\"";
        if (std.mem.eql(u8, name, "switch")) return "@\"switch\"";
        if (std.mem.eql(u8, name, "if")) return "@\"if\"";
        if (std.mem.eql(u8, name, "else")) return "@\"else\"";
        if (std.mem.eql(u8, name, "while")) return "@\"while\"";
        if (std.mem.eql(u8, name, "for")) return "@\"for\"";
        if (std.mem.eql(u8, name, "break")) return "@\"break\"";
        if (std.mem.eql(u8, name, "continue")) return "@\"continue\"";
        if (std.mem.eql(u8, name, "unreachable")) return "@\"unreachable\"";
        if (std.mem.eql(u8, name, "anytype")) return "@\"anytype\"";
        if (std.mem.eql(u8, name, "anyframe")) return "@\"anyframe\"";
        if (std.mem.eql(u8, name, "anyerror")) return "@\"anyerror\"";
        if (std.mem.eql(u8, name, "anyopaque")) return "@\"anyopaque\"";
        if (std.mem.eql(u8, name, "align")) return "@\"align\"";
        // Fallback - shouldn't happen if isZigKeyword is in sync
        return name;
    }
    return name;
}

/// Check if a name is a Zig reserved keyword
fn isZigKeyword(name: []const u8) bool {
    const keywords = [_][]const u8{
        "error",    "type",        "defer",   "return",   "var",      "const",     "fn",       "struct",
        "enum",     "union",       "opaque",  "try",      "catch",    "async",     "await",    "suspend",
        "resume",   "export",      "extern",  "pub",      "inline",   "comptime",  "callconv", "test",
        "and",      "or",          "switch",  "if",       "else",     "while",     "for",      "break",
        "continue", "unreachable", "anytype", "anyframe", "anyerror", "anyopaque", "align",
    };

    for (keywords) |keyword| {
        if (std.mem.eql(u8, name, keyword)) {
            return true;
        }
    }

    return false;
}

/// Check if a name conflicts with impl-specific reserved function names
/// These are functions we generate in every impl file (init, deinit, constructor)
fn isImplReservedName(name: []const u8) bool {
    const reserved = [_][]const u8{
        "init", // Instance initialization function
        "deinit", // Instance cleanup function
        "constructor", // Constructor implementation function
    };

    for (reserved) |r| {
        if (std.mem.eql(u8, name, r)) {
            return true;
        }
    }

    return false;
}

/// Write escaped parameter name for impl file generation
/// For impl-reserved names (init, deinit, constructor), append suffix instead of using @"identifier"
/// because Zig doesn't allow parameter names that shadow declarations even with escaping
fn writeEscapedImplParamName(w: anytype, name: []const u8) !void {
    if (isImplReservedName(name)) {
        // Rename reserved names: init → init_data, deinit → deinit_data, constructor → ctor_data
        try w.print("{s}_data", .{name});
    } else if (isZigKeyword(name)) {
        // Use @"identifier" for Zig keywords
        try w.print("@\"{s}\"", .{name});
    } else {
        // Normal names
        try w.print("{s}", .{name});
    }
}

/// Sanitize a name for use in function names (cannot use @"..." for functions)
/// Converts hyphens to underscores
fn sanitizeFunctionName(allocator: std.mem.Allocator, name: []const u8) ![]const u8 {
    // Check if name contains hyphens
    if (std.mem.indexOfScalar(u8, name, '-')) |_| {
        // Replace hyphens with underscores
        var result = try allocator.alloc(u8, name.len);
        for (name, 0..) |c, i| {
            result[i] = if (c == '-') '_' else c;
        }
        return result;
    }
    // No hyphens, return as-is (no allocation needed)
    return name;
}

/// Deduplicate attributes by name (keep first occurrence)
fn deduplicateAttributes(allocator: std.mem.Allocator, attrs: *std.ArrayList(types.Attribute)) !void {
    if (attrs.items.len <= 1) return;

    var unique = std.ArrayList(types.Attribute).empty;
    defer unique.deinit(allocator);

    var seen = std.StringHashMap(void).init(allocator);
    defer seen.deinit();

    for (attrs.items) |attr| {
        const entry = try seen.getOrPut(attr.name);
        if (!entry.found_existing) {
            // First occurrence - keep it
            try unique.append(allocator, attr);
        }
        // Duplicate - skip it
    }

    // Replace original list with deduplicated one
    attrs.clearRetainingCapacity();
    try attrs.appendSlice(allocator, unique.items);
}

/// Deduplicate constants by name (keep first occurrence)
fn deduplicateConstants(allocator: std.mem.Allocator, constants: *std.ArrayList(types.Constant)) !void {
    if (constants.items.len <= 1) return;

    var unique = std.ArrayList(types.Constant).empty;
    defer unique.deinit(allocator);

    var seen = std.StringHashMap(void).init(allocator);
    defer seen.deinit();

    for (constants.items) |constant| {
        const entry = try seen.getOrPut(constant.name);
        if (!entry.found_existing) {
            // First occurrence - keep it
            try unique.append(allocator, constant);
        }
        // Duplicate - skip it
    }

    // Replace original list with deduplicated one
    constants.clearRetainingCapacity();
    try constants.appendSlice(allocator, unique.items);
}

/// Deduplicate constructors by signature: a constructor restated by a
/// partial interface (or a second IDL source) is one constructor. Two with
/// the same NUMBER of arguments are not the same constructor - keyed on the
/// count, `MediaStream(sequence<MediaStreamTrack> tracks)` was deleted as a
/// duplicate of `MediaStream(MediaStream stream)`, and the overload
/// resolution algorithm never saw it (the same shape as
/// docs/lessons/codegen-deduplicating-operations-by-name-deleted-every.md).
pub fn deduplicateConstructors(allocator: std.mem.Allocator, constructors: *std.ArrayList(types.Constructor)) !void {
    if (constructors.items.len <= 1) return;

    var unique = std.ArrayList(types.Constructor).empty;
    defer unique.deinit(allocator);

    for (constructors.items) |ctor| {
        const duplicate = for (unique.items) |kept| {
            if (sameArgumentList(kept.arguments, ctor.arguments)) break true;
        } else false;
        if (!duplicate) try unique.append(allocator, ctor);
    }

    // Replace original list with deduplicated one
    constructors.clearRetainingCapacity();
    try constructors.appendSlice(allocator, unique.items);
}

/// Key for deduplicating operations by name AND static status
const OperationDedupeKey = struct {
    name: []const u8,
    is_static: bool,

    pub fn hash(self: OperationDedupeKey) u64 {
        var h = std.hash.Wyhash.init(0);
        h.update(self.name);
        h.update(&[_]u8{if (self.is_static) 1 else 0});
        return h.final();
    }

    pub fn eql(self: OperationDedupeKey, other: OperationDedupeKey) bool {
        return self.is_static == other.is_static and std.mem.eql(u8, self.name, other.name);
    }
};

const OperationDedupeContext = struct {
    pub fn hash(_: OperationDedupeContext, key: OperationDedupeKey) u64 {
        return key.hash();
    }
    pub fn eql(_: OperationDedupeContext, a: OperationDedupeKey, b: OperationDedupeKey) bool {
        return a.eql(b);
    }
};

/// Deduplicate operations by name AND static status (keep first occurrence)
/// Static and instance methods with the same name are NOT deduplicated against each other
/// Operations without names (like stringifiers) are always kept
fn deduplicateOperations(allocator: std.mem.Allocator, ops: *std.ArrayList(types.Operation)) !void {
    if (ops.items.len <= 1) return;

    var unique = std.ArrayList(types.Operation).empty;
    defer unique.deinit(allocator);

    var seen = std.HashMap(OperationDedupeKey, void, OperationDedupeContext, std.hash_map.default_max_load_percentage).init(allocator);
    defer seen.deinit();

    for (ops.items) |op| {
        // Operations without names (like stringifiers, getters, setters) are always kept
        const op_name = op.name orelse {
            try unique.append(allocator, op);
            continue;
        };
        const key = OperationDedupeKey{ .name = op_name, .is_static = op.static };
        const entry = try seen.getOrPut(key);
        if (!entry.found_existing) {
            // First occurrence - keep it
            try unique.append(allocator, op);
        }
        // Duplicate - skip it
    }

    // Replace original list with deduplicated one
    ops.clearRetainingCapacity();
    try ops.appendSlice(allocator, unique.items);
}

/// Deduplicate operations by name, static-ness AND argument types, keeping the
/// first occurrence - so overloads survive and repeated definitions of one
/// overload (partial interfaces, overlapping IDL sources) do not.
///
/// "The same types" treats the string types as one: two definitions that
/// differ only in DOMString vs CSSOMString vs USVString are one operation
/// written by two specs - cssom.idl's `setProperty(CSSOMString property, ...)`
/// and the older DOM Level 2 CSS file's `setProperty(in DOMString
/// propertyName, ...)` - and could not be told apart by overload resolution
/// anyway. Optionality is ignored for the same reason.
fn deduplicateOperationSignatures(allocator: std.mem.Allocator, ops: *std.ArrayList(types.Operation)) !void {
    var unique = std.ArrayList(types.Operation).empty;
    defer unique.deinit(allocator);

    outer: for (ops.items) |op| {
        const name = op.name orelse {
            try unique.append(allocator, op);
            continue;
        };
        for (unique.items) |seen| {
            const seen_name = seen.name orelse continue;
            if (seen.static == op.static and std.mem.eql(u8, seen_name, name) and
                sameOverloadSignature(seen, op)) continue :outer;
        }
        try unique.append(allocator, op);
    }

    ops.clearRetainingCapacity();
    try ops.appendSlice(allocator, unique.items);
}

fn sameOverloadSignature(a: types.Operation, b: types.Operation) bool {
    return sameArgumentList(a.arguments, b.arguments);
}

/// Two argument lists declare the same signature: the same types, all
/// string types counting as one (see `sameOverloadSignature`).
fn sameArgumentList(a: []const types.Argument, b: []const types.Argument) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        if (x.variadic != y.variadic) return false;
        const tx = x.idlType.type;
        const ty = y.idlType.type;
        if (isStringTypeName(tx) and isStringTypeName(ty)) continue;
        if (!std.mem.eql(u8, tx, ty)) return false;
    }
    return true;
}

fn isStringTypeName(name: []const u8) bool {
    for ([_][]const u8{ "DOMString", "USVString", "ByteString", "CSSOMString" }) |s| {
        if (std.mem.eql(u8, name, s)) return true;
    }
    return false;
}

/// Generate root.zig file that exports all interfaces
pub fn generateInterfacesRoot(
    allocator: std.mem.Allocator,
    interfaces_path: []const u8,
    interface_names: []const []const u8,
) !void {
    const root_path = try std.fs.path.join(allocator, &.{ interfaces_path, "root.zig" });
    defer allocator.free(root_path);

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    // Write header
    try w.writeAll("//! Auto-generated root file for all WebIDL interfaces\n");
    try w.writeAll("//!\n");
    try w.writeAll("//! This file is AUTO-GENERATED. Do not edit manually.\n");
    try w.writeAll("\n");

    // Sort interface names for deterministic output
    const sorted_names = try allocator.dupe([]const u8, interface_names);
    defer allocator.free(sorted_names);
    std.mem.sort([]const u8, sorted_names, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);

    // Export all interfaces
    for (sorted_names) |name| {
        try w.print("pub const {s} = @import(\"{s}.zig\").{s};\n", .{ name, name, name });
    }

    try writer.writeRootInstallHooks(w, "interface");

    try file_writer.finish(root_path);
}

/// Generate root.zig file that exports all implementations
pub fn generateImplsRoot(
    allocator: std.mem.Allocator,
    impls_path: []const u8,
    interface_names: []const []const u8,
    namespace_names: []const []const u8,
) !void {
    const root_path = try std.fs.path.join(allocator, &.{ impls_path, "root.zig" });
    defer allocator.free(root_path);

    const io = host.io();
    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    // Write header
    try w.writeAll("//! Auto-generated root file for all WebIDL implementations\n");
    try w.writeAll("//!\n");
    try w.writeAll("//! This file is AUTO-GENERATED and will be overwritten.\n");
    try w.writeAll("\n");

    // Sort interface names for deterministic output
    const sorted_names = try allocator.dupe([]const u8, interface_names);
    defer allocator.free(sorted_names);
    std.mem.sort([]const u8, sorted_names, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);

    // Export all interface implementations
    for (sorted_names) |name| {
        // Check if implementation file exists
        const impl_filename = try std.fmt.allocPrint(allocator, "{s}.zig", .{name});
        defer allocator.free(impl_filename);

        const impl_path = try std.fs.path.join(allocator, &.{ impls_path, impl_filename });
        defer allocator.free(impl_path);

        host.cwd().access(io, impl_path, .{}) catch {
            // File doesn't exist - export a stub that will fail at compile time
            try w.print("pub const {s} = @compileError(\"Implementation for {s} not found. Create {s}/{s}.zig\");\n", .{ name, name, impls_path, name });
            continue;
        };

        // File exists - import it as namespace (impl files don't have struct types)
        try w.print("pub const {s} = @import(\"{s}\");\n", .{ name, name });
    }

    // Export all namespace implementations
    const sorted_ns_names = try allocator.dupe([]const u8, namespace_names);
    defer allocator.free(sorted_ns_names);
    std.mem.sort([]const u8, sorted_ns_names, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);

    for (sorted_ns_names) |name| {
        const impl_filename = try std.fmt.allocPrint(allocator, "{s}.zig", .{name});
        defer allocator.free(impl_filename);

        const impl_path = try std.fs.path.join(allocator, &.{ impls_path, impl_filename });
        defer allocator.free(impl_path);

        host.cwd().access(io, impl_path, .{}) catch {
            // File doesn't exist - skip it
            continue;
        };

        // File exists - import it (namespaces use same naming as interfaces)
        try w.print("pub const {s} = @import(\"{s}\");\n", .{ name, name });
    }

    try file_writer.finish(root_path);
}

/// Generate root.zig file that exports all typedefs
pub fn generateTypedefsRoot(
    allocator: std.mem.Allocator,
    typedefs_path: []const u8,
    typedef_names: []const []const u8,
) !void {
    const root_path = try std.fs.path.join(allocator, &.{ typedefs_path, "root.zig" });
    defer allocator.free(root_path);

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    try w.writeAll("//! Auto-generated\n");

    const sorted_names = try allocator.dupe([]const u8, typedef_names);
    defer allocator.free(sorted_names);
    std.mem.sort([]const u8, sorted_names, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);

    for (sorted_names) |name| {
        try w.print("pub const {s} = @import(\"{s}.zig\").{s};\n", .{ name, name, name });
    }

    try file_writer.finish(root_path);
}

/// Generate root.zig file that exports all dictionaries
pub fn generateDictionariesRoot(
    allocator: std.mem.Allocator,
    dictionaries_path: []const u8,
    dictionary_names: []const []const u8,
) !void {
    const root_path = try std.fs.path.join(allocator, &.{ dictionaries_path, "root.zig" });
    defer allocator.free(root_path);

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    try w.writeAll("//! Auto-generated\n");

    const sorted_names = try allocator.dupe([]const u8, dictionary_names);
    defer allocator.free(sorted_names);
    std.mem.sort([]const u8, sorted_names, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);

    for (sorted_names) |name| {
        try w.print("pub const {s} = @import(\"{s}.zig\").{s};\n", .{ name, name, name });
    }

    try file_writer.finish(root_path);
}

/// Generate root.zig file that exports all enums
pub fn generateEnumsRoot(
    allocator: std.mem.Allocator,
    enums_path: []const u8,
    enum_names: []const []const u8,
) !void {
    const root_path = try std.fs.path.join(allocator, &.{ enums_path, "root.zig" });
    defer allocator.free(root_path);

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    try w.writeAll("//! Auto-generated\n");

    const sorted_names = try allocator.dupe([]const u8, enum_names);
    defer allocator.free(sorted_names);
    std.mem.sort([]const u8, sorted_names, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);

    for (sorted_names) |name| {
        try w.print("pub const {s} = @import(\"{s}.zig\").{s};\n", .{ name, name, name });
    }

    try file_writer.finish(root_path);
}

/// Generate root.zig file that exports all callbacks
pub fn generateCallbacksRoot(
    allocator: std.mem.Allocator,
    callbacks_path: []const u8,
    callback_names: []const []const u8,
) !void {
    const root_path = try std.fs.path.join(allocator, &.{ callbacks_path, "root.zig" });
    defer allocator.free(root_path);

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    try w.writeAll("//! Auto-generated\n");

    const sorted_names = try allocator.dupe([]const u8, callback_names);
    defer allocator.free(sorted_names);
    std.mem.sort([]const u8, sorted_names, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);

    for (sorted_names) |name| {
        try w.print("pub const {s} = @import(\"{s}.zig\").{s};\n", .{ name, name, name });
    }
    try w.writeAll("\n/// Generated callback modules (`Return`, `Args`, `invoke`, `construct`).\n");
    try w.writeAll("pub const call = struct {\n");
    for (sorted_names) |name| {
        try w.print("    pub const {s} = @import(\"{s}.zig\");\n", .{ name, name });
    }
    try w.writeAll("};\n");

    try file_writer.finish(root_path);
}

/// Generate root.zig file that exports all namespaces
pub fn generateNamespacesRoot(
    allocator: std.mem.Allocator,
    namespaces_path: []const u8,
    namespace_names: []const []const u8,
) !void {
    const root_path = try std.fs.path.join(allocator, &.{ namespaces_path, "root.zig" });
    defer allocator.free(root_path);

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    try w.writeAll("//! Auto-generated\n");

    const sorted_names = try allocator.dupe([]const u8, namespace_names);
    defer allocator.free(sorted_names);
    std.mem.sort([]const u8, sorted_names, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);

    for (sorted_names) |name| {
        try w.print("pub const {s} = @import(\"{s}.zig\").{s};\n", .{ name, name, name });
    }

    try file_writer.finish(root_path);
}

/// Generate root.zig file that exports all mixins
pub fn generateMixinsRoot(
    allocator: std.mem.Allocator,
    mixins_path: []const u8,
    mixin_names: []const []const u8,
) !void {
    const root_path = try std.fs.path.join(allocator, &.{ mixins_path, "root.zig" });
    defer allocator.free(root_path);

    // Ensure the mixins directory exists
    const io = host.io();
    host.cwd().createDirPath(io, mixins_path) catch |err| switch (err) {
        error.PathAlreadyExists => {},
        else => return err,
    };

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    try w.writeAll("//! Auto-generated root file for all WebIDL mixins\n\n");

    const sorted_names = try allocator.dupe([]const u8, mixin_names);
    defer allocator.free(sorted_names);
    std.mem.sort([]const u8, sorted_names, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);

    for (sorted_names) |name| {
        try w.print("pub const {s} = @import(\"{s}.zig\");\n", .{ name, name });
    }

    try writer.writeRootInstallHooks(w, "mixin");

    try file_writer.finish(root_path);
}

/// Whether a member came from an included mixin (all mixins are inherited).
fn inheritsMember(mixin: ?[]const u8) bool {
    return mixin != null;
}

/// Whether the interface or mixin `name`'s instances are elements, and so the
/// reflected target (HTML 2.6.1) of its [Reflect*] attributes: an interface
/// that is Element or inherits from it, or a mixin every includer of which is
/// one. ARIAMixin is not: ElementInternals includes it too, and an
/// ElementInternals reflects into its target element's internal content
/// attribute map, not the element's attributes.
pub fn reflectsOnElement(model: *const ir_mod.IR, name: []const u8) bool {
    const iface = model.interfaces.get(name) orelse return false;
    if (!iface.mixin) return isElementInterface(model, name);
    var included = false;
    var it = model.interfaces.iterator();
    while (it.next()) |entry| {
        for (entry.value_ptr.mixins.items) |mixin| {
            if (!std.mem.eql(u8, mixin, name)) continue;
            if (!isElementInterface(model, entry.key_ptr.*)) return false;
            included = true;
        }
    }
    return included;
}

/// Whether `name` is Element or inherits from it.
fn isElementInterface(model: *const ir_mod.IR, name: []const u8) bool {
    var current: ?[]const u8 = name;
    // Bounded: a malformed IDL set could make the chain a cycle.
    var depth: usize = 0;
    while (current) |n| : (depth += 1) {
        if (depth > 64) return false;
        if (std.mem.eql(u8, n, "Element")) return true;
        const iface = model.interfaces.get(n) orelse return false;
        current = iface.inheritance;
    }
    return false;
}

/// A generated mixin module's prelude, after its imports: the impl alias
/// the module's own delegates use, its process-wide hooks and ParentNode's
/// NodeOrString. The alias is NOT pub (src/webidl/AGENTS.md "The impls
/// boundary"): browser and the lib_exports modules import the mixins, and a
/// `pub const impl` would hand each of them a way to the impl. An includer's
/// generated interface asks `@import("impls")` itself.
pub fn writeMixinPrelude(w: anytype, mixin_name: []const u8) !void {
    try w.print("const impl = @import(\"impls\").{s};\n", .{mixin_name});
    try w.writeAll("\n");
    try writer.writeInstallHooks(w, mixin_name, "");
    // ParentNode's NodeOrString, a type its includers' signatures name.
    if (std.mem.eql(u8, mixin_name, "ParentNode")) {
        try w.writeAll("pub const NodeOrString = impl.NodeOrString;\n");
    }
    try w.writeAll("\n");
}

/// Generate a mixin's module: its members' delegates to the mixin's impl.
///
/// An interface that includes the mixin inherits these functions by alias
/// (`pub const get_onclick = mixins.GlobalEventHandlers.get_onclick;`), so
/// they are written exactly as an interface's own delegates are - the same
/// types, [CEReactions], overload delegates and tables - except that a
/// [SameObject] value is cached by each includer, a mixin having no State.
pub fn generateMixin(
    allocator: std.mem.Allocator,
    mixins_path: []const u8,
    mixin: @import("ir.zig").Interface,
    model: *const ir_mod.IR,
) !void {
    const type_registry = &model.type_registry;
    const mixin_name = mixin.name;

    const file_name = try std.fmt.allocPrint(allocator, "{s}.zig", .{mixin_name});
    defer allocator.free(file_name);
    const file_path = try std.fs.path.join(allocator, &.{ mixins_path, file_name });
    defer allocator.free(file_path);

    // Ensure the mixins directory exists
    const io = host.io();
    host.cwd().createDirPath(io, mixins_path) catch |err| switch (err) {
        error.PathAlreadyExists => {},
        else => return err,
    };

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    try w.print("//! Auto-generated mixin: {s}\n", .{mixin_name});
    try w.writeAll("//! Its members' delegates to the mixin's impl, which every interface that\n");
    try w.writeAll("//! includes it inherits by alias.\n\n");

    const member_refs = try refs.collectMemberReferences(allocator, mixin.members.items);
    defer {
        for (member_refs) |ref| allocator.free(ref);
        allocator.free(member_refs);
    }
    try writer.writeImports(w, mixin_name, null, &.{}, member_refs, type_registry);
    try w.writeAll("\n");
    try writeMixinPrelude(w, mixin_name);

    var attrs = std.ArrayList(types.Attribute).empty;
    defer attrs.deinit(allocator);
    var ops = std.ArrayList(types.Operation).empty;
    defer ops.deinit(allocator);
    for (mixin.members.items) |member| {
        if (member.asAttribute()) |attr| try attrs.append(allocator, attr);
        if (member.asOperation()) |op| if (op.name != null) try ops.append(allocator, op);
    }
    // As for an interface's own members (generateInterfaceFile): every
    // overload for the overload table, the first of each name for the rest.
    try deduplicateAttributes(allocator, &attrs);
    var overload_ops = try ops.clone(allocator);
    defer overload_ops.deinit(allocator);
    try deduplicateOperationSignatures(allocator, &overload_ops);
    try deduplicateOperations(allocator, &ops);

    const impl_name = try std.fmt.allocPrint(allocator, "{s}Impl", .{mixin_name});
    defer allocator.free(impl_name);
    try writer.writeDelegateFunctions(w, impl_name, type_registry, attrs.items, ops.items, overload_ops.items, .{
        .same_object_cache = false,
        .reflect_on_element = reflectsOnElement(model, mixin_name),
        .model = model,
    });

    try file_writer.finish(file_path);
}

/// Check if a typedef has a special hand-written implementation that should not be generated
/// These typedefs are in webidl/types/buffer_sources.zig with proper union types and methods
/// The typedef files of the buffer source types, which re-export the
/// hand-written unions in webidl/types/buffer_sources.zig instead of being
/// generated from their IDL.
const special_typedef_files = std.StaticStringMap([]const u8).initComptime(.{
    .{
        "ArrayBufferView",
        \\//! WebIDL typedef: ArrayBufferView
        \\//!
        \\//! Spec: Union of all typed array types (Int8Array, Uint8Array, etc.) and DataView
        \\//!
        \\//! This file is AUTO-GENERATED. Do not edit manually.
        \\//!
        \\//! Uses the rich implementation from webidl/types/buffer_sources.zig
        \\//! which provides proper union type with 14 typed array variants and full API:
        \\//! - getViewedArrayBuffer(), getByteOffset(), getByteLength()
        \\//! - getTypedArrayName(), getElementSize(), getArrayLength()
        \\//! - isDetached(), asBytes(), and more
        \\
        \\const webidl = @import("webidl");
        \\
        \\pub const ArrayBufferView = webidl.buffer_sources.ArrayBufferView;
        \\
    },
    .{
        "BufferSource",
        \\//! WebIDL typedef: BufferSource
        \\//!
        \\//! Spec: typedef (ArrayBufferView or ArrayBuffer) BufferSource;
        \\//!
        \\//! This file is AUTO-GENERATED. Do not edit manually.
        \\//!
        \\//! Uses the rich implementation from webidl/types/buffer_sources.zig
        \\//! which provides proper union type with asBytes() method and type safety.
        \\
        \\const webidl = @import("webidl");
        \\
        \\pub const BufferSource = webidl.buffer_sources.BufferSource;
        \\
    },
    .{
        "AllowSharedBufferSource",
        \\//! WebIDL typedef: AllowSharedBufferSource
        \\//!
        \\//! Spec: typedef (ArrayBuffer or SharedArrayBuffer or [AllowShared] ArrayBufferView) AllowSharedBufferSource;
        \\//!
        \\//! This file is AUTO-GENERATED. Do not edit manually.
        \\//!
        \\//! Uses the rich implementation from webidl/types/buffer_sources.zig
        \\//! which provides proper union type with SharedArrayBuffer support and asBytes() method.
        \\
        \\const webidl = @import("webidl");
        \\
        \\pub const AllowSharedBufferSource = webidl.buffer_sources.AllowSharedBufferSource;
        \\
    },
});

/// The string types the generated files import from the typedefs module
/// (writer.zig's getImportModule sends DOMString, USVString and ByteString
/// there). Each is a re-export of the runtime string type. Codegen writes
/// these files whether or not an IDL file declares the name; webref's
/// DOM-Style.idl used to declare `typedef dom::DOMString DOMString`, and its
/// removal showed that nothing else did.
pub const string_typedef_names = [_][]const u8{ "DOMString", "USVString", "ByteString" };

/// Write a string typedef's file (see string_typedef_names), unless it
/// already holds these bytes (format.writeIfChanged).
pub fn generateStringTypedef(allocator: std.mem.Allocator, name: []const u8, typedefs_path: []const u8) !void {
    const io = host.io();
    try host.cwd().createDirPath(io, typedefs_path);
    var path_buffer: [64]u8 = undefined;
    const file_name = try std.fmt.bufPrint(&path_buffer, "{s}.zig", .{name});
    const file_path = try std.fs.path.join(allocator, &.{ typedefs_path, file_name });
    defer allocator.free(file_path);
    var content_buffer: [256]u8 = undefined;
    const content = try std.fmt.bufPrint(&content_buffer,
        \\//! WebIDL typedef: {s}
        \\//!
        \\//! This file is AUTO-GENERATED. Do not edit manually.
        \\
        \\const runtime = @import("runtime");
        \\
        \\pub const {s} = runtime.{s};
        \\
    , .{ name, name, name });
    try format.writeIfChanged(allocator, file_path, content);
}

/// Write a buffer source typedef's file (see special_typedef_files), unless
/// it already holds these bytes (format.writeIfChanged).
pub fn generateSpecialTypedef(allocator: std.mem.Allocator, name: []const u8, typedefs_path: []const u8) !void {
    const content = special_typedef_files.get(name) orelse return error.NotASpecialTypedef;
    const io = host.io();
    try host.cwd().createDirPath(io, typedefs_path);
    var file_name_buf: [128]u8 = undefined;
    const file_name = try std.fmt.bufPrint(&file_name_buf, "{s}.zig", .{name});
    const file_path = try std.fs.path.join(allocator, &.{ typedefs_path, file_name });
    defer allocator.free(file_path);
    try format.writeIfChanged(allocator, file_path, content);
}

pub fn isSpecialTypedef(name: []const u8) bool {
    const special_typedefs = [_][]const u8{
        // Buffer source types with rich implementations in buffer_sources.zig
        "ArrayBufferView",
        "BufferSource",
        "AllowSharedBufferSource",
    };

    for (special_typedefs) |special| {
        if (std.mem.eql(u8, name, special)) {
            return true;
        }
    }
    return false;
}

/// Check if a union type is the (Node or DOMString) pattern used by DOM mutation methods
/// This pattern is used by ParentNode.prepend/append/replaceChildren and ChildNode.before/after/replaceWith
fn isNodeOrDOMStringUnion(union_types: []const types.IDLType) bool {
    if (union_types.len != 2) return false;

    var has_node = false;
    var has_string = false;

    for (union_types) |ut| {
        const t = ut.type;
        if (std.mem.eql(u8, t, "Node")) has_node = true;
        if (std.mem.eql(u8, t, "DOMString")) has_string = true;
        // Also handle TrustedScript variant used in some specs
        if (std.mem.eql(u8, t, "TrustedScript")) has_string = true;
    }

    return has_node and has_string;
}

/// Check if a union type is a (TrustedType or DOMString/USVString) pattern
/// These unions are used for Trusted Types API integration but since TrustedTypes
/// are not yet implemented, we treat them as plain DOMString/USVString.
///
/// Matches patterns like:
/// - (TrustedType or DOMString)
/// - (TrustedHTML or DOMString)
/// - (TrustedScript or DOMString)
/// - (TrustedScriptURL or USVString)
fn isTrustedTypeOrStringUnion(union_types: []const types.IDLType) bool {
    if (union_types.len != 2) return false;

    var has_trusted_type = false;
    var has_string = false;

    for (union_types) |ut| {
        const t = ut.type;
        // Check for TrustedTypes (not yet implemented, treat as string)
        if (std.mem.eql(u8, t, "TrustedType")) has_trusted_type = true;
        if (std.mem.eql(u8, t, "TrustedHTML")) has_trusted_type = true;
        if (std.mem.eql(u8, t, "TrustedScript")) has_trusted_type = true;
        if (std.mem.eql(u8, t, "TrustedScriptURL")) has_trusted_type = true;
        // Check for string types
        if (std.mem.eql(u8, t, "DOMString")) has_string = true;
        if (std.mem.eql(u8, t, "USVString")) has_string = true;
    }

    return has_trusted_type and has_string;
}

/// Write a parameter type with proper nullable and variadic handling
/// Handles: nullable types (T?), variadic (T...), and combinations
fn writeParamType(w: anytype, arg: types.Argument, type_registry: ?*const ir_mod.TypeRegistry) !void {
    // Handle optional parameters: optional T becomes webidl.Opt(T)
    // Must happen BEFORE variadic/nullable wrapping
    if (arg.optional) {
        try w.writeAll("webidl.Opt(");
    }

    // Handle variadic parameters: T... becomes []const T
    if (arg.variadic) {
        try w.writeAll("[]const ");
    }

    // Handle nullable parameters: T? becomes ?T (but not for variadic - slice handles null)
    if (arg.idlType.nullable and !arg.variadic) {
        try w.writeAll("?");
    }

    try writeTypeSimple(w, arg.idlType, type_registry);

    // Close optional wrapper
    if (arg.optional) {
        try w.writeAll(")");
    }
}

/// Helper to write a WebIDL type as Zig type string (simplified)
fn writeTypeSimple(w: anytype, webidl_type: types.IDLType, type_registry: ?*const ir_mod.TypeRegistry) !void {
    // Handle union types first
    if (webidl_type.unionTypes) |union_types| {
        if (isNodeOrDOMStringUnion(union_types)) {
            // Use the mixin's NodeOrString type for (Node or DOMString) pattern
            try w.writeAll("mixins.ParentNode.NodeOrString");
            return;
        }
        if (isTrustedTypeOrStringUnion(union_types)) {
            // A Trusted Types sink's union reaches here only as an attribute
            // getter's type (arguments and setters take the named union,
            // argument_unions.zig): the string member's type.
            for (union_types) |ut| {
                if (std.mem.eql(u8, ut.type, "USVString")) {
                    try w.writeAll("runtime.USVString");
                    return;
                }
            }
            try w.writeAll("runtime.DOMString");
            return;
        }
        // Fallback for other union types - use runtime.JSValue for type safety
        try w.writeAll("runtime.JSValue");
        return;
    }

    var type_str = webidl_type.type;

    // Strip namespace prefix if present (e.g., "dom::DOMString" -> "DOMString")
    if (std.mem.indexOf(u8, type_str, "::")) |colon_pos| {
        type_str = type_str[colon_pos + 2 ..];
    }

    // Map common primitive types
    if (std.mem.eql(u8, type_str, "boolean")) {
        try w.writeAll("bool");
    } else if (std.mem.eql(u8, type_str, "byte")) {
        try w.writeAll("i8");
    } else if (std.mem.eql(u8, type_str, "octet")) {
        try w.writeAll("u8");
    } else if (std.mem.eql(u8, type_str, "short")) {
        try w.writeAll("i16");
    } else if (std.mem.eql(u8, type_str, "unsigned short")) {
        try w.writeAll("u16");
    } else if (std.mem.eql(u8, type_str, "long")) {
        try w.writeAll("i32");
    } else if (std.mem.eql(u8, type_str, "unsigned long")) {
        try w.writeAll("u32");
    } else if (std.mem.eql(u8, type_str, "long long")) {
        try w.writeAll("i64");
    } else if (std.mem.eql(u8, type_str, "unsigned long long")) {
        try w.writeAll("u64");
    } else if (std.mem.eql(u8, type_str, "float") or std.mem.eql(u8, type_str, "unrestricted float")) {
        try w.writeAll("f32");
    } else if (std.mem.eql(u8, type_str, "double") or std.mem.eql(u8, type_str, "unrestricted double")) {
        try w.writeAll("f64");
    } else if (std.mem.eql(u8, type_str, "DOMString")) {
        try w.writeAll("runtime.DOMString");
    } else if (std.mem.eql(u8, type_str, "USVString")) {
        try w.writeAll("runtime.USVString");
    } else if (std.mem.eql(u8, type_str, "ByteString")) {
        try w.writeAll("runtime.ByteString");
    } else if (std.mem.eql(u8, type_str, "undefined") or std.mem.eql(u8, type_str, "void")) {
        try w.writeAll("void");
    } else if (std.mem.eql(u8, type_str, "any") or std.mem.eql(u8, type_str, "object")) {
        // Use engine-agnostic JSValue for 'any' and 'object' types
        // This replaces the unsafe *const anyopaque with a tagged union
        try w.writeAll("runtime.JSValue");
    } else {
        // Check type registry if available
        if (type_registry) |reg| {
            if (reg.lookup(type_str)) |kind| {
                switch (kind) {
                    .interface => {
                        // For impl files, interface parameters should be *runtime.Instance
                        // so they can access the runtime object's internal state
                        try w.writeAll("*runtime.Instance");
                    },
                    .callback_interface => {
                        // A callback interface type's value (WebIDL 3.2.16):
                        // the engine protocol's borrowed callback interface.
                        try w.writeAll("runtime.BorrowedCallbackInterface");
                    },
                    .typedef => {
                        // Qualify with module
                        try w.print("typedefs.{s}", .{type_str});
                    },
                    .enum_type => {
                        // Qualify with module
                        try w.print("enums.{s}", .{type_str});
                    },
                    .dictionary => {
                        // Qualify with module
                        try w.print("dictionaries.{s}", .{type_str});
                    },
                    .callback => {
                        // Qualify with callbacks module
                        try w.print("callbacks.{s}", .{type_str});
                    },
                    .namespace => {
                        // Namespaces shouldn't appear as attribute types
                        // but if they do, use runtime.JSValue for safety
                        try w.writeAll("runtime.JSValue");
                    },
                    .mixin => {
                        // Mixins shouldn't appear as attribute types directly
                        // They are merged into interfaces via 'includes' statements
                        try w.writeAll("runtime.JSValue");
                    },
                    .primitive => {
                        // Primitives already handled above
                    },
                }
                return;
            }
        }

        // For unknown types (no registry or not found), use runtime.JSValue
        // This provides type safety instead of the unsafe *const anyopaque
        try w.writeAll("runtime.JSValue");
    }
}

/// Generate implementation stub file with full method stubs
/// NOTE: Always generates to impls_tmp/ directory (gitignored).
/// Developers must manually migrate stubs to impls/ to preserve custom code.
/// An impl stub for one operation, `call_<op_name>`, answering NotImplemented
/// (or null).
fn writeImplOperationStub(
    w: anytype,
    op: types.Operation,
    op_name: []const u8,
    type_reg: anytype,
) !void {
    const is_nullable_return = op.idlType.nullable;

    // A [Default] toJSON has no impl function: the binding runs WebIDL
    // 3.7.7.1.1's default toJSON steps (writer.writeDefaultToJSON).
    if (std.mem.eql(u8, op_name, "toJSON") and types.hasDefaultExtAttr(op)) return;

    try w.print("/// Operation: {s}\n", .{op_name});
    try w.print("pub fn call_{s}(instance: *runtime.Instance", .{op_name});
    for (op.arguments) |arg| {
        try w.writeAll(", ");
        try writeEscapedImplParamName(w, arg.name);
        try w.writeAll(": ");
        try writeParamType(w, arg, type_reg);
    }
    try w.writeAll(") anyerror!");
    // For nullable return types, return ?T instead of T
    if (is_nullable_return) {
        try w.writeAll("?");
    }
    try writeTypeSimple(w, op.idlType, type_reg);
    try w.writeAll(" {\n");
    try w.writeAll("    _ = instance;\n");
    for (op.arguments) |arg| {
        try w.writeAll("    _ = ");
        try writeEscapedImplParamName(w, arg.name);
        try w.writeAll(";\n");
    }
    if (is_nullable_return) {
        // For nullable types, return null instead of error.NotImplemented
        try w.writeAll("    return null;\n");
    } else {
        try w.writeAll("    return error.NotImplemented;\n");
    }
    try w.writeAll("}\n\n");
}

fn generateImplFile(
    allocator: std.mem.Allocator,
    interface: types.Interface,
    impls_path: []const u8,
    ir: ?*ir_mod.IR,
) !void {
    // Create impls_tmp directory
    const io = host.io();
    try host.cwd().createDirPath(io, impls_path);

    // Create implementation stub file
    const output_filename = try std.fmt.allocPrint(allocator, "{s}.zig", .{interface.name});
    defer allocator.free(output_filename);

    const output_path = try std.fs.path.join(allocator, &.{ impls_path, output_filename });
    defer allocator.free(output_path);

    // Always generate to impls_tmp/ (overwrite existing stubs)
    // Custom implementations live in impls/ and are never overwritten
    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    // Get type registry for proper type mapping
    const type_reg = if (ir) |ir_ptr| &ir_ptr.type_registry else null;

    // Write header with strict DO NOT COMPILE notices for impls_tmp/ files
    // These warnings should be removed when copying to impls/
    try w.writeAll("//! ============================================================================\n");
    try w.writeAll("//! DO NOT COMPILE THIS FILE - REFERENCE STUB ONLY\n");
    try w.writeAll("//! ============================================================================\n");
    try w.writeAll("//!\n");
    try w.print("//! Implementation stub for {s} interface\n", .{interface.name});
    try w.writeAll("//!\n");
    try w.writeAll("//! This file is AUTO-GENERATED into impls_tmp/ directory.\n");
    try w.writeAll("//! The impls_tmp/ directory is gitignored and NOT part of the build.\n");
    try w.writeAll("//!\n");
    try w.writeAll("//! TO USE THIS STUB:\n");
    try w.writeAll("//!   1. Copy this file to src/webidl/impls/\n");
    try w.writeAll("//!   2. Remove this header comment block\n");
    try w.writeAll("//!   3. Add your implementation logic\n");
    try w.writeAll("//!   4. The impls/ directory is the canonical location for implementations\n");
    try w.writeAll("//!\n");
    try w.writeAll("//! If updating an existing implementation:\n");
    try w.writeAll("//!   1. Diff this stub against the existing file in impls/\n");
    try w.writeAll("//!   2. Manually merge new signatures while preserving custom code\n");
    try w.writeAll("//!\n");
    try w.writeAll("//! ============================================================================\n");
    try w.writeAll("\n");

    // Write imports
    // NOTE: v8 import removed - use runtime.JSValue instead of v8.JSValue
    try w.writeAll("const std = @import(\"std\");\n");
    try w.writeAll("const runtime = @import(\"runtime\");\n");
    try w.writeAll("const webidl = @import(\"webidl\");\n");
    try w.writeAll("const interfaces = @import(\"interfaces\");\n");
    try w.writeAll("const typedefs = @import(\"typedefs\");\n");
    try w.writeAll("const enums = @import(\"enums\");\n");
    try w.writeAll("const dictionaries = @import(\"dictionaries\");\n");
    try w.writeAll("const callbacks = @import(\"callbacks\");\n");
    try w.writeAll("const mixins = @import(\"mixins\");\n");
    try w.print("const {s} = interfaces.{s};\n\n", .{ interface.name, interface.name });

    // State type alias
    try w.print("pub const State = {s}.State;\n\n", .{interface.name});

    // Error set for unimplemented methods
    try w.writeAll("pub const ImplError = error{\n");
    try w.writeAll("    NotImplemented,\n");
    try w.writeAll("};\n\n");

    // Internal state struct (empty by default, implementations can add fields)
    try w.writeAll("/// Internal state for implementation-specific data\n");
    try w.writeAll("/// Implementations can replace this with a real struct containing:\n");
    try w.writeAll("/// - Private data not exposed via WebIDL attributes\n");
    try w.writeAll("/// - Cached computations, buffers, etc.\n");
    try w.writeAll("pub const InternalState = struct {};\n\n");

    // Construction and destruction are the generated interface's chain
    // (writer.writeLifecycleFunctions): no init or deinit here. A stub that
    // made its instance itself left every ancestor's state unmade.
    try w.writeAll("// Construction and destruction: the generated interface's chain runs the\n");
    try w.writeAll("// parent interface's steps. For state of this interface's own, define\n");
    try w.writeAll("//\n");
    try w.writeAll("//   pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void\n");
    try w.writeAll("//   pub fn deinitOwn(instance: *runtime.Instance) void\n");
    try w.writeAll("//\n");
    try w.writeAll("// (run after and before the parent's), and list what it is given at\n");
    try w.writeAll("// construction in `pub const construction_args = .{\"name\"};`.\n\n");

    // Collect ONLY own members (not inherited)
    // Impl files should only implement their interface's own operations
    // Inherited operations are implemented in parent impl files
    var all_attrs = std.ArrayList(types.Attribute).empty;
    defer all_attrs.deinit(allocator);

    var all_ops = std.ArrayList(types.Operation).empty;
    defer all_ops.deinit(allocator);

    // Only collect constructors from THIS interface (not inherited)
    var own_constructors = std.ArrayList(types.Constructor).empty;
    defer own_constructors.deinit(allocator);

    // Collect own members only (regardless of IR availability). An inherited
    // mixin member is implemented once, in the mixin's impl - never here.
    for (interface.members) |member| {
        switch (member.type) {
            .attribute => if (member.attribute) |attr| if (!inheritsMember(attr.mixin)) try all_attrs.append(allocator, attr),
            .operation => if (member.operation) |op| if (!inheritsMember(op.mixin)) try all_ops.append(allocator, op),
            .constructor => if (member.constructor) |ctor| try own_constructors.append(allocator, ctor),
            else => {},
        }
    }

    // Deduplicate attributes, operations, and constructors before generating impl stubs
    // This prevents duplicate function declarations from multiple partial interfaces
    const before_attrs = all_attrs.items.len;
    try deduplicateAttributes(allocator, &all_attrs);
    const after_attrs = all_attrs.items.len;

    const before_ops = all_ops.items.len;
    try deduplicateOperations(allocator, &all_ops);
    const after_ops = all_ops.items.len;

    try deduplicateConstructors(allocator, &own_constructors);

    // Deduplication done silently - debug output removed for performance
    _ = before_attrs;
    _ = after_attrs;
    _ = before_ops;
    _ = after_ops;

    // Generate call_constructor if interface has WebIDL constructor: the
    // constructor steps, given the object the generated constructor made
    // (WebIDL 3.7.1 steps 1.8-1.9; it frees the object whole if they fail -
    // lane ctor1, tools/lint_constructors.zig).
    if (own_constructors.items.len > 0) {
        try w.writeAll("/// The constructor steps, with `instance` as this: the generated\n");
        try w.writeAll("/// constructor made it (WebIDL 3.7.1 step 1.8) and frees it whole when a\n");
        try w.writeAll("/// step fails - never release it here.\n");

        // If multiple constructors (overloaded), accept ConstructorArgs union
        if (own_constructors.items.len > 1) {
            try w.print("pub fn call_constructor(instance: *runtime.Instance, args: interfaces.{s}.ConstructorArgs) !void {{\n", .{interface.name});
            try w.writeAll("    _ = instance;\n");
            try w.writeAll("    _ = args;\n");
            try w.writeAll("    // TODO: Implement constructor logic for each overload\n");
            try w.writeAll("    // Use: switch (args) { .VariantName => |variant_args| { ... } }\n");
            try w.writeAll("}\n\n");
        } else {
            // Single constructor - use direct parameters
            const ctor = own_constructors.items[0];
            try w.print("pub fn call_constructor(instance: *runtime.Instance", .{});
            for (ctor.arguments) |arg| {
                try w.writeAll(", ");
                try writeEscapedImplParamName(w, arg.name);
                try w.writeAll(": ");
                try writeParamType(w, arg, type_reg);
            }
            try w.writeAll(") !void {\n");
            try w.writeAll("    _ = instance;\n");
            for (ctor.arguments) |arg| {
                try w.writeAll("    _ = ");
                try writeEscapedImplParamName(w, arg.name);
                try w.writeAll(";\n");
            }
            try w.writeAll("    // TODO: Implement constructor logic with parameters\n");
            try w.writeAll("}\n\n");
        }
    }

    // A [Reflect*] accessor on an element is the generated interface's own
    // (HTML 2.6): a stub here would override it with NotImplemented. So is
    // every event handler IDL attribute's (HTML 8.1.8.1).
    const reflects = if (ir) |ir_ptr| reflectsOnElement(ir_ptr, interface.name) else false;

    // Generate getter stubs
    for (all_attrs.items) |attr| {
        if (reflects) if (try reflect.of(allocator, attr)) |r| {
            defer r.deinit(allocator);
            if (r.reflectsGetter()) continue;
        };
        if (writer.isEventHandlerAttribute(attr)) continue;

        // Sanitize attribute name for function names (convert hyphens to underscores)
        const sanitized_name = try sanitizeFunctionName(allocator, attr.name);
        const name_was_sanitized = !std.mem.eql(u8, sanitized_name, attr.name);
        defer if (name_was_sanitized) allocator.free(sanitized_name);

        try w.print("/// Getter for {s}\n", .{attr.name});
        try w.print("pub fn {s}{s}(instance: *runtime.Instance) anyerror!", .{ writer.getterPrefix(attr), sanitized_name });
        // For nullable types, return ?T instead of T
        if (attr.idlType.nullable) {
            try w.writeAll("?");
        }
        try writeTypeSimple(w, attr.idlType, type_reg);
        try w.writeAll(" {\n");
        try w.writeAll("    _ = instance;\n");
        // For nullable types, return null instead of error.NotImplemented
        if (attr.idlType.nullable) {
            try w.writeAll("    return null;\n");
        } else {
            try w.writeAll("    return error.NotImplemented;\n");
        }
        try w.writeAll("}\n\n");
    }

    // Generate setter stubs
    for (all_attrs.items) |attr| {
        if (reflects) if (try reflect.of(allocator, attr)) |r| {
            r.deinit(allocator);
            continue;
        };
        if (writer.isEventHandlerAttribute(attr)) continue;
        if (!attr.readonly) {
            // Sanitize attribute name for function names (convert hyphens to underscores)
            const sanitized_name = try sanitizeFunctionName(allocator, attr.name);
            const name_was_sanitized = !std.mem.eql(u8, sanitized_name, attr.name);
            defer if (name_was_sanitized) allocator.free(sanitized_name);

            try w.print("/// Setter for {s}\n", .{attr.name});
            try w.print("pub fn {s}{s}(instance: *runtime.Instance, value: ", .{ writer.setterPrefix(attr), sanitized_name });
            // For nullable types, the setter parameter must also be nullable
            // Per WebIDL spec: undefined/null JS values convert to null for nullable types
            if (attr.idlType.nullable) {
                try w.writeAll("?");
            }
            // A Trusted Types sink's setter takes its named union.
            if (try argument_unions.trustedTypeSetterUnion(allocator, attr.idlType)) |union_name| {
                defer allocator.free(union_name);
                try w.print("typedefs.{s}", .{union_name});
            } else {
                try writeTypeSimple(w, attr.idlType, type_reg);
            }
            try w.writeAll(") anyerror!void {\n");
            try w.writeAll("    _ = instance;\n");
            try w.writeAll("    _ = value;\n");
            try w.writeAll("    return error.NotImplemented;\n");
            try w.writeAll("}\n\n");
        }
    }

    // Generate operation stubs using overload-aware logic
    // This must match the interface generation to ensure signatures are identical
    const overload_mod = @import("overload.zig");
    const overload_sets = try overload_mod.groupOperationsByName(allocator, all_ops.items);
    defer overload_mod.freeOverloadSets(allocator, overload_sets);

    for (overload_sets) |set| {
        // The anonymous getters, setters and deleters are written below.
        if (special_operations.isAnonymous(set.operations[0])) continue;
        if (set.isOverloaded()) {
            // Multiple overloads - generate ONE impl stub that accepts the Args union
            const first_op = set.operations[0];
            const op_name = set.name;
            const is_nullable_return = first_op.idlType.nullable;

            try w.print("/// Operation: {s} (overloaded - {d} variants)\n", .{ op_name, set.operations.len });
            try w.print("pub fn call_{s}(instance: *runtime.Instance, args: interfaces.{s}.", .{ op_name, interface.name });

            // Generate Args union type name: "StartArgs", "ItemArgs", etc.
            var capitalized_name = std.ArrayList(u8).empty;
            defer capitalized_name.deinit(allocator);
            try capitalized_name.append(allocator, std.ascii.toUpper(op_name[0]));
            try capitalized_name.appendSlice(allocator, op_name[1..]);
            try capitalized_name.appendSlice(allocator, "Args");

            try w.print("{s}) anyerror!", .{capitalized_name.items});
            // For nullable return types, return ?T instead of T
            if (is_nullable_return) {
                try w.writeAll("?");
            }
            try writeTypeSimple(w, first_op.idlType, type_reg);
            try w.writeAll(" {\n");
            try w.writeAll("    _ = instance;\n");
            try w.writeAll("    _ = args;\n");
            // For nullable types, return null instead of error.NotImplemented
            if (is_nullable_return) {
                try w.writeAll("    return null;\n");
            } else {
                try w.writeAll("    return error.NotImplemented;\n");
            }
            try w.writeAll("}\n\n");
        } else {
            try writeImplOperationStub(w, set.operations[0], set.name, type_reg);
        }
    }

    // An anonymous getter, setter or deleter: one stub each, under its
    // delegate's name (special_operations.anonymousFunctions).
    const anonymous = try special_operations.anonymousFunctions(allocator, all_ops.items);
    defer special_operations.freeAnonymous(allocator, anonymous);
    for (anonymous) |an| {
        try writeImplOperationStub(w, an.op, an.function["call_".len..], type_reg);
    }

    // An iterable declaration's members (entries, keys, values, forEach,
    // %Symbol.iterator%) are not operations: WebIDL 3.7.9 "define the
    // iteration methods" makes them, and the engine adapter installs them.
    // The impl has nothing to implement for them.

    try file_writer.finish(output_path);
}

/// Whether `ext_attrs` has [Serializable] (HTML 2.7.1).
fn hasSerializable(ext_attrs: []const types.ExtendedAttribute) bool {
    for (ext_attrs) |attr| {
        if (std.mem.eql(u8, attr.name, "Serializable")) return true;
    }
    return false;
}

/// Generate Zig code for a single WebIDL interface
///
/// Creates a .zig file in the output directory with the generated code.
pub fn generateInterface(
    allocator: std.mem.Allocator,
    interface: types.Interface,
    source_file: []const u8,
    ir: ?*ir_mod.IR,
    cfg: *CodegenConfig,
) !void {
    // Generate interface file if path is specified
    if (try cfg.getInterfacesPath()) |interfaces_path| {
        try generateInterfaceFile(allocator, interface, source_file, interfaces_path, ir);
    }

    // Generate impl stub file if path is specified
    if (try cfg.getImplsPath()) |impls_path| {
        try generateImplFile(allocator, interface, impls_path, ir);
    }
}

fn generateInterfaceFile(
    allocator: std.mem.Allocator,
    interface: types.Interface,
    source_file: []const u8,
    interfaces_path: []const u8,
    ir: ?*ir_mod.IR,
) !void {
    // Create interfaces directory
    const io = host.io();
    try host.cwd().createDirPath(io, interfaces_path);

    // Create output file in interfaces directory
    const output_filename = try std.fmt.allocPrint(allocator, "{s}.zig", .{interface.name});
    defer allocator.free(output_filename);

    const output_path = try std.fs.path.join(allocator, &.{ interfaces_path, output_filename });
    defer allocator.free(output_path);

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    // First, collect interface references from own members
    const own_interface_refs = try refs.collectInterfaceReferences(allocator, interface);
    defer {
        for (own_interface_refs) |ref| allocator.free(ref);
        allocator.free(own_interface_refs);
    }

    // Then collect additional refs from ALL members (including inherited)
    // This is needed to import types used in inherited operations
    const all_members_for_refs = if (ir) |ir_ptr|
        try ir_ptr.resolveAllMembers(interface.name)
    else
        interface.members;
    defer if (ir != null) allocator.free(all_members_for_refs);

    const all_interface_refs = try refs.collectMemberReferences(allocator, all_members_for_refs);
    defer {
        for (all_interface_refs) |ref| allocator.free(ref);
        allocator.free(all_interface_refs);
    }

    // Merge both sets of refs (deduplicating)
    var merged_refs = std.StringHashMap(void).init(allocator);
    defer merged_refs.deinit();

    for (own_interface_refs) |ref| {
        try merged_refs.put(ref, {});
    }
    for (all_interface_refs) |ref| {
        try merged_refs.put(ref, {});
    }

    // Convert to slice
    var interface_refs_list = std.ArrayList([]const u8).empty;
    defer interface_refs_list.deinit(allocator);

    var iter = merged_refs.keyIterator();
    while (iter.next()) |key| {
        const name = try allocator.dupe(u8, key.*);
        try interface_refs_list.append(allocator, name);
    }

    const interface_refs = try interface_refs_list.toOwnedSlice(allocator);
    defer {
        for (interface_refs) |ref| allocator.free(ref);
        allocator.free(interface_refs);
    }

    // Generate header with source filename
    const source_basename = std.fs.path.basename(source_file);
    try writer.writeHeader(w, source_basename, null);

    // Generate imports
    var mixin_list = std.ArrayList([]const u8).empty;
    defer mixin_list.deinit(allocator);

    for (interface.includes) |mixin| {
        try mixin_list.append(allocator, mixin);
    }

    const type_registry = if (ir) |interface_ir| &interface_ir.type_registry else null;
    try writer.writeImports(w, interface.name, interface.inheritance, mixin_list.items, interface_refs, type_registry);

    // Generate interface struct
    try writer.writeInterfaceStruct(w, interface.name);

    // Collect OWN members (for State struct - no inheritance)
    var own_attrs = std.ArrayList(types.Attribute).empty;
    defer own_attrs.deinit(allocator);

    var own_ops = std.ArrayList(types.Operation).empty;
    defer own_ops.deinit(allocator);

    var own_constructors = std.ArrayList(types.Constructor).empty;
    defer own_constructors.deinit(allocator);

    var own_constants = std.ArrayList(types.Constant).empty;
    defer own_constants.deinit(allocator);

    var iterable_member: ?types.Iterable = null;
    var async_iterable_member: ?types.AsyncIterable = null;
    var setlike_member: ?types.Setlike = null;
    var maplike_member: ?types.Maplike = null;

    for (interface.members) |member| {
        switch (member.type) {
            .maplike => {
                // WebIDL 2.5.11: the binding defines the members over the
                // impl's map entries (maplike.zig). Resolve typedefs (e.g.
                // `UUID` -> `DOMString`) so Meta and delegates see canonical types.
                if (member.maplike) |map| {
                    maplike_member = maplike_mod.resolve(ir, map);
                }
            },
            .setlike => {
                // WebIDL 2.5.12: the binding defines the members over the
                // impl's set entries (setlike.zig). Resolve typedefs so Meta
                // and delegates see canonical types.
                if (member.setlike) |set| {
                    setlike_member = setlike_mod.resolve(ir, set);
                }
            },
            .attribute => if (member.attribute) |attr| {
                try own_attrs.append(allocator, attr);
            },
            .operation => if (member.operation) |op| {
                try own_ops.append(allocator, op);
            },
            .constructor => if (member.constructor) |ctor| {
                try own_constructors.append(allocator, ctor);
            },
            .constant => if (member.constant) |const_val| {
                try own_constants.append(allocator, const_val);
            },
            .iterable => if (member.iterable) |iterable_def| {
                iterable_member = iterable_def;
            },
            .async_iterable => if (member.async_iterable) |async_iterable_def| {
                async_iterable_member = async_iterable_def;
            },
        }
    }

    // Collect ALL members (including inherited - for VTable and delegate functions)
    const all_members = if (ir) |ir_ptr|
        try ir_ptr.resolveAllMembers(interface.name)
    else
        interface.members;
    defer if (ir != null) allocator.free(all_members);

    var all_attrs = std.ArrayList(types.Attribute).empty;
    defer all_attrs.deinit(allocator);

    var all_ops = std.ArrayList(types.Operation).empty;
    defer all_ops.deinit(allocator);

    var all_constants = std.ArrayList(types.Constant).empty;
    defer all_constants.deinit(allocator);

    for (all_members) |member| {
        switch (member.type) {
            .attribute => if (member.attribute) |attr| {
                try all_attrs.append(allocator, attr);
            },
            .operation => if (member.operation) |op| {
                try all_ops.append(allocator, op);
            },
            .constant => if (member.constant) |const_val| {
                try all_constants.append(allocator, const_val);
            },
            else => {},
        }
    }

    // Check if interface has constructors
    const has_constructor = own_constructors.items.len > 0;

    // Deduplicate own constants before generating constant getters
    // Partial interfaces can cause duplicate constant definitions
    try deduplicateConstants(allocator, &own_constants);

    // An iterable declaration adds no operation: WebIDL 3.7.9 "define the
    // iteration methods" makes forEach (and entries, keys, values,
    // %Symbol.iterator%), and the engine adapter installs them from
    // Meta.iterable - the realm's Array.prototype functions for a value
    // iterator, its own for a pair iterator.

    // Track allocated async iterator method arrays for cleanup
    var values_args_alloc: ?[]types.Argument = null;
    var values_extAttrs_alloc: ?[]types.ExtendedAttribute = null;
    var getAsyncIterator_args_alloc: ?[]types.Argument = null;
    var getAsyncIterator_extAttrs_alloc: ?[]types.ExtendedAttribute = null;
    defer if (values_args_alloc) |arr| allocator.free(arr);
    defer if (values_extAttrs_alloc) |arr| allocator.free(arr);
    defer if (getAsyncIterator_args_alloc) |arr| allocator.free(arr);
    defer if (getAsyncIterator_extAttrs_alloc) |arr| allocator.free(arr);

    // Add values() and [Symbol.asyncIterator]() for async_iterable interfaces (per WebIDL spec)
    // This ensures they appear in own_methods and get registered in V8
    if (async_iterable_member) |async_iter| {
        // Create values() operation with same arguments as async_iterable declaration
        const values_args = try allocator.dupe(types.Argument, async_iter.arguments);
        values_args_alloc = values_args;

        const values_extAttrs = try allocator.alloc(types.ExtendedAttribute, 0);
        values_extAttrs_alloc = values_extAttrs;

        const values_op = types.Operation{
            .name = "values",
            .idlType = types.IDLType{ .type = "ReadableStreamAsyncIterator" },
            .arguments = values_args,
            .special = null,
            .extAttrs = values_extAttrs,
        };
        try own_ops.append(allocator, values_op);

        // Create [Symbol.asyncIterator]() operation (mapped to getAsyncIterator in impl)
        const getAsyncIterator_args = try allocator.dupe(types.Argument, async_iter.arguments);
        getAsyncIterator_args_alloc = getAsyncIterator_args;

        const getAsyncIterator_extAttrs = try allocator.alloc(types.ExtendedAttribute, 0);
        getAsyncIterator_extAttrs_alloc = getAsyncIterator_extAttrs;

        const getAsyncIterator_op = types.Operation{
            .name = "getAsyncIterator",
            .idlType = types.IDLType{ .type = "ReadableStreamAsyncIterator" },
            .arguments = getAsyncIterator_args,
            .special = null,
            .extAttrs = getAsyncIterator_extAttrs,
        };
        try own_ops.append(allocator, getAsyncIterator_op);
    }

    // Check if base type is an interface (vs dictionary/typedef)
    // If base is an interface, we use BaseType = ParentInterface.State for embedded inheritance
    // If base is not an interface (e.g., dictionary), we use BaseType = *Dictionary pointer
    // If base type doesn't exist in registry, treat as no inheritance
    const base_info: struct { inheritance: ?[]const u8, is_interface: bool } = if (interface.inheritance) |base_name| blk: {
        if (type_registry) |reg| {
            if (reg.lookup(base_name)) |kind| {
                // Base type exists in registry
                break :blk .{
                    .inheritance = base_name,
                    .is_interface = (kind == .interface or kind == .callback_interface),
                };
            }
        }
        // Base type not found in registry - treat as no inheritance
        // This handles cases like AbstractView which is defined in IDL but doesn't exist
        break :blk .{ .inheritance = null, .is_interface = false };
    } else .{ .inheritance = null, .is_interface = false };

    // Deduplicate own attributes BEFORE generating metadata
    // Partial interfaces can cause duplicate attribute definitions (e.g., style from partials)
    try deduplicateAttributes(allocator, &own_attrs);

    // Every overload of every own operation: one per distinct argument type
    // list. The by-name dedupe just below keeps only the FIRST operation of
    // each name, and everything else in the generated interface - Meta.methods,
    // the vtable, the primary `call_<name>` delegates - is still built from
    // that list. Overload resolution needs the rest: `writeDelegateFunctions`
    // emits a `call_<name>__<k>` delegate and an `overloads` table from this
    // one. Duplicates across partial interfaces and IDL sources have identical
    // signatures, so they still collapse to one here.
    var own_overload_ops = try own_ops.clone(allocator);
    defer own_overload_ops.deinit(allocator);
    try deduplicateOperationSignatures(allocator, &own_overload_ops);

    // Deduplicate own operations BEFORE generating metadata
    // Partial interfaces can cause duplicate operation definitions
    try deduplicateOperations(allocator, &own_ops);

    // Deduplicate own constructors BEFORE generating metadata
    // Partial interfaces can cause duplicate constructor definitions
    try deduplicateConstructors(allocator, &own_constructors);

    // WebIDL 2.5.6: the special operations, own and inherited, and the
    // functions that run them (special_operations.zig).
    var special = try special_operations.build(
        allocator,
        ir,
        interface.name,
        own_ops.items,
        interface.extAttrs,
        if (base_info.is_interface) base_info.inheritance else null,
        writer.isCSSDeclarationInterface(interface.name),
    );
    defer special.deinit(allocator);
    // GH #216: an own anonymous one whose impl function is a NotImplemented
    // stub is not implemented.
    try special_operations.markStubs(&special, if (ir) |model| model.stubs else null, interface.name);

    // Generate metadata with property/method hints for V8 bindings
    try writer.writeMetadata(
        w,
        interface.name,
        null, // spec_url - would come from extended attributes
        base_info.inheritance,
        base_info.is_interface,
        mixin_list.items,
        interface.extAttrs,
        all_attrs.items, // Metadata includes all attributes (for reflection)
        all_ops.items, // All operations including inherited
        own_ops.items, // Own operations (for tracking overrides)
        own_constants.items, // Constants (for V8 static property registration)
        has_constructor,
        interface.mixin, // Whether this is a mixin interface
        interface.callback, // Whether this is a callback interface
        iterable_member, // Iterable declaration if present
        own_attrs.items, // Own attributes (for V8 property registration)
        async_iterable_member, // Async iterable declaration if present
        own_overload_ops.items, // Every overload, for each method's `length`
        &special,
        setlike_member, // Setlike declaration if present (and implemented)
        maplike_member, // Maplike declaration if present (and implemented)
        type_registry, // Meta.same_object_attributes: which getters return an engine value
    );
    // HTML 3.2.3: an [HTMLConstructor] constructor's steps are HTML's.
    try writer.writeHTMLConstructor(w, own_constructors.items);

    // NOTE: Deduplication now happens BEFORE writeMetadata (above)
    // This ensures the Meta.properties, Meta.eager_properties etc. don't have duplicates

    // impl_name needed for State generation and delegate functions
    const impl_name = try std.fmt.allocPrint(allocator, "{s}Impl", .{interface.name});
    defer allocator.free(impl_name);

    // Generate State struct from OWN attributes only (preserving WebIDL casing and types)
    // State includes only this interface's own attributes
    // FullState will flatten with inheritance/mixins via runtime.FlattenedState
    // Node and its descendants keep their attribute storage in their impls:
    // their State holds only `_internal` and the caches (writer.implKeepsAttributeStorage).
    const attribute_storage: writer.AttributeStorage = if (ir) |model|
        (if (writer.implKeepsAttributeStorage(model, interface.name)) .impl else .state)
    else
        .state;
    // An element's family-wide [SameObject] caches live in its rare data
    // (writer.sameObjectPlace; lane cg1, N1).
    const same_object_owner: writer.SameObjectOwner = .{
        .interface_name = interface.name,
        .element = if (ir) |model| isElementInterface(model, interface.name) else false,
    };
    try writer.writeGeneratedState(w, own_attrs.items, impl_name, type_registry, .{
        .attribute_storage = attribute_storage,
        // Only the slots its impl stores attributes in (writer.stateSlotsOf;
        // lane cg1, step 2).
        .slots = if (ir != null) writer.stateSlotsOf(interface.name) else null,
        .owner = same_object_owner,
    });

    // Generate constant getters (static functions returning const values)
    // Only generate OWN constants - inherited constants accessed via parent vtable
    try writer.writeConstants(w, own_constants.items);

    // WebIDL 3.7.7.1.1: an interface that declares a [Default] toJSON gets
    // the list of attributes its default toJSON steps read; the binding runs
    // the steps (writer.writeDefaultToJSON).
    if (types.findDefaultToJSON(interface.members)) |_| {
        if (ir) |ir_ptr| {
            const to_json_attrs = try ir_mod.collectToJSONAttributes(allocator, interface.name, ir_ptr);
            defer allocator.free(to_json_attrs);
            try writer.writeDefaultToJSON(w, to_json_attrs);
        }
    }

    // Deduplicate attributes, operations, and constants before generating VTable and delegate functions
    // This prevents duplicate vtable entries and delegate functions from multiple inheritance/mixins
    try deduplicateAttributes(allocator, &all_attrs);
    try deduplicateOperations(allocator, &all_ops);
    try deduplicateConstants(allocator, &all_constants);

    // Generate VTable (with ONLY own attributes/operations, not inherited).
    // A mixin is never instantiated: no vtable, no lifecycle.
    if (!interface.mixin) {
        try writer.writeVTable(w, all_constants.items, own_constants.items, own_attrs.items, own_ops.items, interface.name);
    }

    // The construction and destruction chain (a mixin's: its hooks alone).
    const element_rare_caches = try writer.elementRareCaches(allocator, own_attrs.items, same_object_owner);
    defer allocator.free(element_rare_caches);
    try writer.writeLifecycleFunctions(w, impl_name, .{
        .interface_name = interface.name,
        .has_parent = base_info.is_interface,
        .is_mixin = interface.mixin,
        .same_object_caches = writer.cachesSameObject(own_attrs.items, same_object_owner),
        .element_rare_caches = element_rare_caches,
    });

    // HTML 2.7.1: a [Serializable] interface publishes its impl's steps.
    if (hasSerializable(interface.extAttrs)) {
        const impl_decl = if (std.mem.endsWith(u8, impl_name, "Impl")) impl_name[0 .. impl_name.len - 4] else impl_name;
        try writer.writeSerializableSteps(w, impl_decl, "    ");
    }

    // Generate constructors (WebIDL interfaces can have multiple constructors)
    if (own_constructors.items.len > 0) {
        const type_reg = if (ir) |ir_ptr| &ir_ptr.type_registry else null;

        if (own_constructors.items.len == 1) {
            // Single constructor - generate normal function
            try writer.writeConstructor(w, impl_name, own_constructors.items[0], type_reg);
            try writer.writeConstructorIntegerConversions(w, own_constructors.items[0]);
        } else {
            // Multiple constructors - generate overloaded version with tagged union
            const ctor_set = try overload.groupConstructors(allocator, own_constructors.items);
            defer overload.freeConstructorSet(allocator, ctor_set);
            try writer.writeOverloadedConstructor(w, impl_name, ctor_set, type_reg);
        }
        // Which constructor arguments convert to an interface type, and the
        // interface each must implement.
        try writer.writeConstructorInterfaceArguments(w, own_constructors.items, type_reg);
        // Which are restricted floats (WebIDL 3.2.5, 3.2.7), every overload's.
        try writer.writeConstructorRestrictedFloats(w, own_constructors.items, if (ir) |ir_ptr| ir_ptr else null);
    }

    // Generate delegate functions (ONLY for own attributes/operations, not inherited)
    const type_reg = if (ir) |ir_ptr| &ir_ptr.type_registry else null;
    try writer.writeDelegateFunctions(w, impl_name, type_reg, own_attrs.items, own_ops.items, own_overload_ops.items, .{
        .reflect_on_element = if (ir) |ir_ptr| reflectsOnElement(ir_ptr, interface.name) else false,
        .model = ir,
        .owner = same_object_owner,
        .constructor = has_constructor,
    });
    if (base_info.is_interface) {
        try special_operations.writeInherited(w, &special, base_info.inheritance.?, own_ops.items, own_attrs.items, all_attrs.items);
    }

    // Generate iterable support if interface has iterable declaration
    if (iterable_member) |iterable| {
        try writer.writeIterableSupport(w, impl_name, iterable);
    }

    // The set entries of a setlike declaration, for the binding's members.
    if (setlike_member) |set| {
        try setlike_mod.writeEntriesDelegate(w, impl_name, set);
    }

    // The map entries of a maplike declaration, for the binding's members.
    if (maplike_member) |map| {
        try maplike_mod.writeEntriesDelegate(w, impl_name, map);
    }

    // WebIDL 2.5.6.2: an interface that declares a named property getter
    // publishes its supported property names (an heir takes its parent's:
    // special_operations.writeInherited).
    if (special_operations.ownsSupportedPropertyNames(&special)) {
        try writer.writeNamedPropertySupport(w, impl_name);
    }

    // Generate CSS property named handlers for CSSStyleDeclaration and related interfaces
    // Per CSS OM spec §6.6.1, these support named property access for CSS properties
    if (writer.isCSSDeclarationInterface(interface.name)) {
        try writer.writeCSSPropertyNamedHandlers(w, impl_name);
    }
    // CSSOM 6.6.2: CSSStyleProperties' CSS property attributes.
    if (writer.isCSSPropertyAttributesInterface(interface.name)) {
        try writer.writeCSSPropertyAttributes(w, impl_name);
    }

    // WebIDL 3.11 "call a user object's operation": typed invoke helpers for
    // callback interfaces (EventListener, NodeFilter, XPathNSResolver).
    if (interface.callback) {
        try writeCallbackInterfaceInvokers(allocator, w, interface.name, own_ops.items, type_registry, ir);
    }

    // Close struct
    try writer.writeStructEnd(w);

    // Flush writer
    try file_writer.finish(output_path);
}

/// Generate Zig code for all interfaces in a WebIDL file (.idl or .json)
pub fn generateFromFile(
    allocator: std.mem.Allocator,
    input_path: []const u8,
    cfg: *CodegenConfig,
) !void {
    const parsed = try parser.parseIDLFile(allocator, input_path);
    defer parsed.deinit();

    // Use IR to merge partial interfaces
    var ir = try ir_mod.IR.init(allocator);
    defer ir.deinit();

    // Add all interfaces to IR (this merges partials automatically)
    for (parsed.value.interfaces) |iface| {
        try ir.addInterface(iface, input_path);
    }

    // Add dictionaries to IR
    for (parsed.value.dictionaries) |dict| {
        try ir.addDictionary(dict, input_path);
    }

    // Add typedefs to IR
    for (parsed.value.typedefs) |typedef| {
        try ir.addTypedef(typedef, input_path);
    }

    // Add namespaces to IR
    for (parsed.value.namespaces) |namespace| {
        try ir.addNamespace(namespace, input_path);
    }

    // Process includes statements to merge mixins
    try ir.processIncludes(parsed.value.includes);

    // Collect interface names for root.zig generation
    var interface_names = std.ArrayList([]const u8).empty;
    defer {
        for (interface_names.items) |name| {
            allocator.free(name);
        }
        interface_names.deinit(allocator);
    }

    // Generate code for each merged interface
    var iface_iter = ir.interfaces.iterator();
    while (iface_iter.next()) |entry| {
        const merged_iface = entry.value_ptr;

        // Convert back to types.Interface for generation
        const types_iface = try merged_iface.toTypes(allocator);
        defer {
            allocator.free(types_iface.name);
            if (types_iface.inheritance) |inh| allocator.free(inh);
            allocator.free(types_iface.members);
            allocator.free(types_iface.extAttrs);
            allocator.free(types_iface.includes);
        }

        // Collect interface name for root.zig
        const name_copy = try allocator.dupe(u8, types_iface.name);
        try interface_names.append(allocator, name_copy);

        try generateInterface(allocator, types_iface, input_path, &ir, cfg);
    }

    // Generate typedefs
    if (try cfg.getTypedefsPath()) |typedefs_path| {
        var typedef_iter = ir.typedefs.iterator();
        while (typedef_iter.next()) |entry| {
            const typedef = entry.value_ptr.*;
            // The buffer source typedefs re-export webidl/types/buffer_sources.zig.
            if (isSpecialTypedef(typedef.name)) {
                try generateSpecialTypedef(allocator, typedef.name, typedefs_path);
                continue;
            }
            try generateTypedef(allocator, typedef, typedefs_path, &ir);
        }
    }

    // Generate dictionaries
    if (try cfg.getDictionariesPath()) |dictionaries_path| {
        var dict_iter = ir.dictionaries.iterator();
        while (dict_iter.next()) |entry| {
            const dict = entry.value_ptr.*;
            try generateDictionary(allocator, dict, dictionaries_path, &ir);
        }
    }

    // Generate enums
    if (try cfg.getEnumsPath()) |enums_path| {
        var enum_iter = ir.enums.iterator();
        while (enum_iter.next()) |entry| {
            const enum_type = entry.value_ptr.*;
            try generateEnum(allocator, enum_type, enums_path);
        }
    }

    // Generate callbacks
    if (try cfg.getCallbacksPath()) |callbacks_path| {
        var callback_iter = ir.callbacks.iterator();
        while (callback_iter.next()) |entry| {
            const callback = entry.value_ptr.*;
            try generateCallback(allocator, callback, callbacks_path, &ir);
        }
    }

    // Collect namespace names for root.zig generation
    var namespace_names = std.ArrayList([]const u8).empty;
    defer {
        for (namespace_names.items) |name| {
            allocator.free(name);
        }
        namespace_names.deinit(allocator);
    }

    // Generate namespaces
    if (try cfg.getNamespacesPath()) |namespaces_path| {
        var namespace_iter = ir.namespaces.iterator();
        while (namespace_iter.next()) |entry| {
            const namespace = entry.value_ptr.*;
            try generateNamespace(allocator, namespace, namespaces_path, &ir);

            // Generate impl stub if requested
            if (try cfg.getImplsPath()) |impls_path_for_ns| {
                try generateNamespaceImpl(allocator, namespace, impls_path_for_ns, &ir);
            }

            // Collect namespace name for root.zig
            const name_copy = try allocator.dupe(u8, namespace.name);
            try namespace_names.append(allocator, name_copy);
        }
    }

    // Generate root.zig files
    if (try cfg.getInterfacesPath()) |interfaces_path| {
        try generateInterfacesRoot(allocator, interfaces_path, interface_names.items);
    }

    if (try cfg.getImplsPath()) |impls_path| {
        try generateImplsRoot(allocator, impls_path, interface_names.items, namespace_names.items);
    }
}

/// Generate Zig code for all WebIDL JSON files in a directory
pub fn generateFromDirectory(
    allocator: std.mem.Allocator,
    input_dir: []const u8,
    cfg: *CodegenConfig,
) !void {
    const idl_files = try files.findIDLFiles(allocator, input_dir);
    defer {
        for (idl_files) |path| allocator.free(path);
        allocator.free(idl_files);
    }

    for (idl_files) |file_path| {
        try generateFromFile(allocator, file_path, cfg);
    }
}

// Unit tests
const testing = std.testing;

test "generateInterface creates output file" {
    const allocator = testing.allocator;

    // Create a temporary directory for output
    var tmp_dir = testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    const tmp_path = try tmp_dir.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(tmp_path);

    // Simple test interface
    const test_interface: types.Interface = .{
        .name = "TestInterface",
    };

    // Generate code
    var cfg = CodegenConfig.default(allocator);
    defer cfg.deinit();
    cfg.dest_root = tmp_path;

    try generateInterface(allocator, test_interface, "test.idl", null, &cfg);

    // Verify output file was created
    const interfaces_path = try std.fs.path.join(allocator, &.{ tmp_path, "interfaces" });
    defer allocator.free(interfaces_path);
    const output_path = try std.fs.path.join(allocator, &.{ interfaces_path, "TestInterface.zig" });
    defer allocator.free(output_path);

    const file = try std.Io.Dir.cwd().openFile(std.testing.io, output_path, .{});
    defer file.close(std.testing.io);

    // Read and verify content
    var file_reader = file.reader(std.testing.io, &.{});
    const content = try file_reader.interface.allocRemaining(allocator, .limited(10 * 1024));
    defer allocator.free(content);

    // Should contain struct declaration
    try testing.expect(std.mem.indexOf(u8, content, "pub const TestInterface = struct {") != null);
    // Should contain header
    try testing.expect(std.mem.indexOf(u8, content, "Generated from: test.idl") != null);
}

test "generateInterface includes base type in imports" {
    const allocator = testing.allocator;

    var tmp_dir = testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    const tmp_path = try tmp_dir.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(tmp_path);

    const test_interface: types.Interface = .{
        .name = "Node",
        .inheritance = "EventTarget",
    };

    var cfg = CodegenConfig.default(allocator);
    defer cfg.deinit();
    cfg.dest_root = tmp_path;

    try generateInterface(allocator, test_interface, "dom.idl", null, &cfg);

    const interfaces_path = try std.fs.path.join(allocator, &.{ tmp_path, "interfaces" });
    defer allocator.free(interfaces_path);
    const output_path = try std.fs.path.join(allocator, &.{ interfaces_path, "Node.zig" });
    defer allocator.free(output_path);

    const file = try std.Io.Dir.cwd().openFile(std.testing.io, output_path, .{});
    defer file.close(std.testing.io);

    var file_reader = file.reader(std.testing.io, &.{});
    const content = try file_reader.interface.allocRemaining(allocator, .limited(10 * 1024));
    defer allocator.free(content);

    // Should import base type from "interfaces" module
    try testing.expect(std.mem.indexOf(u8, content, "const EventTarget = @import(\"interfaces\").EventTarget;") != null);
}

test "generateInterface includes lifecycle functions" {
    const allocator = testing.allocator;

    var tmp_dir = testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    const tmp_path = try tmp_dir.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(tmp_path);

    const test_interface: types.Interface = .{
        .name = "TestInterface",
    };

    var cfg = CodegenConfig.default(allocator);
    defer cfg.deinit();
    cfg.dest_root = tmp_path;

    try generateInterface(allocator, test_interface, "test.idl", null, &cfg);

    const interfaces_path = try std.fs.path.join(allocator, &.{ tmp_path, "interfaces" });
    defer allocator.free(interfaces_path);
    const output_path = try std.fs.path.join(allocator, &.{ interfaces_path, "TestInterface.zig" });
    defer allocator.free(output_path);

    const file = try std.Io.Dir.cwd().openFile(std.testing.io, output_path, .{});
    defer file.close(std.testing.io);

    var file_reader = file.reader(std.testing.io, &.{});
    const content = try file_reader.interface.allocRemaining(allocator, .limited(10 * 1024));
    defer allocator.free(content);

    // Should have init and deinit
    try testing.expect(std.mem.indexOf(u8, content, "pub fn init(") != null);
    try testing.expect(std.mem.indexOf(u8, content, "pub fn deinit(") != null);
    // init() runs the construction chain with State and vtable
    try testing.expect(std.mem.indexOf(u8, content, "return initChain(allocator, State, &vtable, ctx, .{});") != null);
}

/// Check if an IDL type references a callback (to determine if we need to import callbacks module)
fn typeReferencesCallback(idl_type: types.IDLType, type_registry: *const ir_mod.TypeRegistry) bool {
    // Check the main type
    if (type_registry.lookup(idl_type.type)) |kind| {
        if (kind == .callback) return true;
    }

    // Check sequence element type (populated by some code paths)
    if (idl_type.sequence) |elem_type| {
        if (typeReferencesCallback(elem_type.*, type_registry)) return true;
    }

    // Check generic field (used by parser for sequence<T> and record<K,V>)
    if (idl_type.generic) |generic_str| {
        if (checkGenericStringForType(generic_str, type_registry, .callback)) return true;
    }

    // Check record key and value types
    if (idl_type.record) |rec| {
        if (typeReferencesCallback(rec.key.*, type_registry)) return true;
        if (typeReferencesCallback(rec.value.*, type_registry)) return true;
    }

    // Check union member types
    if (idl_type.unionTypes) |union_types| {
        for (union_types) |union_member| {
            if (typeReferencesCallback(union_member, type_registry)) return true;
        }
    }

    return false;
}

/// Check if an IDL type references a typedef (to determine if we need to import typedefs module)
fn typeReferencesTypedef(idl_type: types.IDLType, type_registry: *const ir_mod.TypeRegistry) bool {
    // Check the main type
    if (type_registry.lookup(idl_type.type)) |kind| {
        if (kind == .typedef) return true;
    }

    // Check sequence element type (populated by some code paths)
    if (idl_type.sequence) |elem_type| {
        if (typeReferencesTypedef(elem_type.*, type_registry)) return true;
    }

    // Check generic field (used by parser for sequence<T> and record<K,V>)
    if (idl_type.generic) |generic_str| {
        if (checkGenericStringForType(generic_str, type_registry, .typedef)) return true;
    }

    // Check record key and value types
    if (idl_type.record) |rec| {
        if (typeReferencesTypedef(rec.key.*, type_registry)) return true;
        if (typeReferencesTypedef(rec.value.*, type_registry)) return true;
    }

    // Check union member types
    if (idl_type.unionTypes) |union_types| {
        for (union_types) |union_member| {
            if (typeReferencesTypedef(union_member, type_registry)) return true;
        }
    }

    return false;
}

/// Check if an IDL type references an enum (to determine if we need to import enums module)
fn typeReferencesEnum(idl_type: types.IDLType, type_registry: *const ir_mod.TypeRegistry) bool {
    // Check the main type
    if (type_registry.lookup(idl_type.type)) |kind| {
        if (kind == .enum_type) return true;
    }

    // Check sequence element type
    if (idl_type.sequence) |elem_type| {
        if (typeReferencesEnum(elem_type.*, type_registry)) return true;
    }

    // Check generic field
    if (idl_type.generic) |generic_str| {
        if (checkGenericStringForType(generic_str, type_registry, .enum_type)) return true;
    }

    // Check record key and value types
    if (idl_type.record) |rec| {
        if (typeReferencesEnum(rec.key.*, type_registry)) return true;
        if (typeReferencesEnum(rec.value.*, type_registry)) return true;
    }

    // Check union member types
    if (idl_type.unionTypes) |union_types| {
        for (union_types) |union_member| {
            if (typeReferencesEnum(union_member, type_registry)) return true;
        }
    }

    return false;
}

/// Check if an IDL type references a dictionary (to determine if we need to import dictionaries module)
fn typeReferencesDictionary(idl_type: types.IDLType, type_registry: *const ir_mod.TypeRegistry) bool {
    // Check the main type
    if (type_registry.lookup(idl_type.type)) |kind| {
        if (kind == .dictionary) return true;
    }

    // Check sequence element type
    if (idl_type.sequence) |elem_type| {
        if (typeReferencesDictionary(elem_type.*, type_registry)) return true;
    }

    // Check generic field
    if (idl_type.generic) |generic_str| {
        if (checkGenericStringForType(generic_str, type_registry, .dictionary)) return true;
    }

    // Check record key and value types
    if (idl_type.record) |rec| {
        if (typeReferencesDictionary(rec.key.*, type_registry)) return true;
        if (typeReferencesDictionary(rec.value.*, type_registry)) return true;
    }

    // Check union member types
    if (idl_type.unionTypes) |union_types| {
        for (union_types) |union_member| {
            if (typeReferencesDictionary(union_member, type_registry)) return true;
        }
    }

    return false;
}

/// Check if a generic string (like "CookieListItem" or "K, V") contains a type of the specified kind
fn checkGenericStringForType(generic_str: []const u8, type_registry: *const ir_mod.TypeRegistry, target_kind: ir_mod.TypeKind) bool {
    // Split on commas and check each part
    var iter = std.mem.splitSequence(u8, generic_str, ",");
    while (iter.next()) |part| {
        const trimmed = std.mem.trim(u8, part, " \t\n<>?");
        // Extract just the type name (skip sequence/record keywords)
        var type_name = trimmed;
        if (std.mem.startsWith(u8, trimmed, "sequence<")) {
            const start = "sequence<".len;
            if (start < trimmed.len) {
                type_name = std.mem.trim(u8, trimmed[start..], " \t\n<>?");
            }
        }
        // Check if this type is the target kind
        if (type_registry.lookup(type_name)) |kind| {
            if (kind == target_kind) return true;
        }
    }
    return false;
}

/// Collect dictionary type names referenced by an IDL type (excluding self)
/// Used to generate individual import statements instead of root import
fn collectReferencedDictionaries(idl_type: types.IDLType, type_registry: *const ir_mod.TypeRegistry, self_name: []const u8, result: *std.StringHashMap(void)) !void {
    // Check the main type
    if (type_registry.lookup(idl_type.type)) |kind| {
        if (kind == .dictionary and !std.mem.eql(u8, idl_type.type, self_name)) {
            try result.put(idl_type.type, {});
        }
    }

    // Check sequence element type
    if (idl_type.sequence) |elem_type| {
        try collectReferencedDictionaries(elem_type.*, type_registry, self_name, result);
    }

    // Check generic field
    if (idl_type.generic) |generic_str| {
        if (checkGenericStringForType(generic_str, type_registry, .dictionary)) {
            // Extract the dictionary names from generic string
            var iter = std.mem.splitSequence(u8, generic_str, ",");
            while (iter.next()) |part| {
                const trimmed = std.mem.trim(u8, part, " \t\n<>?");
                if (type_registry.lookup(trimmed)) |kind| {
                    if (kind == .dictionary and !std.mem.eql(u8, trimmed, self_name)) {
                        try result.put(trimmed, {});
                    }
                }
            }
        }
    }

    // Check record key and value types
    if (idl_type.record) |rec| {
        try collectReferencedDictionaries(rec.key.*, type_registry, self_name, result);
        try collectReferencedDictionaries(rec.value.*, type_registry, self_name, result);
    }

    // Check union member types
    if (idl_type.unionTypes) |union_types| {
        for (union_types) |union_member| {
            try collectReferencedDictionaries(union_member, type_registry, self_name, result);
        }
    }
}

/// Derive a semantic variant name from an IDL type
/// Converts WebIDL type names to valid Zig identifiers in snake_case
fn deriveVariantName(allocator: std.mem.Allocator, idl_type: types.IDLType) ![]const u8 {
    // Handle sequence types: sequence<T> -> "t_sequence"
    if (idl_type.sequence) |elem_type| {
        const elem_name = try deriveVariantName(allocator, elem_type.*);
        defer allocator.free(elem_name);
        return std.fmt.allocPrint(allocator, "{s}_sequence", .{elem_name});
    }

    // Handle record types: record<K, V> -> "k_v_record"
    if (idl_type.record) |rec| {
        const key_name = try deriveVariantName(allocator, rec.key.*);
        defer allocator.free(key_name);
        const val_name = try deriveVariantName(allocator, rec.value.*);
        defer allocator.free(val_name);
        return std.fmt.allocPrint(allocator, "{s}_{s}_record", .{ key_name, val_name });
    }

    // Handle union types (nested unions) - use first type's name with "_union" suffix
    if (idl_type.unionTypes) |union_types| {
        if (union_types.len > 0) {
            const first_name = try deriveVariantName(allocator, union_types[0]);
            defer allocator.free(first_name);
            return std.fmt.allocPrint(allocator, "{s}_union", .{first_name});
        }
        return allocator.dupe(u8, "union");
    }

    // Handle record type stored with .generic field: record<K, V>
    if (std.mem.eql(u8, idl_type.type, "record") and idl_type.generic != null) {
        const generic_str = idl_type.generic.?;
        if (std.mem.indexOf(u8, generic_str, ",")) |comma_idx| {
            const key_str = std.mem.trim(u8, generic_str[0..comma_idx], " \t");
            const val_str = std.mem.trim(u8, generic_str[comma_idx + 1 ..], " \t");
            const key_name = try sanitizeTypeName(allocator, key_str);
            defer allocator.free(key_name);
            const val_name = try sanitizeTypeName(allocator, val_str);
            defer allocator.free(val_name);
            return std.fmt.allocPrint(allocator, "{s}_{s}_record", .{ key_name, val_name });
        }
    }

    // Handle sequence type stored with .generic field: sequence<T>
    if (std.mem.eql(u8, idl_type.type, "sequence") and idl_type.generic != null) {
        const generic_str = idl_type.generic.?;
        const elem_name = try sanitizeTypeName(allocator, generic_str);
        defer allocator.free(elem_name);
        return std.fmt.allocPrint(allocator, "{s}_sequence", .{elem_name});
    }

    // Handle other generic types: Promise<T> -> "t_promise"
    if (idl_type.generic) |generic_arg| {
        const sanitized_generic = try sanitizeTypeName(allocator, generic_arg);
        defer allocator.free(sanitized_generic);
        const sanitized_base = try sanitizeTypeName(allocator, idl_type.type);
        defer allocator.free(sanitized_base);
        return std.fmt.allocPrint(allocator, "{s}_{s}", .{ sanitized_generic, sanitized_base });
    }

    // Simple type name - sanitize to valid Zig identifier
    return sanitizeTypeName(allocator, idl_type.type);
}

/// Sanitize a WebIDL type name to a valid Zig identifier in snake_case
fn sanitizeTypeName(allocator: std.mem.Allocator, type_name: []const u8) ![]const u8 {
    // Handle empty type name
    if (type_name.len == 0) {
        return allocator.dupe(u8, "unknown");
    }

    // Map common multi-word types
    const mappings = .{
        .{ "unsigned short", "ushort" },
        .{ "unsigned long long", "ulong_long" },
        .{ "unsigned long", "ulong" },
        .{ "long long", "long_long" },
        .{ "unrestricted float", "float" },
        .{ "unrestricted double", "double" },
    };

    inline for (mappings) |mapping| {
        if (std.mem.eql(u8, type_name, mapping[0])) {
            return allocator.dupe(u8, mapping[1]);
        }
    }

    // Allocate worst-case buffer: underscore before every char
    const buf = try allocator.alloc(u8, type_name.len * 2);
    errdefer allocator.free(buf);

    var len: usize = 0;
    var prev_was_lower = false;
    // Inside an extended attribute list (`[EnforceRange]` in a generic's text):
    // no part of the name.
    var in_brackets = false;

    for (type_name) |c| {
        if (c == '[') in_brackets = true;
        if (in_brackets) {
            if (c == ']') in_brackets = false;
            continue;
        }
        // Skip invalid characters for Zig identifiers
        if (c == ' ' or c == '-' or c == '<' or c == '>' or c == ',' or c == '?' or c == '(' or c == ')') {
            if (len > 0 and buf[len - 1] != '_') {
                buf[len] = '_';
                len += 1;
            }
            prev_was_lower = false;
            continue;
        }

        // Insert underscore before uppercase letters (for camelCase/PascalCase)
        if (std.ascii.isUpper(c)) {
            if (prev_was_lower and len > 0) {
                buf[len] = '_';
                len += 1;
            }
            buf[len] = std.ascii.toLower(c);
            len += 1;
            prev_was_lower = false;
        } else {
            buf[len] = c;
            len += 1;
            prev_was_lower = std.ascii.isLower(c);
        }
    }

    // Remove trailing underscores
    while (len > 0 and buf[len - 1] == '_') {
        len -= 1;
    }

    // Handle empty result
    if (len == 0) {
        allocator.free(buf);
        return allocator.dupe(u8, "value");
    }

    // Return slice of actual size
    const result = try allocator.dupe(u8, buf[0..len]);
    allocator.free(buf);
    return result;
}

/// Parse an inline type string like "sequence<ByteString>" or "ByteString" into an IDLType
/// Free what parseInlineType allocated (it sets only `type` and `generic`).
fn freeInlineType(allocator: std.mem.Allocator, idl_type: types.IDLType) void {
    allocator.free(idl_type.type);
    if (idl_type.generic) |generic| allocator.free(generic);
}

fn parseInlineType(allocator: std.mem.Allocator, type_str: []const u8) !types.IDLType {
    var trimmed = std.mem.trim(u8, type_str, " \t\n");
    var nullable = false;
    if (trimmed.len > 1 and trimmed[trimmed.len - 1] == '?') {
        nullable = true;
        trimmed = std.mem.trimEnd(u8, trimmed[0 .. trimmed.len - 1], " \t\n");
    }

    // Handle sequence<T>
    if (std.mem.startsWith(u8, trimmed, "sequence<")) {
        const start = "sequence<".len;
        var depth: usize = 1;
        var end = start;
        while (end < trimmed.len and depth > 0) {
            if (trimmed[end] == '<') depth += 1;
            if (trimmed[end] == '>') depth -= 1;
            if (depth > 0) end += 1;
        }
        if (end > start) {
            const inner = trimmed[start..end];
            return types.IDLType{
                .type = try allocator.dupe(u8, "sequence"),
                .generic = try allocator.dupe(u8, inner),
                .nullable = nullable,
            };
        }
    }

    // Handle FrozenArray<T>
    if (std.mem.startsWith(u8, trimmed, "FrozenArray<")) {
        const start = "FrozenArray<".len;
        var depth: usize = 1;
        var end = start;
        while (end < trimmed.len and depth > 0) {
            if (trimmed[end] == '<') depth += 1;
            if (trimmed[end] == '>') depth -= 1;
            if (depth > 0) end += 1;
        }
        if (end > start) {
            const inner = trimmed[start..end];
            return types.IDLType{
                .type = try allocator.dupe(u8, "FrozenArray"),
                .generic = try allocator.dupe(u8, inner),
                .nullable = nullable,
            };
        }
    }

    // Handle record<K, V>
    if (std.mem.startsWith(u8, trimmed, "record<")) {
        const start = "record<".len;
        var depth: usize = 1;
        var end = start;
        while (end < trimmed.len and depth > 0) {
            if (trimmed[end] == '<') depth += 1;
            if (trimmed[end] == '>') depth -= 1;
            if (depth > 0) end += 1;
        }
        if (end > start) {
            const inner = trimmed[start..end];
            return types.IDLType{
                .type = try allocator.dupe(u8, "record"),
                .generic = try allocator.dupe(u8, inner),
                .nullable = nullable,
            };
        }
    }

    // Simple type name
    return types.IDLType{
        .type = try allocator.dupe(u8, trimmed),
        .nullable = nullable,
    };
}

/// Write a type for typedef generation (handles callback references)
fn writeTypeForTypedef(allocator: std.mem.Allocator, w: anytype, idl_type: types.IDLType, typedefs_path: []const u8) !void {
    return writeTypeForTypedefWithRegistry(allocator, w, idl_type, typedefs_path, null);
}

/// Write a type for typedef generation with type registry for proper interface resolution
fn writeTypeForTypedefWithRegistry(allocator: std.mem.Allocator, w: anytype, idl_type: types.IDLType, typedefs_path: []const u8, type_registry: ?*const ir_mod.TypeRegistry) !void {
    const type_str = idl_type.type;

    // Check if this is a callback reference (requires type registry)
    if (type_registry) |reg| {
        if (typeReferencesCallback(idl_type, reg)) {
            // Reference the callback from callbacks module
            try w.print("callbacks.{s}", .{type_str});
            return;
        }
    }

    // Handle sequence types: sequence<T> -> []const T (and sequence<T?> -> []const ?T)
    if (idl_type.sequence) |elem_type| {
        try w.writeAll("[]const ");
        if (elem_type.nullable) try w.writeAll("?");
        try writeTypeForTypedefWithRegistry(allocator, w, elem_type.*, typedefs_path, type_registry);
        return;
    }

    // Handle sequence type stored with .generic field (parser sometimes uses this format)
    if (std.mem.eql(u8, type_str, "sequence") and idl_type.generic != null) {
        const inner_type_str = idl_type.generic.?;
        try w.writeAll("[]const ");
        const inner_idl_type = try parseInlineType(allocator, inner_type_str);
        defer freeInlineType(allocator, inner_idl_type);
        if (inner_idl_type.nullable) try w.writeAll("?");
        try writeTypeForTypedefWithRegistry(allocator, w, inner_idl_type, typedefs_path, type_registry);
        return;
    }

    // Handle record types: record<K, V> -> []const struct { key: K, value: V },
    // the entry marked `webidl_record_entry` (the binding converts a record by
    // WebIDL 3.2.23 from that marker, never from the struct's shape).
    if (idl_type.record) |rec| {
        try w.writeAll("[]const struct { pub const webidl_record_entry = true; key: ");
        try writeTypeForTypedefWithRegistry(allocator, w, rec.key.*, typedefs_path, type_registry);
        try w.writeAll(", value: ");
        try writeTypeForTypedefWithRegistry(allocator, w, rec.value.*, typedefs_path, type_registry);
        try w.writeAll(" }");
        return;
    }

    // Handle record type stored with .generic field
    if (std.mem.eql(u8, type_str, "record") and idl_type.generic != null) {
        const generic_str = idl_type.generic.?;
        if (std.mem.indexOf(u8, generic_str, ",")) |comma_idx| {
            const key_str = std.mem.trim(u8, generic_str[0..comma_idx], " \t");
            const val_str = std.mem.trim(u8, generic_str[comma_idx + 1 ..], " \t");
            try w.writeAll("[]const struct { pub const webidl_record_entry = true; key: ");
            const key_idl = try parseInlineType(allocator, key_str);
            defer freeInlineType(allocator, key_idl);
            try writeTypeForTypedefWithRegistry(allocator, w, key_idl, typedefs_path, type_registry);
            try w.writeAll(", value: ");
            const val_idl = try parseInlineType(allocator, val_str);
            defer freeInlineType(allocator, val_idl);
            try writeTypeForTypedefWithRegistry(allocator, w, val_idl, typedefs_path, type_registry);
            try w.writeAll(" }");
            return;
        }
    }

    // Use writeTypeSimple with registry for proper type resolution
    try writeTypeSimple(w, idl_type, type_registry);
}

/// Generate a typedef Zig file
pub fn generateTypedef(
    allocator: std.mem.Allocator,
    typedef: types.Typedef,
    typedefs_path: []const u8,
    ir: *const ir_mod.IR,
) !void {
    // Create typedefs directory
    const io = host.io();
    try host.cwd().createDirPath(io, typedefs_path);

    // Create typedef file
    const output_filename = try std.fmt.allocPrint(allocator, "{s}.zig", .{typedef.name});
    defer allocator.free(output_filename);

    const output_path = try std.fs.path.join(allocator, &.{ typedefs_path, output_filename });
    defer allocator.free(output_path);

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    // Write header
    try w.print("//! WebIDL typedef: {s}\n", .{typedef.name});
    try w.writeAll("//!\n");
    try w.writeAll("//! This file is AUTO-GENERATED. Do not edit manually.\n");
    try w.writeAll("\n");

    // Import runtime (needed for DOMString types and Instance)
    // NOTE: v8 import removed - use runtime.JSValue instead of v8.JSValue
    try w.writeAll("const runtime = @import(\"runtime\");\n");
    // A union's arms table is typed webidl.UnionArm.
    if (typedef.idlType.unionTypes != null) try w.writeAll("const webidl = @import(\"webidl\");\n");

    // Check if typedef references a callback - if so, import callbacks module
    const needs_callbacks = typeReferencesCallback(typedef.idlType, &ir.type_registry);
    if (needs_callbacks) {
        try w.writeAll("const callbacks = @import(\"callbacks\");\n");
    }

    // Check if typedef references other typedefs - if so, import typedefs module
    const needs_typedefs = typeReferencesTypedef(typedef.idlType, &ir.type_registry);
    if (needs_typedefs) {
        try w.writeAll("const typedefs = @import(\"root.zig\");\n");
    }

    // Check if typedef references dictionaries - if so, import dictionaries module
    // This is needed for union types that include dictionary variants
    const needs_dictionaries = typeReferencesDictionary(typedef.idlType, &ir.type_registry);
    if (needs_dictionaries) {
        try w.writeAll("const dictionaries = @import(\"dictionaries\");\n");
    }

    // Check if typedef references enums - if so, import enums module
    const needs_enums = typeReferencesEnum(typedef.idlType, &ir.type_registry);
    if (needs_enums) {
        try w.writeAll("const enums = @import(\"enums\");\n");
    }

    try w.writeAll("\n");

    // Check if it's a union type
    if (typedef.idlType.unionTypes) |union_types| {
        // Generate tagged union with semantic variant names
        try w.print("pub const {s} = union(enum) {{\n", .{typedef.name});

        // Track used names to handle duplicates
        var used_names = std.StringHashMap(u32).init(allocator);
        defer {
            var key_iter = used_names.keyIterator();
            while (key_iter.next()) |key| {
                allocator.free(key.*);
            }
            used_names.deinit();
        }

        // The fields' names, for the arms table.
        var field_names = std.ArrayList([]const u8).empty;
        defer {
            for (field_names.items) |name| allocator.free(name);
            field_names.deinit(allocator);
        }

        for (union_types) |union_type| {
            // Derive semantic name from the IDL type
            const base_name = try deriveVariantName(allocator, union_type);
            defer allocator.free(base_name);

            // Handle duplicate names by appending a number
            const count = used_names.get(base_name) orelse 0;
            const key_copy = try allocator.dupe(u8, base_name);
            try used_names.put(key_copy, count + 1);

            const variant_name = if (count == 0)
                try allocator.dupe(u8, base_name)
            else
                try std.fmt.allocPrint(allocator, "{s}_{d}", .{ base_name, count });
            {
                errdefer allocator.free(variant_name);
                try field_names.append(allocator, variant_name);
            }

            try w.print("    {s}: ", .{variant_name});
            try writeTypeForTypedefWithRegistry(allocator, w, union_type, typedefs_path, &ir.type_registry);
            try w.writeAll(",\n");
        }

        try writeRestrictedArms(allocator, w, union_types, ir);
        try union_arms.writeArms(w, typedef.name, union_types, field_names.items, ir);

        try w.writeAll("};\n");
    } else {
        // Simple type alias
        try w.print("pub const {s} = ", .{typedef.name});

        // Handle nullable prefix
        if (typedef.idlType.nullable) {
            try w.writeAll("?");
        }

        try writeTypeForTypedefWithRegistry(allocator, w, typedef.idlType, typedefs_path, &ir.type_registry);
        try w.writeAll(";\n");
    }

    try file_writer.finish(output_path);
}

/// A union's restricted `double` and `float` arms (WebIDL 3.2.5, 3.2.7: not
/// `unrestricted`), written inside the union - its arm names, as the
/// typedef writer names them:
///
///     pub const restricted_arms = .{"double"};
///
/// WebIDL 3.2.25 converts a value taken by a numeric arm "to that numeric
/// type" (steps 13 and 17), the arm's own conversion, so a restricted arm
/// refuses NaN and the infinities; the binding's union conversion reads this
/// (conversions.zig, `requireFiniteArm`). `double` and `unrestricted double`
/// are both f64 and both arms are named `double`, so the arm's name cannot
/// say which it is. Blink converts each arm with its own type's traits
/// (NativeValueTraits<IDLDouble> vs IDLUnrestrictedDouble). Nothing when the
/// union has no such arm.
pub fn writeRestrictedArms(allocator: std.mem.Allocator, w: anytype, union_types: []const types.IDLType, ir: *const ir_mod.IR) !void {
    var names = std.ArrayList([]const u8).empty;
    defer {
        for (names.items) |name| allocator.free(name);
        names.deinit(allocator);
    }
    // The arm names exactly as the field loop above derives them.
    var used_names = std.StringHashMap(u32).init(allocator);
    defer {
        var key_iter = used_names.keyIterator();
        while (key_iter.next()) |key| allocator.free(key.*);
        used_names.deinit();
    }
    for (union_types) |union_type| {
        const base_name = try deriveVariantName(allocator, union_type);
        defer allocator.free(base_name);
        const entry = try used_names.getOrPut(base_name);
        if (!entry.found_existing) {
            entry.key_ptr.* = try allocator.dupe(u8, base_name);
            entry.value_ptr.* = 0;
        }
        const count = entry.value_ptr.*;
        entry.value_ptr.* += 1;
        if (!writer.isRestrictedFloat(union_type, ir)) continue;
        const variant_name = if (count == 0)
            try allocator.dupe(u8, base_name)
        else
            try std.fmt.allocPrint(allocator, "{s}_{d}", .{ base_name, count });
        try names.append(allocator, variant_name);
    }
    if (names.items.len == 0) return;
    try w.writeAll("\n    /// WebIDL `double` and `float` arms (not `unrestricted`): a value one of\n");
    try w.writeAll("    /// them takes is a TypeError when NaN or infinite (3.2.5, 3.2.7, 3.2.25).\n");
    try w.writeAll("    pub const restricted_arms = .{");
    for (names.items, 0..) |name, i| {
        try w.print("{s}\"{s}\"", .{ if (i == 0) "" else ", ", name });
    }
    try w.writeAll("};\n");
}

/// Write a type for dictionary member with proper type resolution
/// Handles sequence types, record types, and uses type registry for resolution
fn writeDictionaryMemberType(allocator: std.mem.Allocator, w: anytype, idl_type: types.IDLType, type_registry: *const ir_mod.TypeRegistry) !void {
    const type_str = idl_type.type;

    // Handle sequence types: sequence<T> -> []const T (and sequence<T?> -> []const ?T)
    if (idl_type.sequence) |elem_type| {
        try w.writeAll("[]const ");
        if (elem_type.nullable) try w.writeAll("?");
        try writeDictionaryMemberType(allocator, w, elem_type.*, type_registry);
        return;
    }

    // Handle sequence type stored with .generic field (parser sometimes uses this format)
    if (std.mem.eql(u8, type_str, "sequence") and idl_type.generic != null) {
        const inner_type_str = idl_type.generic.?;
        try w.writeAll("[]const ");
        const inner_idl_type = try parseInlineType(allocator, inner_type_str);
        defer freeInlineType(allocator, inner_idl_type);
        if (inner_idl_type.nullable) try w.writeAll("?");
        try writeDictionaryMemberType(allocator, w, inner_idl_type, type_registry);
        return;
    }

    // Handle record types: record<K, V> -> []const struct { key: K, value: V },
    // the entry marked `webidl_record_entry` (the binding converts a record by
    // WebIDL 3.2.23 from that marker, never from the struct's shape).
    if (idl_type.record) |rec| {
        try w.writeAll("[]const struct { pub const webidl_record_entry = true; key: ");
        try writeDictionaryMemberType(allocator, w, rec.key.*, type_registry);
        try w.writeAll(", value: ");
        try writeDictionaryMemberType(allocator, w, rec.value.*, type_registry);
        try w.writeAll(" }");
        return;
    }

    // Handle record type stored with .generic field
    if (std.mem.eql(u8, type_str, "record") and idl_type.generic != null) {
        const generic_str = idl_type.generic.?;
        if (std.mem.indexOf(u8, generic_str, ",")) |comma_idx| {
            const key_str = std.mem.trim(u8, generic_str[0..comma_idx], " \t");
            const val_str = std.mem.trim(u8, generic_str[comma_idx + 1 ..], " \t");
            try w.writeAll("[]const struct { pub const webidl_record_entry = true; key: ");
            const key_idl = try parseInlineType(allocator, key_str);
            defer freeInlineType(allocator, key_idl);
            try writeDictionaryMemberType(allocator, w, key_idl, type_registry);
            try w.writeAll(", value: ");
            const val_idl = try parseInlineType(allocator, val_str);
            defer freeInlineType(allocator, val_idl);
            try writeDictionaryMemberType(allocator, w, val_idl, type_registry);
            try w.writeAll(" }");
            return;
        }
    }

    // Special handling for dictionary references - use direct import (no module prefix)
    // since dictionaries import each other directly to avoid circular imports via root
    if (type_registry.lookup(type_str)) |kind| {
        if (kind == .dictionary) {
            // Use the type name directly (imported at top of file)
            try w.print("{s}", .{type_str});
            return;
        }
    }

    // Use writeTypeSimple with registry for proper type resolution of other types
    try writeTypeSimple(w, idl_type, type_registry);
}

/// Whether an optional nullable dictionary member is `webidl.Opt(?T)` -
/// present (null included) apart from absent - rather than `?T = null`.
///
/// WebIDL 3.2.18 (JavaScript to dictionary) step 4.1.4: "If jsMemberValue is
/// not undefined", set result[key] to its IDL value; otherwise a default, if
/// the member has one. So `{ body: null }` HAS `body`, null, where `{}` has
/// none, and an algorithm that asks whether a member "exists" sees the
/// difference: Fetch's Request constructor (step 13 "If init is not empty",
/// step 29 init["signal"]), DOM's "flatten element creation options"
/// (customElementRegistry), Web Animations' animate() step 3 (timeline). A
/// dictionary the platform RETURNS defines each present member (3.2.18,
/// dictionary to JavaScript), a null one included (getComputedTiming()'s
/// progress, a Report's body). Chrome 157 and Firefox 161 both make
/// `new Request(r, { body: null })` non-empty (its referrer becomes
/// "about:client"; tmp/probes/codegen1). So every optional nullable member
/// with no default keeps its presence (lane codegen1, queue 44 N2, ruling
/// codegen1-3; it replaces the per-member allowlist lanes bind1, anim1 and
/// net1 kept). One whose default is null needs none: absent is that null. One
/// with a non-null default must tell omission (the default) from a present
/// null.
fn dictionaryMemberKeepsPresence(dictionary_name: []const u8, member: types.DictionaryMember) bool {
    _ = dictionary_name;
    if (member.required or !member.idlType.nullable) return false;
    return if (member.default) |value| value != .null else true;
}

/// Generate a dictionary Zig struct
pub fn generateDictionary(
    allocator: std.mem.Allocator,
    dictionary: types.Dictionary,
    dictionaries_path: []const u8,
    ir: *const ir_mod.IR,
) !void {
    // Create dictionaries directory
    const io = host.io();
    try host.cwd().createDirPath(io, dictionaries_path);

    // Create dictionary file
    const output_filename = try std.fmt.allocPrint(allocator, "{s}.zig", .{dictionary.name});
    defer allocator.free(output_filename);

    const output_path = try std.fs.path.join(allocator, &.{ dictionaries_path, output_filename });
    defer allocator.free(output_path);

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    try writeDictionary(allocator, file_writer.writer(), dictionary, ir);
    try file_writer.finish(output_path);
}

/// A dictionary member whose type is the dictionary itself (nullable or not;
/// not through a sequence, which is a slice and lays out): Zig cannot lay out
/// a struct that contains itself, so the member is BOXED - an optional
/// pointer to the dictionary, which whoever makes the dictionary allocates
/// and frees with it. (WebIDL forbids a dictionary member whose type
/// includes its own dictionary; Service Workers' RouterCondition has one,
/// `RouterCondition not`, and its sequence `_or`.)
pub fn dictionaryMemberIsBoxed(dictionary_name: []const u8, member: types.DictionaryMember) bool {
    const t = member.idlType;
    if (t.sequence != null or t.record != null or t.unionTypes != null or t.generic != null) return false;
    return std.mem.eql(u8, t.type, dictionary_name);
}

/// The dictionary's Zig file, written to `w` (generateDictionary's output).
pub fn writeDictionary(
    allocator: std.mem.Allocator,
    w: *std.Io.Writer,
    dictionary: types.Dictionary,
    ir: *const ir_mod.IR,
) !void {
    // Write header
    try w.print("//! WebIDL dictionary: {s}\n", .{dictionary.name});
    try w.writeAll("//!\n");
    try w.writeAll("//! This file is AUTO-GENERATED. Do not edit manually.\n");
    try w.writeAll("\n");

    // Scan dictionary members to determine required imports
    var needs_typedefs = false;
    var needs_enums = false;
    var needs_callbacks = false;

    // Collect referenced dictionary names for individual imports (not self)
    var referenced_dicts = std.StringHashMap(void).init(allocator);
    defer referenced_dicts.deinit();

    for (dictionary.members) |member| {
        if (!needs_typedefs and typeReferencesTypedef(member.idlType, &ir.type_registry)) {
            needs_typedefs = true;
        }
        if (!needs_enums and typeReferencesEnum(member.idlType, &ir.type_registry)) {
            needs_enums = true;
        }
        // Collect dictionary type names instead of just setting a flag
        try collectReferencedDictionaries(member.idlType, &ir.type_registry, dictionary.name, &referenced_dicts);
        if (!needs_callbacks and typeReferencesCallback(member.idlType, &ir.type_registry)) {
            needs_callbacks = true;
        }
    }

    // Write imports
    // NOTE: v8 import removed - use runtime.JSValue instead of v8.JSValue
    try w.writeAll("const runtime = @import(\"runtime\");\n");
    // Nullable members with a non-null default must distinguish omission
    // (apply the default) from a present null. Keep the existing registry
    // exception too: attachShadow distinguishes them without an IDL default.
    const needs_presence = for (dictionary.members) |member| {
        if (dictionaryMemberKeepsPresence(dictionary.name, member)) break true;
    } else false;
    if (needs_presence) {
        try w.writeAll("const webidl = @import(\"webidl\");\n");
    }
    if (needs_typedefs) {
        try w.writeAll("const typedefs = @import(\"typedefs\");\n");
    }
    if (needs_enums) {
        try w.writeAll("const enums = @import(\"enums\");\n");
    }
    // Import specific dictionary files instead of root (to avoid circular imports)
    var dict_iter = referenced_dicts.iterator();
    while (dict_iter.next()) |entry| {
        const dict_name = entry.key_ptr.*;
        try w.print("const {s} = @import(\"{s}.zig\").{s};\n", .{ dict_name, dict_name, dict_name });
    }
    if (needs_callbacks) {
        try w.writeAll("const callbacks = @import(\"callbacks\");\n");
    }

    // Import base dictionary if inheritance exists
    if (dictionary.inheritance) |base_name| {
        // Don't duplicate if already imported
        if (!referenced_dicts.contains(base_name)) {
            try w.print("const {s} = @import(\"{s}.zig\").{s};\n", .{ base_name, base_name, base_name });
        }
    }

    try w.writeAll("\n");

    // Generate struct
    try w.print("pub const {s} = struct {{\n", .{dictionary.name});
    // The positive marker the binding's dictionary rules test (conversion
    // member by member, handle ownership, defaults): a struct that does not
    // carry it is never taken for a dictionary, whatever its fields - a
    // callback value holding its argument's handle once was (lane bind1).
    try w.writeAll("    /// A WebIDL dictionary (the binding's dictionary rules read this marker).\n");
    try w.writeAll("    pub const webidl_dictionary = true;\n");

    // If inheriting, embed base dictionary fields
    if (dictionary.inheritance) |base_name| {
        try w.print("    // Inherited from {s}\n", .{base_name});
        try w.print("    base: {s},\n\n", .{base_name});
    }

    // Generate fields from members
    for (dictionary.members) |member| {
        // Escape Zig keywords by wrapping in @"..." syntax
        if (isZigKeyword(member.name)) {
            try w.print("    @\"{s}\": ", .{member.name});
        } else {
            try w.print("    {s}: ", .{member.name});
        }

        // Dictionary members are optional by default unless required
        const is_required = member.required;
        const keep_presence = dictionaryMemberKeepsPresence(dictionary.name, member);
        if (keep_presence) {
            try w.writeAll("webidl.Opt(?");
        } else if (!is_required) {
            try w.writeAll("?");
        }

        if (dictionaryMemberIsBoxed(dictionary.name, member)) try w.writeAll("*const ");
        try writeDictionaryMemberType(allocator, w, member.idlType, &ir.type_registry);

        // Default value
        if (keep_presence) {
            try w.writeAll(") = .notPassed()");
        } else if (!is_required) {
            try w.writeAll(" = null");
        }

        try w.writeAll(",\n");
    }

    // Which members' NaN and infinities are a TypeError (the dictionary
    // converter reads it).
    try writer.writeRestrictedMembers(w, dictionary.members, ir);
    // Which members are ByteStrings: a code unit above 0xFF is a TypeError
    // (the dictionary converter reads it).
    try writer.writeByteStringMembers(w, dictionary.members, ir);
    // Which members are `object` (or sequences of it): a value that is not an
    // Object throws a TypeError.
    try writer.writeObjectMembers(w, dictionary.members, ir);
    // Which members keep a present null as `.null` (the converter reads it).
    try writer.writeAnyMembers(w, dictionary.members);
    // Each optional member's IDL default: written to script when unset.
    try writer.writeMemberDefaults(w, dictionary.members, ir);
    // Which optional members' present null is the value null.
    try writer.writeNullableMembers(w, dictionary.members, ir);
    // Which integer members take [EnforceRange]'s or [Clamp]'s conversion.
    try writer.writeIntegerMembers(w, dictionary.members);
    // Which members convert to an interface type, and the interface each
    // must implement.
    try writer.writeInterfaceMembers(w, dictionary.members, &ir.type_registry);
    // Which members are boxed (their type is this dictionary): a converter
    // allocates the pointee and frees it with the dictionary.
    try writeBoxedMembers(w, dictionary);

    try w.writeAll("};\n");

    try w.flush();
}

/// `pub const boxed_members = .{ ... };` - the members `dictionaryMemberIsBoxed`
/// made pointers; nothing when there are none.
fn writeBoxedMembers(w: *std.Io.Writer, dictionary: types.Dictionary) !void {
    var any = false;
    for (dictionary.members) |member| {
        if (!dictionaryMemberIsBoxed(dictionary.name, member)) continue;
        if (!any) {
            try w.writeAll("\n    /// Members whose type is this dictionary, boxed: a converter allocates\n");
            try w.writeAll("    /// the pointee and frees it with the dictionary.\n");
            try w.writeAll("    pub const boxed_members = .{");
            any = true;
        } else try w.writeAll(",");
        try w.print(" \"{s}\"", .{member.name});
    }
    if (any) try w.writeAll(" };\n");
}

/// Generate an enum Zig file
pub fn generateEnum(
    allocator: std.mem.Allocator,
    enum_type: types.Enum,
    enums_path: []const u8,
) !void {
    // Create enums directory
    const io = host.io();
    try host.cwd().createDirPath(io, enums_path);

    // Create enum file
    const output_filename = try std.fmt.allocPrint(allocator, "{s}.zig", .{enum_type.name});
    defer allocator.free(output_filename);

    const output_path = try std.fs.path.join(allocator, &.{ enums_path, output_filename });
    defer allocator.free(output_path);

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    try writeEnum(w, enum_type);
    try file_writer.finish(output_path);
}

/// An enumeration's Zig enum: a variant per value, its identifier the value
/// with every character that cannot appear in one made `_` (the quotes
/// included, so "back_forward" is `_back_forward_`), and `idl_values`,
/// variant i's exact IDL string at index i. The variant names are what impls
/// write; the table is what script sees - the binding converts through it
/// in both directions (WebIDL 3.2.23/3.2.24), because the name cannot be
/// turned back into the string: `_back_forward_` is "back_forward", not
/// "back-forward", and `_same_origin_` is "same-origin".
pub fn writeEnum(w: *std.Io.Writer, enum_type: types.Enum) !void {
    // Write header
    try w.print("//! WebIDL enum: {s}\n", .{enum_type.name});
    try w.writeAll("//!\n");
    try w.writeAll("//! This file is AUTO-GENERATED. Do not edit manually.\n");
    try w.writeAll("\n");

    // Generate enum
    try w.print("pub const {s} = enum {{\n", .{enum_type.name});

    for (enum_type.values) |value| {
        try w.writeAll("    ");
        // Convert enum value to valid Zig identifier: replace invalid
        // characters with underscores
        for (value) |c| {
            try w.writeByte(if (std.ascii.isAlphanumeric(c) or c == '_') c else '_');
        }
        try w.writeAll(",\n");
    }

    try w.writeAll("\n");
    try w.writeAll("    /// Each variant's value exactly as the IDL spells it, by variant index.\n");
    try w.writeAll("    pub const idl_values = [_][]const u8{");
    for (enum_type.values, 0..) |value, i| {
        try w.writeAll(if (i == 0) " " else ", ");
        // The parser keeps a value's quotes: the string is what they enclose.
        const unquoted = if (value.len >= 2 and value[0] == '"' and value[value.len - 1] == '"') value[1 .. value.len - 1] else value;
        try w.print("\"{f}\"", .{std.zig.fmtString(unquoted)});
    }
    try w.writeAll(" };\n");
    try w.writeAll("};\n");
}

const CallbackImports = struct {
    webidl: bool = false,
    dictionaries: bool = false,
    typedefs: bool = false,
    enums: bool = false,
    interfaces: bool = false,
};

fn formatCallbackZigType(
    allocator: std.mem.Allocator,
    idl_type: types.IDLType,
    type_registry: ?*const ir_mod.TypeRegistry,
    used: *CallbackImports,
) ![]u8 {
    var out = std.ArrayList(u8).empty;
    errdefer out.deinit(allocator);
    if (idl_type.nullable) try out.append(allocator, '?');
    try appendCallbackBaseZigType(allocator, &out, idl_type, type_registry, used);
    return out.toOwnedSlice(allocator);
}

fn appendCallbackBaseZigType(
    allocator: std.mem.Allocator,
    out: *std.ArrayList(u8),
    idl_type: types.IDLType,
    type_registry: ?*const ir_mod.TypeRegistry,
    used: *CallbackImports,
) !void {
    const t = idl_type.type;
    if (idl_type.sequence) |elem| {
        try out.appendSlice(allocator, "[]const ");
        if (elem.nullable) try out.append(allocator, '?');
        try appendCallbackBaseZigType(allocator, out, elem.*, type_registry, used);
        return;
    }
    if ((std.mem.eql(u8, t, "sequence") or std.mem.eql(u8, t, "FrozenArray")) and idl_type.generic != null) {
        try out.appendSlice(allocator, "[]const ");
        const inner = try parseInlineType(allocator, idl_type.generic.?);
        defer freeInlineType(allocator, inner);
        if (inner.nullable) try out.append(allocator, '?');
        try appendCallbackBaseZigType(allocator, out, inner, type_registry, used);
        return;
    }
    if (std.mem.eql(u8, t, "void") or std.mem.eql(u8, t, "undefined")) {
        try out.appendSlice(allocator, "void");
    } else if (std.mem.eql(u8, t, "any") or std.mem.eql(u8, t, "object")) {
        try out.appendSlice(allocator, "runtime.JSValue");
    } else if (std.mem.eql(u8, t, "boolean")) {
        try out.appendSlice(allocator, "bool");
    } else if (std.mem.eql(u8, t, "byte")) {
        try out.appendSlice(allocator, "i8");
    } else if (std.mem.eql(u8, t, "octet")) {
        try out.appendSlice(allocator, "u8");
    } else if (std.mem.eql(u8, t, "short")) {
        try out.appendSlice(allocator, "i16");
    } else if (std.mem.eql(u8, t, "unsigned short") or std.mem.eql(u8, t, "unsignedshort")) {
        try out.appendSlice(allocator, "u16");
    } else if (std.mem.eql(u8, t, "long")) {
        try out.appendSlice(allocator, "i32");
    } else if (std.mem.eql(u8, t, "unsigned long") or std.mem.eql(u8, t, "unsignedlong")) {
        try out.appendSlice(allocator, "u32");
    } else if (std.mem.eql(u8, t, "long long") or std.mem.eql(u8, t, "longlong")) {
        try out.appendSlice(allocator, "i64");
    } else if (std.mem.eql(u8, t, "unsigned long long") or std.mem.eql(u8, t, "unsignedlonglong")) {
        try out.appendSlice(allocator, "u64");
    } else if (std.mem.eql(u8, t, "float") or std.mem.eql(u8, t, "unrestricted float") or std.mem.eql(u8, t, "unrestrictedfloat")) {
        try out.appendSlice(allocator, "f32");
    } else if (std.mem.eql(u8, t, "double") or std.mem.eql(u8, t, "unrestricted double") or std.mem.eql(u8, t, "unrestricteddouble")) {
        try out.appendSlice(allocator, "f64");
    } else if (std.mem.eql(u8, t, "DOMString")) {
        try out.appendSlice(allocator, "runtime.DOMString");
    } else if (std.mem.eql(u8, t, "USVString")) {
        try out.appendSlice(allocator, "runtime.USVString");
    } else if (std.mem.eql(u8, t, "ByteString")) {
        try out.appendSlice(allocator, "runtime.ByteString");
    } else if (type_registry) |reg| {
        if (reg.lookup(t)) |kind| {
            switch (kind) {
                .interface => try out.appendSlice(allocator, "*runtime.Instance"),
                .callback_interface => try out.appendSlice(allocator, "runtime.BorrowedCallbackInterface"),
                .callback => try out.appendSlice(allocator, "runtime.BorrowedCallbackFunction"),
                .dictionary => {
                    used.dictionaries = true;
                    try out.appendSlice(allocator, "dictionaries.");
                    try out.appendSlice(allocator, t);
                },
                .typedef => {
                    used.typedefs = true;
                    try out.appendSlice(allocator, "typedefs.");
                    try out.appendSlice(allocator, t);
                },
                .enum_type => {
                    used.enums = true;
                    try out.appendSlice(allocator, "enums.");
                    try out.appendSlice(allocator, t);
                },
                else => try out.appendSlice(allocator, "runtime.JSValue"),
            }
        } else {
            try out.appendSlice(allocator, "runtime.JSValue");
        }
    } else {
        try out.appendSlice(allocator, "runtime.JSValue");
    }
}

/// The `engine.ReturnOptions` a generated helper passes: the return type's
/// interface, a restricted float or ByteString return, and `identifier` -
/// the callback type's name, which the engine hands HostHooks.
/// recordTimingInfoForUserCallback (Long Animation Frames' invoker name for
/// a user callback; Blink's class_like_name_, one per callback type).
fn formatReturnOptionsLiteral(
    allocator: std.mem.Allocator,
    idl_type: types.IDLType,
    type_registry: ?*const ir_mod.TypeRegistry,
    ir: ?*const ir_mod.IR,
    used: *CallbackImports,
    inline_interfaces_import: bool,
    identifier: []const u8,
) ![]u8 {
    const iface_name = writer.interfaceTypeName(idl_type, type_registry);
    const restricted = writer.isRestrictedFloat(idl_type, ir);
    const byte_str = writer.isByteString(idl_type, ir);
    var out = std.ArrayList(u8).empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, ".{ ");
    if (iface_name) |name| {
        if (!inline_interfaces_import) used.interfaces = true;
        try out.appendSlice(allocator, if (inline_interfaces_import) ".interface = @import(\"interfaces\")." else ".interface = interfaces.");
        try out.appendSlice(allocator, name);
        try out.appendSlice(allocator, ", ");
    }
    if (restricted) try out.appendSlice(allocator, ".restricted_float = true, ");
    if (byte_str) try out.appendSlice(allocator, ".byte_string = true, ");
    try out.appendSlice(allocator, ".identifier = \"");
    try out.appendSlice(allocator, identifier);
    try out.appendSlice(allocator, "\" }");
    return out.toOwnedSlice(allocator);
}

/// WebIDL 3.11 "call a user object's operation": emit `invoke_<op>` helpers on
/// generated callback interfaces (`EventListener`, `NodeFilter`, `XPathNSResolver`).
fn writeCallbackInterfaceInvokers(
    allocator: std.mem.Allocator,
    w: anytype,
    interface_name: []const u8,
    own_ops: []const types.Operation,
    type_registry: ?*const ir_mod.TypeRegistry,
    ir: ?*const ir_mod.IR,
) !void {
    var has_named = false;
    for (own_ops) |op| {
        if (op.name != null and !op.static) {
            has_named = true;
            break;
        }
    }
    if (!has_named) return;

    try w.writeAll("\n    const engine = @import(\"engine\");\n");
    for (own_ops) |op| {
        const op_name = op.name orelse continue;
        if (op.static) continue;

        var used: CallbackImports = .{};
        const ret_type = try formatCallbackZigType(allocator, op.idlType, type_registry, &used);
        defer allocator.free(ret_type);
        const ret_opts = try formatReturnOptionsLiteral(allocator, op.idlType, type_registry, ir, &used, true, interface_name);
        defer allocator.free(ret_opts);

        try w.print("\n    /// WebIDL 3.11 \"call a user object's operation\" for `{s}`.\n", .{op_name});
        try w.print("    pub fn invoke_{s}(\n", .{op_name});
        try w.writeAll("        realm: engine.Context,\n");
        try w.writeAll("        callback: *const engine.CallbackInterface,\n");
        try w.writeAll("        this_arg: engine.CallbackThis,\n");
        for (op.arguments) |arg| {
            const arg_type = try formatCallbackZigType(allocator, arg.idlType, type_registry, &used);
            defer allocator.free(arg_type);
            const escaped = escapeIfKeyword(arg.name);
            if (arg.optional) {
                try w.print("        {s}: webidl.Opt({s}),\n", .{ escaped, arg_type });
            } else {
                try w.print("        {s}: {s},\n", .{ escaped, arg_type });
            }
        }
        try w.writeAll("        behavior: engine.ExceptionBehavior,\n");
        try w.writeAll("        allocator: std.mem.Allocator,\n");
        try w.print("    ) engine.Error!engine.Returned({s}) {{\n", .{ret_type});
        try w.print("        return engine.callUserObjectOperationAs({s}, {s}, realm, callback, \"{s}\", this_arg, .{{", .{ ret_type, ret_opts, op_name });
        for (op.arguments, 0..) |arg, i| {
            if (i > 0) try w.writeAll(", ");
            try w.writeAll(escapeIfKeyword(arg.name));
        }
        try w.writeAll("}, behavior, allocator);\n");
        try w.writeAll("    }\n");
    }
}

/// Generate a callback Zig file with its borrowed alias, typed `Return` /
/// `return_options` (or `is_promise = true`), typed `Args`, and `invoke` /
/// `construct` wrappers over the engine protocol (WebIDL 3.12).
pub fn generateCallback(
    allocator: std.mem.Allocator,
    callback: types.Callback,
    callbacks_path: []const u8,
    ir: *const ir_mod.IR,
) !void {
    const type_registry = &ir.type_registry;
    const is_promise = std.mem.eql(u8, callback.idlType.type, "Promise");

    var used: CallbackImports = .{};
    const ret_type = if (is_promise)
        try allocator.dupe(u8, "engine.Owned")
    else
        try formatCallbackZigType(allocator, callback.idlType, type_registry, &used);
    defer allocator.free(ret_type);

    const ret_opts = if (is_promise)
        try allocator.dupe(u8, ".{}")
    else
        try formatReturnOptionsLiteral(allocator, callback.idlType, type_registry, ir, &used, false, callback.name);
    defer allocator.free(ret_opts);

    var arg_types = std.ArrayList([]u8).empty;
    defer {
        for (arg_types.items) |s| allocator.free(s);
        arg_types.deinit(allocator);
    }
    for (callback.arguments) |arg| {
        const zig_t = try formatCallbackZigType(allocator, arg.idlType, type_registry, &used);
        try arg_types.append(allocator, zig_t);
        if (arg.optional) used.webidl = true;
    }

    // Create callbacks directory
    const io = host.io();
    try host.cwd().createDirPath(io, callbacks_path);

    // Create callback file
    const output_filename = try std.fmt.allocPrint(allocator, "{s}.zig", .{callback.name});
    defer allocator.free(output_filename);

    const output_path = try std.fs.path.join(allocator, &.{ callbacks_path, output_filename });
    defer allocator.free(output_path);

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    // Write header
    try w.print("//! WebIDL callback: {s}\n", .{callback.name});
    try w.writeAll("//!\n");
    try w.writeAll("//! This file is AUTO-GENERATED. Do not edit manually.\n");
    try w.writeAll("\n");

    if (!is_promise) try w.writeAll("const std = @import(\"std\");\n");
    try w.writeAll("const runtime = @import(\"runtime\");\n");
    try w.writeAll("const engine = @import(\"engine\");\n");
    if (used.webidl) try w.writeAll("const webidl = @import(\"webidl\");\n");
    if (used.dictionaries) try w.writeAll("const dictionaries = @import(\"dictionaries\");\n");
    if (used.typedefs) try w.writeAll("const typedefs = @import(\"typedefs\");\n");
    if (used.enums) try w.writeAll("const enums = @import(\"enums\");\n");
    if (used.interfaces) try w.writeAll("const interfaces = @import(\"interfaces\");\n");
    try w.writeAll("\n");

    // The type every position of this callback function type converts to
    // (WebIDL 3.2.19): the engine protocol's borrowed callback function -
    // BORROWED for the call, kept with `keep()` (engine.keepCallbackFunction).
    try w.writeAll("/// ");
    try writeIdlCallbackSignature(w, callback);
    try w.writeAll("\n");
    try w.print("pub const {s} = runtime.BorrowedCallbackFunction;\n\n", .{callback.name});

    if (is_promise) {
        try w.writeAll("pub const is_promise = true;\n\n");
    } else {
        try w.print("pub const Return = {s};\n", .{ret_type});
        try w.print("pub const return_options: engine.ReturnOptions = {s};\n\n", .{ret_opts});
    }

    // Typed WebIDL argument struct (converted in declaration order by WebIDL 3.12 step 10).
    try w.writeAll("pub const Args = struct {");
    if (callback.arguments.len == 0) {
        try w.writeAll("};\n\n");
    } else {
        try w.writeAll("\n");
        for (callback.arguments, arg_types.items) |arg, zig_t| {
            const escaped = escapeIfKeyword(arg.name);
            if (arg.variadic) {
                try w.print("    {s}: []const {s} = &.{{}},\n", .{ escaped, zig_t });
            } else if (arg.optional) {
                try w.print("    {s}: webidl.Opt({s}) = .notPassed(),\n", .{ escaped, zig_t });
            } else {
                try w.print("    {s}: {s},\n", .{ escaped, zig_t });
            }
        }
        try w.writeAll("};\n\n");
    }

    if (is_promise) {
        // The callback type's identifier goes to the engine with each call
        // (HostHooks.recordTimingInfoForUserCallback: Long Animation Frames'
        // invoker name).
        try w.print(
            \\/// WebIDL 3.12 "invoke a callback function" for a Promise-returning callback (WebIDL 3.2.24).
            \\pub fn invoke(
            \\    realm: engine.Context,
            \\    callback: *const engine.CallbackFunction,
            \\    this_arg: engine.CallbackThis,
            \\    args: Args,
            \\) engine.Error!engine.Owned {{
            \\    return engine.invokeCallbackFunctionToPromise(.webidl, "{s}", realm, callback, this_arg, args);
            \\}}
            \\
            \\/// WebIDL 3.12 "invoke a callback function" using ECMAScript PromiseResolve (0 extra ticks for same-realm %Promise%).
            \\pub fn invokePromiseResolve(
            \\    realm: engine.Context,
            \\    callback: *const engine.CallbackFunction,
            \\    this_arg: engine.CallbackThis,
            \\    args: Args,
            \\) engine.Error!engine.Owned {{
            \\    return engine.invokeCallbackFunctionToPromise(.promise_resolve, "{s}", realm, callback, this_arg, args);
            \\}}
            \\
        , .{ callback.name, callback.name });
    } else {
        try w.writeAll(
            \\/// WebIDL 3.12 "invoke a callback function" with typed arguments and return conversion.
            \\pub fn invoke(
            \\    realm: engine.Context,
            \\    callback: *const engine.CallbackFunction,
            \\    this_arg: engine.CallbackThis,
            \\    args: Args,
            \\    behavior: engine.ExceptionBehavior,
            \\    allocator: std.mem.Allocator,
            \\) engine.Error!engine.Returned(Return) {
            \\    return engine.invokeCallbackFunctionAs(Return, return_options, realm, callback, this_arg, args, behavior, allocator);
            \\}
            \\
            \\/// WebIDL 3.12 "construct a callback function" with typed arguments and return conversion.
            \\pub fn construct(
            \\    realm: engine.Context,
            \\    callback: *const engine.CallbackFunction,
            \\    args: Args,
            \\    allocator: std.mem.Allocator,
            \\) engine.Error!engine.Returned(Return) {
            \\    return engine.constructCallbackFunctionAs(Return, return_options, realm, callback, args, allocator);
            \\}
            \\
        );
    }

    try file_writer.finish(output_path);
}

/// `callback Name = Return (Type name, ...)`, as the IDL declares it.
fn writeIdlCallbackSignature(w: anytype, callback: types.Callback) !void {
    try w.print("callback {s} = ", .{callback.name});
    try writeIdlTypeText(w, callback.idlType);
    try w.writeAll(" (");
    for (callback.arguments, 0..) |arg, i| {
        if (i > 0) try w.writeAll(", ");
        if (arg.optional) try w.writeAll("optional ");
        try writeIdlTypeText(w, arg.idlType);
        if (arg.variadic) try w.writeAll("...");
        try w.print(" {s}", .{arg.name});
    }
    try w.writeAll(")");
}

/// An IDL type as its IDL text: `sequence<T>`, `record<K, V>`, `Promise<T>`,
/// `(A or B)`, and `?` for a nullable one.
fn writeIdlTypeText(w: anytype, idl_type: types.IDLType) !void {
    if (idl_type.unionTypes) |members| {
        try w.writeAll("(");
        for (members, 0..) |member, i| {
            if (i > 0) try w.writeAll(" or ");
            try writeIdlTypeText(w, member);
        }
        try w.writeAll(")");
    } else if (idl_type.sequence) |element| {
        try w.writeAll("sequence<");
        try writeIdlTypeText(w, element.*);
        try w.writeAll(">");
    } else if (idl_type.record) |record| {
        try w.writeAll("record<");
        try writeIdlTypeText(w, record.key.*);
        try w.writeAll(", ");
        try writeIdlTypeText(w, record.value.*);
        try w.writeAll(">");
    } else if (idl_type.generic) |generic| {
        try w.print("{s}<{s}>", .{ idl_type.type, generic });
    } else {
        try w.writeAll(idl_type.type);
    }
    if (idl_type.nullable) try w.writeAll("?");
}

/// Which generated type modules a namespace's signatures actually name
/// (avoiding unused imports, which Zig rejects).
const NamespaceImports = struct {
    typedefs: bool = false,
    dictionaries: bool = false,
    enums: bool = false,
    callbacks: bool = false,

    fn noteType(self: *NamespaceImports, webidl_type: types.IDLType, type_registry: ?*const ir_mod.TypeRegistry) void {
        if (webidl_type.unionTypes != null) return;
        const reg = type_registry orelse return;
        var type_str = webidl_type.type;
        if (std.mem.indexOf(u8, type_str, "::")) |colon_pos| {
            type_str = type_str[colon_pos + 2 ..];
        }
        // Primitives and string/any/object types are emitted directly by
        // writeTypeSimple without consulting type_registry.
        if (std.mem.eql(u8, type_str, "boolean") or
            std.mem.eql(u8, type_str, "byte") or
            std.mem.eql(u8, type_str, "octet") or
            std.mem.eql(u8, type_str, "short") or
            std.mem.eql(u8, type_str, "unsigned short") or
            std.mem.eql(u8, type_str, "long") or
            std.mem.eql(u8, type_str, "unsigned long") or
            std.mem.eql(u8, type_str, "long long") or
            std.mem.eql(u8, type_str, "unsigned long long") or
            std.mem.eql(u8, type_str, "float") or
            std.mem.eql(u8, type_str, "unrestricted float") or
            std.mem.eql(u8, type_str, "double") or
            std.mem.eql(u8, type_str, "unrestricted double") or
            std.mem.eql(u8, type_str, "DOMString") or
            std.mem.eql(u8, type_str, "USVString") or
            std.mem.eql(u8, type_str, "ByteString") or
            std.mem.eql(u8, type_str, "undefined") or
            std.mem.eql(u8, type_str, "void") or
            std.mem.eql(u8, type_str, "any") or
            std.mem.eql(u8, type_str, "object"))
        {
            return;
        }
        const kind = reg.lookup(type_str) orelse return;
        switch (kind) {
            .typedef => self.typedefs = true,
            .dictionary => self.dictionaries = true,
            .enum_type => self.enums = true,
            .callback => self.callbacks = true,
            else => {},
        }
    }

    fn collect(namespace: types.Namespace, type_registry: ?*const ir_mod.TypeRegistry, include_attributes: bool) NamespaceImports {
        var imports: NamespaceImports = .{};
        for (namespace.members) |member| {
            if (member.type == .operation) {
                if (member.operation) |op| {
                    for (op.arguments) |arg| imports.noteType(arg.idlType, type_registry);
                    imports.noteType(op.idlType, type_registry);
                }
            } else if (include_attributes and member.type == .attribute) {
                if (member.attribute) |attr| imports.noteType(attr.idlType, type_registry);
            }
        }
        return imports;
    }

    fn write(self: NamespaceImports, w: anytype) !void {
        if (self.typedefs) try w.writeAll("const typedefs = @import(\"typedefs\");\n");
        if (self.dictionaries) try w.writeAll("const dictionaries = @import(\"dictionaries\");\n");
        if (self.enums) try w.writeAll("const enums = @import(\"enums\");\n");
        if (self.callbacks) try w.writeAll("const callbacks = @import(\"callbacks\");\n");
    }
};

/// Generate a namespace Zig file
/// One namespace operation's delegate: overload `k` of `name` - `call_<name>`
/// for the first, `call_<name>__<k>` for a further one, which answers
/// error.NotImplemented until the impl declares it (as an interface's does).
fn writeNamespaceOperation(
    allocator: std.mem.Allocator,
    w: anytype,
    namespace_name: []const u8,
    name: []const u8,
    k: usize,
    op: types.Operation,
    type_registry: ?*const ir_mod.TypeRegistry,
) !void {
    const fn_name = if (k == 0)
        try std.fmt.allocPrint(allocator, "call_{s}", .{name})
    else
        try std.fmt.allocPrint(allocator, "call_{s}__{d}", .{ name, k });
    defer allocator.free(fn_name);

    if (isZigKeyword(fn_name)) {
        try w.print("    pub fn @\"{s}\"(ctx: runtime.Context", .{fn_name});
    } else {
        try w.print("    pub fn {s}(ctx: runtime.Context", .{fn_name});
    }
    for (op.arguments) |arg| {
        try w.print(", {s}: ", .{arg.name});
        try writeParamType(w, arg, type_registry);
    }
    try w.writeAll(") anyerror!");
    if (op.idlType.nullable) try w.writeAll("?");
    try writeTypeSimple(w, op.idlType, type_registry);
    try w.writeAll(" {\n");

    const indent = if (k == 0) "        " else "            ";
    // GH #216: with no impl function the operation is not exposed, and its
    // delegate refuses to compile (the namespace's `implemented`).
    if (k == 0) try w.print("        if (comptime !implemented.{s}) @compileError(\"{s}_impl declares no {s}: {s}.{s} is not implemented\");\n", .{ fn_name, namespace_name, fn_name, namespace_name, name });
    if (k != 0) try w.print("        if (comptime @hasDecl({s}_impl, \"{s}\")) {{\n", .{ namespace_name, fn_name });
    if (isZigKeyword(fn_name)) {
        try w.print("{s}return try {s}_impl.@\"{s}\"(ctx", .{ indent, namespace_name, fn_name });
    } else {
        try w.print("{s}return try {s}_impl.{s}(ctx", .{ indent, namespace_name, fn_name });
    }
    for (op.arguments) |arg| try w.print(", {s}", .{arg.name});
    try w.writeAll(");\n");
    if (k != 0) {
        // No discards: the parameters are used in the branch above.
        try w.writeAll("        } else {\n");
        try w.writeAll("            return error.NotImplemented;\n");
        try w.writeAll("        }\n");
    }
    try w.writeAll("    }\n\n");
}

/// Whether namespace `name`'s impl declares `function` as a whole-body
/// NotImplemented stub (GH #216, stubs.zig): not implemented.
fn namespaceStub(model: ?*const ir_mod.IR, name: []const u8, function: []const u8) !bool {
    const m = model orelse return false;
    const index = m.stubs orelse return false;
    return index.isStub(name, function);
}

/// A testing API's mark in a namespace's Meta (testing_specs.zig, GitHub
/// #601): `testing_only`, which the binding reads to install the namespace
/// only in a realm whose Browser enables the testing APIs. Nothing for any
/// other namespace.
pub fn writeNamespaceTesting(w: *std.Io.Writer, model: ?*const ir_mod.IR, name: []const u8) !void {
    const m = model orelse return;
    if (!m.testingOnly(name)) return;
    try w.writeAll("        /// A testing API (codegen testing_specs.zig): installed only in a\n");
    try w.writeAll("        /// realm whose Browser enables them (BrowserConfig.enable_test_utils).\n");
    try w.writeAll("        pub const testing_only = true;\n");
}

pub fn generateNamespace(
    allocator: std.mem.Allocator,
    namespace: types.Namespace,
    namespaces_path: []const u8,
    model: ?*const ir_mod.IR,
) !void {
    const type_registry: ?*const ir_mod.TypeRegistry = if (model) |m| &m.type_registry else null;
    const ns_imports = NamespaceImports.collect(namespace, type_registry, true);

    // Create namespaces directory
    const io = host.io();
    try host.cwd().createDirPath(io, namespaces_path);

    // Create namespace file
    const output_filename = try std.fmt.allocPrint(allocator, "{s}.zig", .{namespace.name});
    defer allocator.free(output_filename);

    const output_path = try std.fs.path.join(allocator, &.{ namespaces_path, output_filename });
    defer allocator.free(output_path);

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    // Write header
    try w.print("//! WebIDL namespace: {s}\n", .{namespace.name});
    try w.writeAll("//!\n");
    try w.writeAll("//! This file is AUTO-GENERATED. Do not edit manually.\n");
    try w.writeAll("\n");

    // Write imports
    // NOTE: v8 import removed - use runtime.JSValue instead of v8.JSValue
    try w.writeAll("const runtime = @import(\"runtime\");\n");
    try w.writeAll("const webidl = @import(\"webidl\");\n");
    try ns_imports.write(w);
    try w.print("const {s}_impl = @import(\"impls\").{s};\n\n", .{ namespace.name, namespace.name });

    // Generate namespace as a struct with only static methods
    try w.print("pub const {s} = struct {{\n", .{namespace.name});

    // Collect operations for overload detection
    var operations = std.ArrayList(types.Operation).empty;
    defer operations.deinit(allocator);

    for (namespace.members) |member| {
        if (member.type == .operation) {
            if (member.operation) |op| {
                try operations.append(allocator, op);
            }
        }
    }

    // Group operations by name to detect overloads
    const overload_sets = try overload.groupOperationsByName(allocator, operations.items);
    defer overload.freeOverloadSets(allocator, overload_sets);

    // Generate Meta struct for V8 bindings
    try w.print("    pub const Meta = struct {{\n", .{});
    try w.print("        pub const name = \"{s}\";\n", .{namespace.name});
    try w.writeAll("        pub const is_namespace = true;\n");
    // GitHub #601: a testing spec's namespace says so; the binding installs
    // it only where the realm's Browser enables testing APIs.
    try writeNamespaceTesting(w, model, namespace.name);
    // WebIDL exposed: a namespace and each of its partial members carry
    // their own exposure. The binding chooses using this realm's scope.
    try w.writeAll("        pub const extended_attributes = .{\n");
    for (namespace.extAttrs) |attr| {
        try w.print("            .{{ .name = \"{s}\"", .{attr.name});
        if (attr.rhs) |rhs| {
            try w.writeAll(", .value = ");
            try writer.writeExtendedAttributeValue(w, rhs);
        }
        try w.writeAll(" },\n");
    }
    try w.writeAll("        };\n");
    var exposed_attributes: std.ArrayList(types.Attribute) = .empty;
    defer exposed_attributes.deinit(allocator);
    for (namespace.members) |member| if (member.attribute) |attribute| try exposed_attributes.append(allocator, attribute);
    try writer.writeExposedMembers(w, exposed_attributes.items, operations.items, &.{});
    // Namespaces have no base type - use null so FlattenedState produces void
    try w.writeAll("        pub const BaseType = null;\n");
    try w.writeAll("        pub const MixinTypes = &.{};\n");
    try w.writeAll("        \n");
    try w.writeAll("        /// Method binding hints (JS name, Zig function name, WebIDL length),\n");
    try w.writeAll("        /// only those implemented (GH #216: webidl.exposure)\n");
    try w.writeAll("        pub const methods = webidl.exposure.operations(implemented, .{\n");
    // One entry per operation name: an overloaded operation is bound once,
    // as its first overload, which forwards to the one the arguments select.
    // Its length (WebIDL 3.7.6 "create an operation function"): the
    // shortest argument list in the effective overload set - the fewest
    // required arguments of any overload - as an interface's methods carry
    // it (writer.zig overloadArity).
    for (overload_sets) |set| {
        var length: usize = std.math.maxInt(usize);
        for (set.operations) |op| length = @min(length, writer.requiredArgumentCount(op));
        if (set.operations.len == 0) length = 0;
        try w.print("            .{{ \"{s}\", \"call_{s}\", {d} }},\n", .{ set.name, set.name, length });
    }
    try w.writeAll("        });\n");
    try w.writeAll("        \n");
    try w.writeAll("        pub const has_constructor = false;\n");
    try w.writeAll("        pub const properties = .{};\n");
    // The regular attributes (WebIDL 3.13.1: accessor properties of the
    // namespace object; a namespace's are readonly): JS name, getter, and
    // whether the impl implements it - the binding installs only those, so
    // an attribute nothing implements yet is no property, as before.
    var any_attribute = false;
    for (namespace.members) |member| {
        if (member.type == .attribute and member.attribute != null) any_attribute = true;
    }
    if (any_attribute) {
        try w.writeAll("        \n");
        try w.writeAll("        /// Attribute binding hints (JS name, getter, implemented by the impl)\n");
        try w.writeAll("        pub const attributes = .{\n");
        for (namespace.members) |member| {
            if (member.type != .attribute) continue;
            const attr = member.attribute orelse continue;
            // GH #216: a whole-body NotImplemented stub is not implemented.
            const getter = try std.fmt.allocPrint(allocator, "get_{s}", .{attr.name});
            defer allocator.free(getter);
            if (try namespaceStub(model, namespace.name, getter)) {
                try w.print("            .{{ \"{s}\", \"get_{s}\", false }}, // {s}_impl.get_{s} is a NotImplemented stub\n", .{ attr.name, attr.name, namespace.name, attr.name });
            } else {
                try w.print("            .{{ \"{s}\", \"get_{s}\", @hasDecl({s}_impl, \"get_{s}\") }},\n", .{ attr.name, attr.name, namespace.name, attr.name });
            }
        }
        try w.writeAll("        };\n");
    }
    try w.writeAll("    };\n\n");

    // GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): an
    // operation is exposed if and only if its impl function exists - an
    // overload set if its first overload's does (webidl.exposure.overloadSet).
    try w.writeAll("    /// GH #216 (src/webidl/AGENTS.md, \"Names are the binding map\"): whether\n");
    try w.writeAll("    /// each operation's impl function exists. An operation is exposed if and\n");
    try w.writeAll("    /// only if it does: Meta.methods keeps only these rows (webidl.exposure).\n");
    if (overload_sets.len == 0) {
        try w.writeAll("    pub const implemented = .{};\n\n");
    } else {
        try w.writeAll("    pub const implemented = .{\n");
        for (overload_sets) |set| {
            if (set.isOverloaded()) {
                try w.print("        .call_{s} = webidl.exposure.overloadSet(\"{s}\", \"{s}\", .{{ ", .{ set.name, namespace.name, set.name });
                for (0..set.operations.len) |k| {
                    const function = if (k == 0) try std.fmt.allocPrint(allocator, "call_{s}", .{set.name}) else try std.fmt.allocPrint(allocator, "call_{s}__{d}", .{ set.name, k });
                    defer allocator.free(function);
                    if (k != 0) try w.writeAll(", ");
                    // A stub overload is absent (GH #216, stubs.zig).
                    if (try namespaceStub(model, namespace.name, function)) try w.writeAll("false") else try w.print("@hasDecl({s}_impl, \"{s}\")", .{ namespace.name, function });
                }
                try w.writeAll(" }),\n");
            } else {
                const function = try std.fmt.allocPrint(allocator, "call_{s}", .{set.name});
                defer allocator.free(function);
                if (try namespaceStub(model, namespace.name, function)) {
                    try w.print("        .{s} = false, // {s}_impl.{s} is a NotImplemented stub\n", .{ function, namespace.name, function });
                } else {
                    try w.print("        .{s} = @hasDecl({s}_impl, \"{s}\"),\n", .{ function, namespace.name, function });
                }
            }
        }
        try w.writeAll("    };\n\n");
    }

    // Generate empty State for V8Interface compatibility
    try w.writeAll("    pub const State = struct {};\n\n");

    // The operations' restricted `double` and `float` arguments (WebIDL
    // 3.2.5, 3.2.7), the table an interface's operations carry: without it
    // `CSS.px(Infinity)` made a value Chrome and Safari refuse.
    try writer.writeRestrictedFloats(w, &.{}, operations.items, model);

    // Generate operations (methods). Overloads are named as an interface's
    // are (AGENTS.md, "Names are the binding map"): the first `call_<name>`,
    // a further one `call_<name>__<k>`, numbered in member order.
    for (overload_sets) |set| {
        for (set.operations, 0..) |op, k| {
            try writeNamespaceOperation(allocator, w, namespace.name, set.name, k, op, type_registry);
        }
    }

    // The overload sets, for the overload resolution algorithm - the same
    // table an interface carries (writer.writeOverloadDelegates).
    var any_overloaded = false;
    for (overload_sets) |set| {
        if (set.isOverloaded()) any_overloaded = true;
    }
    if (any_overloaded) {
        try w.writeAll("    /// WebIDL overload sets: every overload of each overloaded operation,\n");
        try w.writeAll("    /// in IDL order, for the overload resolution algorithm\n");
        try w.writeAll("    /// (webidl.overload_resolution). The binding is installed for the first\n");
        try w.writeAll("    /// overload and forwards to the one the arguments select.\n");
        try w.writeAll("    pub const overloads = .{\n");
        for (overload_sets) |set| {
            if (!set.isOverloaded()) continue;
            try w.print("        .{{ \"{s}\", &[_]webidl.overload_resolution.Overload{{\n", .{set.name});
            for (set.operations, 0..) |op, k| {
                if (k == 0) {
                    try w.print("            .{{ .function = \"call_{s}\", .args = &.{{", .{set.name});
                } else {
                    const function = try std.fmt.allocPrint(allocator, "call_{s}__{d}", .{ set.name, k });
                    defer allocator.free(function);
                    // GH #216: a stub overload is absent from resolution.
                    if (try namespaceStub(model, namespace.name, function)) {
                        try w.print("            .{{ .function = \"call_{s}__{d}\", .implemented = false, .args = &.{{", .{ set.name, k });
                    } else {
                        try w.print("            .{{ .function = \"call_{s}__{d}\", .implemented = @hasDecl({s}_impl, \"call_{s}__{d}\"), .args = &.{{", .{ set.name, k, namespace.name, set.name, k });
                    }
                }
                for (op.arguments, 0..) |arg, i| {
                    if (i > 0) try w.writeAll(",");
                    try w.writeAll(" ");
                    try writer.writeOverloadArg(w, arg, type_registry);
                }
                try w.writeAll(" } },\n");
            }
            try w.writeAll("        } },\n");
        }
        try w.writeAll("    };\n\n");
    }

    // Generate attributes: each readonly regular attribute's getter, which
    // runs the impl's getter steps with the current realm - answering
    // NotImplemented until the impl declares `get_<name>` (Meta.attributes
    // tells the binding which ones it does).
    for (namespace.members) |member| {
        if (member.type == .attribute) {
            if (member.attribute) |attr| {
                try w.print("    pub fn get_{s}(ctx: runtime.Context) anyerror!", .{attr.name});
                if (attr.idlType.nullable) try w.writeAll("?");
                try writeTypeSimple(w, attr.idlType, type_registry);
                try w.writeAll(" {\n");
                try w.print("        if (comptime @hasDecl({s}_impl, \"get_{s}\")) {{\n", .{ namespace.name, attr.name });
                try w.print("            return try {s}_impl.get_{s}(ctx);\n", .{ namespace.name, attr.name });
                // No discard: `ctx` is used in the branch above.
                try w.writeAll("        } else {\n");
                try w.writeAll("            return error.NotImplemented;\n");
                try w.writeAll("        }\n");
                try w.writeAll("    }\n\n");
            }
        }
    }

    try w.writeAll("};\n");

    try file_writer.finish(output_path);
}

/// Generate namespace implementation stub
pub fn generateNamespaceImpl(
    allocator: std.mem.Allocator,
    namespace: types.Namespace,
    impls_path: []const u8,
    model: ?*const ir_mod.IR,
) !void {
    const type_registry: ?*const ir_mod.TypeRegistry = if (model) |m| &m.type_registry else null;
    const ns_imports = NamespaceImports.collect(namespace, type_registry, false);

    // Create impls directory
    const io = host.io();
    try host.cwd().createDirPath(io, impls_path);

    // Create impl file (use same naming as interfaces: {name}.zig)
    const output_filename = try std.fmt.allocPrint(allocator, "{s}.zig", .{namespace.name});
    defer allocator.free(output_filename);

    const output_path = try std.fs.path.join(allocator, &.{ impls_path, output_filename });
    defer allocator.free(output_path);

    // Formatted in memory and written once (format.GeneratedFile).
    var file_writer: format.GeneratedFile = .init(allocator);
    defer file_writer.deinit();
    const w = file_writer.writer();

    // Write header
    try w.print("//! Implementation stub for WebIDL namespace: {s}\n", .{namespace.name});
    try w.writeAll("//!\n");
    try w.writeAll("//! This file is AUTO-GENERATED. Do not edit manually.\n");
    try w.writeAll("//! Implement the functions below to provide actual functionality.\n");
    try w.writeAll("\n");

    // Write imports (optional arguments are webidl.Opt)
    try w.writeAll("const runtime = @import(\"runtime\");\n");
    try w.writeAll("const webidl = @import(\"webidl\");\n");
    try ns_imports.write(w);
    try w.writeAll("\n");

    // Collect operations for overload detection
    var operations = std.ArrayList(types.Operation).empty;
    defer operations.deinit(allocator);

    for (namespace.members) |member| {
        if (member.type == .operation) {
            if (member.operation) |op| {
                try operations.append(allocator, op);
            }
        }
    }

    // Group operations by name to detect overloads
    const overload_sets = try overload.groupOperationsByName(allocator, operations.items);
    defer overload.freeOverloadSets(allocator, overload_sets);

    // Generate operation implementations: the first overload `call_<name>`,
    // a further one `call_<name>__<k>` (see writeNamespaceOperation).
    for (overload_sets) |set| {
        for (set.operations, 0..) |op, k| {
            const fn_name = if (k == 0)
                try std.fmt.allocPrint(allocator, "call_{s}", .{set.name})
            else
                try std.fmt.allocPrint(allocator, "call_{s}__{d}", .{ set.name, k });
            defer allocator.free(fn_name);

            if (isZigKeyword(fn_name)) {
                try w.print("pub fn @\"{s}\"(ctx: runtime.Context", .{fn_name});
            } else {
                try w.print("pub fn {s}(ctx: runtime.Context", .{fn_name});
            }
            for (op.arguments) |arg| {
                try w.print(", {s}: ", .{arg.name});
                try writeParamType(w, arg, type_registry);
            }
            try w.writeAll(") anyerror!");
            if (op.idlType.nullable) try w.writeAll("?");
            try writeTypeSimple(w, op.idlType, type_registry);
            try w.writeAll(" {\n");
            try w.writeAll("    _ = ctx;\n");
            for (op.arguments) |arg| try w.print("    _ = {s};\n", .{arg.name});
            try w.writeAll("    return error.NotImplemented;\n");
            try w.writeAll("}\n\n");
        }
    }

    try file_writer.finish(output_path);
}
