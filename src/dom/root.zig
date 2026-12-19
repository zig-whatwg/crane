//! WHATWG DOM Standard Implementation
//!
//! Spec: https://dom.spec.whatwg.org/

const std = @import("std");

// Dependencies
pub const infra = @import("infra");
pub const webidl = @import("webidl");

// WebIDL interface definitions (from src/interfaces/)
// These use the runtime system for VTable dispatch and memory management
const interfaces = @import("interfaces");

pub const AbortSignal = interfaces.AbortSignal;
pub const AbortController = interfaces.AbortController;
pub const EventTarget = interfaces.EventTarget;
pub const Event = interfaces.Event;
pub const Node = interfaces.Node;
pub const NodeList = interfaces.NodeList;
pub const NamedNodeMap = interfaces.NamedNodeMap;
pub const Element = interfaces.Element;
pub const CharacterData = interfaces.CharacterData;
pub const Text = interfaces.Text;
pub const Comment = interfaces.Comment;
pub const ProcessingInstruction = interfaces.ProcessingInstruction;
pub const CDATASection = interfaces.CDATASection;
pub const DocumentType = interfaces.DocumentType;
pub const DocumentFragment = interfaces.DocumentFragment;
pub const ShadowRoot = interfaces.ShadowRoot;
pub const HTMLSlotElement = interfaces.HTMLSlotElement;
pub const DOMTokenList = interfaces.DOMTokenList;
pub const Attr = interfaces.Attr;
pub const DOMImplementation = interfaces.DOMImplementation;
pub const Document = interfaces.Document;
pub const HTMLCollection = interfaces.HTMLCollection;
pub const AbstractRange = interfaces.AbstractRange;
pub const StaticRange = interfaces.StaticRange;
pub const Range = interfaces.Range;
pub const NodeFilter = interfaces.NodeFilter;
pub const NodeIterator = interfaces.NodeIterator;
pub const TreeWalker = interfaces.TreeWalker;
pub const MutationRecord = interfaces.MutationRecord;
pub const MutationObserver = interfaces.MutationObserver;

// XPath interfaces
pub const XPathResult = interfaces.XPathResult;
pub const XPathExpression = interfaces.XPathExpression;
pub const XPathEvaluator = interfaces.XPathEvaluator;

// DOM implementation algorithms
pub const tree = @import("tree.zig");
pub const retarget = @import("retarget.zig");
pub const html_pseudo_classes = @import("html_pseudo_classes.zig");
pub const tree_helpers = @import("tree_helpers.zig");
pub const mutation = @import("mutation.zig");
pub const abort_algorithms = @import("abort_algorithms.zig");
pub const crypto_keys = @import("crypto_keys.zig");
pub const dom_exceptions = @import("dom_exceptions.zig");
pub const fire_event = @import("fire_event.zig");
pub const message_ports = @import("message_ports.zig");
/// Message channels whose two ends may live on two threads: the port
/// message queues and entanglement MessagePort and a worker's implicit
/// ports share.
pub const port_channels = @import("port_channels.zig");
/// HTML 2.7's transfer steps and transfer-receiving steps of every
/// transferable platform object, as the one step every carrier of a
/// transfer list runs.
pub const transferables = @import("transferables.zig");
pub const cloning_steps = @import("cloning_steps.zig");
pub const selection = @import("selection.zig");
pub const range_boundaries = @import("range_boundaries.zig");
/// A list the mutation algorithms walk while its entries may leave it: a
/// document's live ranges and NodeIterators.
pub const live_range_list = @import("live_range_list.zig");
pub const node_document = @import("node_document.zig");
pub const template_contents = @import("template_contents.zig");
pub const navigable_container = @import("navigable_container.zig");
pub const document_lifecycle = @import("document_lifecycle.zig");
pub const document_fetches = @import("document_fetches.zig");
/// Fire-and-forget fetches (sendBeacon, Reporting uploads, hyperlink
/// auditing): self-freeing, accepted or rejected synchronously.
pub const keepalive_fetch = @import("keepalive_fetch.zig");
/// fetchLater()'s deferred fetch records: queued in their fetch group,
/// sent when it is terminated, cached, or their activateAfter comes.
pub const deferred_fetches = @import("deferred_fetches.zig");
/// HTML's origin as the object documents share, reference counted.
pub const origin_record = @import("origin_record.zig");
pub const document_origin = @import("document_origin.zig");
pub const document_language = @import("document_language.zig");
pub const window_documents = @import("window_documents.zig");
pub const child_navigables = @import("child_navigables.zig");
pub const cross_origin = @import("cross_origin.zig");
pub const window_globals = @import("window_globals.zig");
pub const content_navigables = @import("content_navigables.zig");
pub const style_sheet_owners = @import("style_sheet_owners.zig");
pub const attribute_change_steps = @import("attribute_change_steps.zig");
pub const adopting_steps = @import("adopting_steps.zig");
pub const document_rendering = @import("document_rendering.zig");
pub const document_resources = @import("document_resources.zig");
pub const update_the_rendering = @import("update_the_rendering.zig");
/// CSSOM View §13.2: pending scroll events and update-the-rendering step 9.
pub const scroll_events = @import("scroll_events.zig");
pub const scroll_promises = @import("scroll_promises.zig");
/// HTML 8.1.7.3 steps 20–21: Long Animation Frames rendering time and Paint Timing.
pub const frame_timing = @import("frame_timing.zig");
pub const script_timing = @import("script_timing.zig");
/// Web Animations: the timing model, its objects' models, and update animations and send events (lane rendering2).
pub const animations = @import("animations/root.zig");
/// SVG animation elements' timing model (SVG Animations 2, SMIL Animation; lane dnd1).
pub const smil = @import("smil/root.zig");
pub const finish_parsing_children = @import("finish_parsing_children.zig");
pub const script_elements = @import("script_elements.zig");
pub const activation = @import("activation.zig");
/// An element's own step for an event before its listeners (Blink's HandleLocalEvents).
pub const local_event_steps = @import("local_event_steps.zig");
pub const form_controls = @import("form_controls.zig");
pub const saved_form_state = @import("saved_form_state.zig");
pub const selected_content = @import("selected_content.zig");
pub const top_layer = @import("top_layer.zig");
/// The CDP DOM agents' probes: one process-wide gate, then the node's
/// Browser's sink (lane cdpd1; Blink's core probes).
pub const inspector_probes = @import("inspector_probes.zig");
/// HTML 2.5.7: a Document's lazy load intersection observer.
pub const lazy_load_observer = @import("lazy_load_observer.zig");
/// SVG 2 5.5.1: the use-element shadow tree.
pub const svg_use_shadow = @import("svg_use_shadow.zig");
pub const dialog = @import("dialog.zig");
pub const form_submission = @import("form_submission.zig");
pub const form_past_names = @import("form_past_names.zig");
pub const node_lists = @import("node_lists.zig");
/// Node holds: native references that keep nodes alive without a wrapper
/// per node, and the removing steps that rescue a held tree's root.
pub const node_holds = @import("node_holds.zig");
pub const teardown_sweeps = @import("teardown_sweeps.zig");
/// A node type's own state block with both of its exits: its deinit's, and
/// its type's sweep for an orphan no deinit reaches.
pub const orphan_states = @import("orphan_states.zig");
pub const unloading_cleanup = @import("unloading_cleanup.zig");
pub const editor_states = @import("editor_states.zig");
pub const idle_periods = @import("idle_periods.zig");
pub const document_activity = @import("document_activity.zig");
/// HTML "queue an element task", given the relevant global of the element's
/// node document (Chrome and Safari; [ruling queuetask1-3]).
pub const element_tasks = @import("element_tasks.zig");
pub const document_autofocus = @import("document_autofocus.zig");
/// A Document's back/forward cache state: "make document unsalvageable", its
/// bfcache blocking details, and building not restored reasons.
pub const bfcache = @import("bfcache.zig");
pub const process_start = @import("process_start.zig");
/// A hook slot: installed while the process starts, frozen after (hook.zig).
pub const hook = @import("hook.zig");
pub const Hook = hook.Hook;
pub const event_construction = @import("event_construction.zig");
pub const navigables = @import("navigables.zig");
pub const navigation_api = @import("navigation_api.zig");
pub const navigation_objects = @import("navigation_objects.zig");
pub const top_level_traversables = @import("top_level_traversables.zig");
pub const intersection_targets = @import("intersection_targets.zig");
pub const intersection_margin = @import("intersection_margin.zig");
pub const resize_observations = @import("resize_observations.zig");
pub const navigation_history_entries = @import("navigation_history_entries.zig");
pub const history_traversal = @import("history_traversal.zig");
pub const auxiliary_navigables = @import("auxiliary_navigables.zig");
pub const global_settings = @import("global_settings.zig");
pub const extract_origin = @import("extract_origin.zig");
/// A hyperlink's url keeps its blob URL entry's origin (HTML "set the url").
pub const hyperlink_url_origin = @import("hyperlink_url_origin.zig");
pub const client_message_queues = @import("client_message_queues.zig");
pub const service_worker_clients = @import("service_worker_clients.zig");
/// Origin-Agent-Cluster and each browsing context group's historical agent
/// cluster key map: whether a window's agent cluster is origin-keyed.
pub const agent_cluster_keys = @import("agent_cluster_keys.zig");
/// The Browser's web state a realm reaches through its scope.
pub const browser_state = @import("browser_state.zig");
/// A blob URL's storage partition outside the store: a frame's blob:
/// navigation's key, and the blob-URL noopener rule.
pub const blob_partition = @import("blob_partition.zig");
/// The fetches of a realm's agent, which its event loop pumps.
pub const agent_fetches = @import("agent_fetches.zig");
pub const agent_hosts = @import("agent_hosts.zig");
/// A Browser's lists of its live intersection observers, Navigation objects
/// and ProcessingInstructions, found from any object's address.
pub const browser_object_lists = @import("browser_object_lists.zig");
/// The CookieStores that hear their Browser's cookie jar, on any thread.
pub const cookie_change_listeners = @import("cookie_change_listeners.zig");
/// The storage event across the Browsers of a Profile (lane conc1 B3).
pub const storage_events = @import("storage_events.zig");
/// Where a Browser's localStorage writes reach its Profile's shared areas:
/// the end of each task and the points script stops mid-task (GH #413).
pub const storage_checkpoint = @import("storage_checkpoint.zig");
/// A Browser's developer console: where its realms' console output and
/// unhandled exceptions and rejections go when its host shows one.
pub const developer_console = @import("developer_console.zig");
/// The Performance Timeline: each global's entry buffers and registered
/// performance observers, kept by its Performance object.
pub const performance_timeline = @import("performance_timeline.zig");
// Event Timing's processing model: DOM dispatch's timing entries, eventCounts,
// interactionCount and the rendering step that dispatches them (lane bindfix2).
pub const event_timing = @import("event_timing.zig");
pub const policy_containers = @import("policy_containers.zig");
/// CSP 5.5 report a violation: the securitypolicyviolation event at the
/// global's side.
pub const csp_violations = @import("csp_violations.zig");
/// HTML 2.5.6 nonce hiding for the parser's html/body attribute merge.
pub const nonce_hiding = @import("nonce_hiding.zig");
pub const sri_reporting = @import("sri_reporting.zig");
pub const coep_reporting = @import("coep_reporting.zig");
pub const coop_reporting = @import("coop_reporting.zig");
pub const reporting = @import("reporting.zig");
/// Trusted Types enforcement: get trusted type compliant string, the
/// default policy, compliant attribute values.
pub const trusted_types = @import("trusted_types.zig");
pub const fetch_objects = @import("fetch_objects.zig");
pub const blob_bytes = @import("blob_bytes.zig");
/// FileAPI "process blob parts" for the Blob and File constructors.
pub const blob_parts = @import("blob_parts.zig");
pub const union_values = @import("union_values.zig");
/// The Streams Standard's abstract operations over the stream interfaces'
/// platform objects: the shared steps their impls run (lane impls8 moved
/// them out of src/webidl/impls/, the impls boundary rule 3).
pub const streams_js = @import("streams_js.zig");
pub const streams_readable = @import("streams_readable.zig");
pub const streams_writable = @import("streams_writable.zig");
pub const streams_transform = @import("streams_transform.zig");
pub const streams_from = @import("streams_from.zig");
/// Transferable streams: their transfer steps and cross-realm transforms.
pub const streams_transfer = @import("streams_transfer.zig");
pub const text_stream = @import("text_stream.zig");
/// A CharacterData node's data, read in place by the tree's own algorithms.
pub const character_data = @import("character_data.zig");
pub const geometry_storage = @import("geometry_storage.zig");
pub const names = @import("names.zig");
pub const pi_attributes = @import("pi_attributes.zig");
/// HTML's document-relative URL parsing with its character encoding.
pub const encoding_parse = @import("encoding_parse.zig");
pub const element_attributes = @import("element_attributes.zig");
pub const reflected_with_fallback = @import("reflected_with_fallback.zig");
/// SVG 2 4.6.2: the keyword tables SVGAnimatedEnumeration reflects through.
pub const svg_enumerations = @import("svg_enumerations.zig");
/// SVG 2 4.3.4-4.3.5: reflecting typed attributes - descriptors, base and
/// animated values, reserializing.
pub const svg_reflection = @import("svg_reflection.zig");
/// SVG 2 4.2: typed attribute values parsed and serialized.
pub const svg_values = @import("svg_values.zig");
/// SVG 2 4.5.2: a length in user units, resolved without layout.
pub const svg_lengths = @import("svg_lengths.zig");
/// SVG 2 4.5.4: the native list behind the SVG list interfaces.
pub const svg_lists = @import("svg_lists.zig");
/// SVG Animations 2 2.17: the values <animate> and <animateTransform> give
/// typed SVG attributes, read by animVal.
pub const svg_animation_values = @import("svg_animation_values.zig");
/// An element's attribute list, ID, classes and qualified name, read in
/// place by the tree's own algorithms (WebKit's ElementData).
pub const element_data = @import("element_data.zig");
/// An element's qualified name as one shared record: static for known
/// names, else its Browser's interned one (lane nd2 N2; Blink's QualifiedName).
pub const element_name = @import("element_name.zig");
pub const attribute_names = @import("attribute_names.zig");
pub const attribute_values = @import("attribute_values.zig");
/// A Document's shared attribute blocks: the cache its parsers share
/// through, gone 10 s after its parse (lane nd2 batch 5; Blink's
/// Document::element_data_cache_).
pub const attribute_block_cache = @import("attribute_block_cache.zig");
/// A node's rare data - the fields few nodes use, in one sparse block made
/// on first use that MOVES when it grows (Blink's NodeRareData since
/// 2026-01; lanes perf3 D2, rare1) - the node's own fields (lane nm2: its
/// word is NodeBase's `rare`), Element's, and HTMLElement's, which are
/// reached through the hook Element installs.
pub const node_rare_data = @import("node_rare_data.zig");
/// HTML's algorithms for reflecting content attributes in IDL attributes.
pub const reflection = @import("reflection.zig");
/// The generated [SameObject] caches' edges: an owner keeps the child it
/// cached, whoever read it first (binding3 item 9h).
pub const same_object_cache = @import("same_object_cache.zig");
/// Keeping an object an owner hands out alive for as long as the owner, and
/// links that know when their target was freed (Pin, Traced, Link,
/// KeptChild). A shared helper, so not in src/webidl/impls/ (AGENTS.md, the
/// impls boundary rule 3).
pub const same_object = @import("same_object.zig");
pub const performance_monitor = @import("performance_monitor.zig");
pub const observer_registrations = @import("observer_registrations.zig");
/// The realm a callback's sequence or dictionary argument is made in (WebIDL
/// invoke steps 5 and 10: F's associated realm, and its world).
pub const callback_sequences = @import("callback_sequences.zig");
pub const attr_nodes = @import("attr_nodes.zig");
pub const traversal = @import("traversal.zig");
pub const live_collections = @import("live_collections.zig");
/// A tree scope's maps from IDs - and a document's, from its named
/// properties' names - to its elements (getElementById, named access).
pub const tree_ordered_map = @import("tree_ordered_map.zig");
pub const token_lists = @import("token_lists.zig");
pub const mutation_observer_algorithms = @import("mutation_observer_algorithms.zig");
pub const shadow_dom_algorithms = @import("shadow_dom_algorithms.zig");
pub const range_tracking = @import("range_tracking.zig");
pub const event_dispatch = @import("event_dispatch.zig");
/// DOM 2.9 dispatch steps 4-6.11: building an event's path across shadow
/// trees (retargeting, the shadow-tree booleans, activationTarget,
/// clearTargets).
pub const event_path = @import("event_path.zig");
/// querySelector / matches / closest over platform objects.
pub const selector_matching = @import("selector_matching.zig");
/// A document's class and attribute index for querySelector(All), valid at
/// one tree version (lane qperf1).
pub const query_index = @import("query_index.zig");
/// A document's image maps: an <img>'s map, an <area>'s image (GitHub #624).
pub const image_maps = @import("image_maps.zig");
/// The elements a Document's :hover and :active rest on.
pub const pointer_states = @import("pointer_states.zig");
pub const html_mock = @import("html_mock.zig");
pub const slot_helpers = @import("slot_helpers.zig");
pub const cookie_change_event = @import("cookie_change_event.zig");
/// Document's state type: the impl owns the state, src/dom reads it here.
pub const document_state = @import("document_state.zig");
/// What few Documents set, made on first use (lane perf2 batch 7).
pub const document_rare_data = @import("document_rare_data.zig");
pub const heading_offsets = @import("heading_offsets.zig");
/// DocumentOrShadowRoot's fullscreen, pointer lock and Picture-in-Picture
/// elements: the document's, retargeted against each scope (lane perf2 batch 8).
pub const designated_elements = @import("designated_elements.zig");
pub const document_internals = @import("document_internals.zig");
pub const document_last_modified = @import("document_last_modified.zig");
/// The CSSOM's model: what CSSStyleSheet, CSSRuleList and the CSSRule
/// objects wrap.
/// The style engine: cascade and computed style (src/dom/style/).
pub const style = @import("style/root.zig");
/// CSS Display's containing block chain, from computed style (lane io2).
pub const containing_block = @import("containing_block.zig");
pub const view_transitions = @import("view_transitions.zig");
/// A Document's script lists, currentScript and what the script processing
/// model asks of it - its ScriptRunner - and its module and import maps.
pub const document_scripts = @import("document_scripts.zig");
pub const document_modules = @import("document_modules.zig");
/// A Document's browsing context's window, as a frame's parser sets it.
pub const document_browsing_context = @import("document_browsing_context.zig");
pub const element_references = @import("element_references.zig");
pub const accessibility = @import("accessibility.zig");
/// The accessibility tree CDP's Accessibility domain reads, built on demand
/// (lane a11y1), and Chromium's role vocabulary.
pub const accessibility_tree = @import("accessibility_tree.zig");
pub const accessibility_roles = @import("accessibility_roles.zig");
/// What the parsers' tree construction sets on the nodes it makes where no
/// IDL member fits: an element's names, a doctype's identifiers.
pub const node_creation = @import("node_creation.zig");
/// Freeing a detached tree a bounded number of nodes at a time, leaves first
/// (the agent's deferred teardown queue, runtime.gc.DeferredTeardown).
pub const tree_teardown = @import("tree_teardown.zig");
pub const custom_elements = @import("custom_elements.zig");
/// HTML's user activation timestamps, the focused area of a document and a
/// document's visibility state: the hooks the user input algorithms reach
/// Window's and Document's state through (src/html/user_activation.zig,
/// focus.zig).
pub const user_activation_state = @import("user_activation_state.zig");
/// HTML 6.10.2: each Window's close watcher manager (src/html/close_watchers.zig).
pub const close_watcher_manager = @import("close_watcher_manager.zig");
pub const focused_area = @import("focused_area.zig");
pub const visibility_state = @import("visibility_state.zig");
pub const focus_matching = @import("focus_matching.zig");
/// A FileList's contents, set natively by its owners (an input's selected
/// files, a DataTransfer's files): the hook FileList installs.
pub const file_lists = @import("file_lists.zig");
pub const rect_lists = @import("rect_lists.zig");
pub const embedded_rendering = @import("embedded_rendering.zig");
/// A Touch's unadjusted target and its place in a TouchEvent's touch target
/// list (DOM 2.2, Touch Events "Retargeting"): the hook Touch installs.
pub const touch_points = @import("touch_points.zig");
/// Pointer Events 4: a top-level traversable's active pointers and their
/// pointer capture, which Element's capture methods and html.user_input
/// share.
pub const pointer_capture = @import("pointer_capture.zig");
/// HTML 6.11.2 the drag data store a DataTransfer owns, and the hooks its
/// item list and items are made through.
pub const drag_data_store = @import("drag_data_store.zig");

// Re-export CookieChangeEvent
pub const CookieChangeEvent = cookie_change_event.CookieChangeEvent;
pub const CookieChangeEventInit = cookie_change_event.CookieChangeEventInit;

// Base types for interface inheritance (NodeBase pattern)
pub const node_base = @import("node_base.zig");
/// Reference counting for nodes: `Ref`, `GCReachableRef`, `WeakRef` and the
/// agent's ledger (lane rc12, docs/refcount-design.md). Unused by
/// production code until step 3.
pub const refcount = @import("refcount.zig");
/// The walk the engine's collector runs to keep node wrappers (the wrapper
/// redesign's P5): runtime.lifetime's traceTree hook.
pub const wrapper_tracing = @import("wrapper_tracing.zig");
/// Refcount step 6, the zombie audit (CRANE_REFCOUNT_AUDIT; lane refcount7).
pub const refcount_audit = @import("refcount_audit.zig");
pub const refcount_teardown = @import("refcount_teardown.zig");
/// Which trees die with the node wrappers a full collection found dead
/// (lane dm2, batch B: runtime.lifetime's `dyingWith`).
pub const dying_trees = @import("dying_trees.zig");
pub const NodeBase = node_base.NodeBase;

// Instance bridge for runtime.Instance <-> NodeBase conversion
pub const instance_bridge = @import("instance_bridge.zig");
/// One element type's inline state in its Browser's side table, keyed by
/// address, with its tombstones kept in check (HTMLOptionElement's and
/// HTMLTextAreaElement's StateMaps).
pub const InstanceStateMap = @import("instance_state_map.zig").InstanceStateMap;

// Opaque handle types for breaking circular imports
pub const handles = @import("handles.zig");

// XPath 1.0: the grammar's types. Parsing and evaluation over platform nodes
// are the XPathExpression interface's impl (its own parser and evaluator).
// The old evaluator here, over NodeBase and the WithBase types, had no
// caller and went with those types (lane wb1); the tokenizer and parser
// that fed it had none either and went after it (lane mp1).
pub const xpath = struct {
    pub const ast = @import("xpath/ast.zig");
};

pub const boundary_points = @import("boundary_points.zig");
/// CSSOM View: the bounding rect getBoundingClientRect() derives from a
/// getClientRects() list (Range and Element).
pub const client_rects = @import("client_rects.zig");
/// UI Events getModifierState for KeyboardEvent and MouseEvent: one modifier
/// state, one query.
pub const modifier_state = @import("modifier_state.zig");
pub const target_element = @import("target_element.zig");
pub const fragment_scroll = @import("fragment_scroll.zig");
pub const ancestor_revealing = @import("ancestor_revealing.zig");
pub const shadow_hosts = @import("shadow_hosts.zig");
pub const declarative_shadow = @import("declarative_shadow.zig");

pub const indexeddb = @import("indexeddb.zig");
pub const string_lists = @import("string_lists.zig");
pub const event_handlers = @import("event_handlers.zig");
/// Whether an event target has a listener of a type (EventTarget's step):
/// a service worker's set of event types to handle.
pub const event_listener_types = @import("event_listener_types.zig");
pub const event_listener_list = @import("event_listener_list.zig");
/// A change of an event target's listener list, told to the owner that asked
/// (EventTarget's step; WebKit's eventListenersDidChange): an object kept
/// while it has listeners of a type (PermissionStatus).
pub const event_listener_changes = @import("event_listener_changes.zig");
/// A URLPattern object's associated URL pattern (URLPattern's step): a
/// router condition's urlPattern.
pub const url_patterns = @import("url_patterns.zig");
/// HTML 7.1.5 sandboxing flag sets: parsing, CSP-derived and creation flags.
pub const sandboxing = @import("sandboxing.zig");

test {
    std.testing.refAllDecls(@This());
}

pub const indexeddb_keys = @import("indexeddb_keys.zig");

/// HTML media owner algorithms without an IDL member.
pub const media_elements = @import("media_elements.zig");
pub const image_sources = @import("image_sources.zig");
/// Crane's side of the platform's layout input (protocol 6.9 LayoutSource):
/// the flat tree and computed values a renderer reads, and node ids that
/// cannot outlive their node.
pub const layout_source = @import("layout_source.zig");
/// A Browser's image decodes: the pixel decodes of its image resources and
/// the thread that runs them ([ruling imgdecode1-1]).
pub const image_decodes = @import("image_decodes.zig");
/// HTML 8.11.2 / 4.12.5.3: ImageBitmap and OffscreenCanvas bitmaps and their transfer steps.
pub const image_bitmaps = @import("image_bitmaps.zig");
/// HTML 4.12.5.1 / 4.12.5.3.1: a 2D rendering context's state, shared by its mixins.
pub const canvas_2d = @import("canvas_2d.zig");
/// HTML 4.12.5.1.6-4.12.5.1.8: a canvas path (a context's current default
/// path, a Path2D's) and the 2D transformation matrix.
pub const canvas_path = @import("canvas_path.zig");
/// HTML 4.12.5.5: a bitmap serialized as a file, and its data: URL.
pub const bitmap_serialization = @import("bitmap_serialization.zig");

/// CSS Scoping tree identities, owned by Document and ShadowRoot.
pub const tree_scope = @import("tree_scope.zig");
