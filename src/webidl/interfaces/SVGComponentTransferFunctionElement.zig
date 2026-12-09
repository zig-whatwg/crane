//! Generated from: filter-effects.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGComponentTransferFunctionElementImpl = @import("impls").SVGComponentTransferFunctionElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGElement = @import("interfaces").SVGElement;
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
const EventHandler = @import("typedefs").EventHandler;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;
const SVGAnimatedString = @import("interfaces").SVGAnimatedString;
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
const SVGAnimatedNumberList = @import("interfaces").SVGAnimatedNumberList;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const ShadowRootInit = @import("dictionaries").ShadowRootInit;
const SVGSVGElement = @import("interfaces").SVGSVGElement;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const SVGComponentTransferFunctionElement = struct {
    pub const Meta = struct {
        pub const name = "SVGComponentTransferFunctionElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = SVGElement.State;
        pub const ParentInterface = SVGElement;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SVGComponentTransferFunctionElement", implemented, .{
            .{ "type", "get_type", null },
            .{ "tableValues", "get_tableValues", null },
            .{ "slope", "get_slope", null },
            .{ "intercept", "get_intercept", null },
            .{ "amplitude", "get_amplitude", null },
            .{ "exponent", "get_exponent", null },
            .{ "offset", "get_offset", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "type",
            "tableValues",
            "slope",
            "intercept",
            "amplitude",
            "exponent",
            "offset",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "SVG_FECOMPONENTTRANSFER_TYPE_UNKNOWN", "get_SVG_FECOMPONENTTRANSFER_TYPE_UNKNOWN" },
            .{ "SVG_FECOMPONENTTRANSFER_TYPE_IDENTITY", "get_SVG_FECOMPONENTTRANSFER_TYPE_IDENTITY" },
            .{ "SVG_FECOMPONENTTRANSFER_TYPE_TABLE", "get_SVG_FECOMPONENTTRANSFER_TYPE_TABLE" },
            .{ "SVG_FECOMPONENTTRANSFER_TYPE_DISCRETE", "get_SVG_FECOMPONENTTRANSFER_TYPE_DISCRETE" },
            .{ "SVG_FECOMPONENTTRANSFER_TYPE_LINEAR", "get_SVG_FECOMPONENTTRANSFER_TYPE_LINEAR" },
            .{ "SVG_FECOMPONENTTRANSFER_TYPE_GAMMA", "get_SVG_FECOMPONENTTRANSFER_TYPE_GAMMA" },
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
        pub const eager_properties = webidl.exposure.attributes("SVGComponentTransferFunctionElement", implemented, .{
            .{ "type", "get_type", null },
            .{ "tableValues", "get_tableValues", null },
            .{ "slope", "get_slope", null },
            .{ "intercept", "get_intercept", null },
            .{ "amplitude", "get_amplitude", null },
            .{ "exponent", "get_exponent", null },
            .{ "offset", "get_offset", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGComponentTransferFunctionElement", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_type: ?*runtime.Instance = null,
            cached_tableValues: ?*runtime.Instance = null,
            cached_slope: ?*runtime.Instance = null,
            cached_intercept: ?*runtime.Instance = null,
            cached_amplitude: ?*runtime.Instance = null,
            cached_exponent: ?*runtime.Instance = null,
            cached_offset: ?*runtime.Instance = null,
            _internal: ?*SVGComponentTransferFunctionElementImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short SVG_FECOMPONENTTRANSFER_TYPE_UNKNOWN = 0;
    pub fn get_SVG_FECOMPONENTTRANSFER_TYPE_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short SVG_FECOMPONENTTRANSFER_TYPE_IDENTITY = 1;
    pub fn get_SVG_FECOMPONENTTRANSFER_TYPE_IDENTITY() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short SVG_FECOMPONENTTRANSFER_TYPE_TABLE = 2;
    pub fn get_SVG_FECOMPONENTTRANSFER_TYPE_TABLE() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short SVG_FECOMPONENTTRANSFER_TYPE_DISCRETE = 3;
    pub fn get_SVG_FECOMPONENTTRANSFER_TYPE_DISCRETE() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned short SVG_FECOMPONENTTRANSFER_TYPE_LINEAR = 4;
    pub fn get_SVG_FECOMPONENTTRANSFER_TYPE_LINEAR() u16 {
        return 4;
    }

    /// WebIDL constant: const unsigned short SVG_FECOMPONENTTRANSFER_TYPE_GAMMA = 5;
    pub fn get_SVG_FECOMPONENTTRANSFER_TYPE_GAMMA() u16 {
        return 5;
    }

    const delegates = .{
        .get_SVG_FECOMPONENTTRANSFER_TYPE_DISCRETE = &get_SVG_FECOMPONENTTRANSFER_TYPE_DISCRETE,
        .get_SVG_FECOMPONENTTRANSFER_TYPE_GAMMA = &get_SVG_FECOMPONENTTRANSFER_TYPE_GAMMA,
        .get_SVG_FECOMPONENTTRANSFER_TYPE_IDENTITY = &get_SVG_FECOMPONENTTRANSFER_TYPE_IDENTITY,
        .get_SVG_FECOMPONENTTRANSFER_TYPE_LINEAR = &get_SVG_FECOMPONENTTRANSFER_TYPE_LINEAR,
        .get_SVG_FECOMPONENTTRANSFER_TYPE_TABLE = &get_SVG_FECOMPONENTTRANSFER_TYPE_TABLE,
        .get_SVG_FECOMPONENTTRANSFER_TYPE_UNKNOWN = &get_SVG_FECOMPONENTTRANSFER_TYPE_UNKNOWN,
        .get_amplitude = if (implemented.get_amplitude) &get_amplitude else null,
        .get_exponent = if (implemented.get_exponent) &get_exponent else null,
        .get_intercept = if (implemented.get_intercept) &get_intercept else null,
        .get_offset = if (implemented.get_offset) &get_offset else null,
        .get_slope = if (implemented.get_slope) &get_slope else null,
        .get_tableValues = if (implemented.get_tableValues) &get_tableValues else null,
        .get_type = if (implemented.get_type) &get_type else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGComponentTransferFunctionElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGComponentTransferFunctionElementImpl, "init") and @hasDecl(SVGComponentTransferFunctionElementImpl, "initOwn")) @compileError("SVGComponentTransferFunctionElementImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGComponentTransferFunctionElementImpl, "init")) return SVGComponentTransferFunctionElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SVGComponentTransferFunctionElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SVGComponentTransferFunctionElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGComponentTransferFunctionElementImpl, "init")) return false;
        if (comptime @hasDecl(SVGComponentTransferFunctionElementImpl, "construction_args")) {
            inline for (SVGComponentTransferFunctionElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGComponentTransferFunctionElementImpl, "deinit") and @hasDecl(SVGComponentTransferFunctionElementImpl, "deinitOwn")) @compileError("SVGComponentTransferFunctionElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(SVGComponentTransferFunctionElementImpl, "deinit")) return SVGComponentTransferFunctionElementImpl.deinit(instance);
        if (comptime @hasDecl(SVGComponentTransferFunctionElementImpl, "deinitOwn")) SVGComponentTransferFunctionElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGComponentTransferFunctionElement")) {
            if (comptime @hasDecl(impls.SVGComponentTransferFunctionElement, "installHooks")) impls.SVGComponentTransferFunctionElement.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_type(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_type) @compileError("SVGComponentTransferFunctionElementImpl declares no get_type: SVGComponentTransferFunctionElement.type is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_type) |cached| {
            return cached;
        }
        const value = try SVGComponentTransferFunctionElementImpl.get_type(instance);
        try @import("dom").same_object_cache.made(instance, value, "type", .per_miss);
        state.own.cached_type = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_tableValues(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_tableValues) @compileError("SVGComponentTransferFunctionElementImpl declares no get_tableValues: SVGComponentTransferFunctionElement.tableValues is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_tableValues) |cached| {
            return cached;
        }
        const value = try SVGComponentTransferFunctionElementImpl.get_tableValues(instance);
        try @import("dom").same_object_cache.made(instance, value, "tableValues", .per_miss);
        state.own.cached_tableValues = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_slope(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_slope) @compileError("SVGComponentTransferFunctionElementImpl declares no get_slope: SVGComponentTransferFunctionElement.slope is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_slope) |cached| {
            return cached;
        }
        const value = try SVGComponentTransferFunctionElementImpl.get_slope(instance);
        try @import("dom").same_object_cache.made(instance, value, "slope", .per_miss);
        state.own.cached_slope = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_intercept(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_intercept) @compileError("SVGComponentTransferFunctionElementImpl declares no get_intercept: SVGComponentTransferFunctionElement.intercept is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_intercept) |cached| {
            return cached;
        }
        const value = try SVGComponentTransferFunctionElementImpl.get_intercept(instance);
        try @import("dom").same_object_cache.made(instance, value, "intercept", .per_miss);
        state.own.cached_intercept = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_amplitude(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_amplitude) @compileError("SVGComponentTransferFunctionElementImpl declares no get_amplitude: SVGComponentTransferFunctionElement.amplitude is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_amplitude) |cached| {
            return cached;
        }
        const value = try SVGComponentTransferFunctionElementImpl.get_amplitude(instance);
        try @import("dom").same_object_cache.made(instance, value, "amplitude", .per_miss);
        state.own.cached_amplitude = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_exponent(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_exponent) @compileError("SVGComponentTransferFunctionElementImpl declares no get_exponent: SVGComponentTransferFunctionElement.exponent is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_exponent) |cached| {
            return cached;
        }
        const value = try SVGComponentTransferFunctionElementImpl.get_exponent(instance);
        try @import("dom").same_object_cache.made(instance, value, "exponent", .per_miss);
        state.own.cached_exponent = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_offset(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_offset) @compileError("SVGComponentTransferFunctionElementImpl declares no get_offset: SVGComponentTransferFunctionElement.offset is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_offset) |cached| {
            return cached;
        }
        const value = try SVGComponentTransferFunctionElementImpl.get_offset(instance);
        try @import("dom").same_object_cache.made(instance, value, "offset", .per_miss);
        state.own.cached_offset = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_type = @hasDecl(SVGComponentTransferFunctionElementImpl, "get_type"),
        .get_tableValues = @hasDecl(SVGComponentTransferFunctionElementImpl, "get_tableValues"),
        .get_slope = @hasDecl(SVGComponentTransferFunctionElementImpl, "get_slope"),
        .get_intercept = @hasDecl(SVGComponentTransferFunctionElementImpl, "get_intercept"),
        .get_amplitude = @hasDecl(SVGComponentTransferFunctionElementImpl, "get_amplitude"),
        .get_exponent = @hasDecl(SVGComponentTransferFunctionElementImpl, "get_exponent"),
        .get_offset = @hasDecl(SVGComponentTransferFunctionElementImpl, "get_offset"),
    };
};
