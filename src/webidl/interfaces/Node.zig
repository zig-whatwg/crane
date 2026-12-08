//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NodeImpl = @import("impls").Node;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const Document = @import("interfaces").Document;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const NodeList = @import("interfaces").NodeList;
const USVString = @import("typedefs").USVString;
const Event = @import("interfaces").Event;
const Observable = @import("interfaces").Observable;
const Element = @import("interfaces").Element;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;

pub const Node = struct {
    pub const Meta = struct {
        pub const name = "Node";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Node", implemented, .{
            .{ "nodeType", "get_nodeType", null },
            .{ "nodeName", "get_nodeName", null },
            .{ "baseURI", "get_baseURI", null },
            .{ "isConnected", "get_isConnected", null },
            .{ "ownerDocument", "get_ownerDocument", null },
            .{ "parentNode", "get_parentNode", null },
            .{ "parentElement", "get_parentElement", null },
            .{ "childNodes", "get_childNodes", null },
            .{ "firstChild", "get_firstChild", null },
            .{ "lastChild", "get_lastChild", null },
            .{ "previousSibling", "get_previousSibling", null },
            .{ "nextSibling", "get_nextSibling", null },
            .{ "nodeValue", "get_nodeValue", "set_nodeValue" },
            .{ "textContent", "get_textContent", "set_textContent" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "childNodes",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getRootNode", "call_getRootNode", 0 },
            .{ "hasChildNodes", "call_hasChildNodes", 0 },
            .{ "normalize", "call_normalize", 0 },
            .{ "cloneNode", "call_cloneNode", 0 },
            .{ "isEqualNode", "call_isEqualNode", 1 },
            .{ "isSameNode", "call_isSameNode", 1 },
            .{ "compareDocumentPosition", "call_compareDocumentPosition", 1 },
            .{ "contains", "call_contains", 1 },
            .{ "lookupPrefix", "call_lookupPrefix", 1 },
            .{ "lookupNamespaceURI", "call_lookupNamespaceURI", 1 },
            .{ "isDefaultNamespace", "call_isDefaultNamespace", 1 },
            .{ "insertBefore", "call_insertBefore", 2 },
            .{ "appendChild", "call_appendChild", 1 },
            .{ "replaceChild", "call_replaceChild", 2 },
            .{ "removeChild", "call_removeChild", 1 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "ELEMENT_NODE", "get_ELEMENT_NODE" },
            .{ "ATTRIBUTE_NODE", "get_ATTRIBUTE_NODE" },
            .{ "TEXT_NODE", "get_TEXT_NODE" },
            .{ "CDATA_SECTION_NODE", "get_CDATA_SECTION_NODE" },
            .{ "ENTITY_REFERENCE_NODE", "get_ENTITY_REFERENCE_NODE" },
            .{ "ENTITY_NODE", "get_ENTITY_NODE" },
            .{ "PROCESSING_INSTRUCTION_NODE", "get_PROCESSING_INSTRUCTION_NODE" },
            .{ "COMMENT_NODE", "get_COMMENT_NODE" },
            .{ "DOCUMENT_NODE", "get_DOCUMENT_NODE" },
            .{ "DOCUMENT_TYPE_NODE", "get_DOCUMENT_TYPE_NODE" },
            .{ "DOCUMENT_FRAGMENT_NODE", "get_DOCUMENT_FRAGMENT_NODE" },
            .{ "NOTATION_NODE", "get_NOTATION_NODE" },
            .{ "DOCUMENT_POSITION_DISCONNECTED", "get_DOCUMENT_POSITION_DISCONNECTED" },
            .{ "DOCUMENT_POSITION_PRECEDING", "get_DOCUMENT_POSITION_PRECEDING" },
            .{ "DOCUMENT_POSITION_FOLLOWING", "get_DOCUMENT_POSITION_FOLLOWING" },
            .{ "DOCUMENT_POSITION_CONTAINS", "get_DOCUMENT_POSITION_CONTAINS" },
            .{ "DOCUMENT_POSITION_CONTAINED_BY", "get_DOCUMENT_POSITION_CONTAINED_BY" },
            .{ "DOCUMENT_POSITION_IMPLEMENTATION_SPECIFIC", "get_DOCUMENT_POSITION_IMPLEMENTATION_SPECIFIC" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getRootNode",
            "hasChildNodes",
            "normalize",
            "cloneNode",
            "isEqualNode",
            "isSameNode",
            "compareDocumentPosition",
            "contains",
            "lookupPrefix",
            "lookupNamespaceURI",
            "isDefaultNamespace",
            "insertBefore",
            "appendChild",
            "replaceChild",
            "removeChild",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Node", implemented, .{
            .{ "nodeType", "get_nodeType", null },
            .{ "nodeName", "get_nodeName", null },
            .{ "baseURI", "get_baseURI", null },
            .{ "isConnected", "get_isConnected", null },
            .{ "ownerDocument", "get_ownerDocument", null },
            .{ "parentNode", "get_parentNode", null },
            .{ "parentElement", "get_parentElement", null },
            .{ "childNodes", "get_childNodes", null },
            .{ "firstChild", "get_firstChild", null },
            .{ "lastChild", "get_lastChild", null },
            .{ "previousSibling", "get_previousSibling", null },
            .{ "nextSibling", "get_nextSibling", null },
            .{ "nodeValue", "get_nodeValue", "set_nodeValue" },
            .{ "textContent", "get_textContent", "set_textContent" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Node", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*NodeImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short ELEMENT_NODE = 1;
    pub fn get_ELEMENT_NODE() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short ATTRIBUTE_NODE = 2;
    pub fn get_ATTRIBUTE_NODE() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short TEXT_NODE = 3;
    pub fn get_TEXT_NODE() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned short CDATA_SECTION_NODE = 4;
    pub fn get_CDATA_SECTION_NODE() u16 {
        return 4;
    }

    /// WebIDL constant: const unsigned short ENTITY_REFERENCE_NODE = 5;
    pub fn get_ENTITY_REFERENCE_NODE() u16 {
        return 5;
    }

    /// WebIDL constant: const unsigned short ENTITY_NODE = 6;
    pub fn get_ENTITY_NODE() u16 {
        return 6;
    }

    /// WebIDL constant: const unsigned short PROCESSING_INSTRUCTION_NODE = 7;
    pub fn get_PROCESSING_INSTRUCTION_NODE() u16 {
        return 7;
    }

    /// WebIDL constant: const unsigned short COMMENT_NODE = 8;
    pub fn get_COMMENT_NODE() u16 {
        return 8;
    }

    /// WebIDL constant: const unsigned short DOCUMENT_NODE = 9;
    pub fn get_DOCUMENT_NODE() u16 {
        return 9;
    }

    /// WebIDL constant: const unsigned short DOCUMENT_TYPE_NODE = 10;
    pub fn get_DOCUMENT_TYPE_NODE() u16 {
        return 10;
    }

    /// WebIDL constant: const unsigned short DOCUMENT_FRAGMENT_NODE = 11;
    pub fn get_DOCUMENT_FRAGMENT_NODE() u16 {
        return 11;
    }

    /// WebIDL constant: const unsigned short NOTATION_NODE = 12;
    pub fn get_NOTATION_NODE() u16 {
        return 12;
    }

    /// WebIDL constant: const unsigned short DOCUMENT_POSITION_DISCONNECTED = 1;
    pub fn get_DOCUMENT_POSITION_DISCONNECTED() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short DOCUMENT_POSITION_PRECEDING = 2;
    pub fn get_DOCUMENT_POSITION_PRECEDING() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short DOCUMENT_POSITION_FOLLOWING = 4;
    pub fn get_DOCUMENT_POSITION_FOLLOWING() u16 {
        return 4;
    }

    /// WebIDL constant: const unsigned short DOCUMENT_POSITION_CONTAINS = 8;
    pub fn get_DOCUMENT_POSITION_CONTAINS() u16 {
        return 8;
    }

    /// WebIDL constant: const unsigned short DOCUMENT_POSITION_CONTAINED_BY = 16;
    pub fn get_DOCUMENT_POSITION_CONTAINED_BY() u16 {
        return 16;
    }

    /// WebIDL constant: const unsigned short DOCUMENT_POSITION_IMPLEMENTATION_SPECIFIC = 32;
    pub fn get_DOCUMENT_POSITION_IMPLEMENTATION_SPECIFIC() u16 {
        return 32;
    }

    const delegates = .{
        .get_ATTRIBUTE_NODE = &get_ATTRIBUTE_NODE,
        .get_CDATA_SECTION_NODE = &get_CDATA_SECTION_NODE,
        .get_COMMENT_NODE = &get_COMMENT_NODE,
        .get_DOCUMENT_FRAGMENT_NODE = &get_DOCUMENT_FRAGMENT_NODE,
        .get_DOCUMENT_NODE = &get_DOCUMENT_NODE,
        .get_DOCUMENT_POSITION_CONTAINED_BY = &get_DOCUMENT_POSITION_CONTAINED_BY,
        .get_DOCUMENT_POSITION_CONTAINS = &get_DOCUMENT_POSITION_CONTAINS,
        .get_DOCUMENT_POSITION_DISCONNECTED = &get_DOCUMENT_POSITION_DISCONNECTED,
        .get_DOCUMENT_POSITION_FOLLOWING = &get_DOCUMENT_POSITION_FOLLOWING,
        .get_DOCUMENT_POSITION_IMPLEMENTATION_SPECIFIC = &get_DOCUMENT_POSITION_IMPLEMENTATION_SPECIFIC,
        .get_DOCUMENT_POSITION_PRECEDING = &get_DOCUMENT_POSITION_PRECEDING,
        .get_DOCUMENT_TYPE_NODE = &get_DOCUMENT_TYPE_NODE,
        .get_ELEMENT_NODE = &get_ELEMENT_NODE,
        .get_ENTITY_NODE = &get_ENTITY_NODE,
        .get_ENTITY_REFERENCE_NODE = &get_ENTITY_REFERENCE_NODE,
        .get_NOTATION_NODE = &get_NOTATION_NODE,
        .get_PROCESSING_INSTRUCTION_NODE = &get_PROCESSING_INSTRUCTION_NODE,
        .get_TEXT_NODE = &get_TEXT_NODE,
        .get_baseURI = if (implemented.get_baseURI) &get_baseURI else null,
        .get_childNodes = if (implemented.get_childNodes) &get_childNodes else null,
        .get_firstChild = if (implemented.get_firstChild) &get_firstChild else null,
        .get_isConnected = if (implemented.get_isConnected) &get_isConnected else null,
        .get_lastChild = if (implemented.get_lastChild) &get_lastChild else null,
        .get_nextSibling = if (implemented.get_nextSibling) &get_nextSibling else null,
        .get_nodeName = if (implemented.get_nodeName) &get_nodeName else null,
        .get_nodeType = if (implemented.get_nodeType) &get_nodeType else null,
        .get_nodeValue = if (implemented.get_nodeValue) &get_nodeValue else null,
        .get_ownerDocument = if (implemented.get_ownerDocument) &get_ownerDocument else null,
        .get_parentElement = if (implemented.get_parentElement) &get_parentElement else null,
        .get_parentNode = if (implemented.get_parentNode) &get_parentNode else null,
        .get_previousSibling = if (implemented.get_previousSibling) &get_previousSibling else null,
        .get_textContent = if (implemented.get_textContent) &get_textContent else null,

        .set_nodeValue = if (implemented.set_nodeValue) &set_nodeValue else null,
        .set_textContent = if (implemented.set_textContent) &set_textContent else null,

        .call_appendChild = if (implemented.call_appendChild) &call_appendChild else null,
        .call_cloneNode = if (implemented.call_cloneNode) &call_cloneNode else null,
        .call_compareDocumentPosition = if (implemented.call_compareDocumentPosition) &call_compareDocumentPosition else null,
        .call_contains = if (implemented.call_contains) &call_contains else null,
        .call_getRootNode = if (implemented.call_getRootNode) &call_getRootNode else null,
        .call_hasChildNodes = if (implemented.call_hasChildNodes) &call_hasChildNodes else null,
        .call_insertBefore = if (implemented.call_insertBefore) &call_insertBefore else null,
        .call_isDefaultNamespace = if (implemented.call_isDefaultNamespace) &call_isDefaultNamespace else null,
        .call_isEqualNode = if (implemented.call_isEqualNode) &call_isEqualNode else null,
        .call_isSameNode = if (implemented.call_isSameNode) &call_isSameNode else null,
        .call_lookupNamespaceURI = if (implemented.call_lookupNamespaceURI) &call_lookupNamespaceURI else null,
        .call_lookupPrefix = if (implemented.call_lookupPrefix) &call_lookupPrefix else null,
        .call_normalize = if (implemented.call_normalize) &call_normalize else null,
        .call_removeChild = if (implemented.call_removeChild) &call_removeChild else null,
        .call_replaceChild = if (implemented.call_replaceChild) &call_replaceChild else null,

        .deinit = &deinit,
    };
    pub const vtable = runtime.buildVTable(&delegates, Meta.name, State);

    /// Make a new instance: the construction chain, this interface's State
    /// and vtable.
    pub fn init(allocator: std.mem.Allocator, ctx: runtime.Context) !*runtime.Instance {
        return initChain(allocator, State, &vtable, ctx, .{});
    }

    /// Make a new instance with construction arguments: facts given at
    /// construction, as a C++ constructor's parameters. Each field of `args`
    /// must be taken by an impl on the chain (its `construction_args`).
    pub fn initWith(allocator: std.mem.Allocator, ctx: runtime.Context, args: anytype) !*runtime.Instance {
        inline for (@typeInfo(@TypeOf(args)).@"struct".field_names) |field_name| {
            if (comptime !takesConstructionArg(field_name)) @compileError("Node has no construction argument '" ++ field_name ++ "'");
        }
        return initChain(allocator, State, &vtable, ctx, args);
    }

    /// The construction chain for a descendant's State and vtable, for an
    /// impl that still chains by hand.
    pub fn initWithState(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
    ) !*runtime.Instance {
        return initChain(allocator, StateType, vtable_ptr, ctx, .{});
    }

    /// The construction chain: the parent interface's, then the impl's own
    /// steps (`initOwn`), whose failure unwinds the parent's part and frees
    /// the slot. An impl that still defines `init` chains by hand.
    pub inline fn initChain(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
        args: anytype,
    ) !*runtime.Instance {
        if (comptime @hasDecl(NodeImpl, "init") and @hasDecl(NodeImpl, "initOwn")) @compileError("NodeImpl defines both init and initOwn");
        if (comptime @hasDecl(NodeImpl, "init")) return NodeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(NodeImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try NodeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(NodeImpl, "init")) return false;
        if (comptime @hasDecl(NodeImpl, "construction_args")) {
            inline for (NodeImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return Meta.ParentInterface.takesConstructionArg(name);
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(NodeImpl, "deinit") and @hasDecl(NodeImpl, "deinitOwn")) @compileError("NodeImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.endNode(instance, &.{.{ .field = .child_nodes, .attribute = "childNodes" }});
        if (comptime @hasDecl(NodeImpl, "deinit")) return NodeImpl.deinit(instance);
        if (comptime @hasDecl(NodeImpl, "deinitOwn")) NodeImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Node")) {
            if (comptime @hasDecl(impls.Node, "installHooks")) impls.Node.installHooks();
        }
    }

    pub fn get_nodeType(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_nodeType) @compileError("NodeImpl declares no get_nodeType: Node.nodeType is not implemented");
        return try NodeImpl.get_nodeType(instance);
    }

    pub fn get_nodeName(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_nodeName) @compileError("NodeImpl declares no get_nodeName: Node.nodeName is not implemented");
        return try NodeImpl.get_nodeName(instance);
    }

    pub fn get_baseURI(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_baseURI) @compileError("NodeImpl declares no get_baseURI: Node.baseURI is not implemented");
        return try NodeImpl.get_baseURI(instance);
    }

    pub fn get_isConnected(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isConnected) @compileError("NodeImpl declares no get_isConnected: Node.isConnected is not implemented");
        return try NodeImpl.get_isConnected(instance);
    }

    pub fn get_ownerDocument(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_ownerDocument) @compileError("NodeImpl declares no get_ownerDocument: Node.ownerDocument is not implemented");
        return try NodeImpl.get_ownerDocument(instance);
    }

    pub fn get_parentNode(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_parentNode) @compileError("NodeImpl declares no get_parentNode: Node.parentNode is not implemented");
        return try NodeImpl.get_parentNode(instance);
    }

    pub fn get_parentElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_parentElement) @compileError("NodeImpl declares no get_parentElement: Node.parentElement is not implemented");
        return try NodeImpl.get_parentElement(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_childNodes(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_childNodes) @compileError("NodeImpl declares no get_childNodes: Node.childNodes is not implemented");
        // [SameObject] - Return the instance the node's rare data keeps
        if (@import("dom").same_object_cache.nodeGet(instance, .child_nodes)) |cached| {
            return cached;
        }
        try @import("dom").same_object_cache.nodeReserve(instance, .child_nodes);
        const value = try NodeImpl.get_childNodes(instance);
        try @import("dom").same_object_cache.nodeMade(instance, .child_nodes, value, "childNodes", .per_miss);
        return value;
    }

    pub fn get_firstChild(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_firstChild) @compileError("NodeImpl declares no get_firstChild: Node.firstChild is not implemented");
        return try NodeImpl.get_firstChild(instance);
    }

    pub fn get_lastChild(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_lastChild) @compileError("NodeImpl declares no get_lastChild: Node.lastChild is not implemented");
        return try NodeImpl.get_lastChild(instance);
    }

    pub fn get_previousSibling(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_previousSibling) @compileError("NodeImpl declares no get_previousSibling: Node.previousSibling is not implemented");
        return try NodeImpl.get_previousSibling(instance);
    }

    pub fn get_nextSibling(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_nextSibling) @compileError("NodeImpl declares no get_nextSibling: Node.nextSibling is not implemented");
        return try NodeImpl.get_nextSibling(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_nodeValue(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_nodeValue) @compileError("NodeImpl declares no get_nodeValue: Node.nodeValue is not implemented");
        return try NodeImpl.get_nodeValue(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_nodeValue(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_nodeValue) @compileError("NodeImpl declares no set_nodeValue: Node.nodeValue is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try NodeImpl.set_nodeValue(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_textContent(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_textContent) @compileError("NodeImpl declares no get_textContent: Node.textContent is not implemented");
        return try NodeImpl.get_textContent(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_textContent(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_textContent) @compileError("NodeImpl declares no set_textContent: Node.textContent is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try NodeImpl.set_textContent(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_insertBefore(instance: *runtime.Instance, node: *runtime.Instance, child: ?*runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_insertBefore) @compileError("NodeImpl declares no call_insertBefore: Node.insertBefore is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);

        const result = NodeImpl.call_insertBefore(instance, node, child) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub fn call_isSameNode(instance: *runtime.Instance, otherNode: ?*runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_isSameNode) @compileError("NodeImpl declares no call_isSameNode: Node.isSameNode is not implemented");

        return try NodeImpl.call_isSameNode(instance, otherNode);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_replaceChild(instance: *runtime.Instance, node: *runtime.Instance, child: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_replaceChild) @compileError("NodeImpl declares no call_replaceChild: Node.replaceChild is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);

        const result = NodeImpl.call_replaceChild(instance, node, child) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub fn call_lookupNamespaceURI(instance: *runtime.Instance, prefix: ?runtime.DOMString) anyerror!?runtime.DOMString {
        if (comptime !implemented.call_lookupNamespaceURI) @compileError("NodeImpl declares no call_lookupNamespaceURI: Node.lookupNamespaceURI is not implemented");

        return try NodeImpl.call_lookupNamespaceURI(instance, prefix);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_normalize(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_normalize) @compileError("NodeImpl declares no call_normalize: Node.normalize is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try NodeImpl.call_normalize(instance);
    }

    pub fn call_compareDocumentPosition(instance: *runtime.Instance, other: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.call_compareDocumentPosition) @compileError("NodeImpl declares no call_compareDocumentPosition: Node.compareDocumentPosition is not implemented");

        return try NodeImpl.call_compareDocumentPosition(instance, other);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_appendChild(instance: *runtime.Instance, node: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_appendChild) @compileError("NodeImpl declares no call_appendChild: Node.appendChild is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);

        const result = NodeImpl.call_appendChild(instance, node) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub fn call_isEqualNode(instance: *runtime.Instance, otherNode: ?*runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_isEqualNode) @compileError("NodeImpl declares no call_isEqualNode: Node.isEqualNode is not implemented");

        return try NodeImpl.call_isEqualNode(instance, otherNode);
    }

    pub fn call_isDefaultNamespace(instance: *runtime.Instance, namespace: ?runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_isDefaultNamespace) @compileError("NodeImpl declares no call_isDefaultNamespace: Node.isDefaultNamespace is not implemented");

        return try NodeImpl.call_isDefaultNamespace(instance, namespace);
    }

    /// Extended attributes: [CEReactions], [NewObject]
    pub fn call_cloneNode(instance: *runtime.Instance, subtree: webidl.Opt(bool)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cloneNode) @compileError("NodeImpl declares no call_cloneNode: Node.cloneNode is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        // [NewObject] - Caller owns the returned object

        const result = NodeImpl.call_cloneNode(instance, subtree) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub fn call_hasChildNodes(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_hasChildNodes) @compileError("NodeImpl declares no call_hasChildNodes: Node.hasChildNodes is not implemented");
        return try NodeImpl.call_hasChildNodes(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_removeChild(instance: *runtime.Instance, child: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_removeChild) @compileError("NodeImpl declares no call_removeChild: Node.removeChild is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);

        const result = NodeImpl.call_removeChild(instance, child) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub fn call_getRootNode(instance: *runtime.Instance, options: webidl.Opt(GetRootNodeOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getRootNode) @compileError("NodeImpl declares no call_getRootNode: Node.getRootNode is not implemented");

        return try NodeImpl.call_getRootNode(instance, options);
    }

    pub fn call_lookupPrefix(instance: *runtime.Instance, namespace: ?runtime.DOMString) anyerror!?runtime.DOMString {
        if (comptime !implemented.call_lookupPrefix) @compileError("NodeImpl declares no call_lookupPrefix: Node.lookupPrefix is not implemented");

        return try NodeImpl.call_lookupPrefix(instance, namespace);
    }

    pub fn call_contains(instance: *runtime.Instance, other: ?*runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_contains) @compileError("NodeImpl declares no call_contains: Node.contains is not implemented");

        return try NodeImpl.call_contains(instance, other);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_insertBefore", 0, "Node" },
        .{ "call_insertBefore", 1, "Node" },
        .{ "call_isSameNode", 0, "Node" },
        .{ "call_replaceChild", 0, "Node" },
        .{ "call_replaceChild", 1, "Node" },
        .{ "call_compareDocumentPosition", 0, "Node" },
        .{ "call_appendChild", 0, "Node" },
        .{ "call_isEqualNode", 0, "Node" },
        .{ "call_removeChild", 0, "Node" },
        .{ "call_contains", 0, "Node" },
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_cloneNode",
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_nodeValue",
        "set_textContent",
        "call_insertBefore",
        "call_replaceChild",
        "call_normalize",
        "call_appendChild",
        "call_cloneNode",
        "call_removeChild",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_nodeType = @hasDecl(NodeImpl, "get_nodeType"),
        .get_nodeName = @hasDecl(NodeImpl, "get_nodeName"),
        .get_baseURI = @hasDecl(NodeImpl, "get_baseURI"),
        .get_isConnected = @hasDecl(NodeImpl, "get_isConnected"),
        .get_ownerDocument = @hasDecl(NodeImpl, "get_ownerDocument"),
        .get_parentNode = @hasDecl(NodeImpl, "get_parentNode"),
        .get_parentElement = @hasDecl(NodeImpl, "get_parentElement"),
        .get_childNodes = @hasDecl(NodeImpl, "get_childNodes"),
        .get_firstChild = @hasDecl(NodeImpl, "get_firstChild"),
        .get_lastChild = @hasDecl(NodeImpl, "get_lastChild"),
        .get_previousSibling = @hasDecl(NodeImpl, "get_previousSibling"),
        .get_nextSibling = @hasDecl(NodeImpl, "get_nextSibling"),
        .get_nodeValue = @hasDecl(NodeImpl, "get_nodeValue"),
        .set_nodeValue = @hasDecl(NodeImpl, "set_nodeValue"),
        .get_textContent = @hasDecl(NodeImpl, "get_textContent"),
        .set_textContent = @hasDecl(NodeImpl, "set_textContent"),
        .call_insertBefore = @hasDecl(NodeImpl, "call_insertBefore"),
        .call_isSameNode = @hasDecl(NodeImpl, "call_isSameNode"),
        .call_replaceChild = @hasDecl(NodeImpl, "call_replaceChild"),
        .call_lookupNamespaceURI = @hasDecl(NodeImpl, "call_lookupNamespaceURI"),
        .call_normalize = @hasDecl(NodeImpl, "call_normalize"),
        .call_compareDocumentPosition = @hasDecl(NodeImpl, "call_compareDocumentPosition"),
        .call_appendChild = @hasDecl(NodeImpl, "call_appendChild"),
        .call_isEqualNode = @hasDecl(NodeImpl, "call_isEqualNode"),
        .call_isDefaultNamespace = @hasDecl(NodeImpl, "call_isDefaultNamespace"),
        .call_cloneNode = @hasDecl(NodeImpl, "call_cloneNode"),
        .call_hasChildNodes = @hasDecl(NodeImpl, "call_hasChildNodes"),
        .call_removeChild = @hasDecl(NodeImpl, "call_removeChild"),
        .call_getRootNode = @hasDecl(NodeImpl, "call_getRootNode"),
        .call_lookupPrefix = @hasDecl(NodeImpl, "call_lookupPrefix"),
        .call_contains = @hasDecl(NodeImpl, "call_contains"),
    };
};
