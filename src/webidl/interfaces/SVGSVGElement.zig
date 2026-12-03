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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties
        pub const properties = .{
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "currentScale", "get_currentScale", "set_currentScale" },
            .{ "currentTranslate", "get_currentTranslate", null },
            .{ "viewBox", "get_viewBox", null },
            .{ "preserveAspectRatio", "get_preserveAspectRatio", null },
        };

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

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods
        pub const methods = .{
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
        };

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
        pub const eager_properties = .{
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "currentScale", "get_currentScale", "set_currentScale" },
            .{ "currentTranslate", "get_currentTranslate", null },
            .{ "viewBox", "get_viewBox", null },
            .{ "preserveAspectRatio", "get_preserveAspectRatio", null },
        };

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = .{};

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
        .get_currentScale = &get_currentScale,
        .get_currentTranslate = &get_currentTranslate,
        .get_height = &get_height,
        .get_preserveAspectRatio = &get_preserveAspectRatio,
        .get_viewBox = &get_viewBox,
        .get_width = &get_width,
        .get_x = &get_x,
        .get_y = &get_y,

        .set_currentScale = &set_currentScale,

        .call_animationsPaused = &call_animationsPaused,
        .call_checkEnclosure = &call_checkEnclosure,
        .call_checkIntersection = &call_checkIntersection,
        .call_createSVGAngle = &call_createSVGAngle,
        .call_createSVGLength = &call_createSVGLength,
        .call_createSVGMatrix = &call_createSVGMatrix,
        .call_createSVGNumber = &call_createSVGNumber,
        .call_createSVGPoint = &call_createSVGPoint,
        .call_createSVGRect = &call_createSVGRect,
        .call_createSVGTransform = &call_createSVGTransform,
        .call_createSVGTransformFromMatrix = &call_createSVGTransformFromMatrix,
        .call_deselectAll = &call_deselectAll,
        .call_forceRedraw = &call_forceRedraw,
        .call_getCurrentTime = &call_getCurrentTime,
        .call_getElementById = &call_getElementById,
        .call_getEnclosureList = &call_getEnclosureList,
        .call_getIntersectionList = &call_getIntersectionList,
        .call_pauseAnimations = &call_pauseAnimations,
        .call_setCurrentTime = &call_setCurrentTime,
        .call_suspendRedraw = &call_suspendRedraw,
        .call_unpauseAnimations = &call_unpauseAnimations,
        .call_unsuspendRedraw = &call_unsuspendRedraw,
        .call_unsuspendRedrawAll = &call_unsuspendRedrawAll,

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
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_x) |cached| {
            return cached;
        }
        const value = try SVGSVGElementImpl.get_x(instance);
        try @import("dom").same_object_cache.made(instance, value, "x", .impl_keeps);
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
        const value = try SVGSVGElementImpl.get_y(instance);
        try @import("dom").same_object_cache.made(instance, value, "y", .impl_keeps);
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
        const value = try SVGSVGElementImpl.get_width(instance);
        try @import("dom").same_object_cache.made(instance, value, "width", .impl_keeps);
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
        const value = try SVGSVGElementImpl.get_height(instance);
        try @import("dom").same_object_cache.made(instance, value, "height", .impl_keeps);
        state.own.cached_height = value;
        return value;
    }

    pub fn get_currentScale(instance: *runtime.Instance) anyerror!f32 {
        return try SVGSVGElementImpl.get_currentScale(instance);
    }

    pub fn set_currentScale(instance: *runtime.Instance, value: f32) anyerror!void {
        try SVGSVGElementImpl.set_currentScale(instance, value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_currentTranslate(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_currentTranslate) |cached| {
            return cached;
        }
        const value = try SVGSVGElementImpl.get_currentTranslate(instance);
        try @import("dom").same_object_cache.made(instance, value, "currentTranslate", .impl_keeps);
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
        return try SVGSVGElementImpl.call_getEnclosureList(instance, rect, referenceElement);
    }

    pub fn call_getElementById(instance: *runtime.Instance, elementId: runtime.DOMString) anyerror!?*runtime.Instance {
        return try SVGSVGElementImpl.call_getElementById(instance, elementId);
    }

    pub fn call_setCurrentTime(instance: *runtime.Instance, seconds: f32) anyerror!void {
        return try SVGSVGElementImpl.call_setCurrentTime(instance, seconds);
    }

    pub fn call_suspendRedraw(instance: *runtime.Instance, maxWaitMilliseconds: u32) anyerror!u32 {
        return try SVGSVGElementImpl.call_suspendRedraw(instance, maxWaitMilliseconds);
    }

    pub fn call_checkEnclosure(instance: *runtime.Instance, element: *runtime.Instance, rect: *runtime.Instance) anyerror!bool {
        return try SVGSVGElementImpl.call_checkEnclosure(instance, element, rect);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGAngle(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGAngle(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGMatrix(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGMatrix(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGTransformFromMatrix(instance: *runtime.Instance, matrix: webidl.Opt(DOMMatrix2DInit)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try SVGSVGElementImpl.call_createSVGTransformFromMatrix(instance, matrix);
    }

    pub fn call_forceRedraw(instance: *runtime.Instance) anyerror!void {
        return try SVGSVGElementImpl.call_forceRedraw(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGTransform(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGTransform(instance);
    }

    pub fn call_getCurrentTime(instance: *runtime.Instance) anyerror!f32 {
        return try SVGSVGElementImpl.call_getCurrentTime(instance);
    }

    pub fn call_pauseAnimations(instance: *runtime.Instance) anyerror!void {
        return try SVGSVGElementImpl.call_pauseAnimations(instance);
    }

    pub fn call_unsuspendRedraw(instance: *runtime.Instance, suspendHandleID: u32) anyerror!void {
        return try SVGSVGElementImpl.call_unsuspendRedraw(instance, suspendHandleID);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGLength(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGLength(instance);
    }

    pub fn call_getIntersectionList(instance: *runtime.Instance, rect: *runtime.Instance, referenceElement: ?*runtime.Instance) anyerror!*runtime.Instance {
        return try SVGSVGElementImpl.call_getIntersectionList(instance, rect, referenceElement);
    }

    pub fn call_unsuspendRedrawAll(instance: *runtime.Instance) anyerror!void {
        return try SVGSVGElementImpl.call_unsuspendRedrawAll(instance);
    }

    pub fn call_deselectAll(instance: *runtime.Instance) anyerror!void {
        return try SVGSVGElementImpl.call_deselectAll(instance);
    }

    pub fn call_unpauseAnimations(instance: *runtime.Instance) anyerror!void {
        return try SVGSVGElementImpl.call_unpauseAnimations(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGNumber(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGNumber(instance);
    }

    pub fn call_animationsPaused(instance: *runtime.Instance) anyerror!bool {
        return try SVGSVGElementImpl.call_animationsPaused(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGRect(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGRect(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_createSVGPoint(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try SVGSVGElementImpl.call_createSVGPoint(instance);
    }

    pub fn call_checkIntersection(instance: *runtime.Instance, element: *runtime.Instance, rect: *runtime.Instance) anyerror!bool {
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
};
