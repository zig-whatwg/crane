//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ShadowRootImpl = @import("impls").ShadowRoot;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DocumentFragment = @import("interfaces").DocumentFragment;
const DocumentOrShadowRoot = @import("mixins").DocumentOrShadowRoot;
const Document = @import("interfaces").Document;
const GetHTMLOptions = @import("dictionaries").GetHTMLOptions;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const HTMLCollection = @import("interfaces").HTMLCollection;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const USVString = @import("typedefs").USVString;
const Element = @import("interfaces").Element;
const ShadowRootMode = @import("enums").ShadowRootMode;
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const StyleSheetList = @import("interfaces").StyleSheetList;
const WritableStream = @import("interfaces").WritableStream;
const EventHandler = @import("typedefs").EventHandler;
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const TrustedHTML = @import("interfaces").TrustedHTML;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const Animation = @import("interfaces").Animation;
const Node = @import("interfaces").Node;
const NodeList = @import("interfaces").NodeList;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const SlotAssignmentMode = @import("enums").SlotAssignmentMode;
const DOMString = @import("typedefs").DOMString;

pub const ShadowRoot = struct {
    pub const Meta = struct {
        pub const name = "ShadowRoot";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = DocumentFragment.State;
        pub const ParentInterface = DocumentFragment;
        pub const MixinTypes = &.{
            DocumentOrShadowRoot,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ShadowRoot", implemented, .{
            .{ "mode", "get_mode", null },
            .{ "delegatesFocus", "get_delegatesFocus", null },
            .{ "serializable", "get_serializable", null },
            .{ "slotAssignment", "get_slotAssignment", null },
            .{ "clonable", "get_clonable", null },
            .{ "host", "get_host", null },
            .{ "onslotchange", "get_onslotchange", "set_onslotchange" },
            .{ "innerHTML", "get_innerHTML", "set_innerHTML" },
            .{ "customElementRegistry", "get_customElementRegistry", null },
            .{ "styleSheets", "get_styleSheets", null },
            .{ "adoptedStyleSheets", "get_adoptedStyleSheets", "set_adoptedStyleSheets" },
            .{ "fullscreenElement", "get_fullscreenElement", "set_fullscreenElement" },
            .{ "activeElement", "get_activeElement", null },
            .{ "pictureInPictureElement", "get_pictureInPictureElement", null },
            .{ "pointerLockElement", "get_pointerLockElement", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "styleSheets",
        };

        /// [LegacyLenientSetter] attributes: readonly with no-op setters
        /// Setters silently do nothing (don't throw, don't modify)
        pub const lenient_setter_attributes = .{
            "fullscreenElement",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "elementFromPoint", "call_elementFromPoint", 2 },
            .{ "elementsFromPoint", "call_elementsFromPoint", 2 },
            .{ "streamHTML", "call_streamHTML", 0 },
            .{ "streamAppendHTML", "call_streamAppendHTML", 0 },
            .{ "streamPrependHTML", "call_streamPrependHTML", 0 },
            .{ "streamHTMLUnsafe", "call_streamHTMLUnsafe", 0 },
            .{ "streamAppendHTMLUnsafe", "call_streamAppendHTMLUnsafe", 0 },
            .{ "streamPrependHTMLUnsafe", "call_streamPrependHTMLUnsafe", 0 },
            .{ "setHTML", "call_setHTML", 1 },
            .{ "appendHTML", "call_appendHTML", 1 },
            .{ "prependHTML", "call_prependHTML", 1 },
            .{ "setHTMLUnsafe", "call_setHTMLUnsafe", 1 },
            .{ "appendHTMLUnsafe", "call_appendHTMLUnsafe", 1 },
            .{ "prependHTMLUnsafe", "call_prependHTMLUnsafe", 1 },
            .{ "getHTML", "call_getHTML", 0 },
            .{ "getAnimations", "call_getAnimations", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "elementFromPoint",
            "elementsFromPoint",
            "streamHTML",
            "streamAppendHTML",
            "streamPrependHTML",
            "streamHTMLUnsafe",
            "streamAppendHTMLUnsafe",
            "streamPrependHTMLUnsafe",
            "setHTML",
            "appendHTML",
            "prependHTML",
            "setHTMLUnsafe",
            "appendHTMLUnsafe",
            "prependHTMLUnsafe",
            "getHTML",
            "getAnimations",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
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
            "getElementById",
            "prepend",
            "append",
            "replaceChildren",
            "moveBefore",
            "querySelector",
            "querySelectorAll",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ShadowRoot", implemented, .{
            .{ "mode", "get_mode", null },
            .{ "delegatesFocus", "get_delegatesFocus", null },
            .{ "serializable", "get_serializable", null },
            .{ "slotAssignment", "get_slotAssignment", null },
            .{ "clonable", "get_clonable", null },
            .{ "host", "get_host", null },
            .{ "onslotchange", "get_onslotchange", "set_onslotchange" },
            .{ "innerHTML", "get_innerHTML", "set_innerHTML" },
            .{ "customElementRegistry", "get_customElementRegistry", null },
            .{ "styleSheets", "get_styleSheets", null },
            .{ "adoptedStyleSheets", "get_adoptedStyleSheets", "set_adoptedStyleSheets" },
            .{ "fullscreenElement", "get_fullscreenElement", "set_fullscreenElement" },
            .{ "activeElement", "get_activeElement", null },
            .{ "pictureInPictureElement", "get_pictureInPictureElement", null },
            .{ "pointerLockElement", "get_pointerLockElement", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ShadowRoot", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_styleSheets: ?*runtime.Instance = null,
            _internal: ?*ShadowRootImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_activeElement = if (implemented.get_activeElement) &get_activeElement else null,
        .get_adoptedStyleSheets = if (implemented.get_adoptedStyleSheets) &get_adoptedStyleSheets else null,
        .get_clonable = if (implemented.get_clonable) &get_clonable else null,
        .get_customElementRegistry = if (implemented.get_customElementRegistry) &get_customElementRegistry else null,
        .get_delegatesFocus = if (implemented.get_delegatesFocus) &get_delegatesFocus else null,
        .get_fullscreenElement = if (implemented.get_fullscreenElement) &get_fullscreenElement else null,
        .get_host = if (implemented.get_host) &get_host else null,
        .get_innerHTML = if (implemented.get_innerHTML) &get_innerHTML else null,
        .get_mode = if (implemented.get_mode) &get_mode else null,
        .get_onslotchange = if (implemented.get_onslotchange) &get_onslotchange else null,
        .get_pictureInPictureElement = if (implemented.get_pictureInPictureElement) &get_pictureInPictureElement else null,
        .get_pointerLockElement = if (implemented.get_pointerLockElement) &get_pointerLockElement else null,
        .get_serializable = if (implemented.get_serializable) &get_serializable else null,
        .get_slotAssignment = if (implemented.get_slotAssignment) &get_slotAssignment else null,
        .get_styleSheets = if (implemented.get_styleSheets) &get_styleSheets else null,

        .set_adoptedStyleSheets = if (implemented.set_adoptedStyleSheets) &set_adoptedStyleSheets else null,
        .set_fullscreenElement = if (implemented.set_fullscreenElement) &set_fullscreenElement else null,
        .set_innerHTML = if (implemented.set_innerHTML) &set_innerHTML else null,
        .set_onslotchange = if (implemented.set_onslotchange) &set_onslotchange else null,

        .call_appendHTML = if (implemented.call_appendHTML) &call_appendHTML else null,
        .call_appendHTMLUnsafe = if (implemented.call_appendHTMLUnsafe) &call_appendHTMLUnsafe else null,
        .call_elementFromPoint = if (implemented.call_elementFromPoint) &call_elementFromPoint else null,
        .call_elementsFromPoint = if (implemented.call_elementsFromPoint) &call_elementsFromPoint else null,
        .call_getAnimations = if (implemented.call_getAnimations) &call_getAnimations else null,
        .call_getHTML = if (implemented.call_getHTML) &call_getHTML else null,
        .call_prependHTML = if (implemented.call_prependHTML) &call_prependHTML else null,
        .call_prependHTMLUnsafe = if (implemented.call_prependHTMLUnsafe) &call_prependHTMLUnsafe else null,
        .call_setHTML = if (implemented.call_setHTML) &call_setHTML else null,
        .call_setHTMLUnsafe = if (implemented.call_setHTMLUnsafe) &call_setHTMLUnsafe else null,
        .call_streamAppendHTML = if (implemented.call_streamAppendHTML) &call_streamAppendHTML else null,
        .call_streamAppendHTMLUnsafe = if (implemented.call_streamAppendHTMLUnsafe) &call_streamAppendHTMLUnsafe else null,
        .call_streamHTML = if (implemented.call_streamHTML) &call_streamHTML else null,
        .call_streamHTMLUnsafe = if (implemented.call_streamHTMLUnsafe) &call_streamHTMLUnsafe else null,
        .call_streamPrependHTML = if (implemented.call_streamPrependHTML) &call_streamPrependHTML else null,
        .call_streamPrependHTMLUnsafe = if (implemented.call_streamPrependHTMLUnsafe) &call_streamPrependHTMLUnsafe else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ShadowRoot has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ShadowRootImpl, "init") and @hasDecl(ShadowRootImpl, "initOwn")) @compileError("ShadowRootImpl defines both init and initOwn");
        if (comptime @hasDecl(ShadowRootImpl, "init")) return ShadowRootImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ShadowRootImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ShadowRootImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ShadowRootImpl, "init")) return false;
        if (comptime @hasDecl(ShadowRootImpl, "construction_args")) {
            inline for (ShadowRootImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ShadowRootImpl, "deinit") and @hasDecl(ShadowRootImpl, "deinitOwn")) @compileError("ShadowRootImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(ShadowRootImpl, "deinit")) return ShadowRootImpl.deinit(instance);
        if (comptime @hasDecl(ShadowRootImpl, "deinitOwn")) ShadowRootImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ShadowRoot")) {
            if (comptime @hasDecl(impls.ShadowRoot, "installHooks")) impls.ShadowRoot.installHooks();
        }
    }

    pub fn get_mode(instance: *runtime.Instance) anyerror!ShadowRootMode {
        if (comptime !implemented.get_mode) @compileError("ShadowRootImpl declares no get_mode: ShadowRoot.mode is not implemented");
        return try ShadowRootImpl.get_mode(instance);
    }

    pub fn get_delegatesFocus(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_delegatesFocus) @compileError("ShadowRootImpl declares no get_delegatesFocus: ShadowRoot.delegatesFocus is not implemented");
        return try ShadowRootImpl.get_delegatesFocus(instance);
    }

    pub fn get_serializable(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_serializable) @compileError("ShadowRootImpl declares no get_serializable: ShadowRoot.serializable is not implemented");
        return try ShadowRootImpl.get_serializable(instance);
    }

    pub fn get_slotAssignment(instance: *runtime.Instance) anyerror!SlotAssignmentMode {
        if (comptime !implemented.get_slotAssignment) @compileError("ShadowRootImpl declares no get_slotAssignment: ShadowRoot.slotAssignment is not implemented");
        return try ShadowRootImpl.get_slotAssignment(instance);
    }

    pub fn get_clonable(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_clonable) @compileError("ShadowRootImpl declares no get_clonable: ShadowRoot.clonable is not implemented");
        return try ShadowRootImpl.get_clonable(instance);
    }

    pub fn get_host(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_host) @compileError("ShadowRootImpl declares no get_host: ShadowRoot.host is not implemented");
        return try ShadowRootImpl.get_host(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onslotchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ShadowRootImpl, "get_onslotchange")) return try ShadowRootImpl.get_onslotchange(instance);
        return event_handlers.value(EventHandler, instance, "onslotchange");
    }

    pub fn set_onslotchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ShadowRootImpl, "set_onslotchange")) return try ShadowRootImpl.set_onslotchange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onslotchange", value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_innerHTML(instance: *runtime.Instance) anyerror!DOMString {
        if (comptime !implemented.get_innerHTML) @compileError("ShadowRootImpl declares no get_innerHTML: ShadowRoot.innerHTML is not implemented");
        return try ShadowRootImpl.get_innerHTML(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_innerHTML(instance: *runtime.Instance, value: typedefs.TrustedHTMLOrDOMString) anyerror!void {
        if (comptime !implemented.set_innerHTML) @compileError("ShadowRootImpl declares no set_innerHTML: ShadowRoot.innerHTML is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try ShadowRootImpl.set_innerHTML(instance, value);
    }

    pub const get_customElementRegistry = mixins.DocumentOrShadowRoot.get_customElementRegistry;

    /// Extended attributes: [SameObject]
    pub fn get_styleSheets(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_styleSheets) |cached| {
            return cached;
        }
        const value = try mixins.DocumentOrShadowRoot.get_styleSheets(instance);
        try @import("dom").same_object_cache.made(instance, value, "styleSheets", .impl_keeps);
        state.own.cached_styleSheets = value;
        return value;
    }

    pub const get_adoptedStyleSheets = mixins.DocumentOrShadowRoot.get_adoptedStyleSheets;
    pub const set_adoptedStyleSheets = mixins.DocumentOrShadowRoot.set_adoptedStyleSheets;

    /// Extended attributes: [LegacyLenientSetter]
    pub const get_fullscreenElement = mixins.DocumentOrShadowRoot.get_fullscreenElement;
    pub const set_fullscreenElement = mixins.DocumentOrShadowRoot.set_fullscreenElement;

    pub const get_activeElement = mixins.DocumentOrShadowRoot.get_activeElement;

    pub const get_pictureInPictureElement = mixins.DocumentOrShadowRoot.get_pictureInPictureElement;

    pub const get_pointerLockElement = mixins.DocumentOrShadowRoot.get_pointerLockElement;

    /// Extended attributes: [NewObject]
    pub fn call_streamAppendHTMLUnsafe(instance: *runtime.Instance, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_streamAppendHTMLUnsafe) @compileError("ShadowRootImpl declares no call_streamAppendHTMLUnsafe: ShadowRoot.streamAppendHTMLUnsafe is not implemented");
        // [NewObject] - Caller owns the returned object

        return try ShadowRootImpl.call_streamAppendHTMLUnsafe(instance, options);
    }

    pub fn call_elementFromPoint(instance: *runtime.Instance, x: f64, y: f64) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_elementFromPoint) @compileError("ShadowRootImpl declares no call_elementFromPoint: ShadowRoot.elementFromPoint is not implemented");

        return try ShadowRootImpl.call_elementFromPoint(instance, x, y);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_setHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(SetHTMLOptions)) anyerror!void {
        if (comptime !implemented.call_setHTML) @compileError("ShadowRootImpl declares no call_setHTML: ShadowRoot.setHTML is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ShadowRootImpl.call_setHTML(instance, html, options);
    }

    pub fn call_elementsFromPoint(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
        if (comptime !implemented.call_elementsFromPoint) @compileError("ShadowRootImpl declares no call_elementsFromPoint: ShadowRoot.elementsFromPoint is not implemented");

        return try ShadowRootImpl.call_elementsFromPoint(instance, x, y);
    }

    /// Extended attributes: [CEReactions], [NewObject]
    pub fn call_streamHTMLUnsafe(instance: *runtime.Instance, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_streamHTMLUnsafe) @compileError("ShadowRootImpl declares no call_streamHTMLUnsafe: ShadowRoot.streamHTMLUnsafe is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        // [NewObject] - Caller owns the returned object

        const result = ShadowRootImpl.call_streamHTMLUnsafe(instance, options) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    /// Extended attributes: [NewObject]
    pub fn call_streamAppendHTML(instance: *runtime.Instance, options: webidl.Opt(SetHTMLOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_streamAppendHTML) @compileError("ShadowRootImpl declares no call_streamAppendHTML: ShadowRoot.streamAppendHTML is not implemented");
        // [NewObject] - Caller owns the returned object

        return try ShadowRootImpl.call_streamAppendHTML(instance, options);
    }

    /// Extended attributes: [NewObject]
    pub fn call_streamPrependHTMLUnsafe(instance: *runtime.Instance, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_streamPrependHTMLUnsafe) @compileError("ShadowRootImpl declares no call_streamPrependHTMLUnsafe: ShadowRoot.streamPrependHTMLUnsafe is not implemented");
        // [NewObject] - Caller owns the returned object

        return try ShadowRootImpl.call_streamPrependHTMLUnsafe(instance, options);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_setHTMLUnsafe(instance: *runtime.Instance, html: TrustedHTMLOrDOMString, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!void {
        if (comptime !implemented.call_setHTMLUnsafe) @compileError("ShadowRootImpl declares no call_setHTMLUnsafe: ShadowRoot.setHTMLUnsafe is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ShadowRootImpl.call_setHTMLUnsafe(instance, html, options);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_prependHTMLUnsafe(instance: *runtime.Instance, html: TrustedHTMLOrDOMString, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!void {
        if (comptime !implemented.call_prependHTMLUnsafe) @compileError("ShadowRootImpl declares no call_prependHTMLUnsafe: ShadowRoot.prependHTMLUnsafe is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ShadowRootImpl.call_prependHTMLUnsafe(instance, html, options);
    }

    /// Extended attributes: [CEReactions], [NewObject]
    pub fn call_streamHTML(instance: *runtime.Instance, options: webidl.Opt(SetHTMLOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_streamHTML) @compileError("ShadowRootImpl declares no call_streamHTML: ShadowRoot.streamHTML is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        // [NewObject] - Caller owns the returned object

        const result = ShadowRootImpl.call_streamHTML(instance, options) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    /// Extended attributes: [CEReactions]
    pub fn call_appendHTMLUnsafe(instance: *runtime.Instance, html: TrustedHTMLOrDOMString, options: webidl.Opt(SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!void {
        if (comptime !implemented.call_appendHTMLUnsafe) @compileError("ShadowRootImpl declares no call_appendHTMLUnsafe: ShadowRoot.appendHTMLUnsafe is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ShadowRootImpl.call_appendHTMLUnsafe(instance, html, options);
    }

    pub fn call_getHTML(instance: *runtime.Instance, options: webidl.Opt(GetHTMLOptions)) anyerror!runtime.DOMString {
        if (comptime !implemented.call_getHTML) @compileError("ShadowRootImpl declares no call_getHTML: ShadowRoot.getHTML is not implemented");

        return try ShadowRootImpl.call_getHTML(instance, options);
    }

    pub const call_getAnimations = mixins.DocumentOrShadowRoot.call_getAnimations;

    /// Extended attributes: [CEReactions]
    pub fn call_appendHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(SetHTMLOptions)) anyerror!void {
        if (comptime !implemented.call_appendHTML) @compileError("ShadowRootImpl declares no call_appendHTML: ShadowRoot.appendHTML is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ShadowRootImpl.call_appendHTML(instance, html, options);
    }

    /// Extended attributes: [NewObject]
    pub fn call_streamPrependHTML(instance: *runtime.Instance, options: webidl.Opt(SetHTMLOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_streamPrependHTML) @compileError("ShadowRootImpl declares no call_streamPrependHTML: ShadowRoot.streamPrependHTML is not implemented");
        // [NewObject] - Caller owns the returned object

        return try ShadowRootImpl.call_streamPrependHTML(instance, options);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_prependHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(SetHTMLOptions)) anyerror!void {
        if (comptime !implemented.call_prependHTML) @compileError("ShadowRootImpl declares no call_prependHTML: ShadowRoot.prependHTML is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try ShadowRootImpl.call_prependHTML(instance, html, options);
    }

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_innerHTML", 0b1 },
    };

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onslotchange"};

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "call_elementFromPoint", 0b11 },
        .{ "call_elementsFromPoint", 0b11 },
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_streamAppendHTMLUnsafe",
        "call_streamHTMLUnsafe",
        "call_streamAppendHTML",
        "call_streamPrependHTMLUnsafe",
        "call_streamHTML",
        "call_streamPrependHTML",
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_innerHTML",
        "call_setHTML",
        "call_streamHTMLUnsafe",
        "call_setHTMLUnsafe",
        "call_prependHTMLUnsafe",
        "call_streamHTML",
        "call_appendHTMLUnsafe",
        "call_appendHTML",
        "call_prependHTML",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_mode = @hasDecl(ShadowRootImpl, "get_mode"),
        .get_delegatesFocus = @hasDecl(ShadowRootImpl, "get_delegatesFocus"),
        .get_serializable = @hasDecl(ShadowRootImpl, "get_serializable"),
        .get_slotAssignment = @hasDecl(ShadowRootImpl, "get_slotAssignment"),
        .get_clonable = @hasDecl(ShadowRootImpl, "get_clonable"),
        .get_host = @hasDecl(ShadowRootImpl, "get_host"),
        .get_onslotchange = true,
        .set_onslotchange = true,
        .get_innerHTML = @hasDecl(ShadowRootImpl, "get_innerHTML"),
        .set_innerHTML = @hasDecl(ShadowRootImpl, "set_innerHTML"),
        .get_customElementRegistry = mixins.DocumentOrShadowRoot.implemented.get_customElementRegistry,
        .get_styleSheets = mixins.DocumentOrShadowRoot.implemented.get_styleSheets,
        .get_adoptedStyleSheets = mixins.DocumentOrShadowRoot.implemented.get_adoptedStyleSheets,
        .set_adoptedStyleSheets = mixins.DocumentOrShadowRoot.implemented.set_adoptedStyleSheets,
        .get_fullscreenElement = mixins.DocumentOrShadowRoot.implemented.get_fullscreenElement,
        .set_fullscreenElement = mixins.DocumentOrShadowRoot.implemented.set_fullscreenElement,
        .get_activeElement = mixins.DocumentOrShadowRoot.implemented.get_activeElement,
        .get_pictureInPictureElement = mixins.DocumentOrShadowRoot.implemented.get_pictureInPictureElement,
        .get_pointerLockElement = mixins.DocumentOrShadowRoot.implemented.get_pointerLockElement,
        .call_streamAppendHTMLUnsafe = @hasDecl(ShadowRootImpl, "call_streamAppendHTMLUnsafe"),
        .call_elementFromPoint = @hasDecl(ShadowRootImpl, "call_elementFromPoint"),
        .call_setHTML = @hasDecl(ShadowRootImpl, "call_setHTML"),
        .call_elementsFromPoint = @hasDecl(ShadowRootImpl, "call_elementsFromPoint"),
        .call_streamHTMLUnsafe = @hasDecl(ShadowRootImpl, "call_streamHTMLUnsafe"),
        .call_streamAppendHTML = @hasDecl(ShadowRootImpl, "call_streamAppendHTML"),
        .call_streamPrependHTMLUnsafe = @hasDecl(ShadowRootImpl, "call_streamPrependHTMLUnsafe"),
        .call_setHTMLUnsafe = @hasDecl(ShadowRootImpl, "call_setHTMLUnsafe"),
        .call_prependHTMLUnsafe = @hasDecl(ShadowRootImpl, "call_prependHTMLUnsafe"),
        .call_streamHTML = @hasDecl(ShadowRootImpl, "call_streamHTML"),
        .call_appendHTMLUnsafe = @hasDecl(ShadowRootImpl, "call_appendHTMLUnsafe"),
        .call_getHTML = @hasDecl(ShadowRootImpl, "call_getHTML"),
        .call_getAnimations = mixins.DocumentOrShadowRoot.implemented.call_getAnimations,
        .call_appendHTML = @hasDecl(ShadowRootImpl, "call_appendHTML"),
        .call_streamPrependHTML = @hasDecl(ShadowRootImpl, "call_streamPrependHTML"),
        .call_prependHTML = @hasDecl(ShadowRootImpl, "call_prependHTML"),
    };
};
