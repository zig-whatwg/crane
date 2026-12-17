//! A Browser as a headless browser against the local site (site.zig,
//! site_host.zig): a page's script that fetches JSON and writes the DOM,
//! XHR, and cookies set by the server and by script, both sent with the
//! request of the browser's reload.
//!
//! These drove the retired console until lane norepl1 (GitHub #549). Its
//! fourth test - storage lives as long as its Browser, a second one starts
//! with none of the first's - is prof1_local_storage_persistence_test.zig's
//! and prof1_indexeddb_persistence_test.zig's "a Browser with no profile
//! directory keeps ... in memory".
const std = @import("std");
const testing = std.testing;
const SiteHost = @import("site_host.zig").SiteHost;

test "a page's script fetches JSON and writes the DOM; an evaluation reads what it wrote, and fetches the JSON itself" {
    var h = try SiteHost.start();
    defer h.stop();
    try h.open("/fetch.html");
    // The page's fetch settles after its load: wait for the list it writes.
    try h.expectString(
        "new Promise((resolve) => { const read = () => { const items = [...document.querySelectorAll('#out li')]; " ++
            "if (items.length === 2) resolve(items.map((li) => li.textContent).join()); else setTimeout(read, 5); }; read(); })",
        "x,y",
    );
    try h.expectString("fetch('/data.json').then((r) => r.json()).then((d) => d.items.join())", "x,y");
}

test "XMLHttpRequest from an evaluation in the page" {
    var h = try SiteHost.start();
    defer h.stop();
    try h.open("/a.html");
    try h.expectString(
        "new Promise((resolve) => { const x = new XMLHttpRequest(); x.open('GET', '/data.json'); " ++
            "x.onload = () => resolve(x.status + ' ' + x.responseText); x.send(); })",
        "200 {\"items\":[\"x\",\"y\"]}",
    );
}

test "a cookie the server set and one script set are both sent with the browser's reload" {
    var h = try SiteHost.start();
    defer h.stop();
    try h.open("/cookie.html");
    // The first load set the server's cookie; it was not sent with it.
    try h.expectString("document.getElementById('sent').textContent", "");
    try h.expectString("document.cookie", "server=1");
    try h.expectString("document.cookie = 'script=2; path=/'", "script=2; path=/");
    try h.reload();
    const json = try h.evaluate("document.getElementById('sent').textContent");
    defer testing.allocator.free(json);
    if (std.mem.indexOf(u8, json, "server=1") == null or std.mem.indexOf(u8, json, "script=2") == null) {
        std.debug.print("sent: {s}\n", .{json});
        return error.TestCookiesNotSent;
    }
}
