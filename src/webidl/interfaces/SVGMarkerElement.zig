//! Generated from: SVG.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGMarkerElementImpl = @import("impls").SVGMarkerElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGElement = @import("interfaces").SVGElement;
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
const FocusableAreasOption = @import("dictionaries").FocusableAreasOption;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const EventListener = @import("interfaces").EventListener;
const CSSStyleProperties = @import("interfaces").CSSStyleProperties;
const WritableStream = @import("interfaces").WritableStream;
const CSSPseudoElement = @import("interfaces").CSSPseudoElement;
const SVGAngle = @import("interfaces").SVGAngle;
const SetHTMLOptions = @import("dictionaries").SetHTMLOptions;
const Node = @import("interfaces").Node;
const CustomElementRegistry = @import("interfaces").CustomElementRegistry;
const Range = @import("interfaces").Range;
const Animation = @import("interfaces").Animation;
const Event = @import("interfaces").Event;
const FocusOptions = @import("dictionaries").FocusOptions;
const SVGAnimatedRect = @import("interfaces").SVGAnimatedRect;
const TrustedTypeOrDOMString = @import("typedefs").TrustedTypeOrDOMString;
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
const ScrollResult = @import("dictionaries").ScrollResult;
const SVGAnimatedEnumeration = @import("interfaces").SVGAnimatedEnumeration;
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
const SVGAnimatedAngle = @import("interfaces").SVGAnimatedAngle;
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

pub const SVGMarkerElement = struct {
    pub const Meta = struct {
        pub const name = "SVGMarkerElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = SVGElement.State;
        pub const ParentInterface = SVGElement;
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
        pub const properties = webidl.exposure.attributes("SVGMarkerElement", implemented, .{
            .{ "refX", "get_refX", null },
            .{ "refY", "get_refY", null },
            .{ "markerUnits", "get_markerUnits", null },
            .{ "markerWidth", "get_markerWidth", null },
            .{ "markerHeight", "get_markerHeight", null },
            .{ "orientType", "get_orientType", null },
            .{ "orientAngle", "get_orientAngle", null },
            .{ "orient", "get_orient", "set_orient" },
            .{ "viewBox", "get_viewBox", null },
            .{ "preserveAspectRatio", "get_preserveAspectRatio", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "refX",
            "refY",
            "markerUnits",
            "markerWidth",
            "markerHeight",
            "orientType",
            "orientAngle",
            "viewBox",
            "preserveAspectRatio",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "setOrientToAuto", "call_setOrientToAuto", 0 },
            .{ "setOrientToAngle", "call_setOrientToAngle", 1 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "SVG_MARKERUNITS_UNKNOWN", "get_SVG_MARKERUNITS_UNKNOWN" },
            .{ "SVG_MARKERUNITS_USERSPACEONUSE", "get_SVG_MARKERUNITS_USERSPACEONUSE" },
            .{ "SVG_MARKERUNITS_STROKEWIDTH", "get_SVG_MARKERUNITS_STROKEWIDTH" },
            .{ "SVG_MARKER_ORIENT_UNKNOWN", "get_SVG_MARKER_ORIENT_UNKNOWN" },
            .{ "SVG_MARKER_ORIENT_AUTO", "get_SVG_MARKER_ORIENT_AUTO" },
            .{ "SVG_MARKER_ORIENT_ANGLE", "get_SVG_MARKER_ORIENT_ANGLE" },
            .{ "SVG_MARKER_ORIENT_AUTO_START_REVERSE", "get_SVG_MARKER_ORIENT_AUTO_START_REVERSE" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "setOrientToAuto",
            "setOrientToAngle",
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
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SVGMarkerElement", implemented, .{
            .{ "refX", "get_refX", null },
            .{ "refY", "get_refY", null },
            .{ "markerUnits", "get_markerUnits", null },
            .{ "markerWidth", "get_markerWidth", null },
            .{ "markerHeight", "get_markerHeight", null },
            .{ "orientType", "get_orientType", null },
            .{ "orientAngle", "get_orientAngle", null },
            .{ "orient", "get_orient", "set_orient" },
            .{ "viewBox", "get_viewBox", null },
            .{ "preserveAspectRatio", "get_preserveAspectRatio", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGMarkerElement", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_refX: ?*runtime.Instance = null,
            cached_refY: ?*runtime.Instance = null,
            cached_markerUnits: ?*runtime.Instance = null,
            cached_markerWidth: ?*runtime.Instance = null,
            cached_markerHeight: ?*runtime.Instance = null,
            cached_orientType: ?*runtime.Instance = null,
            cached_orientAngle: ?*runtime.Instance = null,
            cached_viewBox: ?*runtime.Instance = null,
            cached_preserveAspectRatio: ?*runtime.Instance = null,
            _internal: ?*SVGMarkerElementImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short SVG_MARKERUNITS_UNKNOWN = 0;
    pub fn get_SVG_MARKERUNITS_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short SVG_MARKERUNITS_USERSPACEONUSE = 1;
    pub fn get_SVG_MARKERUNITS_USERSPACEONUSE() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short SVG_MARKERUNITS_STROKEWIDTH = 2;
    pub fn get_SVG_MARKERUNITS_STROKEWIDTH() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short SVG_MARKER_ORIENT_UNKNOWN = 0;
    pub fn get_SVG_MARKER_ORIENT_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short SVG_MARKER_ORIENT_AUTO = 1;
    pub fn get_SVG_MARKER_ORIENT_AUTO() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short SVG_MARKER_ORIENT_ANGLE = 2;
    pub fn get_SVG_MARKER_ORIENT_ANGLE() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short SVG_MARKER_ORIENT_AUTO_START_REVERSE = 3;
    pub fn get_SVG_MARKER_ORIENT_AUTO_START_REVERSE() u16 {
        return 3;
    }

    const delegates = .{
        .get_SVG_MARKERUNITS_STROKEWIDTH = &get_SVG_MARKERUNITS_STROKEWIDTH,
        .get_SVG_MARKERUNITS_UNKNOWN = &get_SVG_MARKERUNITS_UNKNOWN,
        .get_SVG_MARKERUNITS_USERSPACEONUSE = &get_SVG_MARKERUNITS_USERSPACEONUSE,
        .get_SVG_MARKER_ORIENT_ANGLE = &get_SVG_MARKER_ORIENT_ANGLE,
        .get_SVG_MARKER_ORIENT_AUTO = &get_SVG_MARKER_ORIENT_AUTO,
        .get_SVG_MARKER_ORIENT_AUTO_START_REVERSE = &get_SVG_MARKER_ORIENT_AUTO_START_REVERSE,
        .get_SVG_MARKER_ORIENT_UNKNOWN = &get_SVG_MARKER_ORIENT_UNKNOWN,
        .get_markerHeight = if (implemented.get_markerHeight) &get_markerHeight else null,
        .get_markerUnits = if (implemented.get_markerUnits) &get_markerUnits else null,
        .get_markerWidth = if (implemented.get_markerWidth) &get_markerWidth else null,
        .get_orient = if (implemented.get_orient) &get_orient else null,
        .get_orientAngle = if (implemented.get_orientAngle) &get_orientAngle else null,
        .get_orientType = if (implemented.get_orientType) &get_orientType else null,
        .get_preserveAspectRatio = if (implemented.get_preserveAspectRatio) &get_preserveAspectRatio else null,
        .get_refX = if (implemented.get_refX) &get_refX else null,
        .get_refY = if (implemented.get_refY) &get_refY else null,
        .get_viewBox = if (implemented.get_viewBox) &get_viewBox else null,

        .set_orient = if (implemented.set_orient) &set_orient else null,

        .call_setOrientToAngle = if (implemented.call_setOrientToAngle) &call_setOrientToAngle else null,
        .call_setOrientToAuto = if (implemented.call_setOrientToAuto) &call_setOrientToAuto else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGMarkerElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGMarkerElementImpl, "init") and @hasDecl(SVGMarkerElementImpl, "initOwn")) @compileError("SVGMarkerElementImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGMarkerElementImpl, "init")) return SVGMarkerElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SVGMarkerElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SVGMarkerElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGMarkerElementImpl, "init")) return false;
        if (comptime @hasDecl(SVGMarkerElementImpl, "construction_args")) {
            inline for (SVGMarkerElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGMarkerElementImpl, "deinit") and @hasDecl(SVGMarkerElementImpl, "deinitOwn")) @compileError("SVGMarkerElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(SVGMarkerElementImpl, "deinit")) return SVGMarkerElementImpl.deinit(instance);
        if (comptime @hasDecl(SVGMarkerElementImpl, "deinitOwn")) SVGMarkerElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGMarkerElement")) {
            if (comptime @hasDecl(impls.SVGMarkerElement, "installHooks")) impls.SVGMarkerElement.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_refX(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_refX) @compileError("SVGMarkerElementImpl declares no get_refX: SVGMarkerElement.refX is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_refX) |cached| {
            return cached;
        }
        const value = try SVGMarkerElementImpl.get_refX(instance);
        try @import("dom").same_object_cache.made(instance, value, "refX", .per_miss);
        state.own.cached_refX = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_refY(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_refY) @compileError("SVGMarkerElementImpl declares no get_refY: SVGMarkerElement.refY is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_refY) |cached| {
            return cached;
        }
        const value = try SVGMarkerElementImpl.get_refY(instance);
        try @import("dom").same_object_cache.made(instance, value, "refY", .per_miss);
        state.own.cached_refY = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_markerUnits(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_markerUnits) @compileError("SVGMarkerElementImpl declares no get_markerUnits: SVGMarkerElement.markerUnits is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_markerUnits) |cached| {
            return cached;
        }
        const value = try SVGMarkerElementImpl.get_markerUnits(instance);
        try @import("dom").same_object_cache.made(instance, value, "markerUnits", .per_miss);
        state.own.cached_markerUnits = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_markerWidth(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_markerWidth) @compileError("SVGMarkerElementImpl declares no get_markerWidth: SVGMarkerElement.markerWidth is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_markerWidth) |cached| {
            return cached;
        }
        const value = try SVGMarkerElementImpl.get_markerWidth(instance);
        try @import("dom").same_object_cache.made(instance, value, "markerWidth", .per_miss);
        state.own.cached_markerWidth = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_markerHeight(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_markerHeight) @compileError("SVGMarkerElementImpl declares no get_markerHeight: SVGMarkerElement.markerHeight is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_markerHeight) |cached| {
            return cached;
        }
        const value = try SVGMarkerElementImpl.get_markerHeight(instance);
        try @import("dom").same_object_cache.made(instance, value, "markerHeight", .per_miss);
        state.own.cached_markerHeight = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_orientType(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_orientType) @compileError("SVGMarkerElementImpl declares no get_orientType: SVGMarkerElement.orientType is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_orientType) |cached| {
            return cached;
        }
        const value = try SVGMarkerElementImpl.get_orientType(instance);
        try @import("dom").same_object_cache.made(instance, value, "orientType", .per_miss);
        state.own.cached_orientType = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_orientAngle(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_orientAngle) @compileError("SVGMarkerElementImpl declares no get_orientAngle: SVGMarkerElement.orientAngle is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_orientAngle) |cached| {
            return cached;
        }
        const value = try SVGMarkerElementImpl.get_orientAngle(instance);
        try @import("dom").same_object_cache.made(instance, value, "orientAngle", .per_miss);
        state.own.cached_orientAngle = value;
        return value;
    }

    pub fn get_orient(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_orient) @compileError("SVGMarkerElementImpl declares no get_orient: SVGMarkerElement.orient is not implemented");
        return try SVGMarkerElementImpl.get_orient(instance);
    }

    pub fn set_orient(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_orient) @compileError("SVGMarkerElementImpl declares no set_orient: SVGMarkerElement.orient is not implemented");
        try SVGMarkerElementImpl.set_orient(instance, value);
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

    pub fn call_setOrientToAngle(instance: *runtime.Instance, angle: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_setOrientToAngle) @compileError("SVGMarkerElementImpl declares no call_setOrientToAngle: SVGMarkerElement.setOrientToAngle is not implemented");

        return try SVGMarkerElementImpl.call_setOrientToAngle(instance, angle);
    }

    pub fn call_setOrientToAuto(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_setOrientToAuto) @compileError("SVGMarkerElementImpl declares no call_setOrientToAuto: SVGMarkerElement.setOrientToAuto is not implemented");
        return try SVGMarkerElementImpl.call_setOrientToAuto(instance);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_setOrientToAngle", 0, "SVGAngle" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_refX = @hasDecl(SVGMarkerElementImpl, "get_refX"),
        .get_refY = @hasDecl(SVGMarkerElementImpl, "get_refY"),
        .get_markerUnits = @hasDecl(SVGMarkerElementImpl, "get_markerUnits"),
        .get_markerWidth = @hasDecl(SVGMarkerElementImpl, "get_markerWidth"),
        .get_markerHeight = @hasDecl(SVGMarkerElementImpl, "get_markerHeight"),
        .get_orientType = @hasDecl(SVGMarkerElementImpl, "get_orientType"),
        .get_orientAngle = @hasDecl(SVGMarkerElementImpl, "get_orientAngle"),
        .get_orient = @hasDecl(SVGMarkerElementImpl, "get_orient"),
        .set_orient = @hasDecl(SVGMarkerElementImpl, "set_orient"),
        .get_viewBox = mixins.SVGFitToViewBox.implemented.get_viewBox,
        .get_preserveAspectRatio = mixins.SVGFitToViewBox.implemented.get_preserveAspectRatio,
        .call_setOrientToAngle = @hasDecl(SVGMarkerElementImpl, "call_setOrientToAngle"),
        .call_setOrientToAuto = @hasDecl(SVGMarkerElementImpl, "call_setOrientToAuto"),
    };
};
