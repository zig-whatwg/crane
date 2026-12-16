//! DevTools style sheet ids: CDP's CSS.StyleSheetId for a style sheet,
//! stable while the sheet lives and never reused - Blink's
//! IdentifiersFactory::IdForCSSStyleSheet, "style-sheet-<process>-<n>" over
//! a WeakIdentifierMap<CSSStyleSheet> (third_party/blink/renderer/core/
//! inspector/identifiers_factory.cc at Chrome 157.0.8103.78). The DOM
//! domain names adopted sheets by them (DOM.Node.adoptedStyleSheets,
//! DOM.adoptedStyleSheetsModified) and the CSS domain every sheet (lanes
//! cdpd1, cdp2a): one number per sheet, kept on the sheet itself
//! (`SheetRecord.inspector_id`), so a sheet freed takes its number with it
//! and no other sheet can be given it.
//!
//! The counter is the Browser's (a supplement of its scope); the "process"
//! part is the Browser's devtools token, as Network's request ids
//! (fetch_observer.requestIdText). An inline style's id (Blink's
//! IdentifiersFactory::CreateIdentifier, "<process>.<n>", from 0) comes
//! from a counter of its own here.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const dom = @import("dom");
const SheetRecord = dom.style.SheetRecord;

pub const StyleSheetIds = struct {
    allocator: Allocator,
    /// WeakIdentifierMap's first identifier is 1.
    next_id: u64 = 1,
    /// CreateIdentifier's first is 0.
    next_inline: u64 = 0,

    pub fn init(allocator: Allocator) StyleSheetIds {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *StyleSheetIds) void {
        _ = self;
    }

    /// `record`'s number, given on first ask.
    pub fn numberOfRecord(self: *StyleSheetIds, record: *SheetRecord) u64 {
        if (record.inspector_id == 0) {
            record.inspector_id = self.next_id;
            self.next_id += 1;
        }
        return record.inspector_id;
    }

    /// The number of the sheet a CSSStyleSheet object stands for.
    pub fn numberOf(self: *StyleSheetIds, sheet: *runtime.Instance) Allocator.Error!u64 {
        const record = dom.style.hooks.sheetRecordOf(sheet) orelse return 0;
        return self.numberOfRecord(record);
    }

    /// `record`'s id text ("style-sheet-<process>-<n>"), into `arena`.
    pub fn idOfRecord(self: *StyleSheetIds, arena: Allocator, browser_token: u64, record: *SheetRecord) Allocator.Error![]const u8 {
        return std.fmt.allocPrint(arena, "style-sheet-{d}-{d}", .{ browser_token % 100000, self.numberOfRecord(record) });
    }

    /// A CSSStyleSheet object's id text, into `arena`.
    pub fn idOf(self: *StyleSheetIds, arena: Allocator, browser_token: u64, sheet: *runtime.Instance) Allocator.Error![]const u8 {
        return std.fmt.allocPrint(arena, "style-sheet-{d}-{d}", .{ browser_token % 100000, try self.numberOf(sheet) });
    }

    /// A fresh inline style id ("<process>.<n>"), into `allocator`.
    pub fn newInlineId(self: *StyleSheetIds, allocator: Allocator, browser_token: u64) Allocator.Error![]u8 {
        const n = self.next_inline;
        self.next_inline += 1;
        return std.fmt.allocPrint(allocator, "{d}.{d}", .{ browser_token % 100000, n });
    }
};
