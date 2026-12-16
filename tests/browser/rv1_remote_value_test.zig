//! The host API's evaluate results as WebDriver BiDi RemoteValues (GitHub
//! #536; specs/w3c/webdriver-bidi.md "serialize as a remote value"): every
//! production step 6 names - a promise, an error, a regexp and a date with
//! their values, a map and a set with their entries, the slot-only kinds,
//! nodes with their properties and children, a window with its navigable,
//! node lists and HTML collections - and "set internal ids if needed" for an
//! object met twice in one result.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const Context = browser_mod.Context;

/// What an evaluation answered, recorded by its callback.
const Answer = struct {
    done: bool = false,
    kind: ?@FieldType(Browser.EvaluateResult, "kind") = null,
    json: ?[]u8 = null,
    err: ?anyerror = null,

    fn callback(self: *Answer) Browser.EvaluateCallback {
        return .{ .context = self, .done = record };
    }

    fn record(context: *anyopaque, result: anyerror!Browser.EvaluateResult) void {
        const self: *Answer = @ptrCast(@alignCast(context));
        self.done = true;
        if (result) |r| {
            self.kind = r.kind;
            self.json = testing.allocator.dupe(u8, r.json) catch null;
        } else |err| self.err = err;
    }

    fn deinit(self: *Answer) void {
        if (self.json) |json| testing.allocator.free(json);
    }

    fn met(context: *anyopaque) bool {
        const self: *Answer = @ptrCast(@alignCast(context));
        return self.done;
    }
};

/// The host tab Context `tab` names.
fn tabContext(browser: *Browser, tab: Browser.TabId) !*Context {
    for (browser.tabs.items) |ctx| {
        if (ctx.browsing_context) |bc| if (bc.id == tab) return ctx;
    }
    return error.NoSuchTab;
}

/// `source`'s completion value in `tab`, as RemoteValue JSON, compared.
fn expectRemote(browser: *Browser, tab: Browser.TabId, source: []const u8, options: Browser.EvaluateOptions, expected: []const u8) !void {
    var answer: Answer = .{};
    defer answer.deinit();
    browser.evaluateInTab(tab, source, options, answer.callback());
    if (!answer.done) _ = try browser.spinEventLoopUntil(.{ .context = &answer, .met = Answer.met }, 5_000);
    if (answer.err) |err| {
        std.debug.print("{s}\n  failed: {s}\n", .{ source, @errorName(err) });
        return err;
    }
    const got = answer.json orelse return error.NoAnswer;
    if (!std.mem.eql(u8, got, expected)) std.debug.print("{s}\n  expected: {s}\n  got:      {s}\n", .{ source, expected, got });
    try testing.expectEqual(@as(?@FieldType(Browser.EvaluateResult, "kind"), .success), answer.kind);
    try testing.expectEqualStrings(expected, got);
}

fn evaluated(browser: *Browser, tab: Browser.TabId, source: []const u8, options: Browser.EvaluateOptions, answer: *Answer) !void {
    browser.evaluateInTab(tab, source, options, answer.callback());
    if (!answer.done) _ = try browser.spinEventLoopUntil(.{ .context = answer, .met = Answer.met }, 5_000);
    if (answer.err) |err| return err;
}

test "a promise is script.PromiseRemoteValue and an error script.ErrorRemoteValue, an awaited rejection's too" {
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    const tab = try browser.createTab(.{});

    try expectRemote(browser, tab, "Promise.resolve(7)", .{}, "{\"type\":\"promise\"}");
    try expectRemote(browser, tab, "new Error('e')", .{}, "{\"type\":\"error\"}");
    try expectRemote(browser, tab, "new TypeError('e')", .{}, "{\"type\":\"error\"}");
    // WebIDL: a DOMException has [[ErrorData]] (whatwg/webidl#1421).
    try expectRemote(browser, tab, "new DOMException('m', 'AbortError')", .{}, "{\"type\":\"error\"}");
    // An Error nested in an object is one too.
    try expectRemote(browser, tab, "({ e: new RangeError('r') })", .{}, "{\"type\":\"object\",\"value\":[[\"e\",{\"type\":\"error\"}]]}");

    // An awaited rejection: its exception details carry the Error.
    var rejected: Answer = .{};
    defer rejected.deinit();
    try evaluated(browser, tab, "Promise.reject(new Error('rejected'))", .{ .await_promise = true }, &rejected);
    try testing.expectEqual(@as(?@FieldType(Browser.EvaluateResult, "kind"), .exception), rejected.kind);
    if (std.mem.indexOf(u8, rejected.json.?, "\"exception\":{\"type\":\"error\"}") == null) std.debug.print("got: {s}\n", .{rejected.json.?});
    try testing.expect(std.mem.indexOf(u8, rejected.json.?, "\"exception\":{\"type\":\"error\"}") != null);
}

test "the slot-only productions: weakmap, weakset, generator, proxy, typedarray, arraybuffer, function, symbol" {
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    const tab = try browser.createTab(.{});

    try expectRemote(browser, tab, "new WeakMap()", .{}, "{\"type\":\"weakmap\"}");
    try expectRemote(browser, tab, "new WeakSet()", .{}, "{\"type\":\"weakset\"}");
    try expectRemote(browser, tab, "(function* () {})()", .{}, "{\"type\":\"generator\"}");
    try expectRemote(browser, tab, "(async function* () {})()", .{}, "{\"type\":\"generator\"}");
    try expectRemote(browser, tab, "new Proxy({}, {})", .{}, "{\"type\":\"proxy\"}");
    try expectRemote(browser, tab, "new Proxy(function () {}, {})", .{}, "{\"type\":\"proxy\"}");
    try expectRemote(browser, tab, "new Uint8Array(2)", .{}, "{\"type\":\"typedarray\"}");
    try expectRemote(browser, tab, "new Float64Array(1)", .{}, "{\"type\":\"typedarray\"}");
    try expectRemote(browser, tab, "new ArrayBuffer(4)", .{}, "{\"type\":\"arraybuffer\"}");
    try expectRemote(browser, tab, "(() => {})", .{}, "{\"type\":\"function\"}");
    try expectRemote(browser, tab, "Symbol('s')", .{}, "{\"type\":\"symbol\"}");
    // A DataView has none of the slots step 6 names: an object.
    try expectRemote(browser, tab, "new DataView(new ArrayBuffer(1))", .{}, "{\"type\":\"object\",\"value\":[]}");
}

test "a proxy of an array is an array (IsArray), a revoked proxy a proxy" {
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    const tab = try browser.createTab(.{});

    try expectRemote(browser, tab, "new Proxy([1, 'a'], {})", .{}, "{\"type\":\"array\",\"value\":[{\"type\":\"number\",\"value\":1},{\"type\":\"string\",\"value\":\"a\"}]}");
    try expectRemote(browser, tab, "(() => { const r = Proxy.revocable([1], {}); r.revoke(); return r.proxy; })()", .{}, "{\"type\":\"proxy\"}");
}

test "a regexp carries its pattern and flags, a date its ISO string" {
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    const tab = try browser.createTab(.{});

    try expectRemote(browser, tab, "/a+b/gi", .{}, "{\"type\":\"regexp\",\"value\":{\"pattern\":\"a+b\",\"flags\":\"gi\"}}");
    try expectRemote(browser, tab, "new RegExp('x')", .{}, "{\"type\":\"regexp\",\"value\":{\"pattern\":\"x\",\"flags\":\"\"}}");
    try expectRemote(browser, tab, "new Date(0)", .{}, "{\"type\":\"date\",\"value\":\"1970-01-01T00:00:00.000Z\"}");
    try expectRemote(browser, tab, "new Date(-1)", .{}, "{\"type\":\"date\",\"value\":\"1969-12-31T23:59:59.999Z\"}");
    try expectRemote(browser, tab, "new Date(Date.UTC(2026, 11, 16, 13, 45, 6, 789))", .{}, "{\"type\":\"date\",\"value\":\"2026-12-16T13:45:06.789Z\"}");
    try expectRemote(browser, tab, "new Date(Date.UTC(2024, 1, 29))", .{}, "{\"type\":\"date\",\"value\":\"2024-02-29T00:00:00.000Z\"}");
    // Extended years (ECMAScript 21.4.1.32.1), as toISOString gives them.
    try expectRemote(browser, tab, "new Date('+010000-01-01T00:00:00Z')", .{}, "{\"type\":\"date\",\"value\":\"+010000-01-01T00:00:00.000Z\"}");
    try expectRemote(browser, tab, "new Date('-000001-01-01T00:00:00Z')", .{}, "{\"type\":\"date\",\"value\":\"-000001-01-01T00:00:00.000Z\"}");
    try expectRemote(browser, tab, "new Date('0000-03-01T00:00:00Z')", .{}, "{\"type\":\"date\",\"value\":\"0000-03-01T00:00:00.000Z\"}");
    try expectRemote(browser, tab, "new Date(8.64e15)", .{}, "{\"type\":\"date\",\"value\":\"+275760-09-13T00:00:00.000Z\"}");
    try expectRemote(browser, tab, "new Date(-8.64e15)", .{}, "{\"type\":\"date\",\"value\":\"-271821-04-20T00:00:00.000Z\"}");
    // An invalid date: "Invalid Date" (docs/deviations.md; the spec asserts
    // toISOString cannot throw, and it does).
    try expectRemote(browser, tab, "new Date(NaN)", .{}, "{\"type\":\"date\",\"value\":\"Invalid Date\"}");
    // The intrinsic toISOString, not one the page put in its place.
    try expectRemote(browser, tab, "Date.prototype.toISOString = () => 'page'; new Date(0)", .{}, "{\"type\":\"date\",\"value\":\"1970-01-01T00:00:00.000Z\"}");
}

test "a map's entries and a set's values, to the depth asked for" {
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    const tab = try browser.createTab(.{});

    try expectRemote(browser, tab, "new Map([['a', 1], [2, 'b']])", .{}, "{\"type\":\"map\",\"value\":[[\"a\",{\"type\":\"number\",\"value\":1}],[{\"type\":\"number\",\"value\":2},{\"type\":\"string\",\"value\":\"b\"}]]}");
    try expectRemote(browser, tab, "new Set([1, 'x'])", .{}, "{\"type\":\"set\",\"value\":[{\"type\":\"number\",\"value\":1},{\"type\":\"string\",\"value\":\"x\"}]}");
    // maxObjectDepth 0: the type alone; nested past the depth, the same.
    try expectRemote(browser, tab, "new Map([['a', 1]])", .{ .max_depth = 0 }, "{\"type\":\"map\"}");
    try expectRemote(browser, tab, "[new Set([1])]", .{}, "{\"type\":\"array\",\"value\":[{\"type\":\"set\"}]}");
    // CreateMapIterator / CreateSetIterator: a page's own @@iterator is not run.
    try expectRemote(browser, tab, "Map.prototype[Symbol.iterator] = function* () { yield ['page', 0]; }; Map.prototype.entries = Map.prototype[Symbol.iterator]; new Map([['k', true]])", .{}, "{\"type\":\"map\",\"value\":[[\"k\",{\"type\":\"boolean\",\"value\":true}]]}");
}

test "a node carries its properties, attributes, shadow root and, to maxDomDepth, its children" {
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    const tab = try browser.createTab(.{});
    try (try tabContext(browser, tab)).loadHTML("<!doctype html><body><p id=x class='a b'>hi</p></body>", .{ .base_url = "http://example.test/node.html" });
    try browser.runEventLoop(50);

    try expectRemote(browser, tab, "document.getElementById('x')", .{}, "{\"type\":\"node\",\"value\":{\"nodeType\":1,\"localName\":\"p\",\"namespaceURI\":\"http://www.w3.org/1999/xhtml\",\"childNodeCount\":1,\"attributes\":{\"id\":\"x\",\"class\":\"a b\"},\"shadowRoot\":null}}");
    try expectRemote(browser, tab, "document.getElementById('x').firstChild", .{}, "{\"type\":\"node\",\"value\":{\"nodeType\":3,\"nodeValue\":\"hi\",\"childNodeCount\":0}}");
    try expectRemote(browser, tab, "document.getElementById('x').getAttributeNode('id')", .{}, "{\"type\":\"node\",\"value\":{\"nodeType\":2,\"nodeValue\":\"x\",\"localName\":\"id\",\"namespaceURI\":null,\"childNodeCount\":0}}");
    // maxDomDepth 1: the children, each without its own.
    try expectRemote(browser, tab, "document.getElementById('x')", .{ .max_dom_depth = 1 }, "{\"type\":\"node\",\"value\":{\"nodeType\":1,\"localName\":\"p\",\"namespaceURI\":\"http://www.w3.org/1999/xhtml\",\"childNodeCount\":1,\"children\":[{\"type\":\"node\",\"value\":{\"nodeType\":3,\"nodeValue\":\"hi\",\"childNodeCount\":0}}],\"attributes\":{\"id\":\"x\",\"class\":\"a b\"},\"shadowRoot\":null}}");
    // A closed shadow root is the element's shadow root all the same; its
    // children are serialized only when includeShadowTree says so.
    const host_source = "(() => { const h = document.createElement('div'); const r = h.attachShadow({ mode: 'closed' }); r.append(document.createElement('span')); return h; })()";
    try expectRemote(browser, tab, host_source, .{}, "{\"type\":\"node\",\"value\":{\"nodeType\":1,\"localName\":\"div\",\"namespaceURI\":\"http://www.w3.org/1999/xhtml\",\"childNodeCount\":0,\"attributes\":{},\"shadowRoot\":{\"type\":\"node\",\"value\":{\"nodeType\":11,\"childNodeCount\":1,\"mode\":\"closed\"}}}}");
    try expectRemote(browser, tab, host_source, .{ .max_dom_depth = 1, .include_shadow_tree = .open }, "{\"type\":\"node\",\"value\":{\"nodeType\":1,\"localName\":\"div\",\"namespaceURI\":\"http://www.w3.org/1999/xhtml\",\"childNodeCount\":0,\"children\":[],\"attributes\":{},\"shadowRoot\":{\"type\":\"node\",\"value\":{\"nodeType\":11,\"childNodeCount\":1,\"mode\":\"closed\"}}}}");
    try expectRemote(browser, tab, host_source, .{ .max_dom_depth = 1, .include_shadow_tree = .all }, "{\"type\":\"node\",\"value\":{\"nodeType\":1,\"localName\":\"div\",\"namespaceURI\":\"http://www.w3.org/1999/xhtml\",\"childNodeCount\":0,\"children\":[],\"attributes\":{},\"shadowRoot\":{\"type\":\"node\",\"value\":{\"nodeType\":11,\"childNodeCount\":1,\"children\":[{\"type\":\"node\",\"value\":{\"nodeType\":1,\"localName\":\"span\",\"namespaceURI\":\"http://www.w3.org/1999/xhtml\",\"childNodeCount\":0,\"attributes\":{},\"shadowRoot\":null}}],\"mode\":\"closed\"}}}}");
    // A node list and an HTML collection are array-likes of nodes.
    try expectRemote(browser, tab, "document.querySelectorAll('p')", .{}, "{\"type\":\"nodelist\",\"value\":[{\"type\":\"node\",\"value\":{\"nodeType\":1,\"localName\":\"p\",\"namespaceURI\":\"http://www.w3.org/1999/xhtml\",\"childNodeCount\":1,\"attributes\":{\"id\":\"x\",\"class\":\"a b\"},\"shadowRoot\":null}}]}");
    try expectRemote(browser, tab, "document.getElementsByTagName('p')", .{ .max_depth = 0 }, "{\"type\":\"htmlcollection\"}");
    // A legacy platform object (V8 represents it behind a Proxy of Crane's
    // own) is never a script's proxy.
    try expectRemote(browser, tab, "document.getElementById('x').attributes", .{}, "{\"type\":\"object\"}");
    // Any other platform object: an object, with no value.
    try expectRemote(browser, tab, "document.getElementById('x').classList", .{}, "{\"type\":\"object\"}");
}

test "a window carries its navigable's id" {
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    const tab = try browser.createTab(.{});
    var expected_buffer: [96]u8 = undefined;
    const expected = try std.fmt.bufPrint(&expected_buffer, "{{\"type\":\"window\",\"value\":{{\"context\":\"{d}\"}}}}", .{tab});
    try expectRemote(browser, tab, "window", .{}, expected);
    try expectRemote(browser, tab, "globalThis", .{}, expected);
}

/// The internalId values in `json`, in order.
fn internalIds(json: []const u8, out: [][]const u8) [][]const u8 {
    var count: usize = 0;
    var rest = json;
    const key = "\"internalId\":\"";
    while (std.mem.indexOf(u8, rest, key)) |at| {
        const start = at + key.len;
        const end = start + (std.mem.indexOfScalar(u8, rest[start..], '"') orelse break);
        out[count] = rest[start..end];
        count += 1;
        rest = rest[end..];
    }
    return out[0..count];
}

fn expectUuid(text: []const u8) !void {
    try testing.expectEqual(@as(usize, 36), text.len);
    for (text, 0..) |c, i| {
        if (i == 8 or i == 13 or i == 18 or i == 23) {
            try testing.expectEqual(@as(u8, '-'), c);
        } else try testing.expect(std.ascii.isHex(c));
    }
}

test "an object met twice in one result carries one internalId, a cycle too; one met once none" {
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    const tab = try browser.createTab(.{});
    var ids_buffer: [8][]const u8 = undefined;

    // Duplicated: both occurrences, no value past the depth.
    var duplicated: Answer = .{};
    defer duplicated.deinit();
    try evaluated(browser, tab, "(() => { const o = {}; return [o, o]; })()", .{}, &duplicated);
    const dup_ids = internalIds(duplicated.json.?, &ids_buffer);
    try testing.expectEqual(@as(usize, 2), dup_ids.len);
    try expectUuid(dup_ids[0]);
    try testing.expectEqualStrings(dup_ids[0], dup_ids[1]);
    var dup_expected_buffer: [256]u8 = undefined;
    const dup_expected = try std.fmt.bufPrint(&dup_expected_buffer, "{{\"type\":\"array\",\"value\":[{{\"type\":\"object\",\"internalId\":\"{s}\"}},{{\"type\":\"object\",\"internalId\":\"{s}\"}}]}}", .{ dup_ids[0], dup_ids[0] });
    try testing.expectEqualStrings(dup_expected, duplicated.json.?);

    // Known: the second occurrence gives no value, even within the depth.
    var deep: Answer = .{};
    defer deep.deinit();
    try evaluated(browser, tab, "(() => { const o = { n: 1 }; return [o, o]; })()", .{ .max_depth = 2 }, &deep);
    const deep_ids = internalIds(deep.json.?, &ids_buffer);
    try testing.expectEqual(@as(usize, 2), deep_ids.len);
    var deep_expected_buffer: [256]u8 = undefined;
    const deep_expected = try std.fmt.bufPrint(&deep_expected_buffer, "{{\"type\":\"array\",\"value\":[{{\"type\":\"object\",\"internalId\":\"{s}\",\"value\":[[\"n\",{{\"type\":\"number\",\"value\":1}}]]}},{{\"type\":\"object\",\"internalId\":\"{s}\"}}]}}", .{ deep_ids[0], deep_ids[0] });
    try testing.expectEqualStrings(deep_expected, deep.json.?);

    // A cycle: the object and its own property.
    var cyclic: Answer = .{};
    defer cyclic.deinit();
    try evaluated(browser, tab, "(() => { const a = {}; a.self = a; return a; })()", .{ .max_depth = 5 }, &cyclic);
    const cyc_ids = internalIds(cyclic.json.?, &ids_buffer);
    try testing.expectEqual(@as(usize, 2), cyc_ids.len);
    try testing.expectEqualStrings(cyc_ids[0], cyc_ids[1]);
    var cyc_expected_buffer: [256]u8 = undefined;
    const cyc_expected = try std.fmt.bufPrint(&cyc_expected_buffer, "{{\"type\":\"object\",\"internalId\":\"{s}\",\"value\":[[\"self\",{{\"type\":\"object\",\"internalId\":\"{s}\"}}]]}}", .{ cyc_ids[0], cyc_ids[0] });
    try testing.expectEqualStrings(cyc_expected, cyclic.json.?);

    // Two objects, each met once: no internalId. Two duplicated objects: two ids.
    try expectRemote(browser, tab, "[{}, {}]", .{}, "{\"type\":\"array\",\"value\":[{\"type\":\"object\"},{\"type\":\"object\"}]}");
    var two: Answer = .{};
    defer two.deinit();
    try evaluated(browser, tab, "(() => { const a = [], b = new Map(); return [a, b, a, b]; })()", .{}, &two);
    const two_ids = internalIds(two.json.?, &ids_buffer);
    try testing.expectEqual(@as(usize, 4), two_ids.len);
    try testing.expectEqualStrings(two_ids[0], two_ids[2]);
    try testing.expectEqualStrings(two_ids[1], two_ids[3]);
    try testing.expect(!std.mem.eql(u8, two_ids[0], two_ids[1]));
    // A node met twice: one id, the second without its value.
    var nodes: Answer = .{};
    defer nodes.deinit();
    try evaluated(browser, tab, "[document.body, document.body]", .{}, &nodes);
    const node_ids = internalIds(nodes.json.?, &ids_buffer);
    try testing.expectEqual(@as(usize, 2), node_ids.len);
    try testing.expectEqualStrings(node_ids[0], node_ids[1]);
    var tail_buffer: [128]u8 = undefined;
    const tail = try std.fmt.bufPrint(&tail_buffer, "}},{{\"type\":\"node\",\"internalId\":\"{s}\"}}]}}", .{node_ids[0]});
    try testing.expect(std.mem.endsWith(u8, nodes.json.?, tail));
}
