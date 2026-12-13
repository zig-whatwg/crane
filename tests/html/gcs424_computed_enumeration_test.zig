//! GitHub #424: enumerating a computed style - `for (i < cs.length) cs[i]`
//! - cost O(n) per member when the element had many custom properties, so
//! one element's enumeration was O(n^2): every `length` and every `item(i)`
//! (and the binding's indexed getter, which reads `length` first) built the
//! list of the style's custom-property names again. On a saved nytimes.com
//! copy each element's computed style has 973 names, 529 of them custom
//! properties; an index loop over its 3,984 elements did not finish in 900 s,
//! where by-name reads of the same values took 3.9 s (lane load119).
//!
//! CSSOM 7.2 (getComputedStyle step 5): the declarations are every
//! supported longhand, then - as every browser does
//! (css/cssom/cssstyledeclaration-custom-properties.html) - every custom
//! property with a value. Blink answers `length` and `item(i)` from its
//! fixed list of computable properties plus the style's variable names,
//! which ComputedStyle::GetVariableNames builds once per style and keeps in
//! the style's cached data (core/css/css_computed_style_declaration.cc
//! length()/item(); core/style/computed_style.cc GetVariableNames, at
//! chromium bd2f10e719cc). Crane keeps the list in the declaration object,
//! keyed by the custom-property data it was built from.
//!
//! The cost tests count the bytes the Browser's general memory hands out
//! while a whole computed style is enumerated - work, not wall time - at
//! two sizes: the bytes per enumerated name must not grow with the number
//! of custom properties. The other tests pin what the kept list must still
//! do: follow every change of the element's custom properties, in the same
//! declaration object, and keep the CSSOM order.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const helpers = @import("edges_node_holders_helpers.zig");

/// Counts what the Browser's general memory allocates, forwarding
/// everything to `child`. Atomic: the Browser allocates on more than one
/// thread.
const Counting = struct {
    child: std.mem.Allocator,
    allocations: std.atomic.Value(usize) = .init(0),
    bytes: std.atomic.Value(usize) = .init(0),

    fn allocator(self: *Counting) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &vtable };
    }

    const vtable: std.mem.Allocator.VTable = .{ .alloc = alloc, .resize = resize, .remap = remap, .free = free };

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ret: usize) ?[*]u8 {
        const self: *Counting = @ptrCast(@alignCast(ctx));
        const ptr = self.child.rawAlloc(len, alignment, ret) orelse return null;
        _ = self.allocations.fetchAdd(1, .acq_rel);
        _ = self.bytes.fetchAdd(len, .acq_rel);
        return ptr;
    }

    fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret: usize) bool {
        const self: *Counting = @ptrCast(@alignCast(ctx));
        if (!self.child.rawResize(memory, alignment, new_len, ret)) return false;
        self.grew(memory.len, new_len);
        return true;
    }

    fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret: usize) ?[*]u8 {
        const self: *Counting = @ptrCast(@alignCast(ctx));
        const ptr = self.child.rawRemap(memory, alignment, new_len, ret) orelse return null;
        self.grew(memory.len, new_len);
        return ptr;
    }

    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret: usize) void {
        const self: *Counting = @ptrCast(@alignCast(ctx));
        self.child.rawFree(memory, alignment, ret);
    }

    fn grew(self: *Counting, old_len: usize, new_len: usize) void {
        if (new_len > old_len) _ = self.bytes.fetchAdd(new_len - old_len, .acq_rel);
    }

    const Mark = struct { allocations: usize, bytes: usize };

    fn mark(self: *Counting) Mark {
        return .{ .allocations = self.allocations.load(.acquire), .bytes = self.bytes.load(.acquire) };
    }
};

/// A page whose general memory is `counting`'s (.host: the allocator given
/// to Browser.init, not the Browser's heap).
const Page = struct {
    browser: *browser_mod.Browser,

    fn open(counting: *Counting) !Page {
        const browser = try browser_mod.Browser.init(counting.allocator(), .{ .snapshot_path = "", .general_memory = .host });
        errdefer browser.deinit();
        try browser.navigate("about:blank", .window);
        const page = browser.current_context orelse return error.NoPage;
        try page.loadHTML("<!doctype html><body><div id=t></div></body>", .{ .base_url = "about:blank" });
        return .{ .browser = browser };
    }

    fn close(self: Page) void {
        self.browser.deinit();
    }

    fn run(self: Page, source: []const u8) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        page.runScript(source) catch |err| {
            std.debug.print("script failed: {s}\n", .{source});
            return err;
        };
    }

    /// The completion of `source`, ToString'd, owned by std.testing.allocator.
    fn evaluate(self: Page, source: []const u8) ![]u8 {
        const page = self.browser.current_context orelse return error.NoPage;
        return page.evaluateScriptToString(source, testing.allocator) catch |err| {
            std.debug.print("script failed: {s}\n", .{source});
            return err;
        };
    }

    fn expectString(self: Page, source: []const u8, expected: []const u8) !void {
        const got = try self.evaluate(source);
        defer testing.allocator.free(got);
        if (!std.mem.eql(u8, got, expected)) std.debug.print("{s}\n  expected: {s}\n  got:      {s}\n", .{ source, expected, got });
        try testing.expectEqualStrings(expected, got);
    }
};

/// `custom` custom properties on the root, which the test element inherits.
fn defineRootProperties(page: Page, custom: usize) !void {
    var buffer: [256]u8 = undefined;
    try page.run(try std.fmt.bufPrint(&buffer,
        \\(() => {{
        \\  let rules = '';
        \\  for (let i = 0; i < {d}; i++) rules += '--p' + i + ': v' + i + ';';
        \\  const style = document.createElement('style');
        \\  style.textContent = ':root {{' + rules + '}}';
        \\  document.head.appendChild(style);
        \\}})();
    , .{custom}));
}

const Enumeration = struct {
    /// Names enumerated: every index below `length`.
    names: usize,
    allocations: usize,
    bytes: usize,

    fn bytesPerName(self: Enumeration) usize {
        return self.bytes / @max(self.names, 1);
    }
};

/// Every member of #t's computed style read three ways - `length` before
/// each index, `item(i)` and the indexed getter `cs[i]` - after a first
/// `length` read, counting the general memory's allocations meanwhile.
fn enumerateOnce(counting: *Counting, custom: usize) !Enumeration {
    const page = try Page.open(counting);
    defer page.close();
    try defineRootProperties(page, custom);
    try page.run("globalThis.cs = getComputedStyle(document.getElementById('t')); cs.length;");
    const before = counting.mark();
    const got = try page.evaluate(
        \\(() => {
        \\  let n = 0;
        \\  for (let i = 0; i < cs.length; i++) {
        \\    const a = cs.item(i);
        \\    const b = cs[i];
        \\    if (a !== b || a === '') throw new Error('index ' + i + ': item ' + a + ', indexed ' + b);
        \\    n++;
        \\  }
        \\  return n;
        \\})()
    );
    const after = counting.mark();
    defer testing.allocator.free(got);
    const names = try std.fmt.parseInt(usize, got, 10);
    // Every longhand, then every custom property.
    try testing.expect(names >= custom);
    return .{ .names = names, .allocations = after.allocations - before.allocations, .bytes = after.bytes - before.bytes };
}

fn enumerationCostDoesNotGrowWithCustomProperties() !void {
    var counting: Counting = .{ .child = testing.allocator };
    const small = try enumerateOnce(&counting, 64);
    const large = try enumerateOnce(&counting, 512);
    try testing.expectEqual(small.names + 512 - 64, large.names);
    // Each name read costs what it costs whatever the style holds: the
    // style read, the returned string. A list of the custom names built on
    // every `length` or `item(i)` costs O(n) bytes per read - at main about
    // 10x more per name at 512 custom properties than at 64.
    const ok = large.bytesPerName() <= 2 * small.bytesPerName() + 256;
    if (!ok) std.debug.print(
        "enumerating a computed style: 64 custom properties: {d} names, {d} allocations, {d} bytes ({d} per name); 512: {d} names, {d} allocations, {d} bytes ({d} per name)\n",
        .{ small.names, small.allocations, small.bytes, small.bytesPerName(), large.names, large.allocations, large.bytes, large.bytesPerName() },
    );
    try testing.expect(ok);
}

test "enumerating a computed style costs the same per name with 64 or 512 custom properties (length, item(i), the indexed getter)" {
    try helpers.onFreshThread(enumerationCostDoesNotGrowWithCustomProperties);
}

/// The custom names #t's computed style lists after its longhands, joined
/// by spaces, through `length` and `item(i)` of ONE kept declaration
/// (`globalThis.cs`).
const custom_tail =
    \\(() => {
    \\  const out = [];
    \\  for (let i = 0; i < cs.length; i++) if (cs.item(i).startsWith('--')) out.push(cs.item(i));
    \\  return out.join(' ');
    \\})()
;

fn liveDeclarationFollowsCustomPropertyChanges() !void {
    var counting: Counting = .{ .child = testing.allocator };
    const page = try Page.open(&counting);
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>:root { --b: 1; --d: 2 } .on { --c: 3 } .off { --d: var(--missing) }</style>';
        \\globalThis.t = document.getElementById('t');
        \\globalThis.cs = getComputedStyle(t);
        \\globalThis.base = cs.length;
    );
    // Code-point order, after every longhand.
    try page.expectString(custom_tail, "--b --d");
    try page.expectString("cs[cs.length - 1] + ' ' + cs[cs.length - 2] + ' ' + (cs.length - base)", "--d --b 0");
    // The element's own style attribute, changed in place: a name added,
    // then removed.
    try page.run("t.setAttribute('style', '--a: x');");
    try page.expectString(custom_tail, "--a --b --d");
    try page.expectString("String(cs.length - base)", "1");
    try page.run("t.setAttribute('style', '--a: y');");
    try page.expectString(custom_tail, "--a --b --d");
    try page.run("t.removeAttribute('style');");
    try page.expectString(custom_tail, "--b --d");
    try page.expectString("String(cs.length - base)", "0");
    // A class change that only this element's rules read.
    try page.run("t.className = 'on';");
    try page.expectString(custom_tail, "--b --c --d");
    // The guaranteed-invalid value is not listed.
    try page.run("t.className = 'on off';");
    try page.expectString(custom_tail, "--b --c");
    try page.run("t.className = '';");
    try page.expectString(custom_tail, "--b --d");
    // An inherited change: the root's sheet edited through the CSSOM.
    try page.run("document.styleSheets[0].cssRules[0].style.setProperty('--e', '4');");
    try page.expectString(custom_tail, "--b --d --e");
    // The element leaves the document: no declarations; back in, the list
    // again.
    try page.run("t.remove();");
    try page.expectString("String(cs.length)", "0");
    try page.run("document.body.appendChild(t);");
    try page.expectString(custom_tail, "--b --d --e");
}

test "a kept computed style lists the custom properties the element has now, after each change, in code-point order" {
    try helpers.onFreshThread(liveDeclarationFollowsCustomPropertyChanges);
}

fn registeredPropertiesFollowRegistrations() !void {
    var counting: Counting = .{ .child = testing.allocator };
    const page = try Page.open(&counting);
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>:root { --b: 1 } .own { --own: z }</style>';
        \\globalThis.t = document.getElementById('t');
        \\globalThis.cs = getComputedStyle(t);
    );
    try page.expectString(custom_tail, "--b");
    // A registration with an initial value: listed though nothing sets it
    // (css/cssom/cssstyledeclaration-registered-custom-properties.html).
    try page.run("CSS.registerProperty({ name: '--len', syntax: '<length>', inherits: false, initialValue: '0px' });");
    try page.expectString(custom_tail, "--b --len");
    // A non-inherited universal property with no initial value: listed only
    // where the element's own cascade sets it.
    try page.run("CSS.registerProperty({ name: '--own', syntax: '*', inherits: false });");
    try page.expectString(custom_tail, "--b --len");
    try page.run("t.className = 'own';");
    try page.expectString(custom_tail, "--b --len --own");
    try page.run("t.className = '';");
    try page.expectString(custom_tail, "--b --len");
}

test "a kept computed style follows property registrations and the element's own non-inherited registered properties" {
    try helpers.onFreshThread(registeredPropertiesFollowRegistrations);
}

fn pseudoElementDeclarationFollowsChanges() !void {
    var counting: Counting = .{ .child = testing.allocator };
    const page = try Page.open(&counting);
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>#t::before { content: "x"; --pb: 1 } #t.more::before { --pc: 2 }</style>';
        \\globalThis.t = document.getElementById('t');
        \\globalThis.cs = getComputedStyle(t, '::before');
    );
    try page.expectString(custom_tail, "--pb");
    try page.run("t.className = 'more';");
    try page.expectString(custom_tail, "--pb --pc");
    try page.run("t.className = '';");
    try page.expectString(custom_tail, "--pb");
}

test "a kept ::before computed style follows its custom properties" {
    try helpers.onFreshThread(pseudoElementDeclarationFollowsChanges);
}
