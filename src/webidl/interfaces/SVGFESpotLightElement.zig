//! Generated from: filter-effects.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGFESpotLightElementImpl = @import("impls").SVGFESpotLightElement;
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
const GetRootNodeOptions = @import("dictionaries").GetRootNodeOptions;
const ShadowRootInit = @import("dictionaries").ShadowRootInit;
const SVGSVGElement = @import("interfaces").SVGSVGElement;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const SVGFESpotLightElement = struct {
    pub const Meta = struct {
        pub const name = "SVGFESpotLightElement";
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
        pub const properties = webidl.exposure.attributes("SVGFESpotLightElement", implemented, .{
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "z", "get_z", null },
            .{ "pointsAtX", "get_pointsAtX", null },
            .{ "pointsAtY", "get_pointsAtY", null },
            .{ "pointsAtZ", "get_pointsAtZ", null },
            .{ "specularExponent", "get_specularExponent", null },
            .{ "limitingConeAngle", "get_limitingConeAngle", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "x",
            "y",
            "z",
            "pointsAtX",
            "pointsAtY",
            "pointsAtZ",
            "specularExponent",
            "limitingConeAngle",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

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
        pub const eager_properties = webidl.exposure.attributes("SVGFESpotLightElement", implemented, .{
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "z", "get_z", null },
            .{ "pointsAtX", "get_pointsAtX", null },
            .{ "pointsAtY", "get_pointsAtY", null },
            .{ "pointsAtZ", "get_pointsAtZ", null },
            .{ "specularExponent", "get_specularExponent", null },
            .{ "limitingConeAngle", "get_limitingConeAngle", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGFESpotLightElement", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_x: ?*runtime.Instance = null,
            cached_y: ?*runtime.Instance = null,
            cached_z: ?*runtime.Instance = null,
            cached_pointsAtX: ?*runtime.Instance = null,
            cached_pointsAtY: ?*runtime.Instance = null,
            cached_pointsAtZ: ?*runtime.Instance = null,
            cached_specularExponent: ?*runtime.Instance = null,
            cached_limitingConeAngle: ?*runtime.Instance = null,
            _internal: ?*SVGFESpotLightElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_limitingConeAngle = if (implemented.get_limitingConeAngle) &get_limitingConeAngle else null,
        .get_pointsAtX = if (implemented.get_pointsAtX) &get_pointsAtX else null,
        .get_pointsAtY = if (implemented.get_pointsAtY) &get_pointsAtY else null,
        .get_pointsAtZ = if (implemented.get_pointsAtZ) &get_pointsAtZ else null,
        .get_specularExponent = if (implemented.get_specularExponent) &get_specularExponent else null,
        .get_x = if (implemented.get_x) &get_x else null,
        .get_y = if (implemented.get_y) &get_y else null,
        .get_z = if (implemented.get_z) &get_z else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGFESpotLightElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGFESpotLightElementImpl, "init") and @hasDecl(SVGFESpotLightElementImpl, "initOwn")) @compileError("SVGFESpotLightElementImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGFESpotLightElementImpl, "init")) return SVGFESpotLightElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SVGFESpotLightElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SVGFESpotLightElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGFESpotLightElementImpl, "init")) return false;
        if (comptime @hasDecl(SVGFESpotLightElementImpl, "construction_args")) {
            inline for (SVGFESpotLightElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGFESpotLightElementImpl, "deinit") and @hasDecl(SVGFESpotLightElementImpl, "deinitOwn")) @compileError("SVGFESpotLightElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(SVGFESpotLightElementImpl, "deinit")) return SVGFESpotLightElementImpl.deinit(instance);
        if (comptime @hasDecl(SVGFESpotLightElementImpl, "deinitOwn")) SVGFESpotLightElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGFESpotLightElement")) {
            if (comptime @hasDecl(impls.SVGFESpotLightElement, "installHooks")) impls.SVGFESpotLightElement.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_x(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_x) @compileError("SVGFESpotLightElementImpl declares no get_x: SVGFESpotLightElement.x is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_x) |cached| {
            return cached;
        }
        const value = try SVGFESpotLightElementImpl.get_x(instance);
        try @import("dom").same_object_cache.made(instance, value, "x", .per_miss);
        state.own.cached_x = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_y(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_y) @compileError("SVGFESpotLightElementImpl declares no get_y: SVGFESpotLightElement.y is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_y) |cached| {
            return cached;
        }
        const value = try SVGFESpotLightElementImpl.get_y(instance);
        try @import("dom").same_object_cache.made(instance, value, "y", .per_miss);
        state.own.cached_y = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_z(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_z) @compileError("SVGFESpotLightElementImpl declares no get_z: SVGFESpotLightElement.z is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_z) |cached| {
            return cached;
        }
        const value = try SVGFESpotLightElementImpl.get_z(instance);
        try @import("dom").same_object_cache.made(instance, value, "z", .per_miss);
        state.own.cached_z = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_pointsAtX(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_pointsAtX) @compileError("SVGFESpotLightElementImpl declares no get_pointsAtX: SVGFESpotLightElement.pointsAtX is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_pointsAtX) |cached| {
            return cached;
        }
        const value = try SVGFESpotLightElementImpl.get_pointsAtX(instance);
        try @import("dom").same_object_cache.made(instance, value, "pointsAtX", .per_miss);
        state.own.cached_pointsAtX = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_pointsAtY(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_pointsAtY) @compileError("SVGFESpotLightElementImpl declares no get_pointsAtY: SVGFESpotLightElement.pointsAtY is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_pointsAtY) |cached| {
            return cached;
        }
        const value = try SVGFESpotLightElementImpl.get_pointsAtY(instance);
        try @import("dom").same_object_cache.made(instance, value, "pointsAtY", .per_miss);
        state.own.cached_pointsAtY = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_pointsAtZ(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_pointsAtZ) @compileError("SVGFESpotLightElementImpl declares no get_pointsAtZ: SVGFESpotLightElement.pointsAtZ is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_pointsAtZ) |cached| {
            return cached;
        }
        const value = try SVGFESpotLightElementImpl.get_pointsAtZ(instance);
        try @import("dom").same_object_cache.made(instance, value, "pointsAtZ", .per_miss);
        state.own.cached_pointsAtZ = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_specularExponent(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_specularExponent) @compileError("SVGFESpotLightElementImpl declares no get_specularExponent: SVGFESpotLightElement.specularExponent is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_specularExponent) |cached| {
            return cached;
        }
        const value = try SVGFESpotLightElementImpl.get_specularExponent(instance);
        try @import("dom").same_object_cache.made(instance, value, "specularExponent", .per_miss);
        state.own.cached_specularExponent = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_limitingConeAngle(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_limitingConeAngle) @compileError("SVGFESpotLightElementImpl declares no get_limitingConeAngle: SVGFESpotLightElement.limitingConeAngle is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_limitingConeAngle) |cached| {
            return cached;
        }
        const value = try SVGFESpotLightElementImpl.get_limitingConeAngle(instance);
        try @import("dom").same_object_cache.made(instance, value, "limitingConeAngle", .per_miss);
        state.own.cached_limitingConeAngle = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_x = @hasDecl(SVGFESpotLightElementImpl, "get_x"),
        .get_y = @hasDecl(SVGFESpotLightElementImpl, "get_y"),
        .get_z = @hasDecl(SVGFESpotLightElementImpl, "get_z"),
        .get_pointsAtX = @hasDecl(SVGFESpotLightElementImpl, "get_pointsAtX"),
        .get_pointsAtY = @hasDecl(SVGFESpotLightElementImpl, "get_pointsAtY"),
        .get_pointsAtZ = @hasDecl(SVGFESpotLightElementImpl, "get_pointsAtZ"),
        .get_specularExponent = @hasDecl(SVGFESpotLightElementImpl, "get_specularExponent"),
        .get_limitingConeAngle = @hasDecl(SVGFESpotLightElementImpl, "get_limitingConeAngle"),
    };
};
