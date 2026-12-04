//! HTML 8.1.7.2 "queue an element task on `source`, with `element` and
//! steps" - as Chrome and Safari key it: a global task given the relevant
//! global of the element's NODE DOCUMENT, where the HTML text says the
//! element's own relevant global ([ruling queuetask1-3], golden rule 2: no
//! newer spec, the browsers differ from the spec text, the majority
//! decides).
//!
//! The two differ only for an element whose node document is not of its own
//! realm - one created in a document and adopted into another (a frame's).
//! Adoption changes the node document, never the element's realm (Crane's
//! Instance.ctx, as the relevant realm of a platform object). A document with
//! no browsing context (createHTMLDocument, DOMParser) is of its creator's
//! realm, so its elements' tasks name its creator's Window in both readings.
//!
//! Evidence - a probe of the same steps in each browser (Chrome 157 and 158,
//! Firefox 161, Safari 27.0; 2026-12-03, lane queuetask1), C/F/S, 1 = the
//! event or callback ran:
//!
//!   element of a createHTMLDocument document  | toBlob 1/1/1, details toggle
//!     1/1/1, dialog toggle 1/1/0, dialog close 0/1/1, select 0/1/1,
//!     textarea selectionchange 1/1/1 - the majority runs them;
//!   element made here, appended into a frame's | details toggle 0/1/0,
//!     document, the frame then removed         | dialog toggle 0/1/0,
//!                                               | select 0/1/0 - Chrome and
//!     Safari drop them; toBlob 1/1/1 (canvas.toBlob keeps the canvas's own
//!     relevant global: HTMLCanvasElement states it).
//!
//! Blink posts an element's task to its document's task runner:
//! html_details_element.cc HTMLDetailsElement::ParseAttribute posts the
//! toggle event to GetDocument().GetTaskRunner(TaskType::kDOMManipulation)
//! (an LGPL file: read, nothing copied); for a document with no frame the
//! probe shows Chrome running them, as its creator's window. WebKit queues on the
//! element's document's event loop: dom/ToggleEventTask.cpp
//! ToggleEventTask::queue calls Node::queueTaskKeepingNodeAlive(*element,
//! TaskSource::DOMManipulation, ...). Firefox runs the adopted element's
//! tasks, as the HTML text reads.
//!
//! The global names the task as runtime.global_tasks.queueGlobalTask's does:
//! a Window's task waits while its page is cached, is dropped with a removed
//! frame, and is attributed by Long Animation Frames.
//!
//! Spec: https://html.spec.whatwg.org/multipage/webappapis.html#queue-an-element-task

const runtime = @import("runtime");
const instance_bridge = @import("instance_bridge.zig");

pub const Source = runtime.global_tasks.Source;
pub const Callback = runtime.global_tasks.Callback;
pub const Drop = runtime.global_tasks.Drop;
pub const Error = runtime.global_tasks.Error;

/// The realm of `element`'s node document - whose global names its element
/// tasks. The element's own realm when it has no node document (a node not
/// given one yet, or one whose document is gone), or is no node.
pub fn nodeDocumentRealm(element: *runtime.Instance) runtime.Context {
    const base = instance_bridge.getNodeBase(element) orelse return element.ctx;
    const document_base = base.getNodeDocument() orelse return element.ctx;
    const document: *runtime.Instance = @ptrCast(@alignCast(instance_bridge.getInstance(document_base) orelse return element.ctx));
    return document.ctx;
}

/// "Queue an element task on `source`, with `element` and steps", given the
/// relevant global of `element`'s node document (the module comment). On
/// success the loop owns `context`: it runs `callback` or `drop`.
pub fn queueElementTask(element: *runtime.Instance, source: Source, callback: Callback, context: ?*anyopaque, drop: Drop) Error!void {
    return runtime.global_tasks.queueRealmGlobalTask(nodeDocumentRealm(element), source, callback, context, drop);
}
