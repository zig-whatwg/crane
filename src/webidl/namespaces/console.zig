//! WebIDL namespace: console
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const console_impl = @import("impls").console;

pub const console = struct {
    pub const Meta = struct {
        pub const name = "console";
        pub const is_namespace = true;
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "*" } },
        };
        pub const BaseType = null;
        pub const MixinTypes = &.{};

        /// Method binding hints (JS name, Zig function name, WebIDL length),
        /// only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "clear", "call_clear", 0 },
            .{ "log", "call_log", 0 },
            .{ "table", "call_table", 0 },
            .{ "trace", "call_trace", 0 },
            .{ "groupEnd", "call_groupEnd", 0 },
            .{ "info", "call_info", 0 },
            .{ "count", "call_count", 0 },
            .{ "debug", "call_debug", 0 },
            .{ "countReset", "call_countReset", 0 },
            .{ "time", "call_time", 0 },
            .{ "assert", "call_assert", 0 },
            .{ "groupCollapsed", "call_groupCollapsed", 0 },
            .{ "error", "call_error", 0 },
            .{ "timeLog", "call_timeLog", 0 },
            .{ "dir", "call_dir", 0 },
            .{ "warn", "call_warn", 0 },
            .{ "timeStamp", "call_timeStamp", 0 },
            .{ "profile", "call_profile", 0 },
            .{ "dirxml", "call_dirxml", 0 },
            .{ "timeEnd", "call_timeEnd", 0 },
            .{ "group", "call_group", 0 },
            .{ "profileEnd", "call_profileEnd", 0 },
        });

        pub const has_constructor = false;
        pub const properties = .{};
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each operation's impl function exists. An operation is exposed if and
    /// only if it does: Meta.methods keeps only these rows (webidl.exposure).
    pub const implemented = .{
        .call_clear = @hasDecl(console_impl, "call_clear"),
        .call_log = @hasDecl(console_impl, "call_log"),
        .call_table = @hasDecl(console_impl, "call_table"),
        .call_trace = @hasDecl(console_impl, "call_trace"),
        .call_groupEnd = @hasDecl(console_impl, "call_groupEnd"),
        .call_info = @hasDecl(console_impl, "call_info"),
        .call_count = @hasDecl(console_impl, "call_count"),
        .call_debug = @hasDecl(console_impl, "call_debug"),
        .call_countReset = @hasDecl(console_impl, "call_countReset"),
        .call_time = @hasDecl(console_impl, "call_time"),
        .call_assert = @hasDecl(console_impl, "call_assert"),
        .call_groupCollapsed = @hasDecl(console_impl, "call_groupCollapsed"),
        .call_error = @hasDecl(console_impl, "call_error"),
        .call_timeLog = @hasDecl(console_impl, "call_timeLog"),
        .call_dir = @hasDecl(console_impl, "call_dir"),
        .call_warn = @hasDecl(console_impl, "call_warn"),
        .call_timeStamp = @hasDecl(console_impl, "call_timeStamp"),
        .call_profile = @hasDecl(console_impl, "call_profile"),
        .call_dirxml = @hasDecl(console_impl, "call_dirxml"),
        .call_timeEnd = @hasDecl(console_impl, "call_timeEnd"),
        .call_group = @hasDecl(console_impl, "call_group"),
        .call_profileEnd = @hasDecl(console_impl, "call_profileEnd"),
    };

    pub const State = struct {};

    pub fn call_clear(ctx: runtime.Context) anyerror!void {
        if (comptime !implemented.call_clear) @compileError("console_impl declares no call_clear: console.clear is not implemented");
        return try console_impl.call_clear(ctx);
    }

    pub fn call_log(ctx: runtime.Context, data: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_log) @compileError("console_impl declares no call_log: console.log is not implemented");
        return try console_impl.call_log(ctx, data);
    }

    pub fn call_table(ctx: runtime.Context, tabularData: webidl.Opt(runtime.JSValue), properties: webidl.Opt(runtime.JSValue)) anyerror!void {
        if (comptime !implemented.call_table) @compileError("console_impl declares no call_table: console.table is not implemented");
        return try console_impl.call_table(ctx, tabularData, properties);
    }

    pub fn call_trace(ctx: runtime.Context, data: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_trace) @compileError("console_impl declares no call_trace: console.trace is not implemented");
        return try console_impl.call_trace(ctx, data);
    }

    pub fn call_groupEnd(ctx: runtime.Context) anyerror!void {
        if (comptime !implemented.call_groupEnd) @compileError("console_impl declares no call_groupEnd: console.groupEnd is not implemented");
        return try console_impl.call_groupEnd(ctx);
    }

    pub fn call_info(ctx: runtime.Context, data: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_info) @compileError("console_impl declares no call_info: console.info is not implemented");
        return try console_impl.call_info(ctx, data);
    }

    pub fn call_count(ctx: runtime.Context, label: webidl.Opt(runtime.DOMString)) anyerror!void {
        if (comptime !implemented.call_count) @compileError("console_impl declares no call_count: console.count is not implemented");
        return try console_impl.call_count(ctx, label);
    }

    pub fn call_debug(ctx: runtime.Context, data: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_debug) @compileError("console_impl declares no call_debug: console.debug is not implemented");
        return try console_impl.call_debug(ctx, data);
    }

    pub fn call_countReset(ctx: runtime.Context, label: webidl.Opt(runtime.DOMString)) anyerror!void {
        if (comptime !implemented.call_countReset) @compileError("console_impl declares no call_countReset: console.countReset is not implemented");
        return try console_impl.call_countReset(ctx, label);
    }

    pub fn call_time(ctx: runtime.Context, label: webidl.Opt(runtime.DOMString)) anyerror!void {
        if (comptime !implemented.call_time) @compileError("console_impl declares no call_time: console.time is not implemented");
        return try console_impl.call_time(ctx, label);
    }

    pub fn call_assert(ctx: runtime.Context, condition: webidl.Opt(bool), data: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_assert) @compileError("console_impl declares no call_assert: console.assert is not implemented");
        return try console_impl.call_assert(ctx, condition, data);
    }

    pub fn call_groupCollapsed(ctx: runtime.Context, data: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_groupCollapsed) @compileError("console_impl declares no call_groupCollapsed: console.groupCollapsed is not implemented");
        return try console_impl.call_groupCollapsed(ctx, data);
    }

    pub fn call_error(ctx: runtime.Context, data: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_error) @compileError("console_impl declares no call_error: console.error is not implemented");
        return try console_impl.call_error(ctx, data);
    }

    pub fn call_timeLog(ctx: runtime.Context, label: webidl.Opt(runtime.DOMString), data: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_timeLog) @compileError("console_impl declares no call_timeLog: console.timeLog is not implemented");
        return try console_impl.call_timeLog(ctx, label, data);
    }

    pub fn call_dir(ctx: runtime.Context, item: webidl.Opt(runtime.JSValue), options: webidl.Opt(?runtime.JSValue)) anyerror!void {
        if (comptime !implemented.call_dir) @compileError("console_impl declares no call_dir: console.dir is not implemented");
        return try console_impl.call_dir(ctx, item, options);
    }

    pub fn call_warn(ctx: runtime.Context, data: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_warn) @compileError("console_impl declares no call_warn: console.warn is not implemented");
        return try console_impl.call_warn(ctx, data);
    }

    pub fn call_timeStamp(ctx: runtime.Context, data: webidl.Opt(runtime.JSValue)) anyerror!void {
        if (comptime !implemented.call_timeStamp) @compileError("console_impl declares no call_timeStamp: console.timeStamp is not implemented");
        return try console_impl.call_timeStamp(ctx, data);
    }

    pub fn call_profile(ctx: runtime.Context, data: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_profile) @compileError("console_impl declares no call_profile: console.profile is not implemented");
        return try console_impl.call_profile(ctx, data);
    }

    pub fn call_dirxml(ctx: runtime.Context, data: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_dirxml) @compileError("console_impl declares no call_dirxml: console.dirxml is not implemented");
        return try console_impl.call_dirxml(ctx, data);
    }

    pub fn call_timeEnd(ctx: runtime.Context, label: webidl.Opt(runtime.DOMString)) anyerror!void {
        if (comptime !implemented.call_timeEnd) @compileError("console_impl declares no call_timeEnd: console.timeEnd is not implemented");
        return try console_impl.call_timeEnd(ctx, label);
    }

    pub fn call_group(ctx: runtime.Context, data: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_group) @compileError("console_impl declares no call_group: console.group is not implemented");
        return try console_impl.call_group(ctx, data);
    }

    pub fn call_profileEnd(ctx: runtime.Context, data: []const runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_profileEnd) @compileError("console_impl declares no call_profileEnd: console.profileEnd is not implemented");
        return try console_impl.call_profileEnd(ctx, data);
    }
};
