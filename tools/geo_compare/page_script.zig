//! The scripts `collect` evaluates in a page (CDP Runtime.evaluate,
//! awaitPromise and returnByValue), the same text in every engine. They use
//! only what any page can: getBoundingClientRect, getClientRects,
//! getComputedStyle and elementFromPoint - so in Crane they read whatever the
//! compiled-in platform's layout answers (docs/platform-protocol.md 6.9),
//! and score any layout implementation without knowing which.
//!
//! An element's key is its path from the root element, each step the tag
//! and its index among same-tag element siblings (`html/body[0]/div[2]`), a
//! shadow root a `#s` step: the same element has the same key in two
//! engines that built the same tree, and an element one engine lacks shifts
//! only its later same-tag siblings.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// Resolves when the page is ready to read: its load event, its fonts, two
/// animation frames and a short timer (the rendering after load). A page
/// that never gets there resolves at 10 s with "timeout", and is read as it
/// is then.
pub const settle =
    \\new Promise((resolve) => {
    \\  let done = false;
    \\  const finish = (why) => { if (!done) { done = true; resolve(why); } };
    \\  setTimeout(() => finish('timeout'), 10000);
    \\  const after = () => {
    \\    const fonts = document.fonts && document.fonts.ready ? document.fonts.ready : Promise.resolve();
    \\    fonts.then(() => {
    \\      setTimeout(() => finish('frames-timeout'), 1000);
    \\      requestAnimationFrame(() => requestAnimationFrame(() => setTimeout(() => finish(document.readyState), 50)));
    \\    }, () => finish('fonts-failed'));
    \\  };
    \\  if (document.readyState === 'complete') after(); else addEventListener('load', after, { once: true });
    \\})
;

/// Focuses the first element matching `selector` in the document or any
/// open shadow root below it; "focused", "not-found".
pub const focus_function =
    \\((selector) => {
    \\  const find = (root) => {
    \\    const hit = root.querySelector(selector);
    \\    if (hit) return hit;
    \\    for (const e of root.querySelectorAll('*')) if (e.shadowRoot) { const inner = find(e.shadowRoot); if (inner) return inner; }
    \\    return null;
    \\  };
    \\  const e = find(document);
    \\  if (!e) return 'not-found';
    \\  e.focus();
    \\  return 'focused';
    \\})
;

/// Reads the page: called with the probe points (`[[x, y], ...]`, CSS
/// pixels in the viewport) and returns the page record as JSON text
/// (record.zig `Page`).
///
/// - elements: every element in tree order, open shadow trees included,
///   except the testharness results table (#log when testharness.js ran),
///   up to 5,000: key, bounding client rect, client rect count, feature
///   letters (record.zig `features`).
/// - clicks: each clickable element whose first client rect's centre is in
///   the viewport - Puppeteer's click point - and what elementFromPoint
///   answers there, followed into open shadow roots.
/// - probes: what elementFromPoint answers at each given point.
pub const collect_function =
    \\((points) => {
    \\  const MAX = 5000;
    \\  const vw = innerWidth, vh = innerHeight;
    \\  const out = { viewport: [vw, vh, devicePixelRatio], elements: [], clicks: [], probes: [], truncated: false };
    \\  const keys = new Map();
    \\  const r2 = (v) => Math.round(v * 100) / 100;
    \\  const harness = typeof add_completion_callback === 'function';
    \\  const replaced = new Set(['img', 'video', 'canvas', 'iframe', 'embed', 'object', 'input', 'textarea', 'select', 'button', 'svg', 'audio', 'meter', 'progress']);
    \\  const clickable = 'a[href], button, input:not([type=hidden]), select, textarea, label, summary, [role=button], [role=link], [role=checkbox], [onclick], [tabindex]:not([tabindex="-1"])';
    \\  const boxParent = (e) => e.assignedSlot ? e.assignedSlot.parentElement : (e.parentElement || (e.parentNode && e.parentNode.host) || null);
    \\  const features = (e, rects) => {
    \\    const cs = getComputedStyle(e);
    \\    const p = boxParent(e);
    \\    const pd = p ? getComputedStyle(p).display : '';
    \\    const d = cs.display;
    \\    let f = '';
    \\    if (rects === 0) f += 'N';
    \\    if (/^(block|flow-root|list-item)/.test(d)) f += 'B';
    \\    if (d === 'inline') f += 'I';
    \\    if (/^inline-(block|flex|grid|table)/.test(d)) f += 'A';
    \\    if (/flex/.test(pd)) f += 'F';
    \\    if (/flex/.test(d)) f += 'f';
    \\    if (/grid/.test(pd)) f += 'G';
    \\    if (/grid/.test(d)) f += 'g';
    \\    if (/table/.test(d)) f += 't';
    \\    if (cs.position === 'absolute' || cs.position === 'fixed') f += 'P';
    \\    if (cs.position === 'relative' || cs.position === 'sticky') f += 'R';
    \\    if (cs.cssFloat && cs.cssFloat !== 'none') f += 'L';
    \\    if (cs.transform && cs.transform !== 'none') f += 'X';
    \\    if (cs.overflowX !== 'visible' || cs.overflowY !== 'visible') f += 'O';
    \\    if (replaced.has(e.localName)) f += 'E';
    \\    if (cs.writingMode && cs.writingMode !== 'horizontal-tb') f += 'W';
    \\    for (const n of e.childNodes) if (n.nodeType === 3 && /\S/.test(n.data)) { f += 'T'; break; }
    \\    return f;
    \\  };
    \\  const visit = (e, key) => {
    \\    if (harness && e.id === 'log') return;
    \\    if (out.elements.length >= MAX) { out.truncated = true; return; }
    \\    keys.set(e, key);
    \\    const list = e.getClientRects();
    \\    const b = e.getBoundingClientRect();
    \\    out.elements.push({ k: key, r: [r2(b.x), r2(b.y), r2(b.width), r2(b.height)], n: list.length, f: features(e, list.length) });
    \\    if (list.length > 0 && e.matches(clickable)) {
    \\      const first = list[0];
    \\      if (first.width > 0 && first.height > 0) {
    \\        const cx = first.x + first.width / 2, cy = first.y + first.height / 2;
    \\        if (cx >= 0 && cy >= 0 && cx < vw && cy < vh) out.clicks.push({ k: key, p: [r2(cx), r2(cy)] });
    \\      }
    \\    }
    \\    walk(e, key);
    \\    if (e.shadowRoot) walk(e.shadowRoot, key + '/#s');
    \\  };
    \\  const walk = (parent, prefix) => {
    \\    const counts = new Map();
    \\    for (const c of parent.children) {
    \\      const tag = c.localName;
    \\      const i = counts.get(tag) || 0;
    \\      counts.set(tag, i + 1);
    \\      visit(c, prefix + '/' + tag + '[' + i + ']');
    \\    }
    \\  };
    \\  if (document.documentElement) visit(document.documentElement, document.documentElement.localName);
    \\  const hitAt = (x, y) => {
    \\    let h = document.elementFromPoint(x, y);
    \\    while (h && h.shadowRoot) {
    \\      const inner = h.shadowRoot.elementFromPoint(x, y);
    \\      if (!inner || inner === h) break;
    \\      h = inner;
    \\    }
    \\    if (!h) return null;
    \\    return keys.has(h) ? keys.get(h) : '?';
    \\  };
    \\  for (const c of out.clicks) c.h = hitAt(c.p[0], c.p[1]);
    \\  for (const p of points) out.probes.push({ p: [p[0], p[1]], h: hitAt(p[0], p[1]) });
    \\  return JSON.stringify(out);
    \\})
;

/// The expression that reads the page: the collect function called with
/// `points` (a JSON array of [x, y] pairs, already serialized).
pub fn collectExpression(arena: Allocator, points_json: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena, "{s}({s})", .{ collect_function, points_json });
}

/// The expression that focuses `selector`.
pub fn focusExpression(arena: Allocator, selector: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena, "{s}({f})", .{ focus_function, std.json.fmt(selector, .{}) });
}

/// `[[x,y],...]` for the points, as `collectExpression` takes them.
pub fn pointsJson(arena: Allocator, points: []const [2]f64) ![]const u8 {
    var out: std.Io.Writer.Allocating = .init(arena);
    try out.writer.writeByte('[');
    for (points, 0..) |p, i| {
        if (i != 0) try out.writer.writeByte(',');
        try out.writer.print("[{d},{d}]", .{ p[0], p[1] });
    }
    try out.writer.writeByte(']');
    return out.written();
}

const testing = std.testing;

test "the collect expression calls the function with the points; the focus expression quotes its selector as JSON" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const points = try pointsJson(arena, &.{ .{ 10, 20.5 }, .{ 0, 719.25 } });
    try testing.expectEqualStrings("[[10,20.5],[0,719.25]]", points);
    const expr = try collectExpression(arena, points);
    try testing.expect(std.mem.startsWith(u8, expr, "((points) => {"));
    try testing.expect(std.mem.endsWith(u8, expr, "})([[10,20.5],[0,719.25]])"));
    try testing.expectEqualStrings("[]", try pointsJson(arena, &.{}));
    const focus = try focusExpression(arena, ".new-todo, #new-\"todo\"");
    try testing.expect(std.mem.endsWith(u8, focus, "})(\".new-todo, #new-\\\"todo\\\"\")"));
}
