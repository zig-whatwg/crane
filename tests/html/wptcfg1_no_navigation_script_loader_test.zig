//! An embedder's load hands the page no script loader: every script a page
//! includes is fetched, as in a browser (HTML "fetch a classic script").
//!
//! The WPT runner used to answer testharness.js, testharnessreport.js and the
//! testdriver vendor file for the page's parser through an embedder hook
//! (Context.LoadPageOptions.script_loader, carried by
//! dom.top_level_traversables.NavigateOptions and html_core's
//! iframe_integration.EmbedderScriptLoader) - a path no browser has, which
//! the WPT run therefore never tested the way a page loads (lesson
//! architecture-a-host-only-load-path-hides-its-bugs-from-the-suite-that-uses-it).
//! The user, 2026-11-09: "I want our WPT to only ever run Crane with the
//! exact same configuration ... We should never special case something."
//! The runner's report is now served by `wpt serve`, as wptrunner serves its
//! own (tools/wptrunner/wptrunner/environment.py, get_routes). These
//! predicates pin that the hook is gone, so it cannot quietly come back.
//! The last such hook, html.embedder_scripts - which answered the testdriver
//! vendor file in every document, with test_driver's natives defined on the
//! realm first - is gone too (GH #283): `wpt serve` serves the runner's
//! vendor file, wptrunner's own client half, and the runner drives Crane as a
//! WebDriver client, as wptrunner drives a browser.
const std = @import("std");
const browser_mod = @import("browser");
const dom = @import("dom");
const html_core = @import("html_core");
const html = @import("html");

test "an embedder's load of a page carries no script loader" {
    try std.testing.expect(!@hasField(browser_mod.Context.LoadPageOptions, "script_loader"));
    try std.testing.expect(!@hasField(browser_mod.Context.LoadHTMLOptions, "script_loader"));
    try std.testing.expect(!@hasField(browser_mod.Browser.NavigateOptions, "script_loader"));
    try std.testing.expect(!@hasDecl(browser_mod.Context, "ScriptLoader"));
}

test "a browser UI navigation carries no script loader, and no frame navigation keeps one" {
    try std.testing.expect(!@hasField(dom.top_level_traversables.NavigateOptions, "script_loader"));
    try std.testing.expect(!@hasDecl(dom.top_level_traversables, "ScriptLoader"));
    try std.testing.expect(!@hasDecl(html_core.window.iframe_integration, "EmbedderScriptLoader"));
    try std.testing.expect(!@hasField(html_core.window.iframe_integration.IFrameIntegration, "next_script_loader"));
}

test "no embedder answers a document's scripts: the testdriver vendor file is fetched as every script is" {
    // html.embedder_scripts registered a loader per Browser that answered
    // /resources/testdriver-vendor.js in every frame and popup document, and
    // defined the WPT runner's natives on the realm first: a page realm that
    // looked like no shipped browser's (GH #283).
    try std.testing.expect(!@hasDecl(html, "embedder_scripts"));
}
