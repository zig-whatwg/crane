//! A form's algorithms that other code invokes (HTML § 4.10.22 -
//! § 4.10.23, § 4.10.3): "submit" a form from a submitter, "reset" a form,
//! "construct the entry list", and the past names map's removal rule. A
//! submit button's activation behaviour submits its form owner; a reset
//! button's resets it; FormData's constructor constructs a form's entry
//! list; a mutation anywhere in a tree can give an element of a form's past
//! names map another form owner (html.form_past_names). None of them is an
//! IDL member (requestSubmit() and reset() add steps of their own), and the
//! state they run on - the form's constructing-entry-list and
//! firing-submission-events flags, its past names map - is the form's.
//! HTMLFormElement installs them here when a form is made, which is before
//! anyone can hold one. A form's planned navigation is kept on the navigable
//! it is aimed at, and its steps are this module's own (below).
//!
//! Spec: https://html.spec.whatwg.org/multipage/form-control-infrastructure.html#concept-form-submit
//!
//! lint-impls: hook for HTMLFormElement

const std = @import("std");
const process_start = @import("process_start.zig");
const Hook = @import("hook.zig").Hook;
const runtime = @import("runtime");
const invariant = @import("invariant");
const interfaces = @import("interfaces");
const browser_state = @import("browser_state.zig");
const navigables = @import("navigables.zig");
const BrowsingContext = @import("html_core").BrowsingContext;

/// HTML "user navigation involvement" of a submission.
pub const UserInvolvement = enum { none, activation, browser_ui };

/// A change that may have given an element another form owner (HTML
/// "reset the form owner" triggers, § 4.10.18.3), as html.form_past_names
/// reports it to a form whose past names map has entries.
pub const OwnerChange = union(enum) {
    /// `node` was inserted, removed or moved; the tree is in its new shape.
    subtree: *runtime.Instance,
    /// `element`'s `form` attribute was set, changed or removed.
    form_attribute: *runtime.Instance,
    /// An `id` attribute changed: the first element with an ID a form
    /// attribute names may be another.
    id_attribute,
    /// The parser recorded `element`'s form association.
    association: *runtime.Instance,
};

/// What the HTMLFormElement impl supplies.
pub const Implementation = struct {
    /// Submit `form` from `submitter` (a submit button, or `form` itself),
    /// with "submitted from submit() method" false.
    submit: *const fn (form: *runtime.Instance, submitter: *runtime.Instance, user_involvement: UserInvolvement) anyerror!void,
    /// Reset `form`.
    reset: *const fn (form: *runtime.Instance) anyerror!void,
    /// Construct the entry list of `form` with `submitter`, and append a
    /// clone of it to `form_data` - FormData(form, submitter)'s steps 1.1-1.4:
    /// TypeError for a submitter that is not a submit button, NotFoundError
    /// for one whose form owner is not `form`, InvalidStateError while `form`
    /// is already constructing its entry list.
    construct_entry_list: *const fn (form: *runtime.Instance, submitter: ?*runtime.Instance, form_data: *runtime.Instance) anyerror!void,
    /// HTML "the form element": "If an element listed in a form element's
    /// past names map changes form owner, then its entries must be removed
    /// from that map." Remove each entry of `form` whose element `change`
    /// gave another owner; answer whether `form` still has entries.
    past_names_owner_change: *const fn (form: *runtime.Instance, change: OwnerChange) bool,
};

/// Process-wide, written once at start-up (process_start.zig).
var implementation: Hook(?Implementation) = .init(null);

/// Called by HTMLFormElement's installHooks, once, at process start (process_start.zig).
pub fn install(impl: Implementation) void {
    implementation.install(impl);
}

// ============================================================================
// Planned navigations, by the navigable they are aimed at
// ============================================================================
//
// A form's planned navigation ("plan to navigate", HTML 4.10.22.3) is kept
// on the navigable "submit" step 22 chose for it - its html_core
// BrowsingContext's `planned_form_navigation` token - not on the form: the
// task that navigates is queued on that navigable's window and may run after
// the form, its document and its realm are gone (lane form1, GH #207;
// [ruling gate1-2]). One per navigable, whatever form planned it: Blink's
// target frame keeps one form_submit_navigation_task_ (frame.cc
// Frame::ScheduleFormSubmission), Gecko's target docshell one
// mPlannedFormNavigation (nsDocShell::OnFormSubmit).

/// The live navigable whose html_core BrowsingContext id is `navigable`, on
/// the Browser of `realm`.
fn navigableById(realm: runtime.Context, navigable: u64) ?*BrowsingContext {
    if (navigable == 0) return null;
    const list = browser_state.navigablesOf(realm) orelse return null;
    return list.byId(navigable);
}

/// A form planned the navigation `token` aimed at the navigable `navigable`
/// of `realm`'s Browser: it replaces any plan aimed there before, whose
/// task then finds its token gone and does nothing ("plan to navigate" step
/// 3 as the browsers key it: HTMLFormElement states the evidence). False
/// when that navigable is gone.
pub fn planNavigationTo(realm: runtime.Context, navigable: u64, token: u64) bool {
    invariant.assert(token != 0, @src());
    const target = navigableById(realm, navigable) orelse return false;
    target.planned_form_navigation = token;
    return true;
}

/// The planned navigation `token`'s task runs: whether it is still the plan
/// aimed at `navigable` - nothing replaced or cancelled it - and, if so, it
/// is no longer planned ("plan to navigate" step 4.1).
pub fn takePlannedNavigation(realm: runtime.Context, navigable: u64, token: u64) bool {
    const target = navigableById(realm, navigable) orelse return false;
    if (target.planned_form_navigation != token) return false;
    target.planned_form_navigation = 0;
    return true;
}

/// Cancel the planned navigation `token` aimed at `navigable`, if it is
/// still planned: a form's own cancellation of its last plan (Blink's
/// cancel_last_submission_, WebKit's m_plannedFormSubmission->cancel()).
/// A later plan aimed there is not this one, and stays.
pub fn cancelPlannedNavigation(realm: runtime.Context, navigable: u64, token: u64) void {
    _ = takePlannedNavigation(realm, navigable, token);
}

/// A navigation has started in `navigable`: the plan aimed at it, if any,
/// is cancelled, whatever form planned it. Not HTML's "plan to navigate",
/// which only the form's own next plan cancels: golden rule 2, all three
/// browsers - navigating-across-documents/006.html and 008.html pass in
/// Chrome 157, Firefox 159 and Safari 27.2 (wpt.fyi 94f58d592d). Blink's
/// FrameLoader::WillStartNavigation -> CancelProvisionalLoaderForNewNavigation
/// calls Frame::CancelFormSubmission on the target frame; WebKit's
/// NavigationScheduler of the target frame cancels its scheduled
/// submission when a new load starts.
pub fn cancelPlannedNavigationsTo(navigable: *BrowsingContext) void {
    navigable.planned_form_navigation = 0;
}

/// Whether a form's planned navigation aimed at `navigable` waits for its
/// task. "The end" asks it before it completes a load at the end of the
/// parse (Document's completeLoadUnlessDelayed, dom.navigables
/// navigationPlanned): WebKit's Document::implicitClose waits while the
/// frame's NavigationScheduler has a location change pending - a scheduled
/// form submission is one.
pub fn hasPlannedNavigationTo(navigable: *const BrowsingContext) bool {
    return navigable.planned_form_navigation != 0;
}

/// HTML "stop loading" the navigable whose active document is `document`
/// (window.stop(), document.open()): the plans aimed at that navigable and
/// at each of its descendant navigables are cancelled, whatever form
/// planned them - a plan aimed elsewhere (a popup, a sibling, an ancestor)
/// stays. Not in the spec yet (whatwg/html#12609); golden rule 2, Chrome
/// and Firefox ([ruling form1-2]):
/// - Blink: FrameLoader::StopAllLoaders stops every child frame's loaders,
///   then calls frame_->CancelFormSubmission(), the submission scheduled on
///   that frame as its target (chromium 05265ff1edd, core/loader/
///   frame_loader.cc; core/frame/frame.cc Frame::ScheduleFormSubmission).
/// - Gecko: nsDocShell::StopInternal calls CancelPlannedFormNavigation() -
///   the plan OnFormSubmit recorded on the target docshell - then Stop()s
///   each child docshell (firefox a06cb28d1f4, docshell/base/nsDocShell.cpp,
///   citing whatwg/html#12609).
/// - WebKit's stopAllLoaders cancels no NavigationScheduler (WebKit
///   58184c8b6a3, loader/FrameLoader.cpp): the minority.
/// Crane cancelled the plans of `document`'s forms, wherever they were
/// aimed, which none of the three does for a popup.
/// (navigating-across-documents/form-submit-and-window-stop.html: a
/// page's own plan, cancelled by its window.stop().)
pub fn cancelPlannedNavigations(document: *runtime.Instance) void {
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return;
    if (browser_state.browsingContextOf(window)) |own| cancelPlannedNavigationsTo(own);
    const allocator = runtime.allocatorOf(document);
    var documents = navigables.inclusiveDescendantDocuments(document, allocator);
    defer documents.deinit(allocator);
    for (documents.items) |entry| {
        const descendant = entry.browsing_context orelse continue;
        cancelPlannedNavigationsTo(descendant);
    }
}

/// Submit `form` from `submitter`.
pub fn submit(form: *runtime.Instance, submitter: *runtime.Instance, user_involvement: UserInvolvement) !void {
    const impl = implementation.get() orelse return error.NotSupported;
    try impl.submit(form, submitter, user_involvement);
}

/// Reset `form`.
pub fn reset(form: *runtime.Instance) !void {
    const impl = implementation.get() orelse return error.NotSupported;
    try impl.reset(form);
}

/// Remove `form`'s past names whose element `change` gave another form
/// owner; whether `form` still has some. None without an implementation.
pub fn pastNamesOwnerChange(form: *runtime.Instance, change: OwnerChange) bool {
    const impl = implementation.get() orelse return false;
    return impl.past_names_owner_change(form, change);
}

/// Construct `form`'s entry list with `submitter` into `form_data`.
pub fn constructEntryList(form: *runtime.Instance, submitter: ?*runtime.Instance, form_data: *runtime.Instance) !void {
    const impl = implementation.get() orelse return error.NotSupported;
    try impl.construct_entry_list(form, submitter, form_data);
}

test "without an installed implementation every algorithm reports NotSupported" {
    const override = implementation.overrideForTest(null);
    defer override.restore();
    // Never dereferenced: with no implementation the calls do not reach it.
    var object: runtime.Instance = undefined;
    try std.testing.expectError(error.NotSupported, submit(&object, &object, .none));
    try std.testing.expectError(error.NotSupported, reset(&object));
    try std.testing.expectError(error.NotSupported, constructEntryList(&object, null, &object));
    // The default: no form keeps past names.
    try std.testing.expect(!pastNamesOwnerChange(&object, .id_attribute));
}
