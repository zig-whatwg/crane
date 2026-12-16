//! GitHub #530: a page with a beforeunload handler, navigated by the browser
//! (its address bar, an embedder's crane_tab_navigate, BiDi
//! browsingContext.navigate, CDP Page.navigate), whose prompt is answered
//! "stay": HTML navigate step 24.2 ends the navigation. Crane's
//! runBeforeUnload marked the navigation's record canceled, set the ongoing
//! navigation to none - which ends that record, freeing it - and then read
//! the record's navigable from the freed memory ("General protection
//! exception" in endLoadDelay; the process aborted). Found by the C API's
//! tests (tests/c_abi, GitHub #521); held here without them, through the
//! C ABI's Zig declarations as tests/browser/cdph_capi_test.zig calls it.

const std = @import("std");
const testing = std.testing;
const capi = @import("browser").capi;

/// What the embedder heard; it answers every dialog "stay" from inside the
/// callback, on the Browser's thread.
const Heard = struct {
    mutex: std.Io.Mutex = .init,
    handle: ?*capi.Handle = null,
    beforeunload_prompts: u32 = 0,
    canceled_by_beforeunload: u32 = 0,

    fn onEvent(context: ?*anyopaque, event: *const capi.Event) callconv(.c) void {
        const self: *Heard = @ptrCast(@alignCast(context.?));
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        const handle = self.handle;
        switch (event.kind) {
            @backingInt(capi.EventKind.dialog_opening) => {
                if (event.detail == @backingInt(capi.DialogKind.beforeunload)) self.beforeunload_prompts += 1;
            },
            @backingInt(capi.EventKind.navigation_aborted) => {
                if (event.detail == @backingInt(capi.AbortReason.canceled_by_beforeunload)) self.canceled_by_beforeunload += 1;
            },
            else => {},
        }
        std.Io.Threaded.mutexUnlock(&self.mutex);
        // Stay on the page.
        if (event.kind == @backingInt(capi.EventKind.dialog_opening)) _ = capi.crane_tab_answer_dialog(handle, event.tab, false, null);
    }
};

fn expectEvaluation(handle: ?*capi.Handle, tab: u64, source: []const u8, flags: u32, want: []const u8) !void {
    var result: capi.EvaluateResult = .{};
    try testing.expectEqual(capi.Status.ok, capi.crane_tab_evaluate(handle, tab, source.ptr, source.len, flags, &result));
    defer capi.crane_evaluate_result_free(&result);
    try testing.expectEqualStrings(want, std.mem.span(result.json.?));
}

test "a browser navigation whose beforeunload prompt is answered stay ends, and the page stays" {
    try testing.expectEqual(capi.Status.ok, capi.crane_process_init(null));
    var heard: Heard = .{};
    const direct: capi.Proxy = .{ .kind = @backingInt(capi.ProxyKind.direct) };
    const options: capi.BrowserOptions = .{
        .struct_size = @sizeOf(capi.BrowserOptions),
        .proxy = &direct,
        .on_event = Heard.onEvent,
        .event_context = &heard,
        .answers_dialogs = true,
    };
    var handle: ?*capi.Handle = null;
    try testing.expectEqual(capi.Status.ok, capi.crane_browser_create(&options, &handle));
    defer capi.crane_browser_destroy(handle);
    {
        std.Io.Threaded.mutexLockUncancelable(&heard.mutex);
        defer std.Io.Threaded.mutexUnlock(&heard.mutex);
        heard.handle = handle;
    }

    var tab: u64 = 0;
    try testing.expectEqual(capi.Status.ok, capi.crane_tab_create(handle, null, false, &tab));
    try testing.expectEqual(capi.Status.ok, capi.crane_tab_navigate(handle, tab, "data:text/html,<title>stay</title>", @backingInt(capi.Readiness.complete), null));
    // The page asks before it is left; sticky activation lets it ask
    // (HTML "checking if unloading is canceled").
    try expectEvaluation(handle, tab, "addEventListener('beforeunload', (e) => { e.preventDefault(); e.returnValue = 'stay'; }); 1", capi.eval_user_activation, "{\"type\":\"number\",\"value\":1}");

    // The browser navigates; the prompt is answered stay inside the callback.
    const went = capi.crane_tab_navigate(handle, tab, "data:text/html,<title>left</title>", @backingInt(capi.Readiness.complete), null);
    try testing.expect(went == .ok or went == .user_prompt_open);
    // The page stayed: the Browser's thread answers after the navigation ended.
    try expectEvaluation(handle, tab, "document.title", 0, "{\"type\":\"string\",\"value\":\"stay\"}");
    std.Io.Threaded.mutexLockUncancelable(&heard.mutex);
    defer std.Io.Threaded.mutexUnlock(&heard.mutex);
    try testing.expectEqual(@as(u32, 1), heard.beforeunload_prompts);
    try testing.expectEqual(@as(u32, 1), heard.canceled_by_beforeunload);
}
