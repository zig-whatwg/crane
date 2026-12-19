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
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const css = dom.style.css;
const interfaces = @import("interfaces");
const browser_mod = @import("browser");
const helpers = @import("edges_node_holders_helpers.zig");
const loop_settle = @import("loop_settle.zig");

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

    fn open(allocator: std.mem.Allocator) !Page {
        const browser = try browser_mod.Browser.init(allocator, .{ .snapshot_path = "", .general_memory = .host, .enable_test_utils = true });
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

    /// The platform object `source` evaluates to; script keeps it alive (a
    /// global names it).
    fn instance(self: Page, source: []const u8) !*runtime.Instance {
        const held = try self.browser.evaluateScript(source);
        defer held.release();
        const realm = self.browser.getRealm() orelse return error.NoRealm;
        return engine.convertToPlatformObject(realm, held.borrow()) orelse error.NotAPlatformObject;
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
    const page = try Page.open(counting.allocator());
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
    const page = try Page.open(counting.allocator());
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
    const page = try Page.open(counting.allocator());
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
    const page = try Page.open(counting.allocator());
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

const CustomProperties = css.custom_properties.CustomProperties;

/// The inherited custom-property record of `element`'s computed style,
/// with a reference of the test's own (released by the caller), so its
/// count can be read after the style lets it go.
fn recordOf(element: *runtime.Instance) !*CustomProperties {
    const held = (try dom.style.computedStyle(element, null)) orelse return error.NoComputedStyle;
    defer held.release();
    const record = held.style.custom orelse return error.NoCustomProperties;
    record.retain();
    return record;
}

/// Fails the allocation `index` places after `arm` on the arming thread,
/// once, and serves every other allocation from `child` (lane load119: a
/// FailingAllocator fails every allocation from its index on, so it never
/// tests a failure that a later allocation outlives).
const FailOnce = struct {
    child: std.mem.Allocator,
    /// Set (release) after `thread` and `left`; other threads only read it.
    armed: std.atomic.Value(bool) = .init(false),
    thread: std.Thread.Id = 0,
    left: usize = 0,
    induced: bool = false,

    fn allocator(self: *FailOnce) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &vtable };
    }

    const vtable: std.mem.Allocator.VTable = .{ .alloc = alloc, .resize = resize, .remap = remap, .free = free };

    fn arm(self: *FailOnce, index: usize) void {
        self.thread = std.Thread.getCurrentId();
        self.left = index;
        self.induced = false;
        self.armed.store(true, .release);
    }

    /// Whether the failure happened; disarmed either way.
    fn disarm(self: *FailOnce) bool {
        self.armed.store(false, .release);
        return self.induced;
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ret: usize) ?[*]u8 {
        const self: *FailOnce = @ptrCast(@alignCast(ctx));
        if (self.armed.load(.acquire) and std.Thread.getCurrentId() == self.thread) {
            if (self.left == 0) {
                self.armed.store(false, .release);
                self.induced = true;
                return null;
            }
            self.left -= 1;
        }
        return self.child.rawAlloc(len, alignment, ret);
    }

    fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret: usize) bool {
        const self: *FailOnce = @ptrCast(@alignCast(ctx));
        return self.child.rawResize(memory, alignment, new_len, ret);
    }

    fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret: usize) ?[*]u8 {
        const self: *FailOnce = @ptrCast(@alignCast(ctx));
        return self.child.rawRemap(memory, alignment, new_len, ret);
    }

    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret: usize) void {
        const self: *FailOnce = @ptrCast(@alignCast(ctx));
        self.child.rawFree(memory, alignment, ret);
    }
};

/// A page whose #t inherits 100 custom properties from the root, with a
/// computed style of #t kept in `cs` and read once.
fn openKeptDeclaration(allocator: std.mem.Allocator) !Page {
    const page = try Page.open(allocator);
    errdefer page.close();
    try defineRootProperties(page, 100);
    try page.run(
        \\globalThis.t = document.getElementById('t');
        \\(() => { globalThis.cs = getComputedStyle(t); cs.length; })();
    );
    return page;
}

/// #t's own `--own: <i>`, resolved through the kept declaration without a
/// read of its names (getPropertyValue): #t's style now has a new record,
/// which the declaration does not hold yet.
fn giveOwnRecord(page: Page, i: usize) !void {
    var buffer: [128]u8 = undefined;
    try page.run(try std.fmt.bufPrint(&buffer, "t.setAttribute('style', '--own: {d}'); if (cs.getPropertyValue('--own') !== '{d}') throw new Error('--own');", .{ i, i }));
}

fn keptDeclarationHoldsOneSetOfReferences() !void {
    const page = try openKeptDeclaration(testing.allocator);
    defer page.close();
    var kept: std.ArrayList(*CustomProperties) = .empty;
    defer {
        for (kept.items) |record| record.release();
        kept.deinit(testing.allocator);
    }
    const element = try page.instance("t");
    const declaration = try page.instance("cs");
    const expected_length: u32 = css.properties.Longhand.count + 101;
    // #t sets no custom property: it shares the root's record, on which the
    // first read took one reference.
    var previous = try recordOf(element);
    try kept.append(testing.allocator, previous);
    for (0..40) |i| {
        try giveOwnRecord(page, i);
        const current = try recordOf(element);
        try kept.append(testing.allocator, current);
        try testing.expect(current != previous);
        const previous_before = previous.refs;
        const current_before = current.refs;
        // Only the declaration's read runs between the counts: it gives
        // back its one reference on the record it held and takes one on
        // the new one.
        try testing.expectEqual(expected_length, try interfaces.CSSStyleDeclaration.get_length(declaration));
        try testing.expectEqual(previous_before - 1, previous.refs);
        try testing.expectEqual(current_before + 1, current.refs);
        // Reads of the same style take nothing more.
        try testing.expectEqual(expected_length, try interfaces.CSSStyleDeclaration.get_length(declaration));
        try testing.expectEqual(current_before + 1, current.refs);
        previous = current;
    }
    // Collected, the declaration gives back the last one.
    const last_before = previous.refs;
    try page.run("delete globalThis.cs; TestUtils.gc(); TestUtils.gc();");
    try loop_settle.settle(page.browser);
    try testing.expectEqual(last_before - 1, previous.refs);
}

test "a kept computed style holds one reference on the custom-property record it listed, moves it when the record changes, and gives it back when collected" {
    try helpers.onFreshThread(keptDeclarationHoldsOneSetOfReferences);
}

fn eachAllocationFailureKeepsTheReferences() !void {
    var fail: FailOnce = .{ .child = testing.allocator };
    const page = try openKeptDeclaration(fail.allocator());
    defer page.close();
    var kept: std.ArrayList(*CustomProperties) = .empty;
    defer {
        for (kept.items) |record| record.release();
        kept.deinit(testing.allocator);
    }
    const element = try page.instance("t");
    const declaration = try page.instance("cs");
    const expected_length: u32 = css.properties.Longhand.count + 101;
    var previous = try recordOf(element);
    try kept.append(testing.allocator, previous);
    var index: usize = 0;
    var failures: usize = 0;
    while (true) : (index += 1) {
        try testing.expect(index < 10_000);
        try giveOwnRecord(page, index);
        const current = try recordOf(element);
        try kept.append(testing.allocator, current);
        const previous_before = previous.refs;
        const current_before = current.refs;
        // The read that builds the list again, its allocation `index`
        // failing.
        fail.arm(index);
        const got = interfaces.CSSStyleDeclaration.get_length(declaration);
        const induced = fail.disarm();
        if (got) |length| {
            try testing.expectEqual(expected_length, length);
            if (!induced) {
                try testing.expectEqual(previous_before - 1, previous.refs);
                try testing.expectEqual(current_before + 1, current.refs);
                // Every allocation the read makes has failed once.
                break;
            }
        } else |err| {
            try testing.expectEqual(error.OutOfMemory, err);
            try testing.expect(induced);
            failures += 1;
            // The declaration still holds what it held, and nothing new.
            try testing.expectEqual(previous_before, previous.refs);
            try testing.expectEqual(current_before, current.refs);
        }
        // The next read is right, and holds the new record alone.
        try testing.expectEqual(expected_length, try interfaces.CSSStyleDeclaration.get_length(declaration));
        try testing.expectEqual(previous_before - 1, previous.refs);
        try testing.expectEqual(current_before + 1, current.refs);
        previous = current;
    }
    // The list build allocates: some index failed the read.
    try testing.expect(failures != 0);
    try page.expectString(custom_tail, "--own " ++ comptime customNamesText(100));
}

/// "--p0 --p1 ... --p<n-1>" in code-point order.
fn customNamesText(comptime n: usize) []const u8 {
    @setEvalBranchQuota(100_000);
    var names: [n][]const u8 = undefined;
    for (0..n) |i| names[i] = std.fmt.comptimePrint("--p{d}", .{i});
    std.mem.sort([]const u8, &names, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.order(u8, a, b) == .lt;
        }
    }.lessThan);
    var text: []const u8 = "";
    for (names, 0..) |name, i| text = text ++ (if (i == 0) "" else " ") ++ name;
    return text;
}

test "an allocation failure at any point of a computed style's list build leaves its references as they were, and the next read builds it" {
    try helpers.onFreshThread(eachAllocationFailureKeepsTheReferences);
}

/// `record.names` against the definition: every name of `universe` (sorted)
/// that `lookup` finds a value for, in that order.
fn expectNamesAsLookupSees(record: *const CustomProperties, universe: []const []const u8) !void {
    const got = try record.names(testing.allocator);
    defer testing.allocator.free(got);
    var expected: std.ArrayList([]const u8) = .empty;
    defer expected.deinit(testing.allocator);
    for (universe) |name| if (record.get(name) != null) try expected.append(testing.allocator, name);
    try testing.expectEqual(expected.items.len, got.len);
    for (expected.items, got) |e, g| try testing.expectEqualStrings(e, g);
}

test "a record's names are the names lookup finds a value for, in code-point order, over chains of every shape" {
    const Text = css.custom_properties.Text;
    // Names whose code-point order is not their numeric order.
    var storage: [48][8]u8 = undefined;
    var universe: [48][]const u8 = undefined;
    for (&universe, &storage, 0..) |*name, *bytes, i| name.* = try std.fmt.bufPrint(bytes, "--{c}{d}", .{ @as(u8, if (i % 3 == 0) 'B' else 'a'), i });
    std.mem.sort([]const u8, &universe, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.order(u8, a, b) == .lt;
        }
    }.lessThan);
    var prng = std.Random.DefaultPrng.init(0x424);
    const random = prng.random();
    for (0..300) |_| {
        var records: std.ArrayList(*CustomProperties) = .empty;
        defer {
            for (records.items) |record| record.release();
            records.deinit(testing.allocator);
        }
        var parent: ?*CustomProperties = null;
        // Up to ten levels: past the chain limit, so records are both
        // referenced and flattened (more or fewer than 8 values of their own).
        for (0..random.intRangeAtMost(usize, 1, 10)) |_| {
            var changes: std.ArrayList(CustomProperties.Entry) = .empty;
            defer {
                for (changes.items) |e| {
                    e.name.release();
                    if (e.value) |v| v.release();
                }
                changes.deinit(testing.allocator);
            }
            const density = random.intRangeAtMost(u8, 0, 4);
            for (universe) |name| {
                if (random.intRangeLessThan(u8, 0, 8) >= density) continue;
                const n = try Text.create(testing.allocator, name);
                errdefer n.release();
                // One in four the guaranteed-invalid value, which hides an
                // inherited one.
                const v: ?*Text = if (random.intRangeLessThan(u8, 0, 4) == 0) null else try Text.create(testing.allocator, "v");
                try changes.append(testing.allocator, .{ .name = n, .value = v });
            }
            const record = try CustomProperties.create(testing.allocator, parent, changes.items);
            try records.append(testing.allocator, record);
            try testing.expect(record.ancestors <= CustomProperties.max_ancestors);
            parent = record;
        }
        try expectNamesAsLookupSees(parent.?, &universe);
    }
}
