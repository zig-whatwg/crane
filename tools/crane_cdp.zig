//! Driving a crane over the Chrome DevTools Protocol as a test harness
//! drives a browser: the harness side tools/fw_matrix and
//! tools/console_parity share (GitHub #549: the console that read typed
//! input is retired, [ruling norepl1-1] Q1 - the user, 2026-12-04: "CDP has
//! replaced the need for the repl"; this file, [ruling norepl1-6]).
//! Puppeteer's shape - launch, page.goto, page.evaluate - on perf_bench's
//! WebSocket client (tools/perf_bench/cdp.zig, `cdp_ws`):
//!
//! - `argv`: the crane with a CDP listener on any free port and no MCP
//!   listener, and no URL: its first window stays at about:blank until the
//!   harness navigates it, so the load the harness waits for is the one it
//!   started (a URL on the command line could load before the harness
//!   attaches, and an evaluation could land in about:blank);
//! - `endpointIn`: the browser endpoint from the crane's banner,
//!   "DevTools listening on ws://127.0.0.1:<port>/devtools/browser/<id>"
//!   (tools/crane.zig writeStartupBanner) - the line Chrome prints and
//!   Puppeteer's BrowserRunner reads;
//! - `Driver`: attached to the first page with a flat session
//!   (Target.getTargets, Target.attachToTarget), Page and Runtime enabled,
//!   the page's workers attached as they start (Target.setAutoAttach);
//!   `navigate` is Page.navigate - the browser path an automation client's
//!   goto takes - then the main frame's Page.loadEventFired, waited for at
//!   most a deadline, as the console waited for its page's load;
//!   `evaluate` is Runtime.evaluate as Chrome DevTools' console sends a
//!   typed line, in REPL mode (top-level `await`) with awaitPromise;
//!   `closeBrowser` is Browser.close, after which the crane exits;
//! - the page's output - Runtime.consoleAPICalled, Runtime.exceptionThrown
//!   and an evaluation's exceptionDetails - written as lines the way the
//!   console printed them (src/console/printer.zig), so a harness's readers
//!   read the same text they read before: console.log's strings as they
//!   are, the Formatter's %s %d %i %f %o %O %c, "Uncaught <value>" and
//!   "Uncaught (in promise) <value>", a frame's message marked
//!   `[frame <url>] ` and a worker's `[worker <url>] `, a group's messages
//!   indented. It is presentation of what CDP sent, in the harness: nothing
//!   is evaluated in the page to print it, so an object is printed from its
//!   RemoteObject preview (one level deep) where the console inspected it;
//! - `Conversation`: one run as a thread body - the endpoint read from the
//!   crane's log file, then attach, navigate, the expressions in order, and
//!   Browser.close - while the harness's own thread watches the process and
//!   its deadline (ending the crane ends the conversation: its socket
//!   closes).

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const json = std.json;
const cdp_ws = @import("cdp_ws");

/// The switches every crane a harness starts gets, before its own: CDP on
/// any free port (Chrome's `--remote-debugging-port=0`), no MCP listener.
pub const listener_switches = [_][]const u8{ "--remote-debugging-port=0", "--mcp-port=off" };

/// A crane's command line: the binary, `listener_switches`, then `extra`
/// (in `arena`). No URL: the harness navigates the first window itself.
pub fn argv(arena: Allocator, crane: []const u8, extra: []const []const u8) ![]const []const u8 {
    const out = try arena.alloc([]const u8, 1 + listener_switches.len + extra.len);
    out[0] = crane;
    @memcpy(out[1..][0..listener_switches.len], &listener_switches);
    @memcpy(out[1 + listener_switches.len ..], extra);
    return out;
}

/// Where a crane's browser target listens.
pub const Endpoint = struct {
    port: u16,
    /// "/devtools/browser/<id>", a slice of the log it was read from.
    path: []const u8,
};

/// The banner line's start (tools/crane.zig writeStartupBanner).
pub const listening_line = "DevTools listening on ";

/// The endpoint of the first whole "DevTools listening on ws://..." line of
/// `log`; null until such a line has its newline.
pub fn endpointIn(log: []const u8) ?Endpoint {
    var start: usize = 0;
    while (std.mem.indexOfScalarPos(u8, log, start, '\n')) |end| : (start = end + 1) {
        const line = std.mem.trimEnd(u8, log[start..end], "\r");
        if (!std.mem.startsWith(u8, line, listening_line)) continue;
        const url = line[listening_line.len..];
        const scheme = "ws://";
        if (!std.mem.startsWith(u8, url, scheme)) return null;
        const rest = url[scheme.len..];
        const slash = std.mem.indexOfScalar(u8, rest, '/') orelse return null;
        const authority = rest[0..slash];
        const colon = std.mem.lastIndexOfScalar(u8, authority, ':') orelse return null;
        const port = std.fmt.parseInt(u16, authority[colon + 1 ..], 10) catch return null;
        return .{ .port = port, .path = rest[slash..] };
    }
    return null;
}

// ============================================================================
// The page's output, as the console printed it
// ============================================================================

fn get(v: json.Value, name: []const u8) ?json.Value {
    if (v != .object) return null;
    return v.object.get(name);
}

fn str(v: ?json.Value) ?[]const u8 {
    const value = v orelse return null;
    return if (value == .string) value.string else null;
}

fn intOf(v: ?json.Value) ?i64 {
    const value = v orelse return null;
    return if (value == .integer) value.integer else null;
}

fn boolOf(v: ?json.Value) bool {
    const value = v orelse return false;
    return value == .bool and value.bool;
}

fn itemsOf(v: ?json.Value) []const json.Value {
    const value = v orelse return &.{};
    return if (value == .array) value.array.items else &.{};
}

/// One Runtime.consoleAPICalled's lines (`params` the event's), each
/// indented by `depth.*` levels of two spaces, the first after `mark`; a
/// group's start takes a level, its end gives one back (Console Standard
/// 1.2.x group, groupEnd), as the console's printer did.
pub fn writeConsoleCall(out: *Io.Writer, scratch: Allocator, params: json.Value, mark: []const u8, depth: *usize) !void {
    const kind = str(get(params, "type")) orelse "log";
    if (std.mem.eql(u8, kind, "endGroup")) {
        depth.* -|= 1;
        return;
    }
    if (std.mem.eql(u8, kind, "clear")) return;
    const args = itemsOf(get(params, "args"));
    var line: Io.Writer.Allocating = .init(scratch);
    defer line.deinit();
    // console.assert's Logger("assert", data) prepends "Assertion failed"
    // (Console Standard 1.1.1 assert, steps 3-5).
    if (std.mem.eql(u8, kind, "assert")) try line.writer.writeAll(if (args.len > 0) "Assertion failed: " else "Assertion failed");
    try formatArgs(&line.writer, args);
    try writeLines(out, mark, line.written(), depth.*);
    if (std.mem.eql(u8, kind, "startGroup") or std.mem.eql(u8, kind, "startGroupCollapsed")) depth.* += 1;
}

/// An exception's lines - a Runtime.exceptionThrown's exceptionDetails, or
/// an evaluation's: "Uncaught" ("Uncaught (in promise)" for a rejection,
/// the text the engine gives), then the value as the console printed it,
/// an Error as its stack, a string quoted.
pub fn writeException(out: *Io.Writer, scratch: Allocator, details: json.Value, mark: []const u8) !void {
    const text = str(get(details, "text")) orelse "Uncaught";
    var line: Io.Writer.Allocating = .init(scratch);
    defer line.deinit();
    if (get(details, "exception")) |exception| {
        try line.writer.print("{s} ", .{text});
        try printValue(&line.writer, exception, false);
    } else if (std.mem.startsWith(u8, text, "Uncaught")) {
        try line.writer.writeAll(text);
    } else {
        try line.writer.print("Uncaught {s}", .{text});
    }
    try writeLines(out, mark, line.written(), 0);
}

/// `text`, line by line, each indented by `depth` levels, the first after
/// `mark`.
fn writeLines(out: *Io.Writer, mark: []const u8, text: []const u8, depth: usize) !void {
    var lines = std.mem.splitScalar(u8, text, '\n');
    var first = true;
    while (lines.next()) |l| {
        try out.splatByteAll(' ', depth * 2);
        if (first) try out.writeAll(mark);
        try out.writeAll(l);
        try out.writeByte('\n');
        first = false;
    }
}

/// Logger step 3 and the Printer (Console Standard 2.1, 2.2.1, 2.2.3), as
/// the console's printer applied them (printer.zig formatLogged): a first
/// argument that is a string and has others after it is the Formatter's
/// target; the arguments no specifier took follow, each after a space.
fn formatArgs(w: *Io.Writer, args: []const json.Value) !void {
    if (args.len > 1) if (stringValue(args[0])) |target| {
        const rest = try formatter(w, target, args[1..]);
        for (rest) |arg| {
            try w.writeByte(' ');
            try printValue(w, arg, true);
        }
        return;
    };
    for (args, 0..) |arg, i| {
        if (i > 0) try w.writeByte(' ');
        try printValue(w, arg, true);
    }
}

fn stringValue(o: json.Value) ?[]const u8 {
    const t = str(get(o, "type")) orelse return null;
    if (!std.mem.eql(u8, t, "string")) return null;
    return str(get(o, "value"));
}

/// The Formatter over `target`, scanned once left to right as the browsers
/// and the console's printer scan it (printer.zig `formatter`): each of
/// %s %d %i %f %o %O %c takes the next argument; %% and any other `%x`
/// stay as they are. Returns the arguments left.
fn formatter(w: *Io.Writer, target: []const u8, args: []const json.Value) ![]const json.Value {
    var rest = args;
    var i: usize = 0;
    var literal_start: usize = 0;
    while (i < target.len) {
        if (target[i] != '%' or i + 1 >= target.len or rest.len == 0) {
            i += 1;
            continue;
        }
        const specifier = target[i + 1];
        switch (specifier) {
            's', 'd', 'i', 'f', 'o', 'O', 'c' => {},
            else => {
                i += 1;
                continue;
            },
        }
        try w.writeAll(target[literal_start..i]);
        const current = rest[0];
        rest = rest[1..];
        switch (specifier) {
            // "%s: ... Call(%String%, undefined, « current »)".
            's' => try w.writeAll(toStringText(current)),
            // "%d or %i: ... a Symbol is NaN, otherwise Call(%parseInt%,
            // undefined, « current, 10 »)".
            'd', 'i' => try number(w, if (isSymbol(current)) std.math.nan(f64) else parseInt(toStringText(current))),
            // "%f: ... Call(%parseFloat%, undefined, « current »)".
            'f' => try number(w, if (isSymbol(current)) std.math.nan(f64) else parseFloat(toStringText(current))),
            'o', 'O' => try printValue(w, current, true),
            // "%c": nothing to style; it takes its argument and prints nothing.
            'c' => {},
            else => unreachable,
        }
        i += 2;
        literal_start = i;
    }
    try w.writeAll(target[literal_start..]);
    return rest;
}

fn isSymbol(o: json.Value) bool {
    return std.mem.eql(u8, str(get(o, "type")) orelse "", "symbol");
}

/// ToString of a RemoteObject as far as CDP tells it: a primitive's own
/// text, an object's description.
fn toStringText(o: json.Value) []const u8 {
    const t = str(get(o, "type")) orelse "undefined";
    if (std.mem.eql(u8, t, "string")) return str(get(o, "value")) orelse "";
    if (std.mem.eql(u8, t, "undefined")) return "undefined";
    if (std.mem.eql(u8, t, "boolean")) return if (boolOf(get(o, "value"))) "true" else "false";
    if (std.mem.eql(u8, t, "bigint")) {
        const text = str(get(o, "unserializableValue")) orelse str(get(o, "description")) orelse "0n";
        return if (std.mem.endsWith(u8, text, "n")) text[0 .. text.len - 1] else text;
    }
    if (std.mem.eql(u8, str(get(o, "subtype")) orelse "", "null")) return "null";
    return str(get(o, "unserializableValue")) orelse str(get(o, "description")) orelse "";
}

/// One RemoteObject as the console's printer printed it: a string as it is
/// at the top of a console.log (`raw`), else quoted; numbers as ECMAScript
/// prints them, -0 as -0; 1n; an Error as its stack; a function as
/// `[Function: name]`; an array or an object from its preview.
fn printValue(w: *Io.Writer, o: json.Value, raw: bool) Io.Writer.Error!void {
    const t = str(get(o, "type")) orelse "undefined";
    const subtype = str(get(o, "subtype")) orelse "";
    if (std.mem.eql(u8, t, "undefined")) return w.writeAll("undefined");
    if (std.mem.eql(u8, t, "string")) {
        const text = str(get(o, "value")) orelse "";
        return if (raw) w.writeAll(text) else quoted(w, text);
    }
    if (std.mem.eql(u8, t, "number") or std.mem.eql(u8, t, "bigint") or std.mem.eql(u8, t, "boolean")) {
        if (str(get(o, "unserializableValue"))) |u| return w.writeAll(u);
        if (str(get(o, "description"))) |d| return w.writeAll(d);
        if (get(o, "value")) |v| switch (v) {
            .integer => |n| return w.print("{d}", .{n}),
            .float => |f| return number(w, f),
            .bool => |b| return w.writeAll(if (b) "true" else "false"),
            .number_string => |s| return w.writeAll(s),
            else => {},
        };
        return w.writeAll(t);
    }
    if (std.mem.eql(u8, t, "symbol")) return w.writeAll(str(get(o, "description")) orelse "Symbol()");
    if (std.mem.eql(u8, t, "function")) return function(w, str(get(o, "description")) orelse "");
    if (std.mem.eql(u8, subtype, "null")) return w.writeAll("null");
    if (std.mem.eql(u8, subtype, "error")) return w.writeAll(str(get(o, "description")) orelse "Error");
    if (get(o, "preview")) |p| return preview(w, p, str(get(o, "description")) orelse "");
    return w.writeAll(str(get(o, "description")) orelse "Object");
}

/// An ObjectPreview (one level: what V8 previews), in the printer's
/// notation: `[1, 'a', Array(2)]`, `{a: 1, 'b-c': {…}}`, `Map(1) {'k' =>
/// 1}`, `Set(2) {1, 2}`; an object of another class is named first; a
/// preview that stops short ends in `…`.
fn preview(w: *Io.Writer, p: json.Value, description: []const u8) Io.Writer.Error!void {
    const subtype = str(get(p, "subtype")) orelse "";
    const props = itemsOf(get(p, "properties"));
    const overflow = boolOf(get(p, "overflow"));
    if (std.mem.eql(u8, subtype, "array") or std.mem.eql(u8, subtype, "typedarray")) {
        try w.writeByte('[');
        for (props, 0..) |prop, i| {
            if (i > 0) try w.writeAll(", ");
            try propertyValue(w, prop);
        }
        if (overflow) try w.writeAll(if (props.len > 0) ", …" else "…");
        return w.writeByte(']');
    }
    if (get(p, "entries")) |entries| {
        try w.print("{s} {{", .{description});
        for (itemsOf(entries), 0..) |entry, i| {
            if (i > 0) try w.writeAll(", ");
            if (get(entry, "key")) |key| {
                try previewPrimitive(w, key);
                try w.writeAll(" => ");
            }
            if (get(entry, "value")) |v| try previewPrimitive(w, v);
        }
        if (overflow) try w.writeAll(if (itemsOf(entries).len > 0) ", …" else "…");
        return w.writeByte('}');
    }
    if (subtype.len > 0) return w.writeAll(description);
    if (description.len > 0 and !std.mem.eql(u8, description, "Object")) try w.print("{s} ", .{description});
    try w.writeByte('{');
    for (props, 0..) |prop, i| {
        if (i > 0) try w.writeAll(", ");
        const name = str(get(prop, "name")) orelse "";
        if (isIdentifier(name)) try w.writeAll(name) else try quoted(w, name);
        try w.writeAll(": ");
        try propertyValue(w, prop);
    }
    if (overflow) try w.writeAll(if (props.len > 0) ", …" else "…");
    try w.writeByte('}');
}

/// A PropertyPreview's value: a primitive's text (a string quoted), a
/// nested object as V8 abbreviates it (`Array(2)`, `{…}`).
fn propertyValue(w: *Io.Writer, prop: json.Value) Io.Writer.Error!void {
    const t = str(get(prop, "type")) orelse "undefined";
    const text = str(get(prop, "value")) orelse "";
    const subtype = str(get(prop, "subtype")) orelse "";
    if (std.mem.eql(u8, t, "string")) return quoted(w, text);
    if (std.mem.eql(u8, t, "object")) {
        if (std.mem.eql(u8, subtype, "null")) return w.writeAll("null");
        if (get(prop, "valuePreview")) |nested| return preview(w, nested, text);
        if (subtype.len > 0) return w.writeAll(text);
        return w.writeAll(if (text.len > 0 and !std.mem.eql(u8, text, "Object")) text else "{…}");
    }
    if (std.mem.eql(u8, t, "function")) return w.writeAll("[Function]");
    if (std.mem.eql(u8, t, "undefined")) return w.writeAll("undefined");
    return w.writeAll(text);
}

/// A map's or set's entry key or value (an ObjectPreview of a primitive,
/// or of an object).
fn previewPrimitive(w: *Io.Writer, p: json.Value) Io.Writer.Error!void {
    const t = str(get(p, "type")) orelse "undefined";
    const description = str(get(p, "description")) orelse "";
    const subtype: []const u8 = str(get(p, "subtype")) orelse "";
    if (std.mem.eql(u8, t, "string")) return quoted(w, description);
    if (std.mem.eql(u8, t, "object") and get(p, "properties") != null and subtype.len == 0) return preview(w, p, description);
    return w.writeAll(description);
}

/// `[Function: name]`, `[Function (anonymous)]` or `[class Name]`, from a
/// function's source text (its RemoteObject description).
fn function(w: *Io.Writer, description: []const u8) Io.Writer.Error!void {
    var s = std.mem.trimStart(u8, description, " \t\n");
    if (std.mem.startsWith(u8, s, "class")) {
        s = std.mem.trimStart(u8, s["class".len..], " ");
        const end = identifierEnd(s);
        return if (end > 0) w.print("[class {s}]", .{s[0..end]}) else w.writeAll("[class (anonymous)]");
    }
    if (std.mem.startsWith(u8, s, "async ")) s = std.mem.trimStart(u8, s["async ".len..], " ");
    if (std.mem.startsWith(u8, s, "function")) s = std.mem.trimStart(u8, s["function".len..], " *");
    const end = identifierEnd(s);
    const after = std.mem.trimStart(u8, s[end..], " ");
    if (end > 0 and after.len > 0 and after[0] == '(') return w.print("[Function: {s}]", .{s[0..end]});
    return w.writeAll("[Function (anonymous)]");
}

fn identifierEnd(s: []const u8) usize {
    var end: usize = 0;
    while (end < s.len and (std.ascii.isAlphanumeric(s[end]) or s[end] == '_' or s[end] == '$')) end += 1;
    if (end > 0 and std.ascii.isDigit(s[0])) return 0;
    return end;
}

fn isIdentifier(name: []const u8) bool {
    return name.len > 0 and identifierEnd(name) == name.len;
}

/// `text` in single quotes, its quotes and controls escaped (printer.zig
/// `quoted`).
fn quoted(w: *Io.Writer, text: []const u8) Io.Writer.Error!void {
    try w.writeByte('\'');
    for (text) |c| switch (c) {
        '\'' => try w.writeAll("\\'"),
        '\\' => try w.writeAll("\\\\"),
        '\n' => try w.writeAll("\\n"),
        '\r' => try w.writeAll("\\r"),
        '\t' => try w.writeAll("\\t"),
        0...8, 11, 12, 14...0x1f, 0x7f => try w.print("\\x{x:0>2}", .{c}),
        else => try w.writeByte(c),
    };
    try w.writeByte('\'');
}

/// A Number as ECMAScript's Number::toString prints it, -0 as -0.
fn number(w: *Io.Writer, n: f64) Io.Writer.Error!void {
    if (std.math.isNan(n)) return w.writeAll("NaN");
    if (std.math.isInf(n)) return w.writeAll(if (n > 0) "Infinity" else "-Infinity");
    if (n == 0) return w.writeAll(if (std.math.signbit(n)) "-0" else "0");
    return w.print("{d}", .{n});
}

/// ECMAScript parseInt(string, 10) over `text` (printer.zig `parseInt`).
fn parseInt(text: []const u8) f64 {
    var s = trimStart(text);
    var sign: f64 = 1;
    if (s.len > 0 and (s[0] == '-' or s[0] == '+')) {
        if (s[0] == '-') sign = -1;
        s = s[1..];
    }
    var end: usize = 0;
    while (end < s.len and std.ascii.isDigit(s[end])) end += 1;
    if (end == 0) return std.math.nan(f64);
    const magnitude = std.fmt.parseFloat(f64, s[0..end]) catch return std.math.nan(f64);
    return sign * magnitude;
}

/// ECMAScript parseFloat(string) over `text` (printer.zig `parseFloat`).
fn parseFloat(text: []const u8) f64 {
    const s = trimStart(text);
    var at: usize = 0;
    var negative = false;
    if (at < s.len and (s[at] == '-' or s[at] == '+')) {
        negative = s[at] == '-';
        at += 1;
    }
    if (std.mem.startsWith(u8, s[at..], "Infinity")) return if (negative) -std.math.inf(f64) else std.math.inf(f64);
    const int_start = at;
    while (at < s.len and std.ascii.isDigit(s[at])) at += 1;
    const int_digits = s[int_start..at];
    var fraction_digits: []const u8 = "";
    if (at < s.len and s[at] == '.') {
        const fraction_start = at + 1;
        var fraction_end = fraction_start;
        while (fraction_end < s.len and std.ascii.isDigit(s[fraction_end])) fraction_end += 1;
        fraction_digits = s[fraction_start..fraction_end];
        if (int_digits.len + fraction_digits.len > 0) at = fraction_end;
    }
    if (int_digits.len + fraction_digits.len == 0) return std.math.nan(f64);
    var exponent: []const u8 = "";
    if (at < s.len and (s[at] == 'e' or s[at] == 'E')) {
        var exponent_end = at + 1;
        if (exponent_end < s.len and (s[exponent_end] == '-' or s[exponent_end] == '+')) exponent_end += 1;
        const exponent_digits = exponent_end;
        while (exponent_end < s.len and std.ascii.isDigit(s[exponent_end])) exponent_end += 1;
        if (exponent_end > exponent_digits) exponent = s[at..exponent_end];
    }
    var buffer: [512]u8 = undefined;
    const literal = std.fmt.bufPrint(&buffer, "{s}.{s}{s}", .{
        if (int_digits.len == 0) "0" else int_digits,
        if (fraction_digits.len == 0) "0" else fraction_digits,
        exponent,
    }) catch return std.math.nan(f64);
    const magnitude = std.fmt.parseFloat(f64, literal) catch return std.math.nan(f64);
    return if (negative) -magnitude else magnitude;
}

/// TrimString(s, start) for ECMAScript's white space and line terminators
/// in UTF-8 (printer.zig `trimStart`).
fn trimStart(text: []const u8) []const u8 {
    var s = text;
    while (s.len > 0) {
        if (std.mem.indexOfScalar(u8, " \t\n\r\x0b\x0c", s[0]) != null) {
            s = s[1..];
        } else if (std.mem.startsWith(u8, s, "\u{a0}") or std.mem.startsWith(u8, s, "\u{feff}") or
            std.mem.startsWith(u8, s, "\u{2028}") or std.mem.startsWith(u8, s, "\u{2029}"))
        {
            s = s[std.unicode.utf8ByteSequenceLength(s[0]) catch 1 ..];
        } else break;
    }
    return s;
}

// ============================================================================
// The driver
// ============================================================================

/// A point in time a wait ends at.
pub const Deadline = struct {
    at: Io.Timestamp,

    pub fn after(io: Io, ms: u64) Deadline {
        return .{ .at = Io.Timestamp.now(io, .awake).addDuration(.fromMilliseconds(@intCast(@min(ms, std.math.maxInt(i64))))) };
    }

    fn leftMs(d: Deadline, io: Io) i64 {
        return Io.Timestamp.now(io, .awake).durationTo(d.at).toMilliseconds();
    }
};

/// How a navigation ended for the harness.
pub const Loaded = enum {
    /// The main frame's load event fired.
    loaded,
    /// Not within the deadline: the harness went on.
    load_timeout,
    /// Page.navigate answered with an errorText.
    failed,
};

pub const Driver = struct {
    gpa: Allocator,
    io: Io,
    ws: *cdp_ws.WebSocket,
    /// The page's output, a line at a time, flushed after each message.
    out: *Io.Writer,
    /// What lives as long as the driver: session and frame ids, URLs, marks.
    state: std.heap.ArenaAllocator,
    next_id: u32 = 1,
    page_session: []const u8 = "",
    top_frame: []const u8 = "",
    /// Frame id -> its document's URL (Page.frameNavigated).
    frames: std.StringHashMapUnmanaged([]const u8) = .empty,
    /// An execution context -> its frame id (Runtime.executionContextCreated).
    contexts: std.AutoHashMapUnmanaged(Key, []const u8) = .empty,
    /// A worker's (or out-of-process frame's) session -> its mark.
    children: std.StringHashMapUnmanaged(Child) = .empty,
    /// An execution context's console group depth.
    depths: std.AutoHashMapUnmanaged(Key, usize) = .empty,
    load_fired: bool = false,
    /// The message of the last command that answered with an error.
    last_error: []const u8 = "",

    const Key = struct { session: u32, context: i64 };
    const Child = struct { index: u32, mark: []const u8 };
    const page_index: u32 = 0;
    const other_index: u32 = std.math.maxInt(u32);

    /// Connect to the crane's browser endpoint. `out` must outlive the driver.
    pub fn connect(gpa: Allocator, io: Io, endpoint: Endpoint, out: *Io.Writer) !*Driver {
        const ws = try gpa.create(cdp_ws.WebSocket);
        errdefer gpa.destroy(ws);
        try ws.connect(io, endpoint.port, endpoint.path);
        errdefer ws.close();
        const self = try gpa.create(Driver);
        self.* = .{ .gpa = gpa, .io = io, .ws = ws, .out = out, .state = .init(gpa) };
        return self;
    }

    pub fn deinit(self: *Driver) void {
        const gpa = self.gpa;
        self.ws.close();
        gpa.destroy(self.ws);
        self.state.deinit();
        gpa.destroy(self);
    }

    /// Attach to the crane's first page: its flat session, Page and Runtime
    /// enabled, its workers attached as they start. The first window is
    /// opened after the banner is printed (tools/crane.zig), so the targets
    /// are asked for until a page is there, at most until `deadline`.
    pub fn attach(self: *Driver, deadline: Deadline) !void {
        var reply: std.heap.ArenaAllocator = .init(self.gpa);
        defer reply.deinit();
        const a = self.state.allocator();
        var target_id: []const u8 = "";
        while (target_id.len == 0) {
            _ = reply.reset(.retain_capacity);
            const result = (try self.call(reply.allocator(), "Target.getTargets", "{}", null, deadline)) orelse return error.NoPage;
            if (firstPage(result)) |id| {
                target_id = try a.dupe(u8, id);
                break;
            }
            if (deadline.leftMs(self.io) <= 0) return error.NoPage;
            Io.sleep(self.io, .fromMilliseconds(50), .awake) catch {};
        }
        const attach_params = try std.fmt.allocPrint(reply.allocator(), "{{\"targetId\":{f},\"flatten\":true}}", .{std.json.fmt(target_id, .{})});
        const attached = (try self.call(reply.allocator(), "Target.attachToTarget", attach_params, null, deadline)) orelse return error.NoPage;
        self.page_session = try a.dupe(u8, str(get(attached, "sessionId")) orelse return error.NoPage);
        const session = self.page_session;
        _ = (try self.call(reply.allocator(), "Page.enable", "{}", session, deadline)) orelse return error.NoPage;
        _ = (try self.call(reply.allocator(), "Runtime.enable", "{}", session, deadline)) orelse return error.NoPage;
        _ = (try self.call(reply.allocator(), "Target.setAutoAttach", "{\"autoAttach\":true,\"waitForDebuggerOnStart\":false,\"flatten\":true}", session, deadline)) orelse return error.NoPage;
    }

    fn firstPage(result: json.Value) ?[]const u8 {
        for (itemsOf(get(result, "targetInfos"))) |info| {
            if (std.mem.eql(u8, str(get(info, "type")) orelse "", "page")) return str(get(info, "targetId"));
        }
        return null;
    }

    /// Page.navigate to `url`, then wait for the main frame's load event at
    /// most `load_timeout_ms` (the console's load wait, which ended its
    /// wait at --timeout and went on to the input).
    pub fn navigate(self: *Driver, url: []const u8, load_timeout_ms: u64) !Loaded {
        var reply: std.heap.ArenaAllocator = .init(self.gpa);
        defer reply.deinit();
        self.load_fired = false;
        const deadline: Deadline = .after(self.io, load_timeout_ms);
        const params = try std.fmt.allocPrint(reply.allocator(), "{{\"url\":{f}}}", .{std.json.fmt(url, .{})});
        const result = (try self.call(reply.allocator(), "Page.navigate", params, self.page_session, deadline)) orelse return self.loadTimeout(load_timeout_ms);
        if (str(get(result, "errorText"))) |error_text| if (error_text.len > 0) {
            try self.out.print("Navigation failed for {s}: {s}\n", .{ url, error_text });
            try self.out.flush();
            return .failed;
        };
        while (!self.load_fired) {
            if (!try self.pump(deadline)) return self.loadTimeout(load_timeout_ms);
        }
        return .loaded;
    }

    fn loadTimeout(self: *Driver, ms: u64) !Loaded {
        try self.out.print("(the page has not finished loading after {d} ms: the harness stopped waiting)\n", .{ms});
        try self.out.flush();
        return .load_timeout;
    }

    /// Runtime.evaluate `expression` in the page as Chrome DevTools'
    /// console evaluates a typed line - REPL mode, its promise awaited - and
    /// write its exception, if it threw, as the console printed one. Waits
    /// at most `timeout_ms` (null: as long as the page takes), then goes on,
    /// as the console stopped waiting for a promise at its --timeout; the
    /// late answer is dropped.
    pub fn evaluate(self: *Driver, expression: []const u8, timeout_ms: ?u64) !void {
        var reply: std.heap.ArenaAllocator = .init(self.gpa);
        defer reply.deinit();
        const params = try std.fmt.allocPrint(reply.allocator(), "{{\"expression\":{f},\"replMode\":true,\"awaitPromise\":true}}", .{std.json.fmt(expression, .{})});
        const deadline: ?Deadline = if (timeout_ms) |ms| .after(self.io, ms) else null;
        const answered = self.call(reply.allocator(), "Runtime.evaluate", params, self.page_session, deadline) catch |err| switch (err) {
            error.CdpCommandFailed => {
                try self.out.print("(the evaluation failed: {s})\n", .{self.last_error});
                try self.out.flush();
                return;
            },
            else => return err,
        };
        const result = answered orelse {
            try self.out.print("(the evaluation was still pending after {d} ms: the harness stopped waiting)\n", .{timeout_ms.?});
            try self.out.flush();
            return;
        };
        if (get(result, "exceptionDetails")) |details| {
            try writeException(self.out, reply.allocator(), details, "");
            try self.out.flush();
        }
    }

    /// Browser.close: the crane ends its pages and exits.
    pub fn closeBrowser(self: *Driver) void {
        _ = self.send("Browser.close", "{}", null) catch {};
    }

    fn send(self: *Driver, method: []const u8, params: []const u8, session: ?[]const u8) !u32 {
        const id = self.next_id;
        self.next_id += 1;
        var msg: Io.Writer.Allocating = .init(self.gpa);
        defer msg.deinit();
        try msg.writer.print("{{\"id\":{d},", .{id});
        if (session) |s| try msg.writer.print("\"sessionId\":{f},", .{std.json.fmt(s, .{})});
        try msg.writer.print("\"method\":\"{s}\",\"params\":{s}}}", .{ method, params });
        try self.ws.sendText(msg.written());
        return id;
    }

    /// The next message (owned by `gpa`), or null once `deadline` passed
    /// with nothing to read.
    fn next(self: *Driver, deadline: ?Deadline) !?[]u8 {
        if (deadline) |d| if (self.ws.reader.interface.buffered().len == 0) {
            const left = d.leftMs(self.io);
            if (left <= 0) return null;
            var fds = [_]std.posix.pollfd{.{ .fd = self.ws.stream.socket.handle, .events = std.posix.POLL.IN, .revents = 0 }};
            if (try std.posix.poll(&fds, @intCast(@min(left, std.math.maxInt(i32)))) == 0) return null;
        };
        return try self.ws.readText(self.gpa);
    }

    /// Send `method` and read until its answer: its "result" (in `reply`),
    /// or null when `deadline` passed first. Events on the way are handled;
    /// other commands' answers are dropped. An error answer fails with
    /// error.CdpCommandFailed, its message in `last_error`.
    fn call(self: *Driver, reply: Allocator, method: []const u8, params: []const u8, session: ?[]const u8, deadline: ?Deadline) !?json.Value {
        const id = try self.send(method, params, session);
        while (true) {
            const text = (try self.next(deadline)) orelse return null;
            defer self.gpa.free(text);
            var scratch: std.heap.ArenaAllocator = .init(self.gpa);
            defer scratch.deinit();
            const msg = json.parseFromSliceLeaky(json.Value, scratch.allocator(), text, .{}) catch continue;
            if (msg != .object) continue;
            if (msg.object.get("id")) |answer_id| {
                if (answer_id != .integer or answer_id.integer != id) continue;
                if (msg.object.get("error")) |e| {
                    self.last_error = try self.state.allocator().dupe(u8, str(get(e, "message")) orelse "error");
                    return error.CdpCommandFailed;
                }
                const kept = try json.parseFromSliceLeaky(json.Value, reply, text, .{ .allocate = .alloc_always });
                return get(kept, "result") orelse .null;
            }
            try self.handleEvent(scratch.allocator(), msg);
        }
    }

    /// Read and handle one message; false once `deadline` passed first.
    fn pump(self: *Driver, deadline: ?Deadline) !bool {
        const text = (try self.next(deadline)) orelse return false;
        defer self.gpa.free(text);
        var scratch: std.heap.ArenaAllocator = .init(self.gpa);
        defer scratch.deinit();
        const msg = json.parseFromSliceLeaky(json.Value, scratch.allocator(), text, .{}) catch return true;
        if (msg == .object and msg.object.get("id") == null) try self.handleEvent(scratch.allocator(), msg);
        return true;
    }

    fn isPage(self: *const Driver, session: ?[]const u8) bool {
        const s = session orelse return false;
        return self.page_session.len > 0 and std.mem.eql(u8, s, self.page_session);
    }

    fn keyOf(self: *const Driver, session: ?[]const u8, context: ?i64) Key {
        const index: u32 = if (self.isPage(session)) page_index else if (session) |s| (if (self.children.get(s)) |c| c.index else other_index) else other_index;
        return .{ .session = index, .context = context orelse 0 };
    }

    /// The mark of a message from `key`'s context: a worker's, or a frame's
    /// that is not the page's main frame.
    fn markOf(self: *const Driver, scratch: Allocator, session: ?[]const u8, key: Key) ![]const u8 {
        if (!self.isPage(session)) {
            if (session) |s| if (self.children.get(s)) |c| return c.mark;
            return "";
        }
        const frame = self.contexts.get(key) orelse return "";
        if (self.top_frame.len == 0 or std.mem.eql(u8, frame, self.top_frame)) return "";
        return std.fmt.allocPrint(scratch, "[frame {s}] ", .{self.frames.get(frame) orelse ""});
    }

    fn handleEvent(self: *Driver, scratch: Allocator, msg: json.Value) !void {
        const method = str(msg.object.get("method")) orelse return;
        const params = msg.object.get("params") orelse return;
        const session = str(msg.object.get("sessionId"));
        const a = self.state.allocator();
        if (std.mem.eql(u8, method, "Runtime.consoleAPICalled")) {
            const key = self.keyOf(session, intOf(get(params, "executionContextId")));
            const depth = try self.depths.getOrPut(a, key);
            if (!depth.found_existing) depth.value_ptr.* = 0;
            try writeConsoleCall(self.out, scratch, params, try self.markOf(scratch, session, key), depth.value_ptr);
            try self.out.flush();
        } else if (std.mem.eql(u8, method, "Runtime.exceptionThrown")) {
            const details = get(params, "exceptionDetails") orelse return;
            const key = self.keyOf(session, intOf(get(details, "executionContextId")));
            try writeException(self.out, scratch, details, try self.markOf(scratch, session, key));
            try self.out.flush();
        } else if (std.mem.eql(u8, method, "Runtime.executionContextCreated")) {
            const context = get(params, "context") orelse return;
            const id = intOf(get(context, "id")) orelse return;
            const frame = str(get(get(context, "auxData") orelse return, "frameId")) orelse return;
            try self.contexts.put(a, self.keyOf(session, id), try a.dupe(u8, frame));
        } else if (std.mem.eql(u8, method, "Page.frameNavigated")) {
            if (!self.isPage(session)) return;
            const frame = get(params, "frame") orelse return;
            const id = try a.dupe(u8, str(get(frame, "id")) orelse return);
            try self.frames.put(a, id, try a.dupe(u8, str(get(frame, "url")) orelse ""));
            if (get(frame, "parentId") == null) self.top_frame = id;
        } else if (std.mem.eql(u8, method, "Page.loadEventFired")) {
            if (self.isPage(session)) self.load_fired = true;
        } else if (std.mem.eql(u8, method, "Target.attachedToTarget")) {
            const child = str(get(params, "sessionId")) orelse return;
            const info = get(params, "targetInfo") orelse return;
            const kind = str(get(info, "type")) orelse "";
            const url = str(get(info, "url")) orelse "";
            const mark = if (std.mem.eql(u8, kind, "worker") or std.mem.eql(u8, kind, "shared_worker") or std.mem.eql(u8, kind, "service_worker"))
                try std.fmt.allocPrint(a, "[worker {s}] ", .{url})
            else if (std.mem.eql(u8, kind, "iframe"))
                try std.fmt.allocPrint(a, "[frame {s}] ", .{url})
            else
                null;
            if (mark) |m| {
                try self.children.put(a, try a.dupe(u8, child), .{ .index = self.children.count() + 1, .mark = m });
                _ = try self.send("Runtime.enable", "{}", child);
            }
            if (boolOf(get(params, "waitingForDebugger"))) _ = try self.send("Runtime.runIfWaitingForDebugger", "{}", child);
        }
    }
};

// ============================================================================
// One run
// ============================================================================

/// What a harness has a crane do with one page.
pub const Script = struct {
    url: []const u8,
    /// How long the load, and then each expression, is waited for before
    /// the harness goes on (the console's --timeout: "how long a load or an
    /// evaluation is waited for").
    timeout_ms: u64,
    /// Evaluated in order, each awaited (the console's input lines).
    expressions: []const []const u8,
    /// How long the crane may take to print its endpoint and open its
    /// first window.
    start_ms: u64 = 60_000,
};

/// How far a conversation got.
pub const Stage = enum { start, attach, navigate, evaluate, closed };

/// One crane's run with one page, as a thread body (`run`): its endpoint
/// read from `log_path` (the crane's stdout and stderr), then attach,
/// navigate, each expression, Browser.close. The page's output goes to
/// `out`. A crane that exits ends it (`exited`, set by the harness's
/// process watcher); a crane the harness ends closes its socket, which ends
/// it too.
pub const Conversation = struct {
    gpa: Allocator,
    io: Io,
    log_path: []const u8,
    out: *Io.Writer,
    script: Script,
    exited: *const std.atomic.Value(bool),
    done: std.atomic.Value(bool) = .init(false),
    /// Where it was when it ended.
    stage: Stage = .start,
    /// Why it ended before Browser.close (null: it closed the browser).
    err: ?anyerror = null,
    loaded: ?Loaded = null,

    pub fn run(self: *Conversation) void {
        defer self.done.store(true, .release);
        self.converse() catch |err| {
            self.err = err;
        };
    }

    fn converse(self: *Conversation) !void {
        var arena_state: std.heap.ArenaAllocator = .init(self.gpa);
        defer arena_state.deinit();
        const endpoint = try self.awaitEndpoint(arena_state.allocator());
        const driver = try Driver.connect(self.gpa, self.io, endpoint, self.out);
        defer driver.deinit();
        self.stage = .attach;
        try driver.attach(.after(self.io, self.script.start_ms));
        self.stage = .navigate;
        self.loaded = try driver.navigate(self.script.url, self.script.timeout_ms);
        self.stage = .evaluate;
        for (self.script.expressions) |expression| try driver.evaluate(expression, self.script.timeout_ms);
        self.stage = .closed;
        driver.closeBrowser();
    }

    /// The endpoint, once the crane has printed it (in `arena`).
    fn awaitEndpoint(self: *Conversation, arena: Allocator) !Endpoint {
        const deadline: Deadline = .after(self.io, self.script.start_ms);
        var buffer: [16 * 1024]u8 = undefined;
        while (true) {
            // The banner is the log's first lines; the page's log follows.
            const n = if (Io.Dir.cwd().openFile(self.io, self.log_path, .{})) |f| blk: {
                defer f.close(self.io);
                break :blk f.readPositionalAll(self.io, &buffer, 0) catch 0;
            } else |_| 0;
            if (endpointIn(buffer[0..n])) |e| return .{ .port = e.port, .path = try arena.dupe(u8, e.path) };
            if (self.exited.load(.acquire)) return error.CraneExited;
            if (deadline.leftMs(self.io) <= 0) return error.NoEndpoint;
            Io.sleep(self.io, .fromMilliseconds(50), .awake) catch {};
        }
    }

    /// One line for a harness's report when it ended early: where, and why.
    pub fn problem(self: *const Conversation, arena: Allocator) !?[]const u8 {
        const err = self.err orelse return null;
        return try std.fmt.allocPrint(arena, "the harness's CDP conversation with the crane ended at {t}: {t}", .{ self.stage, err });
    }
};

// ============================================================================
// A crane's CDP side, for the harnesses' tests
// ============================================================================

/// A crane's browser endpoint as the harnesses' tests meet it: one
/// WebSocket connection, answered by a script - a first page that appears
/// on the second Target.getTargets, a worker attached at setAutoAttach, a
/// page that logs from its frame, its main frame and its worker, an
/// uncaught TypeError, the load event (unless `no_load`), the first
/// evaluation's `result_line` logged (or no answer to it at all, with
/// `hang_first_evaluation`), the second evaluation throwing 1 -
/// and Browser.close, after which `closed` is set. The methods it got are
/// kept in order.
pub const FakeCrane = struct {
    io: Io,
    listener: Io.net.Server,
    thread: std.Thread = undefined,
    no_load: bool = false,
    /// Never answers the first Runtime.evaluate.
    hang_first_evaluation: bool = false,
    result_line: []const u8 = "CRANE-FW-RESULT {}",
    closed: std.atomic.Value(bool) = .init(false),
    methods: [32][64]u8 = undefined,
    method_lens: [32]usize = undefined,
    method_count: usize = 0,
    /// Each Runtime.evaluate's params, the first two.
    evaluate_params: [2][4096]u8 = undefined,
    evaluate_lens: [2]usize = .{ 0, 0 },
    navigated: [256]u8 = undefined,
    navigated_len: usize = 0,

    pub fn start(self: *FakeCrane) !void {
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
    }

    pub fn join(self: *FakeCrane) void {
        self.thread.join();
        self.listener.deinit(self.io);
    }

    pub fn port(self: *const FakeCrane) u16 {
        return self.listener.socket.address.getPort();
    }

    /// The banner line a crane on this endpoint prints.
    pub fn banner(self: *const FakeCrane, buffer: []u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "Crane 0.1.0 (fake)\n" ++ listening_line ++ "ws://127.0.0.1:{d}/devtools/browser/fake-id\nPress Ctrl-C to stop.\n", .{self.port()});
    }

    pub fn method(self: *const FakeCrane, i: usize) []const u8 {
        return self.methods[i][0..self.method_lens[i]];
    }

    fn serve(self: *FakeCrane) void {
        self.serveOrFail() catch {};
    }

    fn serveOrFail(self: *FakeCrane) !void {
        const io = self.io;
        const stream = try self.listener.accept(io);
        defer stream.close(io);
        var in_buf: [16 * 1024]u8 = undefined;
        var out_buf: [16 * 1024]u8 = undefined;
        var reader = stream.reader(io, &in_buf);
        var writer = stream.writer(io, &out_buf);
        var http: std.http.Server = .init(&reader.interface, &writer.interface);
        var request = try http.receiveHead();
        if (!std.mem.eql(u8, request.head.target, "/devtools/browser/fake-id")) return error.WrongPath;
        const key = switch (request.upgradeRequested()) {
            .websocket => |k| k orelse return error.NoKey,
            else => return error.NoUpgrade,
        };
        var ws = try request.respondWebSocket(.{ .key = key });
        try ws.flush();
        var get_targets: usize = 0;
        var evaluations: usize = 0;
        var copy: [8192]u8 = undefined;
        while (true) {
            const msg = ws.readSmallMessage() catch return;
            @memcpy(copy[0..msg.data.len], msg.data);
            const text = copy[0..msg.data.len];
            var arena_state: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
            defer arena_state.deinit();
            const parsed = try json.parseFromSliceLeaky(json.Value, arena_state.allocator(), text, .{});
            const id = intOf(get(parsed, "id")) orelse return error.NoId;
            const m = str(get(parsed, "method")) orelse return error.NoMethod;
            const session = str(get(parsed, "sessionId"));
            if (self.method_count < self.methods.len) {
                const n = @min(m.len, 64);
                @memcpy(self.methods[self.method_count][0..n], m[0..n]);
                self.method_lens[self.method_count] = n;
                self.method_count += 1;
            }
            var buf: [2048]u8 = undefined;
            if (std.mem.eql(u8, m, "Target.getTargets")) {
                get_targets += 1;
                // The first window is not there yet the first time.
                try answer(&ws, &buf, id, null, if (get_targets == 1) "{\"targetInfos\":[{\"targetId\":\"B\",\"type\":\"browser\",\"url\":\"\"}]}" else "{\"targetInfos\":[{\"targetId\":\"B\",\"type\":\"browser\",\"url\":\"\"},{\"targetId\":\"T1\",\"type\":\"page\",\"url\":\"about:blank\"}]}");
            } else if (std.mem.eql(u8, m, "Target.attachToTarget")) {
                try answer(&ws, &buf, id, null, "{\"sessionId\":\"P\"}");
            } else if (std.mem.eql(u8, m, "Runtime.enable") and session != null and std.mem.eql(u8, session.?, "W")) {
                try answer(&ws, &buf, id, "W", "{}");
                try event(&ws, &buf, "W", "Runtime.consoleAPICalled", "{\"type\":\"log\",\"args\":[{\"type\":\"string\",\"value\":\"worker up\"}],\"executionContextId\":1}");
            } else if (std.mem.eql(u8, m, "Runtime.enable")) {
                try event(&ws, &buf, "P", "Runtime.executionContextCreated", "{\"context\":{\"id\":1,\"origin\":\"://\",\"name\":\"\",\"auxData\":{\"isDefault\":true,\"type\":\"default\",\"frameId\":\"F\"}}}");
                try answer(&ws, &buf, id, "P", "{}");
            } else if (std.mem.eql(u8, m, "Target.setAutoAttach")) {
                try answer(&ws, &buf, id, "P", "{}");
                try event(&ws, &buf, "P", "Target.attachedToTarget", "{\"sessionId\":\"W\",\"targetInfo\":{\"targetId\":\"WT\",\"type\":\"worker\",\"url\":\"blob:worker\"},\"waitingForDebugger\":false}");
            } else if (std.mem.eql(u8, m, "Page.navigate")) {
                const url = str(get(get(parsed, "params") orelse return error.NoParams, "url")) orelse return error.NoUrl;
                @memcpy(self.navigated[0..url.len], url);
                self.navigated_len = url.len;
                try answer(&ws, &buf, id, "P", "{\"frameId\":\"F\",\"loaderId\":\"L\"}");
                var params_buf: [512]u8 = undefined;
                try event(&ws, &buf, "P", "Page.frameNavigated", try std.fmt.bufPrint(&params_buf, "{{\"frame\":{{\"id\":\"F\",\"loaderId\":\"L\",\"url\":{f}}}}}", .{std.json.fmt(url, .{})}));
                try event(&ws, &buf, "P", "Runtime.executionContextCreated", "{\"context\":{\"id\":2,\"auxData\":{\"isDefault\":true,\"type\":\"default\",\"frameId\":\"F\"}}}");
                try event(&ws, &buf, "P", "Page.frameNavigated", "{\"frame\":{\"id\":\"C\",\"parentId\":\"F\",\"loaderId\":\"L2\",\"url\":\"http://x/frame.html\"}}");
                try event(&ws, &buf, "P", "Runtime.executionContextCreated", "{\"context\":{\"id\":3,\"auxData\":{\"isDefault\":true,\"type\":\"default\",\"frameId\":\"C\"}}}");
                try event(&ws, &buf, "P", "Runtime.consoleAPICalled", "{\"type\":\"log\",\"args\":[{\"type\":\"string\",\"value\":\"in the frame\"}],\"executionContextId\":3}");
                try event(&ws, &buf, "P", "Runtime.consoleAPICalled", "{\"type\":\"log\",\"args\":[{\"type\":\"string\",\"value\":\"%s has %d tests\"},{\"type\":\"string\",\"value\":\"page\"},{\"type\":\"string\",\"value\":\"42.9\"}],\"executionContextId\":2}");
                try event(&ws, &buf, "P", "Runtime.exceptionThrown", "{\"timestamp\":1,\"exceptionDetails\":{\"exceptionId\":1,\"text\":\"Uncaught\",\"lineNumber\":0,\"columnNumber\":0,\"executionContextId\":2,\"exception\":{\"type\":\"object\",\"subtype\":\"error\",\"className\":\"TypeError\",\"description\":\"TypeError: thrown later\\n    at http://x/:1:1\"}}}");
                if (!self.no_load) try event(&ws, &buf, "P", "Page.loadEventFired", "{\"timestamp\":2}");
            } else if (std.mem.eql(u8, m, "Runtime.evaluate")) {
                const params_text = std.mem.indexOf(u8, text, "\"params\":") orelse 0;
                if (evaluations < 2) {
                    const p = text[params_text..];
                    const n = @min(p.len, 4096);
                    @memcpy(self.evaluate_params[evaluations][0..n], p[0..n]);
                    self.evaluate_lens[evaluations] = n;
                }
                evaluations += 1;
                if (evaluations == 1 and self.hang_first_evaluation) continue;
                if (evaluations == 1) {
                    var params_buf: [512]u8 = undefined;
                    try event(&ws, &buf, "P", "Runtime.consoleAPICalled", try std.fmt.bufPrint(&params_buf, "{{\"type\":\"log\",\"args\":[{{\"type\":\"string\",\"value\":{f}}}],\"executionContextId\":2}}", .{std.json.fmt(self.result_line, .{})}));
                    try answer(&ws, &buf, id, "P", "{\"result\":{\"type\":\"string\",\"value\":\"done\"}}");
                } else {
                    try answer(&ws, &buf, id, "P", "{\"result\":{\"type\":\"number\",\"value\":1,\"description\":\"1\"},\"exceptionDetails\":{\"exceptionId\":2,\"text\":\"Uncaught\",\"lineNumber\":0,\"columnNumber\":0,\"exception\":{\"type\":\"number\",\"value\":1,\"description\":\"1\"}}}");
                }
            } else if (std.mem.eql(u8, m, "Browser.close")) {
                try answer(&ws, &buf, id, null, "{}");
                self.closed.store(true, .release);
                return;
            } else {
                try answer(&ws, &buf, id, session, "{}");
            }
        }
    }

    fn answer(ws: *std.http.Server.WebSocket, buf: []u8, id: i64, session: ?[]const u8, result: []const u8) !void {
        const text = if (session) |s|
            try std.fmt.bufPrint(buf, "{{\"id\":{d},\"sessionId\":\"{s}\",\"result\":{s}}}", .{ id, s, result })
        else
            try std.fmt.bufPrint(buf, "{{\"id\":{d},\"result\":{s}}}", .{ id, result });
        try ws.writeMessage(text, .text);
    }

    fn event(ws: *std.http.Server.WebSocket, buf: []u8, session: []const u8, name: []const u8, params: []const u8) !void {
        try ws.writeMessage(try std.fmt.bufPrint(buf, "{{\"method\":\"{s}\",\"sessionId\":\"{s}\",\"params\":{s}}}", .{ name, session, params }), .text);
    }
};

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

test "argv: the crane, CDP on any free port and no MCP listener, then the harness's switches; no URL" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const got = try argv(arena_state.allocator(), "/bins/crane", &.{"--ca-bundle=/wpt/cacert.pem"});
    const want = [_][]const u8{ "/bins/crane", "--remote-debugging-port=0", "--mcp-port=off", "--ca-bundle=/wpt/cacert.pem" };
    try testing.expectEqual(want.len, got.len);
    for (want, got) |w, g| try testing.expectEqualStrings(w, g);
}

test "endpointIn: the browser endpoint from the crane's banner, once its line is whole" {
    const banner = "Crane 0.1.0 (abc1234)\nDevTools listening on ws://127.0.0.1:53211/devtools/browser/0f1e-2d3c\nPress Ctrl-C to stop.\n";
    const e = endpointIn(banner).?;
    try testing.expectEqual(@as(u16, 53211), e.port);
    try testing.expectEqualStrings("/devtools/browser/0f1e-2d3c", e.path);
    // Half a line is not read yet.
    try testing.expect(endpointIn("Crane 0.1.0\nDevTools listening on ws://127.0.0.1:532") == null);
    try testing.expect(endpointIn("Crane 0.1.0\nMCP listening on http://127.0.0.1:9223/mcp\n") == null);
    try testing.expect(endpointIn("") == null);
}

/// The lines `event` (a Runtime.consoleAPICalled's params, as JSON) prints.
fn printedCall(event_json: []const u8, mark: []const u8, depth: *usize) ![]u8 {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const params = try json.parseFromSliceLeaky(json.Value, arena_state.allocator(), event_json, .{});
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeConsoleCall(&out.writer, arena_state.allocator(), params, mark, depth);
    return testing.allocator.dupe(u8, out.written());
}

fn expectCall(event_json: []const u8, want: []const u8) !void {
    var depth: usize = 0;
    const got = try printedCall(event_json, "", &depth);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(want, got);
}

// The console's own output for the same calls (src/console/printer.zig:
// formatLogged, formatter, Printer.value; tests/repl/console_test.zig and
// page_output_test.zig), each from the arguments V8 sends for them.
test "console.log's arguments print as the console printed them: strings as they are, numbers, -0, NaN, 1n, undefined, null, booleans" {
    // console.log('logged')
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"string\",\"value\":\"logged\"}]}", "logged\n");
    // console.log('from a timer', 1 + 1)
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"string\",\"value\":\"from a timer\"},{\"type\":\"number\",\"value\":2,\"description\":\"2\"}]}", "from a timer 2\n");
    // console.log(-0, NaN, 1n, undefined, null, true, 'it\'s')
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"number\",\"unserializableValue\":\"-0\",\"description\":\"-0\"},{\"type\":\"number\",\"unserializableValue\":\"NaN\",\"description\":\"NaN\"},{\"type\":\"bigint\",\"unserializableValue\":\"1n\",\"description\":\"1n\"},{\"type\":\"undefined\"},{\"type\":\"object\",\"subtype\":\"null\",\"value\":null},{\"type\":\"boolean\",\"value\":true},{\"type\":\"string\",\"value\":\"it's\"}]}", "-0 NaN 1n undefined null true it's\n");
    // A message of several lines keeps them.
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"string\",\"value\":\"1 spec, 0 failures\\nFinished in 0.1 seconds\"}]}", "1 spec, 0 failures\nFinished in 0.1 seconds\n");
}

test "the Formatter: %s %d %i %f %o %O %c take their arguments in order, others stay, the rest follow" {
    // console.log('%s has %d tests (%i) at %f%c done', 'page', '42.9', -3.9, '3.25', 'color: red')
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"string\",\"value\":\"%s has %d tests (%i) at %f%c done\"},{\"type\":\"string\",\"value\":\"page\"},{\"type\":\"string\",\"value\":\"42.9\"},{\"type\":\"number\",\"value\":-3.9,\"description\":\"-3.9\"},{\"type\":\"string\",\"value\":\"3.25\"},{\"type\":\"string\",\"value\":\"color: red\"}]}", "page has 42 tests (-3) at 3.25 done\n");
    // %o and %O print the value as console.log does (a string as it is).
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"string\",\"value\":\"%o and %O\"},{\"type\":\"string\",\"value\":\"str\"},{\"type\":\"number\",\"value\":7,\"description\":\"7\"}]}", "str and 7\n");
    // Arguments no specifier takes follow, each after a space; %x and 100%
    // stay as they are; a %d of a Symbol is NaN, of nothing a number NaN.
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"string\",\"value\":\"%s\"},{\"type\":\"string\",\"value\":\"a\"},{\"type\":\"string\",\"value\":\"b\"},{\"type\":\"number\",\"value\":2,\"description\":\"2\"}]}", "a b 2\n");
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"string\",\"value\":\"100% %x %d %d\"},{\"type\":\"symbol\",\"description\":\"Symbol(s)\"},{\"type\":\"string\",\"value\":\"none\"}]}", "100% %x NaN NaN\n");
    // A first argument that is not a string is no format.
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"number\",\"value\":1,\"description\":\"1\"},{\"type\":\"string\",\"value\":\"%s\"}]}", "1 %s\n");
    // %d of -0 is -0, as the console printed it; %f of Infinity.
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"string\",\"value\":\"%d %f\"},{\"type\":\"string\",\"value\":\"-0\"},{\"type\":\"string\",\"value\":\"-Infinity\"}]}", "-0 -Infinity\n");
}

test "objects from their previews: an array, an object, a Map, a Set, a function, a class, an Error as its stack" {
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"object\",\"subtype\":\"array\",\"className\":\"Array\",\"description\":\"Array(4)\",\"preview\":{\"type\":\"object\",\"subtype\":\"array\",\"description\":\"Array(4)\",\"overflow\":false,\"properties\":[{\"name\":\"0\",\"type\":\"number\",\"value\":\"1\"},{\"name\":\"1\",\"type\":\"string\",\"value\":\"a\"},{\"name\":\"2\",\"type\":\"object\",\"value\":\"Array(2)\",\"subtype\":\"array\"},{\"name\":\"3\",\"type\":\"number\",\"value\":\"-0\"}]}}]}", "[1, 'a', Array(2), -0]\n");
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"object\",\"className\":\"Object\",\"description\":\"Object\",\"preview\":{\"type\":\"object\",\"description\":\"Object\",\"overflow\":false,\"properties\":[{\"name\":\"a\",\"type\":\"number\",\"value\":\"1\"},{\"name\":\"b-c\",\"type\":\"object\",\"value\":\"Object\"},{\"name\":\"s\",\"type\":\"string\",\"value\":\"it's\"},{\"name\":\"n\",\"type\":\"object\",\"subtype\":\"null\",\"value\":\"null\"}]}}]}", "{a: 1, 'b-c': {…}, s: 'it\\'s', n: null}\n");
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"object\",\"subtype\":\"map\",\"className\":\"Map\",\"description\":\"Map(1)\",\"preview\":{\"type\":\"object\",\"subtype\":\"map\",\"description\":\"Map(1)\",\"overflow\":false,\"properties\":[],\"entries\":[{\"key\":{\"type\":\"string\",\"description\":\"k\",\"overflow\":false,\"properties\":[]},\"value\":{\"type\":\"number\",\"description\":\"1\",\"overflow\":false,\"properties\":[]}}]}}]}", "Map(1) {'k' => 1}\n");
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"object\",\"subtype\":\"set\",\"className\":\"Set\",\"description\":\"Set(2)\",\"preview\":{\"type\":\"object\",\"subtype\":\"set\",\"description\":\"Set(2)\",\"overflow\":false,\"properties\":[],\"entries\":[{\"value\":{\"type\":\"number\",\"description\":\"1\",\"overflow\":false,\"properties\":[]}},{\"value\":{\"type\":\"number\",\"description\":\"2\",\"overflow\":false,\"properties\":[]}}]}}]}", "Set(2) {1, 2}\n");
    try expectCall("{\"type\":\"log\",\"args\":[{\"type\":\"function\",\"className\":\"Function\",\"description\":\"then(resolve) { resolve(2); }\"},{\"type\":\"function\",\"description\":\"() => 1\"},{\"type\":\"function\",\"description\":\"class A { }\"},{\"type\":\"function\",\"description\":\"async function* gen() {}\"}]}", "[Function: then] [Function (anonymous)] [class A] [Function: gen]\n");
    try expectCall("{\"type\":\"error\",\"args\":[{\"type\":\"object\",\"subtype\":\"error\",\"className\":\"Error\",\"description\":\"Error: boom\\n    at <anonymous>:1:13\"}]}", "Error: boom\n    at <anonymous>:1:13\n");
}

test "a group indents its messages until its end; an assertion says it failed" {
    var depth: usize = 0;
    const a = try printedCall("{\"type\":\"startGroup\",\"args\":[{\"type\":\"string\",\"value\":\"group\"}]}", "", &depth);
    defer testing.allocator.free(a);
    const b = try printedCall("{\"type\":\"log\",\"args\":[{\"type\":\"string\",\"value\":\"in it\\nand on\"}]}", "", &depth);
    defer testing.allocator.free(b);
    const c = try printedCall("{\"type\":\"endGroup\",\"args\":[]}", "", &depth);
    defer testing.allocator.free(c);
    const d = try printedCall("{\"type\":\"log\",\"args\":[{\"type\":\"string\",\"value\":\"out\"}]}", "[frame http://x/f.html] ", &depth);
    defer testing.allocator.free(d);
    try testing.expectEqualStrings("group\n", a);
    try testing.expectEqualStrings("  in it\n  and on\n", b);
    try testing.expectEqualStrings("", c);
    try testing.expectEqualStrings("[frame http://x/f.html] out\n", d);
    try testing.expectEqual(@as(usize, 0), depth);
    try expectCall("{\"type\":\"assert\",\"args\":[{\"type\":\"string\",\"value\":\"x is %d\"},{\"type\":\"number\",\"value\":2,\"description\":\"2\"}]}", "Assertion failed: x is 2\n");
}

fn expectException(details_json: []const u8, want: []const u8) !void {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const details = try json.parseFromSliceLeaky(json.Value, arena_state.allocator(), details_json, .{});
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeException(&out.writer, arena_state.allocator(), details, "");
    try testing.expectEqualStrings(want, out.written());
}

test "an uncaught exception, an unhandled rejection, a thrown primitive: Uncaught as the console printed them" {
    // setTimeout(() => { throw new TypeError('thrown later') }) - "Uncaught TypeError: thrown later" and its stack.
    try expectException("{\"text\":\"Uncaught\",\"exception\":{\"type\":\"object\",\"subtype\":\"error\",\"className\":\"TypeError\",\"description\":\"TypeError: thrown later\\n    at <anonymous>:1:26\"}}", "Uncaught TypeError: thrown later\n    at <anonymous>:1:26\n");
    // Promise.reject(new Error('nobody caught')) - "Uncaught (in promise) Error: nobody caught".
    try expectException("{\"text\":\"Uncaught (in promise)\",\"exception\":{\"type\":\"object\",\"subtype\":\"error\",\"className\":\"Error\",\"description\":\"Error: nobody caught\"}}", "Uncaught (in promise) Error: nobody caught\n");
    // throw 1 - "Uncaught 1"; throw 'it' - a string quoted, as the console printed it.
    try expectException("{\"text\":\"Uncaught\",\"exception\":{\"type\":\"number\",\"value\":1,\"description\":\"1\"}}", "Uncaught 1\n");
    try expectException("{\"text\":\"Uncaught\",\"exception\":{\"type\":\"string\",\"value\":\"it\"}}", "Uncaught 'it'\n");
    // A muted script's error: no value, the detailed message.
    try expectException("{\"text\":\"Script error.\"}", "Uncaught Script error.\n");
}

test "a conversation: the endpoint from the log, the first page once it is there, the load waited for, each expression in REPL mode, the page's output marked, Browser.close" {
    const io = testing.io;
    const address: Io.net.IpAddress = .{ .ip4 = Io.net.Ip4Address.loopback(0) };
    var fake: FakeCrane = .{ .io = io, .listener = try address.listen(io, .{ .reuse_address = true }) };
    try fake.start();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var banner_buf: [256]u8 = undefined;
    try tmp.dir.writeFile(io, .{ .sub_path = "crane.log", .data = try fake.banner(&banner_buf) });
    const log_path = try tmp.dir.realPathFileAlloc(io, "crane.log", testing.allocator);
    defer testing.allocator.free(log_path);

    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    var exited: std.atomic.Value(bool) = .init(false);
    var conversation: Conversation = .{
        .gpa = testing.allocator,
        .io = io,
        .log_path = log_path,
        .out = &out.writer,
        .script = .{ .url = "http://x/page.html", .timeout_ms = 10_000, .expressions = &.{ "await new Promise((resolve) => setTimeout(resolve, 10))", "throw 1" } },
        .exited = &exited,
    };
    conversation.run();
    fake.join();
    try testing.expect(conversation.done.load(.acquire));
    if (conversation.err) |err| return err;
    try testing.expectEqual(Stage.closed, conversation.stage);
    try testing.expectEqual(@as(?Loaded, .loaded), conversation.loaded);
    try testing.expect(fake.closed.load(.acquire));
    try testing.expectEqualStrings(
        \\[frame http://x/frame.html] in the frame
        \\page has 42 tests
        \\Uncaught TypeError: thrown later
        \\    at http://x/:1:1
        \\[worker blob:worker] worker up
        \\CRANE-FW-RESULT {}
        \\Uncaught 1
        \\
    , out.written());
    const want = [_][]const u8{ "Target.getTargets", "Target.getTargets", "Target.attachToTarget", "Page.enable", "Runtime.enable", "Target.setAutoAttach", "Page.navigate", "Runtime.enable", "Runtime.evaluate", "Runtime.evaluate", "Browser.close" };
    try testing.expectEqual(want.len, fake.method_count);
    for (want, 0..) |w, i| try testing.expectEqualStrings(w, fake.method(i));
    try testing.expectEqualStrings("http://x/page.html", fake.navigated[0..fake.navigated_len]);
    const first = fake.evaluate_params[0][0..fake.evaluate_lens[0]];
    try testing.expect(std.mem.indexOf(u8, first, "\"replMode\":true") != null);
    try testing.expect(std.mem.indexOf(u8, first, "\"awaitPromise\":true") != null);
    try testing.expect(std.mem.indexOf(u8, first, "\"expression\":\"await new Promise((resolve) => setTimeout(resolve, 10))\"") != null);
}

test "a conversation whose page never loads and whose first expression never settles: each wait ends at the timeout, and the rest still runs" {
    const io = testing.io;
    const address: Io.net.IpAddress = .{ .ip4 = Io.net.Ip4Address.loopback(0) };
    var fake: FakeCrane = .{ .io = io, .listener = try address.listen(io, .{ .reuse_address = true }), .no_load = true, .hang_first_evaluation = true };
    try fake.start();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var banner_buf: [256]u8 = undefined;
    try tmp.dir.writeFile(io, .{ .sub_path = "crane.log", .data = try fake.banner(&banner_buf) });
    const log_path = try tmp.dir.realPathFileAlloc(io, "crane.log", testing.allocator);
    defer testing.allocator.free(log_path);

    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    var exited: std.atomic.Value(bool) = .init(false);
    var conversation: Conversation = .{
        .gpa = testing.allocator,
        .io = io,
        .log_path = log_path,
        .out = &out.writer,
        .script = .{ .url = "http://x/hangs.html", .timeout_ms = 300, .expressions = &.{ "await new Promise(() => {})", "throw 1" } },
        .exited = &exited,
    };
    conversation.run();
    fake.join();
    if (conversation.err) |err| return err;
    try testing.expectEqual(@as(?Loaded, .load_timeout), conversation.loaded);
    try testing.expectEqual(Stage.closed, conversation.stage);
    try testing.expect(fake.closed.load(.acquire));
    try testing.expect(std.mem.endsWith(u8, out.written(),
        \\(the evaluation was still pending after 300 ms: the harness stopped waiting)
        \\Uncaught 1
        \\
    ));
    try testing.expect(std.mem.indexOf(u8, out.written(), "(the page has not finished loading after 300 ms: the harness stopped waiting)\n") != null);
    try testing.expect(std.mem.indexOf(u8, out.written(), "CRANE-FW-RESULT") == null);
}

test "a crane that exits before its banner ends the conversation at once" {
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "crane.log", .data = "crane: remote debugging could not start: Busy\n" });
    const log_path = try tmp.dir.realPathFileAlloc(io, "crane.log", testing.allocator);
    defer testing.allocator.free(log_path);
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    var exited: std.atomic.Value(bool) = .init(true);
    var conversation: Conversation = .{
        .gpa = testing.allocator,
        .io = io,
        .log_path = log_path,
        .out = &out.writer,
        .script = .{ .url = "http://x/", .timeout_ms = 1000, .expressions = &.{} },
        .exited = &exited,
    };
    const t0 = Io.Timestamp.now(io, .awake);
    conversation.run();
    try testing.expectEqual(@as(?anyerror, error.CraneExited), conversation.err);
    try testing.expectEqual(Stage.start, conversation.stage);
    try testing.expect(t0.durationTo(Io.Timestamp.now(io, .awake)).toMilliseconds() < 5_000);
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    try testing.expectEqualStrings("the harness's CDP conversation with the crane ended at start: CraneExited", (try conversation.problem(arena_state.allocator())).?);
}
