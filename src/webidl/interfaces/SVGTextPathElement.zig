//! Generated from: SVG.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGTextPathElementImpl = @import("impls").SVGTextPathElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGTextContentElement = @import("interfaces").SVGTextContentElement;
const SVGURIReference = @import("mixins").SVGURIReference;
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
const SVGRect = @import("interfaces").SVGRect;
const CSSStyleProperties = @import("interfaces").CSSStyleProperties;
const WritableStream = @import("interfaces").WritableStream;
const CSSPseudoElement = @import("interfaces").CSSPseudoElement;
const SVGStringList = @import("interfaces").SVGStringList;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const Node = @import("interfaces").Node;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const Range = @import("interfaces").Range;
const Animation = @import("interfaces").Animation;
const Event = @import("interfaces").Event;
const FocusOptions = @import("dictionaries").FocusOptions;
const SVGBoundingBoxOptions = @import("dictionaries").SVGBoundingBoxOptions;
const TrustedTypeOrDOMString = @import("typedefs").TrustedTypeOrDOMString;
const SVGAnimatedTransformList = @import("interfaces").SVGAnimatedTransformList;
const DOMRectList = @import("interfaces").DOMRectList;
const DOMString = @import("typedefs").DOMString;
const Document = @import("interfaces").Document;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const GetHTMLOptions = @import("dictionaries").GetHTMLOptions;
const OnErrorEventHandler = @import("typedefs").OnErrorEventHandler;
const ScrollToOptions = @import("dictionaries").ScrollToOptions;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const SVGMatrix = @import("interfaces").SVGMatrix;
const SVGAnimatedEnumeration = @import("interfaces").SVGAnimatedEnumeration;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const DOMTokenList = @import("interfaces").DOMTokenList;
const SVGPoint = @import("interfaces").SVGPoint;
const ScrollResult = @import("dictionaries").ScrollResult;
const DOMRect = @import("interfaces").DOMRect;
const ViewTransition = @import("interfaces").ViewTransition;
const SpatialNavigationSearchOptions = @import("dictionaries").SpatialNavigationSearchOptions;
const GetAnimationsOptions = @import("dictionaries").GetAnimationsOptions;
const SVGAnimatedString = @import("interfaces").SVGAnimatedString;
const EventHandler = @import("typedefs").EventHandler;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;
const SVGAnimatedLength = @import("interfaces").SVGAnimatedLength;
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
const SVGSVGElement = @import("interfaces").SVGSVGElement;
const SVGElement = @import("interfaces").SVGElement;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const SVGTextPathElement = struct {
    pub const Meta = struct {
        pub const name = "SVGTextPathElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = SVGTextContentElement.State;
        pub const ParentInterface = SVGTextContentElement;
        pub const MixinTypes = &.{
            SVGURIReference,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SVGTextPathElement", implemented, .{
            .{ "startOffset", "get_startOffset", null },
            .{ "method", "get_method", null },
            .{ "spacing", "get_spacing", null },
            .{ "side", "get_side", null },
            .{ "href", "get_href", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "startOffset",
            "method",
            "spacing",
            "side",
            "href",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "TEXTPATH_METHODTYPE_UNKNOWN", "get_TEXTPATH_METHODTYPE_UNKNOWN" },
            .{ "TEXTPATH_METHODTYPE_ALIGN", "get_TEXTPATH_METHODTYPE_ALIGN" },
            .{ "TEXTPATH_METHODTYPE_STRETCH", "get_TEXTPATH_METHODTYPE_STRETCH" },
            .{ "TEXTPATH_SPACINGTYPE_UNKNOWN", "get_TEXTPATH_SPACINGTYPE_UNKNOWN" },
            .{ "TEXTPATH_SPACINGTYPE_AUTO", "get_TEXTPATH_SPACINGTYPE_AUTO" },
            .{ "TEXTPATH_SPACINGTYPE_EXACT", "get_TEXTPATH_SPACINGTYPE_EXACT" },
            .{ "TEXTPATH_SIDETYPE_UNKNOWN", "get_TEXTPATH_SIDETYPE_UNKNOWN" },
            .{ "TEXTPATH_SIDETYPE_LEFT", "get_TEXTPATH_SIDETYPE_LEFT" },
            .{ "TEXTPATH_SIDETYPE_RIGHT", "get_TEXTPATH_SIDETYPE_RIGHT" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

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
            "streamBeforeHTML",
            "streamAfterHTML",
            "streamReplaceWithHTML",
            "streamBeforeHTMLUnsafe",
            "streamAfterHTMLUnsafe",
            "streamReplaceWithHTMLUnsafe",
            "beforeHTML",
            "afterHTML",
            "replaceWithHTML",
            "beforeHTMLUnsafe",
            "afterHTMLUnsafe",
            "replaceWithHTMLUnsafe",
            "before",
            "after",
            "replaceWith",
            "remove",
            "ariaNotify",
            "animate",
            "getAnimations",
            "focus",
            "blur",
            "getBBox",
            "getCTM",
            "getScreenCTM",
            "getNumberOfChars",
            "getComputedTextLength",
            "getSubStringLength",
            "getStartPositionOfChar",
            "getEndPositionOfChar",
            "getExtentOfChar",
            "getRotationOfChar",
            "getCharNumAtPosition",
            "selectSubString",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SVGTextPathElement", implemented, .{
            .{ "startOffset", "get_startOffset", null },
            .{ "method", "get_method", null },
            .{ "spacing", "get_spacing", null },
            .{ "side", "get_side", null },
            .{ "href", "get_href", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGTextPathElement", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_startOffset: ?*runtime.Instance = null,
            cached_method: ?*runtime.Instance = null,
            cached_spacing: ?*runtime.Instance = null,
            cached_side: ?*runtime.Instance = null,
            cached_href: ?*runtime.Instance = null,
            _internal: ?*SVGTextPathElementImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short TEXTPATH_METHODTYPE_UNKNOWN = 0;
    pub fn get_TEXTPATH_METHODTYPE_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short TEXTPATH_METHODTYPE_ALIGN = 1;
    pub fn get_TEXTPATH_METHODTYPE_ALIGN() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short TEXTPATH_METHODTYPE_STRETCH = 2;
    pub fn get_TEXTPATH_METHODTYPE_STRETCH() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short TEXTPATH_SPACINGTYPE_UNKNOWN = 0;
    pub fn get_TEXTPATH_SPACINGTYPE_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short TEXTPATH_SPACINGTYPE_AUTO = 1;
    pub fn get_TEXTPATH_SPACINGTYPE_AUTO() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short TEXTPATH_SPACINGTYPE_EXACT = 2;
    pub fn get_TEXTPATH_SPACINGTYPE_EXACT() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short TEXTPATH_SIDETYPE_UNKNOWN = 0;
    pub fn get_TEXTPATH_SIDETYPE_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short TEXTPATH_SIDETYPE_LEFT = 1;
    pub fn get_TEXTPATH_SIDETYPE_LEFT() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short TEXTPATH_SIDETYPE_RIGHT = 2;
    pub fn get_TEXTPATH_SIDETYPE_RIGHT() u16 {
        return 2;
    }

    const delegates = .{
        .get_TEXTPATH_METHODTYPE_ALIGN = &get_TEXTPATH_METHODTYPE_ALIGN,
        .get_TEXTPATH_METHODTYPE_STRETCH = &get_TEXTPATH_METHODTYPE_STRETCH,
        .get_TEXTPATH_METHODTYPE_UNKNOWN = &get_TEXTPATH_METHODTYPE_UNKNOWN,
        .get_TEXTPATH_SIDETYPE_LEFT = &get_TEXTPATH_SIDETYPE_LEFT,
        .get_TEXTPATH_SIDETYPE_RIGHT = &get_TEXTPATH_SIDETYPE_RIGHT,
        .get_TEXTPATH_SIDETYPE_UNKNOWN = &get_TEXTPATH_SIDETYPE_UNKNOWN,
        .get_TEXTPATH_SPACINGTYPE_AUTO = &get_TEXTPATH_SPACINGTYPE_AUTO,
        .get_TEXTPATH_SPACINGTYPE_EXACT = &get_TEXTPATH_SPACINGTYPE_EXACT,
        .get_TEXTPATH_SPACINGTYPE_UNKNOWN = &get_TEXTPATH_SPACINGTYPE_UNKNOWN,
        .get_href = if (implemented.get_href) &get_href else null,
        .get_method = if (implemented.get_method) &get_method else null,
        .get_side = if (implemented.get_side) &get_side else null,
        .get_spacing = if (implemented.get_spacing) &get_spacing else null,
        .get_startOffset = if (implemented.get_startOffset) &get_startOffset else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGTextPathElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGTextPathElementImpl, "init") and @hasDecl(SVGTextPathElementImpl, "initOwn")) @compileError("SVGTextPathElementImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGTextPathElementImpl, "init")) return SVGTextPathElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SVGTextPathElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SVGTextPathElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGTextPathElementImpl, "init")) return false;
        if (comptime @hasDecl(SVGTextPathElementImpl, "construction_args")) {
            inline for (SVGTextPathElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGTextPathElementImpl, "deinit") and @hasDecl(SVGTextPathElementImpl, "deinitOwn")) @compileError("SVGTextPathElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(SVGTextPathElementImpl, "deinit")) return SVGTextPathElementImpl.deinit(instance);
        if (comptime @hasDecl(SVGTextPathElementImpl, "deinitOwn")) SVGTextPathElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGTextPathElement")) {
            if (comptime @hasDecl(impls.SVGTextPathElement, "installHooks")) impls.SVGTextPathElement.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_startOffset(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_startOffset) @compileError("SVGTextPathElementImpl declares no get_startOffset: SVGTextPathElement.startOffset is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_startOffset) |cached| {
            return cached;
        }
        const value = try SVGTextPathElementImpl.get_startOffset(instance);
        try @import("dom").same_object_cache.made(instance, value, "startOffset", .per_miss);
        state.own.cached_startOffset = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_method(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_method) @compileError("SVGTextPathElementImpl declares no get_method: SVGTextPathElement.method is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_method) |cached| {
            return cached;
        }
        const value = try SVGTextPathElementImpl.get_method(instance);
        try @import("dom").same_object_cache.made(instance, value, "method", .per_miss);
        state.own.cached_method = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_spacing(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_spacing) @compileError("SVGTextPathElementImpl declares no get_spacing: SVGTextPathElement.spacing is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_spacing) |cached| {
            return cached;
        }
        const value = try SVGTextPathElementImpl.get_spacing(instance);
        try @import("dom").same_object_cache.made(instance, value, "spacing", .per_miss);
        state.own.cached_spacing = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_side(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_side) @compileError("SVGTextPathElementImpl declares no get_side: SVGTextPathElement.side is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_side) |cached| {
            return cached;
        }
        const value = try SVGTextPathElementImpl.get_side(instance);
        try @import("dom").same_object_cache.made(instance, value, "side", .per_miss);
        state.own.cached_side = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_href(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_href) |cached| {
            return cached;
        }
        const value = try mixins.SVGURIReference.get_href(instance);
        try @import("dom").same_object_cache.made(instance, value, "href", .per_miss);
        state.own.cached_href = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_startOffset = @hasDecl(SVGTextPathElementImpl, "get_startOffset"),
        .get_method = @hasDecl(SVGTextPathElementImpl, "get_method"),
        .get_spacing = @hasDecl(SVGTextPathElementImpl, "get_spacing"),
        .get_side = @hasDecl(SVGTextPathElementImpl, "get_side"),
        .get_href = mixins.SVGURIReference.implemented.get_href,
    };
};
