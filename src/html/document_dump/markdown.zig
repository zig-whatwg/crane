//! Markdown built directly from the live DOM (GitHub #465): a walk of the
//! flat tree that writes CommonMark (plus GFM's tables, task items and
//! strikethrough) into one output, with no HTML serialized and no second
//! parse. The HTML engine's dump operation (root.zig) calls it; nothing
//! outside the HTML engine reaches it.
//!
//! - THE FLAT TREE (CSS Scoping 1 section 2.2): a shadow host's children are
//!   its shadow root's - open or closed, as a reader sees both ([ruling
//!   md1-1] Q5) - and a slot's are its assigned nodes, or its own children
//!   when none are assigned; a host's unassigned light children are not in
//!   it.
//! - VISIBILITY comes from computed style, not attributes guessed at: an
//!   element is skipped when its computed `display` is `none`, its
//!   `visibility` is `hidden` or `collapse` (#465 skips the subtree, where
//!   CSS would still show a `visible` descendant), its contents when
//!   `content-visibility` skips them; and, by attribute, `inert`, `hidden`
//!   and `aria-hidden="true"`. Computed `white-space-collapse` decides
//!   whether text collapses or is kept (markdown_writer.WhiteSpace).
//! - URLS are the elements' own resolved URLs (the `href` getter, the image's
//!   `currentSrc`), absolute, with tracking parameters stripped.
//! - ITERATIVE: an explicit stack of frames, not recursion, so a deep tree
//!   cannot overflow the native stack (lane crash1 b2's 100,000-deep tree).
//!   Formatting that wraps its content (emphasis, links, list items, quotes)
//!   nests at most `max_nesting` deep; past it an element's text still comes
//!   out, unwrapped.
//!
//! The element mapping and what is left out are #465's tables; where the
//! issue leaves a choice, the choice and its reason are at the code that
//! makes it.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const NodeBase = dom.NodeBase;
const css = dom.style.css;
const Keyword = css.style_values.Keyword;
const Display = css.style_values.Display;
const writer = @import("markdown_writer.zig");
const Sink = writer.Sink;
const WhiteSpace = writer.WhiteSpace;

/// The `--html-markdown-*` options (#465), as the CLI and MCP pass them.
pub const Options = struct {
    mode: Mode = .raw,
    links: Links = .@"inline",
    images: Images = .keep,
    /// A YAML header: title, url, canonical, lang, description.
    front_matter: bool = false,
};

/// `raw` keeps all visible content; `fit` also removes page chrome
/// (MCP: `full` and `content`, [ruling md1-1] Q3).
pub const Mode = enum { raw, fit };
pub const Links = enum { @"inline", references, none };
pub const Images = enum { keep, alt, none };

pub const Output = struct {
    /// OWNED by the allocator `write` took.
    text: []u8,
    /// Fit mode would have removed most of the page's text, so the page came
    /// out raw (#465: "falls back to raw for that page and says so").
    fell_back_to_raw: bool = false,
};

/// Markup nested deeper than this is written as plain text.
pub const max_nesting = 64;

/// Fit mode falls back to raw when what it removed is more than this many
/// times what it kept: "most of the page's text" read as three quarters, so
/// a docs page whose sidebar outweighs its article (MDN's) keeps fit mode.
const fit_fallback_ratio = 3;

/// The Markdown of `root` - a document, or an element of one - in
/// `document`. OWNED by `allocator`.
pub fn write(allocator: Allocator, document: *runtime.Instance, root: *runtime.Instance, options: Options) anyerror!Output {
    _ = .{ document, root, options };
    // TODO(md1): the walk (red: tests/html/md1_markdown_test.zig).
    return .{ .text = try allocator.dupe(u8, "") };
}
