//! Custom properties (CSS Variables 1 §2): their specified values in a
//! declaration block, and their computed values on a ComputedStyle.
//!
//! A custom property's value is token text. Specified, it is the original
//! text (`Text`), a CSS-wide keyword, or - when it holds an arbitrary
//! substitution function - a pending-substitution value (pending_values.zig,
//! no grammar). Computed, it is "the specified value with variables
//! substituted, or the guaranteed-invalid value": a `Text` again, so a
//! declaration without substitution shares its text with every element it
//! applies to.
//!
//! Computed values live in a `CustomProperties` record, reference-counted
//! and SHARED: an element whose cascade changes no custom property keeps its
//! parent's record, so an unchanged inherited map is never copied. A record
//! that changes values follows WebKit's Style::CustomPropertyData: it
//! references its parent record (lookup walks the chain) when the parent is
//! the root record or holds more than 8 values of its own, and copies the
//! parent's own values otherwise; a chain is at most 4 ancestors deep, so a
//! lookup visits at most 5 records (WebKit maximumAncestorCount).
//!
//! Spec: https://drafts.csswg.org/css-variables-1/#defining-variables
//! Spec: https://drafts.csswg.org/css-variables-1/#serializing-custom-props
const std = @import("std");
const builtin = @import("builtin");
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;
const values = @import("style_values.zig");
const substitution = @import("substitution.zig");
const Pending = @import("pending_values.zig").Pending;

/// Reference-counted token text: a custom property's name or value. The
/// count is not atomic: every holder is on its Browser's thread
/// (docs/instances.md), as for style_values.SharedText.
pub const Text = struct {
    refs: u32 = 1,
    /// GH #426: `nameHash(bytes)`, set by `create` - for a name, what a
    /// record's lookup and the cascade's candidate sort compare before any
    /// byte. 0 for a text made by `adopt` (a substitution's result), never
    /// looked up by name. It sits in the padding after `refs`: a Text stays
    /// 56 bytes.
    hash: u32 = 0,
    allocator: Allocator,
    bytes: []u8,
    /// CSS Values 5 §8.7.2: where substitution brought tainted tokens into
    /// a computed value (empty for every specified value).
    taint: []substitution.TaintRange = &.{},

    pub fn create(allocator: Allocator, bytes: []const u8) Allocator.Error!*Text {
        const self = try allocator.create(Text);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .bytes = try allocator.dupe(u8, bytes), .hash = nameHash(bytes) };
        return self;
    }

    /// Takes `bytes` and `taint`, both owned by `allocator`, on success only.
    pub fn adopt(allocator: Allocator, bytes: []u8, taint: []substitution.TaintRange) Allocator.Error!*Text {
        const self = try allocator.create(Text);
        self.* = .{ .allocator = allocator, .bytes = bytes, .taint = taint };
        return self;
    }

    pub fn retain(self: *Text) void {
        self.refs += 1;
    }

    pub fn release(self: *Text) void {
        self.refs -= 1;
        if (self.refs != 0) return;
        self.allocator.free(self.bytes);
        if (self.taint.len != 0) self.allocator.free(self.taint);
        self.allocator.destroy(self);
    }

    pub fn eql(a: *const Text, b: *const Text) bool {
        if (a == b) return true;
        if (!std.mem.eql(u8, a.bytes, b.bytes)) return false;
        if (a.taint.len != b.taint.len) return false;
        for (a.taint, b.taint) |x, y| if (!std.meta.eql(x, y)) return false;
        return true;
    }

    pub fn computed(self: *const Text) substitution.Computed {
        return .{ .text = self.bytes, .taint = self.taint };
    }
};

/// A custom property name's hash (Text.hash): integers compared before
/// bytes, as Blink's AtomicString, WebKit's AtomString and Gecko's Atom
/// compare names by a precomputed hash (lane cprop1 1d; a hash in the text
/// rather than an interned id keeps the UA sheet's immutable, thread-shared
/// texts valid with no table to own).
pub fn nameHash(bytes: []const u8) u32 {
    return @truncate(std.hash.Wyhash.hash(0x6e616d65, bytes));
}

/// A custom property declaration's value.
pub const Specified = union(enum) {
    /// CSS Variables 1 §2: "The CSS-wide keywords can be used in custom
    /// properties, with the same meaning as in any another property."
    css_wide: values.CssWide,
    /// A value with no arbitrary substitution function: its own computed
    /// value.
    text: *Text,
    /// A value with one (Values 5 Appendix A), substituted per element.
    pending: *Pending,

    pub fn retain(self: Specified) void {
        switch (self) {
            .css_wide => {},
            .text => |t| t.retain(),
            .pending => |p| p.ref(),
        }
    }

    pub fn release(self: Specified) void {
        switch (self) {
            .css_wide => {},
            .text => |t| t.release(),
            .pending => |p| p.unref(),
        }
    }

    pub fn eql(a: Specified, b: Specified) bool {
        if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
        return switch (a) {
            .css_wide => |k| k == b.css_wide,
            .text => |t| t.eql(b.text),
            .pending => |p| p.eql(b.pending),
        };
    }

    /// CSS Variables 1 §4.1: "Specified values of custom properties must be
    /// serialized exactly as specified by the author ... [except that] an
    /// empty custom property (such as --foo:;) must serialize with a single
    /// space as its value" - setProperty() treats "" as removeProperty(), so
    /// "" would not round-trip (integrator Q2: the spec, which WPT carries in
    /// css/css-variables/variable-definition.html).
    pub fn serialize(self: Specified, out: *std.ArrayList(u8), allocator: Allocator) Allocator.Error!void {
        switch (self) {
            .css_wide => |k| try out.appendSlice(allocator, k.name()),
            .text => |t| try appendValue(t.bytes, out, allocator),
            .pending => |p| try appendValue(p.text, out, allocator),
        }
    }
};

/// A custom property value serialized (css-variables-1 §4.1's one
/// exception: the empty value is a single space).
pub fn appendValue(bytes: []const u8, out: *std.ArrayList(u8), allocator: Allocator) Allocator.Error!void {
    if (bytes.len == 0) return out.append(allocator, ' ');
    try out.appendSlice(allocator, bytes);
}

/// CSS Variables 1 §2: a <custom-property-name> is any <dashed-ident>
/// except `--` itself, "reserved for future use by CSS". The rule parser
/// and CSSOM accept any name string starting with two dashes beyond that,
/// as all three browsers do (css/css-variables/variable-definition.html
/// "CSSOM.setProperty with space": Chrome 156, Firefox 158 and Safari 27 all
/// set "--varUnique2 ").
pub fn isName(name: []const u8) bool {
    return name.len > 2 and name[0] == '-' and name[1] == '-';
}

/// A custom property declaration's value parsed (CSS Variables 1 §2.1): a
/// CSS-wide keyword alone; else any <declaration-value>? whose arbitrary
/// substitution functions match their argument grammars (§2.1: "if the
/// value of a custom property contains a var() reference, the var()
/// reference must be valid according to the specified var() grammar. If
/// not, the custom property is invalid and must be ignored"). Null when
/// invalid. `text` is trimmed to its original text first.
pub fn parse(options: @import("properties.zig").ParseOptions, text: []const u8) Allocator.Error!?Specified {
    const source = substitution.originalText(text);
    if (cssWideKeyword(source)) |k| return .{ .css_wide = k };
    if (!@import("rules.zig").isDeclarationValue(source)) return null;
    // A url() keeps what it resolves to at parse time, while the sheet's
    // resolver is alive: a registered <url> or <image> computes against its
    // declaration's base (Properties and Values API 1 §2.4, "Relative
    // URLs"), and registrations may come after the sheet is parsed.
    if (substitution.mentionsFunction(source) or (options.url_resolver != null and mentionsUrl(source))) {
        const pending = try Pending.create(options, null, source) orelse return null;
        return .{ .pending = pending };
    }
    return .{ .text = try Text.create(options.allocator, source) };
}

/// Whether `text` holds a url (a url token, or a url()/src()/image-set()
/// function, whose strings are URLs).
fn mentionsUrl(text: []const u8) bool {
    const tokenizer_mod = @import("tokenizer.zig");
    var tokenizer = tokenizer_mod.Tokenizer.init(text);
    while (true) {
        const token = tokenizer.next();
        switch (token.token_type) {
            .eof => return false,
            .url => return true,
            .function => inline for (.{ "url", "src", "image-set", "-webkit-image-set" }) |name| {
                if (tokenizer_mod.nameEql(token.value, name)) return true;
            },
            else => {},
        }
    }
}

/// The CSS-wide keyword `text` is, alone (whitespace and comments around
/// it allowed), or null.
pub fn cssWideKeyword(text: []const u8) ?values.CssWide {
    var tokenizer = @import("tokenizer.zig").Tokenizer.init(text);
    tokenizer.skipWhitespace();
    const token = tokenizer.next();
    if (token.token_type != .ident) return null;
    tokenizer.skipWhitespace();
    if (tokenizer.next().token_type != .eof) return null;
    return values.CssWide.parse(token.value);
}

/// An element's computed custom properties, shared by reference (see the
/// file comment). Values are guaranteed-invalid when null: such an entry
/// hides an inherited value.
pub const CustomProperties = struct {
    /// Not atomic: a record is shared only between the computed styles of
    /// one Document's style engine, on its Browser's window-agent thread
    /// (the rule computed_style.zig's groups rest on; docs/instances.md).
    refs: u32 = 1,
    allocator: Allocator,
    parent: ?*CustomProperties = null,
    /// The number of records `parent` chains through.
    ancestors: u8 = 0,
    /// GH #426: the references caches hold on this record - the custom-
    /// property store's entries and the matched-properties cache's kept
    /// styles - each one also in `refs` (noteCacheHold). A record whose
    /// `refs` equals it (links from records only caches hold aside) is held
    /// by no element: none can present it as a parent again, so a store
    /// entry keyed by it is dead (custom_store_cache.zig). Saturating: at
    /// its maximum it stays there, and the store never takes it for dead.
    cache_holds: u16 = 0,
    /// This record's own values, sorted by name (code units).
    entries: []Entry,
    /// The entries' name hashes (Text.hash) in hash order, then each one's
    /// entry index: `index[0..n]` hashes, `index[n..2n]` slots - what `find`
    /// binary-searches before it compares any bytes, the entries keeping the
    /// code-point order `merge` and `names` read (GH #426; +8 bytes an
    /// entry; measured fastest at 16, 64 and 529 entries against a hash scan
    /// and today's byte search, lane cprop1 1d).
    index: []u32,

    pub const Entry = struct {
        name: *Text,
        value: ?*Text,
    };

    comptime {
        // `cache_holds` sits in the padding after `refs` and `ancestors`: a
        // record stays 64 bytes on 64-bit targets.
        if (@sizeOf(usize) == 8 and @sizeOf(CustomProperties) != 64) @compileError("CustomProperties grew past 64 bytes");
    }

    /// What this record alone keeps alive: its header, its entries and
    /// index, and the value texts nothing else holds (a value shared with a
    /// declaration or another record lives on without it).
    pub fn byteSize(self: *const CustomProperties) usize {
        var total = @sizeOf(CustomProperties) + self.entries.len * @sizeOf(Entry) + self.index.len * @sizeOf(u32);
        for (self.entries) |e| if (e.value) |v| if (v.refs == 1) {
            total += @sizeOf(Text) + v.bytes.len + v.taint.len * @sizeOf(substitution.TaintRange);
        };
        return total;
    }

    /// A cache took one of `record`'s references (it took the reference
    /// itself too).
    pub fn noteCacheHold(record: ?*CustomProperties) void {
        const r = record orelse return;
        if (r.cache_holds != std.math.maxInt(u16)) r.cache_holds += 1;
    }

    /// A cache is about to release one of `record`'s references.
    pub fn noteCacheRelease(record: ?*CustomProperties) void {
        const r = record orelse return;
        if (r.cache_holds != std.math.maxInt(u16)) r.cache_holds -= 1;
    }

    /// Whether `cache_holds` is exact (it has never saturated).
    pub fn cacheHoldsExact(self: *const CustomProperties) bool {
        return self.cache_holds != std.math.maxInt(u16);
    }

    /// WebKit Style::CustomPropertyData's limits.
    pub const max_ancestors = 4;
    pub const reference_threshold = 8;

    /// A record of `changes` (sorted by name, unique) over `parent`'s values,
    /// each entry retained. The parent is referenced or flattened per the
    /// WebKit policy in the file comment.
    pub fn create(allocator: Allocator, parent: ?*CustomProperties, changes: []const Entry) Allocator.Error!*CustomProperties {
        // Debug: `changes` are sorted by name and unique - the order
        // `merge`, `find` and `names` read - so a caller that breaks it
        // fails here, not in a later lookup.
        if (comptime builtin.mode == .debug) if (changes.len > 1) {
            for (changes[0 .. changes.len - 1], changes[1..]) |a, b| invariant.assert(lessThan(a.name.bytes, b.name.bytes), @src());
        };
        const self = try allocator.create(CustomProperties);
        errdefer allocator.destroy(self);
        var base: ?*CustomProperties = parent;
        var inherited: []const Entry = &.{};
        if (parent) |p| {
            // "Always reference the root style since it likely gets shared a
            // lot"; limit the chain; copy small maps rather than link them.
            const reference = (p.parent == null and p.entries.len != 0) or
                (p.ancestors < max_ancestors and p.entries.len > reference_threshold);
            if (!reference) {
                base = p.parent;
                inherited = p.entries;
            }
        }
        const merged = try merge(allocator, inherited, changes);
        errdefer releaseEntries(allocator, merged);
        const index = try makeIndex(allocator, merged);
        if (base) |b| b.retain();
        self.* = .{
            .allocator = allocator,
            .parent = base,
            .ancestors = if (base) |b| b.ancestors + 1 else 0,
            .entries = merged,
            .index = index,
        };
        return self;
    }

    /// `index` for `entries`: their name hashes sorted, each with its entry's
    /// slot.
    fn makeIndex(allocator: Allocator, entries: []const Entry) Allocator.Error![]u32 {
        const n = entries.len;
        const index = try allocator.alloc(u32, 2 * n);
        for (entries, 0..) |e, i| {
            // Every name is a Text.create'd one, its hash set.
            if (comptime builtin.mode == .debug) invariant.assert(e.name.hash == nameHash(e.name.bytes), @src());
            index[i] = e.name.hash;
            index[n + i] = @intCast(i);
        }
        const Pairs = struct {
            index: []u32,
            n: usize,
            pub fn lessThan(ctx: @This(), a: usize, b: usize) bool {
                return ctx.index[a] < ctx.index[b];
            }
            pub fn swap(ctx: @This(), a: usize, b: usize) void {
                std.mem.swap(u32, &ctx.index[a], &ctx.index[b]);
                std.mem.swap(u32, &ctx.index[ctx.n + a], &ctx.index[ctx.n + b]);
            }
        };
        std.sort.pdqContext(0, n, Pairs{ .index = index, .n = n });
        return index;
    }

    fn releaseEntries(allocator: Allocator, entries: []Entry) void {
        for (entries) |e| {
            e.name.release();
            if (e.value) |v| v.release();
        }
        allocator.free(entries);
    }

    /// `a` and `b` (both sorted) merged, `b` winning a shared name; every
    /// entry retained.
    fn merge(allocator: Allocator, a: []const Entry, b: []const Entry) Allocator.Error![]Entry {
        var out: std.ArrayList(Entry) = try .initCapacity(allocator, a.len + b.len);
        errdefer out.deinit(allocator);
        var i: usize = 0;
        var j: usize = 0;
        while (i < a.len or j < b.len) {
            const take_b = i == a.len or (j < b.len and !lessThan(a[i].name.bytes, b[j].name.bytes));
            if (take_b) {
                if (i < a.len and std.mem.eql(u8, a[i].name.bytes, b[j].name.bytes)) i += 1;
                out.appendAssumeCapacity(b[j]);
                j += 1;
            } else {
                out.appendAssumeCapacity(a[i]);
                i += 1;
            }
        }
        const slice = try out.toOwnedSlice(allocator);
        for (slice) |e| {
            e.name.retain();
            if (e.value) |v| v.retain();
        }
        return slice;
    }

    /// Whether no reader can tell `a` from `b`: the same record, or records
    /// whose own entries are equal name by name and value by value (bytes and
    /// taint) over equal parents. Structural, as WebKit's
    /// CustomPropertyData::operator== (the same parent: the own maps
    /// compared) and Blink's StyleVariables::operator== (pointer first, then
    /// values): two records with equal values but differently shaped chains
    /// compare unequal, which only keeps them apart.
    pub fn eql(a: ?*const CustomProperties, b: ?*const CustomProperties) bool {
        if (a == b) return true;
        const x = a orelse return false;
        const y = b orelse return false;
        if (x.entries.len != y.entries.len or x.ancestors != y.ancestors) return false;
        for (x.entries, y.entries) |p, q| {
            if (!p.name.eql(q.name)) return false;
            if (p.value == q.value) continue;
            const pv = p.value orelse return false;
            const qv = q.value orelse return false;
            if (!pv.eql(qv)) return false;
        }
        return eql(x.parent, y.parent);
    }

    pub fn retain(self: *CustomProperties) void {
        self.refs += 1;
    }

    pub fn release(self: *CustomProperties) void {
        self.refs -= 1;
        if (self.refs != 0) return;
        releaseEntries(self.allocator, self.entries);
        self.allocator.free(self.index);
        if (self.parent) |p| p.release();
        self.allocator.destroy(self);
    }

    pub const Lookup = union(enum) {
        /// No record in the chain sets the name: its initial value, the
        /// guaranteed-invalid value.
        absent,
        /// The guaranteed-invalid value, set by a record.
        invalid,
        value: *Text,
    };

    pub fn lookup(self: *const CustomProperties, name: []const u8) Lookup {
        return self.lookupHashed(name, nameHash(name));
    }

    /// `lookup` for a name whose hash the caller holds (Text.hash).
    pub fn lookupHashed(self: *const CustomProperties, name: []const u8, hash: u32) Lookup {
        var record: ?*const CustomProperties = self;
        while (record) |r| : (record = r.parent) {
            if (r.find(name, hash)) |e| return if (e.value) |v| .{ .value = v } else .invalid;
        }
        return .absent;
    }

    /// The computed value of `name`, or null for the guaranteed-invalid value.
    pub fn get(self: *const CustomProperties, name: []const u8) ?*Text {
        return switch (self.lookup(name)) {
            .value => |v| v,
            else => null,
        };
    }

    /// The entry for `name` (whose hash is `hash`): a binary search of the
    /// sorted hashes, the bytes compared only where a hash matches.
    fn find(self: *const CustomProperties, name: []const u8, hash: u32) ?*const Entry {
        const n = self.entries.len;
        const hashes = self.index[0..n];
        var lo: usize = 0;
        var hi = n;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            if (hashes[mid] < hash) lo = mid + 1 else hi = mid;
        }
        while (lo < n and hashes[lo] == hash) : (lo += 1) {
            const e = &self.entries[self.index[n + lo]];
            if (std.mem.eql(u8, e.name.bytes, name)) return e;
        }
        return null;
    }

    /// The names with a valid value, in code-point order (the integrator,
    /// Q3: getComputedStyle lists them after the longhands; guaranteed-
    /// invalid ones are not listed). Borrowed names, valid while the record
    /// is retained; the slice is the caller's.
    ///
    /// One merge of the chain's entry lists, each sorted by name: at every
    /// step the least name any list has next, its entry taken from the
    /// nearest record that sets it (the value `lookup` finds), and every
    /// list moved past it. O(names x records), at most 5 records (the file
    /// comment) - GitHub #424: a search of the names already met for each
    /// entry made a list of 529 names about 140,000 compares.
    pub fn names(self: *const CustomProperties, allocator: Allocator) Allocator.Error![]const []const u8 {
        var lists: [max_ancestors + 1][]const Entry = undefined;
        var at: [max_ancestors + 1]usize = @splat(0);
        var depth: usize = 0;
        var total: usize = 0;
        var record: ?*const CustomProperties = self;
        while (record) |r| : (record = r.parent) {
            // `create` keeps a chain at most max_ancestors records above
            // its first.
            invariant.assert(depth < lists.len, @src());
            lists[depth] = r.entries;
            depth += 1;
            total += r.entries.len;
        }
        var out: std.ArrayList([]const u8) = try .initCapacity(allocator, total);
        errdefer out.deinit(allocator);
        while (true) {
            // The least next name; on a tie the nearer record's entry.
            var least: ?*const Entry = null;
            for (lists[0..depth], at[0..depth]) |list, i| {
                if (i == list.len) continue;
                if (least == null or lessThan(list[i].name.bytes, least.?.name.bytes)) least = &list[i];
            }
            const entry = least orelse break;
            const name = entry.name.bytes;
            for (lists[0..depth], at[0..depth]) |list, *i| {
                if (i.* < list.len and std.mem.eql(u8, list[i.*].name.bytes, name)) i.* += 1;
            }
            if (entry.value != null) out.appendAssumeCapacity(name);
        }
        return out.toOwnedSlice(allocator);
    }
};

fn lessThan(a: []const u8, b: []const u8) bool {
    return std.mem.order(u8, a, b) == .lt;
}
