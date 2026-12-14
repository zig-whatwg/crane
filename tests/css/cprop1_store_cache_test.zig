//! GH #426: the custom-property store cache (css/custom_store_cache.zig) at
//! the cascade's level - what a hit hands out, what never enters, how the
//! cache forgets, and the restated-value skip (1e). Every cascade below that
//! carries a store is also checked against the full cascade by the Debug
//! self-check on each hit (cascade.storeCheck).
const std = @import("std");
const css = @import("css");
const testing = std.testing;
const Allocator = std.mem.Allocator;
const cascade_mod = css.cascade;
const ComputedStyle = css.computed_style.ComputedStyle;
const DeclarationBlock = css.declarations.DeclarationBlock;
const StoreCache = css.custom_store_cache.StoreCache;

fn block(text: []const u8) !DeclarationBlock {
    return DeclarationBlock.parse(.{ .allocator = testing.allocator }, text);
}

fn rootStyle(b: *const DeclarationBlock) !*ComputedStyle {
    return cascade_mod.cascade(.{ .allocator = testing.allocator, .parent = null, .is_root = true }, &.{.{ .block = b, .source = .{ .origin = .author } }});
}

/// The cascade of `blocks` under `parent` with the store (generation
/// `generation`), recording dependencies as the style engine does.
fn child(store: *StoreCache, generation: u64, parent: *const ComputedStyle, blocks: []const cascade_mod.Matched) !*ComputedStyle {
    var deps: cascade_mod.Dependencies = .{};
    return cascade_mod.cascade(.{
        .allocator = testing.allocator,
        .parent = parent,
        .dependencies = &deps,
        .custom_store = .{ .cache = store, .generation = generation },
    }, blocks);
}

fn value(style: *const ComputedStyle, name: []const u8) []const u8 {
    const text = style.customValue(name) orelse return "<invalid>";
    return text.bytes;
}

test "the second element with the same parent records and custom blocks takes the first's records; another parent record misses" {
    var store = StoreCache.init(testing.allocator);
    defer store.deinit();
    var root_block = try block("--base: 2px; --other: x");
    defer root_block.deinit();
    const root = try rootStyle(&root_block);
    defer root.destroy();
    var rule = try block("--a: calc(var(--base) * 3); --b: plain");
    defer rule.deinit();
    var plain = try block("margin-left: 3px");
    defer plain.deinit();
    const blocks: []const cascade_mod.Matched = &.{
        .{ .block = &rule, .source = .{ .origin = .author, .order = 1 } },
        .{ .block = &plain, .source = .{ .origin = .author, .order = 2 } },
    };
    const first = try child(&store, 1, root, blocks);
    defer first.destroy();
    try testing.expectEqual(@as(u32, 1), store.lookups);
    try testing.expectEqual(@as(u32, 0), store.hits);
    try testing.expectEqual(@as(u32, 1), store.added);
    // A block without custom properties is not part of the key: another
    // ordinary block still hits.
    var other_plain = try block("margin-left: 9px");
    defer other_plain.deinit();
    const second = try child(&store, 1, root, &.{
        .{ .block = &rule, .source = .{ .origin = .author, .order = 1 } },
        .{ .block = &other_plain, .source = .{ .origin = .author, .order = 5 } },
    });
    defer second.destroy();
    try testing.expectEqual(@as(u32, 1), store.hits);
    try testing.expect(second.custom == first.custom);
    try testing.expectEqualStrings("calc(2px * 3)", value(second, "--a"));
    try testing.expectEqualStrings("plain", value(second, "--b"));
    try testing.expectEqualStrings("x", value(second, "--other"));
    // The hit's longhands read its records: margin-left is its own block's.
    // Under a parent whose record differs, the key differs.
    var root2_block = try block("--base: 5px; --other: x");
    defer root2_block.deinit();
    const root2 = try rootStyle(&root2_block);
    defer root2.destroy();
    const third = try child(&store, 1, root2, blocks);
    defer third.destroy();
    try testing.expectEqual(@as(u32, 1), store.hits);
    try testing.expectEqualStrings("calc(5px * 3)", value(third, "--a"));
}

test "a hit's longhands substitute its own records from the first longhand: font-size and color through var()" {
    var store = StoreCache.init(testing.allocator);
    defer store.deinit();
    var root_block = try block("--size: 10px");
    defer root_block.deinit();
    const root = try rootStyle(&root_block);
    defer root.destroy();
    var rule = try block("--size: 30px; --fg: rgb(1, 2, 3); font-size: var(--size); color: var(--fg); width: calc(var(--size) * 2)");
    defer rule.deinit();
    const blocks: []const cascade_mod.Matched = &.{.{ .block = &rule, .source = .{ .origin = .author } }};
    const first = try child(&store, 1, root, blocks);
    defer first.destroy();
    const second = try child(&store, 1, root, blocks);
    defer second.destroy();
    try testing.expectEqual(@as(u32, 1), store.hits);
    for ([_]*const ComputedStyle{ first, second }) |s| {
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(testing.allocator);
        try s.serializeResolved(.font_size, &out, testing.allocator);
        try testing.expectEqualStrings("30px", out.items);
        out.clearRetainingCapacity();
        try s.serializeResolved(.color, &out, testing.allocator);
        try testing.expectEqualStrings("rgb(1, 2, 3)", out.items);
        out.clearRetainingCapacity();
        try s.serializeResolved(.width, &out, testing.allocator);
        try testing.expectEqualStrings("60px", out.items);
    }
}

test "a resolution that read the element's own inputs or a typed registration never enters" {
    var store = StoreCache.init(testing.allocator);
    defer store.deinit();
    var root_block = try block("--k: 1");
    defer root_block.deinit();
    const root = try rootStyle(&root_block);
    defer root.destroy();
    const texts = [_][]const u8{
        "--a: if(style(--k: 1): yes; else: no)",
        "--a: random-item(--r, a, b, c)",
        "--a: attr(data-x)",
        "--a: var(--missing, attr(data-x))",
    };
    for (texts) |text| {
        var rule = try block(text);
        defer rule.deinit();
        const blocks: []const cascade_mod.Matched = &.{.{ .block = &rule, .source = .{ .origin = .author } }};
        const a = try child(&store, 1, root, blocks);
        defer a.destroy();
        const b = try child(&store, 1, root, blocks);
        defer b.destroy();
    }
    try testing.expectEqual(@as(u32, 0), store.added);
    try testing.expectEqual(@as(u32, 0), store.hits);
    // env() reads the document's environment, whose changes move the
    // generation: it enters.
    var env_rule = try block("--a: env(safe-area-inset-top, 4px)");
    defer env_rule.deinit();
    const env_blocks: []const cascade_mod.Matched = &.{.{ .block = &env_rule, .source = .{ .origin = .author } }};
    const e1 = try child(&store, 1, root, env_blocks);
    defer e1.destroy();
    const e2 = try child(&store, 1, root, env_blocks);
    defer e2.destroy();
    try testing.expectEqual(@as(u32, 1), store.added);
    try testing.expectEqual(@as(u32, 1), store.hits);
}

test "a style attribute's custom block is never looked up; the root never is" {
    var store = StoreCache.init(testing.allocator);
    defer store.deinit();
    var root_block = try block("--a: 1");
    defer root_block.deinit();
    var deps: cascade_mod.Dependencies = .{};
    const root = try cascade_mod.cascade(.{ .allocator = testing.allocator, .parent = null, .is_root = true, .dependencies = &deps, .custom_store = .{ .cache = &store, .generation = 1 } }, &.{.{ .block = &root_block, .source = .{ .origin = .author } }});
    defer root.destroy();
    try testing.expectEqual(@as(u32, 0), store.lookups);
    var own = try block("--a: 2");
    defer own.deinit();
    const blocks: []const cascade_mod.Matched = &.{.{ .block = &own, .source = .{ .origin = .author, .element_attached = true, .per_element = true } }};
    const a = try child(&store, 1, root, blocks);
    defer a.destroy();
    try testing.expectEqual(@as(u32, 0), store.lookups);
    try testing.expectEqualStrings("2", value(a, "--a"));
}

test "a new generation forgets every entry; the cap evicts the least recently used and holds no reference after deinit" {
    var store = StoreCache.init(testing.allocator);
    defer store.deinit();
    var rule = try block("--a: calc(var(--p) + 1px)");
    defer rule.deinit();
    const blocks: []const cascade_mod.Matched = &.{.{ .block = &rule, .source = .{ .origin = .author } }};
    var parent_block = try block("--p: 1px");
    defer parent_block.deinit();
    const parent = try rootStyle(&parent_block);
    defer parent.destroy();
    const a = try child(&store, 1, parent, blocks);
    defer a.destroy();
    try testing.expectEqual(@as(u16, 1), store.live);
    const b = try child(&store, 2, parent, blocks);
    defer b.destroy();
    try testing.expectEqual(@as(u32, 0), store.hits);
    try testing.expectEqual(@as(u16, 1), store.live);
    // 600 parents with records of their own: the cache keeps at most
    // max_entries and max_bytes, evicting the oldest.
    var i: usize = 0;
    while (i < 600) : (i += 1) {
        var buffer: [32]u8 = undefined;
        var pb = try block(try std.fmt.bufPrint(&buffer, "--p: {d}px", .{i}));
        defer pb.deinit();
        const p = try rootStyle(&pb);
        defer p.destroy();
        const c = try child(&store, 2, p, blocks);
        defer c.destroy();
    }
    try testing.expect(store.live <= StoreCache.max_entries);
    try testing.expect(store.ownBytes() <= StoreCache.max_bytes);
    try testing.expect(store.evictions >= 600 - StoreCache.max_entries);
    try testing.expectEqual(@as(u32, 0), store.hits);
}

test "1e: a declaration that restates the parent's very value makes no state, and the element still computes it" {
    var store = StoreCache.init(testing.allocator);
    defer store.deinit();
    var rule = try block("--plain: same; --other: also; --v: var(--plain)");
    defer rule.deinit();
    const blocks: []const cascade_mod.Matched = &.{.{ .block = &rule, .source = .{ .origin = .author } }};
    const root = try cascade_mod.cascade(.{ .allocator = testing.allocator, .parent = null, .is_root = true }, blocks);
    defer root.destroy();
    const c = try child(&store, 1, root, blocks);
    defer c.destroy();
    // --plain and --other restate the root's Text objects; --v is computed.
    try testing.expectEqual(@as(u32, 2), store.restated);
    try testing.expectEqual(@as(u32, 1), store.resolved);
    try testing.expect(c.custom == root.custom);
    try testing.expectEqualStrings("same", value(c, "--v"));
    // A stronger declaration of the same name on the element is not
    // skipped.
    var strong = try block("--plain: changed");
    defer strong.deinit();
    const d = try child(&store, 1, root, &.{
        .{ .block = &rule, .source = .{ .origin = .author, .order = 1 } },
        .{ .block = &strong, .source = .{ .origin = .author, .order = 2 } },
    });
    defer d.destroy();
    try testing.expectEqualStrings("changed", value(d, "--plain"));
    try testing.expectEqualStrings("changed", value(d, "--v"));
}

test "every custom-declaring block is part of the key, not only the first" {
    var store = StoreCache.init(testing.allocator);
    defer store.deinit();
    var root_block = try block("--r: 0");
    defer root_block.deinit();
    const root = try rootStyle(&root_block);
    defer root.destroy();
    var shared = try block("--a: calc(var(--r) + 1)");
    defer shared.deinit();
    var one = try block("--b: one");
    defer one.deinit();
    var two = try block("--b: two");
    defer two.deinit();
    const first = try child(&store, 1, root, &.{
        .{ .block = &shared, .source = .{ .origin = .author, .order = 1 } },
        .{ .block = &one, .source = .{ .origin = .author, .order = 2 } },
    });
    defer first.destroy();
    const second = try child(&store, 1, root, &.{
        .{ .block = &shared, .source = .{ .origin = .author, .order = 1 } },
        .{ .block = &two, .source = .{ .origin = .author, .order = 2 } },
    });
    defer second.destroy();
    try testing.expectEqual(@as(u32, 0), store.hits);
    try testing.expectEqualStrings("one", value(first, "--b"));
    try testing.expectEqualStrings("two", value(second, "--b"));
    // The same blocks in another order are another key too: equal
    // priorities tie-break on the matched order.
    const swapped = try child(&store, 1, root, &.{
        .{ .block = &two, .source = .{ .origin = .author, .order = 2 } },
        .{ .block = &shared, .source = .{ .origin = .author, .order = 1 } },
    });
    defer swapped.destroy();
    try testing.expectEqual(@as(u32, 0), store.hits);
}

/// The bytes of the records nothing but `store` keeps alive: a record whose
/// every reference comes from the store's entries or from another such
/// record's parent link (a fixpoint over the entries' records and their
/// chains), each counted once - header, entries, and its values' texts.
fn pinnedBytes(store: *const StoreCache) !usize {
    const R = css.custom_properties.CustomProperties;
    var list: std.ArrayList(*R) = .empty;
    defer list.deinit(testing.allocator);
    for (store.slots[0..store.used]) |*e| if (e.in_use) {
        for ([_]?*R{ e.parent_custom, e.parent_own, e.custom, e.custom_own }) |held| {
            var r = held;
            while (r) |rec| : (r = rec.parent) {
                if (std.mem.indexOfScalar(*R, list.items, rec) == null) try list.append(testing.allocator, rec);
            }
        }
    };
    const pinned = try testing.allocator.alloc(bool, list.items.len);
    defer testing.allocator.free(pinned);
    @memset(pinned, true);
    var changed = true;
    while (changed) {
        changed = false;
        for (list.items, 0..) |rec, i| {
            if (!pinned[i]) continue;
            var inside: u32 = store.holds(rec);
            for (list.items, 0..) |other, j| if (pinned[j] and other.parent == rec) {
                inside += 1;
            };
            if (rec.refs > inside) {
                pinned[i] = false;
                changed = true;
            }
        }
    }
    var total: usize = 0;
    for (list.items, 0..) |rec, i| if (pinned[i]) {
        total += @sizeOf(R) + rec.entries.len * @sizeOf(R.Entry);
        for (rec.entries) |e| if (e.value) |v| {
            total += @sizeOf(css.custom_properties.Text) + v.bytes.len;
        };
    };
    return total;
}

test "entries whose records nothing else holds any more never pin more than the cache's bytes" {
    var store = StoreCache.init(testing.allocator);
    defer store.deinit();
    var rule = try block("--changed: x");
    defer rule.deinit();
    const blocks: []const cascade_mod.Matched = &.{.{ .block = &rule, .source = .{ .origin = .author } }};
    // 24 parents with 600 custom properties each (~50 KB a record with its
    // values), each with a child whose record changes one of them - so the
    // child's record chains to its parent's - and then both styles gone: the
    // store is the only holder of each parent's record and each child's.
    var text: std.ArrayList(u8) = .empty;
    defer text.deinit(testing.allocator);
    for (0..24) |i| {
        text.clearRetainingCapacity();
        for (0..600) |k| try text.print(testing.allocator, "--p{d}: value-{d}-{d}; ", .{ k, i, k });
        var parent_block = try block(text.items);
        defer parent_block.deinit();
        const parent = try rootStyle(&parent_block);
        const c = try child(&store, 1, parent, blocks);
        c.destroy();
        parent.destroy();
    }
    const pinned = try pinnedBytes(&store);
    std.debug.print("\nCPROP1 pinned after 24 large parents: {d} bytes, live {d}, own {d}\n", .{ pinned, store.live, store.ownBytes() });
    try testing.expect(pinned + store.ownBytes() <= StoreCache.max_bytes);
}

test "a store whose entries never serve keeps first sightings out, and keeps them again once lookups hit" {
    var store = StoreCache.init(testing.allocator);
    defer store.deinit();
    var rule = try block("--d: calc(var(--i) * 2); --e: var(--d)");
    defer rule.deinit();
    const blocks: []const cascade_mod.Matched = &.{.{ .block = &rule, .source = .{ .origin = .author } }};
    var buffer: [32]u8 = undefined;
    // The lone first sighting's parent, made before the churn and alive
    // through it (GitHub #446). The store keys a lookup by its parent's
    // record ADDRESSES (StoreCache.keyHash), and the first-sighting tags
    // remember those keys: a parent made after the churn could take a churn
    // parent's freed address - whether it does depends on what the tests
    // before this one left in the allocator - and its first sighting would
    // read as that key's second. Alive since before the churn, its records'
    // addresses are no churn parent's. In the engine that reuse is harmless
    // (the tags are advisory: a false second sighting admits one entry and
    // nothing else, and the entry is checked like any other); only this
    // test's exact count depends on it.
    var lone_block = try block("--i: 99999px");
    defer lone_block.deinit();
    const lone = try rootStyle(&lone_block);
    defer lone.destroy();
    // Churn: each child under a parent whose custom property is its own,
    // both gone before the next - every entry dies unserved.
    var i: usize = 0;
    while (i < StoreCache.evidence + 8) : (i += 1) {
        var pb = try block(try std.fmt.bufPrint(&buffer, "--i: {d}px", .{i}));
        defer pb.deinit();
        const parent = try rootStyle(&pb);
        const c = try child(&store, 1, parent, blocks);
        c.destroy();
        parent.destroy();
    }
    try testing.expect(store.second_sighting);
    const added = store.added;
    const skipped = store.skipped;
    // A first sighting now gets no entry.
    const l = try child(&store, 1, lone, blocks);
    l.destroy();
    try testing.expectEqual(added, store.added);
    try testing.expectEqual(skipped + 1, store.skipped);
    // Keys repeat again: one parent, its children looked up again and
    // again - the second sighting gets the entry, the rest hit, and a window
    // of hits turns the rule off.
    var kept_block = try block("--i: 7px");
    defer kept_block.deinit();
    const kept = try rootStyle(&kept_block);
    defer kept.destroy();
    var n: usize = 0;
    while (n < StoreCache.lookup_window + 8) : (n += 1) {
        const c = try child(&store, 1, kept, blocks);
        try testing.expectEqualStrings("calc(7px * 2)", value(c, "--d"));
        c.destroy();
    }
    try testing.expect(!store.second_sighting);
    // And a first sighting gets its entry again.
    var fresh_block = try block("--i: 31px");
    defer fresh_block.deinit();
    const fresh = try rootStyle(&fresh_block);
    defer fresh.destroy();
    const before = store.added;
    const f = try child(&store, 1, fresh, blocks);
    f.destroy();
    try testing.expectEqual(before + 1, store.added);
}
