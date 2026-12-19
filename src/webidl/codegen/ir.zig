//! Intermediate Representation (IR) for WebIDL
//!
//! This module provides an IR that represents the complete WebIDL specification
//! after parsing all files and merging partial interfaces.

const std = @import("std");
const log = std.log.scoped(.ir);
const types = @import("types.zig");
const duplicates = @import("duplicates.zig");
const member_overrides = @import("member_overrides.zig");
const member_removals = @import("member_removals.zig");
const include_removals = @import("include_removals.zig");
const alias_removals = @import("alias_removals.zig");
const interface_object_removals = @import("interface_object_removals.zig");
const testing_specs = @import("testing_specs.zig");
const type_registry_mod = @import("type_registry.zig");

// Re-export TypeRegistry and TypeKind from type_registry module for backward compatibility
pub const TypeRegistry = type_registry_mod.TypeRegistry;
pub const TypeKind = type_registry_mod.TypeKind;
pub const TypeInfo = type_registry_mod.TypeInfo;
pub const UnionInfo = type_registry_mod.UnionInfo;
pub const UnionMember = type_registry_mod.UnionMember;
pub const TypeRegistryStats = type_registry_mod.TypeRegistryStats;

/// One definition, or partial definition, of a name as it was added.
pub const Definition = union(enum) {
    interface: types.Interface,
    dictionary: types.Dictionary,
    typedef: types.Typedef,
    enum_type: types.Enum,
    callback: types.Callback,
    namespace: types.Namespace,

    pub fn isPartial(self: Definition) bool {
        return switch (self) {
            .interface => |d| d.partial,
            .dictionary => |d| d.partial,
            .namespace => |d| d.partial,
            .typedef, .enum_type, .callback => false,
        };
    }
};

/// A definition of a name and where it came from.
pub const Occurrence = struct {
    definition: Definition,
    /// The source file's name (owned by the name's source_map list).
    file: []const u8,
    /// Its position among the definitions added from that file.
    position: u32,
    /// Its index in the name's source_map list.
    source_index: usize,

    /// The stable key: (file name, position in the file).
    fn lessThan(_: void, a: Occurrence, b: Occurrence) bool {
        return switch (std.mem.order(u8, a.file, b.file)) {
            .lt => true,
            .gt => false,
            .eq => a.position < b.position,
        };
    }
};

/// Complete IR for all parsed WebIDL specifications
///
/// Merging. The IR does not depend on the order definitions are added in
/// (WebIDL: "the order of appearance of an interface definition and any of
/// its partial interface definitions does not matter"). Every add records an
/// Occurrence, and the name's merged definition is rebuilt from all of its
/// occurrences, sorted by (file name, position in the file):
///
/// 1. Every partial definition - interface, interface mixin, dictionary,
///    namespace - merges into its definition.
/// 2. Members: the definition's, in declaration order, then each partial's,
///    in declaration order, partials in the sorted order. A partial
///    dictionary member replaces a same-named member (web-animations-2
///    restates web-animations' members with new types). Extended
///    attributes: the definition's, then a partial's where the definition
///    has none of that name - so a partial's [Exposed] never widens the
///    interface's. (An includer's mixin members: see processIncludes.)
/// 3. Two or more non-partial definitions of a name resolve by
///    duplicates.zig, or fail with error.DuplicateDefinition - never by
///    order.
/// 4. So overloads, numbered by the generator in member order, are numbered
///    the same whatever order files were read in.
pub const IR = struct {
    /// All interfaces (merged from partials)
    interfaces: std.StringHashMap(Interface),

    /// All dictionaries
    dictionaries: std.StringHashMap(types.Dictionary),

    /// All typedefs
    typedefs: std.StringHashMap(types.Typedef),

    /// All enums
    enums: std.StringHashMap(types.Enum),

    /// All callbacks
    callbacks: std.StringHashMap(types.Callback),

    /// All namespaces
    namespaces: std.StringHashMap(types.Namespace),

    /// Type registry for resolving type references
    type_registry: TypeRegistry,

    /// Source file mapping (which spec defines/extends each name). The map
    /// owns the name keys every other map shares.
    source_map: std.StringHashMap(std.ArrayList([]const u8)),

    /// Every definition and partial definition of each name, as added.
    occurrences: std.StringHashMap(std.ArrayList(Occurrence)),

    /// How many definitions each source file has added (owns its keys).
    file_positions: std.StringHashMap(u32),

    /// Names whose duplicate definitions no rule resolves with the
    /// occurrences seen so far (the definer's file may come later); finish()
    /// resolves them or fails.
    unresolved: std.StringHashMap(void),

    /// Merged dictionary and namespace members and extended attributes.
    /// Rebuilt on every add; freed with the IR.
    merged: std.heap.ArenaAllocator,

    /// The source keys of supplementary files (markSupplementary); owns its
    /// keys.
    supplementary: std.StringHashMap(void),

    /// Which include_removals.zig entries an includes statement matched
    /// (processIncludes); checkIncludeRemovals fails on one that none did.
    include_removals_matched: [include_removals.table.len]bool = @splat(false),

    /// The members a supplementary file replaces (member_overrides.zig) and
    /// the members left out (member_removals.zig): the live tables, unless a
    /// run's CodegenConfig gives others - a test's fixtures keep tables of
    /// their own, since a snapshot update empties the live ones (lane
    /// webref1, ruling webref1-2). Set before the first add.
    overrides: []const member_overrides.Override = &member_overrides.table,
    removals: []const member_removals.Removal = &member_removals.table,
    /// Which impl functions are whole-body NotImplemented stubs (GH #216,
    /// stubs.zig): not implemented, so not exposed. Null: none are (a model
    /// built without the impls, as most tests build one).
    stubs: ?*@import("stubs.zig").Index = null,
    /// The files whose definitions are testing APIs (testing_specs.zig,
    /// GitHub #601): the live table, unless a test gives its own.
    testing_files: []const testing_specs.Entry = &testing_specs.table,

    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator) !IR {
        var type_registry = TypeRegistry.init(allocator);
        // Register all WebIDL primitive types
        try type_registry.registerPrimitives();

        return .{
            .interfaces = std.StringHashMap(Interface).init(allocator),
            .dictionaries = std.StringHashMap(types.Dictionary).init(allocator),
            .typedefs = std.StringHashMap(types.Typedef).init(allocator),
            .enums = std.StringHashMap(types.Enum).init(allocator),
            .callbacks = std.StringHashMap(types.Callback).init(allocator),
            .namespaces = std.StringHashMap(types.Namespace).init(allocator),
            .type_registry = type_registry,
            .source_map = std.StringHashMap(std.ArrayList([]const u8)).init(allocator),
            .occurrences = std.StringHashMap(std.ArrayList(Occurrence)).init(allocator),
            .file_positions = std.StringHashMap(u32).init(allocator),
            .unresolved = std.StringHashMap(void).init(allocator),
            .merged = std.heap.ArenaAllocator.init(allocator),
            .supplementary = std.StringHashMap(void).init(allocator),
            .allocator = allocator,
        };
    }

    pub fn deinit(self: *IR) void {
        // Free interfaces (keys are owned by source_map, so don't free them)
        var iface_iter = self.interfaces.iterator();
        while (iface_iter.next()) |entry| {
            var iface = entry.value_ptr;
            iface.deinit(self.allocator);
        }
        self.interfaces.deinit();

        // Keys are owned by source_map, so don't free them
        self.dictionaries.deinit();
        self.typedefs.deinit();
        self.enums.deinit();
        self.callbacks.deinit();
        self.namespaces.deinit();

        var occurrence_iter = self.occurrences.valueIterator();
        while (occurrence_iter.next()) |list| list.deinit(self.allocator);
        self.occurrences.deinit();

        var position_iter = self.file_positions.keyIterator();
        while (position_iter.next()) |key| self.allocator.free(key.*);
        self.file_positions.deinit();
        self.unresolved.deinit();

        var supplementary_iter = self.supplementary.keyIterator();
        while (supplementary_iter.next()) |key| self.allocator.free(key.*);
        self.supplementary.deinit();

        self.merged.deinit();

        // Free type registry
        self.type_registry.deinit();

        // Free source map
        var source_iter = self.source_map.iterator();
        while (source_iter.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            for (entry.value_ptr.items) |source| {
                self.allocator.free(source);
            }
            entry.value_ptr.deinit(self.allocator);
        }
        self.source_map.deinit();
    }

    /// Add an interface (or interface mixin, or callback interface), partial or not.
    pub fn addInterface(self: *IR, iface: types.Interface, source_file: []const u8) !void {
        return self.add(iface.name, .{ .interface = iface }, source_file);
    }

    /// Add a dictionary, partial or not.
    pub fn addDictionary(self: *IR, dict: types.Dictionary, source_file: []const u8) !void {
        return self.add(dict.name, .{ .dictionary = dict }, source_file);
    }

    pub fn addTypedef(self: *IR, typedef: types.Typedef, source_file: []const u8) !void {
        return self.add(typedef.name, .{ .typedef = typedef }, source_file);
    }

    pub fn addEnum(self: *IR, enum_type: types.Enum, source_file: []const u8) !void {
        return self.add(enum_type.name, .{ .enum_type = enum_type }, source_file);
    }

    pub fn addCallback(self: *IR, callback: types.Callback, source_file: []const u8) !void {
        return self.add(callback.name, .{ .callback = callback }, source_file);
    }

    /// Add a namespace, partial or not.
    pub fn addNamespace(self: *IR, namespace: types.Namespace, source_file: []const u8) !void {
        return self.add(namespace.name, .{ .namespace = namespace }, source_file);
    }

    /// Record one definition of `name` and rebuild the name's merged definition.
    fn add(self: *IR, name: []const u8, definition: Definition, source_file: []const u8) !void {
        // Get or create source_map entry first (this owns the name key)
        const source_gop = try self.source_map.getOrPut(name);
        if (!source_gop.found_existing) {
            source_gop.key_ptr.* = try self.allocator.dupe(u8, name);
            source_gop.value_ptr.* = std.ArrayList([]const u8).empty;
        }
        const key = source_gop.key_ptr.*;

        // Track source file - once appended, the list owns it
        const source_copy = try self.allocator.dupe(u8, source_file);
        const source_index = source_gop.value_ptr.items.len;
        source_gop.value_ptr.append(self.allocator, source_copy) catch |err| {
            self.allocator.free(source_copy);
            return err;
        };

        const position_gop = try self.file_positions.getOrPut(source_file);
        if (!position_gop.found_existing) {
            position_gop.key_ptr.* = try self.allocator.dupe(u8, source_file);
            position_gop.value_ptr.* = 0;
        }
        const position = position_gop.value_ptr.*;
        position_gop.value_ptr.* += 1;

        const occurrence_gop = try self.occurrences.getOrPut(key);
        if (!occurrence_gop.found_existing) occurrence_gop.value_ptr.* = .empty;
        try occurrence_gop.value_ptr.append(self.allocator, .{
            .definition = definition,
            .file = source_copy,
            .position = position,
            .source_index = source_index,
        });

        try self.rebuild(key, false);
    }

    /// After the last add: resolve every duplicate definition, or fail with
    /// error.DuplicateDefinition and a message for each one no rule covers.
    pub fn finish(self: *IR) !void {
        var keys = std.ArrayList([]const u8).empty;
        defer keys.deinit(self.allocator);
        var iter = self.unresolved.keyIterator();
        while (iter.next()) |key| try keys.append(self.allocator, key.*);
        std.mem.sort([]const u8, keys.items, {}, struct {
            fn lessThan(_: void, a: []const u8, b: []const u8) bool {
                return std.mem.lessThan(u8, a, b);
            }
        }.lessThan);

        var failed = false;
        for (keys.items) |key| {
            self.rebuild(key, true) catch |err| switch (err) {
                error.DuplicateDefinition => failed = true,
                else => return err,
            };
        }
        if (failed) return error.DuplicateDefinition;
        // member_removals.zig: an entry whose member the IDL no longer
        // declares is stale - the snapshot update that dropped the member
        // drops the entry too.
        for (self.removals) |entry| {
            // Sources without the interface (a test's own IDL) say nothing.
            if (!self.occurrences.contains(entry.interface)) continue;
            if (self.declares(entry.interface, entry.member)) continue;
            // Printed, not logged: the caller reports the error.
            std.debug.print("  error: member_removals.zig lists {s}.{s}, which the IDL no longer declares: delete the entry\n", .{ entry.interface, entry.member });
            return error.StaleMemberRemoval;
        }
        // A setlike declaration stays a declaration: its members are the
        // binding's, never operations (setlike.zig).
    }

    /// Whether `name` is a testing API (testing_specs.zig, GitHub #601):
    /// its definition - not a partial of it - comes from a listed file.
    pub fn testingOnly(self: *const IR, name: []const u8) bool {
        const list = self.occurrences.get(name) orelse return false;
        for (list.items) |occurrence| {
            if (occurrence.definition.isPartial()) continue;
            if (testing_specs.find(self.testing_files, occurrence.file) != null) return true;
        }
        return false;
    }

    /// Codegen supports a testing spec's namespaces only (testing_specs.zig):
    /// error.TestingSpecDefinition, with a line for each, on any other
    /// definition a listed file makes, and on a partial namespace it makes of
    /// a namespace no listed file defines.
    pub fn checkTestingSpecs(self: *const IR) !void {
        var failed = false;
        var iter = self.occurrences.iterator();
        while (iter.next()) |entry| {
            const name = entry.key_ptr.*;
            for (entry.value_ptr.items) |occurrence| {
                if (testing_specs.find(self.testing_files, occurrence.file) == null) continue;
                switch (occurrence.definition) {
                    // The binding installs a namespace per realm, where the
                    // realm's Browser decides (namespace.zig
                    // namespaceIsExposed): supported - unless it is a
                    // partial of a shipping namespace, whose members would
                    // ship with it.
                    .namespace => |ns| if (ns.partial and !self.testingOnly(name)) {
                        // Printed, not logged: the caller reports the error.
                        std.debug.print("  error: {s}, a testing spec (testing_specs.zig), extends namespace {s}, which ships: its members would be exposed in every realm\n", .{ occurrence.file, name });
                        failed = true;
                    },
                    else => {
                        std.debug.print("  error: {s}, a testing spec (testing_specs.zig), defines {s}, which is not a namespace: only a namespace is installed where the realm's Browser enables testing APIs\n", .{ occurrence.file, name });
                        failed = true;
                    },
                }
            }
        }
        if (failed) return error.TestingSpecDefinition;
    }

    /// `file` (a source key) comes from a supplementary source - Crane's own
    /// IDL, not webref's (pipeline: every source after the first).
    pub fn markSupplementary(self: *IR, file: []const u8) !void {
        if (self.supplementary.contains(file)) return;
        try self.supplementary.put(try self.allocator.dupe(u8, file), {});
    }

    /// Merge interface `name`'s partial from `file` into `merged`. An
    /// attribute, or a named operation, `merged` already has:
    /// - listed in member_overrides.zig: the declaration from the file the
    ///   entry names takes the member's place, whichever came first - an
    ///   operation is replaced, not given an overload;
    /// - otherwise, when either declaration comes from a supplementary file:
    ///   error.DuplicateMember - Crane's own IDL may not restate a member
    ///   silently;
    /// - otherwise (two webref files, e.g. cssom-view's MouseEvent.screenX
    ///   over uievents'): appended - the writers keep the first attribute, and
    ///   an operation becomes an overload - as they always have.
    fn mergeInterfacePartial(self: *IR, merged: *Interface, partial: types.Interface, name: []const u8, file: []const u8, from_supplementary: *std.StringHashMap(void)) !void {
        const incoming_supplementary = self.supplementary.contains(file);
        var rest = std.ArrayList(types.Member).empty;
        defer rest.deinit(self.allocator);
        // How many overloads of each overridden operation this partial has
        // declared so far: its k-th replaces the merged k-th.
        var ordinals = std.StringHashMap(usize).init(self.allocator);
        defer ordinals.deinit();
        for (partial.members) |member| {
            const member_name = replaceableName(member) orelse {
                try rest.append(self.allocator, member);
                continue;
            };
            _ = memberIndex(merged.members.items, member) orelse {
                if (incoming_supplementary) try from_supplementary.put(member_name, {});
                try rest.append(self.allocator, member);
                continue;
            };
            if (member_overrides.find(self.overrides, name, member_name)) |override| {
                if (!std.mem.eql(u8, override.file, file)) {
                    // The replaced declaration, after the replacing one: the
                    // replacing one moves to its place (the next of its
                    // overloads still in `merged`: each earlier one moved
                    // already), and it is dropped - the members keep the
                    // order they have without the override.
                    if (nthMemberIndex(merged.members.items, member, 0)) |at| {
                        try rest.append(self.allocator, merged.members.orderedRemove(at));
                    }
                    continue;
                }
                // The replacing declaration wins, in the replaced one's place:
                // an operation's k-th overload in the k-th's (CSSOM View's
                // scroll(options) and scroll(x, y); lane codegen1), one with
                // no k-th counterpart after the merged ones.
                const ordinal = ordinals.get(member_name) orelse 0;
                try ordinals.put(member_name, ordinal + 1);
                if (nthMemberIndex(merged.members.items, member, ordinal)) |at| {
                    merged.members.items[at] = member;
                } else {
                    try rest.append(self.allocator, member);
                }
                continue;
            }
            if (incoming_supplementary or from_supplementary.contains(member_name)) {
                // Printed, not logged: the caller reports the error (a
                // logged error fails a test that expects it).
                std.debug.print("  error: {s}.{s} is declared twice (again in {s}); a supplementary file that replaces a member names it in member_overrides.zig\n", .{ name, member_name, file });
                return error.DuplicateMember;
            }
            try rest.append(self.allocator, member);
        }
        var trimmed = partial;
        // A partial's [Exposed], [SecureContext] and [IsolatedContext] are its
        // members', not the interface's (WebIDL 3.3.13: on a partial
        // interface it "indicates that ... the members declared on it" are
        // exposed only in a secure context). Merged into the interface, it
        // made Window and Navigator [SecureContext] themselves.
        const arena = self.merged.allocator();
        trimmed.members = try withMemberScopedExtAttrs(arena, rest.items, partial.extAttrs);
        trimmed.extAttrs = try withoutMemberScopedExtAttrs(arena, partial.extAttrs);
        try merged.mergePartial(self.allocator, trimmed);
    }

    /// Removed members: the attributes and named operations
    /// member_removals.zig lists for interface `name`, taken out of `merged`
    /// once every partial is in (every overload of an operation). `finish`
    /// fails on an entry the IDL no longer declares.
    fn removeListedMembers(self: *const IR, merged: *Interface, name: []const u8) void {
        for (self.removals) |entry| {
            if (!std.mem.eql(u8, entry.interface, name)) continue;
            var i: usize = 0;
            while (i < merged.members.items.len) {
                const member_name = replaceableName(merged.members.items[i]) orelse {
                    i += 1;
                    continue;
                };
                if (std.mem.eql(u8, member_name, entry.member)) {
                    _ = merged.members.orderedRemove(i);
                    continue;
                }
                i += 1;
            }
        }
    }

    /// Whether some definition or partial of interface `interface` declares
    /// the attribute or named operation `member`.
    fn declares(self: *const IR, interface: []const u8, member: []const u8) bool {
        const list = self.occurrences.get(interface) orelse return false;
        for (list.items) |occurrence| {
            if (occurrence.definition != .interface) continue;
            for (occurrence.definition.interface.members) |candidate| {
                const candidate_name = replaceableName(candidate) orelse continue;
                if (std.mem.eql(u8, candidate_name, member)) return true;
            }
        }
        return false;
    }

    /// The name member_overrides.zig and the duplicate rule know `member`
    /// by: an attribute's, or a named operation's; null for every other
    /// member (constants, constructors, special operations, iterables).
    fn replaceableName(member: types.Member) ?[]const u8 {
        return switch (member.type) {
            .attribute => if (member.attribute) |a| a.name else null,
            .operation => if (member.operation) |o| o.name else null,
            else => null,
        };
    }

    /// The index of the `ordinal`-th member of `members` that `member`
    /// restates (`memberIndex`'s kind of match): an attribute's only one, or
    /// an operation's `ordinal`-th overload.
    fn nthMemberIndex(members: []const types.Member, member: types.Member, ordinal: usize) ?usize {
        const wanted = replaceableName(member) orelse return null;
        var seen: usize = 0;
        for (members, 0..) |candidate, i| {
            if (candidate.type != member.type) continue;
            const candidate_name = replaceableName(candidate) orelse continue;
            if (!std.mem.eql(u8, candidate_name, wanted)) continue;
            if (member.type == .operation and candidate.operation.?.static != member.operation.?.static) continue;
            if (seen == ordinal) return i;
            seen += 1;
        }
        return null;
    }

    /// The index of the member of `members` that `member` restates: an
    /// attribute of its name, or the first operation of its name with the
    /// same staticness.
    fn memberIndex(members: []const types.Member, member: types.Member) ?usize {
        const wanted = replaceableName(member) orelse return null;
        for (members, 0..) |candidate, i| {
            if (candidate.type != member.type) continue;
            const candidate_name = replaceableName(candidate) orelse continue;
            if (!std.mem.eql(u8, candidate_name, wanted)) continue;
            if (member.type == .operation and candidate.operation.?.static != member.operation.?.static) continue;
            return i;
        }
        return null;
    }

    /// Rebuild `key`'s merged definition from all of its occurrences (see
    /// "Merging" above).
    ///
    /// Until `strict` (finish()), a duplicate no rule resolves yet is
    /// provisionally its first definition and is remembered in `unresolved`.
    fn rebuild(self: *IR, key: []const u8, strict: bool) !void {
        const list = self.occurrences.getPtr(key).?;
        std.mem.sort(Occurrence, list.items, {}, Occurrence.lessThan);
        const occurrences = list.items;

        // The definition: the one non-partial occurrence, or the one
        // duplicates.zig names.
        var base: ?usize = null;
        var base_count: usize = 0;
        for (occurrences, 0..) |occurrence, i| {
            if (occurrence.definition.isPartial()) continue;
            base_count += 1;
            if (base == null) base = i;
        }
        if (base_count > 1) {
            var candidates = std.ArrayList(duplicates.Candidate).empty;
            defer candidates.deinit(self.allocator);
            var indexes = std.ArrayList(usize).empty;
            defer indexes.deinit(self.allocator);
            for (occurrences, 0..) |occurrence, i| {
                if (occurrence.definition.isPartial()) continue;
                try candidates.append(self.allocator, .{ .file = occurrence.file, .position = occurrence.position });
                try indexes.append(self.allocator, i);
            }
            if (duplicates.resolve(key, candidates.items, strict)) |chosen| {
                base = indexes.items[chosen];
                _ = self.unresolved.remove(key);
            } else |err| {
                if (strict) return err;
                return self.defer_(key);
            }
        } else {
            _ = self.unresolved.remove(key);
        }

        // What it is: the definition's kind, or with no definition yet, the
        // first partial's. Partials of another kind do not belong to it.
        const kind = std.meta.activeTag(occurrences[base orelse 0].definition);
        for (occurrences) |occurrence| {
            if (occurrence.definition.isPartial() and std.meta.activeTag(occurrence.definition) != kind) {
                if (!strict) return self.defer_(key);
                log.err("partial {s} {s} ({s}) is not a {s}", .{ @tagName(std.meta.activeTag(occurrence.definition)), key, occurrence.file, @tagName(kind) });
                return error.PartialOfAnotherKind;
            }
        }

        self.removeMerged(key);
        const arena = self.merged.allocator();

        switch (kind) {
            .interface => {
                const first = base orelse 0;
                var merged = try Interface.fromTypes(self.allocator, occurrences[first].definition.interface, key, occurrences[first].source_index);
                errdefer merged.deinit(self.allocator);
                // The attributes and operations a supplementary file
                // declared, so far.
                var from_supplementary = std.StringHashMap(void).init(self.allocator);
                defer from_supplementary.deinit();
                if (self.supplementary.contains(occurrences[first].file)) {
                    for (merged.members.items) |member| {
                        if (replaceableName(member)) |member_name| try from_supplementary.put(member_name, {});
                    }
                }
                for (occurrences, 0..) |occurrence, i| {
                    if (i == first or !occurrence.definition.isPartial()) continue;
                    try self.mergeInterfacePartial(&merged, occurrence.definition.interface, key, occurrence.file, &from_supplementary);
                }
                self.removeListedMembers(&merged, key);
                const def = occurrences[first].definition.interface;
                const type_kind: TypeKind = if (def.callback) .callback_interface else if (def.mixin) .mixin else .interface;
                try self.interfaces.put(key, merged);
                try self.type_registry.register(key, type_kind);
            },
            .dictionary => {
                const first = base orelse 0;
                var merged = occurrences[first].definition.dictionary;
                var members = std.ArrayList(types.DictionaryMember).empty;
                try members.appendSlice(arena, merged.members);
                var ext_attrs = std.ArrayList(types.ExtendedAttribute).empty;
                try ext_attrs.appendSlice(arena, merged.extAttrs);
                for (occurrences, 0..) |occurrence, i| {
                    if (i == first or !occurrence.definition.isPartial()) continue;
                    const partial = occurrence.definition.dictionary;
                    // A partial member replaces a same-named member.
                    var kept: usize = 0;
                    for (members.items) |member| {
                        if (dictionaryMemberNamed(partial.members, member.name)) continue;
                        members.items[kept] = member;
                        kept += 1;
                    }
                    members.shrinkRetainingCapacity(kept);
                    try members.appendSlice(arena, partial.members);
                    try appendMissingExtAttrs(arena, &ext_attrs, partial.extAttrs);
                }
                merged.members = members.items;
                merged.extAttrs = ext_attrs.items;
                merged.partial = base == null;
                try self.dictionaries.put(key, merged);
                try self.type_registry.register(key, .dictionary);
            },
            .namespace => {
                const first = base orelse 0;
                var merged = occurrences[first].definition.namespace;
                var members = std.ArrayList(types.Member).empty;
                try members.appendSlice(arena, merged.members);
                var ext_attrs = std.ArrayList(types.ExtendedAttribute).empty;
                try ext_attrs.appendSlice(arena, merged.extAttrs);
                for (occurrences, 0..) |occurrence, i| {
                    if (i == first or !occurrence.definition.isPartial()) continue;
                    const partial = occurrence.definition.namespace;
                    for (try withMemberScopedExtAttrs(arena, partial.members, partial.extAttrs)) |member| {
                        // A member a supplementary file replaces
                        // (member_overrides.zig) takes the replaced one's
                        // place, as an interface's does
                        // (`mergeInterfacePartial`): console.table, whose
                        // `properties` Crane keeps `any` (ruling seq1-2).
                        if (replaceableName(member)) |member_name| {
                            if (member_overrides.find(self.overrides, key, member_name)) |override| {
                                if (std.mem.eql(u8, override.file, occurrence.file)) {
                                    if (nthMemberIndex(members.items, member, 0)) |at| {
                                        members.items[at] = member;
                                        continue;
                                    }
                                }
                            }
                        }
                        try members.append(arena, member);
                    }
                    try appendMissingExtAttrs(arena, &ext_attrs, try withoutMemberScopedExtAttrs(arena, partial.extAttrs));
                }
                merged.members = members.items;
                merged.extAttrs = ext_attrs.items;
                merged.partial = base == null;
                try self.namespaces.put(key, merged);
                try self.type_registry.register(key, .namespace);
            },
            .typedef => {
                try self.typedefs.put(key, occurrences[base.?].definition.typedef);
                try self.type_registry.register(key, .typedef);
                // The type the typedef names. The overload tables read it
                // (writer.writeOverloadKinds): WebIDL's overload resolution
                // picks by type, and a typedef is only a name for one -
                // without it every typedef'd argument was `.other`, which
                // step 12 never matches (CanvasImageSource, GLenum,
                // ImageDataArray). An operation returning a typedef'd
                // sequence returns a JSValue, as a direct sequence does
                // (writer.zig, `aliases_array`).
                const aliased = occurrences[base.?].definition.typedef.idlType;
                if (self.type_registry.types.getPtr(key)) |info| {
                    info.underlying_type = aliased;
                    info.aliases_array = std.mem.eql(u8, aliased.type, "sequence") or std.mem.eql(u8, aliased.type, "FrozenArray") or std.mem.eql(u8, aliased.type, "ObservableArray");
                }
            },
            .enum_type => {
                try self.enums.put(key, occurrences[base.?].definition.enum_type);
                try self.type_registry.register(key, .enum_type);
            },
            .callback => {
                try self.callbacks.put(key, occurrences[base.?].definition.callback);
                try self.type_registry.register(key, .callback);
            },
        }
    }

    /// Leave `key` without a merged definition until a later add or
    /// finish() can resolve it.
    fn defer_(self: *IR, key: []const u8) !void {
        self.removeMerged(key);
        try self.unresolved.put(key, {});
    }

    /// Forget `key`'s merged definition, whatever kind it was.
    fn removeMerged(self: *IR, key: []const u8) void {
        if (self.interfaces.fetchRemove(key)) |entry| {
            var iface = entry.value;
            iface.deinit(self.allocator);
        }
        _ = self.dictionaries.remove(key);
        _ = self.typedefs.remove(key);
        _ = self.enums.remove(key);
        _ = self.callbacks.remove(key);
        _ = self.namespaces.remove(key);
    }

    /// Process includes statements to merge mixin members into target
    /// interfaces, in the order given (the pipeline orders them by file name,
    /// then position in the file). Call it after every definition is added:
    /// a later add rebuilds the name without its mixins.
    pub fn processIncludes(self: *IR, includes_list: []const types.Includes) !void {
        for (includes_list) |inc| {
            // An includes statement all three browsers decline
            // (include_removals.zig, golden rule 2): the interface takes none
            // of the mixin's members.
            if (include_removals.indexOf(&include_removals.table, inc.target, inc.mixin)) |i| {
                self.include_removals_matched[i] = true;
                continue;
            }
            // Find the target interface
            const target_iface = self.interfaces.getPtr(inc.target);
            if (target_iface == null) {
                log.warn("  ⚠️  Warning: Interface '{s}' not found for includes statement", .{inc.target});
                continue;
            }

            // Find the mixin interface
            const mixin_iface = self.interfaces.get(inc.mixin);
            if (mixin_iface == null) {
                log.warn("  ⚠️  Warning: Mixin '{s}' not found for includes statement", .{inc.mixin});
                continue;
            }

            // Track which mixin was included
            const mixin_name = try self.allocator.dupe(u8, inc.mixin);
            try target_iface.?.mixins.append(self.allocator, mixin_name);

            // The mixin's members become the interface's own (WebIDL
            // `includes`), each remembering the mixin it was inherited from -
            // and carrying the mixin's [SecureContext]: on an interface mixin
            // it scopes the members it declares (WebIDL 3.3.13), so
            // NavigatorLocks' `locks` is a secure-context member of Navigator.
            const scoped = try withMemberScopedExtAttrs(self.merged.allocator(), mixin_iface.?.members.items, mixin_iface.?.extAttrs.items);
            for (scoped) |member| {
                var inherited = member;
                if (inherited.attribute) |*attr| attr.mixin = mixin_name;
                if (inherited.operation) |*op| op.mixin = mixin_name;
                try target_iface.?.members.append(self.allocator, inherited);
            }
        }
    }

    /// After the last processIncludes of a whole source set: an
    /// include_removals.zig entry no includes statement matched is stale -
    /// the snapshot update that dropped the statement drops the entry too.
    /// Sources without the entry's interface or mixin (a test's own IDL)
    /// say nothing.
    pub fn checkIncludeRemovals(self: *const IR) !void {
        const Defined = struct {
            fn f(ir: *const IR, name: []const u8) bool {
                return ir.occurrences.contains(name);
            }
        };
        if (include_removals.firstStale(&include_removals.table, &self.include_removals_matched, self, Defined.f)) |entry| {
            // Printed, not logged: the caller reports the error.
            std.debug.print("  error: include_removals.zig lists {s} includes {s}, which no includes statement says: delete the entry\n", .{ entry.target, entry.mixin });
            return error.StaleIncludeRemoval;
        }
    }

    /// After finish(): leave each alias_removals.zig name out of its
    /// interface's [LegacyWindowAlias] (golden rule 2). A list left with one
    /// name becomes that name, the same extended attribute in WebIDL's
    /// identifier form; a list left with none goes. An entry whose interface
    /// the sources define without that alias is stale - the snapshot update
    /// that dropped the alias drops the entry too; sources without the
    /// interface (a test's own IDL) say nothing.
    pub fn removeWindowAliases(self: *IR, entries: []const alias_removals.Removal) !void {
        const arena = self.merged.allocator();
        for (entries) |entry| {
            const iface = self.interfaces.getPtr(entry.interface) orelse continue;
            var removed = false;
            for (iface.extAttrs.items, 0..) |*attr, i| {
                if (!std.mem.eql(u8, attr.name, "LegacyWindowAlias")) continue;
                const rhs = attr.rhs orelse continue;
                switch (rhs) {
                    .identifier => |name| if (std.mem.eql(u8, name, entry.alias)) {
                        _ = iface.extAttrs.orderedRemove(i);
                        removed = true;
                    },
                    .identifierList => |names| {
                        var kept = std.ArrayList([]const u8).empty;
                        for (names) |name| {
                            if (std.mem.eql(u8, name, entry.alias)) {
                                removed = true;
                                continue;
                            }
                            try kept.append(arena, name);
                        }
                        if (!removed) continue;
                        switch (kept.items.len) {
                            0 => _ = iface.extAttrs.orderedRemove(i),
                            1 => attr.rhs = .{ .identifier = kept.items[0] },
                            else => attr.rhs = .{ .identifierList = kept.items },
                        }
                    },
                    else => {},
                }
                break;
            }
            if (!removed) {
                // Printed, not logged: the caller reports the error.
                std.debug.print("  error: alias_removals.zig lists {s} on {s}, whose [LegacyWindowAlias] does not name it: delete the entry\n", .{ entry.alias, entry.interface });
                return error.StaleAliasRemoval;
            }
        }
    }

    /// After finish(): each interface_object_removals.zig entry must fit
    /// the interface it names - every global it lists covered by the
    /// interface's [Exposed], and the interface not [LegacyNoInterfaceObject]
    /// already - or it is stale: the snapshot update that changed the
    /// interface changes the entry too. Sources without the interface (a
    /// test's own IDL) say nothing.
    pub fn checkInterfaceObjectRemovals(self: *const IR, entries: []const interface_object_removals.Removal) !void {
        for (entries) |entry| {
            const iface = self.interfaces.get(entry.interface) orelse continue;
            var exposed: []const []const u8 = &.{};
            var single: [1][]const u8 = undefined;
            var no_interface_object = false;
            for (iface.extAttrs.items) |attr| {
                if (std.mem.eql(u8, attr.name, "LegacyNoInterfaceObject")) no_interface_object = true;
                if (!std.mem.eql(u8, attr.name, "Exposed")) continue;
                const rhs = attr.rhs orelse continue;
                switch (rhs) {
                    .identifier => |name| {
                        single[0] = name;
                        exposed = &single;
                    },
                    .identifierList => |names| exposed = names,
                    else => {},
                }
            }
            if (interface_object_removals.problem(entry, exposed, no_interface_object)) |why| {
                // Printed, not logged: the caller reports the error.
                std.debug.print("  error: interface_object_removals.zig lists {s}, but {s}: fix or delete the entry\n", .{ entry.interface, why });
                return error.StaleInterfaceObjectRemoval;
            }
        }
    }

    /// Resolve all members for an interface including inherited members
    /// Returns a newly allocated slice that caller must free
    pub fn resolveAllMembers(self: *IR, interface_name: []const u8) ![]types.Member {
        var all_members = std.ArrayList(types.Member).empty;
        errdefer all_members.deinit(self.allocator);

        try self.collectMembersRecursive(interface_name, &all_members);

        return try all_members.toOwnedSlice(self.allocator);
    }

    /// Recursively collect members from inheritance chain (parent first, then child)
    fn collectMembersRecursive(self: *IR, interface_name: []const u8, members_list: *std.ArrayList(types.Member)) error{OutOfMemory}!void {
        const iface = self.interfaces.get(interface_name) orelse return;

        // First, collect parent members (if any)
        if (iface.inheritance) |parent_name| {
            try self.collectMembersRecursive(parent_name, members_list);
        }

        // Then add this interface's own members
        try members_list.appendSlice(self.allocator, iface.members.items);
    }
};

fn dictionaryMemberNamed(members: []const types.DictionaryMember, name: []const u8) bool {
    for (members) |member| if (std.mem.eql(u8, member.name, name)) return true;
    return false;
}

/// Extended attributes that, on a partial interface or an interface mixin,
/// apply to the members it declares rather than to the interface (WebIDL
/// 3.3.13 [SecureContext]; [IsolatedContext] the same way).
pub const member_scoped_ext_attrs = [_][]const u8{ "Exposed", "SecureContext", "IsolatedContext" };

fn isMemberScoped(name: []const u8) bool {
    for (member_scoped_ext_attrs) |scoped| {
        if (std.mem.eql(u8, scoped, name)) return true;
    }
    return false;
}

/// `ext_attrs` without the member-scoped ones.
fn withoutMemberScopedExtAttrs(arena: std.mem.Allocator, ext_attrs: []const types.ExtendedAttribute) ![]types.ExtendedAttribute {
    var kept = std.ArrayList(types.ExtendedAttribute).empty;
    for (ext_attrs) |ext_attr| {
        if (!isMemberScoped(ext_attr.name)) try kept.append(arena, ext_attr);
    }
    return kept.items;
}

/// `members`, each attribute, operation and constant given the member-scoped
/// extended attributes of `container_ext_attrs` it does not have already.
/// The slice is `members` itself when there are none.
pub fn withMemberScopedExtAttrs(arena: std.mem.Allocator, members: []const types.Member, container_ext_attrs: []const types.ExtendedAttribute) ![]types.Member {
    var scoped = std.ArrayList(types.ExtendedAttribute).empty;
    for (container_ext_attrs) |ext_attr| {
        if (isMemberScoped(ext_attr.name)) try scoped.append(arena, ext_attr);
    }
    if (scoped.items.len == 0) return @constCast(members);
    const result = try arena.dupe(types.Member, members);
    for (result) |*member| {
        if (member.attribute) |*attr| attr.extAttrs = try addMissing(arena, attr.extAttrs, scoped.items);
        if (member.operation) |*op| op.extAttrs = try addMissing(arena, op.extAttrs, scoped.items);
        if (member.constant) |*constant| constant.extAttrs = try addMissing(arena, constant.extAttrs, scoped.items);
    }
    return result;
}

fn addMissing(arena: std.mem.Allocator, ext_attrs: []types.ExtendedAttribute, extra: []const types.ExtendedAttribute) ![]types.ExtendedAttribute {
    var all = std.ArrayList(types.ExtendedAttribute).empty;
    try all.appendSlice(arena, ext_attrs);
    try appendMissingExtAttrs(arena, &all, extra);
    return all.items;
}

/// Append each of `partial`'s extended attributes `ext_attrs` has none of that name of.
fn appendMissingExtAttrs(allocator: std.mem.Allocator, ext_attrs: *std.ArrayList(types.ExtendedAttribute), partial: []const types.ExtendedAttribute) !void {
    for (partial) |ext_attr| {
        for (ext_attrs.items) |existing| {
            if (std.mem.eql(u8, existing.name, ext_attr.name)) break;
        } else try ext_attrs.append(allocator, ext_attr);
    }
}

/// IR representation of an interface (after merging partials)
pub const Interface = struct {
    name: []const u8,
    inheritance: ?[]const u8,
    members: std.ArrayList(types.Member),
    extAttrs: std.ArrayList(types.ExtendedAttribute),
    mixins: std.ArrayList([]const u8), // List of mixin names included
    mixin: bool,
    callback: bool, // Whether this is a callback interface (e.g., EventListener)
    has_base: bool, // true if we've seen a non-partial definition
    base_source_index: usize, // index in source_map list of the file containing the base definition

    /// Create IR interface from types.Interface
    /// Note: name is NOT duplicated - it references the key from source_map
    /// source_index: index in source_map list of the file being added
    pub fn fromTypes(allocator: std.mem.Allocator, iface: types.Interface, name_ref: []const u8, source_index: usize) !Interface {
        var members = std.ArrayList(types.Member).empty;
        try members.appendSlice(allocator, iface.members);

        var extAttrs = std.ArrayList(types.ExtendedAttribute).empty;
        try extAttrs.appendSlice(allocator, iface.extAttrs);

        const mixins = std.ArrayList([]const u8).empty;

        return Interface{
            .name = name_ref, // Use the key from source_map (not duplicated)
            .inheritance = if (iface.inheritance) |inh| try allocator.dupe(u8, inh) else null,
            .members = members,
            .extAttrs = extAttrs,
            .mixins = mixins,
            .mixin = iface.mixin,
            .callback = iface.callback,
            .has_base = !iface.partial, // has_base if this is not a partial
            .base_source_index = source_index, // Track which source has the base
        };
    }

    /// Merge a partial interface into this interface
    pub fn mergePartial(self: *Interface, allocator: std.mem.Allocator, partial: types.Interface) !void {
        // Append all members from partial
        try self.members.appendSlice(allocator, partial.members);

        // Merge extended attributes (avoiding duplicates)
        for (partial.extAttrs) |ext_attr| {
            var found = false;
            for (self.extAttrs.items) |existing| {
                if (std.mem.eql(u8, existing.name, ext_attr.name)) {
                    found = true;
                    break;
                }
            }
            if (!found) {
                try self.extAttrs.append(allocator, ext_attr);
            }
        }
    }

    /// Merge a base (non-partial) interface when we already have partials
    pub fn mergeBase(self: *Interface, allocator: std.mem.Allocator, base: types.Interface) !void {
        // Set inheritance from base (partials don't have inheritance)
        if (base.inheritance) |inh| {
            if (self.inheritance) |old_inh| allocator.free(old_inh);
            self.inheritance = try allocator.dupe(u8, inh);
        }

        // Prepend base members before partial members (base comes first)
        const old_members = try self.members.toOwnedSlice(allocator);
        defer allocator.free(old_members);

        try self.members.appendSlice(allocator, base.members);
        try self.members.appendSlice(allocator, old_members);

        // Merge extended attributes from base
        for (base.extAttrs) |ext_attr| {
            var found = false;
            for (self.extAttrs.items) |existing| {
                if (std.mem.eql(u8, existing.name, ext_attr.name)) {
                    found = true;
                    break;
                }
            }
            if (!found) {
                try self.extAttrs.append(allocator, ext_attr);
            }
        }

        // Mark that we now have a base
        self.has_base = true;
    }

    /// Convert back to types.Interface for code generation
    pub fn toTypes(self: Interface, allocator: std.mem.Allocator) !types.Interface {
        return types.Interface{
            .name = try allocator.dupe(u8, self.name),
            .inheritance = if (self.inheritance) |inh| try allocator.dupe(u8, inh) else null,
            .members = try allocator.dupe(types.Member, self.members.items),
            .extAttrs = try allocator.dupe(types.ExtendedAttribute, self.extAttrs.items),
            .includes = try allocator.dupe([]const u8, self.mixins.items),
            .partial = false, // After merging, it's no longer partial
            .mixin = self.mixin,
            .callback = self.callback,
        };
    }

    pub fn deinit(self: *Interface, allocator: std.mem.Allocator) void {
        // Note: self.name is owned by source_map, so don't free it here
        if (self.inheritance) |inh| allocator.free(inh);
        self.members.deinit(allocator);
        self.extAttrs.deinit(allocator);
        for (self.mixins.items) |mixin| {
            allocator.free(mixin);
        }
        self.mixins.deinit(allocator);
    }
};

/// One attribute the default toJSON steps read (WebIDL 3.7.7.1.1): its
/// identifier, the interface whose generated getter runs its getter steps
/// (the interface it is a member of - an includer for a mixin's member),
/// and its type.
pub const ToJSONAttribute = struct {
    name: []const u8,
    owner: []const u8,
    idl_type: types.IDLType,
};

/// The attributes WebIDL 3.7.7.1.1's default toJSON steps for
/// `interface_name` read, in the order they read them. Caller frees.
///
/// "create an inheritance stack" pushes the interface, then each interface
/// it inherits from; "collect attribute values of an inheritance stack" pops
/// it - the oldest ancestor first - and "collect attribute values" takes an
/// interface's attributes only "if a toJSON operation with a [Default]
/// extended attribute is declared on I" (step 1): an ancestor that declares
/// none contributes nothing (DigitalCredential's parent Credential; Gecko
/// CGDefaultToJSONMethod's hasDefaultToJSON descriptors, WebKit
/// GenerateDefaultToJSONOperationDefinition's $hasDefaultToJSONOperation,
/// Chrome's DigitalCredential::toJSON {protocol, data}).
///
/// Each regular attribute that is an interface member of I, in order - its
/// own, then the members its mixins give it - whose type is a JSON type
/// (step 1.3, `isJsonType`). An attribute a descendant redeclares is listed
/// again: the steps run both getters, and the map keeps the key where the
/// first set it (the binding's CreateDataProperty on an existing key does
/// too). Whether each is EXPOSED is the realm's, so the binding decides it
/// (the owner's Meta.exposed_members and secure_context_members).
pub fn collectToJSONAttributes(
    allocator: std.mem.Allocator,
    interface_name: []const u8,
    ir: *const IR,
) ![]ToJSONAttribute {
    var attrs: std.ArrayList(ToJSONAttribute) = .empty;
    errdefer attrs.deinit(allocator);

    // "create an inheritance stack": the interface first, then each one it
    // inherits from.
    var stack: std.ArrayList([]const u8) = .empty;
    defer stack.deinit(allocator);
    var current: ?[]const u8 = interface_name;
    while (current) |name| {
        // A cycle is invalid IDL; stop rather than loop.
        if (stack.items.len > json_type_depth_limit * 4) break;
        const iface = ir.interfaces.get(name) orelse break;
        try stack.append(allocator, name);
        current = iface.inheritance;
    }

    // "collect attribute values of an inheritance stack": pop, oldest first.
    while (stack.pop()) |name| {
        const iface = ir.interfaces.get(name).?;
        if (!declaresDefaultToJson(iface.members.items)) continue;
        // The interface's own members, then its mixins' (`processIncludes`
        // appends them; a partial added later must not interleave).
        inline for (.{ false, true }) |from_mixin| {
            for (iface.members.items) |member| {
                const attr = member.asAttribute() orelse continue;
                if ((attr.mixin != null) != from_mixin) continue;
                // A static attribute is no regular attribute.
                if (attr.static) continue;
                // Step 1.3: only a value of a JSON type is set in the map, and
                // the attribute's type decides that - as idlharness.js's
                // default_to_json_operation reads is_json_type(attr.idlType)
                // (WPT largest-contentful-paint/toJSON.html, element-timing/
                // toJSON.html, event-timing/toJSON.html: "toJSON should not
                // include element/target"). `Window? window`, `Element?
                // element`, an EventHandler and `any` are not JSON types.
                if (!isJsonType(attr.idlType, ir)) continue;
                try attrs.append(allocator, .{ .name = attr.name, .owner = name, .idl_type = attr.idlType });
            }
        }
    }

    return try attrs.toOwnedSlice(allocator);
}

/// Whether `members` declare a regular `toJSON` operation with a [Default]
/// extended attribute ("collect attribute values" step 1).
fn declaresDefaultToJson(members: []const types.Member) bool {
    for (members) |member| {
        const operation = member.asOperation() orelse continue;
        if (operation.static) continue;
        if (!std.mem.eql(u8, operation.name orelse continue, "toJSON")) continue;
        if (types.hasDefaultExtAttr(operation)) return true;
    }
    return false;
}

/// WebIDL 2.5.3.1 (toJSON) "JSON types":
/// numeric types, boolean, string types (enumerations included), object,
/// interface types with a toJSON operation declared on themselves or an
/// inherited interface, and the nullable, annotated, union, typedef,
/// sequence, frozen array, dictionary and record types built only of JSON
/// types. Not: any, undefined, bigint, symbol, Promise, callback types,
/// buffer and typed array types, an interface with no toJSON.
pub fn isJsonType(idl_type: types.IDLType, ir: *const IR) bool {
    return jsonType(idl_type, ir, 0);
}

/// Past this depth a type is taken as JSON: only a dictionary or typedef
/// that refers back to itself nests so deep, and its other members still
/// decide.
const json_type_depth_limit = 16;

fn jsonType(t: types.IDLType, ir: *const IR, depth: u8) bool {
    if (depth > json_type_depth_limit) return true;
    if (t.unionTypes) |members| {
        for (members) |member| if (!jsonType(member, ir, depth + 1)) return false;
        return true;
    }
    if (t.sequence) |inner| return jsonType(inner.*, ir, depth + 1);
    if (t.record) |kv| return jsonType(kv.value.*, ir, depth + 1);
    if (std.mem.eql(u8, t.type, "sequence") or std.mem.eql(u8, t.type, "FrozenArray")) {
        return jsonTypeText(t.generic orelse return false, ir, depth + 1);
    }
    if (std.mem.eql(u8, t.type, "record")) {
        return jsonTypeText(recordValueText(t.generic orelse return false) orelse return false, ir, depth + 1);
    }
    // Promise<T>, ObservableArray<T>.
    if (t.generic != null) return false;
    return jsonTypeName(std.mem.trimEnd(u8, t.type, "?"), ir, depth);
}

/// A type written out, as the parser keeps a generic's parameter:
/// "DOMString?", "[Clamp] long", "sequence<long>", "(long or DOMString)",
/// "record<DOMString, any>".
fn jsonTypeText(text: []const u8, ir: *const IR, depth: u8) bool {
    if (depth > json_type_depth_limit) return true;
    var rest = std.mem.trim(u8, text, " \t\n");
    // Annotated types: the inner type decides.
    while (rest.len > 0 and rest[0] == '[') {
        const close = std.mem.indexOfScalar(u8, rest, ']') orelse return false;
        rest = std.mem.trim(u8, rest[close + 1 ..], " \t\n");
    }
    rest = std.mem.trimEnd(u8, rest, "?");
    if (rest.len >= 2 and rest[0] == '(' and rest[rest.len - 1] == ')') {
        var level: usize = 0;
        var start: usize = 1;
        var i: usize = 1;
        const body_end = rest.len - 1;
        while (i < body_end) : (i += 1) {
            switch (rest[i]) {
                '(', '<' => level += 1,
                ')', '>' => level -|= 1,
                else => {},
            }
            if (level == 0 and std.mem.startsWith(u8, rest[i..body_end], " or ")) {
                if (!jsonTypeText(rest[start..i], ir, depth + 1)) return false;
                start = i + 4;
                i += 3;
            }
        }
        return jsonTypeText(rest[start..body_end], ir, depth + 1);
    }
    inline for (.{ "sequence<", "FrozenArray<" }) |prefix| {
        if (std.mem.startsWith(u8, rest, prefix) and rest[rest.len - 1] == '>') {
            return jsonTypeText(rest[prefix.len .. rest.len - 1], ir, depth + 1);
        }
    }
    if (std.mem.startsWith(u8, rest, "record<") and rest[rest.len - 1] == '>') {
        return jsonTypeText(recordValueText(rest["record<".len .. rest.len - 1]) orelse return false, ir, depth + 1);
    }
    if (std.mem.indexOfScalar(u8, rest, '<') != null) return false;
    return jsonTypeName(rest, ir, depth);
}

/// A record's value type, from its parameters' text ("DOMString, any").
fn recordValueText(params: []const u8) ?[]const u8 {
    var level: usize = 0;
    for (params, 0..) |c, i| {
        switch (c) {
            '(', '<' => level += 1,
            ')', '>' => level -|= 1,
            ',' => if (level == 0) return params[i + 1 ..],
            else => {},
        }
    }
    return null;
}

const json_primitive_names = [_][]const u8{
    "byte",    "octet",              "short",      "unsigned short",
    "long",    "unsigned long",      "long long",  "unsigned long long",
    "float",   "unrestricted float", "double",     "unrestricted double",
    "boolean", "DOMString",          "ByteString", "USVString",
    "object",
};

fn jsonTypeName(name: []const u8, ir: *const IR, depth: u8) bool {
    for (json_primitive_names) |primitive| {
        if (std.mem.eql(u8, name, primitive)) return true;
    }
    if (ir.enums.contains(name)) return true;
    if (ir.typedefs.get(name)) |typedef| return jsonType(typedef.idlType, ir, depth + 1);
    if (ir.dictionaries.get(name)) |_| return dictionaryIsJson(name, ir, depth + 1);
    if (ir.interfaces.get(name)) |_| return interfaceHasToJson(name, ir, 0);
    // any, undefined, bigint, symbol, callback types, buffer and typed
    // array types, and a name no definition gives.
    return false;
}

/// A dictionary type is a JSON type when the members it and its inherited
/// dictionaries declare all are.
fn dictionaryIsJson(name: []const u8, ir: *const IR, depth: u8) bool {
    if (depth > json_type_depth_limit) return true;
    const dictionary = ir.dictionaries.get(name) orelse return false;
    for (dictionary.members) |member| {
        if (!jsonType(member.idlType, ir, depth + 1)) return false;
    }
    if (dictionary.inheritance) |parent| return dictionaryIsJson(parent, ir, depth + 1);
    return true;
}

/// Whether an interface, or one it inherits from, declares a toJSON
/// operation - [Default] or not, on the interface or a mixin it includes.
fn interfaceHasToJson(name: []const u8, ir: *const IR, depth: u8) bool {
    if (depth > json_type_depth_limit) return false;
    const iface = ir.interfaces.get(name) orelse return false;
    if (declaresToJson(iface.members.items)) return true;
    for (iface.mixins.items) |mixin_name| {
        if (ir.interfaces.get(mixin_name)) |mixin| {
            if (declaresToJson(mixin.members.items)) return true;
        }
    }
    if (iface.inheritance) |parent| return interfaceHasToJson(parent, ir, depth + 1);
    return false;
}

fn declaresToJson(members: []const types.Member) bool {
    for (members) |member| {
        const operation = member.asOperation() orelse continue;
        if (operation.static) continue;
        if (std.mem.eql(u8, operation.name orelse continue, "toJSON")) return true;
    }
    return false;
}
