//! The CDP `CSS` domain on page sessions (lane cdp2a, GitHub #504; #47):
//! Blink's InspectorCSSAgent (third_party/blink/renderer/core/inspector/
//! inspector_css_agent.cc at Chrome 157.0.8103.78, BSD) over Crane's style
//! engine, its answers and events compared step by step with Chrome for
//! Testing 157's (tests/devtools/cdp2a_css_chrome_trace_test.zig).
//!
//! The sheets a session has bound are css_sheets.Sheet (Blink's
//! InspectorStyleSheet: a text and its source data); an element's inline
//! style is an InlineSheet (InspectorStyleSheetForInlineStyle). Which sheets
//! a document has is read from the style engine where Blink's agent flushes
//! its pending notifications - at the document's rendering update (the end
//! of the task that changed them, as DevToolsSession flushes) and before a
//! command reads them - and CSSOM's changes to a bound sheet by its
//! contents version, so the style engine carries no DevTools state of its
//! own beyond the forced pseudo-classes' probe.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const css = dom.style.css;
const PageSession = @import("../page_session.zig").PageSession;
const protocol = @import("../protocol/root.zig");
const Reply = @import("../dispatch.zig").Reply;
const frames = @import("../frames.zig");
const dom_domain = @import("dom.zig");
const css_source = @import("../css_source.zig");
const css_sheets = @import("../css_sheets.zig");
const StyleSheetIds = @import("../style_sheet_ids.zig").StyleSheetIds;

const C = protocol.CSS;
const D = protocol.DOM;
const SheetRecord = dom.style.SheetRecord;
const Rule = dom.style.rules.Rule;
const Sheet = css_sheets.Sheet;
const RuleData = css_source.RuleData;
const DeclarationBlock = css.declarations.DeclarationBlock;

/// An element's inline style sheet (InspectorStyleSheetForInlineStyle): its
/// id, made the first time a command asks for the element's styles.
const InlineSheet = struct {
    element: *runtime.Instance,
    /// The element's slab generation when the id was made: a reused slot is
    /// another element.
    generation: u64,
    id: []u8,
};

/// A document's sheets as last announced (Blink's
/// document_to_css_style_sheets_), and the engine's sheet version then.
const DocumentSheets = struct {
    generation: u64,
    sheets_version: u64 = 0,
    /// The media environment at the last flush: a change is
    /// mediaQueryResultChanged.
    media: ?css.media_queries.MediaValues = null,
    records: std.ArrayListUnmanaged(*SheetRecord) = .empty,
};

/// Per-session state of the CSS domain.
pub const State = struct {
    /// Blink's enable_completed_.
    enabled: bool = false,
    /// Bound sheets, in the order they were bound. OWNED.
    sheets: std.ArrayListUnmanaged(*Sheet) = .empty,
    documents: std.AutoArrayHashMapUnmanaged(*runtime.Instance, DocumentSheets) = .empty,
    inline_sheets: std.ArrayListUnmanaged(InlineSheet) = .empty,
    /// forcePseudoState: nodeId -> the forced pseudo-classes (`Forced`).
    forced: std.AutoArrayHashMapUnmanaged(i64, u32) = .empty,
    /// forceStartingStyle's nodeIds.
    forced_starting: std.AutoArrayHashMapUnmanaged(i64, void) = .empty,
    /// forcePositionTryOption: nodeId -> index.
    position_try: std.AutoArrayHashMapUnmanaged(i64, u32) = .empty,
    /// trackComputedStyleUpdates: property name -> the values tracked.
    tracked: std.StringArrayHashMapUnmanaged(std.ArrayListUnmanaged([]u8)) = .empty,
    /// Each tracked property's last value per bound node, to see a change.
    tracked_values: std.AutoArrayHashMapUnmanaged(i64, []u8) = .empty,
    updated_nodes: std.AutoArrayHashMapUnmanaged(i64, void) = .empty,
    take_reply: ?Reply(C.takeComputedStyleUpdates) = null,
    track_node: ?i64 = null,
    track_node_version: u64 = 0,
    /// The computedStyleUpdated waiting to be sent (Blink's
    /// notify_computed_style_updated_node_ids_; `ComputedStyleNotice`).
    /// Its timer or its task owns it; cleared when it runs or is dropped,
    /// and detached (sends nothing) by `clear`.
    notice: ?*ComputedStyleNotice = null,
    coverage: bool = false,
    /// The rules takeCoverageDelta reported, by address (held by their
    /// sheets; cleared with the tracking).
    coverage_reported: std.AutoArrayHashMapUnmanaged(usize, void) = .empty,
    local_fonts: bool = true,
    /// A client's own edit is running (Blink's FrontendOperationScope): its
    /// sheet changes are not announced back.
    frontend_operation: bool = false,

    fn clear(self: *State, allocator: Allocator) void {
        for (self.sheets.items) |s| s.destroy();
        self.sheets.clearRetainingCapacity();
        for (self.documents.values()) |*d| d.records.deinit(allocator);
        self.documents.clearRetainingCapacity();
        for (self.inline_sheets.items) |s| allocator.free(s.id);
        self.inline_sheets.clearRetainingCapacity();
        self.forced.clearRetainingCapacity();
        self.forced_starting.clearRetainingCapacity();
        self.position_try.clearRetainingCapacity();
        self.coverage_reported.clearRetainingCapacity();
        self.clearTracking(allocator);
        // Reset: notify_computed_style_updated_node_ids_.clear() - a posted
        // notice sends nothing.
        if (self.notice) |notice| notice.session = null;
        self.notice = null;
    }

    fn clearTracking(self: *State, allocator: Allocator) void {
        var it = self.tracked.iterator();
        while (it.next()) |entry| {
            allocator.free(entry.key_ptr.*);
            for (entry.value_ptr.items) |v| allocator.free(v);
            entry.value_ptr.deinit(allocator);
        }
        self.tracked.clearRetainingCapacity();
        for (self.tracked_values.values()) |v| allocator.free(v);
        self.tracked_values.clearRetainingCapacity();
        self.updated_nodes.clearRetainingCapacity();
    }

    fn deinit(self: *State, allocator: Allocator) void {
        self.clear(allocator);
        if (self.take_reply) |r| r.drop();
        self.take_reply = null;
        self.sheets.deinit(allocator);
        self.documents.deinit(allocator);
        self.inline_sheets.deinit(allocator);
        self.forced.deinit(allocator);
        self.forced_starting.deinit(allocator);
        self.position_try.deinit(allocator);
        self.tracked.deinit(allocator);
        self.tracked_values.deinit(allocator);
        self.updated_nodes.deinit(allocator);
        self.coverage_reported.deinit(allocator);
    }
};

pub fn sessionEnded(session: *PageSession) void {
    const st = &session.states.CSS;
    st.enabled = false;
    if (st.forced.count() != 0) forcedStatesChanged(session);
    st.deinit(session.allocator);
}

pub fn onNavigation(session: *PageSession, milestone: *const frames.Milestone) void {
    if (milestone.navigable_id != session.tab) return;
    switch (milestone.event) {
        // DidCommitLoadForLocalFrame -> Reset.
        .committed => session.states.CSS.clear(session.allocator),
        else => {},
    }
}

fn assertEnabled(session: *PageSession) error{Protocol}!void {
    if (!session.states.CSS.enabled) return session.fail("CSS agent was not enabled");
}

/// The Browser's style sheet ids.
fn sheetIds(session: *PageSession) ?*StyleSheetIds {
    const browser = session.browser orelse return null;
    return browser.scope.of(StyleSheetIds) catch null;
}

fn token(session: *PageSession) u64 {
    return if (session.side) |side| side.token else 0;
}

// ============================================================================
// enable / disable
// ============================================================================

pub fn enable(session: *PageSession, _: C.enable.Params) !C.enable.Result {
    if (!session.states.DOM.enabled) return session.fail("DOM agent needs to be enabled first.");
    const st = &session.states.CSS;
    st.enabled = true;
    // CompleteEnabled: each document's sheets are announced.
    if (dom_domain.topDocument(session)) |document| try updateActiveStyleSheets(session, document);
    return .{};
}

pub fn disable(session: *PageSession, _: C.disable.Params) !C.disable.Result {
    const st = &session.states.CSS;
    if (st.forced.count() != 0) forcedStatesChanged(session);
    st.clear(session.allocator);
    if (st.take_reply) |r| r.drop();
    st.take_reply = null;
    st.enabled = false;
    st.coverage = false;
    st.local_fonts = true;
    st.track_node = null;
    return .{};
}

// ============================================================================
// Which sheets a document has (Blink: UpdateActiveStyleSheets,
// SetActiveStyleSheets) and what CSSOM did to them
// ============================================================================

/// The document's rendering update (dom.inspector_probes.renderingUpdated):
/// Blink's FlushPendingProtocolNotifications at the end of the task.
pub fn renderingUpdated(session: *PageSession, document: *runtime.Instance) void {
    if (!session.states.CSS.enabled) return;
    var arena_state = std.heap.ArenaAllocator.init(session.allocator);
    defer arena_state.deinit();
    const saved = session.arena;
    session.arena = arena_state.allocator();
    defer session.arena = saved;
    flushDocument(session, document) catch {};
    trackComputedStyles(session) catch {};
}

fn flushDocument(session: *PageSession, document: *runtime.Instance) !void {
    const st = &session.states.CSS;
    if (st.documents.getPtr(document)) |known| {
        const engine = dom.style.hooks.engineOf(document);
        const version = if (engine) |e| e.sheets_version else 0;
        if (known.sheets_version != version or known.generation != runtime.SlabAllocator.generationOf(document)) try updateActiveStyleSheets(session, document);
    } else if (document == dom_domain.topDocument(session)) {
        try updateActiveStyleSheets(session, document);
    }
    // MediaQueryResultChanged: the media environment the document's media
    // queries read moved (a viewport or emulated media change).
    if (st.documents.getPtr(document)) |known| {
        const media = dom.style.hooks.mediaValues(document);
        if (known.media) |before| if (!before.eql(media)) session.emit(C.mediaQueryResultChanged, .{});
        known.media = media;
    }
    // DidMutateStyleSheet: a bound sheet CSSOM changed is marked for sync
    // and announced changed.
    for (st.sheets.items) |sheet| {
        if (sheet.record.contents_version == sheet.synced_version) continue;
        sheet.synced_version = sheet.record.contents_version;
        sheet.marked_for_sync = true;
        session.emit(C.styleSheetChanged, .{ .styleSheetId = sheet.id });
    }
}

/// Blink's SetActiveStyleSheets: the document's sheets now against those
/// announced - styleSheetRemoved for each gone, styleSheetAdded for each new
/// one, in the engine's order.
fn updateActiveStyleSheets(session: *PageSession, document: *runtime.Instance) !void {
    const st = &session.states.CSS;
    const allocator = session.allocator;
    const arena = session.arena.?;
    const entries = dom.style.engine.activeStyleSheets(arena, document) catch &.{};
    const gop = try st.documents.getOrPut(allocator, document);
    if (!gop.found_existing) gop.value_ptr.* = .{ .generation = runtime.SlabAllocator.generationOf(document) };
    const known = gop.value_ptr;
    known.generation = runtime.SlabAllocator.generationOf(document);
    known.sheets_version = if (dom.style.hooks.engineOf(document)) |e| e.sheets_version else 0;

    var now: std.ArrayList(*SheetRecord) = .empty;
    for (entries) |entry| {
        var seen = false;
        for (now.items) |r| if (r == entry.record) {
            seen = true;
        };
        if (!seen) try now.append(arena, entry.record);
    }
    // Removed.
    var i: usize = 0;
    while (i < known.records.items.len) {
        const record = known.records.items[i];
        var still = false;
        for (now.items) |r| if (r == record) {
            still = true;
        };
        if (still) {
            i += 1;
            continue;
        }
        _ = known.records.orderedRemove(i);
        if (sheetOfRecord(session, record)) |index| {
            const sheet = st.sheets.orderedRemove(index);
            session.emit(C.styleSheetRemoved, .{ .styleSheetId = sheet.id });
            sheet.destroy();
        }
    }
    // Added.
    for (now.items) |record| {
        var had = false;
        for (known.records.items) |r| if (r == record) {
            had = true;
        };
        if (had) continue;
        try known.records.append(allocator, record);
        const sheet = try bind(session, record, .regular);
        sheet.synced_version = record.contents_version;
        try emitAdded(session, sheet, document);
    }
}

fn sheetOfRecord(session: *PageSession, record: *SheetRecord) ?usize {
    for (session.states.CSS.sheets.items, 0..) |s, i| if (s.record == record) return i;
    return null;
}

/// BindStyleSheet: the session's Sheet for `record`, made now if none.
fn bind(session: *PageSession, record: *SheetRecord, origin: css_sheets.Origin) !*Sheet {
    const st = &session.states.CSS;
    if (sheetOfRecord(session, record)) |index| return st.sheets.items[index];
    const ids = sheetIds(session) orelse return error.OutOfMemory;
    const id = try ids.idOfRecord(session.arena.?, token(session), record);
    const sheet = try Sheet.create(session.allocator, id, record, origin);
    errdefer sheet.destroy();
    try st.sheets.append(session.allocator, sheet);
    return sheet;
}

fn sheetNamed(session: *PageSession, id: []const u8) ?*Sheet {
    for (session.states.CSS.sheets.items) |s| if (std.mem.eql(u8, s.id, id)) return s;
    return null;
}

/// A sheet's document: its owner node's, its constructor's, or the
/// inspected one.
fn documentOfRecord(session: *PageSession, record: *SheetRecord) ?*runtime.Instance {
    var r = record;
    while (r.owner_rule) |rule| r = rule.sheet() orelse break;
    if (r.owner_node) |owner| return interfaces.Node.get_ownerDocument(owner) catch null;
    if (r.inspector_document) |document| return document;
    if (r.constructorDocument()) |document| return document;
    return dom_domain.topDocument(session);
}

fn documentUrl(arena: Allocator, document: *runtime.Instance) ![]const u8 {
    const url = interfaces.Document.get_URL(document) catch return "";
    defer document.ctx.allocator.free(url);
    return arena.dupe(u8, url);
}

/// BuildObjectForStyleSheetInfo.
fn header(session: *PageSession, sheet: *Sheet, document: ?*runtime.Instance) !C.CSSStyleSheetHeader {
    const arena = session.arena.?;
    const record = sheet.record;
    const lines = try sheet.lines(arena);
    // StartPositionInSource: a parser-made style element's position in its
    // document's source; (0, 0) otherwise.
    var start_line: u32 = 0;
    var start_column: u32 = 0;
    const style_start = if (record.owner_node) |owner| (if (session.side) |side| side.styleStartOf(owner) else null) else null;
    if (style_start) |s| {
        start_line = s.start_line;
        start_column = s.start_col;
    }
    const starts_at_zero = start_line == 0 and start_column == 0;
    const is_inline = record.owner_node != null and record.location == null and !record.constructed;
    const end_rel = lines.endPosition();
    const end_line = start_line + end_rel.line;
    const end_column = if (end_rel.line == 0) start_column + end_rel.column else end_rel.column;
    // Url(): a regular sheet's magic sourceURL, none for an inline sheet
    // the parser did not place, else its URL (FinalURL: its base, or the
    // document's).
    const source_url_comment = if (sheet.origin == .regular) css_sheets.magicComment(sheet.text, "sourceURL") else null;
    const source_url: []const u8 = if (sheet.origin != .regular)
        ""
    else if (record.constructed)
        source_url_comment orelse ""
    else if (source_url_comment) |u|
        u
    else if (is_inline and starts_at_zero)
        ""
    else if (record.location) |loc|
        loc
    else if (document) |d|
        try documentUrl(arena, d)
    else
        "";
    const frame_id: []const u8 = if (document) |d| (if (dom_domain.frameOfDocument(session, d)) |bc| (try arena.dupe(u8, session.frameId(bc.id).slice())) else "") else "";
    return .{
        .styleSheetId = sheet.id,
        .frameId = frame_id,
        .sourceURL = source_url,
        .sourceMapURL = if (sheet.origin == .regular) css_sheets.magicComment(sheet.text, "sourceMappingURL") else null,
        .origin = sheet.origin,
        .title = record.title,
        .ownerNode = if (record.owner_node) |owner| dom_domain.backendNodeIdFor(session, owner) else if (sheet.origin == .inspector) (if (document) |d| dom_domain.backendNodeIdFor(session, d) else null) else null,
        .disabled = record.disabled,
        .hasSourceURL = if (source_url_comment != null) true else null,
        .isInline = is_inline and !starts_at_zero,
        .isMutable = record.constructed or sheet.record.contents_version != 1,
        .isConstructed = record.constructed,
        .startLine = @floatFromInt(start_line),
        .startColumn = @floatFromInt(start_column),
        .length = @floatFromInt(lines.utf16(@intCast(sheet.text.len))),
        .endLine = @floatFromInt(end_line),
        .endColumn = @floatFromInt(end_column),
        // UpdateText's request_failed_to_load_: set (false) when the text
        // came from the resource path, as for a linked or constructed sheet,
        // not an inspector sheet's or a style element's.
        .loadingFailed = if (sheet.origin == .inspector or ownedByStyleElement(record)) null else false,
    };
}

fn ownedByStyleElement(record: *SheetRecord) bool {
    const owner = record.owner_node orelse return false;
    const data = dom.element_data.of(owner) orelse return false;
    return std.ascii.eqlIgnoreCase(data.localName(), "style");
}

fn emitAdded(session: *PageSession, sheet: *Sheet, document: ?*runtime.Instance) !void {
    session.emit(C.styleSheetAdded, .{ .header = try header(session, sheet, document) });
}

// ============================================================================
// Style objects (InspectorStyle::BuildObjectForStyle)
// ============================================================================

/// Where a style's declarations come from: the declaration block, and when
/// the text is known, its source data and the sheet (or inline text) it is
/// in.
const StyleOf = struct {
    block: ?*const DeclarationBlock,
    data: ?*const RuleData = null,
    /// The text ranges are counted in, and its lines.
    text: []const u8 = "",
    lines: ?*const css_source.Lines = null,
    sheet_id: ?[]const u8 = null,
    /// A descriptor rule's declarations as its CSSOM style reads them (in
    /// place of a declaration block's): @property's.
    descriptors: []const C.CSSProperty = &.{},
};

/// InspectorStyle::StyleWithProperties and BuildObjectForStyle: the source
/// properties (each with its text and range), then every declaration of the
/// block as CSSOM reads it, with the shorthands that set them.
fn buildStyle(arena: Allocator, of: StyleOf) !C.CSSStyle {
    var properties: std.ArrayList(C.CSSProperty) = .empty;
    var shorthands: std.ArrayList(C.ShorthandEntry) = .empty;
    var found_shorthands: std.StringArrayHashMapUnmanaged(void) = .empty;
    if (of.data) |data| {
        for (data.properties) |p| {
            var property: C.CSSProperty = .{ .name = p.name, .value = p.value };
            if (!p.parsed_ok) property.parsedOk = false;
            if (p.range.end > p.range.start) {
                property.text = of.text[p.range.start..p.range.end];
                if (of.lines) |l| property.range = css_sheets.protocolRange(l, p.range);
                if (!p.disabled) property.implicit = false;
                property.disabled = p.disabled;
            }
            if (p.important) property.important = true;
            property.longhandProperties = try longhands(arena, p.name, p.value, p.important);
            try properties.append(arena, property);
        }
    }
    try properties.appendSlice(arena, of.descriptors);
    if (of.block) |block| {
        // getPropertyValue grows the buffer with the block's allocator.
        var buf: std.ArrayList(u8) = .empty;
        defer buf.deinit(block.allocator);
        var i: usize = 0;
        while (block.item(i)) |name| : (i += 1) {
            buf.clearRetainingCapacity();
            try block.getPropertyValue(name, &buf);
            const important = block.getPropertyPriority(name);
            const value = if (important) try std.fmt.allocPrint(arena, "{s} !important", .{buf.items}) else try arena.dupe(u8, buf.items);
            try properties.append(arena, .{ .name = try arena.dupe(u8, name), .value = value, .important = if (important) true else null });
            // GetPropertyShorthand: the shorthand of the source that set it.
            if (of.data) |data| if (shorthandSetting(data, name)) |shorthand| {
                const entry = try found_shorthands.getOrPut(arena, shorthand);
                if (!entry.found_existing) {
                    buf.clearRetainingCapacity();
                    try block.getPropertyValue(shorthand, &buf);
                    const shorthand_important = block.getPropertyPriority(shorthand);
                    try shorthands.append(arena, .{
                        .name = shorthand,
                        .value = if (shorthand_important) try std.fmt.allocPrint(arena, "{s} !important", .{buf.items}) else try arena.dupe(u8, buf.items),
                        .important = if (shorthand_important) true else null,
                    });
                }
            };
        }
    }
    var style: C.CSSStyle = .{ .cssProperties = properties.items, .shorthandEntries = shorthands.items };
    if (of.data) |data| {
        style.styleSheetId = of.sheet_id;
        if (of.lines) |l| style.range = css_sheets.protocolRange(l, data.declarations);
        style.cssText = of.text[data.declarations.start..data.declarations.end];
    }
    return style;
}

/// The shorthand among `data`'s (enabled) source properties that sets
/// longhand `name`, if one does.
fn shorthandSetting(data: *const RuleData, name: []const u8) ?[]const u8 {
    const longhand = css.properties.lookup(name) orelse return null;
    if (longhand != .longhand) return null;
    var found: ?[]const u8 = null;
    for (data.properties) |p| {
        if (p.disabled) continue;
        const property = css.properties.lookup(p.name) orelse continue;
        if (property != .shorthand) continue;
        for (property.shorthand.longhands()) |l| if (l == longhand.longhand) {
            found = p.name;
        };
    }
    return found;
}

/// InspectorStyle::LonghandProperties: a shorthand's value parsed as that
/// shorthand, each longhand serialized.
fn longhands(arena: Allocator, name: []const u8, value_text: []const u8, important: bool) !?[]const C.CSSProperty {
    const property = css.properties.lookup(name) orelse return null;
    if (property != .shorthand) return null;
    var value = value_text;
    if (important) {
        if (std.mem.lastIndexOf(u8, value, "!")) |bang| value = std.mem.trimEnd(u8, value[0..bang], " \t\n\r\x0c");
    }
    var assignments: std.ArrayList(css.properties.Assignment) = .empty;
    defer {
        for (assignments.items) |a| a.value.release();
        assignments.deinit(arena);
    }
    const ok = try css.properties.parseDeclaration(.{ .allocator = arena }, property, value, &assignments);
    if (!ok) return null;
    var out: std.ArrayList(C.CSSProperty) = .empty;
    var buf: std.ArrayList(u8) = .empty;
    for (assignments.items) |a| {
        buf.clearRetainingCapacity();
        css.properties.serializeAssigned(a.longhand, a.value, &buf, arena) catch continue;
        var longhand: C.CSSProperty = .{ .name = a.longhand.name(), .value = try arena.dupe(u8, buf.items) };
        if (important) {
            longhand.value = try std.fmt.allocPrint(arena, "{s} !important", .{buf.items});
            longhand.important = true;
        }
        try out.append(arena, longhand);
    }
    return out.items;
}

// ============================================================================
// Rules (BuildObjectForRule, FillAncestorData)
// ============================================================================

/// A rule's sheet bound in the session, with its mapping to source data
/// (one per command: the arena's).
const SheetContext = struct {
    sheet: *Sheet,
    mapping: css_sheets.Mapping,
    lines: css_source.Lines,
};

const Contexts = struct {
    list: std.ArrayList(SheetContext) = .empty,

    fn of(self: *Contexts, session: *PageSession, record: *SheetRecord) !?*SheetContext {
        const arena = session.arena.?;
        for (self.list.items) |*c| if (c.sheet.record == record) return c;
        const sheet = try bind(session, record, .regular);
        try self.list.append(arena, .{ .sheet = sheet, .mapping = try sheet.mapping(arena), .lines = try sheet.lines(arena) });
        return &self.list.items[self.list.items.len - 1];
    }
};

fn sourceRangeOf(c: *const SheetContext, r: css_source.Range) C.SourceRange {
    return css_sheets.protocolRange(&c.lines, r);
}

/// BuildObjectForSelectorList.
fn selectorList(arena: Allocator, rule: *Rule, data: ?*const RuleData, c: ?*const SheetContext) !C.SelectorList {
    var values: std.ArrayList(C.Value) = .empty;
    const list = rule.matchingSelectors();
    // The selectors as written, where `&` still stands (a nested rule's
    // matching list has it resolved).
    const authored: ?*const @TypeOf(list.?.*) = switch (rule.data) {
        .style => |*st| &st.selectors,
        else => null,
    };
    if (data != null and c != null and data.?.selectors.len != 0) {
        for (data.?.selectors, 0..) |r, i| {
            const text = try withoutComments(arena, c.?.sheet.text[r.start..r.end]);
            var value: C.Value = .{ .text = std.mem.trim(u8, text, " \t\n\r\x0c"), .range = sourceRangeOf(c.?, r) };
            if (list) |l| if (i < l.selectors.len) {
                value.specificity = try specificity(arena, &l.selectors[i], if (authored) |a| (if (i < a.selectors.len) &a.selectors[i] else null) else null);
            };
            try values.append(arena, value);
        }
    } else if (list) |l| {
        var parts = std.mem.splitScalar(u8, rule.prelude, ',');
        var i: usize = 0;
        while (parts.next()) |part| : (i += 1) {
            var value: C.Value = .{ .text = std.mem.trim(u8, part, " \t\n\r\x0c") };
            if (i < l.selectors.len) value.specificity = try specificity(arena, &l.selectors[i], if (authored) |a| (if (i < a.selectors.len) &a.selectors[i] else null) else null);
            try values.append(arena, value);
        }
    }
    return .{ .selectors = values.items, .text = rule.prelude };
}

fn withoutComments(arena: Allocator, text: []const u8) ![]const u8 {
    if (std.mem.indexOf(u8, text, "/*") == null) return text;
    var out: std.ArrayList(u8) = .empty;
    var at: usize = 0;
    while (std.mem.indexOfPos(u8, text, at, "/*")) |open| {
        try out.appendSlice(arena, text[at..open]);
        const close = std.mem.indexOfPos(u8, text, open + 2, "*/") orelse {
            at = text.len;
            break;
        };
        at = close + 2;
    }
    try out.appendSlice(arena, text[at..]);
    return out.items;
}

/// BuildSpecificity: the selector's (a, b, c), and each simple selector that
/// counts, in source order.
/// `authored`, the selector as written when it differs from the one
/// matched (`&` resolved), names its components: Blink keeps `&` a simple
/// selector of its own, counting as its parent selector.
fn specificity(arena: Allocator, complex: anytype, authored: anytype) !C.Specificity {
    const s = complex.calculateSpecificity();
    var components: std.ArrayList(C.SpecificityComponent) = .empty;
    // Compounds are kept right to left: the leftmost is the last pair's.
    const same_shape = if (authored) |a| a.combinators.len == complex.combinators.len else false;
    var i = complex.combinators.len;
    while (i > 0) {
        i -= 1;
        try compoundComponents(arena, &complex.combinators[i].compound, if (same_shape) &authored.?.combinators[i].compound else null, &components);
    }
    try compoundComponents(arena, &complex.compound, if (same_shape) &authored.?.compound else null, &components);
    return .{ .a = s.id, .b = s.class, .c = s.element, .components = components.items };
}

fn compoundComponents(arena: Allocator, compound: anytype, authored: anytype, out: *std.ArrayList(C.SpecificityComponent)) !void {
    const parallel = if (authored) |a| a.simple_selectors.len == compound.simple_selectors.len else false;
    for (compound.simple_selectors, 0..) |*simple, index| {
        const s = simple.calculateSpecificity();
        if (s.id == 0 and s.class == 0 and s.element == 0) continue;
        if (parallel and authored.?.simple_selectors[index] == .Nesting) {
            try out.append(arena, .{ .text = "&", .a = s.id, .b = s.class, .c = s.element });
            continue;
        }
        const text: []const u8 = switch (simple.*) {
            .Type => |t| t.tag_name,
            .Class => |c| try std.fmt.allocPrint(arena, ".{s}", .{c.class_name}),
            .Id => |id| try std.fmt.allocPrint(arena, "#{s}", .{id.id}),
            .PseudoClass => |p| try std.fmt.allocPrint(arena, ":{s}", .{try kebab(arena, @tagName(p.kind))}),
            .PseudoElement => |p| try std.fmt.allocPrint(arena, "::{s}", .{p.name}),
            else => "",
        };
        try out.append(arena, .{ .text = text, .a = s.id, .b = s.class, .c = s.element });
    }
}

/// A pseudo-class kind's CSS name ("FocusWithin" -> "focus-within").
fn kebab(arena: Allocator, name: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (name, 0..) |c, i| {
        if (std.ascii.isUpper(c)) {
            if (i != 0) try out.append(arena, '-');
            try out.append(arena, std.ascii.toLower(c));
        } else try out.append(arena, c);
    }
    return out.items;
}

/// BuildObjectForRule: the rule with its selectors, style, origin, tree
/// scope and ancestors.
fn buildRule(session: *PageSession, contexts: *Contexts, rule: *Rule, record: ?*SheetRecord, origin: css_sheets.Origin, with_scope: bool) !C.CSSRule {
    const arena = session.arena.?;
    const c: ?*SheetContext = if (record) |r| (if (origin == .regular or origin == .inspector) try contexts.of(session, r) else null) else null;
    const data: ?*const RuleData = if (c) |ctx| ctx.mapping.sourceFor(rule) else null;
    var result: C.CSSRule = .{
        .selectorList = try selectorList(arena, rule, data, c),
        .origin = origin,
        .style = try buildStyle(arena, .{
            .block = rule.block(),
            .data = data,
            .text = if (c) |ctx| ctx.sheet.text else "",
            .lines = if (c) |ctx| &ctx.lines else null,
            .sheet_id = if (c) |ctx| ctx.sheet.id else null,
        }),
    };
    if (c) |ctx| {
        result.styleSheetId = ctx.sheet.id;
        // The tree scope the rule matched in (getMatchedStylesForNode's
        // rules only): the sheet's owner's, or its constructor document.
        if (with_scope) if (treeScopeRoot(ctx.sheet.record)) |root| {
            result.originTreeScopeNodeId = dom_domain.backendNodeIdFor(session, root);
        };
    }
    try fillAncestors(session, contexts, rule, &result);
    return result;
}

fn treeScopeRoot(record: *SheetRecord) ?*runtime.Instance {
    var r = record;
    while (r.owner_rule) |rule| r = rule.sheet() orelse break;
    if (r.owner_node) |owner| {
        var node = dom.instance_bridge.getNodeBase(owner) orelse return null;
        while (node.parent_node) |p| node = p;
        return node.registeredInstance();
    }
    if (r.inspector_document) |document| return document;
    return r.constructorDocument();
}

/// FillAncestorData: the media, container, supports, layer, scope and
/// starting-style rules around `rule`, innermost first, and the selectors
/// of the style rules it is nested in.
fn fillAncestors(session: *PageSession, contexts: *Contexts, rule: *Rule, result: *C.CSSRule) !void {
    const arena = session.arena.?;
    var media: std.ArrayList(C.CSSMedia) = .empty;
    var containers: std.ArrayList(C.CSSContainerQuery) = .empty;
    var supports: std.ArrayList(C.CSSSupports) = .empty;
    var layers: std.ArrayList(C.CSSLayer) = .empty;
    var scopes: std.ArrayList(C.CSSScope) = .empty;
    var starting: std.ArrayList(C.CSSStartingStyle) = .empty;
    var types: std.ArrayList(C.CSSRuleType) = .empty;
    var nesting: std.ArrayList([]const u8) = .empty;
    var current: ?*Rule = rule;
    while (current) |r| : (current = r.parent_rule) {
        const c: ?*SheetContext = if (r.sheet()) |record| try contexts.of(session, record) else null;
        const data: ?*const RuleData = if (c) |ctx| ctx.mapping.sourceFor(r) else null;
        const header_range: ?C.SourceRange = if (data != null and c != null) sourceRangeOf(c.?, data.?.header) else null;
        const sheet_id: ?[]const u8 = if (c) |ctx| ctx.sheet.id else null;
        switch (r.data) {
            .layer_block => |*l| {
                try layers.append(arena, .{ .text = l.name orelse "", .range = header_range, .styleSheetId = sheet_id });
                try types.append(arena, .LayerRule);
            },
            .media => |*m| {
                try media.append(arena, try mediaObject(session, &m.list, .mediaRule, r.sheet(), header_range, sheet_id));
                try types.append(arena, .MediaRule);
            },
            .container => |*ct| {
                try containers.append(arena, try containerObject(arena, ct, header_range, sheet_id));
                try types.append(arena, .ContainerRule);
            },
            .supports => |*s| {
                try supports.append(arena, .{ .text = r.prelude, .active = s.holds, .range = header_range, .styleSheetId = sheet_id });
                try types.append(arena, .SupportsRule);
            },
            .scope => {
                try scopes.append(arena, .{ .text = r.prelude, .range = header_range, .styleSheetId = sheet_id });
                try types.append(arena, .ScopeRule);
            },
            .starting_style => {
                try starting.append(arena, .{ .range = header_range, .styleSheetId = sheet_id });
                try types.append(arena, .StartingStyleRule);
            },
            .style => if (r != rule) {
                try nesting.append(arena, r.prelude);
                try types.append(arena, .StyleRule);
            },
            else => {},
        }
    }
    // The layers outermost first (std::ranges::reverse(*layers_list)).
    std.mem.reverse(C.CSSLayer, layers.items);
    result.media = media.items;
    result.containerQueries = containers.items;
    result.supports = supports.items;
    result.layers = layers.items;
    result.scopes = scopes.items;
    result.ruleTypes = types.items;
    result.startingStyles = starting.items;
    result.navigations = &.{};
    if (nesting.items.len != 0) result.nestingSelectors = nesting.items;
}

/// BuildMediaObject: a media rule's list, each query's features with a
/// value, and whether it matches now.
fn mediaObject(session: *PageSession, list: *const css.media_queries.MediaQueryList, source: @FieldType(C.CSSMedia, "source"), record: ?*SheetRecord, range: ?C.SourceRange, sheet_id: ?[]const u8) !C.CSSMedia {
    const arena = session.arena.?;
    var text: std.Io.Writer.Allocating = .init(arena);
    list.serialize(&text.writer) catch return error.OutOfMemory;
    const document = if (record) |r| documentOfRecord(session, r) else dom_domain.topDocument(session);
    const values = if (document) |d| dom.style.hooks.mediaValues(d) else null;
    // Only the queries with a numeric feature value are listed, and the
    // list only when one is (BuildMediaObject).
    var queries: std.ArrayList(C.MediaQuery) = .empty;
    for (list.queries) |*query| {
        var expressions: std.ArrayList(C.MediaQueryExpression) = .empty;
        if (query.condition) |*condition| try collectExpressions(arena, condition, &expressions);
        if (expressions.items.len == 0) continue;
        try queries.append(arena, .{ .expressions = expressions.items, .active = if (values) |*v| query.matches(v) else false });
    }
    var source_url: []const u8 = if (record) |r| (r.location orelse "") else "";
    if (source_url.len == 0) if (document) |d| {
        source_url = try documentUrl(arena, d);
    };
    return .{
        .text = text.written(),
        .source = source,
        .sourceURL = if (source_url.len != 0) source_url else null,
        .range = range,
        .styleSheetId = if (source == .linkedSheet) null else sheet_id,
        .mediaList = if (queries.items.len != 0) queries.items else null,
    };
}

fn collectExpressions(arena: Allocator, condition: *const css.media_queries.Condition, out: *std.ArrayList(C.MediaQueryExpression)) !void {
    switch (condition.*) {
        .feature => |f| {
            const value: ?css.media_queries.Value = switch (f.form) {
                .plain => |p| p.value,
                .range => |r| if (r.right) |right| right.value else if (r.left) |left| left.value else null,
                .boolean => null,
            };
            const v = value orelse return;
            // The name as written, its min-/max- prefix included.
            const feature = f.name;
            switch (v) {
                .number => |n| try out.append(arena, .{ .value = n.value, .unit = "", .feature = feature }),
                .dimension => |d| try out.append(arena, .{ .value = d.value, .unit = d.unit, .feature = feature, .computedLength = if (std.ascii.eqlIgnoreCase(d.unit, "px")) d.value else null }),
                else => {},
            }
        },
        .group, .not => |inner| try collectExpressions(arena, inner, out),
        .all_of, .any_of => |list| for (list) |*inner| try collectExpressions(arena, inner, out),
        .general_enclosed => {},
    }
}

fn containerObject(arena: Allocator, container: anytype, range: ?C.SourceRange, sheet_id: ?[]const u8) !C.CSSContainerQuery {
    const condition_text = try container.conditions.serialize(arena);
    const first = if (container.conditions.conditions.len > 0) &container.conditions.conditions[0] else null;
    const name: ?[]const u8 = if (first) |f| (if (f.name.len > 0) f.name else null) else null;
    const query: []const u8 = if (first) |f| (if (f.query.len > 0) f.query else condition_text) else condition_text;
    const axes = containerAxes(query);
    return .{
        .text = query,
        .range = range,
        .styleSheetId = sheet_id,
        .name = name,
        .physicalAxes = axes.physical,
        .logicalAxes = axes.logical,
        .queriesScrollState = if (axes.scroll_state) true else null,
        .queriesAnchored = if (axes.anchored) true else null,
        .conditionText = condition_text,
    };
}

const ContainerAxesInfo = struct {
    physical: ?D.PhysicalAxes = null,
    logical: ?D.LogicalAxes = null,
    scroll_state: bool = false,
    anchored: bool = false,
};

/// The axes a container query reads: its size features' (Blink's
/// ContainerQuery::QueriedAxes). TODO(cdp2a): read them from the parsed
/// query (css.container_queries) rather than its text.
fn containerAxes(query: []const u8) ContainerAxesInfo {
    var info: ContainerAxesInfo = .{};
    const has_inline = containsIgnoreCase(query, "inline-size");
    const has_block = containsIgnoreCase(query, "block-size");
    var has_h = containsIgnoreCase(query, "width");
    var has_v = containsIgnoreCase(query, "height");
    if (containsIgnoreCase(query, "aspect-ratio") or containsIgnoreCase(query, "orientation")) {
        has_h = true;
        has_v = true;
    }
    if (has_h and has_v) info.physical = .Both else if (has_h) info.physical = .Horizontal else if (has_v) info.physical = .Vertical;
    if (has_inline and has_block) info.logical = .Both else if (has_inline) info.logical = .Inline else if (has_block) info.logical = .Block;
    info.scroll_state = containsIgnoreCase(query, "scroll-state(");
    info.anchored = containsIgnoreCase(query, "anchored(");
    return info;
}

fn kebabField(comptime name: []const u8) []const u8 {
    comptime {
        var out: [name.len]u8 = undefined;
        for (name, 0..) |c, i| out[i] = if (c == '_') '-' else c;
        const final = out;
        return &final;
    }
}

fn containsIgnoreCase(haystack: []const u8, needle: []const u8) bool {
    return std.ascii.findIgnoreCase(haystack, needle) != null;
}

/// BuildArrayForMatchedRuleList.
fn ruleMatches(session: *PageSession, contexts: *Contexts, matches: []const dom.style.inspect.MatchedRule) ![]const C.RuleMatch {
    const arena = session.arena.?;
    var out: std.ArrayList(C.RuleMatch) = .empty;
    for (matches) |m| {
        const origin: css_sheets.Origin = switch (m.origin) {
            .user_agent => .@"user-agent",
            else => if (m.sheet) |s| (if (sheetOfRecord(session, s)) |i| session.states.CSS.sheets.items[i].origin else .regular) else .regular,
        };
        const indices = try arena.alloc(i64, m.matching_selectors.len);
        for (m.matching_selectors, 0..) |s, i| indices[i] = s;
        try out.append(arena, .{ .rule = try buildRule(session, contexts, m.rule, if (origin == .@"user-agent") null else m.sheet, origin, true), .matchingSelectors = indices });
    }
    return out.items;
}

// ============================================================================
// Inline styles (InspectorStyleSheetForInlineStyle)
// ============================================================================

/// AsInspectorStyleSheet: the element's inline sheet id, made now if none.
fn inlineSheetOf(session: *PageSession, element: *runtime.Instance) ![]const u8 {
    const st = &session.states.CSS;
    const generation = runtime.SlabAllocator.generationOf(element);
    for (st.inline_sheets.items) |s| if (s.element == element and s.generation == generation) return s.id;
    const ids = sheetIds(session) orelse return error.OutOfMemory;
    const id = try ids.newInlineId(session.allocator, token(session));
    errdefer session.allocator.free(id);
    try st.inline_sheets.append(session.allocator, .{ .element = element, .generation = generation, .id = id });
    return id;
}

fn inlineElementNamed(session: *PageSession, id: []const u8) ?*runtime.Instance {
    for (session.states.CSS.inline_sheets.items) |s| {
        if (!std.mem.eql(u8, s.id, id)) continue;
        if (runtime.SlabAllocator.generationOf(s.element) != s.generation) return null;
        return s.element;
    }
    return null;
}

fn styleAttribute(element: *runtime.Instance) []const u8 {
    const data = dom.element_data.of(element) orelse return "";
    const attr = data.findAttribute(null, "style") orelse return "";
    return attr.value;
}

/// The element's inline style object (BuildObjectForStyle over the style
/// attribute's text).
fn inlineStyle(session: *PageSession, element: *runtime.Instance) !C.CSSStyle {
    const arena = session.arena.?;
    const id = try inlineSheetOf(session, element);
    const text = try arena.dupe(u8, styleAttribute(element));
    const data = try css_source.parseInline(arena, text);
    const lines = try css_source.Lines.init(arena, text);
    const block = dom.style.inline_style.blockOf(element) catch null;
    return buildStyle(arena, .{ .block = block, .data = &data, .text = text, .lines = &lines, .sheet_id = id });
}

/// BuildObjectForAttributesStyle: the element's presentational hints, or
/// none.
fn attributesStyle(arena: Allocator, hints: []const *const DeclarationBlock) !?C.CSSStyle {
    if (hints.len == 0) return null;
    var properties: std.ArrayList(C.CSSProperty) = .empty;
    for (hints) |block| {
        // getPropertyValue grows the buffer with the block's allocator.
        var buf: std.ArrayList(u8) = .empty;
        defer buf.deinit(block.allocator);
        var i: usize = 0;
        while (block.item(i)) |name| : (i += 1) {
            buf.clearRetainingCapacity();
            try block.getPropertyValue(name, &buf);
            try properties.append(arena, .{ .name = try arena.dupe(u8, name), .value = try arena.dupe(u8, buf.items) });
        }
    }
    if (properties.items.len == 0) return null;
    return .{ .cssProperties = properties.items, .shorthandEntries = &.{} };
}

pub fn getInlineStylesForNode(session: *PageSession, params: C.getInlineStylesForNode.Params) !C.getInlineStylesForNode.Result {
    try assertEnabled(session);
    const element = try dom_domain.elementNamed(session, params.nodeId);
    const arena = session.arena.?;
    var insp = try dom.style.engine.inspectMatchedRules(arena, element);
    defer insp.deinit(arena);
    return .{ .inlineStyle = try inlineStyle(session, element), .attributesStyle = try attributesStyle(arena, insp.presentation_hints) };
}

// ============================================================================
// getMatchedStylesForNode
// ============================================================================

fn mapPseudoType(name: []const u8) ?D.PseudoType {
    return std.meta.stringToEnum(D.PseudoType, name);
}

/// The flat-tree parent element (LayoutTreeBuilderTraversal's parent for
/// the inherited chain).
fn parentElementFlat(element: *runtime.Instance) ?*runtime.Instance {
    const nb = dom.instance_bridge.getNodeBase(element) orelse return null;
    if (dom.slot_helpers.slottable(nb)) |slottable| {
        if (slottable.state.assignedSlot()) |slot| return slot.registeredInstance();
    }
    const p = nb.parent_node orelse return null;
    if (p.node_type == dom.NodeBase.ELEMENT_NODE) return p.registeredInstance();
    if (p.node_type == dom.NodeBase.DOCUMENT_FRAGMENT_NODE) {
        if (p.registeredInstance()) |frag| {
            if (frag.implements(interfaces.ShadowRoot.State)) return interfaces.ShadowRoot.get_host(frag) catch null;
        }
    }
    return null;
}

pub fn getMatchedStylesForNode(session: *PageSession, params: C.getMatchedStylesForNode.Params) !C.getMatchedStylesForNode.Result {
    try assertEnabled(session);
    const element = try dom_domain.elementNamed(session, params.nodeId);
    const arena = session.arena.?;
    if (interfaces.Node.get_ownerDocument(element) catch null) |document| try flushDocument(session, document);
    // SyncTextIfNeeded for every bound sheet.
    for (session.states.CSS.sheets.items) |sheet| try sheet.syncTextIfNeeded();

    var contexts: Contexts = .{};
    var insp = try dom.style.engine.inspectMatchedRules(arena, element);
    defer insp.deinit(arena);

    var result: C.getMatchedStylesForNode.Result = .{};
    result.matchedCSSRules = try ruleMatches(session, &contexts, insp.matched_rules);

    // Inherited: each ancestor's matched rules and inline style.
    var inherited: std.ArrayList(C.InheritedStyleEntry) = .empty;
    var inherited_pseudo: std.ArrayList(C.InheritedPseudoElementMatches) = .empty;
    var parent = parentElementFlat(element);
    while (parent) |ancestor| : (parent = parentElementFlat(ancestor)) {
        var ancestor_insp = try dom.style.engine.inspectMatchedRules(arena, ancestor);
        defer ancestor_insp.deinit(arena);
        var entry: C.InheritedStyleEntry = .{ .matchedCSSRules = try ruleMatches(session, &contexts, ancestor_insp.matched_rules) };
        if (styleAttribute(ancestor).len != 0) entry.inlineStyle = try inlineStyle(session, ancestor);
        try inherited.append(arena, entry);
        try inherited_pseudo.append(arena, .{ .pseudoElements = &.{} });
    }
    result.inherited = inherited.items;
    result.inheritedPseudoElements = inherited_pseudo.items;

    result.cssKeyframesRules = try keyframesRules(session, &contexts, insp.keyframes_rules);
    // CustomPropertiesForNode: for each custom property the element's
    // style has a value for, the @property rule that registers it, else its
    // CSS.registerProperty registration.
    var property_rules: std.ArrayList(C.CSSPropertyRule) = .empty;
    var registrations: std.ArrayList(C.CSSPropertyRegistration) = .empty;
    if (dom.style.engine.computedStyle(element, null) catch null) |held| {
        defer held.release();
        for (try held.style.customNames(arena)) |name| {
            const by_rule = for (insp.property_rules) |pr| {
                if (std.mem.eql(u8, pr.rule.data.property.name, name)) break pr;
            } else null;
            if (by_rule) |pr| {
                const record = pr.sheet orelse continue;
                const c = (try contexts.of(session, record)) orelse continue;
                try property_rules.append(arena, try propertyRuleObject(arena, c, pr.rule));
                continue;
            }
            for (insp.registered_properties) |reg| if (std.mem.eql(u8, reg.name, name)) {
                try registrations.append(arena, .{
                    .propertyName = try arena.dupe(u8, reg.name),
                    .initialValue = if (reg.initial_value) |iv| .{ .text = try arena.dupe(u8, iv) } else null,
                    .inherits = reg.inherits,
                    .syntax = try arena.dupe(u8, reg.syntax),
                });
                break;
            };
        }
    }
    result.cssPropertyRules = property_rules.items;
    result.cssPropertyRegistrations = registrations.items;

    result.inlineStyle = try inlineStyle(session, element);
    result.attributesStyle = try attributesStyle(arena, insp.presentation_hints);

    var pseudo: std.ArrayList(C.PseudoElementMatches) = .empty;
    for (insp.pseudo_matches) |pm| {
        const pseudo_type = mapPseudoType(pm.pseudo_type) orelse continue;
        try pseudo.append(arena, .{ .pseudoType = pseudo_type, .matches = try ruleMatches(session, &contexts, pm.matches) });
    }
    result.pseudoElements = pseudo.items;
    result.cssAtRules = &.{};
    // LayoutTreeBuilderTraversal::LayoutParent's bound id.
    if (parentElementFlat(element)) |layout_parent| {
        if (session.states.DOM.map) |map| {
            const id = map.boundId(layout_parent);
            if (id != 0) result.parentLayoutNodeId = id;
        }
    }
    return result;
}

/// AnimationsForNode: the @keyframes rules the element's animation-name
/// names.
fn keyframesRules(session: *PageSession, contexts: *Contexts, entries: []const dom.style.inspect.KeyframesEntry) ![]const C.CSSKeyframesRule {
    const arena = session.arena.?;
    var out: std.ArrayList(C.CSSKeyframesRule) = .empty;
    for (entries) |kf| {
        const record = kf.sheet orelse continue;
        const c = (try contexts.of(session, record)) orelse continue;
        const data = c.mapping.sourceFor(kf.rule);
        var keyframes: std.ArrayList(C.CSSKeyframeRule) = .empty;
        for (kf.rule.data.keyframes.children.items) |child| try keyframes.append(arena, try keyframeObject(arena, c, child));
        try out.append(arena, .{
            .animationName = .{ .text = kf.rule.prelude, .range = if (data) |d| sourceRangeOf(c, d.header) else null },
            .keyframes = keyframes.items,
        });
    }
    return out.items;
}

/// BuildObjectForKeyframeRule.
fn keyframeObject(arena: Allocator, c: *SheetContext, keyframe: *Rule) !C.CSSKeyframeRule {
    const data = c.mapping.sourceFor(keyframe);
    return .{
        .styleSheetId = c.sheet.id,
        .origin = c.sheet.origin,
        .keyText = .{ .text = keyframe.prelude, .range = if (data) |d| sourceRangeOf(c, d.header) else null },
        .style = try buildStyle(arena, .{ .block = keyframe.block(), .data = data, .text = c.sheet.text, .lines = &c.lines, .sheet_id = c.sheet.id }),
    };
}

/// BuildObjectForPropertyRule.
fn propertyRuleObject(arena: Allocator, c: *SheetContext, rule: *Rule) !C.CSSPropertyRule {
    const data = c.mapping.sourceFor(rule);
    return .{
        .styleSheetId = c.sheet.id,
        .origin = c.sheet.origin,
        .propertyName = .{ .text = rule.data.property.name, .range = if (data) |d| sourceRangeOf(c, d.header) else null },
        .style = try buildStyle(arena, .{ .block = null, .data = data, .text = c.sheet.text, .lines = &c.lines, .sheet_id = c.sheet.id, .descriptors = try propertyDescriptors(arena, rule.data.property) }),
    };
}

/// CSSPropertyRule::Style: the rule's descriptors, as CSSOM serializes them.
fn propertyDescriptors(arena: Allocator, registration: anytype) ![]const C.CSSProperty {
    var out: std.ArrayList(C.CSSProperty) = .empty;
    var syntax: std.ArrayList(u8) = .empty;
    try css.style_values.appendString(registration.syntax_text, &syntax, arena);
    try out.append(arena, .{ .name = "syntax", .value = syntax.items });
    try out.append(arena, .{ .name = "inherits", .value = if (registration.inherits) "true" else "false" });
    if (registration.initial_text) |initial| try out.append(arena, .{ .name = "initial-value", .value = try arena.dupe(u8, initial) });
    return out.items;
}

// ============================================================================
// Computed style
// ============================================================================

pub fn getComputedStyleForNode(session: *PageSession, params: C.getComputedStyleForNode.Params) !C.getComputedStyleForNode.Result {
    try assertEnabled(session);
    const node = try dom_domain.nodeNamed(session, params.nodeId, null, null);
    // A node that is not an element: its flat-tree parent element's style.
    const element = if ((interfaces.Node.get_nodeType(node) catch 0) == 1) node else parentElementFlat(node) orelse
        return session.fail("Node is not an element and does not have a parent element");
    const arena = session.arena.?;
    var out: std.ArrayList(C.CSSComputedStyleProperty) = .empty;
    const held = (dom.style.engine.computedStyle(element, null) catch return error.OutOfMemory) orelse
        return .{ .computedStyle = &.{}, .extraFields = .{ .isAppearanceBase = false } };
    defer held.release();
    const style = held.style;
    var buf: std.ArrayList(u8) = .empty;
    for (css.properties.lexicographic) |l| {
        buf.clearRetainingCapacity();
        style.serializeResolved(l, &buf, arena) catch continue;
        try out.append(arena, .{ .name = l.name(), .value = try arena.dupe(u8, buf.items) });
    }
    // Then its custom properties (GetVariables).
    for (try style.customNames(arena)) |name| {
        const value = style.customValue(name) orelse continue;
        try out.append(arena, .{ .name = try arena.dupe(u8, name), .value = try arena.dupe(u8, value.bytes) });
    }
    return .{ .computedStyle = out.items, .extraFields = .{ .isAppearanceBase = false } };
}

// ============================================================================
// Sheet text
// ============================================================================

pub fn getStyleSheetText(session: *PageSession, params: C.getStyleSheetText.Params) !C.getStyleSheetText.Result {
    if (sheetNamed(session, params.styleSheetId)) |sheet| return .{ .text = sheet.text };
    if (inlineElementNamed(session, params.styleSheetId)) |element| return .{ .text = try session.arena.?.dupe(u8, styleAttribute(element)) };
    return session.fail("No style sheet with given id found");
}

pub fn getMediaQueries(session: *PageSession, _: C.getMediaQueries.Params) !C.getMediaQueries.Result {
    const arena = session.arena.?;
    var out: std.ArrayList(C.CSSMedia) = .empty;
    var contexts: Contexts = .{};
    for (session.states.CSS.sheets.items) |sheet| {
        const c = (try contexts.of(session, sheet.record)) orelse continue;
        // The sheet's own media (CollectMediaQueriesFromStyleSheet).
        if (sheet.record.media_text.len != 0) {
            var list = try css.media_queries.MediaQueryList.parse(arena, sheet.record.media_text);
            defer list.deinit();
            const source: @FieldType(C.CSSMedia, "source") = if (sheet.record.owner_node != null and sheet.record.location == null) .inlineSheet else .linkedSheet;
            try out.append(arena, try mediaObject(session, &list, source, sheet.record, null, sheet.id));
        }
        // Each @media (and @import) rule's (CollectMediaQueriesFromRule).
        for (c.mapping.cssom) |rule| {
            switch (rule.data) {
                .media => |*m| {
                    const data = c.mapping.sourceFor(rule);
                    try out.append(arena, try mediaObject(session, &m.list, .mediaRule, sheet.record, if (data) |d| sourceRangeOf(c, d.header) else null, sheet.id));
                },
                .import => |*imp| try out.append(arena, try mediaObject(session, &imp.media, .importRule, sheet.record, null, sheet.id)),
                else => {},
            }
        }
    }
    return .{ .medias = out.items };
}

pub fn getEnvironmentVariables(session: *PageSession, _: C.getEnvironmentVariables.Params) !C.getEnvironmentVariables.Result {
    const arena = session.arena.?;
    var object: std.json.ObjectMap = .empty;
    const document = dom_domain.topDocument(session);
    // Blink's StyleEnvironmentVariables: each variable the document
    // defines, at its value (a variable that takes indices, none).
    inline for (comptime @typeInfo(css.environment_variables.Variable).@"enum".field_names) |field_name| {
        const name = comptime kebabField(field_name);
        if (document) |d| if (try dom.style.environment_variables.lookup(d, arena, name, &.{})) |text| {
            try object.put(arena, name, .{ .string = text });
        };
    }
    return .{ .environmentVariables = .{ .object = object } };
}

// ============================================================================
// Edits (InspectorStyleSheet::SetStyleText, SetRuleSelector, AddRule,
// SetText; InspectorCSSAgent's FrontendOperationScope: a client's own edit
// sends no styleSheetChanged)
// ============================================================================

/// JsonRangeToSourceRange: a protocol range as byte offsets of `text`.
fn rangeIn(session: *PageSession, text: []const u8, range: C.SourceRange) !css_source.Range {
    if (range.startLine < 0) return session.fail("range.startLine must be a non-negative integer");
    if (range.startColumn < 0) return session.fail("range.startColumn must be a non-negative integer");
    if (range.endLine < 0) return session.fail("range.endLine must be a non-negative integer");
    if (range.endColumn < 0) return session.fail("range.endColumn must be a non-negative integer");
    const lines = try css_source.Lines.init(session.arena.?, text);
    const start = lines.offsetOf(@intCast(range.startLine), @intCast(range.startColumn)) orelse return session.fail("Specified range is out of bounds");
    const end = lines.offsetOf(@intCast(range.endLine), @intCast(range.endColumn)) orelse return session.fail("Specified range is out of bounds");
    if (start > end) return session.fail("Range start must not succeed its end");
    return .{ .start = start, .end = end };
}

/// `text` with `range` replaced by `with` (ReplaceText), into the arena.
fn replaced(arena: Allocator, text: []const u8, range: css_source.Range, with: []const u8) ![]const u8 {
    return std.mem.concat(arena, u8, &.{ text[0..range.start], with, text[range.end..] });
}

/// The document a sheet's edits parse in (its realm resolves url()s).
fn editContext(session: *PageSession, record: *SheetRecord) ?*runtime.Instance {
    return documentOfRecord(session, record);
}

/// The sheet's new text after an edit of DevTools' own: kept, reparsed,
/// and its CSSOM change not announced back (FrontendOperationScope).
fn textEdited(sheet: *Sheet, text: []const u8) !void {
    try sheet.setText(text);
    sheet.locally_modified = true;
    sheet.synced_version = sheet.record.contents_version;
}

pub fn setStyleSheetText(session: *PageSession, params: C.setStyleSheetText.Params) !C.setStyleSheetText.Result {
    session.states.CSS.frontend_operation = true;
    defer session.states.CSS.frontend_operation = false;
    if (inlineElementNamed(session, params.styleSheetId)) |element| {
        try setInlineStyleText(session, element, params.text);
        return .{};
    }
    const sheet = sheetNamed(session, params.styleSheetId) orelse return session.fail("No style sheet with given id found");
    // InspectorStyleSheet::SetText: the sheet's rules from the text.
    const document = editContext(session, sheet.record) orelse return session.fail("No style sheet with given id found");
    try dom.style.cssom.replaceRules(document, sheet.record, params.text);
    sheet.record.changed();
    try textEdited(sheet, params.text);
    return .{ .sourceMapURL = css_sheets.magicComment(sheet.text, "sourceMappingURL") };
}

/// InspectorStyleSheetForInlineStyle::SetText: the element's style
/// attribute set.
fn setInlineStyleText(session: *PageSession, element: *runtime.Instance, text: []const u8) !void {
    // SetElementStyleAction: an action of the DOM agent's history.
    var editor = try dom_domain.editorOf(session);
    editor.setAttribute(element, "style", text) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return session.fail("Could not set the style attribute"),
    };
}

pub fn setStyleTexts(session: *PageSession, params: C.setStyleTexts.Params) !C.setStyleTexts.Result {
    session.states.CSS.frontend_operation = true;
    defer session.states.CSS.frontend_operation = false;
    const arena = session.arena.?;
    var styles: std.ArrayList(C.CSSStyle) = .empty;
    for (params.edits, 0..) |edit, i| {
        const style = setStyleText(session, edit) catch |err| switch (err) {
            error.Protocol => {
                const message = try std.fmt.allocPrint(arena, "Failed applying edit #{d}: {s}", .{ i, session.failure.message() });
                return session.fail(message);
            },
            else => return err,
        };
        try styles.append(arena, style);
    }
    return .{ .styles = styles.items };
}

/// One edit of setStyleTexts (MultipleStyleTextsActions, SetStyleText).
fn setStyleText(session: *PageSession, edit: C.StyleDeclarationEdit) !C.CSSStyle {
    const arena = session.arena.?;
    if (inlineElementNamed(session, edit.styleSheetId)) |element| {
        try setInlineStyleText(session, element, edit.text);
        return inlineStyle(session, element);
    }
    const sheet = sheetNamed(session, edit.styleSheetId) orelse return session.fail("No style sheet with given id found");
    const range = try rangeIn(session, sheet.text, edit.range);
    const source = try sheet.sourceData();
    const index = source.indexOfDeclarations(range) orelse return session.fail("Source range didn't match existing style source range");
    if (!css_source.hasProperties(source.data.items[index].kind)) return session.fail("Source range didn't match existing style source range");
    var mapping = try sheet.mapping(arena);
    const rule = mapping.ruleFor(index) orelse return session.fail("Source range didn't match existing style source range");
    const block = rule.block() orelse return session.fail("Source range didn't match existing style source range");
    const document = editContext(session, sheet.record) orelse return session.fail("Source range didn't match existing style source range");
    var context = try dom.style.engine.resource_loading.ParseContext.forSheet(sheet.record, document, edit.text);
    defer context.deinit();
    try block.setCssText(context.options(), edit.text);
    sheet.record.changed();
    try textEdited(sheet, try replaced(arena, sheet.text, source.data.items[index].declarations, edit.text));
    // TakeSerializedStyle: the rule's style over the new source data.
    var contexts: Contexts = .{};
    const c = (try contexts.of(session, sheet.record)).?;
    return buildStyle(arena, .{ .block = rule.block(), .data = c.mapping.sourceFor(rule), .text = sheet.text, .lines = &c.lines, .sheet_id = sheet.id });
}

pub fn setRuleSelector(session: *PageSession, params: C.setRuleSelector.Params) !C.setRuleSelector.Result {
    session.states.CSS.frontend_operation = true;
    defer session.states.CSS.frontend_operation = false;
    const arena = session.arena.?;
    const sheet = sheetNamed(session, params.styleSheetId) orelse return session.fail("No style sheet with given id found");
    const range = try rangeIn(session, sheet.text, params.range);
    const source = try sheet.sourceData();
    const index = source.indexOfHeader(range) orelse return session.fail("Source range didn't match existing source range");
    if (!css_source.hasProperties(source.data.items[index].kind)) return session.fail("Source range didn't match existing source range");
    var mapping = try sheet.mapping(arena);
    const rule = mapping.ruleFor(index) orelse return session.fail("Source range didn't match existing style source range");
    if (rule.kind() != .style) return session.fail("Source range didn't match existing style source range");
    // VerifySelectorText, then CSSStyleRule::setSelectorText.
    const namespaces = sheet.record.namespaces;
    const text = try dom.style.css.rules.serializeComponentValues(rule.allocator, params.selector);
    const nesting = if (rule.parent_rule) |parent| dom.style.rules.nestingKindInside(parent) else null;
    const parsed = dom.style.rules.parseCssomSelectorIn(rule.allocator, text, namespaces, nesting) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => {
            rule.allocator.free(text);
            return session.fail("Selector or media text is not valid.");
        },
    };
    try dom.style.rules.replaceStyleSelector(rule, parsed);
    sheet.record.changed();
    try textEdited(sheet, try replaced(arena, sheet.text, source.data.items[index].header, params.selector));
    var contexts: Contexts = .{};
    const c = (try contexts.of(session, sheet.record)).?;
    return .{ .selectorList = try selectorList(arena, rule, c.mapping.sourceFor(rule), c) };
}

pub fn addRule(session: *PageSession, params: C.addRule.Params) !C.addRule.Result {
    session.states.CSS.frontend_operation = true;
    defer session.states.CSS.frontend_operation = false;
    const arena = session.arena.?;
    const sheet = sheetNamed(session, params.styleSheetId) orelse return session.fail("No style sheet with given id found");
    const location = try rangeIn(session, sheet.text, params.location);
    if (location.start != location.end) return session.fail("Source range must be collapsed.");
    const source = try sheet.sourceData();
    var mapping = try sheet.mapping(arena);
    // InsertCSSOMRuleBySourceRange: not inside a selector; within a rule
    // body only a @media rule's; before the first rule after it.
    var containing: ?usize = null;
    for (source.data.items, 0..) |d, i| {
        if (d.header.start < location.start and location.start < d.body.start) return session.fail("Cannot insert rule inside rule selector.");
        if (location.start < d.body.start or d.body.end < location.start) continue;
        if (containing == null or source.data.items[containing.?].body.end - source.data.items[containing.?].body.start > d.body.end - d.body.start) containing = i;
    }
    var after: ?usize = null;
    for (source.data.items, 0..) |d, i| if (d.header.start >= location.end) {
        after = i;
        break;
    };
    const before_rule: ?*Rule = if (after) |a| mapping.ruleFor(a) else null;
    const document = editContext(session, sheet.record) orelse return session.fail("No style sheet with given id found");
    const of: dom.style.sheet.RulesOf = if (containing) |ci| of: {
        const container = mapping.ruleFor(ci) orelse return session.fail("Cannot insert rule in non-media rule.");
        if (container.kind() != .media) return session.fail("Cannot insert rule in non-media rule.");
        break :of .{ .rule = container };
    } else .{ .sheet = sheet.record };
    const list = switch (of) {
        .sheet => |r| r.rules orelse return session.fail("Style is read-only."),
        .rule => |r| r.children().?.*,
    };
    var index: u32 = 0;
    while (index < list.items.len) : (index += 1) if (list.items[index] == before_rule) break;
    _ = dom.style.cssom.insertRule(document, of, params.ruleText, index, .{}) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return session.fail("Rule text is not valid."),
    };
    const inserted = switch (of) {
        .sheet => |r| r.rules.?.items[index],
        .rule => |r| r.children().?.items[index],
    };
    if (inserted.kind() != .style) return session.fail("Rule text is not valid.");
    try textEdited(sheet, try replaced(arena, sheet.text, location, params.ruleText));
    var contexts: Contexts = .{};
    return .{ .rule = try buildRule(session, &contexts, inserted, sheet.record, sheet.origin, false) };
}

// ============================================================================
// Reads over a sheet's rules
// ============================================================================

/// AssertInspectorStyleSheetForId: a bound sheet (not an inline style).
fn assertSheet(session: *PageSession, id: []const u8) !*Sheet {
    return sheetNamed(session, id) orelse session.fail("No style sheet with given id found");
}

/// Each simple selector of `rule`'s selectors, compound by compound.
fn forEachClass(arena: Allocator, rule: *Rule, out: *std.StringArrayHashMapUnmanaged(void)) !void {
    const list = rule.matchingSelectors() orelse return;
    for (list.selectors) |*complex| {
        try compoundClasses(arena, &complex.compound, out);
        for (complex.combinators) |*pair| try compoundClasses(arena, &pair.compound, out);
    }
}

fn compoundClasses(arena: Allocator, compound: anytype, out: *std.StringArrayHashMapUnmanaged(void)) !void {
    for (compound.simple_selectors) |*simple| switch (simple.*) {
        .Class => |c| try out.put(arena, c.class_name, {}),
        else => {},
    };
}

/// InspectorStyleSheet::CollectClassNames: the class names of the text's
/// style rules (a hash set: in no order).
pub fn collectClassNames(session: *PageSession, params: C.collectClassNames.Params) !C.collectClassNames.Result {
    const sheet = try assertSheet(session, params.styleSheetId);
    const arena = session.arena.?;
    const source = try sheet.sourceData();
    var names: std.StringArrayHashMapUnmanaged(void) = .empty;
    for (source.flat.items) |rule| if (rule.kind() == .style) try forEachClass(arena, rule, &names);
    return .{ .classNames = names.keys() };
}

/// The selectors of a rule's list as CSSOM serializes each.
fn selectorTexts(arena: Allocator, prelude: []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var depth: usize = 0;
    var start: usize = 0;
    var quote: ?u8 = null;
    for (prelude, 0..) |c, i| {
        if (quote) |q| {
            if (c == q) quote = null;
            continue;
        }
        switch (c) {
            '"', '\'' => quote = c,
            '(', '[' => depth += 1,
            ')', ']' => depth -|= 1,
            ',' => if (depth == 0) {
                try out.append(arena, std.mem.trim(u8, prelude[start..i], " \t\n\r\x0c"));
                start = i + 1;
            },
            else => {},
        }
    }
    try out.append(arena, std.mem.trim(u8, prelude[start..], " \t\n\r\x0c"));
    return out.items;
}

/// getLocationForSelector: the header range, in the document's lines and
/// columns, of each style rule with a selector whose text is
/// `selectorText`.
pub fn getLocationForSelector(session: *PageSession, params: C.getLocationForSelector.Params) !C.getLocationForSelector.Result {
    const sheet = try assertSheet(session, params.styleSheetId);
    const arena = session.arena.?;
    var contexts: Contexts = .{};
    const c = (try contexts.of(session, sheet.record)).?;
    const style_start = if (sheet.record.owner_node) |owner| (if (session.side) |side| side.styleStartOf(owner) else null) else null;
    var ranges: std.ArrayList(C.SourceRange) = .empty;
    for (c.mapping.cssom) |rule| {
        if (rule.kind() != .style) continue;
        for (try selectorTexts(arena, rule.prelude)) |text| {
            if (!std.mem.eql(u8, text, params.selectorText)) continue;
            const data = c.mapping.sourceFor(rule) orelse continue;
            var range = sourceRangeOf(c, data.header);
            if (style_start) |s| {
                if (range.startLine == 0) range.startColumn += s.start_col;
                if (range.endLine == 0) range.endColumn += s.start_col;
                range.startLine += s.start_line;
                range.endLine += s.start_line;
            }
            try ranges.append(arena, range);
        }
    }
    if (ranges.items.len == 0) {
        const document = documentOfRecord(session, sheet.record);
        const url = if (sheet.record.location) |l| l else if (document) |d| try documentUrl(arena, d) else "";
        return session.failWithCode(.invalid_params, try std.fmt.allocPrint(arena, "Failed to find selector '{s}' in style sheet {s}", .{ params.selectorText, url }));
    }
    return .{ .ranges = ranges.items };
}

/// getLonghandProperties: `value` parsed as the shorthand, each longhand
/// serialized.
pub fn getLonghandProperties(session: *PageSession, params: C.getLonghandProperties.Params) !C.getLonghandProperties.Result {
    try assertEnabled(session);
    const property = css.properties.lookup(params.shorthandName) orelse return session.fail("Invalid shorthandName");
    if (property != .shorthand) return session.fail("Invalid shorthandName");
    const list = (try longhands(session.arena.?, params.shorthandName, params.value, false)) orelse return session.fail("Error parsing shorthand.");
    return .{ .longhandProperties = list };
}

/// The cascade layer tree of the element's tree scope (BuildLayerDataObject):
/// sublayers before their parent in `order`, the implicit outer layer last.
pub fn getLayersForNode(session: *PageSession, params: C.getLayersForNode.Params) !C.getLayersForNode.Result {
    try assertEnabled(session);
    const element = try dom_domain.elementNamed(session, params.nodeId);
    const arena = session.arena.?;
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return session.fail("Document is not available");
    var root: LayerNode = .{ .name = "implicit outer layer" };
    const entries = dom.style.engine.activeStyleSheets(arena, document) catch &.{};
    for (entries) |entry| {
        if (entry.is_shadow) continue;
        if (entry.record.rules) |list| for (list.items) |rule| try collectLayers(arena, &root, rule);
    }
    var order: i64 = 0;
    return .{ .rootLayer = try root.build(arena, &order) };
}

const LayerNode = struct {
    name: []const u8,
    children: std.ArrayList(*LayerNode) = .empty,

    fn child(self: *LayerNode, arena: Allocator, name: []const u8) !*LayerNode {
        for (self.children.items) |c| if (std.mem.eql(u8, c.name, name)) return c;
        const node = try arena.create(LayerNode);
        node.* = .{ .name = name };
        try self.children.append(arena, node);
        return node;
    }

    fn build(self: *LayerNode, arena: Allocator, order: *i64) !C.CSSLayerData {
        var subs: std.ArrayList(C.CSSLayerData) = .empty;
        for (self.children.items) |c| try subs.append(arena, try c.build(arena, order));
        const mine = order.*;
        order.* += 1;
        return .{ .name = self.name, .subLayers = if (subs.items.len != 0) subs.items else null, .order = @floatFromInt(mine) };
    }
};

/// The layers a rule declares, under `parent` (a dotted name nests).
fn collectLayers(arena: Allocator, parent: *LayerNode, rule: *Rule) !void {
    switch (rule.data) {
        .layer_block => |*l| {
            var node = parent;
            var anonymous_name: []const u8 = "";
            if (l.name) |name| {
                var parts = std.mem.splitScalar(u8, name, '.');
                while (parts.next()) |part| node = try node.child(arena, part);
            } else {
                anonymous_name = try std.fmt.allocPrint(arena, "#anonymous", .{});
                node = try node.child(arena, anonymous_name);
            }
            for (l.children.items) |c| try collectLayers(arena, node, c);
        },
        .layer_statement => |*s| for (s.names) |name| {
            var node = parent;
            var parts = std.mem.splitScalar(u8, name, '.');
            while (parts.next()) |part| node = try node.child(arena, part);
        },
        else => if (rule.children()) |list| for (list.items) |c| try collectLayers(arena, parent, c),
    }
}

/// getAnimatedStylesForNode: the element's animations' and transitions'
/// styles, and its ancestors'. TODO(cdp2a): read the running animations'
/// keyframe effects (dom.style animations) - none are reported yet.
pub fn getAnimatedStylesForNode(session: *PageSession, params: C.getAnimatedStylesForNode.Params) !C.getAnimatedStylesForNode.Result {
    try assertEnabled(session);
    const element = try dom_domain.elementNamed(session, params.nodeId);
    const arena = session.arena.?;
    var inherited: std.ArrayList(C.InheritedAnimatedStyleEntry) = .empty;
    var parent = parentElementFlat(element);
    while (parent) |p| : (parent = parentElementFlat(p)) try inherited.append(arena, .{ .animationStyles = &.{} });
    return .{ .animationStyles = &.{}, .transitionsStyle = .{ .cssProperties = &.{}, .shorthandEntries = &.{} }, .inherited = inherited.items };
}

pub fn forceStartingStyle(session: *PageSession, params: C.forceStartingStyle.Params) !C.forceStartingStyle.Result {
    try assertEnabled(session);
    _ = try dom_domain.elementNamed(session, params.nodeId);
    const st = &session.states.CSS;
    const current = st.forced_starting.contains(params.nodeId);
    if (current == params.forced) return .{};
    if (params.forced) try st.forced_starting.put(session.allocator, params.nodeId, {}) else _ = st.forced_starting.swapRemove(params.nodeId);
    forcedStatesChanged(session);
    return .{};
}

/// forcePositionTryOption: kept for the node; position-try fallbacks are
/// chosen in layout, which answers through the layout protocol (#53).
pub fn forcePositionTryOption(session: *PageSession, params: C.forcePositionTryOption.Params) !C.forcePositionTryOption.Result {
    try assertEnabled(session);
    _ = try dom_domain.elementNamed(session, params.nodeId);
    if (params.index) |index| if (index < 0) return session.failWithCode(.invalid_params, "Index must be non-negative");
    const st = &session.states.CSS;
    if (params.index) |index| try st.position_try.put(session.allocator, params.nodeId, @intCast(index)) else _ = st.position_try.swapRemove(params.nodeId);
    return .{};
}

pub fn setLocalFontsEnabled(session: *PageSession, params: C.setLocalFontsEnabled.Params) !C.setLocalFontsEnabled.Result {
    session.states.CSS.local_fonts = params.enabled;
    return .{};
}

/// getPlatformFontsForNode: the fonts the node's laid-out text was shaped
/// with - none for a node with no layout object, as every node is until a
/// renderer lays out (the layout protocol, #53).
pub fn getPlatformFontsForNode(session: *PageSession, params: C.getPlatformFontsForNode.Params) !C.getPlatformFontsForNode.Result {
    try assertEnabled(session);
    _ = try dom_domain.nodeNamed(session, params.nodeId, null, null);
    return .{ .fonts = &.{} };
}

/// getBackgroundColors (InspectorContrast::GetBackgroundColors, GetTextInfo):
/// for an element whose only child is text, the page's base background
/// color and those of the elements its text box overlaps - none while no
/// renderer gives the text a box (#53) - and its computed font size and
/// weight.
pub fn getBackgroundColors(session: *PageSession, params: C.getBackgroundColors.Params) !C.getBackgroundColors.Result {
    const element = try dom_domain.elementNamed(session, params.nodeId);
    const arena = session.arena.?;
    var result: C.getBackgroundColors.Result = .{};
    const node = dom.instance_bridge.getNodeBase(element) orelse return result;
    const only_text = if (node.firstChild()) |first| first.node_type == dom.NodeBase.TEXT_NODE and first.next_sibling == null else false;
    if (only_text) {
        // LocalFrameView::BaseBackgroundColor: opaque white.
        const colors = try arena.alloc([]const u8, 1);
        colors[0] = "rgb(255, 255, 255)";
        result.backgroundColors = colors;
    }
    const held = (dom.style.engine.computedStyle(element, null) catch return error.OutOfMemory) orelse return result;
    defer held.release();
    var buf: std.ArrayList(u8) = .empty;
    held.style.serializeResolved(.font_size, &buf, arena) catch {};
    if (buf.items.len != 0) result.computedFontSize = try arena.dupe(u8, buf.items);
    buf.clearRetainingCapacity();
    held.style.serializeResolved(.font_weight, &buf, arena) catch {};
    if (buf.items.len != 0) result.computedFontWeight = try arena.dupe(u8, buf.items);
    return result;
}

// ============================================================================
// Computed-style tracking (trackComputedStyleUpdates,
// takeComputedStyleUpdates, trackComputedStyleUpdatesForNode)
// ============================================================================

pub fn trackComputedStyleUpdates(session: *PageSession, params: C.trackComputedStyleUpdates.Params) !C.trackComputedStyleUpdates.Result {
    const st = &session.states.CSS;
    const allocator = session.allocator;
    st.clearTracking(allocator);
    if (params.propertiesToTrack.len == 0) {
        // An empty list answers a waiting take with the nodes so far.
        if (st.take_reply) |reply| {
            st.take_reply = null;
            reply.ok(.{ .nodeIds = &.{} });
        }
        return .{};
    }
    for (params.propertiesToTrack) |p| {
        const entry = try st.tracked.getOrPut(allocator, p.name);
        if (!entry.found_existing) {
            entry.key_ptr.* = try allocator.dupe(u8, p.name);
            entry.value_ptr.* = .empty;
        }
        try entry.value_ptr.append(allocator, try allocator.dupe(u8, p.value));
    }
    // Each bound element's tracked values now, to see them change.
    try snapshotTracked(session, false);
    return .{};
}

pub fn takeComputedStyleUpdates(session: *PageSession, _: C.takeComputedStyleUpdates.Params, reply: Reply(C.takeComputedStyleUpdates)) !void {
    const st = &session.states.CSS;
    if (st.tracked.count() == 0) return reply.fail(.server_error, "No computed styles are being tracked right now.");
    if (st.take_reply != null) return reply.fail(.server_error, "A previous request has not been resolved yet.");
    try snapshotTracked(session, true);
    if (st.updated_nodes.count() != 0) {
        reply.ok(.{ .nodeIds = try session.arena.?.dupe(i64, st.updated_nodes.keys()) });
        st.updated_nodes.clearRetainingCapacity();
        return;
    }
    st.take_reply = reply;
}

pub fn trackComputedStyleUpdatesForNode(session: *PageSession, params: C.trackComputedStyleUpdatesForNode.Params) !C.trackComputedStyleUpdatesForNode.Result {
    const st = &session.states.CSS;
    st.track_node = params.nodeId;
    st.track_node_version = 0;
    if (params.nodeId) |id| if (session.states.DOM.map) |map| if (map.nodeOf(id)) |element| {
        st.track_node_version = (try styleHash(session.arena.?, element)) orelse 0;
    };
    return .{};
}

/// A hash of the element's computed style, every longhand serialized.
fn styleHash(arena: Allocator, element: *runtime.Instance) !?u64 {
    if ((interfaces.Node.get_nodeType(element) catch 0) != 1) return null;
    const held = (dom.style.engine.computedStyle(element, null) catch return null) orelse return null;
    defer held.release();
    var hasher = std.hash.Wyhash.init(0);
    var buf: std.ArrayList(u8) = .empty;
    for (css.properties.lexicographic) |l| {
        buf.clearRetainingCapacity();
        held.style.serializeResolved(l, &buf, arena) catch continue;
        hasher.update(buf.items);
        hasher.update(&.{0});
    }
    return hasher.final() | 1;
}

/// Each bound element's tracked property values, compared with the last
/// seen (Blink's DidUpdateComputedStyle: a node whose tracked property
/// changed to or from a tracked value is updated); `note` records changes.
fn snapshotTracked(session: *PageSession, note: bool) !void {
    const st = &session.states.CSS;
    if (st.tracked.count() == 0) return;
    const map = session.states.DOM.map orelse return;
    const arena = session.arena.?;
    var it = map.by_id.iterator();
    while (it.next()) |bound| {
        const bound_id = bound.key_ptr.*;
        // A bound pseudo-element is its element's address and its kind
        // (node_ids.pseudoKey): its own style is tracked too (a PseudoElement
        // is an Element in Blink's DidUpdateComputedStyle).
        const kind = bound.value_ptr.node & 7;
        const element: *runtime.Instance = @ptrFromInt(bound.value_ptr.node & ~@as(usize, 7));
        if (runtime.SlabAllocator.generationOf(element) != bound.value_ptr.generation) continue;
        if ((interfaces.Node.get_nodeType(element) catch 0) != 1) continue;
        const pseudo: ?[]const u8 = switch (kind) {
            0 => null,
            1 => "before",
            2 => "after",
            3 => "marker",
            4 => "backdrop",
            else => continue,
        };
        const held = (dom.style.engine.computedStyle(element, pseudo) catch null) orelse continue;
        defer held.release();
        var text: std.ArrayList(u8) = .empty;
        var matched = false;
        var tracked_it = st.tracked.iterator();
        while (tracked_it.next()) |entry| {
            const property = css.properties.lookup(entry.key_ptr.*) orelse continue;
            if (property != .longhand) continue;
            var buf: std.ArrayList(u8) = .empty;
            held.style.serializeResolved(property.longhand, &buf, arena) catch continue;
            for (entry.value_ptr.items) |v| if (std.mem.eql(u8, v, buf.items)) {
                matched = true;
            };
            try text.appendSlice(arena, buf.items);
            try text.append(arena, 0);
        }
        const previous = st.tracked_values.get(bound_id);
        const changed = previous == null or !std.mem.eql(u8, previous.?, text.items);
        if (changed) {
            const copy = try session.allocator.dupe(u8, text.items);
            if (try st.tracked_values.fetchPut(session.allocator, bound_id, copy)) |old| session.allocator.free(old.value);
            if (note and previous != null and (matched or previousMatched(st, previous.?))) try st.updated_nodes.put(session.allocator, bound_id, {});
        }
    }
}

fn previousMatched(st: *State, previous: []const u8) bool {
    var values = std.mem.splitScalar(u8, previous, 0);
    var tracked_it = st.tracked.iterator();
    while (tracked_it.next()) |entry| {
        const value = values.next() orelse return false;
        for (entry.value_ptr.items) |v| if (std.mem.eql(u8, v, value)) return true;
    }
    return false;
}

/// createStyleSheet: the frame's document's inspector style sheet
/// (CreateViaInspectorStyleSheet), made now if it has none or `force`.
pub fn createStyleSheet(session: *PageSession, params: C.createStyleSheet.Params) !C.createStyleSheet.Result {
    const bc = frames.frameNamed(session, params.frameId) orelse return session.fail("Frame not found");
    const document = frames.documentOf(bc) orelse return session.fail("Frame does not have a document");
    const engine = dom.style.hooks.engineOf(document) orelse return session.fail("No target stylesheet found");
    const record = try engine.inspectorSheet(document, params.force orelse false);
    const sheet = try bind(session, record, .inspector);
    try updateActiveStyleSheets(session, document);
    return .{ .styleSheetId = sheet.id };
}

/// An at-rule's prelude edit (setMediaText, setSupportsText,
/// setContainerQueryText, setScopeText, setKeyframeKey,
/// setPropertyRulePropertyName): the rule whose header range is `range`,
/// of a kind `kinds` holds, given `text`. Blink edits the rule in place
/// through CSSOM; Crane sets the sheet's rules from its edited text
/// (InspectorStyleSheet::SetText's path), so the page's rule objects of that
/// sheet are new ones - a stated deviation in CSSOM object identity only.
/// Returns the rule now at that place and its context.
fn editHeader(session: *PageSession, sheet_id: []const u8, range_param: C.SourceRange, text: []const u8, kinds: []const dom.style.rules.Kind, invalid: []const u8) !struct { rule: *Rule, context: *SheetContext } {
    const arena = session.arena.?;
    const sheet = try assertSheet(session, sheet_id);
    const range = try rangeIn(session, sheet.text, range_param);
    const source = try sheet.sourceData();
    const index = source.indexOfHeader(range) orelse return session.fail("Source range didn't match existing source range");
    var mapping = try sheet.mapping(arena);
    const old_rule = mapping.ruleFor(index) orelse return session.fail("Source range didn't match existing style source range");
    if (std.mem.indexOfScalar(dom.style.rules.Kind, kinds, old_rule.kind()) == null) return session.fail("Source range didn't match existing style source range");
    const new_text = try replaced(arena, sheet.text, source.data.items[index].header, text);
    // The text must keep a rule of that kind there (Blink's Verify*Text).
    var check = try css_source.parseSheet(session.allocator, new_text);
    defer check.deinit();
    if (index >= check.data.items.len or check.data.items[index].kind != old_rule.kind()) return session.fail(invalid);
    const document = editContext(session, sheet.record) orelse return session.fail("Source range didn't match existing source range");
    try dom.style.cssom.replaceRules(document, sheet.record, new_text);
    sheet.record.changed();
    try textEdited(sheet, new_text);
    var contexts = try arena.create(Contexts);
    contexts.* = .{};
    const c = (try contexts.of(session, sheet.record)).?;
    const rule = c.mapping.ruleFor(index) orelse return session.fail(invalid);
    return .{ .rule = rule, .context = c };
}

pub fn setMediaText(session: *PageSession, params: C.setMediaText.Params) !C.setMediaText.Result {
    const edited = try editHeader(session, params.styleSheetId, params.range, params.text, &.{.media}, "Selector or media text is not valid.");
    const data = edited.context.mapping.sourceFor(edited.rule);
    return .{ .media = try mediaObject(session, &edited.rule.data.media.list, .mediaRule, edited.context.sheet.record, if (data) |d| sourceRangeOf(edited.context, d.header) else null, edited.context.sheet.id) };
}

pub fn setSupportsText(session: *PageSession, params: C.setSupportsText.Params) !C.setSupportsText.Result {
    const edited = try editHeader(session, params.styleSheetId, params.range, params.text, &.{.supports}, "Supports text is not valid.");
    const data = edited.context.mapping.sourceFor(edited.rule);
    return .{ .supports = .{ .text = edited.rule.prelude, .active = edited.rule.data.supports.holds, .range = if (data) |d| sourceRangeOf(edited.context, d.header) else null, .styleSheetId = edited.context.sheet.id } };
}

pub fn setContainerQueryText(session: *PageSession, params: C.setContainerQueryText.Params) !C.setContainerQueryText.Result {
    const edited = try editHeader(session, params.styleSheetId, params.range, params.text, &.{.container}, "Container query text is not valid.");
    const data = edited.context.mapping.sourceFor(edited.rule);
    return .{ .containerQuery = try containerObject(session.arena.?, &edited.rule.data.container, if (data) |d| sourceRangeOf(edited.context, d.header) else null, edited.context.sheet.id) };
}

pub fn setContainerQueryConditionText(session: *PageSession, params: C.setContainerQueryConditionText.Params) !C.setContainerQueryConditionText.Result {
    const edited = try editHeader(session, params.styleSheetId, params.range, params.text, &.{.container}, "Container query text is not valid.");
    const data = edited.context.mapping.sourceFor(edited.rule);
    return .{ .containerQuery = try containerObject(session.arena.?, &edited.rule.data.container, if (data) |d| sourceRangeOf(edited.context, d.header) else null, edited.context.sheet.id) };
}

pub fn setScopeText(session: *PageSession, params: C.setScopeText.Params) !C.setScopeText.Result {
    const edited = try editHeader(session, params.styleSheetId, params.range, params.text, &.{.scope}, "Scope text is not valid.");
    const data = edited.context.mapping.sourceFor(edited.rule);
    return .{ .scope = .{ .text = edited.rule.prelude, .range = if (data) |d| sourceRangeOf(edited.context, d.header) else null, .styleSheetId = edited.context.sheet.id } };
}

pub fn setKeyframeKey(session: *PageSession, params: C.setKeyframeKey.Params) !C.setKeyframeKey.Result {
    const edited = try editHeader(session, params.styleSheetId, params.range, params.keyText, &.{.keyframe}, "Keyframe key text is not valid.");
    const data = edited.context.mapping.sourceFor(edited.rule);
    return .{ .keyText = .{ .text = edited.rule.prelude, .range = if (data) |d| sourceRangeOf(edited.context, d.header) else null } };
}

pub fn setPropertyRulePropertyName(session: *PageSession, params: C.setPropertyRulePropertyName.Params) !C.setPropertyRulePropertyName.Result {
    const edited = try editHeader(session, params.styleSheetId, params.range, params.propertyName, &.{.property}, "Property name text is not valid.");
    const data = edited.context.mapping.sourceFor(edited.rule);
    return .{ .propertyName = .{ .text = edited.rule.data.property.name, .range = if (data) |d| sourceRangeOf(edited.context, d.header) else null } };
}

/// DidModifyDOMAttr / DidInvalidateStyleAttr: an element with an inline
/// style sheet has it changed (InspectorStyleSheetForInlineStyle::
/// DidModifyElementAttribute -> styleSheetChanged), but for a client's own
/// edit (FrontendOperationScope).
pub fn inlineStyleMayHaveChanged(session: *PageSession, element: *runtime.Instance) void {
    const st = &session.states.CSS;
    if (!st.enabled or st.frontend_operation) return;
    const generation = runtime.SlabAllocator.generationOf(element);
    for (st.inline_sheets.items) |s| if (s.element == element and s.generation == generation) {
        session.emit(C.styleSheetChanged, .{ .styleSheetId = s.id });
        return;
    };
}

/// CreateShorthandValue: `shorthand: old_value` with its longhand
/// `longhand` set to `value`, serialized as the shorthand again.
fn shorthandWithLonghand(arena: Allocator, shorthand: []const u8, old_value: []const u8, important: bool, longhand: []const u8, value: []const u8) ![]const u8 {
    var old = old_value;
    if (important) {
        if (std.mem.lastIndexOf(u8, old, "!")) |bang| old = std.mem.trimEnd(u8, old[0..bang], " \t\n\r\x0c");
    }
    var block = DeclarationBlock.init(arena);
    defer block.deinit();
    _ = try block.setProperty(.{ .allocator = arena }, shorthand, old, "");
    _ = try block.setProperty(.{ .allocator = arena }, longhand, value, "");
    var buf: std.ArrayList(u8) = .empty;
    try block.getPropertyValue(shorthand, &buf);
    return buf.items;
}

/// The first shorthand that sets `longhand` (getMatchingShorthandsForLonghand's
/// first), or none.
fn firstShorthandOf(longhand: css.properties.Longhand) ?[]const u8 {
    for (std.enums.values(css.properties.Shorthand)) |s| {
        for (s.longhands()) |l| if (l == longhand) return s.name();
    }
    return null;
}

/// setEffectivePropertyValueForNode: the declaration of `propertyName` that
/// wins for the element (FindEffectiveDeclaration over the inline style,
/// then the matched rules from the highest), its value replaced in its
/// sheet's text - or, with none, appended to the inline style.
pub fn setEffectivePropertyValueForNode(session: *PageSession, params: C.setEffectivePropertyValueForNode.Params) !C.setEffectivePropertyValueForNode.Result {
    const element = try dom_domain.elementNamed(session, params.nodeId);
    const arena = session.arena.?;
    const property = css.properties.lookup(params.propertyName);
    if (property == null and !std.mem.startsWith(u8, params.propertyName, "--")) return session.fail("Invalid property name");
    // The shorthand that holds the longhand (getMatchingShorthandsForLonghand's first).
    const shorthand: ?[]const u8 = if (property) |p| (if (p == .longhand) firstShorthandOf(p.longhand) else null) else null;
    const block = dom.style.inline_style.blockOf(element) catch null;
    var in_inline = false;
    if (block) |b| {
        var buf: std.ArrayList(u8) = .empty;
        defer buf.deinit(b.allocator);
        try b.getPropertyValue(params.propertyName, &buf);
        in_inline = buf.items.len != 0;
    }
    var target_rule: ?*Rule = null;
    if (!in_inline) {
        var insp = try dom.style.engine.inspectMatchedRules(arena, element);
        defer insp.deinit(arena);
        var i = insp.matched_rules.len;
        while (i > 0) {
            i -= 1;
            const m = insp.matched_rules[i];
            if (m.origin == .user_agent) continue;
            const rule_block = m.rule.block() orelse continue;
            var buf: std.ArrayList(u8) = .empty;
            defer buf.deinit(rule_block.allocator);
            try rule_block.getPropertyValue(params.propertyName, &buf);
            if (buf.items.len != 0) {
                target_rule = m.rule;
                break;
            }
        }
    }
    // The source of the style to edit.
    var text: []const u8 = undefined;
    var data: RuleData = undefined;
    var sheet: ?*Sheet = null;
    if (target_rule) |rule| {
        const record = rule.sheet() orelse return session.fail("Can't find a source to edit");
        sheet = try bind(session, record, .regular);
        var mapping = try sheet.?.mapping(arena);
        data = (mapping.sourceFor(rule) orelse return session.fail("Can't find a source to edit")).*;
        text = sheet.?.text;
    } else {
        _ = try inlineSheetOf(session, element);
        text = try arena.dupe(u8, styleAttribute(element));
        data = try css_source.parseInline(arena, text);
    }
    var found: ?usize = null;
    var i = data.properties.len;
    while (i > 0) {
        i -= 1;
        const p = data.properties[i];
        if (p.disabled) continue;
        const named = std.mem.eql(u8, p.name, params.propertyName) or (shorthand != null and std.mem.eql(u8, p.name, shorthand.?));
        if (!named) continue;
        if (p.important or found == null) found = i;
        if (p.important) break;
    }
    const body = data.body;
    var style_text: []const u8 = text[body.start..body.end];
    if (found) |index| {
        const declaration = data.properties[index];
        // The shorthand that sets the longhand: its value with the longhand
        // changed (CreateShorthandValue).
        const new_value = if (std.mem.eql(u8, declaration.name, params.propertyName))
            params.value
        else
            try shorthandWithLonghand(arena, declaration.name, declaration.value, declaration.important, params.propertyName, params.value);
        const new_text = try std.fmt.allocPrint(arena, "{s}: {s}{s};", .{ declaration.name, new_value, if (declaration.important) " !important" else "" });
        style_text = try std.mem.concat(arena, u8, &.{ text[body.start..declaration.range.start], new_text, text[declaration.range.end..body.end] });
    } else {
        var addition = try std.fmt.allocPrint(arena, "\n{s}: {s};", .{ params.propertyName, params.value });
        const trimmed = std.mem.trim(u8, style_text, " \t\n\r\x0c");
        if (trimmed.len != 0 and !std.mem.endsWith(u8, trimmed, ";")) addition = try std.fmt.allocPrint(arena, ";{s}", .{addition});
        style_text = try std.mem.concat(arena, u8, &.{ style_text, addition });
    }
    if (sheet) |s| {
        const lines = try css_source.Lines.init(arena, s.text);
        const start = lines.position(body.start);
        const end = lines.position(body.end);
        _ = try setStyleText(session, .{ .styleSheetId = s.id, .range = .{ .startLine = start.line, .startColumn = start.column, .endLine = end.line, .endColumn = end.column }, .text = style_text });
    } else {
        try setInlineStyleText(session, element, style_text);
        // InspectorStyleSheetForInlineStyle::SetText: OnStyleSheetTextChanged.
        inlineStyleMayHaveChanged(session, element);
    }
    return .{};
}

// ============================================================================
// Rule usage (startRuleUsageTracking, takeCoverageDelta,
// stopRuleUsageTracking)
// ============================================================================

/// SetCoverageEnabled(true) and MarkAllElementsForStyleRecalc: from now,
/// each rule the document's styles use is reported once. Blink's
/// StyleRuleUsageTracker records the rules each style recalc matches;
/// Crane's styles resolve when read, so a take reads the rules each element
/// (and its pseudo-elements) matches now.
pub fn startRuleUsageTracking(session: *PageSession, _: C.startRuleUsageTracking.Params) !C.startRuleUsageTracking.Result {
    const st = &session.states.CSS;
    st.coverage = true;
    st.coverage_reported.clearRetainingCapacity();
    return .{};
}

pub fn takeCoverageDelta(session: *PageSession, _: C.takeCoverageDelta.Params) !C.takeCoverageDelta.Result {
    if (!session.states.CSS.coverage) return session.fail("CSS rule usage tracking is not enabled");
    return .{ .coverage = try coverageDelta(session), .timestamp = frames.monotonicSeconds() };
}

pub fn stopRuleUsageTracking(session: *PageSession, _: C.stopRuleUsageTracking.Params) !C.stopRuleUsageTracking.Result {
    const st = &session.states.CSS;
    if (!st.coverage) return session.fail("CSS rule usage tracking is not enabled");
    const usage = try coverageDelta(session);
    st.coverage = false;
    st.coverage_reported.clearRetainingCapacity();
    return .{ .ruleUsage = usage };
}

/// TakeDelta: the style rules used since the last take, each with the rules
/// it is nested in (BuildObjectForRuleUsage: a rule's whole text, a group
/// rule's to the end of its header).
fn coverageDelta(session: *PageSession) ![]const C.RuleUsage {
    const arena = session.arena.?;
    const st = &session.states.CSS;
    var out: std.ArrayList(C.RuleUsage) = .empty;
    const document = dom_domain.topDocument(session) orelse return out.items;
    try flushDocument(session, document);
    var contexts: Contexts = .{};
    var elements: std.ArrayList(*runtime.Instance) = .empty;
    try collectElements(arena, document, &elements);
    for (elements.items) |element| {
        var insp = dom.style.engine.inspectMatchedRules(arena, element) catch continue;
        defer insp.deinit(arena);
        try usedRules(session, &contexts, insp.matched_rules, &out);
        for (insp.pseudo_matches) |pm| try usedRules(session, &contexts, pm.matches, &out);
    }
    _ = st;
    return out.items;
}

fn usedRules(session: *PageSession, contexts: *Contexts, matches: []const dom.style.inspect.MatchedRule, out: *std.ArrayList(C.RuleUsage)) !void {
    const st = &session.states.CSS;
    const arena = session.arena.?;
    for (matches) |m| {
        if (m.origin == .user_agent) continue;
        const record = m.sheet orelse continue;
        if (st.coverage_reported.contains(@intFromPtr(m.rule))) continue;
        try st.coverage_reported.put(session.allocator, @intFromPtr(m.rule), {});
        const c = (try contexts.of(session, record)) orelse continue;
        var rule: ?*Rule = m.rule;
        while (rule) |r| : (rule = r.parent_rule) {
            const data = c.mapping.sourceFor(r) orelse continue;
            const group = switch (r.kind()) {
                .media, .supports, .scope, .container, .starting_style => true,
                else => false,
            };
            const end = if (group) data.header.end + 1 else data.body.end + 1;
            try out.append(arena, .{
                .styleSheetId = c.sheet.id,
                .startOffset = @floatFromInt(c.lines.utf16(data.header.start)),
                .endOffset = @floatFromInt(c.lines.utf16(@min(end, @as(u32, @intCast(c.sheet.text.len))))),
                .used = true,
            });
        }
    }
}

/// The document's elements, shadow trees' included, in tree order.
fn collectElements(arena: Allocator, root: *runtime.Instance, out: *std.ArrayList(*runtime.Instance)) !void {
    const node = dom.instance_bridge.getNodeBase(root) orelse return;
    var child = node.firstChild();
    while (child) |c| : (child = c.next_sibling) {
        if (c.node_type != dom.NodeBase.ELEMENT_NODE) continue;
        const element = c.registeredInstance() orelse continue;
        try out.append(arena, element);
        try collectElements(arena, element, out);
        if (interfaces.Element.get_shadowRoot(element) catch null) |shadow| try collectElements(arena, shadow, out);
    }
}

// ============================================================================
// Probe: forced pseudo-classes
// ============================================================================

const ForcedPseudo = dom.inspector_probes.ForcedPseudo;

/// ComputePseudoClassMask: the protocol's names of the pseudo-classes
/// forcePseudoState takes, as a mask over ForcedPseudo.
fn pseudoClassMask(names: []const []const u8) u32 {
    var mask: u32 = 0;
    for (names) |name| {
        inline for (@typeInfo(ForcedPseudo).@"enum".field_names, 0..) |field_name, i| {
            if (std.mem.eql(u8, name, comptime kebabField(field_name))) mask |= @as(u32, 1) << i;
        }
    }
    return mask;
}

fn bit(which: ForcedPseudo) u32 {
    return @as(u32, 1) << @backingInt(which);
}

pub fn forcePseudoState(session: *PageSession, params: C.forcePseudoState.Params) !C.forcePseudoState.Result {
    try assertEnabled(session);
    _ = try dom_domain.elementNamed(session, params.nodeId);
    const st = &session.states.CSS;
    const mask = pseudoClassMask(params.forcedPseudoClasses);
    const current = st.forced.get(params.nodeId) orelse 0;
    if (mask == current) return .{};
    if (mask != 0) try st.forced.put(session.allocator, params.nodeId, mask) else _ = st.forced.swapRemove(params.nodeId);
    // MarkAllElementsForStyleRecalc.
    forcedStatesChanged(session);
    return .{};
}

/// InspectorCSSAgent::ForcePseudoState: whether this session forces
/// `which` on `element` - forced :focus or :focus-within on a descendant
/// forces :focus-within on its ancestors (the focused-children count).
pub fn forcesPseudoState(session: *PageSession, element: *runtime.Instance, which: ForcedPseudo) bool {
    const st = &session.states.CSS;
    if (st.forced.count() == 0) return false;
    const map = session.states.DOM.map orelse return false;
    const id = map.boundId(element);
    if (id == 0) return false;
    if (which == .focus_within and focusedDescendant(session, map, element)) return true;
    const mask = st.forced.get(id) orelse return false;
    return mask & bit(which) != 0;
}

/// Whether a descendant of `element` has :focus or :focus-within forced
/// (Blink keeps it as a count on the ancestors:
/// IncrementFocusedCountForAncestors).
fn focusedDescendant(session: *PageSession, map: anytype, element: *runtime.Instance) bool {
    var it = session.states.CSS.forced.iterator();
    while (it.next()) |entry| {
        if (entry.value_ptr.* & (bit(.focus) | bit(.focus_within)) == 0) continue;
        const node = map.nodeOf(entry.key_ptr.*) orelse continue;
        var parent = parentElementFlat(node);
        while (parent) |p| : (parent = parentElementFlat(p)) if (p == element) return true;
    }
    return false;
}

/// The documents' styles are computed again (Blink:
/// MarkAllElementsForStyleRecalc).
fn forcedStatesChanged(session: *PageSession) void {
    const document = dom_domain.topDocument(session) orelse return;
    if (dom.style.hooks.engineOf(document)) |engine| engine.notifyDynamicStateChanged(document);
}

// ============================================================================
// Across a renderer's crash (GH #420; page_domains.Carried)
// ============================================================================

/// InspectorCSSAgent's state: enabled. Restored, the new document's sheets
/// are announced as CSS.enable announces them.
pub const Carry = struct { enabled: bool = false };

pub fn carryOut(session: *PageSession, carry: *Carry) void {
    carry.enabled = session.states.CSS.enabled;
}

pub fn carryIn(session: *PageSession, carry: *Carry) void {
    if (!carry.enabled) return;
    // Outside a command: an arena of its own for the announcements.
    var arena_state = std.heap.ArenaAllocator.init(session.allocator);
    defer arena_state.deinit();
    const saved = session.arena;
    session.arena = saved orelse arena_state.allocator();
    defer session.arena = saved;
    _ = enable(session, .{}) catch {};
}

/// Computed-style tracking at the rendering update: the tracked nodes that
/// changed, and a waiting take answered with them.
fn trackComputedStyles(session: *PageSession) !void {
    const st = &session.states.CSS;
    // trackComputedStyleUpdatesForNode: the node's style changed. Blink sees
    // it in the style recalc and posts computedStyleUpdated 50 ms later
    // (DidUpdateComputedStyle); Crane sees it here, at the rendering
    // update's style step, and posts the same notice (GH #564).
    if (st.track_node) |id| if (session.states.DOM.map) |map| if (map.nodeOf(id)) |element| {
        if (try styleHash(session.arena.?, element)) |hash| {
            if (st.track_node_version != 0 and hash != st.track_node_version) ComputedStyleNotice.post(session, element, id);
            st.track_node_version = hash;
        }
    };
    if (st.tracked.count() != 0) {
        try snapshotTracked(session, true);
        if (st.take_reply) |reply| if (st.updated_nodes.count() != 0) {
            st.take_reply = null;
            reply.ok(.{ .nodeIds = try session.arena.?.dupe(i64, st.updated_nodes.keys()) });
            st.updated_nodes.clearRetainingCapacity();
        };
    }
}

/// Blink's NotifyComputedStyleUpdatedForNode task: computedStyleUpdated for
/// the tracked node, 50 ms after the style update that saw it change, one
/// per node until it runs (InspectorCSSAgent::DidUpdateComputedStyle posts
/// it to the root frame's kInternalInspector task runner with
/// PostDelayedTask(base::Milliseconds(50)) unless
/// notify_computed_style_updated_node_ids_ already holds the node; the task
/// sends the event only if the node is still the tracked one;
/// third_party/blink/renderer/core/inspector/inspector_css_agent.cc,
/// Chromium e6e90a6468bf). GH #564.
///
/// Where it is queued is what keeps Chrome's order. A tracked element's
/// style changes by a mutation, and an inline style change queues the DOM
/// agent's revalidation task AT the mutation, on the DOM manipulation task
/// source (dom.zig `scheduleRevalidation`; Blink's InspectorRevalidateDOMTask,
/// whose StyleAttributeInvalidated sends that change's second
/// styleSheetChanged). The rendering update that sees the change always
/// comes after the mutation, so when the 50 ms timer fires its task is
/// queued on the SAME source and loop BEHIND the revalidation task, and a
/// source's tasks run in the order they were queued (HTML's event loop: a
/// task source is associated with one task queue, and the processing model
/// takes "the first runnable task" in it; neither task names a document, so
/// both are always runnable). The order rests neither on the 50 ms
/// (a starved loop or a moved clock can pass them at once) nor on which
/// source the loop takes next. Chrome's own order rests on its 0 ms timer
/// running before the 50 ms one; Crane departs from Blink only in the
/// source, which no client sees. The other choice - the CSS agent running
/// the DOM agent's pending revalidation before sending - would move
/// DOM.inlineStyleInvalidated out of its task. Sent from the rendering task
/// itself, as before #564, the event overtook the revalidation task whenever
/// the frame ran first: starved 100 ms (event_loop.zig `renderingRaised`) or
/// queued ahead of tasks a long task queued (`queueRenderingTask`).
const ComputedStyleNotice = struct {
    /// Detached (null) by `State.clear`: the notice then sends nothing.
    session: ?*PageSession,
    allocator: Allocator,
    node_id: i64,
    /// The tracked element's event loop, where its timer runs: alive
    /// whenever that timer fires (the loop owns its timers, and drops them
    /// with it).
    loop: runtime.EventLoop,

    const delay_ms = 50;

    /// The tracked node `id` (`element`) changed: post its notice, unless
    /// one is waiting for it already.
    fn post(session: *PageSession, element: *runtime.Instance, id: i64) void {
        const st = &session.states.CSS;
        if (st.notice) |waiting| {
            if (waiting.node_id == id) return;
            // A node no longer tracked: Blink's task for it would send
            // nothing unless the client tracked it again first.
            waiting.session = null;
            st.notice = null;
        }
        // No loop or timers to post on (a realm a test made bare), or no
        // memory: sent at once, as it was before #564.
        const loop = element.ctx.getOptionalEventLoop() orelse return session.emit(C.computedStyleUpdated, .{ .nodeId = id });
        const timer = element.ctx.getOptionalTimer() orelse return session.emit(C.computedStyleUpdated, .{ .nodeId = id });
        const notice = session.allocator.create(ComputedStyleNotice) catch return session.emit(C.computedStyleUpdated, .{ .nodeId = id });
        notice.* = .{ .session = session, .allocator = session.allocator, .node_id = id, .loop = loop };
        if (timer.setTimeoutOwned(delay_ms, fire, notice, drop) == 0) {
            session.allocator.destroy(notice);
            return session.emit(C.computedStyleUpdated, .{ .nodeId = id });
        }
        st.notice = notice;
    }

    /// The 50 ms passed: the task joins the DOM manipulation task source's
    /// queue, behind the revalidation task the change queued.
    fn fire(context: ?*anyopaque) void {
        const self: *ComputedStyleNotice = @ptrCast(@alignCast(context.?));
        if (self.session == null) return self.allocator.destroy(self);
        self.loop.queueTask(.{ .callback = run, .context = self, .drop = drop, .source = .dom_manipulation });
    }

    /// NotifyComputedStyleUpdatedForNode.
    fn run(context: ?*anyopaque) void {
        const self: *ComputedStyleNotice = @ptrCast(@alignCast(context.?));
        defer self.allocator.destroy(self);
        const session = self.session orelse return;
        const st = &session.states.CSS;
        st.notice = null;
        const tracked = st.track_node orelse return;
        if (tracked != self.node_id) return;
        session.emit(C.computedStyleUpdated, .{ .nodeId = self.node_id });
    }

    /// The timer or the task will never run (its loop ended).
    fn drop(context: ?*anyopaque) void {
        const self: *ComputedStyleNotice = @ptrCast(@alignCast(context.?));
        if (self.session) |session| session.states.CSS.notice = null;
        self.allocator.destroy(self);
    }
};
