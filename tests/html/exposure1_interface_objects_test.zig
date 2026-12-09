//! Which interface objects are properties of the global (GitHub #30).
//!
//! - An interface the IDL declares [LegacyNoInterfaceObject] - every WebGL
//!   extension interface, SVGPathSegment - has no interface object (WebIDL
//!   3.4.5) while its members stay exposed on its instances; Chrome, Firefox
//!   and Safari have none of them either.
//! - Every other exposed interface has one. The 150 that
//!   src/webidl/codegen/interface_object_removals.zig left off the globals
//!   from 2026-12-03 are back by the user's ruling of 2026-12-09
//!   ("restore"): the table is empty, and an entry is added only with the
//!   user's explicit approval for that interface.
//! CSSFontFeatureValuesMap is one of them: the maps a rule hands out
//! (CSSFontFeatureValuesRule.styleset) are instances of the global's
//! interface object again.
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

/// Names a Window has no property for: [LegacyNoInterfaceObject] in the IDL.
const hidden = "['ANGLE_instanced_arrays', 'WEBGL_lose_context', 'OES_vertex_array_object', 'WebGLVertexArrayObjectOES', " ++
    "'WebGLTimerQueryEXT', 'SVGPathSegment']";

/// Names a Window keeps: a browser ships each (or, MathMLAnchorElement,
/// Crane implements the newer spec the browsers are behind) - and, from
/// 'CSSColorValue' on, interface objects the removals table left off from
/// 2026-12-03 to 2026-12-09, one or more of each kind and spec.
const kept = "['MathMLAnchorElement', 'HTMLInstallElement', 'CSSStyleValue', 'FontFace', 'CSSFontFeatureValuesRule', " ++
    "'WebGLRenderingContext', 'SVGPathElement', 'Animation', 'CSSRule', " ++
    "'CSSColorValue', 'CSSRGB', 'CSSColor', 'CSSOKLCH', 'CSSParserRule', 'CSSParserDeclaration', 'FontFacePalettes', " ++
    "'FontFaceVariations', 'GroupEffect', 'AnimationNodeList', 'CSSMixinRule', 'NamedFlowMap', 'CSSFontFeatureValuesMap', " ++
    "'StorageAccessHandle', 'ContactAddress', 'PortalHost', 'HTMLPortalElement', 'AutofillEvent', 'Font', 'FontMetrics', " ++
    "'ShadowAnimation', 'NavigationEvent', 'ContentIndex', 'CSSCustomMediaRule']";

test "a Window has no interface object for a [LegacyNoInterfaceObject] interface, and one for every other it exposes" {
    try onThread("(() => { const hidden = " ++ hidden ++ "; const kept = " ++ kept ++
        \\;
        \\  const own = new Set(Object.getOwnPropertyNames(globalThis));
        \\  const present = hidden.filter((n) => own.has(n) || n in globalThis);
        \\  if (present.length) { globalThis.why = 'present: ' + present.join(','); return false; }
        \\  const missing = kept.filter((n) => typeof globalThis[n] !== 'function' || !own.has(n));
        \\  if (missing.length) { globalThis.why = 'missing: ' + missing.join(','); return false; }
        \\  // NDEFReader is [SecureContext] (it too was in the table).
        \\  if ((typeof globalThis.NDEFReader === 'function') !== globalThis.isSecureContext) { globalThis.why = 'NDEFReader ' + typeof globalThis.NDEFReader; return false; }
        \\  return true;
        \\})()
    );
}

test "a CSSFontFeatureValuesMap instance keeps its members and is an instance of the global interface object" {
    try onThread(
        \\(() => {
        \\  const rule = document.styleSheets[0].cssRules[0];
        \\  if (!(rule instanceof CSSFontFeatureValuesRule)) { globalThis.why = 'rule: ' + rule; return false; }
        \\  const map = rule.styleset;
        \\  if (typeof map.set !== 'function' || typeof map.get !== 'function') { globalThis.why = 'map members: ' + typeof map.set; return false; }
        \\  map.set('other', [3, 4]);
        \\  if (String(map.get('other')) !== '3,4' || String(map.get('nice')) !== '12') { globalThis.why = 'values: ' + map.get('other') + ' ' + map.get('nice'); return false; }
        \\  if (Object.getPrototypeOf(map).constructor.name !== 'CSSFontFeatureValuesMap') { globalThis.why = 'constructor ' + Object.getPrototypeOf(map).constructor.name; return false; }
        \\  if (Object.getPrototypeOf(map) !== globalThis.CSSFontFeatureValuesMap.prototype) { globalThis.why = 'not the prototype of the global interface object'; return false; }
        \\  return map instanceof CSSFontFeatureValuesMap;
        \\})()
    );
}
