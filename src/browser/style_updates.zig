//! The style update trace a host can turn on for a Browser (GitHub #427):
//! each full-document or marked-subtree style update of its documents, and
//! each move of a style generation, as one std.log.scoped(.style_updates)
//! line (dom.style.engine.update_counts). A host turns it on (the retired
//! browser console did, for CRANE_STYLE_UPDATE_TRACE=1); the counts
//! themselves are kept in every build whether it is on or not.

const dom = @import("dom");
const Browser = @import("Browser.zig").Browser;

/// Trace the style updates of `browser`'s documents whose gate opens from
/// now on (turn it on before the first page loads).
pub fn enableTrace(browser: *Browser) error{OutOfMemory}!void {
    try dom.style.engine.update_counts.enable(browser.scope);
}
