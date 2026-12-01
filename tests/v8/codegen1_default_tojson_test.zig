//! WebIDL 3.7.7.1.1, the default toJSON steps, run by the binding over the
//! list codegen writes (lane codegen1, ruling codegen1-1). Each value is read
//! through its attribute's own getter path - the same conversion, the same
//! release, the same [SameObject] edge as `obj.attr` - so:
//!
//! - an interface whose impl never wrote a toJSON has one
//!   (VideoColorSpace's was a NotImplemented stub: toJSON() threw; its
//!   constructor still ignores its init, so only the default space - every
//!   member null, each a property - is pinned here);
//! - repeated calls keep no engine handle (numbers, strings, enumeration
//!   values, nulls and platform objects, each released as a getter's is);
//! - a [SameObject] child first reached through toJSON() is tied to its
//!   owner's wrapper, as a getter read ties it: a collection after
//!   `performance.toJSON()` leaves `performance.timing` the same live object.
const std = @import("std");
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const ffi = @import("v8").ffi;

const Trial = struct {
    result: anyerror!void = {},

    fn run(self: *Trial) void {
        self.result = self.check();
    }

    fn global(realm: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
        return interfaces.Window.init(std.testing.allocator, realm) catch null;
    }

    fn report(_: ?*anyopaque, info: *const engine.ErrorInfo) void {
        std.debug.print("default toJSON test: {s}\n", .{info.message});
    }

    fn expectScript(realm: runtime.Context, source: []const u8) !void {
        const answer = try engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, std.testing.allocator, .{ .report = report });
        defer std.testing.allocator.free(answer);
        try std.testing.expectEqualStrings("ok", answer);
    }

    fn check(_: *Trial) !void {
        test_process.start();
        const own_runtime = test_process.OwnRuntime.begin(std.testing.allocator);
        defer own_runtime.end();
        interfaces.process_hooks.startHooksForTest();
        var scope = runtime.BrowserScope.init(std.testing.allocator);
        defer scope.deinit();
        const hooks: engine.HostHooks = .{};
        const agent = try engine.createAgent(.{
            .can_block = false,
            .from_snapshot = false,
            .hooks = &hooks,
            .allocator = std.testing.allocator,
        });
        defer engine.destroyAgent(agent);
        const realm = try engine.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = std.testing.allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .browser_scope = &scope,
            .create_global_object = global,
        });
        defer engine.destroyWindowRealm(realm, .global_detached);

        // A toJSON first reaches the [SameObject] PerformanceTiming: its
        // wrapper must live as long as `performance`'s.
        try expectScript(realm,
            \\(() => {
            \\  const json = performance.toJSON();
            \\  if (!(json.timing instanceof PerformanceTiming)) throw Error('timing is not the object');
            \\  return 'ok';
            \\})()
        );
        try collect(realm, agent);
        try expectScript(realm,
            \\(() => {
            \\  const timing = performance.timing;
            \\  if (!(timing instanceof PerformanceTiming)) throw Error('timing lost its wrapper');
            \\  if (timing !== performance.toJSON().timing) throw Error('not the [SameObject] child');
            \\  return 'ok';
            \\})()
        );

        const body =
            \\(() => {
            \\  const space = new VideoColorSpace();
            \\  const quad = new DOMQuad({ x: 1, y: 2 });
            \\  const mark = performance.mark('codegen1');
            \\  for (let i = 0; i < 2000; ++i) {
            \\    const a = space.toJSON();
            \\    if (Object.keys(a).join() !== 'primaries,transfer,matrix,fullRange' || a.primaries !== null || a.fullRange !== null) throw Error('VideoColorSpace');
            \\    const b = quad.toJSON();
            \\    if (b.p1 !== quad.p1) throw Error('DOMQuad');
            \\    const c = mark.toJSON();
            \\    if (c.name !== 'codegen1' || c.entryType !== 'mark' || 'detail' in c) throw Error('PerformanceMark');
            \\    const d = performance.toJSON();
            \\    if (d.timing !== performance.timing) throw Error('Performance');
            \\  }
            \\  return 'ok';
            \\})()
        ;
        try expectScript(realm, body);
        try collect(realm, agent);
        const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
        const before = ffi.v8_Isolate_GetGlobalHandleBytes(isolate);
        try expectScript(realm, body);
        try collect(realm, agent);
        const after = ffi.v8_Isolate_GetGlobalHandleBytes(isolate);
        // One Global kept per property per call would add hundreds of KiB
        // over 8,000 calls; leave the table-bookkeeping margin
        // rt3_resource_json_handles_test.zig leaves.
        if (after -| before >= 16 * 1024) {
            std.debug.print("8000 default toJSON calls retained {d} handle bytes\n", .{after -| before});
            return error.HandlesKept;
        }
    }

    fn collect(realm: runtime.Context, agent: *engine.Agent) !void {
        const Collect = struct {
            fn run(raw: ?*anyopaque) void {
                engine.requestGarbageCollection(@ptrCast(@alignCast(raw.?)));
            }
        };
        for (0..4) |_| try engine.runInRealm(realm, Collect.run, agent);
    }
};

test "the default toJSON steps read each attribute through its getter path, keeping no handle" {
    var trial: Trial = .{};
    const thread = try std.Thread.spawn(.{}, Trial.run, .{&trial});
    thread.join();
    try trial.result;
}
