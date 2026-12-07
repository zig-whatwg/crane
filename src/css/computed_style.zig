//! An element's computed style (CSS Cascade 5 section 4.4): one computed
//! value per supported longhand, and the resolved value getComputedStyle
//! serializes (CSSOM section 9).
//!
//! Storage (lane cascadefast2): the values live in groups
//! (computed_groups.zig), shared between styles and copied on write, so an
//! element pays for the groups it writes into and not for every longhand
//! Crane supports (Blink's ComputedStyleBase groups, WebKit's DataRef groups,
//! Stylo's StyleStructRef). The ownership rule:
//! - A style holds exactly one reference on each group whose bit is set in
//!   `held`, and on no other; an unheld group's values are its static
//!   initial values (`initial_storage`), never written and never freed.
//! - Each value in a group holds one reference (Value.retain). Copying a
//!   group retains every counted value it copies; the group's last release
//!   releases them and frees the group with the allocator that made it.
//! - So teardown order does not matter: a child that shares its parent's
//!   group keeps it alive after the parent's style is destroyed.
//! - Group refcounts are not atomic, which is safe because a group never
//!   crosses threads. Its owner is the Document's style engine
//!   (src/dom/style/engine.zig, one per Document within one Browser):
//!   it creates, shares and destroys styles only on its Browser's
//!   window-agent thread (docs/instances.md: one thread per Browser's
//!   window agent; workers have no style engine), and a style shares
//!   groups only with its flat-tree parent's style, which is the same
//!   engine's. The one other maker, font_request's style for a font
//!   string (Font Loading, on any agent's thread), has no parent and lives
//!   for its call. custom_properties.CustomProperties.refs rests on the same
//!   rule. The static initial values are shared by every thread and are
//!   never written or released: only a held group is.
//!
//! A logical longhand has no storage: get() answers the physical longhand
//! it maps to for this element's writing mode and direction - what the
//! cascade's mapping (Builder.target) stores for it.
//!
//! Resolved values without layout (stated; design section 6.3): CSSOM
//! makes the resolved value of width, height, the margins and the paddings
//! the USED value whenever the element has a box, and that needs layout.
//! With no layout host Crane answers the computed value - an absolute
//! length is its own used value; `auto` and percentages are answered as
//! computed, where a browser would answer the layout's number.
//!
//! Spec: https://drafts.csswg.org/css-cascade-5/#computed
//! Spec: https://drafts.csswg.org/cssom-1/#resolved-values

const std = @import("std");
const invariant = @import("invariant");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const properties = @import("properties.zig");
const values = @import("style_values.zig");
const color_mod = @import("values/color.zig");
const color_scheme = @import("color_scheme.zig");
const custom_properties = @import("custom_properties.zig");
const registered_properties = @import("registered_properties.zig");

pub const groups = @import("computed_groups.zig");

const Longhand = properties.Longhand;
const Value = values.Value;
const Color = values.Color;

/// The groups a style holds a reference on: bit g for groups g.
pub const Held = std.bit_set.IntegerBitSet(groups.count);

/// Inherited UA-origin forced text color (CSS Color Adjustment 1 §3.1: the
/// system color that would result from an empty author stylesheet, inherited
/// by descendants such as `<button><em>` and `<a><em>`). Fits in 3 bits of
/// `Flags` (0 bytes added to `ComputedStyle`).
pub const ForcedColor = enum(u3) {
    canvastext,
    linktext,
    visitedtext,
    activetext,
    marktext,
    buttontext,
    fieldtext,
    graytext,

    pub fn systemColor(self: ForcedColor) color_mod.SystemColor {
        return switch (self) {
            .canvastext => .canvastext,
            .linktext => .linktext,
            .visitedtext => .visitedtext,
            .activetext => .activetext,
            .marktext => .marktext,
            .buttontext => .buttontext,
            .fieldtext => .fieldtext,
            .graytext => .graytext,
        };
    }

    pub fn fromSystemColor(c: color_mod.SystemColor) ForcedColor {
        return switch (c.standard()) {
            .linktext => .linktext,
            .visitedtext => .visitedtext,
            .activetext => .activetext,
            .marktext => .marktext,
            .buttontext => .buttontext,
            .fieldtext => .fieldtext,
            .graytext => .graytext,
            else => .canvastext,
        };
    }
};

/// ComputedStyle's bits that are no property.
pub const Flags = packed struct(u8) {
    /// Grid 2 §9: copied box ancestry (with box_context): a grid that
    /// cannot be a subgrid.
    subgrid_ineligible: bool = false,
    /// HTML 15.5.16: the element is rendered with base appearance (a
    /// base-select select, its base ::picker(select), and their contents) -
    /// what the UA sheet's -internal-auto-base() picks on. Not a property:
    /// no author style reads or sets it (Blink ComputedStyle InBaseAppearance).
    in_base_appearance: bool = false,
    /// CSS Pseudo 4 §3.5: this highlight pseudo-element's color is
    /// currentColor - declared, or inherited from the root highlight, whose
    /// inherited color is currentColor - so it is its originating element's
    /// color, and a highlight that inherits it takes its own originating
    /// element's (currentColor computes to itself). Not a property.
    highlight_current_color: bool = false,
    /// CSS Color Adjustment 1 §3: the document is in forced colors mode
    /// (`forced-colors: active`), so system colors resolve against the §5.2
    /// forced-colors palette.
    forced_colors_active: bool = false,
    /// CSS Color Adjustment 1 §3.1: this element is affected by forced colors
    /// mode (`forced_colors_active` and `forced-color-adjust` is `auto`;
    /// Blink ComputedStyle InForcedColorsMode).
    in_forced_colors_mode: bool = false,
    /// Inherited UA-origin forced text color (CSS Color Adjustment 1 §3.1).
    forced_color: ForcedColor = .canvastext,
};

/// A counted group of values: this header, then `len` Values. One reference
/// per style holding it (ComputedStyle.held).
pub const Group = struct {
    refs: u32,
    len: u16,
    allocator: Allocator,

    const header = std.mem.alignForward(usize, @sizeOf(Group), @alignOf(Value));
    const alignment: std.mem.Alignment = .of(Group);

    fn bytes(len: usize) usize {
        return header + len * @sizeOf(Value);
    }

    /// A group holding a copy of `from`, each counted value retained; one
    /// reference, the caller's.
    fn copy(allocator: Allocator, from: []const Value) Allocator.Error!*Group {
        const memory = try allocator.alignedAlloc(u8, alignment, bytes(from.len));
        const self: *Group = @ptrCast(memory.ptr);
        self.* = .{ .refs = 1, .len = @intCast(from.len), .allocator = allocator };
        const slots = self.values();
        @memcpy(slots[0..from.len], from);
        for (slots[0..from.len]) |v| retainValue(v);
        return self;
    }

    pub fn values(self: *Group) [*]Value {
        return @ptrCast(@alignCast(@as([*]u8, @ptrCast(self)) + header));
    }

    /// The group whose values start at `slots`.
    pub fn of(slots: [*]const Value) *Group {
        return @ptrCast(@alignCast(@as([*]u8, @ptrCast(@constCast(slots))) - header));
    }

    fn release(self: *Group) void {
        self.refs -= 1;
        if (self.refs != 0) return;
        const slots = self.values();
        for (slots[0..self.len]) |v| releaseValue(v);
        const memory: [*]align(alignment.toByteUnits()) u8 = @ptrCast(@alignCast(self));
        self.allocator.free(memory[0..bytes(self.len)]);
    }
};

/// Whether a value of `T` can hold a reference: any pointer, at any depth,
/// or any type this cannot see into. The default is "counted" (AGENTS.md:
/// a gate on ownership defaults to the safe answer): only a payload proven
/// pointer-free skips Value.retain/release, which can then do nothing.
pub fn mayHoldReference(comptime T: type) bool {
    return comptime analyse(T);
}

fn analyse(comptime T: type) bool {
    return switch (@typeInfo(T)) {
        .bool, .int, .float, .comptime_int, .comptime_float, .void, .@"enum", .enum_literal => false,
        .array => |a| analyse(a.child),
        .optional => |o| analyse(o.child),
        .@"struct" => |s| blk: {
            if (s.layout == .@"packed") break :blk analyse(s.backing_integer.?);
            for (s.field_types) |f_type| if (analyse(f_type)) break :blk true;
            break :blk false;
        },
        .@"union" => |u| blk: {
            for (u.field_types) |f_type| if (analyse(f_type)) break :blk true;
            break :blk false;
        },
        else => true,
    };
}

/// Value tags whose payload may hold a reference.
const counted_tags: std.EnumSet(std.meta.Tag(Value)) = blk: {
    @setEvalBranchQuota(100_000);
    var set: std.EnumSet(std.meta.Tag(Value)) = .empty;
    for (@typeInfo(Value).@"union".field_names, @typeInfo(Value).@"union".field_types) |f_name, f_type| {
        if (mayHoldReference(f_type)) set.insert(@field(std.meta.Tag(Value), f_name));
    }
    break :blk set;
};

/// Whether Value.retain/release can do anything for `v`.
pub inline fn isCounted(v: Value) bool {
    return counted_tags.contains(std.meta.activeTag(v));
}

inline fn retainValue(v: Value) void {
    if (isCounted(v)) v.retain();
}

inline fn releaseValue(v: Value) void {
    if (isCounted(v)) v.release();
}

/// Whether `a` and `b` are the same computed value in every bit that means
/// anything: the same tag, pointers at the same address, floats with the
/// same bits. Storing `b` over an identical `a` changes nothing a reader
/// can see, so set() keeps the group shared (Blink's and WebKit's setters
/// compare before writing). Not Value.eql, which compares text.
pub fn identical(a: Value, b: Value) bool {
    if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
    return switch (a) {
        inline else => |payload, tag| same(@TypeOf(payload), payload, @field(b, @tagName(tag))),
    };
}

fn same(comptime T: type, a: T, b: T) bool {
    return switch (@typeInfo(T)) {
        .float => @as(@Int(.unsigned, @bitSizeOf(T)), @bitCast(a)) == @as(@Int(.unsigned, @bitSizeOf(T)), @bitCast(b)),
        .bool, .int, .@"enum", .void => a == b,
        .pointer => |p| if (p.size == .slice) a.ptr == b.ptr and a.len == b.len else a == b,
        .optional => |o| if (a) |x| (if (b) |y| same(o.child, x, y) else false) else b == null,
        .array => |arr| for (a, b) |x, y| {
            if (!same(arr.child, x, y)) break false;
        } else true,
        .@"struct" => |s| if (s.layout == .@"packed") @as(s.backing_integer.?, @bitCast(a)) == @as(s.backing_integer.?, @bitCast(b)) else inline for (s.field_names, s.field_types) |f_name, f_type| {
            if (!same(f_type, @field(a, f_name), @field(b, f_name))) break false;
        } else true,
        .@"union" => |u| blk: {
            if (u.tag_type == null) @compileError("untagged union in a computed value: " ++ @typeName(T));
            if (std.meta.activeTag(a) != std.meta.activeTag(b)) break :blk false;
            break :blk switch (a) {
                inline else => |x, tag| same(@TypeOf(x), x, @field(b, @tagName(tag))),
            };
        },
        else => @compileError("no identity for " ++ @typeName(T)),
    };
}

/// Whether no reader can tell `a` from `b`, so that one style may hold the
/// other's object in its place (adoption: ComputedStyle.adoptEqualGroupsIn
/// and adoptEqualCustom). T is Value or a custom property record.
///
/// A computed value: the same value (Value.eql - its text, numbers, keywords,
/// names and the tree scope of the names that keep one: font-family's named
/// families, animation-name's list) AND the same resources behind it
/// (Value.resourcesEql - each url()'s resolved URL, local-fragment and valid
/// flags, and its source's base URL, referrer, referrer policy and
/// origin-clean flag: what the fetch layer reads). Value.eql "deliberately
/// remains a value/text comparison" (style_values.zig) - a url() keeps its
/// authored text there - so eql alone called `url(./)` under two base URLs
/// one value, and lane style1 b3's adoption handed an element the previous
/// declaration's URL (WPT css/cssom/css-style-attr-decl-block.html, "Changes
/// to CSS declaration block after a base URL change"; lane style1 b4).
///
/// Audit of what Value.eql folds (lane style1 b4): resource identity (the
/// one gap, closed here); -0 and +0 inside a payload's numbers (CSSOM
/// serializes both as 0, and no computed value divides by a stored one);
/// NaN (never eql: never adopted). Every other payload's eql compares its
/// text or fields whole: colors by form and channels, named colors by name,
/// images, gradients and content by serialization and resolution, families
/// and animation names with their tree scope; no other computed value keeps
/// a tree scope or loads anything (an Image holds no load state). A custom
/// property record holds text and taint only - its url()s resolve where they
/// are substituted (custom_properties.parse) - so CustomProperties.eql is its
/// whole identity.
pub fn interchangeable(comptime T: type, a: T, b: T) bool {
    return switch (T) {
        Value => a.eql(b) and a.resourcesEql(b),
        ?*const custom_properties.CustomProperties => custom_properties.CustomProperties.eql(a, b),
        else => @compileError("interchangeable: no rule for " ++ @typeName(T)),
    };
}

/// Whether the fetch layer would make the same requests for both lists of
/// url()s: each one's resolved URL, its valid and local-fragment flags, and
/// its source's base URL, referrer, referrer policy and origin-clean flag,
/// field by field (Fetch's request from CSS Values 4 §4.5.1 "fetch a style
/// resource"). Written out rather than ResourceUrl.eql, which
/// `interchangeable` uses: it is what the Debug self-check observes.
fn sameFetch(a: []const values.ResourceUrl, b: []const values.ResourceUrl) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        if (x.valid != y.valid or x.local_fragment != y.local_fragment or !std.mem.eql(u8, x.url, y.url)) return false;
        const s = x.source orelse {
            if (y.source != null) return false;
            continue;
        };
        const t = y.source orelse return false;
        if (s.origin_clean != t.origin_clean or !std.mem.eql(u8, s.base_url, t.base_url) or
            !std.mem.eql(u8, s.referrer_policy, t.referrer_policy)) return false;
        if ((s.referrer == null) != (t.referrer == null)) return false;
        if (s.referrer) |r| if (!std.mem.eql(u8, r, t.referrer.?)) return false;
    }
    return true;
}

/// interchangeable for two values whose payload holds a reference (the only
/// ones identical() can call different while interchangeable); false for
/// the rest, which identical() already compared bit for bit - so a miss pays
/// the compare only where it can find something (lane style1 b3, guard on
/// the all-miss benches).
fn heldEqual(x: Value, y: Value) bool {
    if (std.meta.activeTag(x) != std.meta.activeTag(y)) return false;
    return switch (x) {
        inline else => |payload| if (comptime mayHoldReference(@TypeOf(payload))) interchangeable(Value, x, y) else false,
    };
}

/// Whether group `g`'s values at `a` and `b` are the same computed values,
/// slot by slot: identical, or - for a value the cascade allocated, such as
/// a font-family list or a color substituted from var() - interchangeable.
/// What adoption shares on: no reader can tell the two apart. The value at
/// `hints[g]` - where the group last compared unequal - is compared first,
/// and an unequal value found now becomes the hint; counts the values it
/// compares into `compared`.
fn groupValuesEqual(g: usize, a: [*]const Value, b: [*]const Value, hints: *DifferenceHints, compared: *u32) bool {
    const n = groups.lengths[g];
    const h: usize = if (hints[g] < n) hints[g] else 0;
    var k: u32 = 0;
    defer compared.* += k;
    if (h != 0) {
        k += 1;
        if (!valuesEqual(a[h], b[h])) return false;
    }
    for (0..n) |i| {
        if (h != 0 and i == h) continue;
        k += 1;
        if (!valuesEqual(a[i], b[i])) {
            hints[g] = @intCast(i);
            return false;
        }
    }
    return true;
}

/// One value of groupValuesEqual.
inline fn valuesEqual(x: Value, y: Value) bool {
    return identical(x, y) or heldEqual(x, y);
}

/// Where a value lives in a style: its group, and its index in the group.
pub const Place = struct {
    group: u8,
    index: u8,
};

/// Per group, the index of the value at which the group last compared
/// unequal in an adoption scan: compared first the next time, so a group
/// that differs where it differed before is rejected in one compare. Any
/// index is a valid hint - it orders the compares, it never decides one.
pub const DifferenceHints = [groups.count]u8;

/// One style's adoption scan over the entries of a matched-properties cache
/// key (dom/style/matched_properties_cache.zig, `add`): the groups it still
/// holds alone, and how many values it compared.
pub const Adoption = struct {
    /// The groups the style holds alone and has not adopted yet.
    pending: Held,
    /// Values compared so far (the cache's counter: tests and censuses).
    compared: u32 = 0,
};

/// Every group's initial values, in group order: what an unheld group's
/// slots point into.
const initial_storage: [groups.stored]Value = blk: {
    @setEvalBranchQuota(100_000);
    var out: [groups.stored]Value = undefined;
    for (0..Longhand.count) |i| {
        const loc = groups.location[i];
        if (loc.stored) out[groups.offsets[loc.group] + loc.index] = initial_values[i];
    }
    break :blk out;
};

fn initialSlots(g: usize) [*]const Value {
    return @ptrCast(&initial_storage[groups.offsets[g]]);
}

const all_initial: [groups.count][*]const Value = blk: {
    var out: [groups.count][*]const Value = undefined;
    for (0..groups.count) |g| out[g] = initialSlots(g);
    break :blk out;
};

pub const ComputedStyle = struct {
    allocator: Allocator,
    /// Each group's values: a held group's (a counted Group), otherwise the
    /// group's initial values.
    slots: [groups.count][*]const Value = all_initial,
    /// The groups this style holds one reference on.
    held: Held = .empty,
    /// CSS Color Adjustment 1 2.2, the element color scheme: what its system
    /// colors were resolved against.
    used_color_scheme: color_scheme.Scheme = .light,
    /// Grid 2 §9 / Display 4 §2.5: copied box ancestry facts, never a parent
    /// style pointer. display:contents forwards its nearest principal box;
    /// display:none suppresses all descendant boxes.
    box_context: enum { suppressed, grid, other } = .other,
    /// One byte of bits, so that the fields narrower than a word (held, the
    /// color scheme, the box context, these) share one: a byte more pads
    /// every style by a word (tests/css/css1_highlight_inheritance_test.zig).
    flags: Flags = .{},
    /// Its holders: whoever made it (an element's style cache, a resolution's
    /// own) and each caller reading it now (dom.style.HeldStyle) - so a style
    /// a caller reads outlives the cache entry a later read replaces it in
    /// (lane cs1: Blink kept ComputedStyle refcounted, scoped_refptr<const
    /// ComputedStyle>, until it moved it to Oilpan, whose stack scanning keeps a
    /// style a frame reads alive). One byte, in the word the fields above share
    /// (tests/css/css1_highlight_inheritance_test.zig): holds live inside a
    /// native call and never cross into script (runtime.native_holds), and
    /// `retain` refuses past 255, where the holder takes a `clone`. Not
    /// atomic: a style never crosses threads (the module comment).
    refs: u8 = 1,
    /// CSS Variables 1 §2: the element's custom properties, computed; shared
    /// by reference with the parent's when this cascade changed none (one
    /// reference held). Null: none has a value.
    custom: ?*custom_properties.CustomProperties = null,
    /// Properties and Values API 1 §2.4: the `inherits: false` registered
    /// custom properties THIS element's cascade set to something other than
    /// their initial value - never shared with or inherited from the parent
    /// (Blink StyleNonInheritedVariables; WebKit nonInheritedCustomProperties).
    /// Null on every element that sets none.
    custom_own: ?*custom_properties.CustomProperties = null,
    /// The document's registrations this style was computed with (one
    /// reference held), whose initial values stand for every registered
    /// property neither record sets (Blink ComputedStyle::GetVariableData's
    /// fallback to StyleInitialData). Null when the document has none.
    registered: ?*registered_properties.Snapshot = null,

    /// A style whose every value is its longhand's initial value, computed
    /// (the root's parent; an element no rule styles).
    pub fn initial(allocator: Allocator) Allocator.Error!*ComputedStyle {
        const self = try allocator.create(ComputedStyle);
        self.* = .{ .allocator = allocator };
        return self;
    }

    /// A style whose inherited groups are `parent`'s (shared: one more
    /// reference on each one the parent holds) and whose other groups are
    /// the initial values - every longhand at its default (Cascade 5 7.1)
    /// before the cascade writes any. The root's (null parent) inherited
    /// groups are the initial values too, its "inherited value".
    pub fn inheriting(allocator: Allocator, parent: ?*const ComputedStyle) Allocator.Error!*ComputedStyle {
        const self = try allocator.create(ComputedStyle);
        self.* = .{ .allocator = allocator };
        const p = parent orelse return self;
        inline for (0..groups.count) |g| if (comptime groups.inherited[g]) {
            self.slots[g] = p.slots[g];
            if (p.held.isSet(g)) {
                Group.of(p.slots[g]).refs += 1;
                self.held.set(g);
            }
        };
        return self;
    }

    /// A style starting with every group of `parent` - inherited or not -
    /// shared: CSS Pseudo 4 §3.5 highlight inheritance (a null `parent`: the
    /// initial values).
    pub fn inheritingAll(allocator: Allocator, parent: ?*const ComputedStyle) Allocator.Error!*ComputedStyle {
        const self = try allocator.create(ComputedStyle);
        self.* = .{ .allocator = allocator };
        const p = parent orelse return self;
        inline for (0..groups.count) |g| {
            self.slots[g] = p.slots[g];
            if (p.held.isSet(g)) {
                Group.of(p.slots[g]).refs += 1;
                self.held.set(g);
            }
        }
        return self;
    }

    /// The sole holder's end: whoever made the style, with no other holder
    /// left. Debug: a style someone else still holds (`refs` above one) is a
    /// panic - the owner of a style others may hold releases it (`release`).
    /// Otherwise it is `release`, so a mistaken destroy stays memory-safe.
    pub fn destroy(self: *ComputedStyle) void {
        if (builtin.mode == .debug and self.refs != 1) std.debug.panic("ComputedStyle.destroy: {d} other holder(s) still read this style (dom.style.HeldStyle) - its owner releases it", .{self.refs -| 1});
        self.release();
    }

    /// One more holder, unless the count is full (255): false, and the
    /// holder takes a `clone` instead, a holder of its own.
    pub fn retain(self: *ComputedStyle) bool {
        if (self.refs == std.math.maxInt(u8)) return false;
        self.refs += 1;
        return true;
    }

    /// A holder is done; the last one frees the style.
    pub fn release(self: *ComputedStyle) void {
        invariant.assert(self.refs > 0, @src());
        self.refs -= 1;
        if (self.refs == 0) self.free();
    }

    fn free(self: *ComputedStyle) void {
        var it = self.held.iterator(.{});
        while (it.next()) |g| Group.of(self.slots[g]).release();
        if (self.custom) |c| c.release();
        if (self.custom_own) |c| c.release();
        if (self.registered) |r| r.release();
        self.allocator.destroy(self);
    }

    /// A holder of this style's groups, the caller's: one more reference on
    /// every group this style holds and on its custom property records and
    /// registrations, so the groups outlive this style. Blink's
    /// MatchedPropertiesCache::Add keeps `CloneStyle()` and WebKit's
    /// MatchedDeclarationsCache::add `ComputedStyle::clonePtr(style)` for the
    /// same use: "the ComputedStyle in the cache is really just a holder for
    /// the substructures and never used as-is".
    pub fn clone(self: *const ComputedStyle, allocator: Allocator) Allocator.Error!*ComputedStyle {
        const copy = try allocator.create(ComputedStyle);
        copy.* = self.*;
        copy.allocator = allocator;
        copy.refs = 1;
        var it = self.held.iterator(.{});
        while (it.next()) |g| Group.of(self.slots[g]).refs += 1;
        if (self.custom) |c| c.retain();
        if (self.custom_own) |c| c.retain();
        if (self.registered) |r| r.retain();
        return copy;
    }

    /// Share `from`'s groups where they hold this style's values: each group
    /// this style holds alone whose every value equals the one `from` holds
    /// for that group (`groupValuesEqual`: identical, or Value.eql for a value
    /// the cascade allocated) is released, and `from`'s is held in its place
    /// (one more reference). No value a reader can see changes, so a style
    /// that computes the same values as another stops paying for its own copy
    /// (Blink's MatchedPropertiesCache hit "allows us to reuse subgroups of
    /// ComputedStyle so that we use less RAM", core/css/resolver/
    /// style_resolver.cc; WebKit copyNonInheritedFrom on a
    /// MatchedDeclarationsCache hit) - and its children see the same group
    /// address as the children of every equal element, which is what the
    /// matched-properties cache keys on. Returns how many groups it shared.
    pub fn adoptEqualGroups(self: *ComputedStyle, from: *const ComputedStyle) usize {
        var scan = self.adoption();
        var hints: DifferenceHints = @splat(0);
        return self.adoptEqualGroupsIn(from, &scan, &hints);
    }

    /// The start of an adoption scan: the groups this style holds alone.
    pub fn adoption(self: *const ComputedStyle) Adoption {
        var pending: Held = .empty;
        var it = self.held.iterator(.{});
        while (it.next()) |g| {
            if (Group.of(self.slots[g]).refs == 1) pending.set(g);
        }
        return .{ .pending = pending };
    }

    /// adoptEqualGroups as one step of `scan`, which a matched-properties
    /// cache runs over the entries of a key, most recent first: only the
    /// groups the scan has not adopted yet are compared - a group shared
    /// already (the parent's inherited group, or one adopted from an earlier
    /// entry) saves nothing by moving, so a group is adopted at most once -
    /// each starting at the value where it last differed (`hints`).
    pub fn adoptEqualGroupsIn(self: *ComputedStyle, from: *const ComputedStyle, scan: *Adoption, hints: *DifferenceHints) usize {
        var adopted: usize = 0;
        var it = scan.pending.iterator(.{});
        while (it.next()) |g| {
            if (!from.held.isSet(g) or self.slots[g] == from.slots[g]) continue;
            const mine = Group.of(self.slots[g]);
            if (!groupValuesEqual(g, self.slots[g], from.slots[g], hints, &scan.compared)) continue;
            Group.of(from.slots[g]).refs += 1;
            self.slots[g] = from.slots[g];
            mine.release();
            scan.pending.unset(g);
            adopted += 1;
        }
        return adopted;
    }

    /// Share `from`'s custom property records where they hold this style's
    /// values: a record this style holds alone (its cascade made it) that
    /// CustomProperties.eql calls equal to `from`'s is released and `from`'s
    /// held instead - so elements that declare the same custom properties
    /// hold one record, as a cache hit's would (Blink StyleVariables::
    /// operator== rewrites two equal tries to one pointer; WebKit
    /// deduplicateCustomProperties). Returns how many records it shared.
    pub fn adoptEqualCustom(self: *ComputedStyle, from: *const ComputedStyle) usize {
        return @as(usize, @intFromBool(adoptRecord(&self.custom, from.custom))) + @intFromBool(adoptRecord(&self.custom_own, from.custom_own));
    }

    fn adoptRecord(slot: *?*custom_properties.CustomProperties, from: ?*custom_properties.CustomProperties) bool {
        const mine = slot.* orelse return false;
        const other = from orelse return false;
        if (mine == other or mine.refs != 1) return false;
        if (!interchangeable(?*const custom_properties.CustomProperties, mine, other)) return false;
        other.retain();
        mine.release();
        slot.* = other;
        return true;
    }

    /// A custom property record this style holds alone.
    pub fn customHeldAlone(self: *const ComputedStyle) bool {
        if (self.custom) |c| if (c.refs == 1) return true;
        if (self.custom_own) |c| if (c.refs == 1) return true;
        return false;
    }

    /// The groups this style holds that no other style holds: what it pays
    /// for its values beyond its own header.
    pub fn groupsHeldAlone(self: *const ComputedStyle) usize {
        var alone: usize = 0;
        var it = self.held.iterator(.{});
        while (it.next()) |g| {
            if (Group.of(self.slots[g]).refs == 1) alone += 1;
        }
        return alone;
    }

    /// Every inherited group holds the same values in both styles: the same
    /// group, or groups whose values are identical (`identical`). Blink's
    /// ComputedStyle::InheritedEqual, WebKit's RenderStyle::inheritedEqual
    /// (DataRef: pointer-equal or value-equal). The custom property record
    /// is the caller's to compare.
    pub fn inheritedEqual(self: *const ComputedStyle, other: *const ComputedStyle) bool {
        return self.firstUnidentical(other, .inherited) == null;
    }

    /// inheritedEqual for the non-inherited groups (Blink NonInheritedEqual).
    pub fn nonInheritedEqual(self: *const ComputedStyle, other: *const ComputedStyle) bool {
        return self.firstUnidentical(other, .non_inherited) == null;
    }

    /// The first value, in group order, at which the inherited (or the
    /// non-inherited) groups of the two styles differ: not the same group and
    /// not `identical` values. Null when inheritedEqual (nonInheritedEqual).
    pub fn firstUnidentical(self: *const ComputedStyle, other: *const ComputedStyle, comptime which: enum { inherited, non_inherited }) ?Place {
        inline for (0..groups.count) |g| if (comptime groups.inherited[g] == (which == .inherited)) {
            const a = self.slots[g];
            const b = other.slots[g];
            if (a != b) for (0..groups.lengths[g]) |i| {
                if (!identical(a[i], b[i])) return .{ .group = g, .index = @intCast(i) };
            };
        };
        return null;
    }

    /// Whether the value at `place` is the same in both styles: the same
    /// group, or identical values there.
    pub fn identicalAt(self: *const ComputedStyle, other: *const ComputedStyle, place: Place) bool {
        const a = self.slots[place.group];
        const b = other.slots[place.group];
        return a == b or identical(a[place.index], b[place.index]);
    }

    /// The first stored longhand whose computed value a reader would see
    /// differ (Value.eql), or null when every one is equal: what a
    /// matched-properties cache hit's Debug self-check compares with the
    /// cascade it skipped.
    pub fn firstDifference(self: *const ComputedStyle, other: *const ComputedStyle) ?Longhand {
        for (0..Longhand.count) |i| {
            const l: Longhand = @fromBackingInt(@intCast(i));
            if (l.logical() != null) continue;
            if (!self.get(l).eql(other.get(l))) return l;
        }
        return null;
    }

    /// The first longhand whose value an observer tells apart in the two
    /// styles, observed WITHOUT Value.eql or `interchangeable`: its resolved
    /// value as getComputedStyle serializes it (serializeResolved), and the
    /// resources behind it as the fetch layer reads them (`sameFetch`). The
    /// matched-properties cache's Debug self-check runs it beside
    /// firstDifference, so the predicate adoption shares on is checked by an
    /// observation, not repeated (lane style1 b4: a check through the same
    /// eql could not see that eql folds a url()'s base URL). A longhand whose
    /// values are `identical` (the same bits: the same objects) is skipped:
    /// nothing about it can differ.
    pub fn firstObservableDifference(self: *const ComputedStyle, other: *const ComputedStyle, allocator: Allocator) Allocator.Error!?Longhand {
        var a: std.ArrayList(u8) = .empty;
        defer a.deinit(allocator);
        var b: std.ArrayList(u8) = .empty;
        defer b.deinit(allocator);
        for (0..Longhand.count) |i| {
            const l: Longhand = @fromBackingInt(@intCast(i));
            if (l.logical() != null) continue;
            const x = self.get(l);
            const y = other.get(l);
            if (identical(x, y)) continue;
            a.clearRetainingCapacity();
            b.clearRetainingCapacity();
            try self.serializeResolved(l, &a, allocator);
            try other.serializeResolved(l, &b, allocator);
            if (!std.mem.eql(u8, a.items, b.items)) return l;
            if (!sameFetch(x.resourceUrls(), y.resourceUrls())) return l;
        }
        return null;
    }

    /// The computed value of custom property `name` (case-sensitive), or
    /// null for the guaranteed-invalid value (absent included). Borrowed.
    pub fn customValue(self: *const ComputedStyle, name: []const u8) ?*custom_properties.Text {
        return self.customValueIn(name, self.registered);
    }

    /// customValue with the registrations of `snapshot` - the cascade reads
    /// a parent computed without any (the root's initial parent) this way.
    pub fn customValueIn(self: *const ComputedStyle, name: []const u8, registrations: ?*const registered_properties.Snapshot) ?*custom_properties.Text {
        if (registrations) |snapshot| if (snapshot.find(name)) |registration| {
            // A registered property: its record (the inherited one or this
            // element's own), else its initial value.
            const record = if (registration.inherits) self.custom else self.custom_own;
            if (record) |r| switch (r.lookup(name)) {
                .value => |v| return v,
                .invalid => return null,
                .absent => {},
            };
            return registration.initial;
        };
        const record = self.custom orelse return null;
        return record.get(name);
    }

    /// The custom properties with a value, in code-point order (CSSOM
    /// getComputedStyle lists them after the longhands; integrator Q3):
    /// those either record sets, and the registered ones at a non-null
    /// initial value (Blink ComputedStyle::GetVariableNames unions the
    /// initial data's names and both maps). Borrowed names; the slice is
    /// the caller's.
    pub fn customNames(self: *const ComputedStyle, allocator: Allocator) Allocator.Error![]const []const u8 {
        const snapshot = self.registered orelse {
            const record = self.custom orelse return &.{};
            return record.names(allocator);
        };
        var out: std.ArrayList([]const u8) = .empty;
        errdefer out.deinit(allocator);
        // Candidates: every name either record lists and every registered
        // name with an initial value - sorted, duplicates dropped, each kept
        // when its value is not guaranteed-invalid.
        for ([_]?*custom_properties.CustomProperties{ self.custom, self.custom_own }) |maybe| {
            const record = maybe orelse continue;
            const listed = try record.names(allocator);
            defer allocator.free(listed);
            try out.appendSlice(allocator, listed);
        }
        for (snapshot.entries) |entry| if (entry.initial != null) try out.append(allocator, entry.name);
        std.mem.sort([]const u8, out.items, {}, struct {
            fn lessThan(_: void, a: []const u8, b: []const u8) bool {
                return std.mem.order(u8, a, b) == .lt;
            }
        }.lessThan);
        var kept: usize = 0;
        for (out.items, 0..) |name, i| {
            if (i != 0 and std.mem.eql(u8, name, out.items[i - 1])) continue;
            if (self.customValue(name) == null) continue;
            out.items[kept] = name;
            kept += 1;
        }
        out.shrinkRetainingCapacity(kept);
        return out.toOwnedSlice(allocator);
    }

    pub fn get(self: *const ComputedStyle, l: Longhand) Value {
        const loc = groups.location[@backingInt(self.physical(l))];
        return self.slots[loc.group][loc.index];
    }

    /// `l`, or for a logical longhand the physical one it maps to for this
    /// element's writing mode and direction (CSS Logical 1 §4).
    pub fn physical(self: *const ComputedStyle, l: Longhand) Longhand {
        const lg = l.logical() orelse return l;
        return properties.physicalOf(lg, self.keyword(.writing_mode), self.keyword(.direction));
    }

    /// Store `v` as the computed value of physical longhand `l`, taking the
    /// reference `v` holds (released on error, and when `v` is identical to
    /// the stored value, which then stays shared). Copies `l`'s group first
    /// when this style does not hold it alone.
    pub fn set(self: *ComputedStyle, l: Longhand, v: Value) Allocator.Error!void {
        const loc = groups.location[@backingInt(l)];
        invariant.assert(loc.stored, @src());
        if (identical(self.slots[loc.group][loc.index], v)) return releaseValue(v);
        const slots = self.mutable(loc.group) catch |err| {
            releaseValue(v);
            return err;
        };
        releaseValue(slots[loc.index]);
        slots[loc.index] = v;
    }

    /// Group `g`'s values, writable: held by this style alone, copied first
    /// when shared or initial (copy on write).
    fn mutable(self: *ComputedStyle, g: usize) Allocator.Error![*]Value {
        if (self.held.isSet(g)) {
            const group = Group.of(self.slots[g]);
            if (group.refs == 1) return group.values();
        }
        const fresh = try Group.copy(self.allocator, self.slots[g][0..groups.lengths[g]]);
        // A shared group keeps another holder: dropping this reference
        // cannot free it.
        if (self.held.isSet(g)) Group.of(self.slots[g]).release();
        self.slots[g] = fresh.values();
        self.held.set(g);
        return fresh.values();
    }

    pub fn keyword(self: *const ComputedStyle, l: Longhand) values.Keyword {
        const v = self.get(l);
        return if (v == .keyword) v.keyword else .none;
    }

    pub fn display(self: *const ComputedStyle) values.Display {
        return self.get(.display).display;
    }

    pub fn textTransform(self: *const ComputedStyle) values.TextTransform {
        const v = self.get(.text_transform);
        return if (v == .text_transform) v.text_transform else .{};
    }

    /// Backgrounds 3 §3.3: whether `l` is a border width (physical or
    /// logical) whose same-side border style is none or hidden. Its computed
    /// value keeps the length; its resolved value, and a shorthand built from
    /// resolved values, is zero. A logical slot holds its mapped side's value,
    /// and so does the logical style beside it.
    pub fn undrawnBorderWidth(self: *const ComputedStyle, l: Longhand) bool {
        const side_style: Longhand = switch (l) {
            .border_top_width => .border_top_style,
            .border_right_width => .border_right_style,
            .border_bottom_width => .border_bottom_style,
            .border_left_width => .border_left_style,
            .border_block_start_width => .border_block_start_style,
            .border_block_end_width => .border_block_end_style,
            .border_inline_start_width => .border_inline_start_style,
            .border_inline_end_width => .border_inline_end_style,
            else => return false,
        };
        const k = self.keyword(side_style);
        return k == .none or k == .hidden;
    }

    /// The element's used `color` value (CSS Color 4 §6.4, CSS Color
    /// Adjustment 1 §3.1): in forced colors mode, the forced UA system color
    /// unless computed `color` is already a `<system-color>`; otherwise the
    /// computed `color`. Does not allocate or retain.
    pub fn effectiveCurrentColor(self: *const ComputedStyle) Color {
        const v = self.get(.color);
        const computed = if (v == .color) v.color else Color.black;
        if (!self.flags.in_forced_colors_mode) return computed;
        if (computed.isSystemColor()) return computed;
        const sys = self.flags.forced_color.systemColor();
        return .{ .resolved_system = .{ .rgba = sys.colorIn(self.used_color_scheme, true), .keyword = sys } };
    }

    /// The used color of a color property: currentcolor is the element's
    /// `color` (CSS Color 4 6.4); in forced colors mode, non-system colors
    /// resolve to their forced system colors (CSS Color Adjustment 1 §3.1).
    pub fn usedColor(self: *const ComputedStyle, l: Longhand) values.RgbaColor {
        if (self.flags.in_forced_colors_mode) {
            const current = self.effectiveCurrentColor();
            const current_rgba = current.absolute() orelse values.RgbaColor.black;
            const phys = self.physical(l);
            if (phys == .color) return current_rgba;
            const v = self.get(phys);
            const c = if (v == .color) v.color else Color.black;
            if (c.isSystemColor()) return c.absolute() orelse current_rgba;
            if (phys == .background_color) {
                if (c == .current) return current_rgba;
                const orig = c.absolute() orelse values.RgbaColor.transparent;
                if (orig.a <= 0) return values.RgbaColor.transparent;
                const fg_sys = current.systemKeyword() orelse self.flags.forced_color.systemColor();
                var bg = fg_sys.oppositeBackground().colorIn(self.used_color_scheme, true);
                bg.a = orig.a;
                return bg;
            }
            if (isForcedColorLonghand(phys)) return current_rgba;
        }
        const v = self.get(l);
        const c = if (v == .color) v.color else Color.black;
        return c.absolute() orelse (self.get(.color).color.absolute() orelse values.RgbaColor.black);
    }

    /// Owned used color for CSSOM. Resolve against this element without
    /// reducing the result to an 8-bit physical destination.
    pub fn resolvedColor(self: *const ComputedStyle, l: Longhand, allocator: Allocator) Allocator.Error!Color {
        const value = self.get(l);
        const color = if (value == .color) value.color else Color.current;
        if (self.flags.in_forced_colors_mode) {
            const current = self.effectiveCurrentColor();
            const phys = self.physical(l);
            if (phys == .color) {
                current.retain();
                return current;
            }
            if (color.isSystemColor()) {
                color.retain();
                return color;
            }
            if (phys == .background_color) {
                if (color == .current) {
                    current.retain();
                    return current;
                }
                const resolved = try color.resolveComputed(allocator, .{
                    .scheme = self.used_color_scheme,
                    .current = current,
                    .forced_colors = true,
                });
                defer resolved.release();
                const orig = resolved.absolute() orelse values.RgbaColor.transparent;
                if (orig.a <= 0) return .{ .rgba = values.RgbaColor.transparent };
                const fg_sys = current.systemKeyword() orelse self.flags.forced_color.systemColor();
                var bg = fg_sys.oppositeBackground().colorIn(self.used_color_scheme, true);
                bg.a = orig.a;
                return .{ .rgba = bg };
            }
            if (isForcedColorLonghand(phys)) {
                current.retain();
                return current;
            }
        }
        return color.resolveComputed(allocator, .{
            .scheme = self.used_color_scheme,
            .current = self.effectiveCurrentColor(),
            .forced_colors = self.flags.forced_colors_active,
        });
    }

    /// Owned gap decoration list for CSSOM §9 (Gaps 1 §4): currentcolor
    /// resolved for this receiver, the computed list unchanged.
    pub fn resolvedGapList(self: *const ComputedStyle, l: Longhand, allocator: Allocator) Allocator.Error!Value {
        return @import("gap_decorations.zig").resolveValue(allocator, self.get(l), .{
            .scheme = self.used_color_scheme,
            .current = self.effectiveCurrentColor(),
            .forced_colors = self.flags.forced_colors_active,
        }, self.flags.in_forced_colors_mode);
    }

    /// Owned image aggregate for CSSOM §6.7.2: resolve currentcolor for this
    /// receiver while preserving the inherited computed image (Color4 §15.5).
    pub fn resolvedImageValue(self: *const ComputedStyle, l: Longhand, allocator: Allocator) Allocator.Error!Value {
        return @import("image_values.zig").resolveCurrentColors(allocator, l, self.get(l), .{
            .scheme = self.used_color_scheme,
            .current = self.effectiveCurrentColor(),
            .forced_colors = self.flags.forced_colors_active,
        });
    }

    /// Cascade 5 §3.1 / CSSOM §9: resolve a one-member shorthand through
    /// its longhand first. Q61/probe1026s preserves the wrapper's own spelling
    /// afterward. The text carrier is serialization, never reparsed CSS:
    /// resolved matrices may contain infinity or NaN.
    pub fn serializeResolvedShorthand(self: *const ComputedStyle, s: properties.Shorthand, out: *std.ArrayList(u8), allocator: Allocator) Allocator.Error!bool {
        const longhands = s.longhands();
        if (longhands.len != 1) return false;
        var resolved: std.ArrayList(u8) = .empty;
        defer resolved.deinit(allocator);
        try self.serializeResolved(longhands[0], &resolved, allocator);
        const carrier: Value = if (values.Keyword.parse(resolved.items)) |parsed_keyword|
            Value.kw(parsed_keyword)
        else
            .{ .text = try values.SharedText.create(allocator, resolved.items) };
        defer carrier.release();
        const start = out.items.len;
        if (!try properties.serializeShorthand(s, &.{.{ .value = carrier }}, .computed, out, allocator)) {
            out.shrinkRetainingCapacity(start);
            return false;
        }
        return true;
    }

    /// CSSOM §9 and Positioned Layout 3 §3.3: only an auto inset of an
    /// applicable relatively positioned box can be resolved without geometry.
    /// Its opposite's computed px length is already absolute; percentages and
    /// unresolved calculations remain computed until a layout host supplies them.
    /// Both specified sides stay computed because CSSOM treats them as
    /// over-constrained, regardless of the containing block's writing mode.
    pub fn relativeAutoInset(self: *const ComputedStyle, l: Longhand) ?f64 {
        const opposite: Longhand = switch (l) {
            .top => .bottom,
            .bottom => .top,
            .left => .right,
            .right => .left,
            .inset_block_start => .inset_block_end,
            .inset_block_end => .inset_block_start,
            .inset_inline_start => .inset_inline_end,
            .inset_inline_end => .inset_inline_start,
            else => return null,
        };
        if (self.keyword(l) != .auto or self.keyword(.position) != .relative) return null;
        const box = self.display();
        if (box.box == .none or box.box == .contents) return null;
        if (box.box == .internal and (box.internal == .table_column or box.internal == .table_column_group)) return null;
        const other = self.get(opposite);
        if (other == .keyword and other.keyword == .auto) return 0;
        if (other == .length and other.length.unit == .px) return -other.length.value;
        return null;
    }

    /// CSSOM section 9: the resolved value of `l`, serialized into `out`.
    pub fn serializeResolved(self: *const ComputedStyle, l: Longhand, out: *std.ArrayList(u8), allocator: Allocator) Allocator.Error!void {
        const v = self.get(l);
        // CSSOM 9 "resolved value": for width, height and the margins and
        // paddings of a rendered element ("the resolved value of the display
        // property is not none or contents") it is the used value. A
        // computed calc() whose percentage coefficient is 0 has the used
        // value of its length part against any basis (CSS Values 4 10.10), so
        // it resolves without layout; the computed value is unchanged. (An
        // interpolation from 10px to 100% computes to calc(0% + 10px) at 0:
        // WPT css/css-sizing/animation/width-interpolation.html.)
        if (usedValueProperty(l) and self.box_context != .suppressed) {
            const box = self.display().box;
            if (box != .none and box != .contents) if (zeroPercentLength(v)) |px| {
                try values.appendNumber(px, out, allocator);
                return out.appendSlice(allocator, "px");
            };
        }
        // Sizing 3 §3.2 / Q41: automatic minimums resolve to zero without
        // a generated box; their stored computed value remains auto.
        if ((l == .min_width or l == .min_height) and v.isKeyword(.auto) and
            (self.box_context == .suppressed or self.display().box == .contents))
            return out.appendSlice(allocator, "0px");
        // Transforms 1 §3.2 / Transforms 2 §2.1: only this property's list
        // becomes a matrix. Origins and individual transforms are independent.
        if (l == .transform and v == .transform_list) {
            // Q55 / probe1026q: Chrome and Safari resolve the element's own
            // display:none to none. Ancestor suppression and contents do not
            // enter this guard; the stored computed list remains unchanged.
            if (self.display().box == .none) return out.appendSlice(allocator, "none");
            return v.transform_list.serializeResolved(out, allocator);
        }
        if (l == .transform_origin and v == .transform_origin) {
            const box = self.display().box;
            return v.transform_origin.serializeResolved(self.box_context != .suppressed and box != .none and box != .contents, out, allocator);
        }
        if (l == .perspective_origin and v == .image_position) {
            const box = self.display().box;
            return @import("box_transform_values.zig").serializePerspectiveOrigin(v.image_position, self.box_context != .suppressed and box != .none and box != .contents, out, allocator);
        }
        // Grid 2 §§7.2.6, 9: only the resolved value of an ineligible
        // subgrid becomes none. The computed track object is unchanged.
        if ((l == .grid_template_columns or l == .grid_template_rows) and self.flags.subgrid_ineligible and v == .grid_tracks and v.grid_tracks.subgrid)
            return out.appendSlice(allocator, "none");
        // CSS Text4 §8.2's legacy resolved value: every computed zero is normal.
        if (l == .letter_spacing and v == .length and v.length.value == 0)
            return out.appendSlice(allocator, "normal");
        if (l == .animation_duration) return @import("animation_values.zig").serializeDurationResolved(v, self.get(.animation_timeline), out, allocator);
        if (l == .caret_color) return @import("ui_values.zig").serializeCaretResolved(v, .{
            .scheme = self.used_color_scheme,
            .current = self.effectiveCurrentColor(),
            .forced_colors = self.flags.forced_colors_active,
        }, self.flags.in_forced_colors_mode, out, allocator);
        // Scrollbars 1 §3: "two computed colors", each resolved for this
        // receiver as a color property's (CSSOM §9).
        if (l == .scrollbar_color and v == .text_values) {
            const current = self.effectiveCurrentColor();
            for (v.text_values.items, 0..) |item, i| {
                if (i > 0) try out.append(allocator, ' ');
                const color: Color = if (item == .color) item.color else .current;
                const resolved = try color.resolveComputed(allocator, .{
                    .scheme = self.used_color_scheme,
                    .current = current,
                    .forced_colors = self.flags.forced_colors_active,
                });
                defer resolved.release();
                try resolved.serializeComputed(out, allocator);
            }
            return;
        }
        // Backgrounds 3 §3.3: a side whose style is none or hidden keeps its
        // computed width (inherit passes it on) but resolves to zero.
        if (self.undrawnBorderWidth(l)) return out.appendSlice(allocator, "0px");
        if (v == .gap_list) return @import("gap_decorations.zig").serializeResolved(l, v.gap_list, .{
            .scheme = self.used_color_scheme,
            .current = self.effectiveCurrentColor(),
            .forced_colors = self.flags.forced_colors_active,
        }, self.flags.in_forced_colors_mode, out, allocator);
        if (self.relativeAutoInset(l)) |inset| {
            try values.appendNumber(inset, out, allocator);
            return out.appendSlice(allocator, "px");
        }
        if (v == .color) {
            const color = try self.resolvedColor(l, allocator);
            defer color.release();
            return color.serializeComputed(out, allocator);
        }
        // Q119/Q120: resolved size lists repeat against this receiver's images.
        if (l == .background_size) return @import("background_values.zig").serializeComputedSize(v, @import("image_layers.zig").count(self.get(.background_image)), out, allocator);
        if (v == .image or v == .layers or v == .content) {
            const resolved = try self.resolvedImageValue(l, allocator);
            defer resolved.release();
            return @import("resolved_urls.zig").serialize(l, resolved, out, allocator);
        }
        switch (properties.Longhand.info(l).grammar) {
            .shape_outside => if (l == .shape_outside and v == .shape and v.shape.data == .path)
                return @import("box_shape_values.zig").serializeResolved(v.shape, out, allocator),
            .paint => return @import("svg_paint.zig").serializeResolved(v, self.effectiveCurrentColor(), self.flags.in_forced_colors_mode, out, allocator),
            .filter => if (v == .filter) return v.filter.serializeResolved(self.effectiveCurrentColor(), out, allocator),
            .box_shadow => if (v == .box_shadow) return v.box_shadow.serializeResolved(self.effectiveCurrentColor(), out, allocator),
            .text_shadow => if (v == .text_shadow) return v.text_shadow.serialize(self.effectiveCurrentColor(), out, allocator),
            // "line-height: the resolved value is normal if the computed
            // value is normal, or the used value otherwise." A number's
            // used value is that many times the font size.
            .line_height => if (v == .number) {
                const size = self.get(.font_size).length.value;
                try values.appendNumber(v.number * size, out, allocator);
                return out.appendSlice(allocator, "px");
            },
            else => {},
        }
        try @import("resolved_urls.zig").serialize(l, v, out, allocator);
    }
};

/// Every longhand's initial value, as computed.
pub const initial_values: [Longhand.count]Value = blk: {
    @setEvalBranchQuota(100_000);
    var out: [Longhand.count]Value = undefined;
    for (0..Longhand.count) |i| {
        const l: Longhand = @fromBackingInt(@intCast(i));
        out[i] = initialComputed(l);
    }
    break :blk out;
};

/// A longhand's initial value, computed: the keyword lengths of borders
/// and font-size made absolute.
pub fn initialComputed(l: Longhand) Value {
    return switch (l) {
        .justify_items => .{ .alignment = .{ .position = .normal } },
        // Backgrounds 3 §3.3: initial `medium`, computed as an absolute
        // length whatever the style (the browsers' medium is 3px); only the
        // resolved value of an undrawn side is zero (serializeResolved).
        .border_top_width, .border_right_width, .border_bottom_width, .border_left_width, .border_block_start_width, .border_block_end_width, .border_inline_start_width, .border_inline_end_width => Value.px(3),
        .outline_width, .column_rule_width, .row_rule_width => Value.px(3),
        .font_size => Value.px(16),
        .font_weight => .{ .number = 400 },
        // CSS Fonts 4 §2.3: font-width's initial normal computes to 100%.
        .font_width => .{ .length = values.Length.percent(100) },
        .letter_spacing => Value.px(0),
        .word_spacing => Value.px(0),
        // CanvasText with no element to take a color scheme from: the UA
        // default's (light). The cascade resolves it per element.
        .color => .{ .color = .{ .rgba = values.RgbaColor.black } },
        .background_color => .{ .color = .{ .rgba = values.RgbaColor.transparent } },
        else => l.info().initial,
    };
}

test "initial values compute" {
    const style = try ComputedStyle.initial(std.testing.allocator);
    defer style.destroy();
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(std.testing.allocator);
    try style.serializeResolved(.display, &out, std.testing.allocator);
    try std.testing.expectEqualStrings("inline", out.items);
    out.clearRetainingCapacity();
    try style.serializeResolved(.border_top_color, &out, std.testing.allocator);
    try std.testing.expectEqualStrings("rgb(0, 0, 0)", out.items);
    out.clearRetainingCapacity();
    try style.serializeResolved(.background_color, &out, std.testing.allocator);
    try std.testing.expectEqualStrings("rgba(0, 0, 0, 0)", out.items);
    out.clearRetainingCapacity();
    try style.serializeResolved(.border_left_width, &out, std.testing.allocator);
    try std.testing.expectEqualStrings("0px", out.items);
    out.clearRetainingCapacity();
    try style.serializeResolved(.font_family, &out, std.testing.allocator);
    try std.testing.expectEqualStrings("serif", out.items);
}

/// Physical color longhands whose non-system values are forced to the
/// element's forced used `color` in forced colors mode (CSS Color Adjustment 1
/// §3.1). `color` and `background-color` are handled explicitly; `accent-color`
/// and `scrollbar-color` are adjusted at computed-value time.
fn isForcedColorLonghand(phys: Longhand) bool {
    return switch (phys) {
        .border_top_color,
        .border_right_color,
        .border_bottom_color,
        .border_left_color,
        .outline_color,
        .column_rule_color,
        .row_rule_color,
        .text_decoration_color,
        .text_emphasis_color,
        .fill,
        .stroke,
        .flood_color,
        .lighting_color,
        .stop_color,
        ._webkit_text_fill_color,
        ._webkit_text_stroke_color,
        => true,
        else => false,
    };
}

/// CSSOM 9's properties whose resolved value is the used value for a
/// rendered element (the insets have their own positioned rules).
fn usedValueProperty(l: Longhand) bool {
    return switch (l) {
        .width, .height, .block_size, .inline_size => true,
        .margin_top, .margin_right, .margin_bottom, .margin_left => true,
        .margin_block_start, .margin_block_end, .margin_inline_start, .margin_inline_end => true,
        .padding_top, .padding_right, .padding_bottom, .padding_left => true,
        .padding_block_start, .padding_block_end, .padding_inline_start, .padding_inline_end => true,
        else => false,
    };
}

/// The px length of a computed calc() that sums a 0% term and px lengths
/// (CSS Values 4 10.10: such a percentage contributes 0 against any basis);
/// null for any other value.
fn zeroPercentLength(v: Value) ?f64 {
    if (v != .calculation) return null;
    const root = v.calculation.root;
    if (root.tag != .sum) return null;
    var px: f64 = 0;
    var zero_percent = false;
    for (root.children) |child| {
        if (child.tag != .numeric) return null;
        switch (child.numeric.unit) {
            .percent => {
                if (child.numeric.value != 0) return null;
                zero_percent = true;
            },
            .px => px += child.numeric.value,
            else => return null,
        }
    }
    return if (zero_percent) px else null;
}
