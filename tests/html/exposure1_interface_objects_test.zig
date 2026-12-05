//! Interface objects no browser exposes are not properties of the global
//! (lane exposure1, GitHub #30).
//!
//! Two kinds, both with no interface object while the interface's members
//! stay exposed on its instances (WebIDL 3.7 and [LegacyNoInterfaceObject],
//! 3.4.5):
//! - an interface the IDL declares [LegacyNoInterfaceObject] - every WebGL
//!   extension interface, SVGPathSegment - which Crane put on the global
//!   anyway; Chrome, Firefox and Safari have none of them;
//! - an interface src/webidl/codegen/interface_object_removals.zig lists
//!   (golden rule 2): no browser exposes it in that global. Probe of lane
//!   exposure1, 2026-12-03, of Chrome 158.0.8127.91, Firefox 161.0.1 and
//!   Safari 27.2 (the builds of wpt.fyi's aligned stable run of
//!   2026-12-02), default profiles, secure context.
//! CSSFontFeatureValuesMap is both a hidden interface object and a live
//! instance type: Chrome, its one shipper, hands out the maps
//! (CSSFontFeatureValuesRule.styleset) with no global; so does Crane.
const std = @import("std");
const browser_mod = @import("browser");
const engine = @import("engine");

fn expectScript(comptime source: []const u8) !void {
    const browser = try browser_mod.Browser.init(std.testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><style>@font-feature-values Foo { @styleset { nice: 12; } }</style><body></body>", .{ .base_url = "about:blank" });
    const result = try browser.evaluateScript(source);
    defer result.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    if (!engine.toBoolean(realm, result.borrow())) {
        const why = try browser.evaluateScript("String(globalThis.why)");
        defer why.release();
        const text = try engine.convertToDOMString(realm, why.borrow(), std.testing.allocator);
        defer std.testing.allocator.free(text);
        std.debug.print("failed: {s}\n", .{text});
        return error.TestUnexpectedResult;
    }
}

fn onThread(comptime source: []const u8) !void {
    const Run = struct {
        fn run(failure: *?anyerror) void {
            expectScript(source) catch |err| {
                failure.* = err;
            };
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{&failure});
    thread.join();
    if (failure) |err| return err;
}

/// Names a Window has no property for: one or more of each kind and spec.
const hidden = "['ANGLE_instanced_arrays', 'WEBGL_lose_context', 'OES_vertex_array_object', 'WebGLVertexArrayObjectOES', " ++
    "'WebGLTimerQueryEXT', 'SVGPathSegment', 'CSSColorValue', 'CSSRGB', 'CSSColor', 'CSSOKLCH', 'CSSParserRule', " ++
    "'CSSParserDeclaration', 'FontFacePalettes', 'FontFaceVariations', 'GroupEffect', 'AnimationNodeList', 'CSSMixinRule', " ++
    "'NamedFlowMap', 'CSSFontFeatureValuesMap', 'StorageAccessHandle', 'ContactAddress', 'PortalHost', 'HTMLPortalElement', " ++
    "'AutofillEvent', 'Font', 'FontMetrics', 'ShadowAnimation', 'NavigationEvent', 'NDEFReader', 'ContentIndex', 'CSSCustomMediaRule']";

/// Names a Window keeps: a browser ships each (or, MathMLAnchorElement,
/// Crane implements the newer spec the browsers are behind).
const kept = "['MathMLAnchorElement', 'HTMLInstallElement', 'CSSStyleValue', 'FontFace', 'CSSFontFeatureValuesRule', " ++
    "'WebGLRenderingContext', 'SVGPathElement', 'Animation', 'CSSRule']";

test "a Window has no interface object no browser exposes, and keeps the ones they do" {
    try onThread("(() => { const hidden = " ++ hidden ++ "; const kept = " ++ kept ++
        \\;
        \\  const own = new Set(Object.getOwnPropertyNames(globalThis));
        \\  const present = hidden.filter((n) => own.has(n) || n in globalThis);
        \\  if (present.length) { globalThis.why = 'present: ' + present.join(','); return false; }
        \\  const missing = kept.filter((n) => typeof globalThis[n] !== 'function');
        \\  if (missing.length) { globalThis.why = 'missing: ' + missing.join(','); return false; }
        \\  return true;
        \\})()
    );
}

test "a CSSFontFeatureValuesMap instance keeps its members with no interface object" {
    try onThread(
        \\(() => {
        \\  const rule = document.styleSheets[0].cssRules[0];
        \\  if (!(rule instanceof CSSFontFeatureValuesRule)) { globalThis.why = 'rule: ' + rule; return false; }
        \\  const map = rule.styleset;
        \\  if (typeof map.set !== 'function' || typeof map.get !== 'function') { globalThis.why = 'map members: ' + typeof map.set; return false; }
        \\  map.set('other', [3, 4]);
        \\  if (String(map.get('other')) !== '3,4' || String(map.get('nice')) !== '12') { globalThis.why = 'values: ' + map.get('other') + ' ' + map.get('nice'); return false; }
        \\  if (Object.getPrototypeOf(map).constructor.name !== 'CSSFontFeatureValuesMap') { globalThis.why = 'constructor ' + Object.getPrototypeOf(map).constructor.name; return false; }
        \\  return !('CSSFontFeatureValuesMap' in globalThis);
        \\})()
    );
}
