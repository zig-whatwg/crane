//! GH #609: a CSS animation's keyframe values resolve tree-scoped names - a
//! <dashed-function> (CSS Mixins 1 §3) - in the tree its @keyframes rule
//! was found in (CSS Scoping 3 tree-scoped references), whichever tree the
//! animated element is in.
const std = @import("std");
const Browser = @import("browser").Browser;

fn exercise(comptime html: []const u8, comptime source: []const u8, expected: []const u8) !void {
    const browser = try Browser.init(std.testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigateWithOptions("https://mix1.test/", .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoContext;
    try context.loadHTML("<!doctype html>" ++ html, .{ .base_url = "https://mix1.test/" });
    const text = try context.evaluateScriptToString(source, std.testing.allocator);
    defer std.testing.allocator.free(text);
    try std.testing.expectEqualStrings(expected, text);
}

fn fresh(comptime html: []const u8, comptime source: []const u8, expected: []const u8) !void {
    const Run = struct {
        fn run(want: []const u8, result: *?anyerror) void {
            exercise(html, source, want) catch |err| {
                result.* = err;
            };
        }
    };
    var result: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{ expected, &result });
    thread.join();
    if (result) |err| return err;
}

const outer =
    \\<style>
    \\@function --from() { result: 1000px; }
    \\@function --to() { result: 2000px; }
    \\@keyframes --outer { from { width: --from(); } to { width: --to(); } }
    \\</style>
    \\<div id=host></div>
;

test "a shadow tree's @keyframes calls its own tree's functions" {
    try fresh(outer,
        \\const root = document.getElementById('host').attachShadow({mode: 'open'});
        \\root.innerHTML = '<style>@keyframes --anim { from { width: --from(); } to { width: --to(); } }' +
        \\  '@function --from() { result: 0px; } @function --to() { result: 100px; }' +
        \\  'div { animation: --anim 1000s linear paused forwards; } #a { animation-delay: 0s; } #b { animation-delay: -500s; }</style>' +
        \\  '<div id=a></div><div id=b></div>';
        \\const w = id => getComputedStyle(root.getElementById(id)).width;
        \\JSON.stringify([w('a'), w('b')]);
    , "[\"0px\",\"50px\"]");
}

test "a @keyframes found in an outer tree calls that tree's functions, not the animated element's tree's" {
    try fresh(outer,
        \\const root = document.getElementById('host').attachShadow({mode: 'open'});
        \\root.innerHTML = '<style>@function --from() { result: 0px; } @function --to() { result: 100px; }' +
        \\  'div { animation: --outer 1000s linear paused forwards; } #a { animation-delay: 0s; } #b { animation-delay: -500s; }</style>' +
        \\  '<div id=a></div><div id=b></div>';
        \\const w = id => getComputedStyle(root.getElementById(id)).width;
        \\JSON.stringify([w('a'), w('b')]);
    , "[\"1000px\",\"1500px\"]");
}

test "custom properties animated by a shadow tree's @keyframes call its functions too" {
    try fresh(outer,
        \\const root = document.getElementById('host').attachShadow({mode: 'open'});
        \\root.innerHTML = '<style>@property --len { syntax: "<length>"; inherits: false; initial-value: 0px; }' +
        \\  '@keyframes --anim { from { --len: --from(); --raw: --from(); } to { --len: --to(); --raw: --to(); } }' +
        \\  '@function --from() { result: 0px; } @function --to() { result: 100px; }' +
        \\  'div { animation: --anim 1000s linear paused forwards; animation-delay: -500s; }</style><div id=a></div>';
        \\const cs = getComputedStyle(root.getElementById('a'));
        \\JSON.stringify([cs.getPropertyValue('--len'), cs.getPropertyValue('--raw')]);
    , "[\"50px\",\"100px\"]");
}
