//! Generated from: SVG.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGSVGElementImpl = @import("impls").SVGSVGElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGGraphicsElement = @import("interfaces").SVGGraphicsElement;
const SVGFitToViewBox = @import("mixins").SVGFitToViewBox;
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
const SVGLength = @import("interfaces").SVGLength;
const FocusableAreasOption = @import("dictionaries").FocusableAreasOption;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const SVGRect = @import("interfaces").SVGRect;
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const EventListener = @import("interfaces").EventListener;
const CSSStyleProperties = @import("interfaces").CSSStyleProperties;
const WritableStream = @import("interfaces").WritableStream;
const CSSPseudoElement = @import("interfaces").CSSPseudoElement;
const SVGStringList = @import("interfaces").SVGStringList;
const SVGAngle = @import("interfaces").SVGAngle;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const Node = @import("interfaces").Node;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const SVGNumber = @import("interfaces").SVGNumber;
const Range = @import("interfaces").Range;
const Animation = @import("interfaces").Animation;
const Event = @import("interfaces").Event;
const SVGAnimatedRect = @import("interfaces").SVGAnimatedRect;
const FocusOptions = @import("dictionaries").FocusOptions;
const SVGBoundingBoxOptions = @import("dictionaries").SVGBoundingBoxOptions;
const SVGTransform = @import("interfaces").SVGTransform;
const TrustedTypeOrDOMString = @import("typedefs").TrustedTypeOrDOMString;
const SVGAnimatedTransformList = @import("interfaces").SVGAnimatedTransformList;
const DOMRectList = @import("interfaces").DOMRectList;
const DOMString = @import("typedefs").DOMString;
const Document = @import("interfaces").Document;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const GetHTMLOptions = @import("dictionaries").GetHTMLOptions;
const DOMMatrix2DInit = @import("dictionaries").DOMMatrix2DInit;
const SVGPoint = @import("interfaces").SVGPoint;
const SVGMatrix = @import("interfaces").SVGMatrix;
const ScrollToOptions = @import("dictionaries").ScrollToOptions;
const ScrollResult = @import("dictionaries").ScrollResult;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const HTMLSlotElement = @import("interfaces").HTMLSlotElement;
const SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions = @import("typedefs").SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions;
const OnErrorEventHandler = @import("typedefs").OnErrorEventHandler;
const StylePropertyMapReadOnly = @import("interfaces").StylePropertyMapReadOnly;
const DOMTokenList = @import("interfaces").DOMTokenList;
const DOMRect = @import("interfaces").DOMRect;
const ViewTransition = @import("interfaces").ViewTransition;
const SpatialNavigationSearchOptions = @import("dictionaries").SpatialNavigationSearchOptions;
const GetAnimationsOptions = @import("dictionaries").GetAnimationsOptions;
const EventHandler = @import("typedefs").EventHandler;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;
const SVGAnimatedString = @import("interfaces").SVGAnimatedString;
const SVGAnimatedLength = @import("interfaces").SVGAnimatedLength;
const UnrestrictedDoubleOrKeyframeAnimationOptions = @import("typedefs").UnrestrictedDoubleOrKeyframeAnimationOptions;
const SVGAnimatedPreserveAspectRatio = @import("interfaces").SVGAnimatedPreserveAspectRatio;
const SpatialNavigationDirection = @import("enums").SpatialNavigationDirection;
const StylePropertyMap = @import("interfaces").StylePropertyMap;
const ShadowRoot = @import("interfaces").ShadowRoot;
const Attr = @import("interfaces").Attr;
const TrustedHTML = @import("interfaces").TrustedHTML;
const NodeList = @import("interfaces").NodeList;
const DOMQuadInit = @import("dictionaries").DOMQuadInit;
const FullscreenOptions = @import("dictionaries").FullscreenOptions;
const AriaNotificationOptions = @import("dictionaries").AriaNotificationOptions;
const Observable = @import("interfaces").Observable;
const DOMPoint = @import("interfaces").DOMPoint;
const BooleanOrScrollIntoViewOptions = @import("typedefs").BooleanOrScrollIntoViewOptions;
const PointerLockOptions = @import("dictionaries").PointerLockOptions;
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const ShadowRootInit = @import("dictionaries").ShadowRootInit;
const SVGElement = @import("interfaces").SVGElement;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const SVGSVGElement = struct {
    pub const Meta = struct {
        pub const name = "SVGSVGElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = SVGGraphicsElement.State;
        pub const ParentInterface = SVGGraphicsElement;
        pub const MixinTypes = &.{
            SVGFitToViewBox,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SVGSVGElement", implemented, .{
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "currentScale", "get_currentScale", "set_currentScale" },
            .{ "currentTranslate", "get_currentTranslate", null },
            .{ "viewBox", "get_viewBox", null },
            .{ "preserveAspectRatio", "get_preserveAspectRatio", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "x",
            "y",
            "width",
            "height",
            "currentTranslate",
            "viewBox",
            "preserveAspectRatio",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getIntersectionList", "call_getIntersectionList", 2 },
            .{ "getEnclosureList", "call_getEnclosureList", 2 },
            .{ "checkIntersection", "call_checkIntersection", 2 },
            .{ "checkEnclosure", "call_checkEnclosure", 2 },
            .{ "deselectAll", "call_deselectAll", 0 },
            .{ "createSVGNumber", "call_createSVGNumber", 0 },
            .{ "createSVGLength", "call_createSVGLength", 0 },
            .{ "createSVGAngle", "call_createSVGAngle", 0 },
            .{ "createSVGPoint", "call_createSVGPoint", 0 },
            .{ "createSVGMatrix", "call_createSVGMatrix", 0 },
            .{ "createSVGRect", "call_createSVGRect", 0 },
            .{ "createSVGTransform", "call_createSVGTransform", 0 },
            .{ "createSVGTransformFromMatrix", "call_createSVGTransformFromMatrix", 0 },
            .{ "getElementById", "call_getElementById", 1 },
            .{ "suspendRedraw", "call_suspendRedraw", 1 },
            .{ "unsuspendRedraw", "call_unsuspendRedraw", 1 },
            .{ "unsuspendRedrawAll", "call_unsuspendRedrawAll", 0 },
            .{ "forceRedraw", "call_forceRedraw", 0 },
            .{ "pauseAnimations", "call_pauseAnimations", 0 },
            .{ "unpauseAnimations", "call_unpauseAnimations", 0 },
            .{ "animationsPaused", "call_animationsPaused", 0 },
            .{ "getCurrentTime", "call_getCurrentTime", 0 },
            .{ "setCurrentTime", "call_setCurrentTime", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getIntersectionList",
            "getEnclosureList",
            "checkIntersection",
            "checkEnclosure",
            "deselectAll",
            "createSVGNumber",
            "createSVGLength",
            "createSVGAngle",
            "createSVGPoint",
            "createSVGMatrix",
            "createSVGRect",
            "createSVGTransform",
            "createSVGTransformFromMatrix",
            "getElementById",
            "suspendRedraw",
            "unsuspendRedraw",
            "unsuspendRedrawAll",
            "forceRedraw",
            "pauseAnimations",
            "unpauseAnimations",
            "animationsPaused",
            "getCurrentTime",
            "setCurrentTime",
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
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SVGSVGElement", implemented, .{
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "currentScale", "get_currentScale", "set_currentScale" },
            .{ "currentTranslate", "get_currentTranslate", null },
            .{ "viewBox", "get_viewBox", null },
            .{ "preserveAspectRatio", "get_preserveAspectRatio", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGSVGElement", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_x: ?*runtime.Instance = null,
            cached_y: ?*runtime.Instance = null,
            cached_width: ?*runtime.Instance = null,
            cached_height: ?*runtime.Instance = null,
            cached_currentTranslate: ?*runtime.Instance = null,
            cached_viewBox: ?*runtime.Instance = null,
            cached_preserveAspectRatio: ?*runtime.Instance = null,
            _internal: ?*SVGSVGElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_currentScale = if (implemented.get_currentScale) &get_currentScale else null,
        .get_currentTranslate = if (implemented.get_currentTranslate) &get_currentTranslate else null,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_preserveAspectRatio = if (implemented.get_preserveAspectRatio) &get_preserveAspectRatio else null,
        .get_viewBox = if (implemented.get_viewBox) &get_viewBox else null,
        .get_width = if (implemented.get_width) &get_width else null,
        .get_x = if (implemented.get_x) &get_x else null,
        .get_y = if (implemented.get_y) &get_y else null,

        .set_currentScale = if (implemented.set_currentScale) &set_currentScale else null,

        .call_animationsPaused = if (implemented.call_animationsPaused) &call_animationsPaused else null,
        .call_checkEnclosure = if (implemented.call_checkEnclosure) &call_checkEnclosure else null,
        .call_checkIntersection = if (implemented.call_checkIntersection) &call_checkIntersection else null,
        .call_createSVGAngle = if (implemented.call_createSVGAngle) &call_createSVGAngle else null,
        .call_createSVGLength = if (implemented.call_createSVGLength) &call_createSVGLength else null,
        .call_createSVGMatrix = if (implemented.call_createSVGMatrix) &call_createSVGMatrix else null,
        .call_createSVGNumber = if (implemented.call_createSVGNumber) &call_createSVGNumber else null,
        .call_createSVGPoint = if (implemented.call_createSVGPoint) &call_createSVGPoint else null,
        .call_createSVGRect = if (implemented.call_createSVGRect) &call_createSVGRect else null,
        .call_createSVGTransform = if (implemented.call_createSVGTransform) &call_createSVGTransform else null,
        .call_createSVGTransformFromMatrix = if (implemented.call_createSVGTransformFromMatrix) &call_createSVGTransformFromMatrix else null,
        .call_deselectAll = if (implemented.call_deselectAll) &call_deselectAll else null,
        .call_forceRedraw = if (implemented.call_forceRedraw) &call_forceRedraw else null,
        .call_getCurrentTime = if (implemented.call_getCurrentTime) &call_getCurrentTime else null,
        .call_getElementById = if (implemented.call_getElementById) &call_getElementById else null,
        .call_getEnclosureList = if (implemented.call_getEnclosureList) &call_getEnclosureList else null,
        .call_getIntersectionList = if (implemented.call_getIntersectionList) &call_getIntersectionList else null,
        .call_pauseAnimations = if (implemented.call_pauseAnimations) &call_pauseAnimations else null,
        .call_setCurrentTime = if (implemented.call_setCurrentTime) &call_setCurrentTime else null,
        .call_suspendRedraw = if (implemented.call_suspendRedraw) &call_suspendRedraw else null,
        .call_unpauseAnimations = if (implemented.call_unpauseAnimations) &call_unpauseAnimations else null,
        .call_unsuspendRedraw = if (implemented.call_unsuspendRedraw) &call_unsuspendRedraw else null,
        .call_unsuspendRedrawAll = if (implemented.call_unsuspendRedrawAll) &call_unsuspendRedrawAll else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGSVGElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGSVGElementImpl, "init") and @hasDecl(SVGSVGElementImpl, "initOwn")) @compileError("SVGSVGElementImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGSVGElementImpl, "init")) return SVGSVGElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SVGSVGElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SVGSVGElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGSVGElementImpl, "init")) return false;
        if (comptime @hasDecl(SVGSVGElementImpl, "construction_args")) {
            inline for (SVGSVGElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGSVGElementImpl, "deinit") and @hasDecl(SVGSVGElementImpl, "deinitOwn")) @compileError("SVGSVGElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(SVGSVGElementImpl, "deinit")) return SVGSVGElementImpl.deinit(instance);
        if (comptime @hasDecl(SVGSVGElementImpl, "deinitOwn")) SVGSVGElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGSVGElement")) {
            if (comptime @hasDecl(impls.SVGSVGElement, "installHooks")) impls.SVGSVGElement.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_x(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_x) @compileError("SVGSVGElementImpl declares no get_x: SVGSVGElement.x is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_x) |cached| {
            return cached;
        }
        const value = try SVGSVGElementImpl.get_x(instance);
        try @import("dom").same_object_cache.made(instance, value, "x", .per_miss);
        state.own.cached_x = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_y(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_y) @compileError("SVGSVGElementImpl declares no get_y: SVGSVGElement.y is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_y) |cached| {
            return cached;
        }
        const value = try SVGSVGElementImpl.get_y(instance);
        try @import("dom").same_object_cache.made(instance, value, "y", .per_miss);
        state.own.cached_y = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_width(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_width) @compileError("SVGSVGElementImpl declares no get_width: SVGSVGElement.width is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_width) |cached| {
            return cached;
        }
        const value = try SVGSVGElementImpl.get_width(instance);
        try @import("dom").same_object_cache.made(instance, value, "width", .per_miss);
        state.own.cached_width = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_height(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_height) @compileError("SVGSVGElementImpl declares no get_height: SVGSVGElement.height is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_height) |cached| {
            return cached;
        }
        const value = try SVGSVGElementImpl.get_height(instance);
        try @import("dom").same_object_cache.made(instance, value, "height", .per_miss);
        state.own.cached_height = value;
        return value;
    }

    pub fn get_currentScale(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_currentScale) @compileError("SVGSVGElementImpl declares no get_currentScale: SVGSVGElement.currentScale is not implemented");
        return try SVGSVGElementImpl.get_currentScale(instance);
    }

    pub fn set_currentScale(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_currentScale) @compileError("SVGSVGElementImpl declares no set_currentScale: SVGSVGElement.currentScale is not implemented");
        try SVGSVGElementImpl.set_currentScale(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_currentTranslate(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_currentTranslate) @compileError("SVGSVGElementImpl declares no get_currentTranslate: SVGSVGElement.currentTranslate is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_currentTranslate) |cached| {
            return cached;
        }
        const value = try SVGSVGElementImpl.get_currentTranslate(instance);
        try @import("dom").same_object_cache.made(instance, value, "currentTranslate", .per_miss);
        state.own.cached_currentTranslate = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_viewBox(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_viewBox) |cached| {
            return cached;
        }
        const value = try mixins.SVGFitToViewBox.get_viewBox(instance);
        try @import("dom").same_object_cache.made(instance, value, "viewBox", .per_miss);
        state.own.cached_viewBox = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_preserveAspectRatio(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_preserveAspectRatio) |cached| {
            return cached;
        }
        const value = try mixins.SVGFitToViewBox.get_preserveAspectRatio(instance);
        try @import("dom").same_object_cache.made(instance, value, "preserveAspectRatio", .per_miss);
        state.own.cached_preserveAspectRatio = value;
        return value;
    }

    pub fn call_getEnclosureList(instance: *runtime.Instance, rect: *runtime.Instance, referenceElement: ?*runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getEnclosureList) @compileError("SVGSVGElementImpl declares no call_getEnclosureList: SVGSVGElement.getEnclosureList is not implemented");

        return try SVGSVGElementImpl.call_getEnclosureList(instance, rect, referenceElement);
    }

    pub fn call_getElementById(instance: *runtime.Instance, elementId: runtime.DOMString) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getElementById) @compileError("SVGSVGElementImpl declares no call_getElementById: SVGSVGElement.getElementById is not implemented");

        return try SVGSVGElementImpl.call_getElementById(instance, elementId);
    }

    pub fn call_setCurrentTime(instance: *runtime.Instance, seconds: f32) anyerror!void {
        if (comptime !implemented.call_setCurrentTime) @compileError("SVGSVGElementImpl declares no call_setCurrentTime: SVGSVGElement.setCurrentTime is not implemented");

        return try SVGSVGElementImpl.call_setCurrentTime(instance, seconds);
    }

    pub fn call_suspendRedraw(instance: *runtime.Instance, maxWaitMilliseconds: u32) anyerror!u32 {
        if (comptime !implemented.call_suspendRedraw) @compileError("SVGSVGElementImpl declares no call_suspendRedraw: SVGSVGElement.suspendRedraw is not implemented");

        return try SVGSVGElementImpl.call_suspendRedraw(instance, maxWaitMilliseconds);
    }

    pub fn call_checkEnclosure(instance: *runtime.Instance, element: *runtime.Instance, rect: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_checkEnclosure) @compileError("SVGSVGElementImpl declares no call_checkEnclosure: SVGSVGElement.checkEnclosure is not implemented");

        return try SVGSVGElementImpl.call_checkEnclosure(instance, element, rect);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGAngle(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createSVGAngle) @compileError("SVGSVGElementImpl declares no call_createSVGAngle: SVGSVGElement.createSVGAngle is not implemented");
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGAngle(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGMatrix(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createSVGMatrix) @compileError("SVGSVGElementImpl declares no call_createSVGMatrix: SVGSVGElement.createSVGMatrix is not implemented");
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGMatrix(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGTransformFromMatrix(instance: *runtime.Instance, matrix: webidl.Opt(DOMMatrix2DInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createSVGTransformFromMatrix) @compileError("SVGSVGElementImpl declares no call_createSVGTransformFromMatrix: SVGSVGElement.createSVGTransformFromMatrix is not implemented");
        // [NewObject] - Caller owns the returned object

        return try SVGSVGElementImpl.call_createSVGTransformFromMatrix(instance, matrix);
    }

    pub fn call_forceRedraw(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_forceRedraw) @compileError("SVGSVGElementImpl declares no call_forceRedraw: SVGSVGElement.forceRedraw is not implemented");
        return try SVGSVGElementImpl.call_forceRedraw(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGTransform(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createSVGTransform) @compileError("SVGSVGElementImpl declares no call_createSVGTransform: SVGSVGElement.createSVGTransform is not implemented");
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGTransform(instance);
    }

    pub fn call_getCurrentTime(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.call_getCurrentTime) @compileError("SVGSVGElementImpl declares no call_getCurrentTime: SVGSVGElement.getCurrentTime is not implemented");
        return try SVGSVGElementImpl.call_getCurrentTime(instance);
    }

    pub fn call_pauseAnimations(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_pauseAnimations) @compileError("SVGSVGElementImpl declares no call_pauseAnimations: SVGSVGElement.pauseAnimations is not implemented");
        return try SVGSVGElementImpl.call_pauseAnimations(instance);
    }

    pub fn call_unsuspendRedraw(instance: *runtime.Instance, suspendHandleID: u32) anyerror!void {
        if (comptime !implemented.call_unsuspendRedraw) @compileError("SVGSVGElementImpl declares no call_unsuspendRedraw: SVGSVGElement.unsuspendRedraw is not implemented");

        return try SVGSVGElementImpl.call_unsuspendRedraw(instance, suspendHandleID);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGLength(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createSVGLength) @compileError("SVGSVGElementImpl declares no call_createSVGLength: SVGSVGElement.createSVGLength is not implemented");
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGLength(instance);
    }

    pub fn call_getIntersectionList(instance: *runtime.Instance, rect: *runtime.Instance, referenceElement: ?*runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getIntersectionList) @compileError("SVGSVGElementImpl declares no call_getIntersectionList: SVGSVGElement.getIntersectionList is not implemented");

        return try SVGSVGElementImpl.call_getIntersectionList(instance, rect, referenceElement);
    }

    pub fn call_unsuspendRedrawAll(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_unsuspendRedrawAll) @compileError("SVGSVGElementImpl declares no call_unsuspendRedrawAll: SVGSVGElement.unsuspendRedrawAll is not implemented");
        return try SVGSVGElementImpl.call_unsuspendRedrawAll(instance);
    }

    pub fn call_deselectAll(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deselectAll) @compileError("SVGSVGElementImpl declares no call_deselectAll: SVGSVGElement.deselectAll is not implemented");
        return try SVGSVGElementImpl.call_deselectAll(instance);
    }

    pub fn call_unpauseAnimations(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_unpauseAnimations) @compileError("SVGSVGElementImpl declares no call_unpauseAnimations: SVGSVGElement.unpauseAnimations is not implemented");
        return try SVGSVGElementImpl.call_unpauseAnimations(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGNumber(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createSVGNumber) @compileError("SVGSVGElementImpl declares no call_createSVGNumber: SVGSVGElement.createSVGNumber is not implemented");
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGNumber(instance);
    }

    pub fn call_animationsPaused(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_animationsPaused) @compileError("SVGSVGElementImpl declares no call_animationsPaused: SVGSVGElement.animationsPaused is not implemented");
        return try SVGSVGElementImpl.call_animationsPaused(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGRect(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createSVGRect) @compileError("SVGSVGElementImpl declares no call_createSVGRect: SVGSVGElement.createSVGRect is not implemented");
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGRect(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGPoint(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createSVGPoint) @compileError("SVGSVGElementImpl declares no call_createSVGPoint: SVGSVGElement.createSVGPoint is not implemented");
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGPoint(instance);
    }

    pub fn call_checkIntersection(instance: *runtime.Instance, element: *runtime.Instance, rect: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_checkIntersection) @compileError("SVGSVGElementImpl declares no call_checkIntersection: SVGSVGElement.checkIntersection is not implemented");

        return try SVGSVGElementImpl.call_checkIntersection(instance, element, rect);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_currentScale", 0b1 },
        .{ "call_setCurrentTime", 0b1 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_getEnclosureList", 0, "SVGRect" },
        .{ "call_getEnclosureList", 1, "SVGElement" },
        .{ "call_checkEnclosure", 0, "SVGElement" },
        .{ "call_checkEnclosure", 1, "SVGRect" },
        .{ "call_getIntersectionList", 0, "SVGRect" },
        .{ "call_getIntersectionList", 1, "SVGElement" },
        .{ "call_checkIntersection", 0, "SVGElement" },
        .{ "call_checkIntersection", 1, "SVGRect" },
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_createSVGAngle",
        "call_createSVGMatrix",
        "call_createSVGTransformFromMatrix",
        "call_createSVGTransform",
        "call_createSVGLength",
        "call_createSVGNumber",
        "call_createSVGRect",
        "call_createSVGPoint",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_x = @hasDecl(SVGSVGElementImpl, "get_x"),
        .get_y = @hasDecl(SVGSVGElementImpl, "get_y"),
        .get_width = @hasDecl(SVGSVGElementImpl, "get_width"),
        .get_height = @hasDecl(SVGSVGElementImpl, "get_height"),
        .get_currentScale = @hasDecl(SVGSVGElementImpl, "get_currentScale"),
        .set_currentScale = @hasDecl(SVGSVGElementImpl, "set_currentScale"),
        .get_currentTranslate = @hasDecl(SVGSVGElementImpl, "get_currentTranslate"),
        .get_viewBox = mixins.SVGFitToViewBox.implemented.get_viewBox,
        .get_preserveAspectRatio = mixins.SVGFitToViewBox.implemented.get_preserveAspectRatio,
        .call_getEnclosureList = false, // SVGSVGElementImpl.call_getEnclosureList is a NotImplemented stub
        .call_getElementById = @hasDecl(SVGSVGElementImpl, "call_getElementById"),
        .call_setCurrentTime = @hasDecl(SVGSVGElementImpl, "call_setCurrentTime"),
        .call_suspendRedraw = false, // SVGSVGElementImpl.call_suspendRedraw is a NotImplemented stub
        .call_checkEnclosure = false, // SVGSVGElementImpl.call_checkEnclosure is a NotImplemented stub
        .call_createSVGAngle = @hasDecl(SVGSVGElementImpl, "call_createSVGAngle"),
        .call_createSVGMatrix = @hasDecl(SVGSVGElementImpl, "call_createSVGMatrix"),
        .call_createSVGTransformFromMatrix = @hasDecl(SVGSVGElementImpl, "call_createSVGTransformFromMatrix"),
        .call_forceRedraw = false, // SVGSVGElementImpl.call_forceRedraw is a NotImplemented stub
        .call_createSVGTransform = @hasDecl(SVGSVGElementImpl, "call_createSVGTransform"),
        .call_getCurrentTime = @hasDecl(SVGSVGElementImpl, "call_getCurrentTime"),
        .call_pauseAnimations = @hasDecl(SVGSVGElementImpl, "call_pauseAnimations"),
        .call_unsuspendRedraw = false, // SVGSVGElementImpl.call_unsuspendRedraw is a NotImplemented stub
        .call_createSVGLength = @hasDecl(SVGSVGElementImpl, "call_createSVGLength"),
        .call_getIntersectionList = false, // SVGSVGElementImpl.call_getIntersectionList is a NotImplemented stub
        .call_unsuspendRedrawAll = false, // SVGSVGElementImpl.call_unsuspendRedrawAll is a NotImplemented stub
        .call_deselectAll = false, // SVGSVGElementImpl.call_deselectAll is a NotImplemented stub
        .call_unpauseAnimations = @hasDecl(SVGSVGElementImpl, "call_unpauseAnimations"),
        .call_createSVGNumber = @hasDecl(SVGSVGElementImpl, "call_createSVGNumber"),
        .call_animationsPaused = @hasDecl(SVGSVGElementImpl, "call_animationsPaused"),
        .call_createSVGRect = @hasDecl(SVGSVGElementImpl, "call_createSVGRect"),
        .call_createSVGPoint = @hasDecl(SVGSVGElementImpl, "call_createSVGPoint"),
        .call_checkIntersection = false, // SVGSVGElementImpl.call_checkIntersection is a NotImplemented stub
    };
};
