//! Generated from: filter-effects.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGFETurbulenceElementImpl = @import("impls").SVGFETurbulenceElement;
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
const SVGAnimatedInteger = @import("interfaces").SVGAnimatedInteger;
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

pub const SVGFETurbulenceElement = struct {
    pub const Meta = struct {
        pub const name = "SVGFETurbulenceElement";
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
        pub const properties = webidl.exposure.attributes("SVGFETurbulenceElement", implemented, .{
            .{ "baseFrequencyX", "get_baseFrequencyX", null },
            .{ "baseFrequencyY", "get_baseFrequencyY", null },
            .{ "numOctaves", "get_numOctaves", null },
            .{ "seed", "get_seed", null },
            .{ "stitchTiles", "get_stitchTiles", null },
            .{ "type", "get_type", null },
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "result", "get_result", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "baseFrequencyX",
            "baseFrequencyY",
            "numOctaves",
            "seed",
            "stitchTiles",
            "type",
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
            .{ "SVG_TURBULENCE_TYPE_UNKNOWN", "get_SVG_TURBULENCE_TYPE_UNKNOWN" },
            .{ "SVG_TURBULENCE_TYPE_FRACTALNOISE", "get_SVG_TURBULENCE_TYPE_FRACTALNOISE" },
            .{ "SVG_TURBULENCE_TYPE_TURBULENCE", "get_SVG_TURBULENCE_TYPE_TURBULENCE" },
            .{ "SVG_STITCHTYPE_UNKNOWN", "get_SVG_STITCHTYPE_UNKNOWN" },
            .{ "SVG_STITCHTYPE_STITCH", "get_SVG_STITCHTYPE_STITCH" },
            .{ "SVG_STITCHTYPE_NOSTITCH", "get_SVG_STITCHTYPE_NOSTITCH" },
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
        pub const eager_properties = webidl.exposure.attributes("SVGFETurbulenceElement", implemented, .{
            .{ "baseFrequencyX", "get_baseFrequencyX", null },
            .{ "baseFrequencyY", "get_baseFrequencyY", null },
            .{ "numOctaves", "get_numOctaves", null },
            .{ "seed", "get_seed", null },
            .{ "stitchTiles", "get_stitchTiles", null },
            .{ "type", "get_type", null },
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "result", "get_result", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGFETurbulenceElement", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_baseFrequencyX: ?*runtime.Instance = null,
            cached_baseFrequencyY: ?*runtime.Instance = null,
            cached_numOctaves: ?*runtime.Instance = null,
            cached_seed: ?*runtime.Instance = null,
            cached_stitchTiles: ?*runtime.Instance = null,
            cached_type: ?*runtime.Instance = null,
            cached_x: ?*runtime.Instance = null,
            cached_y: ?*runtime.Instance = null,
            cached_width: ?*runtime.Instance = null,
            cached_height: ?*runtime.Instance = null,
            cached_result: ?*runtime.Instance = null,
            _internal: ?*SVGFETurbulenceElementImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short SVG_TURBULENCE_TYPE_UNKNOWN = 0;
    pub fn get_SVG_TURBULENCE_TYPE_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short SVG_TURBULENCE_TYPE_FRACTALNOISE = 1;
    pub fn get_SVG_TURBULENCE_TYPE_FRACTALNOISE() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short SVG_TURBULENCE_TYPE_TURBULENCE = 2;
    pub fn get_SVG_TURBULENCE_TYPE_TURBULENCE() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short SVG_STITCHTYPE_UNKNOWN = 0;
    pub fn get_SVG_STITCHTYPE_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short SVG_STITCHTYPE_STITCH = 1;
    pub fn get_SVG_STITCHTYPE_STITCH() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short SVG_STITCHTYPE_NOSTITCH = 2;
    pub fn get_SVG_STITCHTYPE_NOSTITCH() u16 {
        return 2;
    }

    const delegates = .{
        .get_SVG_STITCHTYPE_NOSTITCH = &get_SVG_STITCHTYPE_NOSTITCH,
        .get_SVG_STITCHTYPE_STITCH = &get_SVG_STITCHTYPE_STITCH,
        .get_SVG_STITCHTYPE_UNKNOWN = &get_SVG_STITCHTYPE_UNKNOWN,
        .get_SVG_TURBULENCE_TYPE_FRACTALNOISE = &get_SVG_TURBULENCE_TYPE_FRACTALNOISE,
        .get_SVG_TURBULENCE_TYPE_TURBULENCE = &get_SVG_TURBULENCE_TYPE_TURBULENCE,
        .get_SVG_TURBULENCE_TYPE_UNKNOWN = &get_SVG_TURBULENCE_TYPE_UNKNOWN,
        .get_baseFrequencyX = if (implemented.get_baseFrequencyX) &get_baseFrequencyX else null,
        .get_baseFrequencyY = if (implemented.get_baseFrequencyY) &get_baseFrequencyY else null,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_numOctaves = if (implemented.get_numOctaves) &get_numOctaves else null,
        .get_result = if (implemented.get_result) &get_result else null,
        .get_seed = if (implemented.get_seed) &get_seed else null,
        .get_stitchTiles = if (implemented.get_stitchTiles) &get_stitchTiles else null,
        .get_type = if (implemented.get_type) &get_type else null,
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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGFETurbulenceElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGFETurbulenceElementImpl, "init") and @hasDecl(SVGFETurbulenceElementImpl, "initOwn")) @compileError("SVGFETurbulenceElementImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGFETurbulenceElementImpl, "init")) return SVGFETurbulenceElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SVGFETurbulenceElementImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SVGFETurbulenceElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGFETurbulenceElementImpl, "init")) return false;
        if (comptime @hasDecl(SVGFETurbulenceElementImpl, "construction_args")) {
            inline for (SVGFETurbulenceElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGFETurbulenceElementImpl, "deinit") and @hasDecl(SVGFETurbulenceElementImpl, "deinitOwn")) @compileError("SVGFETurbulenceElementImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(SVGFETurbulenceElementImpl, "deinit")) return SVGFETurbulenceElementImpl.deinit(instance);
        if (comptime @hasDecl(SVGFETurbulenceElementImpl, "deinitOwn")) SVGFETurbulenceElementImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGFETurbulenceElement")) {
            if (comptime @hasDecl(impls.SVGFETurbulenceElement, "installHooks")) impls.SVGFETurbulenceElement.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_baseFrequencyX(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_baseFrequencyX) @compileError("SVGFETurbulenceElementImpl declares no get_baseFrequencyX: SVGFETurbulenceElement.baseFrequencyX is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_baseFrequencyX) |cached| {
            return cached;
        }
        const value = try SVGFETurbulenceElementImpl.get_baseFrequencyX(instance);
        try @import("dom").same_object_cache.made(instance, value, "baseFrequencyX", .per_miss);
        state.own.cached_baseFrequencyX = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_baseFrequencyY(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_baseFrequencyY) @compileError("SVGFETurbulenceElementImpl declares no get_baseFrequencyY: SVGFETurbulenceElement.baseFrequencyY is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_baseFrequencyY) |cached| {
            return cached;
        }
        const value = try SVGFETurbulenceElementImpl.get_baseFrequencyY(instance);
        try @import("dom").same_object_cache.made(instance, value, "baseFrequencyY", .per_miss);
        state.own.cached_baseFrequencyY = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_numOctaves(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_numOctaves) @compileError("SVGFETurbulenceElementImpl declares no get_numOctaves: SVGFETurbulenceElement.numOctaves is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_numOctaves) |cached| {
            return cached;
        }
        const value = try SVGFETurbulenceElementImpl.get_numOctaves(instance);
        try @import("dom").same_object_cache.made(instance, value, "numOctaves", .per_miss);
        state.own.cached_numOctaves = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_seed(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_seed) @compileError("SVGFETurbulenceElementImpl declares no get_seed: SVGFETurbulenceElement.seed is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_seed) |cached| {
            return cached;
        }
        const value = try SVGFETurbulenceElementImpl.get_seed(instance);
        try @import("dom").same_object_cache.made(instance, value, "seed", .per_miss);
        state.own.cached_seed = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_stitchTiles(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_stitchTiles) @compileError("SVGFETurbulenceElementImpl declares no get_stitchTiles: SVGFETurbulenceElement.stitchTiles is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_stitchTiles) |cached| {
            return cached;
        }
        const value = try SVGFETurbulenceElementImpl.get_stitchTiles(instance);
        try @import("dom").same_object_cache.made(instance, value, "stitchTiles", .per_miss);
        state.own.cached_stitchTiles = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_type(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_type) @compileError("SVGFETurbulenceElementImpl declares no get_type: SVGFETurbulenceElement.type is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_type) |cached| {
            return cached;
        }
        const value = try SVGFETurbulenceElementImpl.get_type(instance);
        try @import("dom").same_object_cache.made(instance, value, "type", .per_miss);
        state.own.cached_type = value;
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
        .get_baseFrequencyX = @hasDecl(SVGFETurbulenceElementImpl, "get_baseFrequencyX"),
        .get_baseFrequencyY = @hasDecl(SVGFETurbulenceElementImpl, "get_baseFrequencyY"),
        .get_numOctaves = @hasDecl(SVGFETurbulenceElementImpl, "get_numOctaves"),
        .get_seed = @hasDecl(SVGFETurbulenceElementImpl, "get_seed"),
        .get_stitchTiles = @hasDecl(SVGFETurbulenceElementImpl, "get_stitchTiles"),
        .get_type = @hasDecl(SVGFETurbulenceElementImpl, "get_type"),
        .get_x = mixins.SVGFilterPrimitiveStandardAttributes.implemented.get_x,
        .get_y = mixins.SVGFilterPrimitiveStandardAttributes.implemented.get_y,
        .get_width = mixins.SVGFilterPrimitiveStandardAttributes.implemented.get_width,
        .get_height = mixins.SVGFilterPrimitiveStandardAttributes.implemented.get_height,
        .get_result = mixins.SVGFilterPrimitiveStandardAttributes.implemented.get_result,
    };
};
