//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HTMLTableElementImpl = @import("impls").HTMLTableElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HTMLElement = @import("interfaces").HTMLElement;
const DOMStringMap = @import("interfaces").DOMStringMap;
const CSSOMString = @import("typedefs").CSSOMString;
const HTMLCollection = @import("interfaces").HTMLCollection;
const ViewTransitionUpdateCallbackOrStartViewTransitionOptions = @import("typedefs").ViewTransitionUpdateCallbackOrStartViewTransitionOptions;
const GeometryNode = @import("typedefs").GeometryNode;
const NamedNodeMap = @import("interfaces").NamedNodeMap;
const DOMPointInit = @import("dictionaries").DOMPointInit;
const USVString = @import("typedefs").USVString;
const Element = @import("interfaces").Element;
const CheckVisibilityOptions = @import("dictionaries").CheckVisibilityOptions;
const BoxQuadOptions = @import("dictionaries").BoxQuadOptions;
const FocusableAreasOption = @import("dictionaries").FocusableAreasOption;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const EventListener = @import("interfaces").EventListener;
const BooleanOrUnrestrictedDoubleOrDOMString = @import("typedefs").BooleanOrUnrestrictedDoubleOrDOMString;
const CSSStyleProperties = @import("interfaces").CSSStyleProperties;
const WritableStream = @import("interfaces").WritableStream;
const CSSPseudoElement = @import("interfaces").CSSPseudoElement;
const ShowPopoverOptions = @import("dictionaries").ShowPopoverOptions;
const HTMLTableSectionElement = @import("interfaces").HTMLTableSectionElement;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const Node = @import("interfaces").Node;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const Range = @import("interfaces").Range;
const Animation = @import("interfaces").Animation;
const Event = @import("interfaces").Event;
const FocusOptions = @import("dictionaries").FocusOptions;
const TogglePopoverOptionsOrBoolean = @import("typedefs").TogglePopoverOptionsOrBoolean;
const TrustedTypeOrDOMString = @import("typedefs").TrustedTypeOrDOMString;
const DOMRectList = @import("interfaces").DOMRectList;
const DOMString = @import("typedefs").DOMString;
const Document = @import("interfaces").Document;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const HTMLTableCaptionElement = @import("interfaces").HTMLTableCaptionElement;
const GetHTMLOptions = @import("dictionaries").GetHTMLOptions;
const ScrollToOptions = @import("dictionaries").ScrollToOptions;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const OnErrorEventHandler = @import("typedefs").OnErrorEventHandler;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const DOMTokenList = @import("interfaces").DOMTokenList;
const EditContext = @import("interfaces").EditContext;
const ScrollResult = @import("dictionaries").ScrollResult;
const HTMLTableRowElement = @import("interfaces").HTMLTableRowElement;
const DOMRect = @import("interfaces").DOMRect;
const ElementInternals = @import("interfaces").ElementInternals;
const ViewTransition = @import("interfaces").ViewTransition;
const SpatialNavigationSearchOptions = @import("dictionaries").SpatialNavigationSearchOptions;
const GetAnimationsOptions = @import("dictionaries").GetAnimationsOptions;
const EventHandler = @import("typedefs").EventHandler;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;
const UnrestrictedDoubleOrKeyframeAnimationOptions = @import("typedefs").UnrestrictedDoubleOrKeyframeAnimationOptions;
const SpatialNavigationDirection = @import("enums").SpatialNavigationDirection;
const StylePropertyMap = @import("interfaces").StylePropertyMap;
const ShadowRoot = @import("interfaces").ShadowRoot;
const Attr = @import("interfaces").Attr;
const TrustedHTML = @import("interfaces").TrustedHTML;
const DOMQuadInit = @import("dictionaries").DOMQuadInit;
const NodeList = @import("interfaces").NodeList;
const FullscreenOptions = @import("dictionaries").FullscreenOptions;
const AriaNotificationOptions = @import("dictionaries").AriaNotificationOptions;
const Observable = @import("interfaces").Observable;
const DOMPoint = @import("interfaces").DOMPoint;
const BooleanOrScrollIntoViewOptions = @import("typedefs").BooleanOrScrollIntoViewOptions;
const PointerLockOptions = @import("dictionaries").PointerLockOptions;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const ShadowRootInit = @import("dictionaries").ShadowRootInit;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const HTMLTableElement = struct {
    pub const Meta = struct {
        pub const name = "HTMLTableElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = HTMLElement.State;
        pub const ParentInterface = HTMLElement;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties
        pub const properties = .{
            .{ "caption", "get_caption", "set_caption" },
            .{ "tHead", "get_tHead", "set_tHead" },
            .{ "tFoot", "get_tFoot", "set_tFoot" },
            .{ "tBodies", "get_tBodies", null },
            .{ "rows", "get_rows", null },
            .{ "align", "get_align", "set_align" },
            .{ "border", "get_border", "set_border" },
            .{ "frame", "get_frame", "set_frame" },
            .{ "rules", "get_rules", "set_rules" },
            .{ "summary", "get_summary", "set_summary" },
            .{ "width", "get_width", "set_width" },
            .{ "bgColor", "get_bgColor", "set_bgColor" },
            .{ "cellPadding", "get_cellPadding", "set_cellPadding" },
            .{ "cellSpacing", "get_cellSpacing", "set_cellSpacing" },
        };

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "tBodies",
            "rows",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods
        pub const methods = .{
            .{ "createCaption", "call_createCaption", 0 },
            .{ "deleteCaption", "call_deleteCaption", 0 },
            .{ "createTHead", "call_createTHead", 0 },
            .{ "deleteTHead", "call_deleteTHead", 0 },
            .{ "createTFoot", "call_createTFoot", 0 },
            .{ "deleteTFoot", "call_deleteTFoot", 0 },
            .{ "createTBody", "call_createTBody", 0 },
            .{ "insertRow", "call_insertRow", 0 },
            .{ "deleteRow", "call_deleteRow", 1 },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "createCaption",
            "deleteCaption",
            "createTHead",
            "deleteTHead",
            "createTFoot",
            "deleteTFoot",
            "createTBody",
            "insertRow",
            "deleteRow",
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
            "hasAttributes",
            "getAttributeNames",
            "getAttribute",
            "getAttributeNS",
            "setAttribute",
            "setAttributeNS",
            "removeAttribute",
            "removeAttributeNS",
            "toggleAttribute",
            "hasAttribute",
            "hasAttributeNS",
            "getAttributeNode",
            "getAttributeNodeNS",
            "setAttributeNode",
            "setAttributeNodeNS",
            "removeAttributeNode",
            "attachShadow",
            "closest",
            "matches",
            "webkitMatchesSelector",
            "getElementsByTagName",
            "getElementsByTagNameNS",
            "getElementsByClassName",
            "insertAdjacentElement",
            "insertAdjacentText",
            "getSpatialNavigationContainer",
            "focusableAreas",
            "spatialNavigationSearch",
            "pseudo",
            "computedStyleMap",
            "startViewTransition",
            "getClientRects",
            "getBoundingClientRect",
            "checkVisibility",
            "scrollIntoView",
            "scroll",
            "scroll",
            "scrollTo",
            "scrollTo",
            "scrollBy",
            "scrollBy",
            "requestFullscreen",
            "appendHTML",
            "prependHTML",
            "streamHTML",
            "streamAppendHTML",
            "streamPrependHTML",
            "appendHTMLUnsafe",
            "prependHTMLUnsafe",
            "streamHTMLUnsafe",
            "streamAppendHTMLUnsafe",
            "streamPrependHTMLUnsafe",
            "setHTML",
            "setHTMLUnsafe",
            "getHTML",
            "insertAdjacentHTML",
            "setPointerCapture",
            "releasePointerCapture",
            "hasPointerCapture",
            "requestPointerLock",
            "getRegionFlowRanges",
            "getBoxQuads",
            "convertQuadFromNode",
            "convertRectFromNode",
            "convertPointFromNode",
            "prepend",
            "append",
            "replaceChildren",
            "moveBefore",
            "querySelector",
            "querySelectorAll",
            "beforeHTML",
            "afterHTML",
            "replaceWithHTML",
            "streamBeforeHTML",
            "streamAfterHTML",
            "streamReplaceWithHTML",
            "beforeHTMLUnsafe",
            "afterHTMLUnsafe",
            "replaceWithHTMLUnsafe",
            "streamBeforeHTMLUnsafe",
            "streamAfterHTMLUnsafe",
            "streamReplaceWithHTMLUnsafe",
            "before",
            "after",
            "replaceWith",
            "remove",
            "ariaNotify",
            "animate",
            "getAnimations",
            "click",
            "attachInternals",
            "showPopover",
            "hidePopover",
            "togglePopover",
            "focus",
            "blur",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = .{
            .{ "caption", "get_caption", "set_caption" },
            .{ "tHead", "get_tHead", "set_tHead" },
            .{ "tFoot", "get_tFoot", "set_tFoot" },
            .{ "tBodies", "get_tBodies", null },
            .{ "rows", "get_rows", null },
            .{ "align", "get_align", "set_align" },
            .{ "border", "get_border", "set_border" },
            .{ "frame", "get_frame", "set_frame" },
            .{ "rules", "get_rules", "set_rules" },
            .{ "summary", "get_summary", "set_summary" },
            .{ "width", "get_width", "set_width" },
            .{ "bgColor", "get_bgColor", "set_bgColor" },
            .{ "cellPadding", "get_cellPadding", "set_cellPadding" },
            .{ "cellSpacing", "get_cellSpacing", "set_cellSpacing" },
        };

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = .{};

        pub const has_constructor = true;
    };

    /// HTML 3.2.3 [HTMLConstructor]: the constructor's steps are HTML's "HTML
    /// element constructors" - the binding runs them with
    /// engine.HostHooks.htmlConstructor.
    pub const html_constructor = true;

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_tBodies: ?*runtime.Instance = null,
            cached_rows: ?*runtime.Instance = null,
            _internal: ?*HTMLTableElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_align = &get_align,
        .get_bgColor = &get_bgColor,
        .get_border = &get_border,
        .get_caption = &get_caption,
        .get_cellPadding = &get_cellPadding,
        .get_cellSpacing = &get_cellSpacing,
        .get_frame = &get_frame,
        .get_rows = &get_rows,
        .get_rules = &get_rules,
        .get_summary = &get_summary,
        .get_tBodies = &get_tBodies,
        .get_tFoot = &get_tFoot,
        .get_tHead = &get_tHead,
        .get_width = &get_width,

        .set_align = &set_align,
        .set_bgColor = &set_bgColor,
        .set_border = &set_border,
        .set_caption = &set_caption,
        .set_cellPadding = &set_cellPadding,
        .set_cellSpacing = &set_cellSpacing,
        .set_frame = &set_frame,
        .set_rules = &set_rules,
        .set_summary = &set_summary,
        .set_tFoot = &set_tFoot,
        .set_tHead = &set_tHead,
        .set_width = &set_width,

        .call_createCaption = &call_createCaption,
        .call_createTBody = &call_createTBody,
        .call_createTFoot = &call_createTFoot,
        .call_createTHead = &call_createTHead,
        .call_deleteCaption = &call_deleteCaption,
        .call_deleteRow = &call_deleteRow,
        .call_deleteTFoot = &call_deleteTFoot,
        .call_deleteTHead = &call_deleteTHead,
        .call_insertRow = &call_insertRow,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HTMLTableElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HTMLTableElementImpl, "init") and @hasDecl(HTMLTableElementImpl, "initOwn")) @compileError("HTMLTableElementImpl defines both init and initOwn");
        if (comptime @hasDecl(HTMLTableElementImpl, "init")) return HTMLTableElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HTMLTableElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HTMLTableElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HTMLTableElementImpl, "init")) return false;
        if (comptime @hasDecl(HTMLTableElementImpl, "construction_args")) {
            inline for (HTMLTableElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HTMLTableElementImpl, "deinit") and @hasDecl(HTMLTableElementImpl, "deinitOwn")) @compileError("HTMLTableElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(HTMLTableElementImpl, "deinit")) return HTMLTableElementImpl.deinit(instance);
        if (comptime @hasDecl(HTMLTableElementImpl, "deinitOwn")) HTMLTableElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HTMLTableElement")) {
            if (comptime @hasDecl(impls.HTMLTableElement, "installHooks")) impls.HTMLTableElement.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(HTMLTableElementImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try HTMLTableElementImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try HTMLTableElementImpl.call_constructor(ctx);
        }
    }

    /// Extended attributes: [CEReactions]
    pub fn get_caption(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        return try HTMLTableElementImpl.get_caption(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_caption(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLTableElementImpl.set_caption(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_tHead(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        return try HTMLTableElementImpl.get_tHead(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_tHead(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLTableElementImpl.set_tHead(instance, value);
    }

    /// Extended attributes: [CEReactions]
    pub fn get_tFoot(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        return try HTMLTableElementImpl.get_tFoot(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn set_tFoot(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        try HTMLTableElementImpl.set_tFoot(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_tBodies(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_tBodies) |cached| {
            return cached;
        }
        const value = try HTMLTableElementImpl.get_tBodies(instance);
        state.own.cached_tBodies = value;
        @import("dom").same_object_cache.made(instance, value, "tBodies");
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_rows(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_rows) |cached| {
            return cached;
        }
        const value = try HTMLTableElementImpl.get_rows(instance);
        state.own.cached_rows = value;
        @import("dom").same_object_cache.made(instance, value, "rows");
        return value;
    }

    const reflection = @import("dom").reflection;

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_align(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableElementImpl, "get_align")) return try HTMLTableElementImpl.get_align(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "align" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_align(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableElementImpl, "set_align")) return try HTMLTableElementImpl.set_align(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "align" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_border(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableElementImpl, "get_border")) return try HTMLTableElementImpl.get_border(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "border" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_border(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableElementImpl, "set_border")) return try HTMLTableElementImpl.set_border(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "border" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_frame(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableElementImpl, "get_frame")) return try HTMLTableElementImpl.get_frame(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "frame" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_frame(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableElementImpl, "set_frame")) return try HTMLTableElementImpl.set_frame(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "frame" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_rules(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableElementImpl, "get_rules")) return try HTMLTableElementImpl.get_rules(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "rules" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_rules(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableElementImpl, "set_rules")) return try HTMLTableElementImpl.set_rules(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "rules" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_summary(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableElementImpl, "get_summary")) return try HTMLTableElementImpl.get_summary(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "summary" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_summary(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableElementImpl, "set_summary")) return try HTMLTableElementImpl.set_summary(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "summary" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn get_width(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableElementImpl, "get_width")) return try HTMLTableElementImpl.get_width(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "width" });
    }

    /// Extended attributes: [CEReactions], [Reflect]
    pub fn set_width(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableElementImpl, "set_width")) return try HTMLTableElementImpl.set_width(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "width" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn get_bgColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableElementImpl, "get_bgColor")) return try HTMLTableElementImpl.get_bgColor(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "bgcolor" });
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn set_bgColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableElementImpl, "set_bgColor")) return try HTMLTableElementImpl.set_bgColor(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "bgcolor" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn get_cellPadding(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableElementImpl, "get_cellPadding")) return try HTMLTableElementImpl.get_cellPadding(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "cellpadding" });
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn set_cellPadding(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableElementImpl, "set_cellPadding")) return try HTMLTableElementImpl.set_cellPadding(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "cellpadding" }, value);
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn get_cellSpacing(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime @hasDecl(HTMLTableElementImpl, "get_cellSpacing")) return try HTMLTableElementImpl.get_cellSpacing(instance);
        return try reflection.get(runtime.DOMString, instance, .{ .name = "cellspacing" });
    }

    /// Extended attributes: [CEReactions], [Reflect], [LegacyNullToEmptyString]
    pub fn set_cellSpacing(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        if (comptime @hasDecl(HTMLTableElementImpl, "set_cellSpacing")) return try HTMLTableElementImpl.set_cellSpacing(instance, value);
        try reflection.set(runtime.DOMString, instance, .{ .name = "cellspacing" }, value);
    }

    pub fn call_createTFoot(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try HTMLTableElementImpl.call_createTFoot(instance);
    }

    pub fn call_createCaption(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try HTMLTableElementImpl.call_createCaption(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_deleteCaption(instance: *runtime.Instance) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try HTMLTableElementImpl.call_deleteCaption(instance);
    }

    pub fn call_insertRow(instance: *runtime.Instance, index: webidl.Opt(i32)) anyerror!*runtime.Instance {
        return try HTMLTableElementImpl.call_insertRow(instance, index);
    }

    pub fn call_createTBody(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try HTMLTableElementImpl.call_createTBody(instance);
    }

    pub fn call_createTHead(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try HTMLTableElementImpl.call_createTHead(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_deleteRow(instance: *runtime.Instance, index: i32) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try HTMLTableElementImpl.call_deleteRow(instance, index);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_deleteTFoot(instance: *runtime.Instance) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try HTMLTableElementImpl.call_deleteTFoot(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_deleteTHead(instance: *runtime.Instance) anyerror!void {
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try HTMLTableElementImpl.call_deleteTHead(instance);
    }

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_bgColor", 0b1 },
        .{ "set_cellPadding", 0b1 },
        .{ "set_cellSpacing", 0b1 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_caption", 0, "HTMLTableCaptionElement" },
        .{ "set_tHead", 0, "HTMLTableSectionElement" },
        .{ "set_tFoot", 0, "HTMLTableSectionElement" },
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "set_caption",
        "set_tHead",
        "set_tFoot",
        "set_align",
        "set_border",
        "set_frame",
        "set_rules",
        "set_summary",
        "set_width",
        "set_bgColor",
        "set_cellPadding",
        "set_cellSpacing",
        "call_deleteCaption",
        "call_deleteRow",
        "call_deleteTFoot",
        "call_deleteTHead",
    };
};
