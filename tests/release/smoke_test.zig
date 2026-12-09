//! tools/release/smoke.zig: what the release smoke reads in the shipped
//! binary's output.

const std = @import("std");
const testing = std.testing;
const smoke = @import("release_smoke");

test "the smoke page is the release console smoke's one-line page" {
    try testing.expectEqualStrings("data:text/html,<script>console.log(\"ran\", 6*7)</script>", smoke.page);
}

test "the page ran when its console line is in the output; the banner is the version line" {
    const output =
        \\crane nightly-2026-11-28 (abc123def)
        \\DevTools listening on ws://127.0.0.1:43211/devtools/browser/1
        \\MCP listening on http://127.0.0.1:43212/mcp
        \\Press Ctrl-C to stop.
        \\Navigated to data:text/html,<script>console.log("ran", 6*7)</script>
        \\[console.log] ran 42
        \\Received SIGINT, shutting down...
        \\
    ;
    try testing.expect(smoke.sawRan(output));
    try testing.expectEqualStrings("crane nightly-2026-11-28 (abc123def)", smoke.bannerOf(output));
    try testing.expect(!smoke.sawRan("crane 0.1.0 (x)\n[console.log] ran 41\n"));
    try testing.expectEqualStrings("", smoke.bannerOf("DevTools listening on ws://x\n"));
}

test "a run passes only when the page ran from the built-in snapshot and Ctrl-C ended it with status 0" {
    try testing.expect((smoke.Result{ .ran = true, .exit_status = 0, .snapshot = true, .banner = "" }).passed());
    try testing.expect(!(smoke.Result{ .ran = true, .exit_status = 1, .snapshot = true, .banner = "" }).passed());
    try testing.expect(!(smoke.Result{ .ran = true, .exit_status = null, .snapshot = true, .banner = "" }).passed());
    try testing.expect(!(smoke.Result{ .ran = false, .exit_status = 0, .snapshot = true, .banner = "" }).passed());
    // GitHub #211: the program carries its snapshot, so one that started
    // without it is broken even when its page ran.
    try testing.expect(!(smoke.Result{ .ran = true, .exit_status = 0, .snapshot = false, .banner = "" }).passed());
}

test "the smoke reads a start without the snapshot from the program's own warning (GitHub #211)" {
    // What the process says when it starts without a snapshot (browser
    // process.zig), and what a program from before #211 said with no
    // snapshot file beside it.
    const without =
        \\crane-nightly 2026-12-08 (abc123def)
        \\warning(process): starting without a snapshot: built for ios on a macos machine, which runs no snapshot generator for it (each page's realm is built from scratch: a slower start)
        \\[console.log] ran 42
        \\
    ;
    try testing.expect(smoke.startedWithoutSnapshot(without));
    try testing.expect(smoke.startedWithoutSnapshot("warning(crane): no snapshot file beside this executable; starting without a snapshot (each page's realm is built from scratch: a slower start)\n"));
    const with =
        \\crane-nightly 2026-12-08 (abc123def)
        \\DevTools listening on ws://127.0.0.1:43211/devtools/browser/1
        \\[console.log] ran 42
        \\
    ;
    try testing.expect(!smoke.startedWithoutSnapshot(with));
}

test "a nightly's banner is its own name's version line: crane-nightly <date> (<sha>)" {
    const output =
        \\crane-nightly 2026-12-03 (abc123def)
        \\DevTools listening on ws://127.0.0.1:43211/devtools/browser/1
        \\[console.log] ran 42
        \\
    ;
    try testing.expectEqualStrings("crane-nightly 2026-12-03 (abc123def)", smoke.bannerOf(output));
    try testing.expectEqualStrings("", smoke.bannerOf("crane-nightly: the browser could not start: x (y)\n"));
}
