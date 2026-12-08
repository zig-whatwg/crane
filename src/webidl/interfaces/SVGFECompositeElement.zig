//! Generated from: filter-effects.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGFECompositeElementImpl = @import("impls").SVGFECompositeElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGElement = @import("interfaces").SVGElement;
const SVGFilterPrimitiveStandardAttributes = @import("mixins").SVGFilterPrimitiveStandardAttributes;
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
const CSSStyleProperties = @import("interfaces").CSSStyleProperties;
const WritableStream = @import("interfaces").WritableStream;
const CSSPseudoElement = @import("interfaces").CSSPseudoElement;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const Node = @import("interfaces").Node;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const Range = @import("interfaces").Range;
const Animation = @import("interfaces").Animation;
const Event = @import("interfaces").Event;
const FocusOptions = @import("dictionaries").FocusOptions;
const TrustedTypeOrDOMString = @import("typedefs").TrustedTypeOrDOMString;
const DOMRectList = @import("interfaces").DOMRectList;
const DOMString = @import("typedefs").DOMString;
const Document = @import("interfaces").Document;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const SVGAnimatedNumber = @import("interfaces").SVGAnimatedNumber;
const GetHTMLOptions = @import("dictionaries").GetHTMLOptions;
const ScrollToOptions = @import("dictionaries").ScrollToOptions;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const OnErrorEventHandler = @import("typedefs").OnErrorEventHandler;
const SVGAnimatedEnumeration = @import("interfaces").SVGAnimatedEnumeration;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const DOMTokenList = @import("interfaces").DOMTokenList;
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
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const SVGFECompositeElement = struct {
    pub const Meta = struct {
        pub const name = "SVGFECompositeElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = SVGElement.State;
        pub const ParentInterface = SVGElement;
        pub const MixinTypes = &.{
            SVGFilterPrimitiveStandardAttributes,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SVGFECompositeElement", implemented, .{
            .{ "in1", "get_in1", null },
            .{ "in2", "get_in2", null },
            .{ "operator", "get_operator", null },
            .{ "k1", "get_k1", null },
            .{ "k2", "get_k2", null },
            .{ "k3", "get_k3", null },
            .{ "k4", "get_k4", null },
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "result", "get_result", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "in1",
            "in2",
            "operator",
            "k1",
            "k2",
            "k3",
            "k4",
            "x",
            "y",
            "width",
            "height",
            "result",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "SVG_FECOMPOSITE_OPERATOR_UNKNOWN", "get_SVG_FECOMPOSITE_OPERATOR_UNKNOWN" },
            .{ "SVG_FECOMPOSITE_OPERATOR_OVER", "get_SVG_FECOMPOSITE_OPERATOR_OVER" },
            .{ "SVG_FECOMPOSITE_OPERATOR_IN", "get_SVG_FECOMPOSITE_OPERATOR_IN" },
            .{ "SVG_FECOMPOSITE_OPERATOR_OUT", "get_SVG_FECOMPOSITE_OPERATOR_OUT" },
            .{ "SVG_FECOMPOSITE_OPERATOR_ATOP", "get_SVG_FECOMPOSITE_OPERATOR_ATOP" },
            .{ "SVG_FECOMPOSITE_OPERATOR_XOR", "get_SVG_FECOMPOSITE_OPERATOR_XOR" },
            .{ "SVG_FECOMPOSITE_OPERATOR_ARITHMETIC", "get_SVG_FECOMPOSITE_OPERATOR_ARITHMETIC" },
            .{ "SVG_FECOMPOSITE_OPERATOR_LIGHTER", "get_SVG_FECOMPOSITE_OPERATOR_LIGHTER" },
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
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SVGFECompositeElement", implemented, .{
            .{ "in1", "get_in1", null },
            .{ "in2", "get_in2", null },
            .{ "operator", "get_operator", null },
            .{ "k1", "get_k1", null },
            .{ "k2", "get_k2", null },
            .{ "k3", "get_k3", null },
            .{ "k4", "get_k4", null },
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "result", "get_result", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGFECompositeElement", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_in1: ?*runtime.Instance = null,
            cached_in2: ?*runtime.Instance = null,
            cached_operator: ?*runtime.Instance = null,
            cached_k1: ?*runtime.Instance = null,
            cached_k2: ?*runtime.Instance = null,
            cached_k3: ?*runtime.Instance = null,
            cached_k4: ?*runtime.Instance = null,
            cached_x: ?*runtime.Instance = null,
            cached_y: ?*runtime.Instance = null,
            cached_width: ?*runtime.Instance = null,
            cached_height: ?*runtime.Instance = null,
            cached_result: ?*runtime.Instance = null,
            _internal: ?*SVGFECompositeElementImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short SVG_FECOMPOSITE_OPERATOR_UNKNOWN = 0;
    pub fn get_SVG_FECOMPOSITE_OPERATOR_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short SVG_FECOMPOSITE_OPERATOR_OVER = 1;
    pub fn get_SVG_FECOMPOSITE_OPERATOR_OVER() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short SVG_FECOMPOSITE_OPERATOR_IN = 2;
    pub fn get_SVG_FECOMPOSITE_OPERATOR_IN() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short SVG_FECOMPOSITE_OPERATOR_OUT = 3;
    pub fn get_SVG_FECOMPOSITE_OPERATOR_OUT() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned short SVG_FECOMPOSITE_OPERATOR_ATOP = 4;
    pub fn get_SVG_FECOMPOSITE_OPERATOR_ATOP() u16 {
        return 4;
    }

    /// WebIDL constant: const unsigned short SVG_FECOMPOSITE_OPERATOR_XOR = 5;
    pub fn get_SVG_FECOMPOSITE_OPERATOR_XOR() u16 {
        return 5;
    }

    /// WebIDL constant: const unsigned short SVG_FECOMPOSITE_OPERATOR_ARITHMETIC = 6;
    pub fn get_SVG_FECOMPOSITE_OPERATOR_ARITHMETIC() u16 {
        return 6;
    }

    /// WebIDL constant: const unsigned short SVG_FECOMPOSITE_OPERATOR_LIGHTER = 7;
    pub fn get_SVG_FECOMPOSITE_OPERATOR_LIGHTER() u16 {
        return 7;
    }

    const delegates = .{
        .get_SVG_FECOMPOSITE_OPERATOR_ARITHMETIC = &get_SVG_FECOMPOSITE_OPERATOR_ARITHMETIC,
        .get_SVG_FECOMPOSITE_OPERATOR_ATOP = &get_SVG_FECOMPOSITE_OPERATOR_ATOP,
        .get_SVG_FECOMPOSITE_OPERATOR_IN = &get_SVG_FECOMPOSITE_OPERATOR_IN,
        .get_SVG_FECOMPOSITE_OPERATOR_LIGHTER = &get_SVG_FECOMPOSITE_OPERATOR_LIGHTER,
        .get_SVG_FECOMPOSITE_OPERATOR_OUT = &get_SVG_FECOMPOSITE_OPERATOR_OUT,
        .get_SVG_FECOMPOSITE_OPERATOR_OVER = &get_SVG_FECOMPOSITE_OPERATOR_OVER,
        .get_SVG_FECOMPOSITE_OPERATOR_UNKNOWN = &get_SVG_FECOMPOSITE_OPERATOR_UNKNOWN,
        .get_SVG_FECOMPOSITE_OPERATOR_XOR = &get_SVG_FECOMPOSITE_OPERATOR_XOR,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_in1 = if (implemented.get_in1) &get_in1 else null,
        .get_in2 = if (implemented.get_in2) &get_in2 else null,
        .get_k1 = if (implemented.get_k1) &get_k1 else null,
        .get_k2 = if (implemented.get_k2) &get_k2 else null,
        .get_k3 = if (implemented.get_k3) &get_k3 else null,
        .get_k4 = if (implemented.get_k4) &get_k4 else null,
        .get_operator = if (implemented.get_operator) &get_operator else null,
        .get_result = if (implemented.get_result) &get_result else null,
        .get_width = if (implemented.get_width) &get_width else null,
        .get_x = if (implemented.get_x) &get_x else null,
        .get_y = if (implemented.get_y) &get_y else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGFECompositeElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGFECompositeElementImpl, "init") and @hasDecl(SVGFECompositeElementImpl, "initOwn")) @compileError("SVGFECompositeElementImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGFECompositeElementImpl, "init")) return SVGFECompositeElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SVGFECompositeElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SVGFECompositeElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGFECompositeElementImpl, "init")) return false;
        if (comptime @hasDecl(SVGFECompositeElementImpl, "construction_args")) {
            inline for (SVGFECompositeElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGFECompositeElementImpl, "deinit") and @hasDecl(SVGFECompositeElementImpl, "deinitOwn")) @compileError("SVGFECompositeElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(SVGFECompositeElementImpl, "deinit")) return SVGFECompositeElementImpl.deinit(instance);
        if (comptime @hasDecl(SVGFECompositeElementImpl, "deinitOwn")) SVGFECompositeElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGFECompositeElement")) {
            if (comptime @hasDecl(impls.SVGFECompositeElement, "installHooks")) impls.SVGFECompositeElement.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_in1(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_in1) @compileError("SVGFECompositeElementImpl declares no get_in1: SVGFECompositeElement.in1 is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_in1) |cached| {
            return cached;
        }
        const value = try SVGFECompositeElementImpl.get_in1(instance);
        try @import("dom").same_object_cache.made(instance, value, "in1", .per_miss);
        state.own.cached_in1 = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_in2(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_in2) @compileError("SVGFECompositeElementImpl declares no get_in2: SVGFECompositeElement.in2 is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_in2) |cached| {
            return cached;
        }
        const value = try SVGFECompositeElementImpl.get_in2(instance);
        try @import("dom").same_object_cache.made(instance, value, "in2", .per_miss);
        state.own.cached_in2 = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_operator(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_operator) @compileError("SVGFECompositeElementImpl declares no get_operator: SVGFECompositeElement.operator is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_operator) |cached| {
            return cached;
        }
        const value = try SVGFECompositeElementImpl.get_operator(instance);
        try @import("dom").same_object_cache.made(instance, value, "operator", .per_miss);
        state.own.cached_operator = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_k1(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_k1) @compileError("SVGFECompositeElementImpl declares no get_k1: SVGFECompositeElement.k1 is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_k1) |cached| {
            return cached;
        }
        const value = try SVGFECompositeElementImpl.get_k1(instance);
        try @import("dom").same_object_cache.made(instance, value, "k1", .per_miss);
        state.own.cached_k1 = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_k2(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_k2) @compileError("SVGFECompositeElementImpl declares no get_k2: SVGFECompositeElement.k2 is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_k2) |cached| {
            return cached;
        }
        const value = try SVGFECompositeElementImpl.get_k2(instance);
        try @import("dom").same_object_cache.made(instance, value, "k2", .per_miss);
        state.own.cached_k2 = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_k3(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_k3) @compileError("SVGFECompositeElementImpl declares no get_k3: SVGFECompositeElement.k3 is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_k3) |cached| {
            return cached;
        }
        const value = try SVGFECompositeElementImpl.get_k3(instance);
        try @import("dom").same_object_cache.made(instance, value, "k3", .per_miss);
        state.own.cached_k3 = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_k4(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_k4) @compileError("SVGFECompositeElementImpl declares no get_k4: SVGFECompositeElement.k4 is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_k4) |cached| {
            return cached;
        }
        const value = try SVGFECompositeElementImpl.get_k4(instance);
        try @import("dom").same_object_cache.made(instance, value, "k4", .per_miss);
        state.own.cached_k4 = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_x(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_x) |cached| {
            return cached;
        }
        const value = try mixins.SVGFilterPrimitiveStandardAttributes.get_x(instance);
        try @import("dom").same_object_cache.made(instance, value, "x", .per_miss);
        state.own.cached_x = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_y(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_y) |cached| {
            return cached;
        }
        const value = try mixins.SVGFilterPrimitiveStandardAttributes.get_y(instance);
        try @import("dom").same_object_cache.made(instance, value, "y", .per_miss);
        state.own.cached_y = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_width(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_width) |cached| {
            return cached;
        }
        const value = try mixins.SVGFilterPrimitiveStandardAttributes.get_width(instance);
        try @import("dom").same_object_cache.made(instance, value, "width", .per_miss);
        state.own.cached_width = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_height(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_height) |cached| {
            return cached;
        }
        const value = try mixins.SVGFilterPrimitiveStandardAttributes.get_height(instance);
        try @import("dom").same_object_cache.made(instance, value, "height", .per_miss);
        state.own.cached_height = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_result(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_result) |cached| {
            return cached;
        }
        const value = try mixins.SVGFilterPrimitiveStandardAttributes.get_result(instance);
        try @import("dom").same_object_cache.made(instance, value, "result", .per_miss);
        state.own.cached_result = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_in1 = @hasDecl(SVGFECompositeElementImpl, "get_in1"),
        .get_in2 = @hasDecl(SVGFECompositeElementImpl, "get_in2"),
        .get_operator = @hasDecl(SVGFECompositeElementImpl, "get_operator"),
        .get_k1 = @hasDecl(SVGFECompositeElementImpl, "get_k1"),
        .get_k2 = @hasDecl(SVGFECompositeElementImpl, "get_k2"),
        .get_k3 = @hasDecl(SVGFECompositeElementImpl, "get_k3"),
        .get_k4 = @hasDecl(SVGFECompositeElementImpl, "get_k4"),
        .get_x = mixins.SVGFilterPrimitiveStandardAttributes.implemented.get_x,
        .get_y = mixins.SVGFilterPrimitiveStandardAttributes.implemented.get_y,
        .get_width = mixins.SVGFilterPrimitiveStandardAttributes.implemented.get_width,
        .get_height = mixins.SVGFilterPrimitiveStandardAttributes.implemented.get_height,
        .get_result = mixins.SVGFilterPrimitiveStandardAttributes.implemented.get_result,
    };
};
