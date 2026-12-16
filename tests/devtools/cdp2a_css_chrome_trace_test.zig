//! The CSS domain against Chrome (lane cdp2a, GitHub #504; #47's "each
//! domain has commands and events matching Chrome 157 in a raw-CDP
//! differential"): one page, its CSS commands and the CSS events they cause,
//! each answer and event compared with what Chrome for Testing
//! 157.0.8103.78 sent for the same steps
//! (tests/devtools/fixtures/cdp2a-css-chrome157-trace.txt; the harness and
//! how to record: cdp2a_trace.zig).
//!
//! What the canonical form leaves out, and why:
//! - user-agent rules (origin "user-agent") in matched-rule lists: the UA
//!   style sheet is the style engine's (Crane's is the HTML Standard's
//!   rendering section, Blink's its own html.css), not the CSS domain's; a
//!   pseudo-element entry left with no rule goes with them, on both sides;
//! - in getComputedStyleForNode, every property but `compared_properties`
//!   and custom properties, sorted by name: which properties exist, their
//!   order (Blink's CSSPropertyID order) and layout-dependent resolved
//!   values are the style engine's and the renderer's, measured by WPT;
//! - styleSheetIds, backendNodeIds and frame ids renamed by first
//!   appearance (the browsers' own numbers and tokens);
//! - takeCoverageDelta's `timestamp` (each browser's monotonic clock).

const std = @import("std");
const trace = @import("cdp2a_trace.zig");

test {
    _ = trace;
}

/// The style sheet's text starts on the page's line 0 after `<style id=s1>`
/// (column 40); its line 0 is empty, line 1 `body...`, line 2 the `.a`
/// rule whose declarations run from column 12 to 73.
const html =
    \\<!doctype html><html><head><style id=s1>
    \\body { margin: 0; }
    \\.a, #x > p { color: red; /* padding: 1px; */ margin: 1px 2px !important; }
    \\@media (min-width: 1px) { .a { font-size: 12px; } }
    \\@supports (display: grid) { #x { display: block; } }
    \\@layer base { p { line-height: 2; } }
    \\.a::before { content: 'b'; }
    \\.a:hover { color: blue; }
    \\@keyframes k { from { opacity: 0; } to { opacity: 1; } }
    \\#x { animation-name: k; --v: 3; }
    \\.n { & .m { color: green; } }
    \\@property --p { syntax: '<length>'; inherits: false; initial-value: 0px; }
    \\</style><style id=s3>
    \\@media screen { .m3 { color: red; } }
    \\@supports (color: red) { .m3 { color: red; } }
    \\@container (min-width: 1px) { .m3 { color: red; } }
    \\@scope (.n) { .m3 { color: red; } }
    \\@keyframes k3 { from { color: red; } }
    \\@property --q { syntax: '*'; inherits: true; }
    \\</style></head><body><div id=x><p class=a style="color: purple; --w: 1">t</p><p class=n><span class=m>m</span></p><div id=none style="display: none">h</div></div><font id=f color=red>f</font></body></html>
;

const steps = [_]trace.Step{
    .{ .label = "enable-before-dom", .method = "CSS.enable" },
    .{ .label = "dom-enable", .method = "DOM.enable" },
    .{ .label = "getDocument", .method = "DOM.getDocument", .params = "{\"depth\":0}" },
    .{ .label = "matched-before-enable", .method = "CSS.getMatchedStylesForNode", .params = "{\"nodeId\":$node(p.a)}" },
    .{ .label = "enable", .method = "CSS.enable" },
    .{ .label = "matched-p", .method = "CSS.getMatchedStylesForNode", .params = "{\"nodeId\":$node(p.a)}" },
    .{ .label = "matched-x", .method = "CSS.getMatchedStylesForNode", .params = "{\"nodeId\":$node(#x)}" },
    .{ .label = "matched-nested", .method = "CSS.getMatchedStylesForNode", .params = "{\"nodeId\":$node(span.m)}" },
    .{ .label = "matched-font", .method = "CSS.getMatchedStylesForNode", .params = "{\"nodeId\":$node(#f)}" },
    .{ .label = "inline-p", .method = "CSS.getInlineStylesForNode", .params = "{\"nodeId\":$node(p.a)}" },
    .{ .label = "inline-font", .method = "CSS.getInlineStylesForNode", .params = "{\"nodeId\":$node(#f)}" },
    .{ .label = "computed-none", .method = "CSS.getComputedStyleForNode", .params = "{\"nodeId\":$node(#none)}" },
    .{ .label = "computed-p", .method = "CSS.getComputedStyleForNode", .params = "{\"nodeId\":$node(p.a)}" },
    .{ .label = "text", .method = "CSS.getStyleSheetText", .params = "{\"styleSheetId\":\"$sheetOf(#s1)\"}" },
    .{ .label = "text-unknown", .method = "CSS.getStyleSheetText", .params = "{\"styleSheetId\":\"nope\"}" },
    .{ .label = "media-queries", .method = "CSS.getMediaQueries" },
    .{ .label = "setStyleTexts", .method = "CSS.setStyleTexts", .params = "{\"edits\":[{\"styleSheetId\":\"$sheetOf(#s1)\",\"range\":{\"startLine\":2,\"startColumn\":12,\"endLine\":2,\"endColumn\":73},\"text\":\" color: green; margin: 3px; \"}]}" },
    .{ .label = "setRuleSelector", .method = "CSS.setRuleSelector", .params = "{\"styleSheetId\":\"$sheetOf(#s1)\",\"range\":{\"startLine\":2,\"startColumn\":0,\"endLine\":2,\"endColumn\":10},\"selector\":\".a, #x>p\"}" },
    .{ .label = "addRule", .method = "CSS.addRule", .params = "{\"styleSheetId\":\"$sheetOf(#s1)\",\"ruleText\":\".added { color: teal; }\",\"location\":{\"startLine\":12,\"startColumn\":0,\"endLine\":12,\"endColumn\":0}}" },
    .{ .label = "text-after-edits", .method = "CSS.getStyleSheetText", .params = "{\"styleSheetId\":\"$sheetOf(#s1)\"}" },
    .{ .label = "matched-p-after-edits", .method = "CSS.getMatchedStylesForNode", .params = "{\"nodeId\":$node(p.a)}" },
    .{ .label = "createStyleSheet", .method = "CSS.createStyleSheet", .params = "{\"frameId\":\"$frame\"}", .save = .{ .name = "inspector", .path = "styleSheetId" } },
    .{ .label = "addRule-inspector", .method = "CSS.addRule", .params = "{\"styleSheetId\":\"$saved(inspector)\",\"ruleText\":\"#x { outline-color: red; }\",\"location\":{\"startLine\":0,\"startColumn\":0,\"endLine\":0,\"endColumn\":0}}" },
    .{ .label = "setStyleSheetText-inspector", .method = "CSS.setStyleSheetText", .params = "{\"styleSheetId\":\"$saved(inspector)\",\"text\":\"p { color: orange; }\"}" },
    .{ .label = "text-inspector", .method = "CSS.getStyleSheetText", .params = "{\"styleSheetId\":\"$saved(inspector)\"}" },
    .{ .label = "forcePseudoState", .method = "CSS.forcePseudoState", .params = "{\"nodeId\":$node(p.a),\"forcedPseudoClasses\":[\"hover\"]}" },
    .{ .label = "matched-p-hover", .method = "CSS.getMatchedStylesForNode", .params = "{\"nodeId\":$node(p.a)}" },
    .{ .label = "forcePseudoState-off", .method = "CSS.forcePseudoState", .params = "{\"nodeId\":$node(p.a),\"forcedPseudoClasses\":[]}" },
    .{ .label = "style-added", .method = "script", .params = "const s = document.createElement('style'); s.id = 's2'; s.textContent = '.a { word-spacing: 1px; }'; document.head.append(s);" },
    .{ .label = "style-removed", .method = "script", .params = "document.getElementById('s2').remove();" },
    .{ .label = "adopted", .method = "script", .params = "const c = new CSSStyleSheet(); c.replaceSync('p { tab-size: 4; }'); document.adoptedStyleSheets = [c];" },
    .{ .label = "cssom-insert", .method = "script", .params = "document.getElementById('s1').sheet.insertRule('.cssom { color: red; }', 0);" },
    .{ .label = "text-after-cssom", .method = "CSS.getStyleSheetText", .params = "{\"styleSheetId\":\"$sheetOf(#s1)\"}" },
    .{ .label = "setMediaText", .method = "CSS.setMediaText", .params = "{\"styleSheetId\":\"$sheetOf(#s3)\",\"range\":{\"startLine\":1,\"startColumn\":7,\"endLine\":1,\"endColumn\":13},\"text\":\"print\"}" },
    .{ .label = "setSupportsText", .method = "CSS.setSupportsText", .params = "{\"styleSheetId\":\"$sheetOf(#s3)\",\"range\":{\"startLine\":2,\"startColumn\":10,\"endLine\":2,\"endColumn\":22},\"text\":\"(color: blue)\"}" },
    .{ .label = "setContainerQueryText", .method = "CSS.setContainerQueryText", .params = "{\"styleSheetId\":\"$sheetOf(#s3)\",\"range\":{\"startLine\":3,\"startColumn\":11,\"endLine\":3,\"endColumn\":27},\"text\":\"(min-width: 2px)\"}" },
    .{ .label = "setScopeText", .method = "CSS.setScopeText", .params = "{\"styleSheetId\":\"$sheetOf(#s3)\",\"range\":{\"startLine\":4,\"startColumn\":7,\"endLine\":4,\"endColumn\":11},\"text\":\"(.x)\"}" },
    .{ .label = "setKeyframeKey", .method = "CSS.setKeyframeKey", .params = "{\"styleSheetId\":\"$sheetOf(#s3)\",\"range\":{\"startLine\":5,\"startColumn\":16,\"endLine\":5,\"endColumn\":20},\"keyText\":\"to\"}" },
    .{ .label = "setPropertyRulePropertyName", .method = "CSS.setPropertyRulePropertyName", .params = "{\"styleSheetId\":\"$sheetOf(#s3)\",\"range\":{\"startLine\":6,\"startColumn\":10,\"endLine\":6,\"endColumn\":13},\"propertyName\":\"--r\"}" },
    .{ .label = "text-s3", .method = "CSS.getStyleSheetText", .params = "{\"styleSheetId\":\"$sheetOf(#s3)\"}" },
    .{ .label = "collectClassNames", .method = "CSS.collectClassNames", .params = "{\"styleSheetId\":\"$sheetOf(#s1)\"}" },
    .{ .label = "getLocationForSelector", .method = "CSS.getLocationForSelector", .params = "{\"styleSheetId\":\"$sheetOf(#s1)\",\"selectorText\":\".a::before\"}" },
    .{ .label = "getLonghandProperties", .method = "CSS.getLonghandProperties", .params = "{\"shorthandName\":\"margin\",\"value\":\"1px 2px\"}" },
    .{ .label = "resolveValues", .method = "CSS.resolveValues", .params = "{\"values\":[\"2em\",\"calc(1px + 2px)\"],\"nodeId\":$node(p.a),\"propertyName\":\"word-spacing\"}" },
    .{ .label = "getLayersForNode", .method = "CSS.getLayersForNode", .params = "{\"nodeId\":$node(p.a)}" },
    .{ .label = "getAnimatedStylesForNode", .method = "CSS.getAnimatedStylesForNode", .params = "{\"nodeId\":$node(#x)}" },
    .{ .label = "forceStartingStyle", .method = "CSS.forceStartingStyle", .params = "{\"nodeId\":$node(p.a),\"forced\":true}" },
    .{ .label = "forceStartingStyle-off", .method = "CSS.forceStartingStyle", .params = "{\"nodeId\":$node(p.a),\"forced\":false}" },
    .{ .label = "forcePositionTryOption", .method = "CSS.forcePositionTryOption", .params = "{\"nodeId\":$node(p.a),\"index\":1}" },
    .{ .label = "forcePositionTryOption-negative", .method = "CSS.forcePositionTryOption", .params = "{\"nodeId\":$node(p.a),\"index\":-1}" },
    .{ .label = "setEffectivePropertyValueForNode", .method = "CSS.setEffectivePropertyValueForNode", .params = "{\"nodeId\":$node(p.a),\"propertyName\":\"color\",\"value\":\"maroon\"}" },
    .{ .label = "inline-p-after-effective", .method = "CSS.getInlineStylesForNode", .params = "{\"nodeId\":$node(p.a)}" },
    .{ .label = "startRuleUsageTracking", .method = "CSS.startRuleUsageTracking" },
    .{ .label = "takeCoverageDelta", .method = "CSS.takeCoverageDelta" },
    .{ .label = "stopRuleUsageTracking", .method = "CSS.stopRuleUsageTracking" },
    .{ .label = "setLocalFontsEnabled", .method = "CSS.setLocalFontsEnabled", .params = "{\"enabled\":false}" },
    .{ .label = "trackForNode", .method = "CSS.trackComputedStyleUpdatesForNode", .params = "{\"nodeId\":$node(p.a)}" },
    .{ .label = "trackForNode-change", .method = "script", .params = "document.querySelector('p.a').style.color = 'navy'; getComputedStyle(document.querySelector('p.a')).color; await new Promise((resolve) => setTimeout(resolve, 200));" },
    .{ .label = "trackForNode-off", .method = "CSS.trackComputedStyleUpdatesForNode" },
    .{ .label = "background-colors-none", .method = "CSS.getBackgroundColors", .params = "{\"nodeId\":$node(#none)}" },
    .{ .label = "platform-fonts-none", .method = "CSS.getPlatformFontsForNode", .params = "{\"nodeId\":$node(#none)}" },
    .{ .label = "environment", .method = "CSS.getEnvironmentVariables" },
    .{ .label = "take-untracked", .method = "CSS.takeComputedStyleUpdates" },
    // Last: Chrome answers takeComputedStyleUpdates only once a tracked
    // node's style changed, so a change it does not see leaves this step
    // waiting (the partial recording ends here).
    .{ .label = "track", .method = "CSS.trackComputedStyleUpdates", .params = "{\"propertiesToTrack\":[{\"name\":\"color\",\"value\":\"rgb(0, 0, 255)\"}]}" },
    .{ .label = "track-change", .method = "script", .params = "document.querySelector('p.a').style.color = 'blue'; getComputedStyle(document.querySelector('p.a')).color;" },
    .{ .label = "take", .method = "CSS.takeComputedStyleUpdates" },
    .{ .label = "track-off", .method = "CSS.trackComputedStyleUpdates", .params = "{\"propertiesToTrack\":[]}" },
    .{ .label = "disable", .method = "CSS.disable" },
    .{ .label = "matched-after-disable", .method = "CSS.getMatchedStylesForNode", .params = "{\"nodeId\":$node(p.a)}" },
};

/// The properties getComputedStyleForNode is compared on (custom
/// properties too): none depends on layout, and both engines compute them.
const compared_properties = [_][]const u8{
    "animation-name",       "color",       "content",     "display",    "font-size",
    "font-style",           "font-weight", "line-height", "margin-top", "opacity",
    "outline-color",        "tab-size",    "text-align",  "visibility", "word-spacing",
    "white-space-collapse",
};

fn compared(name: []const u8) bool {
    if (std.mem.startsWith(u8, name, "--")) return true;
    for (compared_properties) |p| if (std.mem.eql(u8, p, name)) return true;
    return false;
}

/// A RuleMatch list without user-agent rules.
fn withoutUserAgent(arena: std.mem.Allocator, list: *std.json.Value) !void {
    if (list.* != .array) return;
    var kept: std.json.Array = .init(arena);
    for (list.array.items) |match| {
        const origin = if (match.object.get("rule")) |r| (if (r.object.get("origin")) |o| o.string else "") else "";
        if (std.mem.eql(u8, origin, "user-agent")) continue;
        try kept.append(match);
    }
    list.* = .{ .array = kept };
}

/// PseudoElementMatches entries without user-agent rules, and without the
/// entries that leaves empty.
fn pseudoWithoutUserAgent(arena: std.mem.Allocator, list: *std.json.Value) !void {
    if (list.* != .array) return;
    var kept: std.json.Array = .init(arena);
    for (list.array.items) |entry| {
        var e = entry;
        if (e.object.getPtr("matches")) |matches| {
            try withoutUserAgent(arena, matches);
            if (matches.array.items.len == 0) continue;
        }
        try kept.append(e);
    }
    list.* = .{ .array = kept };
}

/// A list Blink builds from a hash set, in no order: sorted.
fn sortStrings(list: *std.json.Value) void {
    if (list.* != .array) return;
    std.mem.sort(std.json.Value, list.array.items, {}, struct {
        fn less(_: void, a: std.json.Value, b: std.json.Value) bool {
            if (a == .integer and b == .integer) return a.integer < b.integer;
            if (a == .string and b == .string) return std.mem.lessThan(u8, a.string, b.string);
            return false;
        }
    }.less);
}

fn sortUsage(list: *std.json.Value) void {
    if (list.* != .array) return;
    std.mem.sort(std.json.Value, list.array.items, {}, struct {
        fn offset(v: std.json.Value, key: []const u8) f64 {
            const o = v.object.get(key) orelse return 0;
            return switch (o) {
                .integer => |n| @floatFromInt(n),
                .float => |f| f,
                else => 0,
            };
        }
        fn less(_: void, a: std.json.Value, b: std.json.Value) bool {
            const sa = offset(a, "startOffset");
            const sb = offset(b, "startOffset");
            if (sa != sb) return sa < sb;
            return offset(a, "endOffset") < offset(b, "endOffset");
        }
    }.less);
}

fn rewrite(arena: std.mem.Allocator, method: []const u8, value: *std.json.Value) anyerror!void {
    if (value.* != .object) return;
    // InspectorStyleSheet::CollectClassNames and the updated node ids:
    // HashSets.
    if (std.mem.eql(u8, method, "CSS.collectClassNames")) {
        if (value.object.getPtr("classNames")) |list| sortStrings(list);
    }
    if (std.mem.eql(u8, method, "CSS.takeComputedStyleUpdates")) {
        if (value.object.getPtr("nodeIds")) |list| sortStrings(list);
    }
    // Rule usage comes in the order each engine's style updates used the
    // rules (Blink: StyleRuleUsageTracker, a map of sheets to rule lists):
    // compared by offsets.
    if (std.mem.eql(u8, method, "CSS.takeCoverageDelta")) {
        if (value.object.getPtr("coverage")) |list| sortUsage(list);
    }
    if (std.mem.eql(u8, method, "CSS.stopRuleUsageTracking")) {
        if (value.object.getPtr("ruleUsage")) |list| sortUsage(list);
    }
    if (std.mem.eql(u8, method, "CSS.getMatchedStylesForNode")) {
        if (value.object.getPtr("matchedCSSRules")) |list| try withoutUserAgent(arena, list);
        if (value.object.getPtr("pseudoElements")) |list| try pseudoWithoutUserAgent(arena, list);
        if (value.object.getPtr("inherited")) |list| {
            for (list.array.items) |*entry| {
                if (entry.object.getPtr("matchedCSSRules")) |rules| try withoutUserAgent(arena, rules);
            }
        }
        if (value.object.getPtr("inheritedPseudoElements")) |list| {
            for (list.array.items) |*entry| {
                if (entry.object.getPtr("pseudoElements")) |pseudo| try pseudoWithoutUserAgent(arena, pseudo);
            }
        }
    } else if (std.mem.eql(u8, method, "CSS.getComputedStyleForNode")) {
        const list = value.object.getPtr("computedStyle") orelse return;
        var kept: std.json.Array = .init(arena);
        for (list.array.items) |property| {
            if (compared(property.object.get("name").?.string)) try kept.append(property);
        }
        std.mem.sort(std.json.Value, kept.items, {}, struct {
            fn less(_: void, a: std.json.Value, b: std.json.Value) bool {
                return std.mem.lessThan(u8, a.object.get("name").?.string, b.object.get("name").?.string);
            }
        }.less);
        list.* = .{ .array = kept };
    }
}

test "the CSS domain's answers and events for one page and one list of commands equal Chrome 157's, step by step" {
    try trace.run(.{
        .name = "css",
        .html = html,
        .steps = &steps,
        .events = &.{"CSS."},
        .fixture = "cdp2a-css-chrome157-trace.txt",
        .canon = .{
            // pending: #504 batch B [ruling cdp2a-4] - CSS.resolveValues
            // needs a style-engine operation that computes one longhand
            // value in an element's context; until then it answers as any
            // unimplemented command does.
            .pending = &.{"resolveValues"},
            .renames = &.{
                .{ .key = "styleSheetId", .kind = "sheet" },
                .{ .key = "backendNodeId", .kind = "backend" },
                .{ .key = "ownerNode", .kind = "backend" },
                // A rule's tree scope root, by its DOMNodeId (Blink's
                // BuildObjectForRule: RootNode().GetDomNodeId()).
                .{ .key = "originTreeScopeNodeId", .kind = "backend" },
                .{ .key = "frameId", .kind = "frame" },
                .{ .key = "loaderId", .kind = "loader" },
            },
            // takeCoverageDelta's monotonic time: each browser's clock.
            .dropped = &.{"timestamp"},
            .rewrite = rewrite,
        },
    });
}

test "the canonical form drops user-agent rules and the pseudo-element entries they leave empty, and compares computed styles on the listed properties by name" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var matched = try std.json.parseFromSliceLeaky(std.json.Value, arena,
        \\{"matchedCSSRules":[{"rule":{"origin":"user-agent"}},{"rule":{"origin":"regular"}}],"pseudoElements":[{"pseudoType":"marker","matches":[{"rule":{"origin":"user-agent"}}]},{"pseudoType":"before","matches":[{"rule":{"origin":"regular"}}]}]}
    , .{});
    try rewrite(arena, "CSS.getMatchedStylesForNode", &matched);
    try std.testing.expectEqual(@as(usize, 1), matched.object.get("matchedCSSRules").?.array.items.len);
    try std.testing.expectEqual(@as(usize, 1), matched.object.get("pseudoElements").?.array.items.len);
    var computed = try std.json.parseFromSliceLeaky(std.json.Value, arena,
        \\{"computedStyle":[{"name":"zoom","value":"1"},{"name":"display","value":"none"},{"name":"--v","value":"3"},{"name":"color","value":"red"}]}
    , .{});
    try rewrite(arena, "CSS.getComputedStyleForNode", &computed);
    const kept = computed.object.get("computedStyle").?.array.items;
    try std.testing.expectEqual(@as(usize, 3), kept.len);
    try std.testing.expectEqualStrings("--v", kept[0].object.get("name").?.string);
    try std.testing.expectEqualStrings("color", kept[1].object.get("name").?.string);
    try std.testing.expectEqualStrings("display", kept[2].object.get("name").?.string);
}
